--!strict
--!native

--// Services //
const Players = game:GetService("Players")

--// Packages //
const Signal = require("@game/ReplicatedStorage/Packages/Signal")
const Trove = require("@game/ReplicatedStorage/Packages/Trove")

--// Modules //
const StateMachine = require("@game/ReplicatedStorage/Shared/Modules/StateMachine")
const RateLimiter = require("@game/ReplicatedStorage/Shared/Modules/RateLimiter")
const Network = require("@game/ReplicatedStorage/Network/MovementPackets")
const Utils = require("@game/ReplicatedStorage/Shared/Services/MovementService/MovementServiceUtils")

--// Types //
type StateMachineLike = {
	Start: (self: any, ...any) -> (),
	Transition: (self: any, To: string, ...any) -> boolean,
	Is: (self: any, Target: string) -> boolean,
	Destroy: (self: any) -> (),
}

type PlayerRuntime = {
	SprintStates: StateMachineLike,
	CrouchStates: StateMachineLike,
	DashStates: StateMachineLike,
}

type SignalLike<T...> = {
	Connect: (self: SignalLike<T...>, Callback: (T...) -> ()) -> any,
	Once: (self: SignalLike<T...>, Callback: (T...) -> ()) -> any,
	Fire: (self: SignalLike<T...>, T...) -> (),
	Wait: (self: SignalLike<T...>) -> T...,
}

--// Service //
const Server = {
	SprintStarted = Signal.new() :: SignalLike<Player>,
	SprintEnded = Signal.new() :: SignalLike<Player>,

	CrouchStarted = Signal.new() :: SignalLike<Player>,
	CrouchEnded = Signal.new() :: SignalLike<Player>,

	-- A dash ends on its own after a timeout, so only a start signal is needed. --
	DashStarted = Signal.new() :: SignalLike<Player>,
}

-- One runtime per player. Cleaned up explicitly in removePlayer. --
const _runtimes = {} :: { [Player]: PlayerRuntime }

const _sprintLimiter = RateLimiter.new(Utils.SPRINT_RATE_LIMIT, Utils.SPRINT_RATE_REFILL)
const _crouchLimiter = RateLimiter.new(Utils.CROUCH_RATE_LIMIT, Utils.CROUCH_RATE_REFILL)
const _dashLimiter = RateLimiter.new(Utils.DASH_RATE_LIMIT, Utils.DASH_RATE_REFILL)

const function createRuntime(Player: Player): PlayerRuntime
	const SprintConfig: StateMachine.StateMachineConfig<string> = {
		Initial = "NoSprint",

		States = {
			NoSprint = {
				Transitions = { "Sprinting" },

				OnEnter = function()
					Server.SprintEnded:Fire(Player)
				end,
			},

			Sprinting = {
				Transitions = { "NoSprint" },

				OnEnter = function()
					Server.SprintStarted:Fire(Player)
				end,
			},
		},
	}
	const SprintStates = StateMachine.new(SprintConfig :: any)

	const CrouchConfig: StateMachine.StateMachineConfig<string> = {
		Initial = "NoCrouch",

		States = {
			NoCrouch = {
				Transitions = { "Crouching" },

				OnEnter = function()
					Server.CrouchEnded:Fire(Player)
				end,
			},

			Crouching = {
				Transitions = { "NoCrouch" },

				OnEnter = function()
					Server.CrouchStarted:Fire(Player)
				end,
			},
		},
	}
	const CrouchStates = StateMachine.new(CrouchConfig :: any)

	const DashConfig: StateMachine.StateMachineConfig<string> = {
		Initial = "NoDash",

		States = {
			NoDash = {
				Transitions = { "Dashing" },
			},

			Dashing = {
				Transitions = { "NoDash" },

				OnEnter = function()
					Server.DashStarted:Fire(Player)
				end,

				Timeout = {
					Duration = Utils.DASH_DURATION,
					To = "NoDash",
				},
			},
		},
	}
	const DashStates = StateMachine.new(DashConfig :: any)

	SprintStates:Start()
	CrouchStates:Start()
	DashStates:Start()

	return {
		SprintStates = SprintStates,
		CrouchStates = CrouchStates,
		DashStates = DashStates,
	}
end

const function destroyRuntime(Player: Player)
	const Runtime = _runtimes[Player]

	if Runtime then
		_runtimes[Player] = nil
		Runtime.SprintStates:Destroy()
		Runtime.CrouchStates:Destroy()
		Runtime.DashStates:Destroy()
	end
end

const function addPlayer(self: any, Player: Player)
	if _runtimes[Player] then
		return
	end

	_runtimes[Player] = createRuntime(Player)

	-- Fresh states on every respawn, so sprint or crouch doesn't carry over.
	self.CharacterConnections[Player] = Player.CharacterAdded:Connect(function()
		destroyRuntime(Player)
		_runtimes[Player] = createRuntime(Player)
	end)
end

const function removePlayer(self: any, Player: Player)
	destroyRuntime(Player)

	const Connection = self.CharacterConnections[Player]
	if Connection then
		Connection:Disconnect()
		self.CharacterConnections[Player] = nil
	end

	_sprintLimiter:Remove(Player)
	_crouchLimiter:Remove(Player)
	_dashLimiter:Remove(Player)
end

const function onSprint(_Data: any, Player: Player?)
	if not Player or not _sprintLimiter:Allow(Player) then
		return
	end

	const Runtime = _runtimes[Player]

	-- Can't sprint while crouching or dashing. --
	if not Runtime or not Runtime.CrouchStates:Is("NoCrouch") or not Runtime.DashStates:Is("NoDash") then
		return
	end

	-- Pressing sprint toggles it. --
	Runtime.SprintStates:Transition(if Runtime.SprintStates:Is("Sprinting") then "NoSprint" else "Sprinting")
end

const function onCrouch(_Data: any, Player: Player?)
	if not Player or not _crouchLimiter:Allow(Player) then
		return
	end

	const Runtime = _runtimes[Player]

	if not Runtime or not Runtime.DashStates:Is("NoDash") then
		return
	end

	-- Crouching cancels sprint and then proceeds. --
	if Runtime.SprintStates:Is("Sprinting") then
		Runtime.SprintStates:Transition("NoSprint")
	end

	Runtime.CrouchStates:Transition(if Runtime.CrouchStates:Is("Crouching") then "NoCrouch" else "Crouching")
end

const function onDash(_Data: any, Player: Player?)
	if not Player or not _dashLimiter:Allow(Player) then
		return
	end

	const Runtime = _runtimes[Player]

	if not Runtime or not Runtime.DashStates:Is("NoDash") then
		return
	end

	-- Dashing leaves sprint and crouch as they were. --
	Runtime.DashStates:Transition("Dashing")
end

function Server.init(self: any)
	self.Trove = Trove.new()
	self.CharacterConnections = {}
end

function Server.start(self: any)
	-- ByteNetMax has no unlisten; the handlers ignore players without a runtime, so they are inert after destroy().
	Network.packets.AttemptSprint.listen(onSprint)
	Network.packets.AttemptCrouch.listen(onCrouch)
	Network.packets.AttemptDash.listen(onDash)

	self.Trove:Connect(Players.PlayerAdded, function(Player: Player)
		addPlayer(self, Player)
	end)
	self.Trove:Connect(Players.PlayerRemoving, function(Player: Player)
		removePlayer(self, Player)
	end)

	for _, Player in Players:GetPlayers() do
		addPlayer(self, Player)
	end
end

function Server.destroy(self: any)
	if self.CharacterConnections then
		for Player in table.clone(self.CharacterConnections) do
			removePlayer(self, Player :: Player)
		end
	end

	if self.Trove then
		self.Trove:Clean()
	end
end

return table.freeze(Server)
