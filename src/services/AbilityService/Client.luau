--!strict
--!native

--[[
	AbilityService
	--------------
	Client movement for unlocked moves (the client owns its character's physics).

		DoubleJump  one extra jump per airtime
		Slide  [C]  only on the ground at max sprint speed
		WallRun     hold a direction next to a wall while airborne

	Notes:
		- Nothing activates while dead, seated, swimming, climbing or anchored.
		- A slide ends on timeout, jump, death or respawn; HipHeight is always restored.
		- Ownership is read from attributes, so it isn't exploit-proof.
]]

const ContextActionService = game:GetService("ContextActionService")
const Players = game:GetService("Players")
const RunService = game:GetService("RunService")
const UserInputService = game:GetService("UserInputService")

const MovementConfig = require("@game/ReplicatedStorage/Shared/Config/MovementConfig")

--// Types

type Slide = {
	Attachment: Attachment,
	Humanoid: Humanoid,
	HipHeight: number,
}

--// Constants

const JUMP_POWER = 50
const SLIDE_SPEED = 45
const SLIDE_TIME = 0.6
const SLIDE_COOLDOWN = 1
const WALL_SPEED = 30
const WALL_TIME = 1.2
const WALL_REACH = 3
const WALL_PUSH = 40
const PRESS_GAP = 0.15

const BLOCKED_STATES: { [Enum.HumanoidStateType]: boolean } = {
	[Enum.HumanoidStateType.Dead] = true,
	[Enum.HumanoidStateType.Seated] = true,
	[Enum.HumanoidStateType.Swimming] = true,
	[Enum.HumanoidStateType.Climbing] = true,
}

--// Private state

const LocalPlayer = Players.LocalPlayer

local HasDoubleJumped = false
local LastRequest = 0
local LastSlide = -math.huge
local WallNormal: Vector3? = nil
local WallElapsed = 0
local ActiveSlide: Slide? = nil

--// Internal helpers

local function getCharacter(): (Humanoid?, BasePart?)
	const Character = LocalPlayer.Character
	if not Character then
		return nil, nil
	end

	const Humanoid = Character:FindFirstChildOfClass("Humanoid")
	const Root = Character:FindFirstChild("HumanoidRootPart")

	if not Humanoid or not Root or not Root:IsA("BasePart") or Root.Anchored then
		return nil, nil
	end

	if Humanoid.Health <= 0 or BLOCKED_STATES[Humanoid:GetState()] then
		return nil, nil
	end

	return Humanoid, Root
end

local function owns(Id: string): boolean
	return LocalPlayer:GetAttribute(`Unlock_{Id}`) == true
end

local function endSlide(Target: Slide?)
	const Current = ActiveSlide
	-- A stale timer must not end a newer slide.
	if not Current or (Target and Target ~= Current) then
		return
	end

	ActiveSlide = nil
	Current.Attachment:Destroy()
	Current.Humanoid.HipHeight = Current.HipHeight
end

local function reset()
	endSlide(nil)
	HasDoubleJumped, WallElapsed, WallNormal = false, 0, nil
end

--// Moves

local function onJump()
	-- JumpRequest repeats while held; only a fresh press counts.
	const Now = os.clock()
	const IsFresh = Now - LastRequest > PRESS_GAP
	LastRequest = Now

	const Humanoid, Root = getCharacter()
	if not IsFresh or not Humanoid or not Root then
		return
	end

	endSlide(nil)

	if Humanoid.FloorMaterial ~= Enum.Material.Air then
		return
	end

	const Velocity = Root.AssemblyLinearVelocity
	const Normal = WallNormal

	if Normal then
		Root.AssemblyLinearVelocity = Velocity + Normal * WALL_PUSH + Vector3.yAxis * JUMP_POWER
		WallNormal = nil
		WallElapsed = WALL_TIME
	elseif owns("DoubleJump") and not HasDoubleJumped then
		HasDoubleJumped = true
		Root.AssemblyLinearVelocity = Vector3.new(Velocity.X, JUMP_POWER, Velocity.Z)
	end
end

local function onSlide(_: string, State: Enum.UserInputState, _: InputObject): Enum.ContextActionResult
	if State ~= Enum.UserInputState.Begin or ActiveSlide or not owns("Slide") then
		return Enum.ContextActionResult.Pass
	end

	const Humanoid, Root = getCharacter()
	if not Humanoid or not Root or os.clock() - LastSlide < SLIDE_COOLDOWN then
		return Enum.ContextActionResult.Pass
	end

	if Humanoid.FloorMaterial == Enum.Material.Air or Humanoid.MoveDirection.Magnitude < 0.1 then
		return Enum.ContextActionResult.Pass
	end

	const Velocity = Root.AssemblyLinearVelocity
	const Speed = Vector2.new(Velocity.X, Velocity.Z).Magnitude

	if Humanoid.WalkSpeed < MovementConfig.MaxSpeed - 0.5 or Speed < MovementConfig.MaxSpeed - 2 then
		return Enum.ContextActionResult.Pass
	end

	LastSlide = os.clock()

	const Direction = Humanoid.MoveDirection.Unit
	const Attachment = Instance.new("Attachment")
	Attachment.Parent = Root

	const Force = Instance.new("LinearVelocity")
	Force.Attachment0 = Attachment
	Force.RelativeTo = Enum.ActuatorRelativeTo.World
	Force.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	Force.PrimaryTangentAxis = Vector3.xAxis
	Force.SecondaryTangentAxis = Vector3.zAxis
	Force.PlaneVelocity = Vector2.new(Direction.X, Direction.Z) * SLIDE_SPEED
	Force.ForceLimitsEnabled = false
	Force.Parent = Attachment

	const Current: Slide = { Attachment = Attachment, Humanoid = Humanoid, HipHeight = Humanoid.HipHeight }
	ActiveSlide = Current
	Humanoid.HipHeight = Current.HipHeight * 0.5

	task.delay(SLIDE_TIME, endSlide, Current)

	return Enum.ContextActionResult.Sink
end

local function update(DeltaTime: number)
	const Humanoid, Root = getCharacter()
	if not Humanoid or not Root then
		endSlide(nil)
		WallNormal = nil
		return
	end

	if Humanoid.FloorMaterial ~= Enum.Material.Air then
		HasDoubleJumped, WallElapsed, WallNormal = false, 0, nil
		return
	end

	WallNormal = nil

	if not owns("WallRun") or WallElapsed >= WALL_TIME or Humanoid.MoveDirection.Magnitude < 0.1 then
		return
	end

	const Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = { LocalPlayer.Character :: Model }
	Params.RespectCanCollide = true

	for _, Side in { 1, -1 } do
		const Hit = workspace:Raycast(Root.Position, Root.CFrame.RightVector * Side * WALL_REACH, Params)
		if not Hit or math.abs(Hit.Normal.Y) > 0.2 then
			continue
		end

		-- Cross of a near-vertical normal and up is never zero here (|Normal.Y| <= 0.2).
		local Along = Hit.Normal:Cross(Vector3.yAxis).Unit
		if Along:Dot(Humanoid.MoveDirection) < 0 then
			Along = -Along
		end

		WallNormal = Hit.Normal
		WallElapsed += DeltaTime
		HasDoubleJumped = false
		Root.AssemblyLinearVelocity = Along * WALL_SPEED + Vector3.new(0, -4, 0)
		return
	end
end

--// Service

const AbilityService = {}

function AbilityService.init()
	LocalPlayer.CharacterRemoving:Connect(reset)
	UserInputService.JumpRequest:Connect(onJump)
	RunService.Heartbeat:Connect(update)
	ContextActionService:BindAction("Slide", onSlide, true, Enum.KeyCode.C)
	ContextActionService:SetPosition("Slide", UDim2.fromScale(0.715, 0.345))
	ContextActionService:SetTitle("Slide", "Slide")
end

return table.freeze(AbilityService)
