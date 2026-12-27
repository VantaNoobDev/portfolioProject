--!nonstrict
local ServiceBag = require("../../src/modules/ServiceBag")

return function(test, expect)
	test("initialises dependencies first and destroys in reverse", function()
		local log = {}
		local A = {
			init = function() table.insert(log, "initA") end,
			destroy = function() table.insert(log, "destroyA") end,
		}
		local B = {
			init = function(_, bag)
				bag:GetService(A)
				table.insert(log, "initB")
			end,
			destroy = function() table.insert(log, "destroyB") end,
		}
		local bag = ServiceBag.new({ B, A })
		bag:Init()
		bag:Start()
		bag:Destroy()
		expect(table.concat(log, ","), "initA,initB,destroyB,destroyA")
	end)
	test("names a dependency cycle", function()
		local A, B = {}, {}
		A.init = function(_, bag) bag:GetService(B) end
		B.init = function(_, bag) bag:GetService(A) end
		local ok, err = pcall(function() ServiceBag.new({ A, B }):Init() end)
		expect(ok, false)
		expect(string.find(tostring(err), "Circular") ~= nil, true)
	end)
end
