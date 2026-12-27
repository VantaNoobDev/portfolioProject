--!strict
const Players = game:GetService("Players")
const ContextActionService = game:GetService("ContextActionService")

const Config = require("@game/ReplicatedStorage/Shared/Config/UnlockConfig")
const Network = require("@game/ReplicatedStorage/Network/UnlockPackets")
const Theme = require("@game/ReplicatedStorage/UI/Utility/UIThemes")
const Notification = require("@game/ReplicatedStorage/UI/Classes/NotificationClass")

const Player = Players.LocalPlayer

const ShopController = {}

local function make(ClassName: string, Props: { [string]: any }): any
	const Object = Instance.new(ClassName) :: any
	for Key, Value in Props do
		Object[Key] = Value
	end
	return Object
end

function ShopController.init()
	const Notifications = Notification.new()
	Network.packets.Notice.listen(function(Message: any)
		Notifications:Show({ Title = "Parkour", Message = Message })
	end)

	const Gui = make("ScreenGui", { Name = "Shop", ResetOnSpawn = false })
	const Toggle = make("TextButton", {
		Position = UDim2.new(0, 12, 0.5, 0), Size = UDim2.fromOffset(130, 40),
		BackgroundColor3 = Theme.Colors.Primary, TextColor3 = Theme.Colors.Text,
		Font = Theme.Fonts.Bold, TextSize = Theme.Sizes.Medium, Parent = Gui,
	})
	const Panel = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(280, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.Colors.Background, Visible = false, Parent = Gui,
	})
	make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = Panel })
	make("UIPadding", {
		PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10),
		PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = Panel,
	})

	const Buttons: { [string]: TextButton } = {}
	for Index, Unlock in Config do
		const Button = make("TextButton", {
			LayoutOrder = Index, Size = UDim2.new(1, 0, 0, 40),
			BackgroundColor3 = Theme.Colors.Secondary, TextColor3 = Theme.Colors.Text,
			Font = Theme.Fonts.Bold, TextSize = Theme.Sizes.Medium, Parent = Panel,
		})
		Button.Activated:Connect(function()
			Network.packets.RequestPurchase.send(Unlock.Id)
		end)
		Buttons[Unlock.Id] = Button
	end

	local function refresh()
		Toggle.Text = `Shop ({Player:GetAttribute("Coins") or 0})`
		for _, Unlock in Config do
			const Owned = Player:GetAttribute(`Unlock_{Unlock.Id}`) == true
			Buttons[Unlock.Id].Text = `{Unlock.Name} - {if Owned then "Owned" else Unlock.Price}`
		end
	end

	local function flip()
		Panel.Visible = not Panel.Visible
	end

	Toggle.Activated:Connect(flip)
	ContextActionService:BindAction("Shop", function(_, State)
		if State == Enum.UserInputState.Begin then
			flip()
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.B)

	Player.AttributeChanged:Connect(refresh)
	refresh()
	Gui.Parent = Player:WaitForChild("PlayerGui")
end

return table.freeze(ShopController)
