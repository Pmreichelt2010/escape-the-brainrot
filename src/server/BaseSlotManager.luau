--[[
	BaseSlotManager Module
	Server-side handler for the hold-E slot interaction on manual player bases.

	Per spec:
	- Only the base's owner may interact with its slots
	- If the player is holding a Brainrot  -> place it into the (empty) slot
	- If the slot already has a Brainrot   -> pick it up back into the player's hand
	- Data key schema: data.placedBrainrots["F<floor>_S<slot>"] = brainrotName

	Held-brainrot detection uses HeldBrainrotManager (not rebuilt).
]]

local Players = game:GetService("Players")

local BrainrotData = require(game.ReplicatedStorage.Shared.BrainrotData)

local Remotes = game.ReplicatedStorage.Remotes

local BaseSlotManager = {}

local PlayerManager
local HeldBrainrotManager
local BaseBuilder
local MoneyManager
local BaseRegistry
local ShopManager

-- ============================================================
-- PRIVATE HELPERS
-- ============================================================

--- Find the brainrot model currently placed in a slot part (or nil).
local function findBrainrotInSlot(slotPart: BasePart): Model?
    for _, child in ipairs(slotPart:GetChildren()) do
        if child:IsA("Model") and child.PrimaryPart and child.PrimaryPart:GetAttribute("BrainrotName") then
            return child
        end
    end
    return nil
end

local function isOwnerOfBase(player: Player, baseModel: Model): boolean
    local ownerId = baseModel:GetAttribute("OwnerUserId")
    if type(ownerId) == "number" and ownerId == player.UserId then
        return true
    end
    local config = baseModel:FindFirstChild("BaseConfig")
    if config then
        local ownerValue = config:FindFirstChild("OwnerUserId")
        if ownerValue and ownerValue.Value == player.UserId then
            return true
        end
    end
    return false
end

local function pushIncomeUpdate(player: Player)
    if not MoneyManager then
        return
    end
    local income = MoneyManager.getIncomePerSec(player)
    Remotes.UpdateIncome:FireClient(player, income)
end

-- ============================================================
-- INTERACTION HANDLER
-- ============================================================

local function handleSlotInteract(player: Player, baseModel: Instance, floorIndex: number, slotIndex: number)
    if typeof(baseModel) ~= "Instance" or not baseModel:IsA("Model") then
        return
    end
    if typeof(floorIndex) ~= "number" or typeof(slotIndex) ~= "number" then
        return
    end
    floorIndex = math.floor(floorIndex)
    slotIndex = math.floor(slotIndex)
    if floorIndex < 1 or floorIndex > 4 then
        return
    end
    if slotIndex < 1 or slotIndex > 8 then
        return
    end

    -- Enforce: players may only interact with their OWN base
    if not isOwnerOfBase(player, baseModel) then
        return
    end

    local slotPart = BaseRegistry.getSlotPart(baseModel, floorIndex, slotIndex)
    if not slotPart then
        return
    end

    local data = PlayerManager.getData(player)
    if not data then
        return
    end

    local key = "F" .. floorIndex .. "_S" .. slotIndex

    local heldModel = HeldBrainrotManager.getHeld(player)
    local slotBrainrot = findBrainrotInSlot(slotPart)

    if heldModel then
        -- PLACE path: held brainrot → empty base slot.
        if slotBrainrot then
            return
        end

        local heldPart = heldModel.PrimaryPart
        if not heldPart then
            return
        end
        local brainrotName = heldPart:GetAttribute("BrainrotName")
        if not brainrotName or not BrainrotData[brainrotName] then
            return
        end

        HeldBrainrotManager.detach(player)
        BaseBuilder.placeBrainrotInBase(baseModel, brainrotName, floorIndex, slotIndex)
        data.placedBrainrots[key] = brainrotName

        -- The held brainrot came from a hotbar slot (equippedSlot). Clear it
        -- from hotbarBrainrots so the slot is free again for the next steal.
        local eq = data.equippedSlot or 0
        if eq > 0 and type(data.hotbarBrainrots) == "table" and data.hotbarBrainrots[eq] then
            data.hotbarBrainrots[eq] = nil
        end
        data.equippedSlot = 0

        if ShopManager then
            ShopManager.pushGearState(player)
        end

        pushIncomeUpdate(player)
        return
    end

    -- PICK-UP path: hand empty, slot occupied. Only possible if the player
    -- has at least one free hotbar slot to return the brainrot into.
    if not slotBrainrot or not slotBrainrot.PrimaryPart then
        return
    end
    local brainrotName = slotBrainrot.PrimaryPart:GetAttribute("BrainrotName")
    if not brainrotName or not BrainrotData[brainrotName] then
        return
    end

    local targetSlot = PlayerManager.addBrainrotToHotbar(player, brainrotName, "PickUp")
    if not targetSlot then
        -- Hotbar full → player can't pick up. Avoids data loss.
        return
    end

    BaseBuilder.removeBrainrotFromBase(baseModel, floorIndex, slotIndex)
    data.placedBrainrots[key] = nil

    local character = player.Character
    local spawnPos
    if character and character:FindFirstChild("HumanoidRootPart") then
        spawnPos = character.HumanoidRootPart.Position + Vector3.new(0, 2, 0)
    else
        spawnPos = slotPart.Position + Vector3.new(0, 2, 0)
    end

    local newHeld = BaseBuilder.createBrainrotModel(brainrotName, spawnPos)
    if newHeld then
        newHeld.Parent = game.Workspace
        HeldBrainrotManager.attach(player, newHeld)
    end

    -- Auto-equip the newly-received slot so the visual matches the data.
    data.equippedSlot = targetSlot

    if ShopManager then
        ShopManager.pushGearState(player)
    end
    pushIncomeUpdate(player)
end

-- ============================================================
-- INITIALIZATION
-- ============================================================

function BaseSlotManager.init()
    PlayerManager = require(script.Parent.PlayerManager)
    HeldBrainrotManager = require(script.Parent.HeldBrainrotManager)
    BaseBuilder = require(script.Parent.BaseBuilder)
    MoneyManager = require(script.Parent.MoneyManager)
    BaseRegistry = require(script.Parent.BaseRegistry)
    ShopManager = require(script.Parent.ShopManager)

    Remotes.SlotInteract.OnServerEvent:Connect(handleSlotInteract)

    -- Refresh income broadcast when a player joins (once their data is ready).
    Players.PlayerAdded:Connect(function(player)
        task.delay(2, function()
            if player.Parent then
                pushIncomeUpdate(player)
            end
        end)
    end)

    print("[BaseSlotManager] Initialized.")
end

return BaseSlotManager
