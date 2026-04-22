--[[
	HotbarUI Module
	9-slot hotbar at the bottom of the screen. Mirrors the server's
	`data.hotbar` + `data.equippedSlot` and lets the player select a slot
	by clicking it or pressing keys 1..9.

	Server is authoritative — clicking a slot only fires SelectHotbarSlot
	and waits for UpdateGearState to re-render.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local BrainrotData = require(game.ReplicatedStorage.Shared.BrainrotData)
local GearIcons = require(script.Parent:WaitForChild("GearIcons"))
local RarityConfig = require(game.ReplicatedStorage.Shared.RarityConfig)
local ShopData = require(game.ReplicatedStorage.Shared.ShopData)

local Remotes = game.ReplicatedStorage.Remotes
local localPlayer = Players.LocalPlayer

local HotbarUI = {}

local HOTBAR_SIZE = ShopData.HOTBAR_SIZE or 9
local SLOT_SIZE = 64
local SLOT_PADDING = 6
local BOTTOM_MARGIN = 14

-- Build a lookup table from gear id -> gear definition for fast re-render.
local GEAR_BY_ID = {}
for _, gear in ipairs(ShopData.gears) do
    GEAR_BY_ID[gear.id] = gear
end

local NUMBER_KEYCODES = {
    [1] = Enum.KeyCode.One,
    [2] = Enum.KeyCode.Two,
    [3] = Enum.KeyCode.Three,
    [4] = Enum.KeyCode.Four,
    [5] = Enum.KeyCode.Five,
    [6] = Enum.KeyCode.Six,
    [7] = Enum.KeyCode.Seven,
    [8] = Enum.KeyCode.Eight,
    [9] = Enum.KeyCode.Nine,
}

local screenGui: ScreenGui? = nil
local slotButtons: { TextButton } = {}
local toastLabel: TextLabel? = nil

-- Cached last state — also used by GearClient to know what's equipped.
local currentState = {
    ownedGears = {},
    hotbar = {}, -- [slot] = gearId (or "" for empty)
    hotbarBrainrots = {}, -- [slot] = {brainrotName, rarity, ...} (or false for empty)
    equippedSlot = 0,
}

-- ============================================================
-- UI CREATION
-- ============================================================

local function buildUI()
    screenGui = Instance.new("ScreenGui")
    screenGui.Name = "HotbarGui"
    screenGui.ResetOnSpawn = false
    screenGui.IgnoreGuiInset = false
    screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    screenGui.Parent = localPlayer:WaitForChild("PlayerGui")

    local totalW = HOTBAR_SIZE * SLOT_SIZE + (HOTBAR_SIZE - 1) * SLOT_PADDING

    local container = Instance.new("Frame")
    container.Name = "HotbarContainer"
    container.AnchorPoint = Vector2.new(0.5, 1)
    container.Position = UDim2.new(0.5, 0, 1, -BOTTOM_MARGIN)
    container.Size = UDim2.fromOffset(totalW + 16, SLOT_SIZE + 12)
    container.BackgroundColor3 = Color3.fromRGB(8, 8, 14)
    container.BackgroundTransparency = 0.25
    container.BorderSizePixel = 0
    container.Parent = screenGui

    local containerCorner = Instance.new("UICorner")
    containerCorner.CornerRadius = UDim.new(0, 10)
    containerCorner.Parent = container

    local containerStroke = Instance.new("UIStroke")
    containerStroke.Color = Color3.fromRGB(60, 60, 80)
    containerStroke.Thickness = 1
    containerStroke.Transparency = 0.4
    containerStroke.Parent = container

    local listLayout = Instance.new("UIListLayout")
    listLayout.FillDirection = Enum.FillDirection.Horizontal
    listLayout.Padding = UDim.new(0, SLOT_PADDING)
    listLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    listLayout.VerticalAlignment = Enum.VerticalAlignment.Center
    listLayout.SortOrder = Enum.SortOrder.LayoutOrder
    listLayout.Parent = container

    for slot = 1, HOTBAR_SIZE do
        local btn = Instance.new("TextButton")
        btn.Name = "Slot_" .. slot
        btn.Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE)
        btn.BackgroundColor3 = Color3.fromRGB(25, 25, 35)
        btn.BackgroundTransparency = 0.15
        btn.BorderSizePixel = 0
        btn.AutoButtonColor = false
        btn.Text = ""
        btn.LayoutOrder = slot
        btn.Parent = container

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 6)
        corner.Parent = btn

        local stroke = Instance.new("UIStroke")
        stroke.Name = "Outline"
        stroke.Color = Color3.fromRGB(70, 70, 90)
        stroke.Thickness = 1.5
        stroke.Parent = btn

        -- Slot number (top-left)
        local numberLabel = Instance.new("TextLabel")
        numberLabel.Name = "SlotNumber"
        numberLabel.Size = UDim2.fromOffset(18, 14)
        numberLabel.Position = UDim2.fromOffset(4, 3)
        numberLabel.BackgroundTransparency = 1
        numberLabel.Text = tostring(slot)
        numberLabel.TextColor3 = Color3.fromRGB(200, 200, 210)
        numberLabel.TextSize = 12
        numberLabel.Font = Enum.Font.GothamBold
        numberLabel.TextXAlignment = Enum.TextXAlignment.Left
        numberLabel.Parent = btn

        -- Gear icon (image pulled from StarterGui.GearIcons.<gear.id> at render time)
        local iconImage = Instance.new("ImageLabel")
        iconImage.Name = "IconImage"
        iconImage.AnchorPoint = Vector2.new(0.5, 0.5)
        iconImage.Position = UDim2.fromScale(0.5, 0.55)
        iconImage.Size = UDim2.fromOffset(40, 40)
        iconImage.BackgroundTransparency = 1
        iconImage.BorderSizePixel = 0
        iconImage.Image = ""
        iconImage.ScaleType = Enum.ScaleType.Fit
        iconImage.Parent = btn

        local iconCorner = Instance.new("UICorner")
        iconCorner.CornerRadius = UDim.new(1, 0) -- circle for coins
        iconCorner.Parent = iconImage

        -- Short name underneath
        local nameLabel = Instance.new("TextLabel")
        nameLabel.Name = "GearLabel"
        nameLabel.AnchorPoint = Vector2.new(0.5, 1)
        nameLabel.Position = UDim2.new(0.5, 0, 1, -3)
        nameLabel.Size = UDim2.new(1, -6, 0, 12)
        nameLabel.BackgroundTransparency = 1
        nameLabel.Text = ""
        nameLabel.TextColor3 = Color3.fromRGB(220, 220, 230)
        nameLabel.TextSize = 10
        nameLabel.Font = Enum.Font.GothamBold
        nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
        nameLabel.Parent = btn

        btn.MouseButton1Click:Connect(function()
            Remotes.SelectHotbarSlot:FireServer(slot)
        end)

        slotButtons[slot] = btn
    end

    -- "Inventar ist voll" toast, fades in/out
    toastLabel = Instance.new("TextLabel")
    toastLabel.Name = "HotbarToast"
    toastLabel.AnchorPoint = Vector2.new(0.5, 1)
    toastLabel.Position = UDim2.new(0.5, 0, 1, -(BOTTOM_MARGIN + SLOT_SIZE + 20))
    toastLabel.Size = UDim2.fromOffset(240, 30)
    toastLabel.BackgroundColor3 = Color3.fromRGB(200, 40, 40)
    toastLabel.BackgroundTransparency = 0.2
    toastLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
    toastLabel.Font = Enum.Font.GothamBold
    toastLabel.TextSize = 14
    toastLabel.Text = "Inventar ist voll"
    toastLabel.Visible = false
    toastLabel.Parent = screenGui

    local toastCorner = Instance.new("UICorner")
    toastCorner.CornerRadius = UDim.new(0, 6)
    toastCorner.Parent = toastLabel
end

-- ============================================================
-- STATE RENDER
-- ============================================================

local function renderSlot(slot: number)
    local btn = slotButtons[slot]
    if not btn then
        return
    end

    local gearId = currentState.hotbar[slot]
    if gearId == "" then
        gearId = nil
    end
    local gear = gearId and GEAR_BY_ID[gearId] or nil

    local brainrot = currentState.hotbarBrainrots[slot]
    if brainrot == false or brainrot == "" then
        brainrot = nil
    end

    local iconImage = btn:FindFirstChild("IconImage") :: ImageLabel
    local nameLabel = btn:FindFirstChild("GearLabel") :: TextLabel
    local stroke = btn:FindFirstChild("Outline") :: UIStroke
    local iconCorner = iconImage:FindFirstChildOfClass("UICorner")

    local isEquipped = slot == currentState.equippedSlot
    local highlightColor = Color3.fromRGB(255, 220, 60)

    if gear then
        iconImage.Image = GearIcons.getHotbar(gear.id)
        iconImage.ImageColor3 = Color3.fromRGB(255, 255, 255)
        if iconCorner then
            iconCorner.CornerRadius = gear.kind == "carpet" and UDim.new(0, 4) or UDim.new(1, 0)
        end
        nameLabel.Text = gear.name
    elseif brainrot and type(brainrot) == "table" then
        local name = brainrot.brainrotName or "?"
        local rarityKey = brainrot.rarity or (BrainrotData[name] and BrainrotData[name].rarity) or "Common"
        local rarityInfo = RarityConfig[rarityKey]
        local tint = (rarityInfo and rarityInfo.color) or Color3.fromRGB(150, 150, 150)
        -- No gear icon mapping for brainrots yet → show a tinted placeholder.
        iconImage.Image = ""
        iconImage.ImageColor3 = tint
        btn.BackgroundColor3 = isEquipped and Color3.fromRGB(50, 40, 70) or Color3.fromRGB(32, 24, 48)
        if iconCorner then
            iconCorner.CornerRadius = UDim.new(0, 6)
        end
        nameLabel.Text = name
        highlightColor = tint
    else
        iconImage.Image = ""
        iconImage.ImageColor3 = Color3.fromRGB(255, 255, 255)
        nameLabel.Text = ""
    end

    if isEquipped and (gear or (brainrot and type(brainrot) == "table")) then
        stroke.Color = highlightColor
        stroke.Thickness = 3
        if gear then
            btn.BackgroundColor3 = Color3.fromRGB(50, 45, 25)
        end
    else
        stroke.Color = Color3.fromRGB(70, 70, 90)
        stroke.Thickness = 1.5
        if not (brainrot and type(brainrot) == "table") then
            btn.BackgroundColor3 = Color3.fromRGB(25, 25, 35)
        end
    end
end

local function renderAll()
    for slot = 1, HOTBAR_SIZE do
        renderSlot(slot)
    end
end

local function applyState(state)
    if type(state) ~= "table" then
        return
    end
    currentState.ownedGears = state.ownedGears or {}
    currentState.hotbar = state.hotbar or {}
    currentState.hotbarBrainrots = state.hotbarBrainrots or {}
    currentState.equippedSlot = state.equippedSlot or 0
    renderAll()
end

-- ============================================================
-- TOAST
-- ============================================================

local lastToast = 0
local function showToast(text: string)
    if not toastLabel then
        return
    end
    toastLabel.Text = text
    toastLabel.Visible = true
    lastToast = os.clock()
    task.delay(2, function()
        if os.clock() - lastToast >= 2 and toastLabel then
            toastLabel.Visible = false
        end
    end)
end

-- ============================================================
-- PUBLIC API
-- ============================================================

function HotbarUI.getState()
    return currentState
end

function HotbarUI.getEquippedGearId(): string?
    local slot = currentState.equippedSlot
    if slot <= 0 then
        return nil
    end
    -- If the slot holds a brainrot, there's no gear active on this hand.
    local brainrot = currentState.hotbarBrainrots[slot]
    if brainrot and type(brainrot) == "table" then
        return nil
    end
    local id = currentState.hotbar[slot]
    if id == "" then
        return nil
    end
    return id
end

function HotbarUI.getEquippedBrainrot(): any?
    local slot = currentState.equippedSlot
    if slot <= 0 then
        return nil
    end
    local br = currentState.hotbarBrainrots[slot]
    if br and type(br) == "table" then
        return br
    end
    return nil
end

--- Expose a signal-like callback so GearClient can react to state changes.
local stateListeners: { (any) -> () } = {}
function HotbarUI.onStateChanged(callback: (any) -> ())
    table.insert(stateListeners, callback)
end

local function fireStateListeners()
    for _, cb in ipairs(stateListeners) do
        task.spawn(cb, currentState)
    end
end

function HotbarUI.showInventoryFullToast()
    showToast("Inventar ist voll")
end

-- ============================================================
-- INIT
-- ============================================================

local function bindIconLiveUpdates()
    task.spawn(function()
        local pg = localPlayer:WaitForChild("PlayerGui")
        local container = pg:WaitForChild("GearIcons", 10)
        if not container then
            return
        end

        local function bindFolder(folder: Instance?)
            if not folder then
                return
            end
            for _, child in ipairs(folder:GetChildren()) do
                if child:IsA("ImageLabel") then
                    child:GetPropertyChangedSignal("Image"):Connect(renderAll)
                end
            end
            folder.ChildAdded:Connect(function(child)
                if child:IsA("ImageLabel") then
                    child:GetPropertyChangedSignal("Image"):Connect(renderAll)
                end
            end)
        end

        bindFolder(container:FindFirstChild("Hotbar"))
        bindFolder(container:FindFirstChild("Shop"))
        -- One render after binding so icons that became available between
        -- buildUI and now light up without needing another state update.
        renderAll()
    end)
end

function HotbarUI.init()
    buildUI()
    bindIconLiveUpdates()

    Remotes.UpdateGearState.OnClientEvent:Connect(function(state)
        applyState(state)
        fireStateListeners()
    end)

    -- Pull initial state (in case UpdateGearState fires before we connected).
    task.spawn(function()
        local data = Remotes.GetPlayerData:InvokeServer()
        if data then
            local hotbarArr = {}
            local brainrotsArr = {}
            if type(data.hotbar) == "table" then
                for slot = 1, HOTBAR_SIZE do
                    hotbarArr[slot] = data.hotbar[slot] or ""
                end
            end
            if type(data.hotbarBrainrots) == "table" then
                for slot = 1, HOTBAR_SIZE do
                    brainrotsArr[slot] = data.hotbarBrainrots[slot] or false
                end
            end
            applyState({
                ownedGears = data.ownedGears,
                hotbar = hotbarArr,
                hotbarBrainrots = brainrotsArr,
                equippedSlot = data.equippedSlot or 0,
            })
            fireStateListeners()
        end
    end)

    -- Numeric hotkeys 1..9
    UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if gameProcessed then
            return
        end
        for slot, keycode in pairs(NUMBER_KEYCODES) do
            if input.KeyCode == keycode then
                Remotes.SelectHotbarSlot:FireServer(slot)
                break
            end
        end
    end)

    -- "Inventar ist voll" comes through StealFailed (existing shared channel).
    Remotes.StealFailed.OnClientEvent:Connect(function(msg)
        if type(msg) == "string" and msg:lower():find("inventar ist voll") then
            showToast("Inventar ist voll")
        end
    end)

    print("[HotbarUI] Initialized.")
end

return HotbarUI
