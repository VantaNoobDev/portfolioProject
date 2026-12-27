--!strict
--!native
const ByteNetMax = require("@game/ReplicatedStorage/Packages/ByteNetMax")

return table.freeze(ByteNetMax.defineNamespace("Movement", function()
	return {
		packets = {
			AttemptSprint = ByteNetMax.definePacket({ value = ByteNetMax.nothing } :: any),

			AttemptCrouch = ByteNetMax.definePacket({ value = ByteNetMax.nothing } :: any),

			AttemptDash = ByteNetMax.definePacket({ value = ByteNetMax.nothing } :: any),
		},
	}
end))
