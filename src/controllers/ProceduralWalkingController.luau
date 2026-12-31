--!strict
-- Server controller: procedural R6/R15 leg stepping layered over normal/custom animations.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local CONFIG = {
	StepHeight = 0.7,
	MinStepTime = 0.14,
	MaxStepTime = 0.32,
	Stride = 2.6,
	IdleThreshold = 0.3,
	MaxStepUp = 2, -- studs above the floor a foot may reach
	MaxStepDown = 1.8,
	MaxHipDrop = 1,
	SnapDistance = 7, -- teleports
	WeightSpeed = 8,
	IdleStartDelay = 0.2, -- seconds the character must remain still before procedural legs activate
}

type Leg = {
	side: number,
	homeOffset: Vector3, -- hip position in root space, computed once
	footHalf: number,
	-- R15
	ik: IKControl?,
	target: Attachment?,
	pole: Attachment?,
	-- R6
	motor: Motor6D?,
	weld: Weld?,
	posed: boolean, -- true while the weld has taken over from the motor
	lastC0: CFrame, -- last value written to the weld
	current: CFrame,
	from: CFrame,
	alpha: number, -- 1 = planted
	duration: number,
}

type Walker = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	hip: Motor6D?, -- nil on AnimationConstraint rigs
	hipC0: CFrame,
	legLength: number, -- R6 only; on R15 HipHeight already covers the legs
	drop: number,
	legs: { Leg },
	weight: number,
	baseWeight: number,
	idleTime: number,
	overrides: { [AnimationTrack]: number },
	trackConnections: { [AnimationTrack]: { RBXScriptConnection } },
	planted: boolean, -- false until the feet are replanted after moving
	connections: { RBXScriptConnection },
}

local Controller = {}
local walkers: { [Model]: Walker } = {}
local RAY_DOWN = Vector3.new(0, -(CONFIG.MaxStepUp + CONFIG.MaxStepDown + 0.5), 0)
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true

local function refreshFilter()
	local list: { Instance } = {}
	for character in walkers do
		table.insert(list, character)
	end
	rayParams.FilterDescendantsInstances = list
end

local function floorHeight(w: Walker): number
	return w.root.Position.Y - w.root.Size.Y / 2 - w.humanoid.HipHeight - w.legLength
end

local function footCFrame(rootCFrame: CFrame, floorY: number, leg: Leg, position: Vector3): CFrame
	local origin = Vector3.new(position.X, floorY + CONFIG.MaxStepUp + 0.5, position.Z)
	local hit = workspace:Raycast(origin, RAY_DOWN, rayParams)

	local ground = Vector3.new(position.X, floorY, position.Z)
	local normal = Vector3.yAxis
	if hit and hit.Normal.Y > 0.5 then
		ground, normal = hit.Position, hit.Normal
	end

	local forward = rootCFrame.LookVector
	local projected = forward - normal * forward:Dot(normal)
	if projected.Magnitude < 1e-4 then
		projected = Vector3.zAxis - normal * Vector3.zAxis:Dot(normal)
	end
	local look = projected.Unit
	return CFrame.fromMatrix(ground + normal * leg.footHalf, look:Cross(normal).Unit, normal)
end

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

local function createLeg(w: Walker, prefix: string, side: number): Leg?
	local upper = w.character:FindFirstChild(prefix .. "UpperLeg")
	local foot = w.character:FindFirstChild(prefix .. "Foot")
	if not (upper and foot and foot:IsA("BasePart")) then
		return nil
	end

	local target = Instance.new("Attachment")
	target.Name = `{w.character.Name}_{prefix}FootTarget`
	target.Parent = w.root

	local pole = Instance.new("Attachment")
	pole.Name = prefix .. "KneePole"
	pole.Position = Vector3.new(side * w.root.Size.X * 0.25, -1.5, -4)
	pole.Parent = w.root

	local ik = Instance.new("IKControl")
	ik.Name = prefix .. "ProceduralIK"
	ik.Type = Enum.IKControlType.Transform
	ik.ChainRoot = upper
	ik.EndEffector = foot
	ik.Target = target
	ik.Pole = pole
	ik.SmoothTime = 0
	ik.Weight = 0
	ik.Parent = w.humanoid

	local leg: Leg = {
		side = side,
		homeOffset = Vector3.new(side * w.root.Size.X * 0.25, 0, 0),
		footHalf = foot.Size.Y / 2,
		ik = ik,
		posed = false,
		lastC0 = CFrame.identity,
		target = target,
		pole = pole,
		current = foot.CFrame,
		from = foot.CFrame,
		alpha = 1,
		duration = CONFIG.MaxStepTime,
	}
	leg.current = footCFrame(w.root.CFrame, floorHeight(w), leg, w.root.CFrame * leg.homeOffset)
	target.WorldCFrame = leg.current
	return leg
end

local function createR6Leg(w: Walker, prefix: string, side: number): Leg?
	local torso = w.character:FindFirstChild("Torso")
	local motor = torso and torso:FindFirstChild(prefix .. " Hip")
	local part = w.character:FindFirstChild(prefix .. " Leg")
	if not (torso and torso:IsA("BasePart") and motor and motor:IsA("Motor6D") and part and part:IsA("BasePart")) then
		return nil
	end

	-- A disabled Weld that takes over from the Motor6D, so walk animations can't add to our pose
	local weld = Instance.new("Weld")
	weld.Name = prefix .. "ProceduralWeld"
	weld.Part0 = torso
	weld.Part1 = part
	weld.Enabled = false
	weld.Parent = torso

	local leg: Leg = {
		side = side,
		homeOffset = Vector3.new(side * w.root.Size.X * 0.25, 0, 0),
		footHalf = 0,
		motor = motor,
		weld = weld,
		posed = false,
		lastC0 = weld.C0,
		current = CFrame.identity,
		from = CFrame.identity,
		alpha = 1,
		duration = CONFIG.MaxStepTime,
	}
	leg.current = footCFrame(w.root.CFrame, floorHeight(w), leg, w.root.CFrame * leg.homeOffset)
	leg.from = leg.current
	return leg
end

local function poseR6(w: Walker, leg: Leg, motor: Motor6D, weld: Weld)
	local active = w.weight > 0.05
	if active then
		-- pivot at the hip, in torso space (torso lines up with the root at rest)
		local pivot = Vector3.new(leg.side * 0.5, -1, 0)
		local foot = w.root.CFrame:PointToObjectSpace(leg.current.Position) + Vector3.yAxis * w.drop
		local toFoot = foot - pivot
		-- R6 has no knee: slide the leg up into the torso instead
		local tuck = math.clamp(w.legLength - toFoot.Magnitude, 0, 1.2)
		local swing = CFrame.identity
		if toFoot.Magnitude > 0.1 then
			local direction = toFoot.Unit
			local pitch = math.asin(math.clamp(-direction.Z, -0.85, 0.85))
			local roll = math.asin(math.clamp(direction.X, -0.35, 0.35))
			swing = CFrame.Angles(pitch, 0, roll)
		end
		local posed = CFrame.new(pivot) * swing * CFrame.new(0, -w.legLength / 2 + tuck, 0)
		local rest = CFrame.new(leg.side * 0.5, -2, 0)
		local c0 = rest:Lerp(posed, w.weight)
		-- a planted foot gives the same pose every frame, and each write replicates
		if not c0:FuzzyEq(leg.lastC0, 1e-4) then
			leg.lastC0 = c0
			weld.C0 = c0
		end
	end
	-- only touch Enabled when the leg changes hands
	if active == leg.posed then
		return
	end
	leg.posed = active
	-- enable the replacement joint before disabling the other one
	if active then
		weld.Enabled = true
		motor.Enabled = false
	else
		motor.Enabled = true
		weld.Enabled = false
	end
end

local function update(w: Walker, dt: number)
	local velocity = w.root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	local speed = velocity.Magnitude
	local moving = speed > 0.5
	if moving then
		w.idleTime = 0
	else
		w.idleTime += dt
	end
	local idleReady = not moving and w.idleTime >= CONFIG.IdleStartDelay
	local state = w.humanoid:GetState()
	local airborne = state == Enum.HumanoidStateType.Jumping
		or state == Enum.HumanoidStateType.Freefall
		or state == Enum.HumanoidStateType.Climbing
		or state == Enum.HumanoidStateType.Swimming
		or w.humanoid.Sit

	-- Procedural leg control is disabled while moving and activates after a short idle delay.
	local goal = if airborne or not idleReady then 0 else w.baseWeight
	for _, multiplier in w.overrides do
		goal *= multiplier
	end
	-- Nothing to draw and nothing left to undo: skip the raycasts and joint writes
	if goal == 0 and w.weight == 0 and w.drop == 0 then
		w.planted = false
		return
	end
	w.weight += (goal - w.weight) * (1 - math.exp(-CONFIG.WeightSpeed * dt))
	if goal == 0 and w.weight < 0.001 then
		w.weight = 0 -- the writes below apply this once, then we early out
	end

	-- read once per character, reuse for both legs
	local rootCFrame = w.root.CFrame
	local floorY = floorHeight(w)

	local stepTime = math.clamp(CONFIG.Stride / math.max(speed, 0.1), CONFIG.MinStepTime, CONFIG.MaxStepTime)
	local swinging = false
	local bestLeg: Leg? = nil
	local bestDrift = CONFIG.IdleThreshold

	for _, leg in w.legs do
		local home = rootCFrame * leg.homeOffset
		local drift = flatDistance(leg.current.Position, home)

		-- follow the hips while the legs fade out, and replant when idle starts
		local stale = if idleReady then not w.planted else w.weight > 0.01

		if airborne or stale or drift > CONFIG.SnapDistance then
			leg.current = footCFrame(rootCFrame, floorY, leg, home)
			leg.alpha = 1
		elseif not idleReady then
			-- The animation is in control, so there is nothing to update.
		elseif leg.alpha < 1 then
			swinging = true
			leg.alpha = math.min(1, leg.alpha + dt / leg.duration)
			-- retarget mid-swing so turns and speed changes land correctly
			local remaining = (1 - leg.alpha) * leg.duration
			local goalCFrame = footCFrame(rootCFrame, floorY, leg, home + velocity * (remaining + leg.duration * 0.5))
			local rise = math.max(0, goalCFrame.Position.Y - leg.from.Position.Y)
			local lift = math.sin(leg.alpha * math.pi) * (CONFIG.StepHeight + rise * 0.5)
			leg.current = leg.from:Lerp(goalCFrame, leg.alpha) + Vector3.yAxis * lift
		else
			if drift > bestDrift then
				bestLeg, bestDrift = leg, drift
			end
		end
	end

	w.planted = idleReady

	-- only one foot leaves the ground at a time
	if bestLeg and not swinging then
		bestLeg.from = bestLeg.current
		bestLeg.alpha = 0
		bestLeg.duration = stepTime
	end

	local lowest = 0
	for _, leg in w.legs do
		if leg.target and leg.ik then
			leg.target.WorldCFrame = leg.current
			leg.ik.Weight = w.weight
		elseif leg.motor and leg.weld then
			poseR6(w, leg, leg.motor, leg.weld)
		end
		if leg.alpha >= 1 then
			lowest = math.min(lowest, leg.current.Position.Y - leg.footHalf - floorY)
		end
	end

	-- lower the pelvis so the downhill foot can reach (stairs, ramps)
	local wantedDrop = math.clamp(-lowest, 0, CONFIG.MaxHipDrop) * w.weight
	local drop = w.drop + (wantedDrop - w.drop) * (1 - math.exp(-10 * dt))
	if math.abs(wantedDrop - drop) < 0.005 then
		drop = wantedDrop -- settle exactly instead of stopping just short
	end
	if w.hip and drop ~= w.drop then
		w.drop = drop
		w.hip.C0 = w.hipC0 - Vector3.yAxis * drop
	end
end

local function unbindTrack(w: Walker, track: AnimationTrack)
	local connections = w.trackConnections[track]
	if connections then
		for _, connection in connections do
			connection:Disconnect()
		end
		w.trackConnections[track] = nil
	end
	w.overrides[track] = nil
end

function Controller.remove(character: Model)
	local w = walkers[character]
	if not w then
		return
	end
	walkers[character] = nil
	for _, connection in w.connections do
		connection:Disconnect()
	end
	for track in table.clone(w.trackConnections) do
		unbindTrack(w, track)
	end
	for _, leg in w.legs do
		if leg.motor then
			leg.motor.Enabled = true
		end
		if leg.ik then
			leg.ik:Destroy()
		end
		if leg.target then
			leg.target:Destroy()
		end
		if leg.pole then
			leg.pole:Destroy()
		end
		if leg.weld then
			leg.weld:Destroy()
		end
	end
	if w.hip then
		w.hip.C0 = w.hipC0
	end
	refreshFilter()
end

function Controller.add(character: Model): boolean
	if walkers[character] then
		return true
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		warn(`ProceduralWalk: {character:GetFullName()} has no Humanoid`)
		return false
	end

	-- wait for the rig to finish loading
	local isR6 = humanoid.RigType == Enum.HumanoidRigType.R6
	local names = if isR6
		then { "Torso", "Left Leg", "Right Leg" }
		else { "LowerTorso", "LeftUpperLeg", "LeftFoot", "RightUpperLeg", "RightFoot" }
	table.insert(names, "HumanoidRootPart")
	for _, name in names do
		if not character:WaitForChild(name, 5) then
			warn(`ProceduralWalk: {character:GetFullName()} is missing {name}`)
			return false
		end
	end
	if walkers[character] then
		return true -- added by another thread while we waited
	end
	-- died or left while we waited: nothing would ever remove it (DescendantAdded retries on re-entry)
	if humanoid.Health <= 0 or not character:IsDescendantOf(workspace) then
		return false
	end
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart

	-- Newer R15 avatars use AnimationConstraint, whose C0 is read-only, so only keep a real Motor6D
	local rootParent = character:FindFirstChild(if isR6 then "HumanoidRootPart" else "LowerTorso")
	local joint = rootParent and rootParent:FindFirstChild(if isR6 then "RootJoint" else "Root")
	local hip: Motor6D? = if joint and joint:IsA("Motor6D") then joint else nil

	local w: Walker = {
		character = character,
		humanoid = humanoid,
		root = root,
		hip = hip,
		hipC0 = if hip then hip.C0 else CFrame.identity,
		legLength = if isR6 then 2 else 0,
		drop = 0,
		legs = {},
		weight = 0,
		baseWeight = 1,
		idleTime = 0,
		overrides = {},
		trackConnections = {},
		planted = false,
		connections = {},
	}
	walkers[character] = w
	refreshFilter()

	for prefix, side in { Left = -1, Right = 1 } do
		local leg = if isR6
			then createR6Leg(w, prefix :: string, side :: number)
			else createLeg(w, prefix :: string, side :: number)
		if not leg then
			Controller.remove(character)
			return false
		end
		table.insert(w.legs, leg)
	end

	table.insert(
		w.connections,
		humanoid.Died:Connect(function()
			Controller.remove(character)
		end)
	)
	table.insert(
		w.connections,
		character.AncestryChanged:Connect(function()
			if not character:IsDescendantOf(workspace) then
				Controller.remove(character)
			end
		end)
	)
	return true
end

-- 0 = animation owns the legs, 1 = fully procedural
function Controller.setWeight(character: Model, weight: number)
	local w = walkers[character]
	if w then
		w.baseWeight = math.clamp(weight, 0, 1)
	end
end

-- Call after track:Play(). Applies `weight` while the track plays.
-- A "FeetWeight" animation event (parameter 0-1) can change it mid-animation.
function Controller.bindTrack(character: Model, track: AnimationTrack, weight: number)
	local w = walkers[character]
	if not w then
		return
	end
	unbindTrack(w, track) -- replaying a track must not stack connections
	w.overrides[track] = math.clamp(weight, 0, 1)

	w.trackConnections[track] = {
		track:GetMarkerReachedSignal("FeetWeight"):Connect(function(value: string)
			local number = tonumber(value)
			if number then
				w.overrides[track] = math.clamp(number, 0, 1)
			end
		end),
		track.Stopped:Once(function()
			unbindTrack(w, track)
		end),
	}
end

function Controller.init() end

local function tryAdd(instance: Instance)
	if not instance:IsA("Humanoid") then
		return
	end
	local model = instance.Parent
	if model and model:IsA("Model") then
		task.spawn(Controller.add, model)
	end
end

local started = false
local connections: { RBXScriptConnection } = {}
local playerConnections: { [Player]: { RBXScriptConnection } } = {}

local function unhookPlayer(player: Player)
	for _, connection in playerConnections[player] or {} do
		connection:Disconnect()
	end
	playerConnections[player] = nil
end

function Controller.start()
	if started then
		return
	end
	started = true

	table.insert(connections, workspace.DescendantAdded:Connect(tryAdd))
	for _, descendant in workspace:GetDescendants() do
		tryAdd(descendant)
	end

	-- Player characters may already exist or respawn after the controller starts.
	local function hookPlayer(player: Player)
		playerConnections[player] = {
			player.CharacterAdded:Connect(function(character: Model)
				task.spawn(Controller.add, character)
			end),
			player.CharacterRemoving:Connect(function(character: Model)
				Controller.remove(character)
			end),
		}
		if player.Character then
			task.spawn(Controller.add, player.Character)
		end
	end

	table.insert(connections, Players.PlayerAdded:Connect(hookPlayer))
	table.insert(connections, Players.PlayerRemoving:Connect(unhookPlayer))
	for _, player in Players:GetPlayers() do
		hookPlayer(player)
	end

	table.insert(
		connections,
		RunService.Heartbeat:Connect(function(dt: number)
			debug.profilebegin("ProceduralWalk")
			for _, w in walkers do
				update(w, dt)
			end
			debug.profileend()
		end)
	)
end

function Controller.destroy()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	for player in table.clone(playerConnections) do
		unhookPlayer(player)
	end
	for character in table.clone(walkers) do
		Controller.remove(character)
	end
	started = false
end

return Controller
