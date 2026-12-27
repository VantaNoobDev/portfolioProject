--!strict
const ByteNetMax = require("@game/ReplicatedStorage/Packages/ByteNetMax")

return table.freeze(ByteNetMax.defineNamespace("Unlock", function()
	return {
		packets = {
			RequestPurchase = ByteNetMax.definePacket({ value = ByteNetMax.string }),
			Notice = ByteNetMax.definePacket({ value = ByteNetMax.string }),
		},
	}
end))
