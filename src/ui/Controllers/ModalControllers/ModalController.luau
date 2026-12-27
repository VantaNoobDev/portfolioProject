--!strict
--!native

const Players = game:GetService("Players")

const TweenUtil = require("@game/ReplicatedStorage/UI/Utility/TweenUtils")
const UITheme = require("@game/ReplicatedStorage/UI/Utility/UIThemes")

-- Types --
type ModalOptions = {
	Title: string,
	Message: string,
	ConfirmText: string?,
	CancelText: string?,
	OnConfirm: (() -> ())?,
	OnCancel: (() -> ())?,
}

const ModalController = {}

-- Private states --
local _screenGui: ScreenGui? = nil
local _activeModal: Frame? = nil

function ModalController.init(): ()
	if _screenGui then
		return
	end

	const ScreenGui = Instance.new("ScreenGui")
	ScreenGui.Name = "Modals"
	ScreenGui.ResetOnSpawn = false
	ScreenGui.DisplayOrder = 100
	ScreenGui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	_screenGui = ScreenGui
end

-- Does not yield: the modal fades out on its own and destroys itself afterwards, so callers
-- (button callbacks, a second Show) never wait on the animation.
function ModalController.Close(): ()
	const Modal = _activeModal

	if not Modal then
		return
	end

	_activeModal = nil

	const FadeInfo = TweenInfo.new(UITheme.Animation.Normal - 0.05)
	const Dialog = Modal:FindFirstChild("Dialog") :: CanvasGroup?

	if Dialog then
		TweenUtil.Play(Dialog, FadeInfo, { GroupTransparency = 1 })
	end

	const Tween = TweenUtil.Play(Modal, FadeInfo, { BackgroundTransparency = 1 })

	Tween.Completed:Once(function()
		Modal:Destroy()
	end)
end

function ModalController.Show(Options: ModalOptions): ()
	assert(_screenGui, "ModalController is not initialized")

	if _activeModal then
		ModalController.Close()
	end

	const Overlay = Instance.new("Frame")
	Overlay.Name = "Modal"
	Overlay.Size = UDim2.fromScale(1, 1)
	Overlay.BackgroundColor3 = Color3.new(0, 0, 0)
	Overlay.BackgroundTransparency = 1
	Overlay.Active = true -- sinks clicks so the UI behind the modal can't be used
	Overlay.Parent = _screenGui

	_activeModal = Overlay

	const Dialog = Instance.new("CanvasGroup")
	Dialog.Name = "Dialog"
	Dialog.GroupTransparency = 1
	Dialog.AnchorPoint = Vector2.new(0.5, 0.5)
	Dialog.Position = UDim2.fromScale(0.5, 0.5)
	Dialog.Size = UDim2.fromOffset(360, 190)
	Dialog.BackgroundColor3 = UITheme.Colors.Background
	Dialog.BorderSizePixel = 0
	Dialog.Parent = Overlay

	const Corner = Instance.new("UICorner")
	Corner.CornerRadius = UDim.new(0, 10)
	Corner.Parent = Dialog

	const TitleLabel = Instance.new("TextLabel")
	TitleLabel.Position = UDim2.fromOffset(16, 12)
	TitleLabel.Size = UDim2.new(1, -32, 0, 32)
	TitleLabel.BackgroundTransparency = 1
	TitleLabel.Text = Options.Title
	TitleLabel.TextColor3 = UITheme.Colors.Text
	TitleLabel.Font = UITheme.Fonts.Bold
	TitleLabel.TextSize = UITheme.Sizes.Large
	TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
	TitleLabel.Parent = Dialog

	const MessageLabel = Instance.new("TextLabel")
	MessageLabel.Position = UDim2.fromOffset(16, 50)
	MessageLabel.Size = UDim2.new(1, -32, 0, 65)
	MessageLabel.BackgroundTransparency = 1
	MessageLabel.Text = Options.Message
	MessageLabel.TextColor3 = UITheme.Colors.SubText
	MessageLabel.Font = UITheme.Fonts.Primary
	MessageLabel.TextSize = UITheme.Sizes.Medium
	MessageLabel.TextWrapped = true
	MessageLabel.TextXAlignment = Enum.TextXAlignment.Left
	MessageLabel.Parent = Dialog

	const function createButton(Name: string, Text: string, Position: UDim2, Color: Color3, Callback: (() -> ())?)
		const Button = Instance.new("TextButton")
		Button.Name = Name
		Button.Position = Position
		Button.Size = UDim2.fromOffset(145, 38)
		Button.BackgroundColor3 = Color
		Button.Text = Text
		Button.TextColor3 = UITheme.Colors.Text
		Button.Font = UITheme.Fonts.Bold
		Button.TextSize = UITheme.Sizes.Medium
		Button.AutoButtonColor = true
		Button.Parent = Dialog

		const ButtonCorner = Instance.new("UICorner")
		ButtonCorner.CornerRadius = UDim.new(0, 6)
		ButtonCorner.Parent = Button

		Button.Activated:Connect(function()
			if _activeModal ~= Overlay then
				return
			end

			ModalController.Close()

			if Callback then
				Callback()
			end
		end)
	end

	createButton(
		"Cancel",
		Options.CancelText or "Cancel",
		UDim2.new(0, 16, 1, -52),
		UITheme.Colors.Secondary,
		Options.OnCancel
	)

	createButton(
		"Confirm",
		Options.ConfirmText or "Confirm",
		UDim2.new(1, -161, 1, -52),
		UITheme.Colors.Primary,
		Options.OnConfirm
	)

	const OpenInfo = TweenInfo.new(UITheme.Animation.Normal)

	TweenUtil.Play(Overlay, OpenInfo, { BackgroundTransparency = 0.4 })
	TweenUtil.Play(Dialog, OpenInfo, { GroupTransparency = 0 })
end

return table.freeze(ModalController)
