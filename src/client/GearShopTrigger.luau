--[[
	GearShopTrigger Module
	Listens for ProximityPrompt.Triggered on any prompt that has the attribute
	`OpensGearShop = true` — matches the one at Workspace.Shops.GearsStand_Platform
	set up by MapSetup. Fires GearShopUI.open() locally.

	The shop never auto-closes when the player walks away (per spec); user
	closes via the X button in GearShopUI.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")

local GearShopUI = require(script.Parent:WaitForChild("GearShopUI"))

local localPlayer = Players.LocalPlayer

local GearShopTrigger = {}

function GearShopTrigger.init()
    ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
        if player ~= localPlayer then
            return
        end
        if prompt:GetAttribute("OpensGearShop") == true then
            GearShopUI.open()
        end
    end)

    print("[GearShopTrigger] Initialized.")
end

return GearShopTrigger
