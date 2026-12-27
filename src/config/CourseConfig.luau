--!strict
-- Times are in seconds. Tune them after playing your course a few times.
return table.freeze({
	Gold = 30,
	Silver = 45,
	Bronze = 60,
	-- Anti-teleport: the highest average speed (studs/s) an honest run can reach between two pads.
	MaxLegitSpeed = 55,
	-- Seconds between two payouts to the same player.
	RewardCooldown = 20,
	Rewards = table.freeze({ Gold = 60, Silver = 40, Bronze = 25, Finish = 10 }),
})
