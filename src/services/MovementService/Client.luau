--!strict
--!native

const ContextActionService = game:GetService("ContextActionService")
const Players = game:GetService("Players")
const Player = Players.LocalPlayer

const Promise = require("@game/ReplicatedStorage/Packages/Promise")

const Config = require("@game/ReplicatedStorage/Shared/Config/MovementConfig")
const Network = require("@game/ReplicatedStorage/Network/MovementPackets")

local _initPromise: any = nil
local _flags: number = 0

const Client = {}

const function onSprintAction(_: string, InputState: Enum.UserInputState, _: InputObject)
	if InputState == Enum.UserInputState.Begin then
		Network.packets.AttemptSprint.send()
	end
end

const function onCrouchAction(_: string, InputState: Enum.UserInputState, _: InputObject)
	if InputState == Enum.UserInputState.Begin then
		Network.packets.AttemptCrouch.send()
	end
end

const function onDashAction(_: string, InputState: Enum.UserInputState, _: InputObject)
	if InputState == Enum.UserInputState.Begin then
		Network.packets.AttemptDash.send()
	end
end

const function TestWalkSpeed(Speed: number)
	local Humanoid = Player.Character and Player.Character:FindFirstChildOfClass("Humanoid")

	if not Humanoid then
		return
	end

	if Humanoid.WalkSpeed ~= Speed then
		Humanoid.WalkSpeed = Speed
		_flags += 1
		if _flags > 3 then
			Player:Kick("You have been caught by the anticheat, reason: suspicious speed.")
		end
	end
end

function Client.init()
	if _initPromise then
		return _initPromise
	end

	_initPromise = Promise.try(function()
		ContextActionService:BindAction("Sprint", onSprintAction, true, Config.Hotkeys.Sprint)
		ContextActionService:BindAction("Crouch", onCrouchAction, true, Config.Hotkeys.Crouch)
		ContextActionService:BindAction("Dash", onDashAction, true, Config.Hotkeys.Dash)

		ContextActionService:SetPosition("Sprint", UDim2.fromScale(0.715, 0.445))
		ContextActionService:SetPosition("Crouch", UDim2.fromScale(0.715, 0.545))
		ContextActionService:SetPosition("Dash", UDim2.fromScale(0.715, 0.645))

		Network.packets.TestWalkSpeed.listen(TestWalkSpeed)
	end)

	return _initPromise
end

return Client
