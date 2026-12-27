--!strict
--!native
const TweenUtil = require("../Utility/TweenUtils")
const UITheme = require("../Utility/UIThemes")

-- Types --
export type ProgressBar = {
	SetProgress: (self: ProgressBar, Progress: number, Animated: boolean?) -> (),
	Destroy: (self: ProgressBar) -> (),
}

type ProgressBarData = {
	Container: Frame,
	Fill: Frame,
	CurrentProgress: number,
}

const ProgressBarModule = {}

function ProgressBarModule.NewProgressBar(ContainerValue: Frame): ProgressBar
	const FillValue = Instance.new("Frame")
	FillValue.Name = "Fill"
	FillValue.Size = UDim2.fromScale(0, 1)
	FillValue.BackgroundColor3 = UITheme.Colors.Success
	FillValue.BorderSizePixel = 0
	FillValue.Parent = ContainerValue

	const Corner = Instance.new("UICorner")
	Corner.CornerRadius = UDim.new(0, 4)
	Corner.Parent = FillValue

	const Data: ProgressBarData = {
		Container = ContainerValue,
		Fill = FillValue,
		CurrentProgress = 0,
	}

	local CurrentTween: Tween? = nil

	const Functions = {} :: any

	function Functions:SetProgress(Progress: number, Animated: boolean?)
		assert(Progress == Progress, "Progress cannot be NaN")

		Progress = math.clamp(Progress, 0, 1)
		Data.CurrentProgress = Progress

		const Target = {
			Size = UDim2.fromScale(Progress, 1),
		}

		-- Cancel first so an instant update isn't overwritten by an animation still in flight.
		TweenUtil.Cancel(CurrentTween)
		CurrentTween = nil

		if Animated then
			CurrentTween =
				TweenUtil.Play(Data.Fill, TweenInfo.new(UITheme.Animation.Normal + 0.05, Enum.EasingStyle.Quad), Target)
		else
			Data.Fill.Size = Target.Size
		end
	end

	function Functions:Destroy()
		TweenUtil.Cancel(CurrentTween)
		Data.Fill:Destroy()
	end

	return Functions
end

return table.freeze(ProgressBarModule)
