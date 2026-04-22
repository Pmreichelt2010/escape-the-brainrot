--!strict
--[[
    ShopUI Module
    Robux shop window. Card-grid design, no icons/emojis for now — each card
    has a blank image slot at the top that later gets populated with an icon.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
local ShopData = require(game.ReplicatedStorage.Shared.ShopData)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- ============================================================
-- THEME
-- ============================================================

local COLORS = {
    panelBackground = Color3.fromRGB(38, 20, 60),
    panelTransparency = 0.25,
    panelBorder = Color3.fromRGB(140, 90, 220),
    titleBar = Color3.fromRGB(26, 24, 46),
    titleAccent = Color3.fromRGB(180, 130, 255),
    titleText = Color3.fromRGB(245, 240, 255),

    cardBackground = Color3.fromRGB(28, 30, 50),
    cardBorder = Color3.fromRGB(70, 60, 120),
    cardImageSlot = Color3.fromRGB(20, 22, 38),

    nameText = Color3.fromRGB(245, 240, 255),
    descText = Color3.fromRGB(160, 160, 180),

    buyButtonTop = Color3.fromRGB(70, 220, 120),
    buyButtonBottom = Color3.fromRGB(30, 160, 70),
    buyButtonStroke = Color3.fromRGB(20, 120, 50),
    buyText = Color3.fromRGB(255, 255, 255),
    buyShadow = Color3.fromRGB(10, 60, 25),

    scrollBar = Color3.fromRGB(80, 70, 130),
}

local CARD_SIZE = Vector2.new(290, 240)
local CARD_GAP = 14

-- ============================================================
-- HELPERS
-- ============================================================

local function addCorner(instance: Instance, radius: number): UICorner
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, radius)
    corner.Parent = instance
    return corner
end

local function addStroke(instance: Instance, color: Color3, thickness: number, transparency: number?): UIStroke
    local stroke = Instance.new("UIStroke")
    stroke.Color = color
    stroke.Thickness = thickness
    stroke.Transparency = transparency or 0
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = instance
    return stroke
end

local function addGradient(instance: Instance, colorTop: Color3, colorBottom: Color3, rotation: number?): UIGradient
    local gradient = Instance.new("UIGradient")
    gradient.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, colorTop),
        ColorSequenceKeypoint.new(1, colorBottom),
    })
    gradient.Rotation = rotation or 90
    gradient.Parent = instance
    return gradient
end

local function buildCard(parent: Instance, item: { [string]: any }): Frame
    local card = Instance.new("Frame")
    card.Name = "Card_" .. tostring(item.id)
    card.Size = UDim2.fromOffset(CARD_SIZE.X, CARD_SIZE.Y)
    card.BackgroundColor3 = COLORS.cardBackground
    card.BorderSizePixel = 0
    card.LayoutOrder = item.order
    card.Parent = parent

    addCorner(card, 10)
    addStroke(card, COLORS.cardBorder, 1, 0.2)

    -- Image slot (blank for now — later gets the item icon)
    local imageSlot = Instance.new("Frame")
    imageSlot.Name = "ImageSlot"
    imageSlot.Position = UDim2.fromOffset(12, 12)
    imageSlot.Size = UDim2.new(1, -24, 0, 96)
    imageSlot.BackgroundColor3 = COLORS.cardImageSlot
    imageSlot.BorderSizePixel = 0
    imageSlot.Parent = card
    addCorner(imageSlot, 8)

    -- Name
    local nameLabel = Instance.new("TextLabel")
    nameLabel.Name = "Name"
    nameLabel.Position = UDim2.fromOffset(12, 116)
    nameLabel.Size = UDim2.new(1, -24, 0, 22)
    nameLabel.BackgroundTransparency = 1
    nameLabel.Text = item.name
    nameLabel.TextColor3 = COLORS.nameText
    nameLabel.TextSize = 18
    nameLabel.Font = Enum.Font.GothamBold
    nameLabel.TextXAlignment = Enum.TextXAlignment.Left
    nameLabel.TextYAlignment = Enum.TextYAlignment.Center
    nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
    nameLabel.Parent = card

    -- Description
    local descLabel = Instance.new("TextLabel")
    descLabel.Name = "Desc"
    descLabel.Position = UDim2.fromOffset(12, 140)
    descLabel.Size = UDim2.new(1, -24, 0, 42)
    descLabel.BackgroundTransparency = 1
    descLabel.Text = item.description
    descLabel.TextColor3 = COLORS.descText
    descLabel.TextSize = 12
    descLabel.Font = Enum.Font.Gotham
    descLabel.TextXAlignment = Enum.TextXAlignment.Left
    descLabel.TextYAlignment = Enum.TextYAlignment.Top
    descLabel.TextWrapped = true
    descLabel.Parent = card

    -- Buy button
    local buyBtn = Instance.new("TextButton")
    buyBtn.Name = "BuyBtn"
    buyBtn.AnchorPoint = Vector2.new(0.5, 1)
    buyBtn.Position = UDim2.new(0.5, 0, 1, -12)
    buyBtn.Size = UDim2.new(1, -24, 0, 40)
    buyBtn.BackgroundColor3 = COLORS.buyButtonTop
    buyBtn.AutoButtonColor = false
    buyBtn.Text = string.format("BUY  •  %d R$", item.robuxPrice)
    buyBtn.TextColor3 = COLORS.buyText
    buyBtn.TextSize = 20
    buyBtn.Font = Enum.Font.GothamBlack
    buyBtn.TextStrokeColor3 = COLORS.buyShadow
    buyBtn.TextStrokeTransparency = 0
    buyBtn.Parent = card
    addCorner(buyBtn, 8)
    addGradient(buyBtn, COLORS.buyButtonTop, COLORS.buyButtonBottom)
    addStroke(buyBtn, COLORS.buyButtonStroke, 1.5, 0)

    -- Hover/press feedback without changing the core color
    buyBtn.MouseEnter:Connect(function()
        buyBtn.BackgroundTransparency = 0.1
    end)
    buyBtn.MouseLeave:Connect(function()
        buyBtn.BackgroundTransparency = 0
    end)

    buyBtn.MouseButton1Click:Connect(function()
        local productId = GameConfig.DEV_PRODUCTS[item.devProductKey]
        if productId and productId > 0 then
            MarketplaceService:PromptProductPurchase(player, productId)
        else
            warn("[ShopUI] DevProduct not configured for: " .. tostring(item.devProductKey))
        end
    end)

    return card
end

-- ============================================================
-- MAIN
-- ============================================================

local ShopUI = {}

function ShopUI.create()
    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = "ShopGui"
    screenGui.ResetOnSpawn = false
    screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    screenGui.IgnoreGuiInset = true

    -- ----- Main window ------------------------------------------
    local shopFrame = Instance.new("Frame")
    shopFrame.Name = "ShopFrame"
    shopFrame.AnchorPoint = Vector2.new(0.5, 0.5)
    shopFrame.Position = UDim2.fromScale(0.5, 0.5)
    shopFrame.Size = UDim2.fromOffset(640, 540)
    shopFrame.BackgroundColor3 = COLORS.panelBackground
    shopFrame.BackgroundTransparency = COLORS.panelTransparency
    shopFrame.BorderSizePixel = 0
    shopFrame.Visible = false
    shopFrame.Parent = screenGui
    addCorner(shopFrame, 14)
    addStroke(shopFrame, COLORS.panelBorder, 2, 0.2)

    -- Glow behind the panel (subtle purple bloom)
    local outerGlow = Instance.new("Frame")
    outerGlow.Name = "OuterGlow"
    outerGlow.AnchorPoint = Vector2.new(0.5, 0.5)
    outerGlow.Position = UDim2.fromScale(0.5, 0.5)
    outerGlow.Size = UDim2.new(1, 60, 1, 60)
    outerGlow.BackgroundColor3 = COLORS.panelBorder
    outerGlow.BackgroundTransparency = 0.88
    outerGlow.ZIndex = 0
    outerGlow.Parent = shopFrame
    addCorner(outerGlow, 24)

    -- ----- Title bar --------------------------------------------
    local titleBar = Instance.new("Frame")
    titleBar.Name = "TitleBar"
    titleBar.Size = UDim2.new(1, 0, 0, 52)
    titleBar.BackgroundColor3 = COLORS.titleBar
    titleBar.BorderSizePixel = 0
    titleBar.Parent = shopFrame
    addCorner(titleBar, 14)

    -- Mask to square off the title bar's bottom corners
    local titleMask = Instance.new("Frame")
    titleMask.Name = "BottomMask"
    titleMask.Position = UDim2.new(0, 0, 1, -14)
    titleMask.Size = UDim2.new(1, 0, 0, 14)
    titleMask.BackgroundColor3 = COLORS.titleBar
    titleMask.BorderSizePixel = 0
    titleMask.Parent = titleBar

    -- Thin accent line under the title bar
    local accentLine = Instance.new("Frame")
    accentLine.Name = "Accent"
    accentLine.AnchorPoint = Vector2.new(0, 1)
    accentLine.Position = UDim2.fromScale(0, 1)
    accentLine.Size = UDim2.new(1, 0, 0, 2)
    accentLine.BackgroundColor3 = COLORS.titleAccent
    accentLine.BorderSizePixel = 0
    accentLine.Parent = titleBar

    local titleLabel = Instance.new("TextLabel")
    titleLabel.Name = "Title"
    titleLabel.AnchorPoint = Vector2.new(0, 0.5)
    titleLabel.Position = UDim2.new(0, 22, 0.5, 0)
    titleLabel.Size = UDim2.new(1, -60, 1, 0)
    titleLabel.BackgroundTransparency = 1
    titleLabel.Text = "SHOP"
    titleLabel.TextColor3 = COLORS.titleText
    titleLabel.TextSize = 22
    titleLabel.Font = Enum.Font.GothamBlack
    titleLabel.TextXAlignment = Enum.TextXAlignment.Left
    titleLabel.Parent = titleBar

    -- Close button
    local closeButton = Instance.new("TextButton")
    closeButton.Name = "CloseButton"
    closeButton.AnchorPoint = Vector2.new(1, 0.5)
    closeButton.Position = UDim2.new(1, -14, 0.5, 0)
    closeButton.Size = UDim2.fromOffset(32, 32)
    closeButton.BackgroundColor3 = COLORS.cardBackground
    closeButton.Text = "X"
    closeButton.TextColor3 = COLORS.titleText
    closeButton.TextSize = 16
    closeButton.Font = Enum.Font.GothamBold
    closeButton.AutoButtonColor = false
    closeButton.Parent = titleBar
    addCorner(closeButton, 8)
    addStroke(closeButton, COLORS.cardBorder, 1, 0.2)

    closeButton.MouseEnter:Connect(function()
        closeButton.BackgroundColor3 = Color3.fromRGB(60, 40, 80)
    end)
    closeButton.MouseLeave:Connect(function()
        closeButton.BackgroundColor3 = COLORS.cardBackground
    end)

    -- ----- Scroll / grid ----------------------------------------
    local shopScroll = Instance.new("ScrollingFrame")
    shopScroll.Name = "ShopScroll"
    shopScroll.Position = UDim2.fromOffset(0, 54)
    shopScroll.Size = UDim2.new(1, 0, 1, -54)
    shopScroll.BackgroundTransparency = 1
    shopScroll.BorderSizePixel = 0
    shopScroll.ScrollBarThickness = 5
    shopScroll.ScrollBarImageColor3 = COLORS.scrollBar
    shopScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    shopScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    shopScroll.Parent = shopFrame

    local gridLayout = Instance.new("UIGridLayout")
    gridLayout.CellSize = UDim2.fromOffset(CARD_SIZE.X, CARD_SIZE.Y)
    gridLayout.CellPadding = UDim2.fromOffset(CARD_GAP, CARD_GAP)
    gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
    gridLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    gridLayout.Parent = shopScroll

    local scrollPadding = Instance.new("UIPadding")
    scrollPadding.PaddingTop = UDim.new(0, 16)
    scrollPadding.PaddingBottom = UDim.new(0, 16)
    scrollPadding.PaddingLeft = UDim.new(0, 16)
    scrollPadding.PaddingRight = UDim.new(0, 16)
    scrollPadding.Parent = shopScroll

    -- ----- Populate cards ---------------------------------------
    for _, item in ipairs(ShopData.robuxItems) do
        buildCard(shopScroll, item)
    end

    screenGui.Parent = playerGui

    return {
        screenGui = screenGui,
        shopFrame = shopFrame,
        closeButton = closeButton,
        shopScroll = shopScroll,
    }
end

function ShopUI.init()
    local ui = ShopUI.create()

    ui.closeButton.MouseButton1Click:Connect(function()
        ui.shopFrame.Visible = false
    end)

    return ui.shopFrame
end

return ShopUI
