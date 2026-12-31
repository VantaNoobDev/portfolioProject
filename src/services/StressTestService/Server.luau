--!strict
--[[
	Studio-only stress test for ProceduralWalkingController.
	Set the number attribute "StressTestCount" on Workspace (e.g. 100), then press Play.
	The NPCs are anchored and spin in place: they count as idle, so their legs keep stepping.
]]
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")

local SPACING = 8
local HEIGHT = 500 -- far above the course
local TURN_SPEED = math.rad(120) -- per second
local REPORT_EVERY = 5

local Service = {}
local folder: Folder? = nil
local connection: RBXScriptConnection? = nil

local function run(count: number)
	local container = Instance.new("Folder")
	container.Name = "WalkStressTest"
	container.Parent = workspace
	folder = container

	local columns = math.ceil(math.sqrt(count))
	local size = columns * SPACING

	local floor = Instance.new("Part")
	floor.Anchored = true
	floor.Size = Vector3.new(size, 1, size)
	floor.Position = Vector3.new(0, HEIGHT, 0)
	floor.Parent = container

	local template =
		Players:CreateHumanoidModelFromDescriptionAsync(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
	local templateHumanoid = template:FindFirstChildOfClass("Humanoid") :: Humanoid
	templateHumanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	local templateRoot = template:FindFirstChild("HumanoidRootPart") :: BasePart
	templateRoot.Anchored = true

	local standHeight = HEIGHT + 0.5 + templateHumanoid.HipHeight + templateRoot.Size.Y / 2
	local roots: { BasePart } = {}

	for i = 0, count - 1 do
		local npc = template:Clone()
		npc.Name = `StressNPC{i + 1}`
		local x = (i % columns + 0.5) * SPACING - size / 2
		local z = (i // columns + 0.5) * SPACING - size / 2
		npc:PivotTo(CFrame.new(x, standHeight, z))
		npc.Parent = container -- the controller picks it up through DescendantAdded
		table.insert(roots, npc:FindFirstChild("HumanoidRootPart") :: BasePart)
		if i % 10 == 9 then
			task.wait()
		end
	end
	template:Destroy()
	print(`[StressTest] spawned {count} NPCs`)

	local elapsed, frames, total = 0, 0, 0
	connection = RunService.Heartbeat:Connect(function(dt: number)
		local turn = CFrame.Angles(0, TURN_SPEED * dt, 0)
		for _, root in roots do
			root.CFrame *= turn
		end

		elapsed += dt
		frames += 1
		total += Stats.HeartbeatTime
		if elapsed >= REPORT_EVERY then
			print(`[StressTest] {count} NPCs: avg heartbeat {string.format("%.2f", total / frames)} ms`)
			elapsed, frames, total = 0, 0, 0
		end
	end)
end

function Service.start()
	local count = workspace:GetAttribute("StressTestCount")
	if RunService:IsStudio() and type(count) == "number" and count >= 1 then
		task.spawn(run, math.floor(count))
	end
end

function Service.destroy()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	if folder then
		folder:Destroy()
		folder = nil
	end
end

run(0)

return Service
