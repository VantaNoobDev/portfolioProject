--!strict
--!native

export type MovementConfig = {
	MaxSpeed: number,
	Acceleration: number,

	MinFov: number,
	MaxFov: number,

	Hotkeys: {
		Sprint: Enum.KeyCode,
		Crouch: Enum.KeyCode,
		Dash: Enum.KeyCode,
	},
}

const Config: MovementConfig = {
	MaxSpeed = 30,
	Acceleration = 1,

	MinFov = 60,
	MaxFov = 80,

	Hotkeys = {
		Sprint = Enum.KeyCode.LeftShift,
		Crouch = Enum.KeyCode.LeftControl,
		Dash = Enum.KeyCode.Q,
	},
}

return table.freeze(Config)
