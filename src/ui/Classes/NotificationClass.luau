--!strict
--!native

const Players = game:GetService("Players")

const TweenUtil = require("../Utility/TweenUtils")
const UITheme = require("../Utility/UIThemes")

export type NotificationType = "Success" | "Warning" | "Error" | "Info"

export type NotificationOptions = {
	Title: string,
	Message: string,
	Duration: number?,
	Type: NotificationType?,
}

const MAX_VISIBLE = 5
const DEFAULT_DURATION = 3
const STYLE = {
	CardColor = Color3.fromRGB(30, 30, 35),
	TitleColor = Color3.new(1, 1, 1),
	MessageColor = Color3.fromRGB(190, 190, 195),
	CornerRadius = UDim.new(0, 8),
	Width = 320,
}

const Notification = {}
Notification.__index = Notification

type Fields = {
	_screenGui: ScreenGui,
	_container: Frame,
	_active: { CanvasGroup }, -- oldest first
	_destroyed: boolean,
}
export type Notification = typeof(setmetatable({} :: Fields, Notification))

const function makeLabel(
	Parent: Instance,
	Name: string,
	Text: string,
	Size: number,
	Font: Enum.Font,
	Color: Color3,
	Order: number
): TextLabel
	const Label = Instance.new("TextLabel")
	Label.Name = Name
	Label.LayoutOrder = Order
	Label.Size = UDim2.fromScale(1, 0)
	Label.AutomaticSize = Enum.AutomaticSize.Y
	Label.BackgroundTransparency = 1
	Label.Text = Text
	Label.TextSize = Size
	Label.Font = Font
	Label.TextColor3 = Color
	Label.TextWrapped = true
	Label.TextXAlignment = Enum.TextXAlignment.Left
	Label.TextYAlignment = Enum.TextYAlignment.Top
	Label.Parent = Parent
	return Label
end

function Notification.new(): Notification
	const PlayerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	assert(not PlayerGui:FindFirstChild("Notifications"), "Notifications already exists")

	const ScreenGui = Instance.new("ScreenGui")
	ScreenGui.Name = "Notifications"
	ScreenGui.ResetOnSpawn = false
	ScreenGui.Parent = PlayerGui

	const Container = Instance.new("Frame")
	Container.Name = "Container"
	Container.AnchorPoint = Vector2.new(1, 0)
	Container.Position = UDim2.new(1, -20, 0, 20)
	Container.Size = UDim2.new(0, STYLE.Width, 1, -40)
	Container.BackgroundTransparency = 1
	Container.Parent = ScreenGui

	const Layout = Instance.new("UIListLayout")
	Layout.Padding = UDim.new(0, 10)
	Layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	Layout.SortOrder = Enum.SortOrder.LayoutOrder
	Layout.Parent = Container

	const FieldsValue: Fields = {
		_screenGui = ScreenGui,
		_container = Container,
		_active = {},
		_destroyed = false,
	}
	return setmetatable(FieldsValue, Notification)
end

function Notification.Show(self: Notification, Options: NotificationOptions)
	assert(not self._destroyed, "Notification has been destroyed")

	if #self._active >= MAX_VISIBLE then
		self:_dismiss(self._active[1])
	end

	const Card = Instance.new("CanvasGroup")
	Card.Name = "Notification"
	Card.Size = UDim2.fromScale(1, 0)
	Card.AutomaticSize = Enum.AutomaticSize.Y
	Card.BackgroundColor3 = STYLE.CardColor
	Card.BorderSizePixel = 0
	Card.GroupTransparency = 1
	Card.Parent = self._container

	const Corner = Instance.new("UICorner")
	Corner.CornerRadius = STYLE.CornerRadius
	Corner.Parent = Card

	const Accent = Instance.new("Frame")
	Accent.Name = "Accent"
	Accent.Size = UDim2.new(0, 4, 1, 0)
	Accent.BackgroundColor3 = (UITheme.Colors :: any)[Options.Type or "Info"]
	Accent.BorderSizePixel = 0
	Accent.Parent = Card

	const Content = Instance.new("Frame")
	Content.Name = "Content"
	Content.Size = UDim2.fromScale(1, 0)
	Content.AutomaticSize = Enum.AutomaticSize.Y
	Content.BackgroundTransparency = 1
	Content.Parent = Card

	const Padding = Instance.new("UIPadding")
	Padding.PaddingLeft = UDim.new(0, 16)
	Padding.PaddingRight = UDim.new(0, 10)
	Padding.PaddingTop = UDim.new(0, 10)
	Padding.PaddingBottom = UDim.new(0, 10)
	Padding.Parent = Content

	const List = Instance.new("UIListLayout")
	List.Padding = UDim.new(0, 4)
	List.SortOrder = Enum.SortOrder.LayoutOrder
	List.Parent = Content

	makeLabel(Content, "Title", Options.Title, 16, Enum.Font.GothamBold, STYLE.TitleColor, 1)
	makeLabel(Content, "Message", Options.Message, 13, Enum.Font.Gotham, STYLE.MessageColor, 2)

	table.insert(self._active, Card)

	TweenUtil.Play(
		Card,
		TweenInfo.new(UITheme.Animation.Normal + 0.05, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ GroupTransparency = 0 }
	)

	task.delay(Options.Duration or DEFAULT_DURATION, function()
		self:_dismiss(Card)
	end)
end

function Notification._dismiss(self: Notification, Card: CanvasGroup)
	const Index = table.find(self._active, Card)
	if not Index then
		return
	end
	table.remove(self._active, Index)

	const Tween = TweenUtil.Play(
		Card,
		TweenInfo.new(UITheme.Animation.Normal, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ GroupTransparency = 1 }
	)
	if Tween then
		Tween.Completed:Once(function()
			Card:Destroy()
		end)
	else
		Card:Destroy()
	end
end

function Notification.Destroy(self: Notification)
	if self._destroyed then
		return
	end
	self._destroyed = true
	table.clear(self._active)
	self._screenGui:Destroy()
end

return Notification
