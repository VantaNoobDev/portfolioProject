--!nonstrict
local Migrations = require("../../src/data/Migrations")

return function(test, expect)
	test("upgrades in order", function()
		local data = { schemaVersion = 1, log = "" }
		local ok = Migrations.Migrate(data, {
			function(d) d.log ..= "a" end,
			function(d) d.log ..= "b" end,
		})
		expect(ok, true)
		expect(data.log, "ab")
		expect(data.schemaVersion, 3)
	end)
	test("leaves data untouched when a step fails", function()
		local data = { schemaVersion = 1, coins = 5 }
		local ok = Migrations.Migrate(data, {
			function(d) d.coins = 0 end,
			function() error("boom") end,
		})
		expect(ok, false)
		expect(data.coins, 5)
		expect(data.schemaVersion, 1)
	end)
	test("refuses newer data", function()
		expect((Migrations.Migrate({ schemaVersion = 9 }, {})), false)
	end)
end
