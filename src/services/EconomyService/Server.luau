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
type CurrencyAccessor = (() -> number) & ((number) -> ())

type PlayerCache = {
	Currencies: { [Currency]: CurrencyAccessor },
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

local function GetConfig(CurrencyName: Currency): CurrencyConfig
	local Config = EconomyConfig[CurrencyName]

	assert(Config, `Invalid currency: {CurrencyName}`)

	return Config
end

--// Service //

local EconomyService = {}

type EconomyService = typeof(setmetatable({} :: Fields, { __index = EconomyService }))

function EconomyService.init(self: EconomyService, Bag: any)
	return Promise.new(function(Resolve, _reject)
		local PlayerData = self.PlayerData
		if not PlayerData then
			PlayerData = Bag:GetService(PlayerDataService)
		end

		self.PlayerData = PlayerData
		self.Trove = Trove.new()
		self.Cache = setmetatable({}, { __mode = "k" }) :: any
		self.Pending = setmetatable({}, { __mode = "k" }) :: any
		self.Destroyed = false

		Resolve()
	end)
end

function EconomyService.start(self: EconomyService)
	self.Trove:Connect(Players.PlayerAdded, function(Player: Player)
		self:_initializeAndWarn(Player)
	end)

	self.Trove:Add(self.PlayerData:OnPlayerRemoving(function(Player: Player)
		self:_cleanupPlayer(Player)
	end))

	-- Players who joined before start(). Not awaited: one slow data load must not hold up other services.
	-- Use WaitForPlayer to wait for a specific player.
	for _, Player in Players:GetPlayers() do
		self:_initializeAndWarn(Player)
	end
end

function EconomyService.destroy(self: EconomyService)
	-- Written to be safe even if init() failed halfway, because the bag still calls destroy() in that case.
	self.Destroyed = true

	if self.Trove then
		self.Trove:Clean()
	end

	if self.Pending then
		for _, Pending in self.Pending do
			Pending:cancel()
		end

		table.clear(self.Pending)
	end

	if self.Cache then
		table.clear(self.Cache)
	end
end

--// Public API //

function EconomyService.IsReady(self: EconomyService, Player: Player): boolean
	return self.Cache[Player] ~= nil
end

-- Resolves once the player's economy data is loaded.
function EconomyService.WaitForPlayer(self: EconomyService, Player: Player): any
	if self.Cache[Player] then
		return Promise.resolve()
	end

	local Pending = self.Pending[Player]

	if Pending then
		return Pending
	end

	return Promise.reject(`{Player.Name} is not tracked by EconomyService.`)
end

function EconomyService.GetBalance(self: EconomyService, Player: Player, CurrencyName: Currency): number
	return self:_getCurrencyValue(Player, CurrencyName)()
end

function EconomyService.CanAfford(
	self: EconomyService,
	Player: Player,
	CurrencyName: Currency,
	Amount: number
): boolean
	return EconomyRules.CanAfford(self:GetBalance(Player, CurrencyName), Amount)
end

-- Returns (success, errorMessage). Expected failures don't throw.
function EconomyService.AddBalance(
	self: EconomyService,
	Player: Player,
	CurrencyName: Currency,
	Amount: number
): (boolean, string?)
	local Accessor = self:_getCurrencyValue(Player, CurrencyName)
	local NewBalance, Reason = EconomyRules.Add(Accessor(), Amount, GetConfig(CurrencyName))

	if NewBalance == nil then
		return false, Reason
	end

	Accessor(NewBalance)

	return true, nil
end

-- Atomic check + subtract, so no separate CanAfford call is needed.
function EconomyService.SubtractBalance(
	self: EconomyService,
	Player: Player,
	CurrencyName: Currency,
	Amount: number
): (boolean, string?)
	local Accessor = self:_getCurrencyValue(Player, CurrencyName)
	local NewBalance, Reason = EconomyRules.Subtract(Accessor(), Amount, GetConfig(CurrencyName))

	if NewBalance == nil then
		return false, Reason
	end

	Accessor(NewBalance)

	return true, nil
end

function EconomyService.SetBalance(
	self: EconomyService,
	Player: Player,
	CurrencyName: Currency,
	Amount: number
): (boolean, string?)
	local Accessor = self:_getCurrencyValue(Player, CurrencyName)
	local NewBalance, Reason = EconomyRules.Set(Amount, GetConfig(CurrencyName))

	if NewBalance == nil then
		return false, Reason
	end

	Accessor(NewBalance)

	return true, nil
end

--// Private //

function EconomyService._getCurrencyValue(
	self: EconomyService,
	Player: Player,
	CurrencyName: Currency
): CurrencyAccessor
	GetConfig(CurrencyName)

	local Cache = self.Cache[Player]

	assert(Cache, `Economy data not ready for {Player.Name}. Use WaitForPlayer first.`)

	local Accessor = Cache.Currencies[CurrencyName]

	assert(Accessor, `Missing currency accessor for {CurrencyName}`)

	return Accessor
end

function EconomyService._initializePlayer(self: EconomyService, Player: Player): any
	if self.Cache[Player] then
		return Promise.resolve()
	end

	if self.Pending[Player] then
		return self.Pending[Player]
	end

	local Request: any = (Promise :: any).defer(function()
		local Data = self.PlayerData:WaitForData(Player)

		-- The player left, or the service was destroyed, while we were waiting: don't create a stale cache.
		if self.Destroyed or Player.Parent == nil then
			return
		end

		assert(Data ~= nil, `Data failed to load for {Player.Name}`)

		local Currencies: { [Currency]: CurrencyAccessor } = {}

		-- Data is a DataService Value wrapper: call a field to read it, call it with an argument to write.
		for CurrencyName in EconomyConfig do
			const Accessor: any = function(NewValue: number?): any
				if NewValue == nil then
					return Data[CurrencyName]()
				end

				Data[CurrencyName](NewValue)
				return nil
			end
			Currencies[CurrencyName :: Currency] = Accessor
		end

		self.Cache[Player] = { Currencies = Currencies }
	end)

	self.Pending[Player] = Request

	Request:finally(function()
		self.Pending[Player] = nil
	end)

	return Request
end

function EconomyService._initializeAndWarn(self: EconomyService, Player: Player)
	return self:_initializePlayer(Player):catch(function(Err)
		warn(`[EconomyService] {Err}`)
	end)
end

function EconomyService._cleanupPlayer(self: EconomyService, Player: Player)
	self.Cache[Player] = nil
	self.Pending[Player] = nil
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
