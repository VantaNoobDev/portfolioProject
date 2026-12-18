--!strict
--!native

--[[
	MovementService (client)
	------------------------
	Input only. It turns key presses into "please sprint / crouch / dash" requests. It does not move the
	character, change speed or guess whether the request will succeed. The server decides, and the result
	(WalkSpeed, dash velocity) arrives through normal replication.
]]

--// Services //
const ContextActionService = game:GetService("ContextActionService")

--// Modules //
const Config = require("@game/ReplicatedStorage/Shared/Config/MovementConfig")
const Network = require("@game/ReplicatedStorage/Network/MovementPackets")

--// Types //
type Action = {
	Name: string,
	Key: Enum.KeyCode,
	Request: () -> (), -- sends the packet
	TouchPosition: UDim2, -- on-screen button position for touch devices
}

--// Actions //
-- One table instead of three copy-pasted handlers: adding a fourth mechanic (slide, say) is one more row.
const _actions: { Action } = {
	{
		Name = "Sprint",
		Key = Config.Hotkeys.Sprint,
		Request = Network.packets.AttemptSprint.send,
		TouchPosition = UDim2.fromScale(0.715, 0.445),
	},
	{
		Name = "Crouch",
		Key = Config.Hotkeys.Crouch,
		Request = Network.packets.AttemptCrouch.send,
		TouchPosition = UDim2.fromScale(0.715, 0.545),
	},
	{
		Name = "Dash",
		Key = Config.Hotkeys.Dash,
		Request = Network.packets.AttemptDash.send,
		TouchPosition = UDim2.fromScale(0.715, 0.645),
	},
}

const Client = {}

function Client.init() end

function Client.start()
	for _, Action in _actions do
		ContextActionService:BindAction(
			Action.Name,
			function(_: string, InputState: Enum.UserInputState, _: InputObject)
				-- Begin only: releasing the key must not send a second request.
				if InputState == Enum.UserInputState.Begin then
					Action.Request()
				end
			end,
			true,
			Action.Key
		)

		ContextActionService:SetPosition(Action.Name, Action.TouchPosition)
	end
end

function Client.destroy()
	for _, Action in _actions do
		ContextActionService:UnbindAction(Action.Name)
	end
end

return table.freeze(Client)
