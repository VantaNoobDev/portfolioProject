--!nonstrict
local RateLimiter = require("../../src/modules/RateLimiter")

return function(test, expect)
	test("spends and refills", function()
		local now = 0
		local limiter = RateLimiter.new(2, 1, function() return now end)
		expect(limiter:Allow("a"), true)
		expect(limiter:Allow("a"), true)
		expect(limiter:Allow("a"), false)
		now = 1
		expect(limiter:Allow("a"), true)
	end)
	test("keys are independent", function()
		local limiter = RateLimiter.new(1, 1, function() return 0 end)
		expect(limiter:Allow("a"), true)
		expect(limiter:Allow("b"), true)
	end)
end
