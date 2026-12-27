--!strict
--!native
const ByteNetMax = require("@game/ReplicatedStorage/Packages/ByteNetMax")

return table.freeze(ByteNetMax.defineNamespace("Camera", function()
	return {
		packets = {
			SetCameraCFrame = ByteNetMax.definePacket({ value = ByteNetMax.cframe } :: any),

			TweenCameraCFrame = ByteNetMax.definePacket({ value = ByteNetMax.cframe } :: any),

			ResetCameraCFrame = ByteNetMax.definePacket({ value = ByteNetMax.nothing } :: any),

			SetFOV = ByteNetMax.definePacket({ value = ByteNetMax.uint8 } :: any),

			TweenFOV = ByteNetMax.definePacket({ value = ByteNetMax.uint8 } :: any),

			ResetFOV = ByteNetMax.definePacket({ value = ByteNetMax.nothing } :: any),
		},
	}
end))
