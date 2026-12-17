--!strict
--!native
const ByteNetMax = require("@game/ReplicatedStorage/Packages/ByteNetMax")

return table.freeze(ByteNetMax.defineNamespace("Camera", function()
	return {
		packets = {
			SetCameraCFrame = ByteNetMax.definePacket({
				value = ByteNetMax.cframe,
			}),

			TweenCameraCFrame = ByteNetMax.definePacket({
				value = ByteNetMax.cframe,
			}),

			ResetCameraCFrame = ByteNetMax.definePacket({
				value = ByteNetMax.nothing,
			}),

			SetFOV = ByteNetMax.definePacket({
				value = ByteNetMax.uint8,
			}),

			TweenFOV = ByteNetMax.definePacket({
				value = ByteNetMax.uint8,
			}),

			ResetFOV = ByteNetMax.definePacket({
				value = ByteNetMax.nothing,
			}),
		},
	}
end))
