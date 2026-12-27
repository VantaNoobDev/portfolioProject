--!strict
--!native

--[[
	UnlockService
	-------------
	Server authority over coins spent on unlockable moves.

	Ownership and balance are published to the client as Player attributes:
	  Coins (number), Unlock_<Id> (boolean)

	Notes:
		- Purchase() never yields between the ownership check and the write.
		- Every client value is validated before use.
		- Players whose data isn't ready are refused, not queued.
]]

const Players = game:GetService("Players")

const RateLimiter = require("@game/ReplicatedStorage/Shared/Modules/RateLimiter")
const UnlockConfig = require("@game/ReplicatedStorage/Shared/Config/UnlockConfig")
const Network = require("@game/ReplicatedStorage/Network/UnlockPackets")
const PlayerDataService = require("../PlayerDataService/PlayerDataServiceServer")
const EconomyService = require("@game/ServerScriptService/Services/EconomyService/EconomyServiceServer")

--// Types

export type PurchaseResult = "Success" | "NotReady" | "Unknown" | "Owned" | "TooExpensive"

type Fields = {
	PlayerData: any,
	Economy: any,
	Limiter: RateLimiter.RateLimiter,
	ById: { [string]: UnlockConfig.Unlock },
	Connections: { RBXScriptConnection },
}

--// Constants

const MAX_ID_LENGTH = 32

const MESSAGES: { [PurchaseResult]: string } = {
	Success = "Unlocked!",
	NotReady = "Your data is still loading.",
	Unknown = "That unlock doesn't exist.",
	Owned = "You already own that.",
	TooExpensive = "Not enough coins.",
}

--// Service

const UnlockService = {}

type UnlockService = typeof(setmetatable({} :: Fields, { __index = UnlockService }))

--// Lifecycle

function UnlockService.init(self: UnlockService, Bag: any)
	self.PlayerData = Bag:GetService(PlayerDataService)
	self.Economy = Bag:GetService(EconomyService)
	self.Limiter = RateLimiter.new(3, 1)
	self.ById = {}
	self.Connections = {}

	-- Fail at startup on a bad config, not when a player clicks.
	for _, Unlock in UnlockConfig do
		assert(#Unlock.Id > 0 and #Unlock.Id <= MAX_ID_LENGTH, `Bad unlock id "{Unlock.Id}"`)
		assert(self.ById[Unlock.Id] == nil, `Duplicate unlock id "{Unlock.Id}"`)
		assert(Unlock.Price > 0 and Unlock.Price % 1 == 0, `Bad price for "{Unlock.Id}"`)
		self.ById[Unlock.Id] = Unlock
	end
end

function UnlockService.start(self: UnlockService)
	Network.packets.RequestPurchase.listen(function(Id: string, Player: Player?)
		if not Player or not self.Limiter:Allow(Player) then
			return
		end

		const Result = self:Purchase(Player, Id)
		Network.packets.Notice.sendTo(MESSAGES[Result :: PurchaseResult], Player)
	end)

	table.insert(
		self.Connections,
		Players.PlayerAdded:Connect(function(Player)
			self:_load(Player)
		end)
	)

	table.insert(
		self.Connections,
		Players.PlayerRemoving:Connect(function(Player)
			self.Limiter:Remove(Player)
		end)
	)

	for _, Player in Players:GetPlayers() do
		task.spawn(self._load, self, Player)
	end
end

function UnlockService.destroy(self: UnlockService)
	if not self.Connections then
		self.Connections = {}
	end
	for _, Connection in self.Connections do
		Connection:Disconnect()
	end
end

--// Public API

function UnlockService.Reward(self: UnlockService, Player: Player, Amount: number): boolean
	if not self.Economy:IsReady(Player) then
		return false
	end

	const Success, Reason = self.Economy:AddBalance(Player, "coins", Amount)
	if not Success then
		warn(`[UnlockService] Reward for {Player.Name} refused: {Reason}`)
		return false
	end

	self:_publishCoins(Player)
	return true
end

function UnlockService.Purchase(self: UnlockService, Player: Player, Id: unknown): PurchaseResult
	if type(Id) ~= "string" or #Id > MAX_ID_LENGTH or not self.ById[Id] then
		return "Unknown"
	end

	if not self.Economy:IsReady(Player) then
		return "NotReady"
	end

	const Unlock = self.ById[Id]
	const Data = self.PlayerData:WaitForData(Player) -- ready, so this returns at once

	if table.find(Data.unlocks(), Id) then
		return "Owned"
	end

	if not self.Economy:SubtractBalance(Player, "coins", Unlock.Price) then
		return "TooExpensive"
	end

	Data.unlocks.Insert(Id)
	Player:SetAttribute(`Unlock_{Id}`, true)
	self:_publishCoins(Player)

	return "Success"
end

--// Internal helpers

function UnlockService._publishCoins(self: UnlockService, Player: Player)
	Player:SetAttribute("Coins", self.Economy:GetBalance(Player, "coins"))
end

function UnlockService._load(self: UnlockService, Player: Player)
	const Data = self.PlayerData:WaitForData(Player)

	while Player.Parent and not self.Economy:IsReady(Player) do
		task.wait(0.1)
	end

	if not Player.Parent or not Data then
		return
	end

	for _, Id in Data.unlocks() do
		Player:SetAttribute(`Unlock_{Id}`, true)
	end

	self:_publishCoins(Player)
end

return table.freeze(UnlockService)
