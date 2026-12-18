--!strict
--!native
const ByteNetMax = require("@game/ReplicatedStorage/Packages/ByteNetMax")

--[[
	Client -> server only. The client only ever *asks*; the server decides. There are no server -> client
	packets because the results are already visible to the client for free:
	  * Humanoid.WalkSpeed is set on the server and replicates by itself
	  * the dash is a server-side constraint, so the character just moves
	  * the camera FOV reads the character's actual speed (see CameraController)
	Fewer packets means less surface for exploiters and less code to keep in sync.
]]

return table.freeze(ByteNetMax.defineNamespace("Movement", function()
	return {
		packets = {
			AttemptSprint = ByteNetMax.definePacket({
				value = ByteNetMax.nothing,
			}),

			AttemptCrouch = ByteNetMax.definePacket({
				value = ByteNetMax.nothing,
			}),

			AttemptDash = ByteNetMax.definePacket({
				value = ByteNetMax.nothing,
			}),
		},
	}
end))
