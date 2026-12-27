--!strict
--!native

--[[
	CourseService
	-------------
	Server-timed course that pays coins.

	Tag parts in Studio:
		CourseStart, CourseFinish
		CourseCheckpoint  (number attribute "Order": 1, 2, 3...)

	Notes:
		- A run is cancelled by death, respawn or MAX_RUN_TIME.
		- Runs faster than MIN_RUN_TIME are discarded (teleporting).
		- A misnumbered course can't be finished; a warning says why.
]]

const CollectionService = game:GetService("CollectionService")
const Players = game:GetService("Players")

const CourseRules = require("@game/ReplicatedStorage/Shared/Modules/CourseRules")
const CourseConfig = require("@game/ReplicatedStorage/Shared/Config/CourseConfig")
const Network = require("@game/ReplicatedStorage/Network/UnlockPackets")
const UnlockService = require("@game/ServerScriptService/Services/UnlockService/UnlockServiceServer")

--// Types

export type Medal = "Gold" | "Silver" | "Bronze" | "Finish"

type Run = {
	Started: number,
	Next: number,
	Character: Model,
	-- The last pad accepted, and when.
	Pad: BasePart,
	PadTime: number,
}

type TouchCallback = (Player: Player, Part: BasePart, Character: Model) -> ()

type Fields = {
	Unlocks: any,
	Runs: { [Player]: Run },
	LastReward: { [Player]: number },
	Connections: { RBXScriptConnection },
}

--// Constants

const MIN_RUN_TIME = 3
const MAX_RUN_TIME = 600

--// Internal helpers

local function getMedal(Time: number): Medal
	if Time <= CourseConfig.Gold then
		return "Gold"
	elseif Time <= CourseConfig.Silver then
		return "Silver"
	elseif Time <= CourseConfig.Bronze then
		return "Bronze"
	end
	return "Finish"
end

-- Number of checkpoints, or nil if their Order values aren't exactly 1..n.
local function countCheckpoints(): number?
	const Parts = CollectionService:GetTagged("CourseCheckpoint")
	const Seen: { [number]: boolean } = {}

	for _, Part in Parts do
		const Order = Part:GetAttribute("Order")
		if type(Order) ~= "number" or Order % 1 ~= 0 or Order < 1 or Order > #Parts or Seen[Order] then
			return nil
		end
		Seen[Order] = true
	end

	return #Parts
end

-- Could the player honestly have got from the last pad to this one already?
local function reachedHonestly(Current: Run, Pad: BasePart): boolean
	const Reach = (Current.Pad.Size.Magnitude + Pad.Size.Magnitude) / 2 + 4
	const Distance = (Pad.Position - Current.Pad.Position).Magnitude
	return CourseRules.IsPlausible(os.clock() - Current.PadTime, Distance, Reach, CourseConfig.MaxLegitSpeed)
end

--// Service

const CourseService = {}

type CourseService = typeof(setmetatable({} :: Fields, { __index = CourseService }))

--// Lifecycle

function CourseService.init(self: CourseService, Bag: any)
	self.Unlocks = Bag:GetService(UnlockService)
	self.Runs = {}
	self.LastReward = {}
	self.Connections = {}
end

function CourseService.start(self: CourseService)
	self:_onTouch("CourseStart", function(Player, Part, Character)
		const Now = os.clock()
		self.Runs[Player] = { Started = Now, Next = 1, Character = Character, Pad = Part, PadTime = Now }
	end)

	self:_onTouch("CourseCheckpoint", function(Player, Part, Character)
		const Current = self.Runs[Player]
		if Current and Current.Character == Character and Part:GetAttribute("Order") == Current.Next then
			-- A pad reached too fast ends the run.
			if not reachedHonestly(Current, Part) then
				self.Runs[Player] = nil
				return
			end
			Current.Next += 1
			Current.Pad, Current.PadTime = Part, os.clock()
		end
	end)

	self:_onTouch("CourseFinish", function(Player, Part, Character)
		self:_finish(Player, Part, Character)
	end)

	table.insert(
		self.Connections,
		Players.PlayerRemoving:Connect(function(Player)
			self.Runs[Player] = nil
			self.LastReward[Player] = nil
		end)
	)
end

function CourseService.destroy(self: CourseService)
	if not self.Connections then
		self.Connections = {}
	end

	for _, Connection in self.Connections do
		Connection:Disconnect()
	end
end

--// Private

function CourseService._onTouch(self: CourseService, Tag: string, Callback: TouchCallback)
	const Bound: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

	local function bind(Part: Instance)
		if not Part:IsA("BasePart") or Bound[Part] then
			return
		end
		Bound[Part] = true

		table.insert(
			self.Connections,
			Part.Touched:Connect(function(Hit: BasePart)
				const Character = Hit.Parent
				if not Character or not Character:IsA("Model") then
					return
				end

				const Player = Players:GetPlayerFromCharacter(Character)
				const Humanoid = Character:FindFirstChildOfClass("Humanoid")

				if Player and Humanoid and Humanoid.Health > 0 and CollectionService:HasTag(Part, Tag) then
					Callback(Player, Part, Character)
				end
			end)
		)
	end

	table.insert(self.Connections, CollectionService:GetInstanceAddedSignal(Tag):Connect(bind))

	for _, Part in CollectionService:GetTagged(Tag) do
		bind(Part)
	end
end

function CourseService._finish(self: CourseService, Player: Player, Finish: BasePart, Character: Model)
	const Current = self.Runs[Player]
	if not Current or Current.Character ~= Character then
		return
	end

	const Total = countCheckpoints()
	if not Total then
		warn("[CourseService] CourseCheckpoint Order values must be 1..n with no gaps or repeats")
		return
	end

	if Current.Next <= Total then
		return
	end

	-- Cleared first: Touched fires many times.
	self.Runs[Player] = nil

	const Time = os.clock() - Current.Started
	if Time < MIN_RUN_TIME or Time > MAX_RUN_TIME then
		return
	end

	if not reachedHonestly(Current, Finish) then
		return
	end

	const Now = os.clock()
	if not CourseRules.CanReward(Now, self.LastReward[Player], CourseConfig.RewardCooldown) then
		Network.packets.Notice.sendTo(string.format("%.2fs (reward on cooldown)", Time), Player)
		return
	end

	const Earned = getMedal(Time)
	const Amount = (CourseConfig.Rewards :: any)[Earned]

	if self.Unlocks:Reward(Player, Amount) then
		self.LastReward[Player] = Now
		Network.packets.Notice.sendTo(string.format("%s: %.2fs (+%d coins)", Earned :: string, Time, Amount), Player)
	end
end

return table.freeze(CourseService)
