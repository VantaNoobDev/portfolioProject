--!strict
export type Unlock = { Id: string, Name: string, Price: number }

-- Order here is the order in the shop.
const Config: { Unlock } = {
	{ Id = "DoubleJump", Name = "Double Jump", Price = 100 },
	{ Id = "Slide", Name = "Slide [C]", Price = 250 },
	{ Id = "WallRun", Name = "Wall Run", Price = 500 },
}

return table.freeze(Config)
