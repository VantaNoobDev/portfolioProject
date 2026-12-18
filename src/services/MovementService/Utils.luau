--!strict
--!native

--[[
	Non-gameplay tuning for the movement system: anti-spam limits and pool sizes.
	Gameplay numbers (speeds, durations) belong in MovementConfig.
]]

const Utils = {}

-- Rate limiter: capacity = burst size, refill = tokens per second.
Utils.SPRINT_RATE_LIMIT = 10
Utils.CROUCH_RATE_LIMIT = 10
Utils.DASH_RATE_LIMIT = 10

Utils.SPRINT_RATE_REFILL = 5
Utils.CROUCH_RATE_REFILL = 5
Utils.DASH_RATE_REFILL = 5

-- LinearVelocity objects pre-created for dashes. Only one dash per player at a time, so a few is plenty.
Utils.DASH_POOL_WARM_COUNT = 8

return table.freeze(Utils)
