--!strict
--!native

const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")

const ModuleLoader = require("@game/ReplicatedStorage/Shared/Modules/ModuleLoader")
const Bootstrapper = require("@game/ReplicatedStorage/Shared/Modules/Bootstrapper")

-- Packet namespaces must exist before any service touches them. Loading the whole
-- folder means new packet files are picked up without editing this script.
ModuleLoader.loadDescendants(ReplicatedStorage:WaitForChild("Network"))

-- Requires every ModuleScript under ServerScriptService.Services, then runs init() on every service among them,
-- then start(). Dependencies between services are resolved by the ServiceBag (see docs/ARCHITECTURE.md).
local Bag: any = nil
local ControllersBag: any = nil

const Starting: any = Bootstrapper.Start(ServerScriptService:WaitForChild("Services"))
const ControllerStarting: any = Bootstrapper.Start(ReplicatedStorage.Shared:WaitForChild("Controllers"))

Starting:andThen(function(StartedBag: any)
	Bag = StartedBag
	print("Server services started")
end):catch(warn)

ControllerStarting:andThen(function(StartedBag: any)
	ControllersBag = StartedBag
	print("Server controllers started")
end):catch(warn)

game:BindToClose(function()
	-- Still starting up? Cancelling destroys the half-built bag. Already running? Destroy it.
	Starting:cancel()
	ControllerStarting:cancel()

	if Bag then
		Bag:Destroy()
	end

	if ControllersBag then
		ControllersBag:Destroy()
	end
end)
