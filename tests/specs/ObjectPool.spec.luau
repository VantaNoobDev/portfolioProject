--!nonstrict
local ObjectPool = require("../../src/modules/ObjectPool")

return function(test, expect)
	test("reuses released objects", function()
		local pool = ObjectPool.new(function() return {} end)
		local first = pool:Acquire()
		pool:Release(first)
		expect(pool:Acquire(), first)
	end)
	test("refuses a double release", function()
		local pool = ObjectPool.new(function() return {} end)
		local object = pool:Acquire()
		pool:Release(object)
		expect(pcall(pool.Release, pool, object), false)
	end)
end
