--!strict
--!native
const Signal = require("@game/ReplicatedStorage/Packages/Signal")

-- Types

type SignalLike<T...> = {
	Connect: (self: SignalLike<T...>, Callback: (T...) -> ()) -> any,
	Once: (self: SignalLike<T...>, Callback: (T...) -> ()) -> any,
	Fire: (self: SignalLike<T...>, T...) -> (),
	Wait: (self: SignalLike<T...>) -> T...,
	Destroy: (self: SignalLike<T...>) -> (),
}

type ButtonEvent = "Activated" | "MouseButton1Click" | "MouseButton2Click" | "MouseEnter" | "MouseLeave"

type ButtonSignals = {
	[string]: SignalLike<...any>,
}

type ButtonConnections = {
	[string]: RBXScriptConnection,
}

type ButtonData = {
	Button: GuiButton,
	Signals: ButtonSignals,
	Connections: ButtonConnections,
	-- Removes the registration automatically when the button Instance is destroyed.
	DestroyingConnection: RBXScriptConnection,
}

type NewButton = {
	Id: string,
	FunctionNames: { [ButtonEvent]: (...any) -> () },
}

-- Private states --

const VALID_EVENTS: { [string]: boolean } = {
	Activated = true,
	MouseButton1Click = true,
	MouseButton2Click = true,
	MouseEnter = true,
	MouseLeave = true,
}

const _buttons: { [string]: ButtonData } = {}

-- Button Class --

const ButtonClass = {}

function ButtonClass.NewButton(ButtonValue: GuiButton, ButtonInformation: NewButton): ButtonSignals
	assert(not _buttons[ButtonInformation.Id], `Button already registered: {ButtonInformation.Id}`)
	assert(ButtonValue:IsA("GuiButton"), "Expected a GuiButton")

	-- Validate everything before connecting anything, so a typo can't leave half a button registered.
	for EventName in ButtonInformation.FunctionNames do
		assert(VALID_EVENTS[EventName], `Unsupported button event "{EventName}"`)
	end

	const ButtonSignalsValue: ButtonSignals = {}
	const ButtonConnectionsValue: ButtonConnections = {}

	for EventName, CallbackValue in ButtonInformation.FunctionNames do
		const CustomSignal = Signal.new() :: SignalLike<...any>
		CustomSignal:Connect(CallbackValue)
		ButtonSignalsValue[EventName] = CustomSignal

		const RobloxSignal = (ButtonValue :: any)[EventName] :: RBXScriptSignal

		ButtonConnectionsValue[EventName] = RobloxSignal:Connect(function(...)
			CustomSignal:Fire(...)
		end)
	end

	const IdValue = ButtonInformation.Id

	_buttons[IdValue] = {
		Button = ButtonValue,
		Signals = ButtonSignalsValue,
		Connections = ButtonConnectionsValue,
		DestroyingConnection = ButtonValue.Destroying:Once(function()
			ButtonClass.RemoveButton(IdValue)
		end),
	}

	return ButtonSignalsValue
end

function ButtonClass.GetButton(IdValue: string): ButtonData?
	return _buttons[IdValue]
end

function ButtonClass.RemoveButton(IdValue: string): ()
	const ButtonDataValue = _buttons[IdValue]

	if not ButtonDataValue then
		return
	end

	_buttons[IdValue] = nil

	ButtonDataValue.DestroyingConnection:Disconnect()

	for _, Connection in ButtonDataValue.Connections do
		Connection:Disconnect()
	end

	for _, NewSignal in ButtonDataValue.Signals do
		NewSignal:Destroy()
	end
end

function ButtonClass.DestroyAll(): ()
	for IdValue in _buttons do
		ButtonClass.RemoveButton(IdValue)
	end
end

return table.freeze(ButtonClass)
