--!nonstrict
-- Dependency-free test runner for the plain `luau` CLI: luau tests/run.luau

local specs = {
	CourseRules = require("./specs/CourseRules.spec"),
	EconomyRules = require("./specs/EconomyRules.spec"),
	Migrations = require("./specs/Migrations.spec"),
	RateLimiter = require("./specs/RateLimiter.spec"),
	ObjectPool = require("./specs/ObjectPool.spec"),
	NumberUtil = require("./specs/NumberUtil.spec"),
	ServiceBag = require("./specs/ServiceBag.spec"),
	Bootstrapper = require("./specs/Bootstrapper.spec"),
}

local function expect(actual, expected, message)
	if actual ~= expected then
		error(`{message or "values differ"}: expected {tostring(expected)}, got {tostring(actual)}`, 2)
	end
end

local passed, total = 0, 0

for name, spec in specs do
	spec(function(title, body)
		total += 1
		local ok, err = pcall(body)
		if ok then
			passed += 1
			print(`  ✓ {name}: {title}`)
		else
			print(`  ✗ {name}: {title}`)
			print(`      {tostring(err)}`)
		end
	end, expect)
end

print(`{passed}/{total} tests passed`)

if passed ~= total then
	error(`{total - passed} test(s) failed`, 0)
end
