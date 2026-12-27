--!nonstrict
local BootstrapperCore = require("../../src/modules/BootstrapperCore")
local ServiceBag = require("../../src/modules/ServiceBag")

local function fakeModule(name, value)
	return {
		value = value,
		IsA = function() return true end,
		GetFullName = function() return name end,
	}
end

local function start(modules)
	local root = {
		GetDescendants = function() return modules end,
		GetFullName = function() return "Root" end,
	}
	local outcome = {}
	BootstrapperCore.Start({
		ServiceBag = ServiceBag,
		ModuleLoader = { load = function(module) return module.value end },
		Promise = {
			new = function(executor)
				executor(
					function(bag) outcome.bag = bag end,
					function(err) outcome.err = err end,
					function() end
				)
			end,
		},
	}, { root })
	return outcome
end

return function(test, expect)
	test("loads in name order", function()
		local log = {}
		local function service(name)
			return fakeModule(name, { init = function() table.insert(log, name) end })
		end
		local outcome = start({ service("b"), service("a") })
		expect(outcome.err, nil)
		expect(table.concat(log), "ab")
	end)
	test("rejects when a service fails", function()
		local outcome = start({ fakeModule("Bad", { init = function() error("boom") end }) })
		expect(string.find(outcome.err, "Bad") ~= nil, true)
	end)
end
