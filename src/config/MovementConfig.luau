--!strict
--!native

--[[
	Every movement number lives here and nowhere else. If a value is hardcoded in a controller or service,
	you have to hunt for it when tuning. Server, client, camera and validator all read from this one table.
]]

export type MovementConfig = {
	-- Humanoid.WalkSpeed per state
	WalkSpeed: number,
	SprintSpeed: number, -- speed the instant sprint starts
	MaxSprintSpeed: number, -- speed sprint ramps up to
	CrouchSpeed: number,

	Acceleration: number, -- higher = reaches MaxSprintSpeed faster

	DashSpeed: number, -- studs/second while dashing
	DashDuration: number, -- seconds
	DashCooldown: number, -- seconds before the next dash is allowed

	-- Camera: FOV follows the character's real speed between these two
	MinFov: number,
	MaxFov: number,
	FovSmoothing: number, -- higher = camera FOV catches up faster

	Hotkeys: {
		Sprint: Enum.KeyCode,
		Crouch: Enum.KeyCode,
		Dash: Enum.KeyCode,
	},
}

const Config: MovementConfig = {
	WalkSpeed = 16,
	SprintSpeed = 24,
	MaxSprintSpeed = 30,
	CrouchSpeed = 8,

	Acceleration = 1,

	DashSpeed = 70,
	DashDuration = 0.15,
	DashCooldown = 1,

	MinFov = 60,
	MaxFov = 80,
	FovSmoothing = 8,

	Hotkeys = {
		Sprint = Enum.KeyCode.LeftShift,
		Crouch = Enum.KeyCode.LeftControl,
		Dash = Enum.KeyCode.Q,
	},
}

return table.freeze(Config)
