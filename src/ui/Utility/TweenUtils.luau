--!strict
--!native

const TweenService = game:GetService("TweenService")

const TweenUtil = {}

type Properties = { [string]: any }

const _active: { [Instance]: { [string]: Tween } } = setmetatable({}, { __mode = "k" }) :: any

function TweenUtil.Create(Target: Instance, Info: TweenInfo, Goals: Properties): Tween
	return TweenService:Create(Target, Info, Goals)
end

function TweenUtil.Play(Target: Instance, Info: TweenInfo, Goals: Properties): Tween
	local PerInstance = _active[Target]
	if not PerInstance then
		PerInstance = {}
		_active[Target] = PerInstance
	end
	const Running = PerInstance :: { [string]: Tween }

	-- Cancel anything already animating these properties --
	for Property in Goals do
		const Previous = Running[Property]
		if Previous then
			Previous:Cancel()
		end
	end

	const Tween = TweenUtil.Create(Target, Info, Goals)
	for Property in Goals do
		Running[Property] = Tween
	end

	Tween.Completed:Once(function()
		for Property in Goals do
			if Running[Property] == Tween then
				Running[Property] = nil
			end
		end
	end)

	Tween:Play()
	return Tween
end

function TweenUtil.Cancel(Tween: Tween?): ()
	if Tween then
		Tween:Cancel()
	end
end

function TweenUtil.PlayAndWait(Target: Instance, Info: TweenInfo, Goals: Properties): Enum.PlaybackState
	const Tween = TweenUtil.Play(Target, Info, Goals)

	const Thread = coroutine.running()
	const Timeout = task.delay(Info.Time + Info.DelayTime + 1, function()
		task.spawn(Thread, Enum.PlaybackState.Cancelled)
	end)

	const State = Tween.Completed:Wait()
	task.cancel(Timeout)
	return State
end

return table.freeze(TweenUtil)
