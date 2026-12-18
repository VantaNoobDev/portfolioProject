--!strict
--!native

--[[
	CameraController (client)
	-------------------------
	Field of view follows how fast the character is *actually* moving, instead of reacting to "sprint started"
	packets. That one change gives you:
	  * no TweenFOV packets and no FOV values scattered through server code
	  * FOV that follows the sprint acceleration curve for free
	  * a dash FOV punch with no extra code (dash speed is above MaxSprintSpeed, so alpha clamps to 1)
	  * crouch, walk and standing still all settle back to MinFov on their own
	Your other CameraPackets (SetCameraCFrame, etc.) can stay for cutscenes and effects.
]]

--// Services //
const Players = game:GetService("Players")
const RunService = game:GetService("RunService")

--// Modules //
const Config = require("@game/ReplicatedStorage/Shared/Config/MovementConfig")

const LocalPlayer = Players.LocalPlayer

local _connection: RBXScriptConnection? = nil

const CameraController = {}

const function targetFov(): number
	const Character = LocalPlayer.Character
	const Root = Character and Character:FindFirstChild("HumanoidRootPart")

	if not Root or not Root:IsA("BasePart") then
		return Config.MinFov
	end

	const Velocity = Root.AssemblyLinearVelocity
	const Speed = Vector3.new(Velocity.X, 0, Velocity.Z).Magnitude

	-- 0 at walking speed (or slower), 1 at max sprint speed (or faster)
	const Alpha = math.clamp((Speed - Config.WalkSpeed) / (Config.MaxSprintSpeed - Config.WalkSpeed), 0, 1)

	return Config.MinFov + (Config.MaxFov - Config.MinFov) * Alpha
end

function CameraController.init() end

function CameraController.start()
	_connection = RunService.PreRender:Connect(function(DeltaTime: number)
		const Camera = workspace.CurrentCamera

		if not Camera then
			return
		end

		-- Frame-rate independent smoothing: the same feel at 30 fps and 240 fps.
		const Blend = 1 - math.exp(-Config.FovSmoothing * DeltaTime)
		Camera.FieldOfView += (targetFov() - Camera.FieldOfView) * Blend
	end)
end

function CameraController.destroy()
	if _connection then
		_connection:Disconnect()
		_connection = nil
	end
end

return table.freeze(CameraController)
