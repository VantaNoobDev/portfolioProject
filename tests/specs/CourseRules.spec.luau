--!nonstrict
local CourseRules = require("../../src/modules/CourseRules")

return function(test, expect)
	test("a teleport is too fast", function()
		expect(CourseRules.IsPlausible(0.1, 500, 20, 50), false)
	end)
	test("an honest run passes", function()
		expect(CourseRules.IsPlausible(10, 500, 20, 50), true)
	end)
	test("touching pads need no time", function()
		expect(CourseRules.MinSegmentTime(10, 20, 50), 0)
	end)
	test("rewards respect the cooldown", function()
		expect(CourseRules.CanReward(100, nil, 20), true)
		expect(CourseRules.CanReward(110, 100, 20), false)
		expect(CourseRules.CanReward(120, 100, 20), true)
	end)
end
