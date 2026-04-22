--[[
	StarterPackUI Module
	Shows a centered panel listing starter packs.
	Opens automatically on the player's first spawn of the session.
	Contains a free "Claim!" pack and Robux-paid packs.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TweenService = game:GetService("TweenService")

local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
local StarterPackData = require(game.ReplicatedStorage.Shared.StarterPackData)
local Util = require(game.ReplicatedStorage.Shared.Util)

local Remotes = game.ReplicatedStorage.Remotes

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local StarterPackUI = {}

-- ============================================================
-- CONFIGURATION
-- ============================================================

local COLORS = {
    backdrop = Color3.fromRGB(0, 0, 0),
    panelBackground = Color3.fromRGB(28, 28, 40),
    titleBar = Color3.fromRGB(40, 40, 55),
    titleText = Color3.fromRGB(255, 255, 255),
    cardBackground = Color3.fromRGB(42, 42, 58),
    cardText = Color3.fromRGB(235, 235, 240),
    subText = Color3.fromRGB(170, 170, 185),
    rewardText = Color3.fromRGB(255, 220, 80),
    buttonText = Color3.fromRGB(255, 255, 255),
    disabled = Color3.fromRGB(110, 110, 110),
    accent = Color3.fromRGB(0, 170, 255),
}

local PANEL_SIZE = UDim2.fromOffset(460, 480)
local CARD_HEIGHT = 82

-- Track UI state across respawns
local uiRefs = nil -- populated once, then reused
local isClaimed = false -- true once the free starter pack has been claimed
local pedestalModel = nil -- workspace.Shops.StarterPackPedestal, set after WaitForChild

-- ============================================================
-- HELPERS
-- ============================================================

--- Format a reward number (e.g. 10000 → "$10,000")
local function formatReward(amount: number): string
    return Util.formatMoney(amount)
end

--- Format the price label shown on the buy/claim button
local function formatPriceLabel(pack): string
    if pack.currency == "Free" then
        return pack.buttonText or "Claim!"
    elseif pack.currency == "Robux" then
        return pack.cost .. " R$"
    end
    return "?"
end

-- ============================================================
-- UI CONSTRUCTION
-- ============================================================

local function createCard(parent: Instance, pack): Frame
    local card = Instance.new("Frame")
    card.Name = "Pack_" .. pack.id
    card.Size = UDim2.new(1, 0, 0, CARD_HEIGHT)
    card.BackgroundColor3 = COLORS.cardBackground
    card.BorderSizePixel = 0
    card.LayoutOrder = pack.order
    card.Parent = parent

    local cardCorner = Instance.new("UICorner")
    cardCorner.CornerRadius = UDim.new(0, 8)
    cardCorner.Parent = card

    local stroke = Instance.new("UIStroke")
    stroke.Color = pack.color
    stroke.Thickness = 2
    stroke.Transparency = 0.4
    stroke.Parent = card

    -- Colored indicator bar (left edge)
    local indicator = Instance.new("Frame")
    indicator.Name = "Indicator"
    indicator.Size = UDim2.new(0, 5, 1, -16)
    indicator.Position = UDim2.new(0, 8, 0, 8)
    indicator.BackgroundColor3 = pack.color
    indicator.BorderSizePixel = 0
    indicator.Parent = card

    local indCorner = Instance.new("UICorner")
    indCorner.CornerRadius = UDim.new(0, 3)
    indCorner.Parent = indicator

    -- Name
    local nameLabel = Instance.new("TextLabel")
    nameLabel.Name = "Name"
    nameLabel.Position = UDim2.new(0, 24, 0, 8)
    nameLabel.Size = UDim2.new(0.55, -24, 0, 24)
    nameLabel.BackgroundTransparency = 1
    nameLabel.Text = pack.name
    nameLabel.TextColor3 = COLORS.cardText
    nameLabel.TextSize = 18
    nameLabel.Font = Enum.Font.GothamBold
    nameLabel.TextXAlignment = Enum.TextXAlignment.Left
    nameLabel.Parent = card

    -- Description
    local descLabel = Instance.new("TextLabel")
    descLabel.Name = "Desc"
    descLabel.Position = UDim2.new(0, 24, 0, 32)
    descLabel.Size = UDim2.new(0.55, -24, 0, 18)
    descLabel.BackgroundTransparency = 1
    descLabel.Text = pack.description
    descLabel.TextColor3 = COLORS.subText
    descLabel.TextSize = 12
    descLabel.Font = Enum.Font.Gotham
    descLabel.TextXAlignment = Enum.TextXAlignment.Left
    descLabel.Parent = card

    -- Reward amount
    local rewardLabel = Instance.new("TextLabel")
    rewardLabel.Name = "Reward"
    rewardLabel.Position = UDim2.new(0, 24, 0, 52)
    rewardLabel.Size = UDim2.new(0.55, -24, 0, 22)
    rewardLabel.BackgroundTransparency = 1
    rewardLabel.Text = formatReward(pack.reward)
    rewardLabel.TextColor3 = COLORS.rewardText
    rewardLabel.TextSize = 16
    rewardLabel.Font = Enum.Font.GothamBold
    rewardLabel.TextXAlignment = Enum.TextXAlignment.Left
    rewardLabel.Parent = card

    -- Action button (Claim! or price)
    local btn = Instance.new("TextButton")
    btn.Name = "Action"
    btn.AnchorPoint = Vector2.new(1, 0.5)
    btn.Position = UDim2.new(1, -12, 0.5, 0)
    btn.Size = UDim2.fromOffset(130, 48)
    btn.BackgroundColor3 = pack.color
    btn.BorderSizePixel = 0
    btn.Text = formatPriceLabel(pack)
    btn.TextColor3 = COLORS.buttonText
    btn.TextSize = 16
    btn.Font = Enum.Font.GothamBold
    btn.AutoButtonColor = false
    btn.Active = true
    btn.Selectable = true
    btn.Parent = card

    local btnCorner = Instance.new("UICorner")
    btnCorner.CornerRadius = UDim.new(0, 8)
    btnCorner.Parent = btn

    -- Hover brighten
    btn.MouseEnter:Connect(function()
        if not btn.Active then
            return
        end
        TweenService:Create(btn, TweenInfo.new(0.12), {
            BackgroundColor3 = Color3.new(
                math.min(pack.color.R + 0.12, 1),
                math.min(pack.color.G + 0.12, 1),
                math.min(pack.color.B + 0.12, 1)
            ),
        }):Play()
    end)
    btn.MouseLeave:Connect(function()
        if not btn.Active then
            return
        end
        TweenService:Create(btn, TweenInfo.new(0.12), {
            BackgroundColor3 = pack.color,
        }):Play()
    end)

    -- Click handler
    btn.MouseButton1Click:Connect(function()
        -- Once the free pack is marked Claimed we disable the button visually;
        -- guard against that here. For Robux packs `Active` stays true always.
        if not btn.Active then
            print("[StarterPackUI] Click on inactive button ignored: " .. pack.id)
            return
        end

        print("[StarterPackUI] Button clicked: " .. pack.id .. " (" .. pack.currency .. ")")

        if pack.currency == "Free" then
            Remotes.ClaimFreeStarter:FireServer()
        elseif pack.currency == "Robux" then
            local productId = GameConfig.DEV_PRODUCTS[pack.devProductKey]
            if productId and productId > 0 then
                MarketplaceService:PromptProductPurchase(player, productId)
            else
                warn("[StarterPackUI] Dev product not configured: " .. tostring(pack.devProductKey))
            end
        end
    end)

    -- Expose references for later state updates (e.g. disabling on claim)
    return card, btn
end

local function createUI()
    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = "StarterPackGui"
    screenGui.ResetOnSpawn = false
    screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    screenGui.DisplayOrder = 100 -- above other UIs
    screenGui.Enabled = false

    -- Dark backdrop that dims the screen behind the panel
    local backdrop = Instance.new("Frame")
    backdrop.Name = "Backdrop"
    backdrop.Size = UDim2.fromScale(1, 1)
    backdrop.BackgroundColor3 = COLORS.backdrop
    backdrop.BackgroundTransparency = 0.45
    backdrop.BorderSizePixel = 0
    backdrop.Parent = screenGui

    -- Centered panel
    local panel = Instance.new("Frame")
    panel.Name = "Panel"
    panel.AnchorPoint = Vector2.new(0.5, 0.5)
    panel.Position = UDim2.fromScale(0.5, 0.5)
    panel.Size = PANEL_SIZE
    panel.BackgroundColor3 = COLORS.panelBackground
    panel.BorderSizePixel = 0
    panel.Parent = screenGui

    local panelCorner = Instance.new("UICorner")
    panelCorner.CornerRadius = UDim.new(0, 12)
    panelCorner.Parent = panel

    local panelStroke = Instance.new("UIStroke")
    panelStroke.Color = COLORS.accent
    panelStroke.Thickness = 2
    panelStroke.Transparency = 0.5
    panelStroke.Parent = panel

    -- Title bar
    local titleBar = Instance.new("Frame")
    titleBar.Name = "TitleBar"
    titleBar.Size = UDim2.new(1, 0, 0, 48)
    titleBar.BackgroundColor3 = COLORS.titleBar
    titleBar.BorderSizePixel = 0
    titleBar.Parent = panel

    local titleBarCorner = Instance.new("UICorner")
    titleBarCorner.CornerRadius = UDim.new(0, 12)
    titleBarCorner.Parent = titleBar

    -- Mask the bottom corners of the title bar so only top is rounded
    local titleMask = Instance.new("Frame")
    titleMask.Size = UDim2.new(1, 0, 0, 12)
    titleMask.Position = UDim2.new(0, 0, 1, -12)
    titleMask.BackgroundColor3 = COLORS.titleBar
    titleMask.BorderSizePixel = 0
    titleMask.Parent = titleBar

    local titleLabel = Instance.new("TextLabel")
    titleLabel.Size = UDim2.fromScale(1, 1)
    titleLabel.BackgroundTransparency = 1
    titleLabel.Text = "Starter Packs"
    titleLabel.TextColor3 = COLORS.titleText
    titleLabel.TextSize = 22
    titleLabel.Font = Enum.Font.GothamBold
    titleLabel.Parent = titleBar

    -- Close button
    local closeBtn = Instance.new("TextButton")
    closeBtn.Name = "Close"
    closeBtn.AnchorPoint = Vector2.new(1, 0.5)
    closeBtn.Position = UDim2.new(1, -8, 0.5, 0)
    closeBtn.Size = UDim2.fromOffset(32, 32)
    closeBtn.BackgroundTransparency = 1
    closeBtn.Text = "X"
    closeBtn.TextColor3 = COLORS.titleText
    closeBtn.TextSize = 18
    closeBtn.Font = Enum.Font.GothamBold
    closeBtn.Parent = titleBar

    -- Card list container
    local scroll = Instance.new("ScrollingFrame")
    scroll.Name = "Packs"
    scroll.Position = UDim2.new(0, 0, 0, 48)
    scroll.Size = UDim2.new(1, 0, 1, -48)
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 4
    scroll.ScrollBarImageColor3 = Color3.fromRGB(80, 80, 90)
    scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.Parent = panel

    local layout = Instance.new("UIListLayout")
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 10)
    layout.Parent = scroll

    local padding = Instance.new("UIPadding")
    padding.PaddingTop = UDim.new(0, 12)
    padding.PaddingBottom = UDim.new(0, 12)
    padding.PaddingLeft = UDim.new(0, 12)
    padding.PaddingRight = UDim.new(0, 12)
    padding.Parent = scroll

    -- Create a card for each pack; keep refs by pack id so we can update state
    local cardButtons = {} -- [packId] = button
    for _, pack in ipairs(StarterPackData) do
        local _, btn = createCard(scroll, pack)
        cardButtons[pack.id] = btn
    end

    -- Wire up close behavior (X button only).
    -- NOTE: we deliberately do NOT close on backdrop-click — backdrop.InputBegan
    -- also fires for clicks on overlapping panel buttons (like Claim!), which
    -- would hide the UI before the click feedback is shown.
    local function hide()
        screenGui.Enabled = false
    end
    closeBtn.MouseButton1Click:Connect(hide)

    screenGui.Parent = playerGui

    return {
        screenGui = screenGui,
        cardButtons = cardButtons,
    }
end

-- ============================================================
-- STATE UPDATES
-- ============================================================

--- Mark the free pack button as "Claimed" and disabled
local function markFreeClaimed()
    if not uiRefs then
        return
    end
    local btn = uiRefs.cardButtons["free"]
    if not btn then
        return
    end
    btn.Text = "Claimed"
    btn.BackgroundColor3 = COLORS.disabled
    btn.Active = false
    btn.AutoButtonColor = false
end

--- Hide the pedestal for the local player only (other players still see it).
--- Uses LocalTransparencyModifier for parts, and disables visual + interactive
--- children like PointLight, ParticleEmitter, BillboardGui, ProximityPrompt.
local function hidePedestalLocally()
    if not pedestalModel then
        return
    end
    for _, inst in ipairs(pedestalModel:GetDescendants()) do
        if inst:IsA("BasePart") then
            inst.LocalTransparencyModifier = 1
        elseif inst:IsA("PointLight") or inst:IsA("SpotLight") or inst:IsA("SurfaceLight") then
            inst.Enabled = false
        elseif inst:IsA("ParticleEmitter") then
            inst.Enabled = false
        elseif inst:IsA("BillboardGui") or inst:IsA("SurfaceGui") then
            inst.Enabled = false
        elseif inst:IsA("ProximityPrompt") then
            inst.Enabled = false
        end
    end
end

-- ============================================================
-- PUBLIC API
-- ============================================================

function StarterPackUI.show()
    if not uiRefs then
        uiRefs = createUI()
    end
    uiRefs.screenGui.Enabled = true
end

function StarterPackUI.hide()
    if uiRefs then
        uiRefs.screenGui.Enabled = false
    end
end

function StarterPackUI.init()
    -- Build UI up front so it's ready instantly on first interaction
    uiRefs = createUI()

    -- Server-side claim confirmation. The menu ALWAYS closes on any response
    -- (free or paid, success or server-rejected) so the button never feels dead.
    Remotes.StarterClaimed.OnClientEvent:Connect(function(packId: string, success: boolean, _payload: any)
        print("[StarterPackUI] StarterClaimed received: " .. tostring(packId) .. " success=" .. tostring(success))
        StarterPackUI.hide()
        if success and packId == "free" then
            isClaimed = true
            markFreeClaimed()
            hidePedestalLocally()
        end
    end)

    -- Listen globally to PromptTriggered on the client. This fires for ANY prompt
    -- the local player triggers — we filter to only our pedestal prompt below.
    -- This is more reliable than prompt.Triggered connected directly in a
    -- task.spawn, which sometimes doesn't fire depending on script lifecycle.
    ProximityPromptService.PromptTriggered:Connect(function(prompt, triggeringPlayer)
        if triggeringPlayer ~= player then
            return
        end
        if prompt.Name ~= "OpenPrompt" then
            return
        end
        if not pedestalModel or not prompt:IsDescendantOf(pedestalModel) then
            return
        end
        if isClaimed then
            return
        end
        print("[StarterPackUI] Prompt triggered — opening UI.")
        StarterPackUI.show()
    end)

    -- Wait for the pedestal built by the server, wire up references
    task.spawn(function()
        local shopsFolder = game.Workspace:WaitForChild("Shops", 15)
        if not shopsFolder then
            warn("[StarterPackUI] Workspace.Shops not found — pedestal interaction disabled.")
            return
        end

        pedestalModel = shopsFolder:WaitForChild("StarterPackPedestal", 15)
        if not pedestalModel then
            warn("[StarterPackUI] StarterPackPedestal not found in Workspace.Shops.")
            return
        end

        print("[StarterPackUI] Pedestal found, prompt handler active.")

        -- Fetch initial claim state. If already claimed on join (e.g. DataStore
        -- persisted true), hide the pedestal immediately.
        -- In DEBUG_MODE the server-side claim check is bypassed so the client
        -- must NOT pre-disable the button — otherwise the Claim handler sees
        -- btn.Active=false and ignores the click, which looks like "nothing
        -- happens when I press Claim".
        if GameConfig.DEBUG_MODE then
            print("[StarterPackUI] DEBUG_MODE: skipping auto-mark-claimed, button stays active.")
            return
        end

        local ok, data = pcall(function()
            return Remotes.GetPlayerData:InvokeServer()
        end)
        if ok and data and data.claimedFreeStarter then
            isClaimed = true
            markFreeClaimed()
            hidePedestalLocally()
        end
    end)

    print("[StarterPackUI] Initialized.")
end

return StarterPackUI
