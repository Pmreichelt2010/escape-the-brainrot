--!strict
--[[
	GearIcons Module
	Reads gear icon images from a hand-authored StarterGui.GearIcons container.
	Patrick maintains a ScreenGui named "GearIcons" in StarterGui with two
	sub-folders "Hotbar" and "Shop", each holding one ImageLabel per gear
	(named by gear.id). One image per gear can therefore be styled differently
	for the small hotbar slot vs. the larger shop card.

	Empty Image strings render transparent, which is what we want before
	artwork is dropped in.
]]

local Players = game:GetService("Players")

local localPlayer = Players.LocalPlayer

local GearIcons = {}

local iconsContainer: Instance? = nil

local function getContainer(): Instance?
    if iconsContainer and iconsContainer.Parent then
        return iconsContainer
    end
    local pg = localPlayer:WaitForChild("PlayerGui")
    iconsContainer = pg:FindFirstChild("GearIcons")
    return iconsContainer
end

local function readImage(subFolderName: string, gearId: string): string
    local container = getContainer()
    if not container then
        return ""
    end
    local subFolder = container:FindFirstChild(subFolderName)
    if not subFolder then
        return ""
    end
    local label = subFolder:FindFirstChild(gearId)
    if label and label:IsA("ImageLabel") then
        return label.Image
    end
    return ""
end

function GearIcons.getHotbar(gearId: string): string
    local img = readImage("Hotbar", gearId)
    if img ~= "" then
        return img
    end
    -- Fallback: if only the shop image is set, reuse it for the hotbar so
    -- Patrick does not have to paste the same asset-id twice.
    return readImage("Shop", gearId)
end

function GearIcons.getShop(gearId: string): string
    return readImage("Shop", gearId)
end

return GearIcons
