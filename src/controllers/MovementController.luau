--!strict
--!native

--[[
	MovementController (server)
	---------------------------
	The *effects* of movement. It listens to MovementService's signals and turns them into physics:
	WalkSpeed for sprint/crouch, a LinearVelocity for the dash. It never decides whether something is allowed
	(MovementService already did), so there are no permission checks in here.
]]

--// Services //
const Players = game:GetService("Players")

--// Modules //
const ObjectPool = require("@game/ReplicatedStorage/Shared/Modules/ObjectPool")
const NumberUtil = require("@game/ReplicatedStorage/Shared/Modules/NumberUtil")
const MovementService = require("@game/ServerScriptService/Services/MovementService/MovementServiceServer")
const Utils = require("@game/ReplicatedStorage/Shared/Services/MovementService/MovementServiceUtils")
const Config = require("@game/ReplicatedStorage/Shared/Config/MovementConfig")

--// Constants //
const RAMP_STEP = 0.05 -- seconds between speed updates while ramping up
const RAMP_TICK = 0.1 -- Config.Acceleration is "sigmoid steps per 0.1 s", the same scale as the original tuning

--// Types //
type Dash = {
	Velocity: LinearVelocity,
	Humanoid: Humanoid,
}

--// State //
const _sprintThreads = {} :: { [Player]: thread }
const _dashes = {} :: { [Player]: Dash }
local _pool: any = nil

--// Helpers //

const function getHumanoid(Player: Player): Humanoid?
	const Character = Player.Character
	return Character and Character:FindFirstChildOfClass("Humanoid")
end

const function createVelocity(): LinearVelocity
	const Velocity = Instance.new("LinearVelocity")
	Velocity.Name = "DashVelocity"
	Velocity.ForceLimitMode = Enum.ForceLimitMode.Magnitude
	Velocity.ForceLimitsEnabled = true
	Velocity.MaxForce = math.huge
	Velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	Velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	Velocity.Enabled = false
	return Velocity
end

--// Sprint: ramp WalkSpeed along a sigmoid //

const function stopSprintRamp(Player: Player)
	const Thread = _sprintThreads[Player]

	if Thread then
		task.cancel(Thread)
		_sprintThreads[Player] = nil
	end
end

const function startSprintRamp(Player: Player, Humanoid: Humanoid)
	stopSprintRamp(Player)

	const StartTime = os.clock()

	const Thread = task.spawn(function()
		while Humanoid.Parent and Humanoid.Health > 0 do
			const Ticks = (os.clock() - StartTime) / RAMP_TICK
			-- LoopSigmoid starts a little below its Min, so clamp: sprinting must never be slower than SprintSpeed.
			const Speed = math.max(
				Config.SprintSpeed,
				NumberUtil.LoopSigmoid(Ticks * Config.Acceleration, Config.SprintSpeed, Config.MaxSprintSpeed)
			)

			-- A sigmoid only approaches its max, so stop once we're close instead of looping until sprint ends.
			if Speed >= Config.MaxSprintSpeed - 0.05 then
				Humanoid.WalkSpeed = Config.MaxSprintSpeed
				break
			end

			Humanoid.WalkSpeed = Speed
			task.wait(RAMP_STEP)
		end
	end)

	-- If the loop already finished inside task.spawn this stores a dead thread, which task.cancel ignores.
	_sprintThreads[Player] = Thread
end

--// Dash: a pooled LinearVelocity //

const function endDash(Player: Player)
	const Dash = _dashes[Player]

	if not Dash then
		return
	end

	_dashes[Player] = nil
	Dash.Humanoid.AutoRotate = true

	-- If the character was destroyed mid-dash the velocity went with it and must not go back into the pool.
	if Dash.Velocity:IsDescendantOf(game) then
		_pool:Release(Dash.Velocity)
	else
		Dash.Velocity:Destroy()
	end
end

const function startDash(Player: Player)
	const Character = Player.Character
	const Humanoid = getHumanoid(Player)
	const Root = Character and Character:FindFirstChild("HumanoidRootPart")

	if not Character or not Humanoid or not Root or not Root:IsA("BasePart") then
		return
	end

	endDash(Player) -- safety: never stack two dashes

	local Attachment = Root:FindFirstChild("DashAttachment") :: Attachment?

	if not Attachment then
		Attachment = Instance.new("Attachment");
		(Attachment :: any).Name = "DashAttachment" -- Any to shush off the typechecker for erroring for no clear reason. --
		(Attachment :: any).Parent = Root -- Same reason as the line above. --
	end

	-- Dash where the player is steering; if they're standing still, dash where they're facing. Flattened to the
	-- horizontal plane so looking up or down doesn't change dash distance.
	local Direction = Humanoid.MoveDirection

	if Direction.Magnitude < 0.1 then
		Direction = Root.CFrame.LookVector
	end

	Direction = Vector3.new(Direction.X, 0, Direction.Z)

	if Direction.Magnitude < 0.001 then
		Direction = -Vector3.zAxis
	end

	const Velocity: LinearVelocity = _pool:Acquire()
	Velocity.Attachment0 = Attachment
	Velocity.VectorVelocity = Direction.Unit * Config.DashSpeed
	Velocity.Parent = Attachment
	Velocity.Enabled = true

	-- AutoRotate off stops the Humanoid turning the character toward its move direction while the dash pushes it.
	Humanoid.AutoRotate = false

	_dashes[Player] = { Velocity = Velocity, Humanoid = Humanoid }
end

--// Signal handlers //

const function onSprintStarted(Player: Player)
	const Humanoid = getHumanoid(Player)

	if Humanoid then
		Humanoid.WalkSpeed = Config.SprintSpeed
		startSprintRamp(Player, Humanoid)
	end
end

const function onSprintEnded(Player: Player)
	stopSprintRamp(Player)

	const Humanoid = getHumanoid(Player)

	if Humanoid then
		Humanoid.WalkSpeed = Config.WalkSpeed
	end
end

const function onCrouchStarted(Player: Player)
	const Humanoid = getHumanoid(Player)

	if Humanoid then
		Humanoid.WalkSpeed = Config.CrouchSpeed
	end
end

const function onCrouchEnded(Player: Player)
	const Humanoid = getHumanoid(Player)

	if Humanoid then
		Humanoid.WalkSpeed = Config.WalkSpeed
	end
end

const function onPlayerRemoving(Player: Player)
	stopSprintRamp(Player)
	endDash(Player)
end

--// Lifecycle //

const Controller = {}

function Controller.init()
	_pool = ObjectPool.new(createVelocity, function(Velocity: LinearVelocity)
		Velocity.Enabled = false
		Velocity.Attachment0 = nil
		Velocity.Parent = nil
	end, function(Velocity: LinearVelocity)
		Velocity:Destroy()
	end, Utils.DASH_POOL_WARM_COUNT)
end

function Controller.start()
	MovementService.SprintStarted:Connect(onSprintStarted)
	MovementService.SprintEnded:Connect(onSprintEnded)
	MovementService.CrouchStarted:Connect(onCrouchStarted)
	MovementService.CrouchEnded:Connect(onCrouchEnded)
	MovementService.DashStarted:Connect(startDash)
	MovementService.DashEnded:Connect(endDash)

	Players.PlayerRemoving:Connect(onPlayerRemoving)
end

return table.freeze(Controller)
