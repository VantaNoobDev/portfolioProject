--!nonstrict
local NumberUtil = require("../../src/modules/NumberUtil")

return function(test, expect)
	test("formats with commas", function()
		expect(NumberUtil.FormatWithCommas(1234567.89), "1,234,567")
	end)
	test("the sprint curve rises towards the max", function()
		expect(NumberUtil.LoopSigmoid(1, 24, 32), 24)
		expect(NumberUtil.LoopSigmoid(50, 24, 32) > 31.9, true)
	end)
end
