--[[
	Client Entry Point
	Loads and initializes all client modules in the correct order.
]]

-- UI modules (existing)
local ShopUI = require(script:WaitForChild("ShopUI"))
local MainMenu = require(script:WaitForChild("MainMenu"))

-- Gameplay modules
local StealClient = require(script:WaitForChild("StealClient"))
local HUDClient = require(script:WaitForChild("HUDClient"))
local InventoryClient = require(script:WaitForChild("InventoryClient"))
local NotificationClient = require(script:WaitForChild("NotificationClient"))

local GearClient = require(script:WaitForChild("GearClient"))
local AdminClient = require(script:WaitForChild("AdminClient"))
local EventClient = require(script:WaitForChild("EventClient"))
local NavigationBar = require(script:WaitForChild("NavigationBar"))

-- Initialize in order
local shopRefs = ShopUI.init()
MainMenu.init(shopRefs)

HUDClient.init()
InventoryClient.init()
NotificationClient.init()
StealClient.init()
GearClient.init()
AdminClient.init()
EventClient.init()
NavigationBar.init()

print("[Client] All modules initialized.")
