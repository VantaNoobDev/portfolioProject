--!strict
--!native

--[[
	MovementEffectsService
	----------------------
	Server side effects of MovementService signals: WalkSpeed, camera FOV and the dash mover.
	Dashing leaves sprint and crouch states untouched.
]]
const Players = game:GetService("Players")

const Trove = require("@game/ReplicatedStorage/Packages/Trove")

const ObjectPool = require("@game/ReplicatedStorage/Shared/Modules/ObjectPool")

const MovementService = require("@game/ServerScriptService/Services/MovementService/MovementServiceServer")
const Utils = require("@game/ReplicatedStorage/Shared/Services/MovementService/MovementServiceUtils")
const Network = require("@game/ReplicatedStorage/Network/CameraPackets")
const Config = require("@game/ReplicatedStorage/Shared/Config/MovementConfig")
const NumberUtil = require("@game/ReplicatedStorage/Shared/Modules/NumberUtil")

const _template = Instance.new("LinearVelocity")
_template.Name = "DashVelocity"
_template.ForceLimitMode = Enum.ForceLimitMode.Magnitude
_template.ForceLimitsEnabled = true
_template.MaxForce = math.huge
_template.RelativeTo = Enum.ActuatorRelativeTo.World
_template.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
_template.VectorVelocity = Vector3.zero
_template.Attachment0 = nil
_template.Enabled = false
_template.Visible = false
_template.Parent = nil

const NORMAL_SPEED = 16
const SPRINT_SPEED = 24
const CROUCH_SPEED = 8
const DASH_SPEED = 70
const POOL_WARM_COUNT = 30

const function getHumanoid(Player: Player): Humanoid?
	return Player.Character and Player.Character:FindFirstChildOfClass("Humanoid")
end

const MovementEffectsService = {}

function MovementEffectsService.init(self: any, Bag: any)
	self.Movement = Bag:GetService(MovementService)
	self.Trove = Trove.new()
	self.SprintThreads = {}
	self.Pool = ObjectPool.new(function()
		return _template:Clone()
	end, function(Mover: LinearVelocity)
		Mover.Enabled = false
		Mover.Parent = nil
	end, function(Mover: LinearVelocity)
		Mover:Destroy()
	end)
end

function MovementEffectsService.start(self: any)
	self.Pool:Warm(POOL_WARM_COUNT)

	const function on(Event: any, Callback: (Player: Player) -> ())
		self.Trove:Add(Event:Connect(Callback))
	end

	const function setSpeed(Player: Player, Speed: number, Fov: number)
		const Humanoid = getHumanoid(Player)
		if Humanoid then
			Humanoid.WalkSpeed = Speed
		end
		Network.packets.TweenFOV.sendTo(Fov, Player)
	end

	on(self.Movement.SprintStarted, function(Player)
		self:_startSprint(Player)
	end)
	on(self.Movement.SprintEnded, function(Player)
		self:_stopSprintLoop(Player)
		setSpeed(Player, NORMAL_SPEED, Config.MinFov)
	end)
	on(self.Movement.CrouchStarted, function(Player)
		setSpeed(Player, CROUCH_SPEED, Config.MinFov)
	end)
	on(self.Movement.CrouchEnded, function(Player)
		setSpeed(Player, NORMAL_SPEED, Config.MinFov)
	end)
	on(self.Movement.DashStarted, function(Player)
		self:_dash(Player)
	end)

	self.Trove:Connect(Players.PlayerRemoving, function(Player: Player)
		self:_stopSprintLoop(Player)
	end)
end

function MovementEffectsService.destroy(self: any)
	if self.Trove then
		self.Trove:Clean()
	end
	if self.SprintThreads then
		for Player in table.clone(self.SprintThreads) do
			self:_stopSprintLoop(Player)
		end
	end
	if self.Pool then
		self.Pool:Destroy()
	end
end

function MovementEffectsService._stopSprintLoop(self: any, Player: Player)
	const Thread = self.SprintThreads[Player]
	self.SprintThreads[Player] = nil

	if Thread and coroutine.status(Thread) ~= "dead" then
		task.cancel(Thread)
	end
end

-- Ramps from sprint speed to max speed, then stops: no more writes once there.
function MovementEffectsService._startSprint(self: any, Player: Player)
	self:_stopSprintLoop(Player)

	const Humanoid = getHumanoid(Player)
	if not Humanoid then
		return
	end

	Network.packets.TweenFOV.sendTo(Config.MaxFov, Player)
	const StartTime = os.clock()

	self.SprintThreads[Player] = task.spawn(function()
		while Humanoid.Parent and Humanoid.Health > 0 do
			const Steps = (os.clock() - StartTime) / 0.1 * Config.Acceleration
			-- The curve starts below SPRINT_SPEED, so clamp it.
			const Speed = math.max(SPRINT_SPEED, NumberUtil.LoopSigmoid(Steps, SPRINT_SPEED, Config.MaxSpeed))

			if Speed >= Config.MaxSpeed - 0.25 then
				Humanoid.WalkSpeed = Config.MaxSpeed
				break
			end

			Humanoid.WalkSpeed = Speed
			task.wait(0.05)
		end
	end)
end

function MovementEffectsService._dash(self: any, Player: Player)
	local Character = Player.Character
	if not Character then
		return
	end

	local Humanoid = Character:FindFirstChildOfClass("Humanoid")
	if not Humanoid then
		return
	end

	local RootPart = Character:FindFirstChild("HumanoidRootPart")
	if not RootPart then
		return
	end

	if not RootPart:FindFirstChild("DashAttachment") then
		local DashAttachment = Instance.new("Attachment")
		DashAttachment.Name = "DashAttachment"
		DashAttachment.Parent = RootPart
	end

	if Humanoid.Health <= 0 or not RootPart:IsA("BasePart") then
		return
	end

	local DashVelocity = self.Pool:Acquire()
	DashVelocity.Attachment0 = RootPart:FindFirstChild("DashAttachment") :: Attachment
	DashVelocity.Parent = RootPart:FindFirstChild("DashAttachment") :: Attachment
	DashVelocity.VectorVelocity = (RootPart :: BasePart).CFrame.LookVector * DASH_SPEED
	DashVelocity.Enabled = true

	task.delay(Utils.DASH_DURATION, function()
		DashVelocity.Enabled = false
		-- If the character was destroyed mid-dash the mover went with it: don't pool it.
		if DashVelocity.Parent then
			self.Pool:Release(DashVelocity)
		end
	end)
end

return table.freeze(MovementEffectsService)
