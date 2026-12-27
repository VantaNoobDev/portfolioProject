--!nonstrict
local EconomyRules = require("../../src/modules/EconomyRules")

return function(test, expect)
	local config = { MaxBalance = 100, AllowNegative = false }
	test("adds within the limit", function()
		expect(EconomyRules.Add(10, 5, config), 15)
		expect((EconomyRules.Add(99, 5, config)), nil)
	end)
	test("never goes negative", function()
		expect(EconomyRules.Subtract(10, 10, config), 0)
		expect((EconomyRules.Subtract(5, 10, config)), nil)
	end)
	test("rejects bad amounts", function()
		for _, amount in { 0, -1, 1.5, math.huge, 0 / 0 } do
			expect(pcall(EconomyRules.Add, 0, amount, config), false, tostring(amount))
		end
	end)
end
