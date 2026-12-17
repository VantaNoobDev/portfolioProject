--!strict
--!native

const Camera = game:GetService("Workspace").CurrentCamera :: Camera

const Promise = require("@game/ReplicatedStorage/Packages/Promise")

const TweenUtil = require("@game/ReplicatedStorage/UI/Utility/TweenUtils")
const Network = require("@game/ReplicatedStorage/Network/CameraPackets")

local _cameraTween: Tween? = nil
local _initPromise: any = nil

const CameraTweenPreset = TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, 0)

const CameraController = {}

const function TweenFOV(FOV: number)
	TweenUtil.Play(Camera, CameraTweenPreset, { FieldOfView = FOV })
end

const function TweenCameraCFrame(CameraCFrame: CFrame)
	TweenUtil.Play(Camera, CameraTweenPreset, { CFrame = CameraCFrame })
end

const function SetFOV(FOV: number)
	Camera.FieldOfView = FOV
end

const function SetCameraCFrame(CameraCFrame: CFrame)
	Camera.CFrame = CameraCFrame
end

const function ResetCameraCFrame()
	Camera.CFrame = CFrame.new(0, 0, 0)
end

const function ResetFOV()
	Camera.FieldOfView = 70
end

function CameraController.init()
	if _initPromise then
		return _initPromise
	end
	_initPromise = Promise.try(function()
		(Camera :: Camera).CameraType = Enum.CameraType.Custom;
		(Camera :: Camera).CFrame = CFrame.new(Vector3.new(0, 5, -10), Vector3.new(0, 0, 0))

		Network.packets.TweenFOV.listen(TweenFOV)
		Network.packets.TweenCameraCFrame.listen(TweenCameraCFrame)
		Network.packets.SetFOV.listen(SetFOV)
		Network.packets.SetCameraCFrame.listen(SetCameraCFrame)
		Network.packets.ResetCameraCFrame.listen(ResetCameraCFrame)
		Network.packets.ResetFOV.listen(ResetFOV)
	end)

	return _initPromise
end

return CameraController
