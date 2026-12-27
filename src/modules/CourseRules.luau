--!strict
--[[
	CourseRules
	-----------
	Pure checks for course runs. No Roblox APIs, so it runs under the plain `luau` CLI.
]]

const CourseRules = {}

-- Shortest honest time between two pads. Distance is centre to centre; Reach is how much of it
-- the pads themselves cover (a player can touch a pad at its near edge).
function CourseRules.MinSegmentTime(Distance: number, Reach: number, MaxSpeed: number): number
	return math.max(0, Distance - Reach) / MaxSpeed
end

function CourseRules.IsPlausible(Elapsed: number, Distance: number, Reach: number, MaxSpeed: number): boolean
	return Elapsed >= CourseRules.MinSegmentTime(Distance, Reach, MaxSpeed)
end

-- LastReward is nil for a player who was never paid.
function CourseRules.CanReward(Now: number, LastReward: number?, Cooldown: number): boolean
	return LastReward == nil or Now - LastReward >= Cooldown
end

return table.freeze(CourseRules)
