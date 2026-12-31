--!strict
--!native

--// Types
export type RateLimiter = {
	Allow: (self: RateLimiter, Key: unknown, Cost: number?) -> boolean,
	Remove: (self: RateLimiter, Key: unknown) -> (),
	Prune: (self: RateLimiter) -> (),
	Clear: (self: RateLimiter) -> (),
}

type RateLimiterInternal = RateLimiter & {
	_capacity: number,
	_refillPerSecond: number,
	_buckets: { [any]: buffer },
	_lastPrune: number,
	_clock: () -> number,
}

--// Constants
const PRUNE_INTERVAL = 30

-- Bucket layout: two f64 in one buffer. f64 because os.clock() loses too much precision as f32.
const TOKENS = 0
const UPDATED_AT = 8
const BUCKET_SIZE = 16

--// Constructor
const RateLimiter = {}
RateLimiter.__index = RateLimiter

-- Clock (optional) returns the current time in seconds. It defaults to os.clock and exists so tests can control time.
function RateLimiter.new(Capacity: number, RefillPerSecond: number, Clock: (() -> number)?): RateLimiter
	assert(Capacity > 0, "Capacity must be positive")
	assert(RefillPerSecond > 0, "RefillPerSecond must be positive")

	const GetTime = Clock or os.clock

	return setmetatable({
		_capacity = Capacity,
		_refillPerSecond = RefillPerSecond,
		-- Weak keys so a destroyed Player (or any table key) can't be kept alive by its bucket
		_buckets = setmetatable({}, { __mode = "k" }),
		_lastPrune = GetTime(),
		_clock = GetTime,
	}, RateLimiter) :: any
end

--// Bucket operations
-- Returns true and spends Cost tokens if the key has enough, otherwise false and nothing is spent.
-- A Cost above Capacity can never be allowed.
function RateLimiter.Allow(self: RateLimiterInternal, Key: unknown, Cost: number?): boolean
	const ActualCost = Cost or 1
	-- A negative cost would add tokens past Capacity.
	assert(ActualCost >= 0, "Cost must be >= 0")
	const Now = self._clock()

	if Now - self._lastPrune >= PRUNE_INTERVAL then
		self:Prune()
	end

	local Bucket = self._buckets[Key]
	local Tokens: number

	if Bucket then
		const Elapsed = Now - buffer.readf64(Bucket, UPDATED_AT)
		Tokens = math.min(self._capacity, buffer.readf64(Bucket, TOKENS) + Elapsed * self._refillPerSecond)
	else
		Bucket = buffer.create(BUCKET_SIZE)
		self._buckets[Key] = Bucket
		Tokens = self._capacity
	end

	const Allowed = Tokens >= ActualCost

	buffer.writef64(Bucket, TOKENS, if Allowed then Tokens - ActualCost else Tokens)
	buffer.writef64(Bucket, UPDATED_AT, Now)

	return Allowed
end

function RateLimiter.Remove(self: RateLimiterInternal, Key: unknown)
	self._buckets[Key] = nil
end

-- Drops buckets that have fully refilled. This is lossless: a missing bucket starts full anyway.
-- Runs automatically every PRUNE_INTERVAL seconds from Allow.
function RateLimiter.Prune(self: RateLimiterInternal)
	const Now = self._clock()

	for Key, Bucket in self._buckets do
		const Elapsed = Now - buffer.readf64(Bucket, UPDATED_AT)

		if buffer.readf64(Bucket, TOKENS) + Elapsed * self._refillPerSecond >= self._capacity then
			self._buckets[Key] = nil
		end
	end

	self._lastPrune = Now
end

function RateLimiter.Clear(self: RateLimiterInternal)
	table.clear(self._buckets)
end

return table.freeze(RateLimiter)
