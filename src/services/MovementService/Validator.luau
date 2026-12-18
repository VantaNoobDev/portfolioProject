--!strict
--!native

--[[
	MovementValidator (server anticheat)
	------------------------------------
	The server can't see a client's WalkSpeed, but the character's position does replicate, and every kind of
	speed hack (changed WalkSpeed, fake velocity, CFrame stepping) has to show up as the character covering more
	ground than the rules allow. So: every CHECK_INTERVAL seconds, measure how far each character moved
	horizontally and compare it with the farthest it could legally have gone.

	  allowed = (MaxSprintSpeed * elapsed + dashBonus) * TOLERANCE
	  dashBonus = DashSpeed * DashDuration, only if the player dashed during this window

	Position is used instead of AssemblyLinearVelocity because velocity is also client-reported and easy to fake.
	Violations rubber-band the player back; MAX_STRIKES violations (clean checks heal a strike) kick them.
]]

--// Services //
const Players = game:GetService("Players")
const RunService = game:GetService("RunService")

--// Modules //
const MovementService = require("@game/ServerScriptService/Services/MovementService/MovementServiceServer")
const Config = require("@game/ReplicatedStorage/Shared/Config/MovementConfig")

--// Constants //
const CHECK_INTERVAL = 1
const TOLERANCE = 1.5 -- covers lag: position updates arrive in bursts, so a single window can look fast
const MAX_STRIKES = 3

--// Types //
type Sample = {
	Character: Model,
	Position: Vector3,
	CFrame: CFrame,
	Time: number,
	Strikes: number,
}

--// State //
const _samples = {} :: { [Player]: Sample }
const _lastDash = {} :: { [Player]: number }
const _connections = {} :: { RBXScriptConnection }
local _movement: any = nil

const function check(Player: Player, Now: number)
	const Character = Player.Character
	const Root = Character and Character:FindFirstChild("HumanoidRootPart")

	if not Character or not Root or not Root:IsA("BasePart") then
		_samples[Player] = nil
		return
	end

	const Previous = _samples[Player]
	const Current: Sample = {
		Character = Character,
		Position = Root.Position,
		CFrame = Root.CFrame,
		Time = Now,
		Strikes = 0,
	}

	_samples[Player] = Current

	-- First sample, or a new character (respawn): there's nothing valid to compare against.
	if not Previous or Previous.Character ~= Character then
		return
	end

	Current.Strikes = Previous.Strikes

	const Elapsed = Now - Previous.Time
	const Delta = Root.Position - Previous.Position
	-- Horizontal only: falling, jumping and being launched are all legitimately fast on the Y axis.
	const Horizontal = Vector3.new(Delta.X, 0, Delta.Z).Magnitude

	local Allowed = Config.MaxSprintSpeed * Elapsed
	const DashedAt = _lastDash[Player]

	if DashedAt and DashedAt >= Previous.Time - Config.DashDuration then
		Allowed += Config.DashSpeed * Config.DashDuration
	end

	Allowed *= TOLERANCE

	if Horizontal <= Allowed then
		Current.Strikes = math.max(0, Current.Strikes - 1)
		return
	end

	Current.Strikes += 1

	if Current.Strikes >= MAX_STRIKES then
		Player:Kick("Suspicious movement detected.")
		return
	end

	-- Rubber-band: put them back where they were last check, and use that as the new baseline.
	Character:PivotTo(Previous.CFrame)
	Current.Position = Previous.Position
	Current.CFrame = Previous.CFrame
end

const Validator = {}

-- Call this from your own code right after teleporting a player (checkpoints, course resets),
-- or the jump will be read as a speed hack.
function Validator.resetBaseline(Player: Player)
	_samples[Player] = nil
end

-- Depending on MovementService through the bag guarantees it is initialized before this service.
function Validator.init(_self: any, bag: any)
	_movement = bag:GetService(MovementService)
end

function Validator.start()
	table.insert(
		_connections,
		_movement.DashStarted:Connect(function(Player: Player)
			_lastDash[Player] = os.clock()
		end)
	)

	local Accumulator = 0

	table.insert(
		_connections,
		RunService.Heartbeat:Connect(function(DeltaTime: number)
			Accumulator += DeltaTime

			if Accumulator < CHECK_INTERVAL then
				return
			end

			Accumulator = 0

			const Now = os.clock()

			for _, Player in Players:GetPlayers() do
				check(Player, Now)
			end
		end)
	)

	table.insert(
		_connections,
		Players.PlayerRemoving:Connect(function(Player: Player)
			_samples[Player] = nil
			_lastDash[Player] = nil
		end)
	)
end

function Validator.destroy()
	for _, Connection in _connections do
		Connection:Disconnect()
	end

	table.clear(_connections)
end

return table.freeze(Validator)
