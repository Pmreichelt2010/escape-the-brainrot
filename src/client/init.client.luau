--[[
	Client Entry Point
	Loads and initializes all client modules in the correct order.
]]

local StarterGui = game:GetService("StarterGui")

-- Hide the default Roblox Backpack so only our custom InventoryGui is shown.
-- SetCore can fail on the very first frame before CoreGui is ready; retry.
task.spawn(function()
    local deadline = tick() + 5
    while tick() < deadline do
        local ok = pcall(StarterGui.SetCore, StarterGui, "BackpackEnabled", false)
        if ok then
            return
        end
        task.wait(0.1)
    end
end)

-- UI modules (existing)
local CashShopClient = require(script:WaitForChild("CashShopClient"))
local MainMenu = require(script:WaitForChild("MainMenu"))

-- Gameplay modules
local HUDClient = require(script:WaitForChild("HUDClient"))
local InventoryClient = require(script:WaitForChild("InventoryClient"))
local NotificationClient = require(script:WaitForChild("NotificationClient"))
local StealClient = require(script:WaitForChild("StealClient"))

-- Gear shop + hotbar (HotbarUI must init before GearClient so the state signal
-- is available when GearClient subscribes).
local GearClient = require(script:WaitForChild("GearClient"))
local GearShopTrigger = require(script:WaitForChild("GearShopTrigger"))
local GearShopUI = require(script:WaitForChild("GearShopUI"))
local HotbarUI = require(script:WaitForChild("HotbarUI"))

local DoubleJumpClient = require(script:WaitForChild("DoubleJumpClient"))
local MenuWindowV2 = require(script:WaitForChild("MenuWindowV2"))

local AdminClient = require(script:WaitForChild("AdminClient"))
local BaseSlotClient = require(script:WaitForChild("BaseSlotClient"))
local EventClient = require(script:WaitForChild("EventClient"))
local NavigationBar = require(script:WaitForChild("NavigationBar"))
local StarterPackUI = require(script:WaitForChild("StarterPackUI"))
local YourBaseIndicator = require(script:WaitForChild("YourBaseIndicator"))

-- Initialize in order
CashShopClient.init()
MainMenu.init(nil, CashShopClient.open, CashShopClient.close)

HUDClient.init()
InventoryClient.init()
NotificationClient.init()
StealClient.init()
HotbarUI.init()
GearShopUI.init()
GearShopTrigger.init()
GearClient.init()
DoubleJumpClient.init()
MenuWindowV2.init()
AdminClient.init()
EventClient.init()
NavigationBar.init()
StarterPackUI.init()
BaseSlotClient.init()
YourBaseIndicator.init()

print("[Client] All modules initialized.")
