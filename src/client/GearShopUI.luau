--[[
	GearShopUI Module
	Standalone gear-shop window styled to match the Robux shop (purple
	translucent panel, dark title bar with accent line, solid card grid).
	Shows the 9 gears with:
	- Name, description, in-game price, optional Robux price
	- Buy button (in-game) / Buy-with-Robux button if devProductKey is set
	- "Owned" badge + "Sell" (in-game refund) when owned
	- Vertical scrolling grid of cards
	- X close button top-right

	Opens via GearShopUI.open() — called by the ProximityPrompt at the Gear
	stand and by the MainMenu "Gears" button.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
local GearIcons = require(script.Parent:WaitForChild("GearIcons"))
local ShopData = require(game.ReplicatedStorage.Shared.ShopData)
local Util = require(game.ReplicatedStorage.Shared.Util)

local Remotes = game.ReplicatedStorage.Remotes
local localPlayer = Players.LocalPlayer

local GearShopUI = {}

-- ============================================================
-- STATE
-- ============================================================

local screenGui: ScreenGui? = nil
local root: Frame? = nil
local scrollFrame: ScrollingFrame? = nil
local isOpen = false

local cards: {
    [string]: {
        frame: Frame,
        buyBtn: TextButton,
        buyRobuxBtn: TextButton?,
        sellBtn: TextButton,
        ownedBadge: TextLabel,
    },
} =
    {}

local currentOwned: { [string]: boolean } = {}

-- ============================================================
-- THEME (shop palette, 1:1)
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

    robuxButtonTop = Color3.fromRGB(80, 160, 255),
    robuxButtonBottom = Color3.fromRGB(30, 110, 210),
    robuxButtonStroke = Color3.fromRGB(20, 80, 170),
    robuxShadow = Color3.fromRGB(10, 40, 90),

    sellButtonTop = Color3.fromRGB(230, 90, 90),
    sellButtonBottom = Color3.fromRGB(170, 40, 40),
    sellButtonStroke = Color3.fromRGB(120, 20, 20),
    sellShadow = Color3.fromRGB(70, 10, 10),

    ownedBadgeBg = Color3.fromRGB(40, 120, 70),
    ownedBadgeBorder = Color3.fromRGB(90, 220, 140),
    ownedBadgeText = Color3.fromRGB(220, 255, 230),

    scrollBar = Color3.fromRGB(80, 70, 130),
}

local WINDOW_WIDTH = 640
local WINDOW_HEIGHT = 540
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

local function formatPrice(n: number): string
    if n >= 1e18 then
        return string.format("%.1fe%d", n / (10 ^ math.floor(math.log10(n))), math.floor(math.log10(n)))
    end
    return Util.formatMoney(n)
end

-- Gradient button matching the shop's buy button look, parameterised on colors.
local function makeGradientButton(
    parent: Instance,
    size: UDim2,
    position: UDim2,
    anchor: Vector2,
    text: string,
    topColor: Color3,
    botColor: Color3,
    strokeColor: Color3,
    shadow: Color3,
    textSize: number
): TextButton
    local btn = Instance.new("TextButton")
    btn.AnchorPoint = anchor
    btn.Position = position
    btn.Size = size
    btn.BackgroundColor3 = topColor
    btn.AutoButtonColor = false
    btn.Text = text
    btn.TextColor3 = COLORS.buyText
    btn.TextSize = textSize
    btn.Font = Enum.Font.GothamBlack
    btn.TextStrokeColor3 = shadow
    btn.TextStrokeTransparency = 0
    btn.Parent = parent
    addCorner(btn, 8)
    addGradient(btn, topColor, botColor)
    addStroke(btn, strokeColor, 1.5, 0)

    btn.MouseEnter:Connect(function()
        btn.BackgroundTransparency = 0.1
    end)
    btn.MouseLeave:Connect(function()
        btn.BackgroundTransparency = 0
    end)
    return btn
end

-- ============================================================
-- CARDS
-- ============================================================

local function buildCard(gear): Frame
    local card = Instance.new("Frame")
    card.Name = "Gear_" .. gear.id
    card.Size = UDim2.fromOffset(CARD_SIZE.X, CARD_SIZE.Y)
    card.BackgroundColor3 = COLORS.cardBackground
    card.BorderSizePixel = 0
    card.LayoutOrder = gear.order
    addCorner(card, 10)
    addStroke(card, COLORS.cardBorder, 1, 0.2)

    -- Image slot (icon placeholder, holds the gear's color gradient for now)
    local imageSlot = Instance.new("Frame")
    imageSlot.Name = "ImageSlot"
    imageSlot.Position = UDim2.fromOffset(12, 12)
    imageSlot.Size = UDim2.new(1, -24, 0, 96)
    imageSlot.BackgroundColor3 = COLORS.cardImageSlot
    imageSlot.BorderSizePixel = 0
    imageSlot.Parent = card
    addCorner(imageSlot, 8)

    -- Centered icon — image pulled from StarterGui.GearIcons.<gear.id>.
    -- Empty Image renders transparent, so the slot stays invisible until
    -- Patrick drops artwork into the hand-authored ImageLabel.
    local iconImage = Instance.new("ImageLabel")
    iconImage.Name = "IconImage"
    iconImage.AnchorPoint = Vector2.new(0.5, 0.5)
    iconImage.Position = UDim2.fromScale(0.5, 0.5)
    iconImage.Size = UDim2.fromOffset(64, 64)
    iconImage.BackgroundTransparency = 1
    iconImage.BorderSizePixel = 0
    iconImage.Image = GearIcons.getShop(gear.id)
    iconImage.ScaleType = Enum.ScaleType.Fit
    iconImage.Parent = imageSlot
    local iconCorner = Instance.new("UICorner")
    iconCorner.CornerRadius = gear.kind == "carpet" and UDim.new(0, 6) or UDim.new(1, 0)
    iconCorner.Parent = iconImage

    -- Owned badge overlays the image slot's top-right corner.
    local ownedBadge = Instance.new("TextLabel")
    ownedBadge.Name = "OwnedBadge"
    ownedBadge.AnchorPoint = Vector2.new(1, 0)
    ownedBadge.Position = UDim2.new(1, -8, 0, 8)
    ownedBadge.Size = UDim2.fromOffset(72, 24)
    ownedBadge.BackgroundColor3 = COLORS.ownedBadgeBg
    ownedBadge.Text = "OWNED"
    ownedBadge.TextColor3 = COLORS.ownedBadgeText
    ownedBadge.TextSize = 12
    ownedBadge.Font = Enum.Font.GothamBold
    ownedBadge.Visible = false
    ownedBadge.Parent = imageSlot
    addCorner(ownedBadge, 6)
    addStroke(ownedBadge, COLORS.ownedBadgeBorder, 1, 0.2)

    -- Name
    local nameLabel = Instance.new("TextLabel")
    nameLabel.Name = "Name"
    nameLabel.Position = UDim2.fromOffset(12, 116)
    nameLabel.Size = UDim2.new(1, -24, 0, 22)
    nameLabel.BackgroundTransparency = 1
    nameLabel.Text = gear.name
    nameLabel.TextColor3 = COLORS.nameText
    nameLabel.TextSize = 18
    nameLabel.Font = Enum.Font.GothamBold
    nameLabel.TextXAlignment = Enum.TextXAlignment.Left
    nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
    nameLabel.Parent = card

    -- Description
    local descLabel = Instance.new("TextLabel")
    descLabel.Name = "Desc"
    descLabel.Position = UDim2.fromOffset(12, 140)
    descLabel.Size = UDim2.new(1, -24, 0, 42)
    descLabel.BackgroundTransparency = 1
    descLabel.Text = gear.description
    descLabel.TextColor3 = COLORS.descText
    descLabel.TextSize = 12
    descLabel.Font = Enum.Font.Gotham
    descLabel.TextXAlignment = Enum.TextXAlignment.Left
    descLabel.TextYAlignment = Enum.TextYAlignment.Top
    descLabel.TextWrapped = true
    descLabel.Parent = card

    -- Bottom-row buttons: if the gear has a Robux price we show two narrow
    -- buttons side by side, otherwise one full-width buy button.
    local hasRobux = gear.robuxPrice and gear.robuxPrice > 0
    local buyBtn: TextButton
    local buyRobuxBtn: TextButton? = nil

    if hasRobux then
        local halfWidth = (CARD_SIZE.X - 24 - 8) / 2 -- 24px side pad + 8px gap
        buyBtn = makeGradientButton(
            card,
            UDim2.fromOffset(halfWidth, 40),
            UDim2.new(0, 12, 1, -12),
            Vector2.new(0, 1),
            "$" .. formatPrice(gear.price),
            COLORS.buyButtonTop,
            COLORS.buyButtonBottom,
            COLORS.buyButtonStroke,
            COLORS.buyShadow,
            16
        )
        buyBtn.Name = "BuyBtn"

        buyRobuxBtn = makeGradientButton(
            card,
            UDim2.fromOffset(halfWidth, 40),
            UDim2.new(1, -12, 1, -12),
            Vector2.new(1, 1),
            gear.robuxPrice .. " R$",
            COLORS.robuxButtonTop,
            COLORS.robuxButtonBottom,
            COLORS.robuxButtonStroke,
            COLORS.robuxShadow,
            16
        )
        buyRobuxBtn.Name = "BuyRobuxBtn"
    else
        buyBtn = makeGradientButton(
            card,
            UDim2.new(1, -24, 0, 40),
            UDim2.new(0.5, 0, 1, -12),
            Vector2.new(0.5, 1),
            "BUY  •  $" .. formatPrice(gear.price),
            COLORS.buyButtonTop,
            COLORS.buyButtonBottom,
            COLORS.buyButtonStroke,
            COLORS.buyShadow,
            20
        )
        buyBtn.Name = "BuyBtn"
    end

    buyBtn.MouseButton1Click:Connect(function()
        Remotes.BuyGear:FireServer(gear.id)
    end)

    if buyRobuxBtn then
        buyRobuxBtn.MouseButton1Click:Connect(function()
            local productId = GameConfig.DEV_PRODUCTS[gear.devProductKey]
            if productId and productId > 0 then
                MarketplaceService:PromptProductPurchase(localPlayer, productId)
            else
                warn("[GearShopUI] DevProduct not configured for: " .. tostring(gear.devProductKey))
            end
        end)
    end

    -- Sell button occupies the full bottom bar when the gear is owned.
    local sellBtn = makeGradientButton(
        card,
        UDim2.new(1, -24, 0, 40),
        UDim2.new(0.5, 0, 1, -12),
        Vector2.new(0.5, 1),
        "SELL  •  $" .. formatPrice(gear.price),
        COLORS.sellButtonTop,
        COLORS.sellButtonBottom,
        COLORS.sellButtonStroke,
        COLORS.sellShadow,
        20
    )
    sellBtn.Name = "SellBtn"
    sellBtn.Visible = false
    sellBtn.MouseButton1Click:Connect(function()
        Remotes.SellGear:FireServer(gear.id)
    end)

    cards[gear.id] = {
        frame = card,
        buyBtn = buyBtn,
        buyRobuxBtn = buyRobuxBtn,
        sellBtn = sellBtn,
        ownedBadge = ownedBadge,
    }

    return card
end

-- ============================================================
-- WINDOW
-- ============================================================

local function buildUI()
    screenGui = Instance.new("ScreenGui")
    screenGui.Name = "GearShopGui"
    screenGui.ResetOnSpawn = false
    screenGui.IgnoreGuiInset = false
    screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    screenGui.DisplayOrder = 11
    screenGui.Parent = localPlayer:WaitForChild("PlayerGui")

    root = Instance.new("Frame")
    root.Name = "GearShopRoot"
    root.AnchorPoint = Vector2.new(0.5, 0.5)
    root.Position = UDim2.fromScale(0.5, 0.5)
    root.Size = UDim2.fromOffset(WINDOW_WIDTH, WINDOW_HEIGHT)
    root.BackgroundColor3 = COLORS.panelBackground
    root.BackgroundTransparency = COLORS.panelTransparency
    root.BorderSizePixel = 0
    root.Visible = false
    root.Parent = screenGui
    addCorner(root, 14)
    addStroke(root, COLORS.panelBorder, 2, 0.2)

    local outerGlow = Instance.new("Frame")
    outerGlow.Name = "OuterGlow"
    outerGlow.AnchorPoint = Vector2.new(0.5, 0.5)
    outerGlow.Position = UDim2.fromScale(0.5, 0.5)
    outerGlow.Size = UDim2.new(1, 60, 1, 60)
    outerGlow.BackgroundColor3 = COLORS.panelBorder
    outerGlow.BackgroundTransparency = 0.88
    outerGlow.ZIndex = 0
    outerGlow.Parent = root
    addCorner(outerGlow, 24)

    -- Title bar
    local titleBar = Instance.new("Frame")
    titleBar.Name = "TitleBar"
    titleBar.Size = UDim2.new(1, 0, 0, 52)
    titleBar.BackgroundColor3 = COLORS.titleBar
    titleBar.BorderSizePixel = 0
    titleBar.Parent = root
    addCorner(titleBar, 14)

    local titleMask = Instance.new("Frame")
    titleMask.Name = "BottomMask"
    titleMask.Position = UDim2.new(0, 0, 1, -14)
    titleMask.Size = UDim2.new(1, 0, 0, 14)
    titleMask.BackgroundColor3 = COLORS.titleBar
    titleMask.BorderSizePixel = 0
    titleMask.Parent = titleBar

    local accentLine = Instance.new("Frame")
    accentLine.Name = "Accent"
    accentLine.AnchorPoint = Vector2.new(0, 1)
    accentLine.Position = UDim2.fromScale(0, 1)
    accentLine.Size = UDim2.new(1, 0, 0, 2)
    accentLine.BackgroundColor3 = COLORS.titleAccent
    accentLine.BorderSizePixel = 0
    accentLine.Parent = titleBar

    local title = Instance.new("TextLabel")
    title.AnchorPoint = Vector2.new(0, 0.5)
    title.Position = UDim2.new(0, 22, 0.5, 0)
    title.Size = UDim2.new(1, -60, 1, 0)
    title.BackgroundTransparency = 1
    title.Text = "GEARS"
    title.TextColor3 = COLORS.titleText
    title.TextSize = 22
    title.Font = Enum.Font.GothamBlack
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = titleBar

    local closeBtn = Instance.new("TextButton")
    closeBtn.Name = "CloseBtn"
    closeBtn.AnchorPoint = Vector2.new(1, 0.5)
    closeBtn.Position = UDim2.new(1, -14, 0.5, 0)
    closeBtn.Size = UDim2.fromOffset(32, 32)
    closeBtn.BackgroundColor3 = COLORS.cardBackground
    closeBtn.Text = "X"
    closeBtn.TextColor3 = COLORS.titleText
    closeBtn.TextSize = 16
    closeBtn.Font = Enum.Font.GothamBold
    closeBtn.AutoButtonColor = false
    closeBtn.Parent = titleBar
    addCorner(closeBtn, 8)
    addStroke(closeBtn, COLORS.cardBorder, 1, 0.2)

    closeBtn.MouseEnter:Connect(function()
        closeBtn.BackgroundColor3 = Color3.fromRGB(60, 40, 80)
    end)
    closeBtn.MouseLeave:Connect(function()
        closeBtn.BackgroundColor3 = COLORS.cardBackground
    end)
    closeBtn.MouseButton1Click:Connect(function()
        GearShopUI.close()
    end)

    -- Scrolling grid of gear cards
    scrollFrame = Instance.new("ScrollingFrame")
    scrollFrame.Name = "Scroll"
    scrollFrame.Position = UDim2.fromOffset(0, 54)
    scrollFrame.Size = UDim2.new(1, 0, 1, -54)
    scrollFrame.BackgroundTransparency = 1
    scrollFrame.BorderSizePixel = 0
    scrollFrame.ScrollBarThickness = 5
    scrollFrame.ScrollBarImageColor3 = COLORS.scrollBar
    scrollFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
    scrollFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scrollFrame.Parent = root

    local gridLayout = Instance.new("UIGridLayout")
    gridLayout.CellSize = UDim2.fromOffset(CARD_SIZE.X, CARD_SIZE.Y)
    gridLayout.CellPadding = UDim2.fromOffset(CARD_GAP, CARD_GAP)
    gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
    gridLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    gridLayout.Parent = scrollFrame

    local scrollPadding = Instance.new("UIPadding")
    scrollPadding.PaddingTop = UDim.new(0, 16)
    scrollPadding.PaddingBottom = UDim.new(0, 16)
    scrollPadding.PaddingLeft = UDim.new(0, 16)
    scrollPadding.PaddingRight = UDim.new(0, 16)
    scrollPadding.Parent = scrollFrame

    -- Build all gear cards in spec order
    local sorted = table.clone(ShopData.gears)
    table.sort(sorted, function(a, b)
        return a.order < b.order
    end)
    for _, gear in ipairs(sorted) do
        local card = buildCard(gear)
        card.Parent = scrollFrame
    end
end

-- ============================================================
-- OWNED-STATE RENDER
-- ============================================================

local function renderOwnedState()
    for gearId, card in pairs(cards) do
        local owned = currentOwned[gearId] == true
        card.ownedBadge.Visible = owned
        card.sellBtn.Visible = owned
        card.buyBtn.Visible = not owned
        if card.buyRobuxBtn then
            card.buyRobuxBtn.Visible = not owned
        end
    end
end

-- ============================================================
-- PUBLIC API
-- ============================================================

function GearShopUI.open()
    if not root then
        return
    end
    root.Visible = true
    isOpen = true
    task.spawn(function()
        local data = Remotes.GetPlayerData:InvokeServer()
        if data and data.ownedGears then
            currentOwned = data.ownedGears
            renderOwnedState()
        end
    end)
end

function GearShopUI.close()
    if not root then
        return
    end
    root.Visible = false
    isOpen = false
end

function GearShopUI.toggle()
    if isOpen then
        GearShopUI.close()
    else
        GearShopUI.open()
    end
end

function GearShopUI.isOpen(): boolean
    return isOpen
end

-- ============================================================
-- INIT
-- ============================================================

function GearShopUI.init()
    buildUI()

    Remotes.UpdateGearState.OnClientEvent:Connect(function(state)
        if type(state) == "table" and type(state.ownedGears) == "table" then
            currentOwned = state.ownedGears
            renderOwnedState()
        end
    end)

    print("[GearShopUI] Initialized.")
end

return GearShopUI
