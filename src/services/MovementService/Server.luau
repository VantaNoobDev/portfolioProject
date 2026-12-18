--!strict
--!native

--[[
	MovementService (server)
	------------------------
	Owns the *rules* of movement, not the physics. It answers one question: "is this player allowed to be
	sprinting / crouching / dashing right now?" It does that with one state machine per mechanic per player,
	and announces every change through signals. It never touches Humanoid.WalkSpeed or creates constraints;
	MovementController listens to the signals and does that. Splitting rules from effects means you can change
	how a dash looks without touching the code that decides whether a dash is legal.

	Lifecycle (ServiceBag):
	  init  -> nothing to set up
	  start -> connect packet listeners and player events (runs after every service has finished init)
]]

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
const Config = require("@game/ReplicatedStorage/Shared/Config/MovementConfig")

--// Types //
type StateMachineLike = {
	Start: (self: any, ...any) -> (),
	Transition: (self: any, To: string, ...any) -> boolean,
	Is: (self: any, Target: string) -> boolean,
	Destroy: (self: any) -> (),
}

type SignalLike<T...> = {
	Connect: (self: SignalLike<T...>, Callback: (T...) -> ()) -> any,
	Once: (self: SignalLike<T...>, Callback: (T...) -> ()) -> any,
	Fire: (self: SignalLike<T...>, T...) -> (),
	Wait: (self: SignalLike<T...>) -> T...,
}

type PlayerRuntime = {
	SprintStates: StateMachineLike,
	CrouchStates: StateMachineLike,
	DashStates: StateMachineLike,
	Trove: any, -- everything that must be cleaned up when the player leaves
}

--// Service //
const Server = {
	SprintStarted = Signal.new() :: SignalLike<Player>,
	SprintEnded = Signal.new() :: SignalLike<Player>,

	CrouchStarted = Signal.new() :: SignalLike<Player>,
	CrouchEnded = Signal.new() :: SignalLike<Player>,

	DashStarted = Signal.new() :: SignalLike<Player>,
	DashEnded = Signal.new() :: SignalLike<Player>, -- fires when the dash itself is over (cooldown still running)
}

-- One runtime per player. Plain table: removePlayer cleans it explicitly, so weak keys would add nothing.
const _runtimes = {} :: { [Player]: PlayerRuntime }
const _trove = Trove.new()

const _sprintLimiter = RateLimiter.new(Utils.SPRINT_RATE_LIMIT, Utils.SPRINT_RATE_REFILL)
const _crouchLimiter = RateLimiter.new(Utils.CROUCH_RATE_LIMIT, Utils.CROUCH_RATE_REFILL)
const _dashLimiter = RateLimiter.new(Utils.DASH_RATE_LIMIT, Utils.DASH_RATE_REFILL)

--// Runtime //
const function createRuntime(Player: Player): PlayerRuntime
	-- Some state machines run OnEnter for their initial state when started. We don't want a "sprint ended" signal
	-- for a player who never sprinted, so signals only fire once the runtime is fully built.
	local Armed = false

	const function fire(Event: SignalLike<Player>)
		if Armed then
			Event:Fire(Player)
		end
	end

	const SprintStates = StateMachine.new({
		Initial = "NoSprint",

		States = {
			NoSprint = {
				Transitions = { "Sprinting" },

				OnEnter = function()
					fire(Server.SprintEnded)
				end,
			},

			Sprinting = {
				Transitions = { "NoSprint" },

				OnEnter = function()
					fire(Server.SprintStarted)
				end,
			},
		},
	})

	const CrouchStates = StateMachine.new({
		Initial = "NoCrouch",

		States = {
			NoCrouch = {
				Transitions = { "Crouching" },

				OnEnter = function()
					fire(Server.CrouchEnded)
				end,
			},

			Crouching = {
				Transitions = { "NoCrouch" },

				OnEnter = function()
					fire(Server.CrouchStarted)
				end,
			},
		},
	})

	-- NoDash -> Dashing -> Recovering -> NoDash. The two timeouts drive the whole cycle, so the server never
	-- needs a task.delay of its own and a dash can never get stuck "on".
	const DashStates = StateMachine.new({
		Initial = "NoDash",

		States = {
			NoDash = {
				Transitions = { "Dashing" },
			},

			Dashing = {
				Transitions = { "Recovering" },

				OnEnter = function()
					fire(Server.DashStarted)
				end,

				Timeout = {
					Duration = Config.DashDuration,
					To = "Recovering",
				},
			},

			Recovering = {
				Transitions = { "NoDash" },

				OnEnter = function()
					fire(Server.DashEnded)
				end,

				Timeout = {
					Duration = Config.DashCooldown,
					To = "NoDash",
				},
			},
		},
	})

	SprintStates:Start()
	CrouchStates:Start()
	DashStates:Start()
	Armed = true

	const RuntimeTrove = Trove.new()
	RuntimeTrove:Add(function()
		SprintStates:Destroy()
		CrouchStates:Destroy()
		DashStates:Destroy()
	end)

	return {
		SprintStates = SprintStates,
		CrouchStates = CrouchStates,
		DashStates = DashStates,
		Trove = RuntimeTrove,
	}
end

const function cancelSprint(Runtime: PlayerRuntime)
	if Runtime.SprintStates:Is("Sprinting") then
		Runtime.SprintStates:Transition("NoSprint")
	end
end

const function cancelCrouch(Runtime: PlayerRuntime)
	if Runtime.CrouchStates:Is("Crouching") then
		Runtime.CrouchStates:Transition("NoCrouch")
	end
end

-- A new character starts with default speed, so a player who died mid-sprint must not stay "Sprinting" on the server.
const function resetStates(Runtime: PlayerRuntime)
	cancelSprint(Runtime)
	cancelCrouch(Runtime)
end

const function addPlayer(Player: Player)
	if _runtimes[Player] then
		return
	end

	const Runtime = createRuntime(Player)
	_runtimes[Player] = Runtime

	Runtime.Trove:Connect(Player.CharacterAdded, function()
		resetStates(Runtime)
	end)
end

const function removePlayer(Player: Player)
	const Runtime = _runtimes[Player]

	if Runtime then
		_runtimes[Player] = nil
		Runtime.Trove:Destroy()
	end

	_sprintLimiter:Remove(Player)
	_crouchLimiter:Remove(Player)
	_dashLimiter:Remove(Player)
end

--// Packet handlers //
-- ByteNet-style listeners receive (Data, Player). Player is nil-able in the type, so every handler checks it.
-- Handlers stay silent on rejection: anything a client can trigger must not be able to spam the server's output.

const function onSprint(_Data: any, Player: Player?)
	if not Player or not _sprintLimiter:Allow(Player) then
		return
	end

	const Runtime = _runtimes[Player]

	-- Can't sprint while crouching or dashing.
	if not Runtime or not Runtime.CrouchStates:Is("NoCrouch") or Runtime.DashStates:Is("Dashing") then
		return
	end

	-- Pressing sprint toggles it.
	Runtime.SprintStates:Transition(if Runtime.SprintStates:Is("Sprinting") then "NoSprint" else "Sprinting")
end

const function onCrouch(_Data: any, Player: Player?)
	if not Player or not _crouchLimiter:Allow(Player) then
		return
	end

	const Runtime = _runtimes[Player]

	if not Runtime or Runtime.DashStates:Is("Dashing") then
		return
	end

	-- Crouching cancels sprint and then proceeds (one key press, not two).
	cancelSprint(Runtime)

	Runtime.CrouchStates:Transition(if Runtime.CrouchStates:Is("Crouching") then "NoCrouch" else "Crouching")
end

const function onDash(_Data: any, Player: Player?)
	if not Player or not _dashLimiter:Allow(Player) then
		return
	end

	const Runtime = _runtimes[Player]

	-- Only NoDash accepts a dash, so the cooldown is enforced by the state machine itself.
	if not Runtime or not Runtime.DashStates:Is("NoDash") then
		return
	end

	cancelSprint(Runtime)
	cancelCrouch(Runtime)

	Runtime.DashStates:Transition("Dashing")
end

--// Public API (read-only; other systems must not poke the state machines directly) //

function Server.isSprinting(Player: Player): boolean
	const Runtime = _runtimes[Player]
	return Runtime ~= nil and Runtime.SprintStates:Is("Sprinting")
end

function Server.isCrouching(Player: Player): boolean
	const Runtime = _runtimes[Player]
	return Runtime ~= nil and Runtime.CrouchStates:Is("Crouching")
end

function Server.isDashing(Player: Player): boolean
	const Runtime = _runtimes[Player]
	return Runtime ~= nil and Runtime.DashStates:Is("Dashing")
end

--// Lifecycle //

function Server.init() end

function Server.start()
	Network.packets.AttemptSprint.listen(onSprint)
	Network.packets.AttemptCrouch.listen(onCrouch)
	Network.packets.AttemptDash.listen(onDash)

	_trove:Connect(Players.PlayerAdded, addPlayer)
	_trove:Connect(Players.PlayerRemoving, removePlayer)

	-- Players who joined before start() ran
	for _, Player in Players:GetPlayers() do
		addPlayer(Player)
	end
end

function Server.destroy()
	_trove:Destroy()

	for Player in _runtimes do
		removePlayer(Player)
	end
end

return table.freeze(Server)
