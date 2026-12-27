--!strict

--[[
	EconomyService
	--------------
	Server-side currency balances (stored on each player's data).

	Lifecycle (see docs/ARCHITECTURE.md):
		init(bag)   gets its dependency (PlayerDataService) and creates its own state
		start()     starts tracking players as they join, and everyone already in the server
		destroy()   disconnects everything and drops all cached player state

	All state lives on `self`, never in module-level variables, so each ServiceBag gets an independent instance.
]]

--// Services //

local Players = game:GetService("Players")

--// Packages //
local Promise = require("@game/ReplicatedStorage/Packages/Promise")
local Trove = require("@game/ReplicatedStorage/Packages/Trove")

--// Modules //
local EconomyRules = require("@game/ReplicatedStorage/Shared/Modules/EconomyRules")

--// Dependencies //

-- The definition (what that module returns). It is the key for bag:GetService() in init().
local PlayerDataService = require("../PlayerDataService/PlayerDataServiceServer")

--// Configuration //

local EconomyConfig = require("@game/ReplicatedStorage/Shared/Config/EconomyConfig")

type Currency = EconomyConfig.Currency
type CurrencyConfig = EconomyConfig.CurrencyConfig

--// Types //

-- Call with no args to read, call with a number to write.
type CurrencyValue = (() -> number) & ((number) -> ())

type PlayerCache = {
	Currencies: { [Currency]: CurrencyValue },
}

-- Everything this service owns. Set up in init(), released in destroy().
type Fields = {
	PlayerData: any, -- the PlayerDataService instance
	Trove: any,
	Cache: { [Player]: PlayerCache },
	-- Players whose data is still loading.
	Pending: { [Player]: any },
	Destroyed: boolean,
}

--// Internal //

local function GetConfig(CurrencyValueValue: Currency): CurrencyConfig
	local Config = EconomyConfig[CurrencyValueValue]

	assert(Config, `Invalid currency: {CurrencyValueValue}`)

	return Config
end

--// Service //

local EconomyService = {}

type EconomyService = typeof(setmetatable({} :: Fields, { __index = EconomyService }))

function EconomyService.init(self: EconomyService, Bag: any)
	return Promise.new(function(Resolve, _reject)
		local PlayerDataValue = self.PlayerData
		if not PlayerDataValue then
			PlayerDataValue = Bag:GetService(PlayerDataService)
		end

		self.PlayerData = PlayerDataValue
		self.Trove = Trove.new()
		self.Cache = setmetatable({}, { __mode = "k" }) :: any
		self.Pending = setmetatable({}, { __mode = "k" }) :: any
		self.Destroyed = false

		Resolve()
	end)
end

function EconomyService.start(self: EconomyService)
	self.Trove:Connect(Players.PlayerAdded, function(PlayerValue: Player)
		self:_initializeAndWarn(PlayerValue)
	end)

	self.Trove:Add(self.PlayerData:OnPlayerRemoving(function(PlayerValue: Player)
		self:_cleanupPlayer(PlayerValue)
	end))

	-- Players who joined before start(). Not awaited: one slow data load must not hold up other services.
	-- Use WaitForPlayer to wait for a specific player.
	for _, PlayerValue in Players:GetPlayers() do
		self:_initializeAndWarn(PlayerValue)
	end
end

function EconomyService.destroy(self: EconomyService)
	-- Written to be safe even if init() failed halfway, because the bag still calls destroy() in that case.
	self.Destroyed = true

	if self.Trove then
		self.Trove:Clean()
	end

	if self.Pending then
		for _, PendingValue in self.Pending do
			PendingValue:cancel()
		end

		table.clear(self.Pending)
	end

	if self.Cache then
		table.clear(self.Cache)
	end
end

--// Public API //

function EconomyService.IsReady(self: EconomyService, PlayerValue: Player): boolean
	return self.Cache[PlayerValue] ~= nil
end

-- Resolves once the player's economy data is loaded.
function EconomyService.WaitForPlayer(self: EconomyService, PlayerValue: Player)
	if self.Cache[PlayerValue] then
		return Promise.resolve()
	end

	local PendingValue = self.Pending[PlayerValue]

	if PendingValue then
		return PendingValue
	end

	return Promise.reject(`{PlayerValue.Name} is not tracked by EconomyService.`)
end

function EconomyService.GetBalance(self: EconomyService, PlayerValue: Player, CurrencyValueValue: Currency): number
	return self:_getCurrencyValue(PlayerValue, CurrencyValueValue)()
end

function EconomyService.CanAfford(
	self: EconomyService,
	PlayerValue: Player,
	CurrencyValueValue: Currency,
	Amount: number
): boolean
	return EconomyRules.CanAfford(self:GetBalance(PlayerValue, CurrencyValueValue), Amount)
end

-- Returns (success, errorMessage). Expected failures don't throw.
function EconomyService.AddBalance(
	self: EconomyService,
	PlayerValue: Player,
	CurrencyValueValue: Currency,
	Amount: number
): (boolean, string?)
	local CurrencyValueValueValue = self:_getCurrencyValue(PlayerValue, CurrencyValueValue)
	local NewBalance, Reason = EconomyRules.Add(CurrencyValueValueValue(), Amount, GetConfig(CurrencyValueValue))

	if NewBalance == nil then
		return false, Reason
	end

	CurrencyValueValueValue(NewBalance)

	return true, nil
end

-- Atomic check + subtract, so no separate CanAfford call is needed.
function EconomyService.SubtractBalance(
	self: EconomyService,
	PlayerValue: Player,
	CurrencyValueValue: Currency,
	Amount: number
): (boolean, string?)
	local CurrencyValueValueValue = self:_getCurrencyValue(PlayerValue, CurrencyValueValue)
	local NewBalance, Reason = EconomyRules.Subtract(CurrencyValueValueValue(), Amount, GetConfig(CurrencyValueValue))

	if NewBalance == nil then
		return false, Reason
	end

	CurrencyValueValueValue(NewBalance)

	return true, nil
end

function EconomyService.SetBalance(
	self: EconomyService,
	PlayerValue: Player,
	CurrencyValueValue: Currency,
	Amount: number
): (boolean, string?)
	local CurrencyValueValueValue = self:_getCurrencyValue(PlayerValue, CurrencyValueValue)
	local NewBalance, Reason = EconomyRules.Set(Amount, GetConfig(CurrencyValueValue))

	if NewBalance == nil then
		return false, Reason
	end

	CurrencyValueValueValue(NewBalance)

	return true, nil
end

--// Private //

function EconomyService._getCurrencyValue(
	self: EconomyService,
	PlayerValue: Player,
	CurrencyValueValue: Currency
): CurrencyValue
	GetConfig(CurrencyValueValue)

	local PlayerCacheValue = self.Cache[PlayerValue]

	assert(PlayerCacheValue, `Economy data not ready for {PlayerValue.Name}. Use WaitForPlayer first.`)

	local CurrencyValueValueValue = PlayerCacheValue.Currencies[CurrencyValueValue]

	assert(CurrencyValueValueValue, `Missing currency accessor for {CurrencyValueValue}`)

	return CurrencyValueValueValue
end

function EconomyService._initializePlayer(self: EconomyService, PlayerValue: Player)
	if self.Cache[PlayerValue] then
		return Promise.resolve()
	end

	if self.Pending[PlayerValue] then
		return self.Pending[PlayerValue]
	end

	local PromiseValue = Promise.defer(function()
		local Data = self.PlayerData:WaitForData(PlayerValue)

		-- The player left, or the service was destroyed, while we were waiting: don't create a stale cache.
		if self.Destroyed or PlayerValue.Parent == nil then
			return
		end

		assert(Data ~= nil, `Data failed to load for {PlayerValue.Name}`)

		local CurrenciesValue: { [Currency]: CurrencyValue } = {}

		-- Data is a DataService Value wrapper: call a field to read it, call it with an argument to write.
		for CurrencyValueValue in EconomyConfig do
			CurrenciesValue[CurrencyValueValue :: Currency] = function(NewValue: number?): any
				if NewValue == nil then
					return Data[CurrencyValueValue]()
				end

				Data[CurrencyValueValue](NewValue)
				return nil
			end :: any
		end

		self.Cache[PlayerValue] = { Currencies = CurrenciesValue }
	end)

	self.Pending[PlayerValue] = PromiseValue

	PromiseValue:finally(function()
		self.Pending[PlayerValue] = nil
	end)

	return PromiseValue
end

function EconomyService._initializeAndWarn(self: EconomyService, PlayerValue: Player)
	return self:_initializePlayer(PlayerValue):catch(function(Err)
		warn(`[EconomyService] {Err}`)
	end)
end

function EconomyService._cleanupPlayer(self: EconomyService, PlayerValue: Player)
	self.Cache[PlayerValue] = nil
	self.Pending[PlayerValue] = nil
end

return table.freeze(EconomyService)

--[[
	Usage (from another service, after getting it in init):
		self.Economy = bag:GetService(EconomyService)

		self.Economy:AddBalance(player, "coins", 500)
		self.Economy:SubtractBalance(player, "coins", 100)

		local balance = self.Economy:GetBalance(player, "coins")

		if self.Economy:CanAfford(player, "coins", 200) then
			self.Economy:SubtractBalance(player, "coins", 200)
		end
]]
