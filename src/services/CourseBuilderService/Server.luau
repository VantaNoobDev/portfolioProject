--!strict
--[[
	CourseBuilderService
	--------------------
	Builds a small playable course if the place has none (no part tagged CourseStart),
	so a fresh `rojo build` can be played. A hand-made course in Studio always wins.
]]

const CollectionService = game:GetService("CollectionService")
const Players = game:GetService("Players")

-- Platform centres. Gaps are small enough to clear without any unlock.
const PADS = {
	{ Position = Vector3.new(0, 10, -24), Tag = "CourseStart" },
	{ Position = Vector3.new(0, 11, -48), Tag = "CourseCheckpoint" },
	{ Position = Vector3.new(14, 13, -68), Tag = "CourseCheckpoint" },
	{ Position = Vector3.new(36, 15, -68), Tag = "CourseCheckpoint" },
	{ Position = Vector3.new(58, 15, -68), Tag = "CourseFinish" },
}

const CourseBuilderService = {}

local function makePart(Parent: Instance, Size: Vector3, Position: Vector3, Color: Color3): Part
	const Pad = Instance.new("Part")
	Pad.Anchored = true
	Pad.Size = Size
	Pad.Position = Position
	Pad.Color = Color
	Pad.Parent = Parent
	return Pad
end

function CourseBuilderService.start(self: any)
	if #CollectionService:GetTagged("CourseStart") > 0 then
		return
	end

	const Folder = Instance.new("Folder")
	Folder.Name = "DefaultCourse"
	Folder.Parent = workspace
	self.Folder = Folder

	const Spawn = Instance.new("SpawnLocation")
	Spawn.Anchored = true
	Spawn.Size = Vector3.new(14, 1, 14)
	Spawn.Position = Vector3.new(0, 10, 0)
	Spawn.Parent = Folder

	local Order = 0
	for _, Info in PADS do
		const Pad = makePart(Folder, Vector3.new(14, 1, 14), Info.Position, Color3.fromRGB(80, 120, 255))
		if Info.Tag == "CourseCheckpoint" then
			Order += 1
			Pad:SetAttribute("Order", Order)
		end
		CollectionService:AddTag(Pad, Info.Tag)
	end

	-- Falling resets the player instead of leaving them falling for a long time.
	const Floor = makePart(Folder, Vector3.new(512, 1, 512), Vector3.new(0, -30, -40), Color3.new(0.6, 0.1, 0.1))
	Floor.Touched:Connect(function(Hit: BasePart)
		const Character = Hit.Parent
		if not Character or not Character:IsA("Model") or not Players:GetPlayerFromCharacter(Character) then
			return
		end
		const Humanoid = Character:FindFirstChildOfClass("Humanoid")
		if Humanoid then
			Humanoid.Health = 0
		end
	end)

	-- Players who spawned before the course existed are moved onto it.
	for _, Player in Players:GetPlayers() do
		if Player.Character then
			Player.Character:PivotTo(Spawn.CFrame + Vector3.yAxis * 4)
		end
	end
end

function CourseBuilderService.destroy(self: any)
	if self.Folder then
		self.Folder:Destroy()
	end
end

return table.freeze(CourseBuilderService)
