--!strict
--[[
	MenuWindowV2
	Single ScreenGui with content-swap that replaces the 7 hand-authored
	MainMenuGui sub-windows (IndexWindow, PlaytimeWindow, ...) and the
	standalone ShopUI for the Shop MenuButton. The old windows stay in
	StarterGui for rollback but are force-hidden on init.

	Wired from MainMenu.luau: each MenuButton_<name> calls
	MenuWindowV2.toggle(name) where name is one of the 8 view keys.

	Design: "Neon Cyber" variant from Patrick's spec — dark glass panel,
	cyan border, 35% transparent backdrop, featured banner (Shop only),
	card grid where applicable. Title top-left mirrors the current view.
	Balance pills top-right: $ cash (live sync from UpdateMoney) + R$ (mocked).

	Views wiring to existing game systems:
		Shop     — mocked cash packs (prototype, no Remotes yet)
		Gears    — ShopData.gears + StarterGui.GearIcons.Shop icons via GearIcons
		Playtime — live session timer (seconds since character spawn)
		Rebirth  — rebirthLevel + cost via GameConfig.REBIRTH_COSTS,
		           action fires Remotes.RequestRebirth
		VIP      — prompts GameConfig.DEV_PRODUCTS.VIP via MarketplaceService
		Invite   — prompts SocialService:PromptGameInvite
		Index    — placeholder (content TBD)
		Trade    — placeholder (content TBD)
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SocialService = game:GetService("SocialService")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameConfig"))
local GearIcons = require(script.Parent:WaitForChild("GearIcons"))
local ShopData = require(ReplicatedStorage.Shared:WaitForChild("ShopData"))
local Util = require(ReplicatedStorage.Shared:WaitForChild("Util"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local localPlayer = Players.LocalPlayer

local MenuWindowV2 = {}

-- =============================================================================
-- PALETTE
-- =============================================================================

local C = {
    bg = Color3.fromRGB(10, 14, 28),
    bgGlass = Color3.fromRGB(15, 20, 38),
    border = Color3.fromRGB(34, 211, 238),
    text = Color3.fromRGB(240, 249, 255),
    textDim = Color3.fromRGB(148, 163, 184),
    green = Color3.fromRGB(34, 197, 94),
    greenDark = Color3.fromRGB(21, 128, 61),
    blue = Color3.fromRGB(59, 130, 246),
    blueDark = Color3.fromRGB(29, 78, 216),
    red = Color3.fromRGB(220, 38, 38),
    yellow = Color3.fromRGB(251, 191, 36),
}

local RARITY = {
    common = { name = "COMMON", color = Color3.fromRGB(156, 163, 175) },
    rare = { name = "RARE", color = Color3.fromRGB(59, 130, 246) },
    epic = { name = "EPIC", color = Color3.fromRGB(168, 85, 247) },
    legendary = { name = "LEGENDARY", color = Color3.fromRGB(245, 158, 11) },
    mythic = { name = "MYTHIC", color = Color3.fromRGB(239, 68, 68) },
}

-- =============================================================================
-- HELPERS
-- =============================================================================

local function make(cls: string, props: { [string]: any }?, children: { Instance }?): Instance
    local inst = Instance.new(cls)
    if props then
        for k, v in pairs(props) do
            (inst :: any)[k] = v
        end
    end
    if children then
        for _, c in ipairs(children) do
            c.Parent = inst
        end
    end
    return inst
end

local function corner(r: number): UICorner
    return make("UICorner", { CornerRadius = UDim.new(0, r) }) :: UICorner
end

local function stroke(col: Color3, thick: number?, trans: number?): UIStroke
    return make("UIStroke", {
        Color = col,
        Thickness = thick or 1,
        Transparency = trans or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }) :: UIStroke
end

local function padding(v: number): UIPadding
    return make("UIPadding", {
        PaddingTop = UDim.new(0, v),
        PaddingBottom = UDim.new(0, v),
        PaddingLeft = UDim.new(0, v),
        PaddingRight = UDim.new(0, v),
    }) :: UIPadding
end

local PRICE_SUFFIXES = {
    { 1e33, "Dc" },
    { 1e30, "No" },
    { 1e27, "Oc" },
    { 1e24, "Sp" },
    { 1e21, "Sx" },
    { 1e18, "Qi" },
    { 1e15, "Qa" },
    { 1e12, "T" },
    { 1e9, "B" },
    { 1e6, "M" },
    { 1e3, "K" },
}

-- Compact price string without currency prefix. Mirrors Util.formatMoneyCompact
-- suffix set (K..Dc) so late-game gear prices fit inside narrow buttons.
local function formatPrice(n: number): string
    if n < 1000 then
        return tostring(math.floor(n))
    end
    for _, pair in ipairs(PRICE_SUFFIXES) do
        local threshold, suffix = pair[1], pair[2]
        if n >= threshold then
            local value = n / threshold
            if value < 10 then
                return string.format("%.1f%s", value, suffix)
            end
            return string.format("%d%s", math.floor(value), suffix)
        end
    end
    return tostring(math.floor(n))
end

local function rarityFor(key: string)
    return RARITY[key] or RARITY.common
end

-- Determine a visual rarity for gears based on price tier (matches Neon Cyber look).
local function gearRarity(gear): string
    local price = gear.price or 0
    local kind = gear.kind
    if kind == "carpet" and price >= 1e10 then
        return "mythic"
    elseif kind == "carpet" then
        return "legendary"
    elseif price >= 1e18 then
        return "mythic"
    elseif price >= 1e6 then
        return "legendary"
    elseif price >= 1e5 then
        return "epic"
    elseif price >= 1e4 then
        return "rare"
    else
        return "common"
    end
end

-- =============================================================================
-- STATE
-- =============================================================================

local screenGui: ScreenGui? = nil
local shell: Frame? = nil
local titleLabel: TextLabel? = nil
local cashLabel: TextLabel? = nil
local contentFrame: ScrollingFrame? = nil
local currentView: string? = nil
local isOpen = false

-- Settings panel (Shop parity — header colors, accent, opacity slider, lang)
local headerFrame: Frame? = nil
local headerGradient: UIGradient? = nil
local settingsPanel: Frame? = nil

-- Index-view brainrot counter (inventory + placed + hotbar)
local indexCountLabel: TextLabel? = nil
local INDEX_BRAINROT_CAP = 200 -- placeholder until Patrick wires a real cap
local settingsState = {
    opacity = 0.5,
    lang = "en",
    accentA = Color3.fromRGB(76, 227, 90),
}
-- Forward declarations so buildHeader can call showSettings (defined later).
local showSettings: (show: boolean) -> ()
local setOpacity: (pct: number) -> ()
local setHeaderColors: (a: Color3, b: Color3) -> ()
local setAccentColors: (a: Color3, b: Color3, c: Color3) -> ()
local setLanguage: (lang: string) -> ()

local currentCash = 0
local ownedGears: { [string]: boolean } = {}
local playtimeStart = os.clock()
local playtimeHeartbeatConn: RBXScriptConnection? = nil

-- Forward-declared so buy/sell click handlers in buildGearCard can re-render
-- the Gears view without reaching backwards into a function defined later.
local setView: (string) -> ()

-- =============================================================================
-- MOCK DATA (Shop view)
-- =============================================================================

type Product = {
    id: string,
    name: string,
    desc: string,
    price: number,
    currency: string,
    rarity: string,
    tag: string?,
    discount: number?,
    icon: string,
}

local FEATURED: Product = {
    id = "cash_deal_200k",
    name = "$200,000 Deal",
    desc = "Instant $200,000 cash drop. Limited-time offer.",
    price = 315,
    currency = "robux",
    rarity = "mythic",
    tag = "SPECIAL OFFER",
    icon = "rbxassetid://0",
}

local CASH_PACKS: { Product } = {
    {
        id = "cash_small",
        name = "Small Cash Pack",
        desc = "$25,000 instant boost.",
        price = 99,
        currency = "robux",
        rarity = "common",
        icon = "rbxassetid://0",
    },
    {
        id = "cash_medium",
        name = "Medium Cash Pack",
        desc = "$100,000 dropped in your pocket.",
        price = 299,
        currency = "robux",
        rarity = "rare",
        tag = "POPULAR",
        icon = "rbxassetid://0",
    },
    {
        id = "cash_big",
        name = "Big Cash Stack",
        desc = "$500,000. Balla status unlocked.",
        price = 559,
        currency = "robux",
        rarity = "epic",
        discount = 20,
        icon = "rbxassetid://0",
    },
    {
        id = "cash_huge",
        name = "Billionaire Bag",
        desc = "$2,500,000. Retire early.",
        price = 1299,
        currency = "robux",
        rarity = "legendary",
        tag = "BEST VALUE",
        icon = "rbxassetid://0",
    },
}

-- =============================================================================
-- CHROME
-- =============================================================================

local function clearContent()
    if not contentFrame then
        return
    end
    if playtimeHeartbeatConn then
        playtimeHeartbeatConn:Disconnect()
        playtimeHeartbeatConn = nil
    end
    for _, child in ipairs(contentFrame:GetChildren()) do
        if child:IsA("GuiObject") or child:IsA("UILayout") or child:IsA("UIPadding") then
            child:Destroy()
        end
    end
end

-- Shop-style header palette (mirrors CashShop's orange bar + red X button).
local SHOP_HEADER_A = Color3.fromRGB(255, 194, 31)
local SHOP_HEADER_B = Color3.fromRGB(255, 138, 0)
local SHOP_STROKE_INK = Color3.fromRGB(10, 18, 24)
local SHOP_CLOSE_RED = Color3.fromRGB(255, 59, 59)
local SHOP_HEADER_H = 72

local function buildHeader(parent: Frame)
    local header = make("Frame", {
        Name = "Header",
        Size = UDim2.new(1, 0, 0, SHOP_HEADER_H),
        BackgroundColor3 = SHOP_HEADER_A,
        BorderSizePixel = 0,
    }, { stroke(SHOP_STROKE_INK, 4, 0) }) :: Frame
    headerFrame = header

    headerGradient = make("UIGradient", {
        Color = ColorSequence.new(SHOP_HEADER_A, SHOP_HEADER_B),
        Rotation = 90,
        Parent = header,
    }) :: UIGradient

    titleLabel = make("TextLabel", {
        Name = "Title",
        Size = UDim2.new(1, -80, 1, 0),
        Position = UDim2.fromOffset(20, 0),
        BackgroundTransparency = 1,
        Text = "",
        Font = Enum.Font.LuckiestGuy,
        TextSize = 40,
        TextColor3 = Color3.new(1, 1, 1),
        TextStrokeColor3 = SHOP_STROKE_INK,
        TextStrokeTransparency = 0,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = header,
    }) :: TextLabel

    indexCountLabel = make("TextLabel", {
        Name = "IndexCount",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -128, 0.5, 0),
        Size = UDim2.fromOffset(260, 48),
        BackgroundTransparency = 1,
        Font = Enum.Font.LuckiestGuy,
        TextSize = 24,
        TextColor3 = Color3.new(1, 1, 1),
        TextStrokeColor3 = SHOP_STROKE_INK,
        TextStrokeTransparency = 0,
        TextXAlignment = Enum.TextXAlignment.Right,
        Text = "0 / " .. INDEX_BRAINROT_CAP .. " BRAINROTS",
        Visible = false,
        Parent = header,
    }) :: TextLabel

    local settingsBtn = make("TextButton", {
        Name = "Settings",
        Size = UDim2.fromOffset(48, 48),
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -68, 0.5, 0),
        BackgroundColor3 = Color3.fromRGB(91, 199, 255),
        BorderSizePixel = 0,
        Text = "\u{2699}",
        Font = Enum.Font.GothamBlack,
        TextSize = 28,
        TextColor3 = Color3.new(1, 1, 1),
        TextStrokeColor3 = SHOP_STROKE_INK,
        TextStrokeTransparency = 0,
        AutoButtonColor = false,
        Parent = header,
    }, { corner(4), stroke(SHOP_STROKE_INK, 3, 0) }) :: TextButton

    settingsBtn.MouseButton1Click:Connect(function()
        showSettings(true)
    end)

    local closeBtn = make("TextButton", {
        Name = "Close",
        Size = UDim2.fromOffset(48, 48),
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -12, 0.5, 0),
        BackgroundColor3 = SHOP_CLOSE_RED,
        BorderSizePixel = 0,
        Text = "X",
        Font = Enum.Font.LuckiestGuy,
        TextSize = 28,
        TextColor3 = Color3.new(1, 1, 1),
        TextStrokeColor3 = SHOP_STROKE_INK,
        TextStrokeTransparency = 0,
        AutoButtonColor = false,
        Parent = header,
    }, { corner(4), stroke(SHOP_STROKE_INK, 3, 0) }) :: TextButton

    closeBtn.MouseButton1Click:Connect(function()
        MenuWindowV2.close()
    end)

    header.Parent = parent
end

-- =============================================================================
-- SETTINGS PANEL (mirrors ShopGui settings: header/accent colors, bg opacity, lang)
-- =============================================================================

local PANEL_DARK = Color3.fromRGB(14, 26, 35)
local PANEL_DARK_2 = Color3.fromRGB(20, 39, 51)
local YELLOW_POP = Color3.fromRGB(255, 226, 76)

local HEADER_PAIRS: { { Color3 } } = {
    { Color3.fromRGB(255, 194, 31), Color3.fromRGB(255, 138, 0) },
    { Color3.fromRGB(76, 227, 90), Color3.fromRGB(22, 160, 43) },
    { Color3.fromRGB(91, 199, 255), Color3.fromRGB(31, 95, 206) },
    { Color3.fromRGB(199, 126, 255), Color3.fromRGB(106, 31, 206) },
    { Color3.fromRGB(255, 107, 107), Color3.fromRGB(176, 20, 20) },
}

local ACCENT_TRIPLES: { { Color3 } } = {
    { Color3.fromRGB(76, 227, 90), Color3.fromRGB(22, 160, 43), Color3.fromRGB(11, 92, 24) },
    { Color3.fromRGB(91, 199, 255), Color3.fromRGB(31, 95, 206), Color3.fromRGB(10, 42, 102) },
    { Color3.fromRGB(199, 126, 255), Color3.fromRGB(106, 31, 206), Color3.fromRGB(42, 10, 102) },
}

-- Lazy forward to CashShopClient so the same settings sync to the Shop window
-- when that module exists (safe pcall — no-op if unavailable).
local function forwardShop(method: string, ...)
    local mod = script.Parent:FindFirstChild("CashShopClient")
    if not mod then
        return
    end
    local ok, api = pcall(require, mod)
    if ok and api and type((api :: any)[method]) == "function" then
        pcall((api :: any)[method], ...)
    end
end

function setOpacity(pct: number)
    settingsState.opacity = math.clamp(pct / 100, 0, 1)
    if shell then
        shell.BackgroundTransparency = 1 - settingsState.opacity
    end
    forwardShop("setOpacity", pct)
end

function setHeaderColors(a: Color3, b: Color3)
    if headerFrame then
        headerFrame.BackgroundColor3 = a
    end
    if headerGradient then
        headerGradient.Color = ColorSequence.new(a, b)
    end
    forwardShop("setHeaderColors", a, b)
end

function setAccentColors(a: Color3, b: Color3, c: Color3)
    settingsState.accentA = a
    if contentFrame then
        contentFrame.ScrollBarImageColor3 = a
    end
    forwardShop("setAccentColors", a, b, c)
end

function setLanguage(lang: string)
    settingsState.lang = lang
    forwardShop("setLanguage", lang)
end

local function buildSettingsPanel(parent: Frame)
    local panel = make("Frame", {
        Name = "SettingsPanel",
        Size = UDim2.new(1, 0, 1, -SHOP_HEADER_H),
        Position = UDim2.new(1, 0, 0, SHOP_HEADER_H), -- offscreen right
        BackgroundTransparency = 1,
        Parent = parent,
    }, { padding(18) }) :: Frame

    -- Head: back button + "SETTINGS" title
    local head = make("Frame", {
        Name = "Head",
        Size = UDim2.new(1, 0, 0, 48),
        BackgroundTransparency = 1,
        Parent = panel,
    }) :: Frame

    local backBtn = make("TextButton", {
        Name = "Back",
        Size = UDim2.fromOffset(44, 44),
        BackgroundColor3 = PANEL_DARK_2,
        BorderSizePixel = 0,
        Text = "<",
        Font = Enum.Font.LuckiestGuy,
        TextSize = 28,
        TextColor3 = Color3.new(1, 1, 1),
        AutoButtonColor = false,
        Parent = head,
    }, { corner(4), stroke(SHOP_STROKE_INK, 3, 0) }) :: TextButton
    backBtn.MouseButton1Click:Connect(function()
        showSettings(false)
    end)

    make("TextLabel", {
        Name = "Title",
        Position = UDim2.fromOffset(58, 0),
        Size = UDim2.new(1, -64, 1, 0),
        BackgroundTransparency = 1,
        Font = Enum.Font.LuckiestGuy,
        TextSize = 34,
        TextColor3 = Color3.new(1, 1, 1),
        TextStrokeColor3 = SHOP_STROKE_INK,
        TextStrokeTransparency = 0,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = "SETTINGS",
        Parent = head,
    })

    -- Body with 2x2 grid
    local body = make("Frame", {
        Name = "Body",
        Position = UDim2.fromOffset(0, 58),
        Size = UDim2.new(1, 0, 1, -60),
        BackgroundTransparency = 1,
        Parent = panel,
    }, {
        make("UIGridLayout", {
            CellSize = UDim2.new(0.5, -8, 0, 140),
            CellPadding = UDim2.fromOffset(16, 16),
            SortOrder = Enum.SortOrder.LayoutOrder,
        }),
    }) :: Frame

    local function makeCard(cardName: string, title: string, order: number): Frame
        local c = make("Frame", {
            Name = cardName,
            BackgroundColor3 = PANEL_DARK,
            BorderSizePixel = 0,
            LayoutOrder = order,
            Parent = body,
        }, { corner(4), stroke(SHOP_STROKE_INK, 4, 0), padding(14) }) :: Frame
        make("UIGradient", {
            Color = ColorSequence.new(PANEL_DARK_2, PANEL_DARK),
            Rotation = 180,
            Parent = c,
        })
        make("TextLabel", {
            Name = "Title",
            Size = UDim2.new(1, 0, 0, 24),
            BackgroundTransparency = 1,
            Font = Enum.Font.LuckiestGuy,
            TextSize = 18,
            TextColor3 = YELLOW_POP,
            TextStrokeColor3 = SHOP_STROKE_INK,
            TextStrokeTransparency = 0,
            TextXAlignment = Enum.TextXAlignment.Left,
            Text = title,
            Parent = c,
        })
        return c
    end

    local function makeRow(parentCard: Frame): Frame
        local row = make("Frame", {
            Name = "Row",
            Position = UDim2.fromOffset(0, 34),
            Size = UDim2.new(1, 0, 0, 56),
            BackgroundTransparency = 1,
            Parent = parentCard,
        }, {
            make("UIListLayout", {
                FillDirection = Enum.FillDirection.Horizontal,
                Padding = UDim.new(0, 8),
                HorizontalAlignment = Enum.HorizontalAlignment.Left,
                VerticalAlignment = Enum.VerticalAlignment.Center,
                SortOrder = Enum.SortOrder.LayoutOrder,
            }),
        }) :: Frame
        return row
    end

    -- Header Color card
    local hc = makeCard("HeaderColor", "HEADER COLOR", 1)
    local hcRow = makeRow(hc)
    for i, pair in ipairs(HEADER_PAIRS) do
        local sw = make("TextButton", {
            Size = UDim2.fromOffset(44, 44),
            BackgroundColor3 = pair[1],
            BorderSizePixel = 0,
            Text = "",
            AutoButtonColor = false,
            LayoutOrder = i,
            Parent = hcRow,
        }, { corner(4), stroke(SHOP_STROKE_INK, 3, 0) }) :: TextButton
        make("UIGradient", {
            Color = ColorSequence.new(pair[1], pair[2]),
            Rotation = 90,
            Parent = sw,
        })
        sw.MouseButton1Click:Connect(function()
            setHeaderColors(pair[1], pair[2])
        end)
    end

    -- Accent Color card
    local ac = makeCard("AccentColor", "ACCENT COLOR", 2)
    local acRow = makeRow(ac)
    for i, triple in ipairs(ACCENT_TRIPLES) do
        local sw = make("TextButton", {
            Size = UDim2.fromOffset(44, 44),
            BackgroundColor3 = triple[1],
            BorderSizePixel = 0,
            Text = "",
            AutoButtonColor = false,
            LayoutOrder = i,
            Parent = acRow,
        }, { corner(4), stroke(SHOP_STROKE_INK, 3, 0) }) :: TextButton
        sw.MouseButton1Click:Connect(function()
            setAccentColors(triple[1], triple[2], triple[3])
        end)
    end

    -- Background Opacity card
    local bgC = makeCard("BgOpacity", "SHOP BACKGROUND", 3)
    local slider = make("Frame", {
        Name = "Slider",
        Position = UDim2.fromOffset(0, 50),
        Size = UDim2.new(1, 0, 0, 12),
        BackgroundColor3 = PANEL_DARK_2,
        BorderSizePixel = 0,
        Parent = bgC,
    }, { corner(6) }) :: Frame
    local fill = make("Frame", {
        Name = "Fill",
        Size = UDim2.fromScale(settingsState.opacity, 1),
        BackgroundColor3 = settingsState.accentA,
        BorderSizePixel = 0,
        Parent = slider,
    }, { corner(6) }) :: Frame
    local valTxt = make("TextLabel", {
        Position = UDim2.fromOffset(0, 70),
        Size = UDim2.new(1, 0, 0, 20),
        BackgroundTransparency = 1,
        Text = math.floor(settingsState.opacity * 100) .. "%",
        Font = Enum.Font.GothamBold,
        TextSize = 14,
        TextColor3 = Color3.new(1, 1, 1),
        Parent = bgC,
    }) :: TextLabel
    make("TextLabel", {
        Position = UDim2.fromOffset(0, 92),
        Size = UDim2.new(1, 0, 0, 16),
        BackgroundTransparency = 1,
        Text = "0% = transparent \u{00B7} 100% = solid",
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        TextColor3 = Color3.fromRGB(170, 170, 170),
        Parent = bgC,
    })

    local dragging = false
    slider.InputBegan:Connect(function(io)
        if io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then
            dragging = true
        end
    end)
    slider.InputEnded:Connect(function(io)
        if io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
    game:GetService("UserInputService").InputChanged:Connect(function(io)
        if not dragging then
            return
        end
        if io.UserInputType == Enum.UserInputType.MouseMovement or io.UserInputType == Enum.UserInputType.Touch then
            local rel = io.Position.X - slider.AbsolutePosition.X
            local pct = math.clamp(rel / math.max(slider.AbsoluteSize.X, 1), 0, 1)
            setOpacity(math.floor(pct * 100))
            fill.Size = UDim2.fromScale(pct, 1)
            valTxt.Text = math.floor(pct * 100) .. "%"
        end
    end)

    -- Language card
    local lc = makeCard("Language", "LANGUAGE", 4)
    local langRow = make("Frame", {
        Name = "Row",
        Position = UDim2.fromOffset(0, 34),
        Size = UDim2.new(1, 0, 0, 80),
        BackgroundTransparency = 1,
        Parent = lc,
    }, {
        make("UIGridLayout", {
            CellSize = UDim2.new(0.2, -4, 0, 36),
            CellPadding = UDim2.fromOffset(4, 4),
            SortOrder = Enum.SortOrder.LayoutOrder,
        }),
    }) :: Frame
    for i, lang in ipairs({ "en", "de", "ru", "es", "fr" }) do
        local b = make("TextButton", {
            BackgroundColor3 = PANEL_DARK_2,
            BorderSizePixel = 0,
            Text = string.upper(lang),
            Font = Enum.Font.GothamBold,
            TextSize = 14,
            TextColor3 = Color3.new(1, 1, 1),
            AutoButtonColor = false,
            LayoutOrder = i,
            Parent = langRow,
        }, { corner(4), stroke(SHOP_STROKE_INK, 2, 0) }) :: TextButton
        b.MouseButton1Click:Connect(function()
            setLanguage(lang)
        end)
    end

    settingsPanel = panel
end

function showSettings(show: boolean)
    if not contentFrame or not settingsPanel then
        return
    end
    local ti = TweenInfo.new(0.32, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
    if show then
        TweenService:Create(contentFrame, ti, { Position = UDim2.new(-1, 0, 0, SHOP_HEADER_H) }):Play()
        TweenService:Create(settingsPanel, ti, { Position = UDim2.fromOffset(0, SHOP_HEADER_H) }):Play()
    else
        TweenService:Create(contentFrame, ti, { Position = UDim2.fromOffset(0, SHOP_HEADER_H) }):Play()
        TweenService:Create(settingsPanel, ti, { Position = UDim2.new(1, 0, 0, SHOP_HEADER_H) }):Play()
    end
end

local function buildChrome()
    if screenGui then
        return
    end
    screenGui = make("ScreenGui", {
        Name = "MenuWindowV2",
        IgnoreGuiInset = true,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        ResetOnSpawn = false,
        Enabled = false,
    }) :: ScreenGui

    make("Frame", {
        Name = "Backdrop",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 0.65,
        BorderSizePixel = 0,
        Parent = screenGui,
    })

    shell = make("Frame", {
        Name = "Shell",
        Size = UDim2.fromOffset(1000, 640),
        Position = UDim2.fromScale(0.5, 0.5),
        AnchorPoint = Vector2.new(0.5, 0.5),
        BackgroundColor3 = SHOP_STROKE_INK,
        BackgroundTransparency = 0.5,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Parent = screenGui,
    }, { corner(4), stroke(SHOP_STROKE_INK, 4, 0) }) :: Frame

    buildHeader(shell)
    buildSettingsPanel(shell)

    contentFrame = make("ScrollingFrame", {
        Name = "Content",
        Position = UDim2.fromOffset(0, SHOP_HEADER_H),
        Size = UDim2.new(1, 0, 1, -SHOP_HEADER_H),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 6,
        ScrollBarImageColor3 = C.border,
        CanvasSize = UDim2.fromOffset(0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        Parent = shell,
    }, { padding(40) }) :: ScrollingFrame

    screenGui.Parent = localPlayer:WaitForChild("PlayerGui")
end

-- =============================================================================
-- VIEWS: building blocks reused across views
-- =============================================================================

local function buildProductCard(item: Product, idx: number, parent: Instance): Frame
    local rarity = rarityFor(item.rarity)

    local card = make("Frame", {
        Name = "Card_" .. item.id,
        LayoutOrder = idx,
        BackgroundColor3 = C.bgGlass,
        BackgroundTransparency = 0.25,
        BorderSizePixel = 0,
        Parent = parent,
    }, { padding(12), corner(10), stroke(Color3.fromRGB(255, 255, 255), 1, 0.92) }) :: Frame

    make("Frame", {
        Size = UDim2.new(1, 0, 0, 3),
        Position = UDim2.fromScale(0, 0),
        BackgroundColor3 = rarity.color,
        BorderSizePixel = 0,
        Parent = card,
    })

    if item.tag then
        local tagColor = C.yellow
        if item.tag == "BEST VALUE" then
            tagColor = Color3.fromRGB(245, 158, 11)
        elseif item.tag == "NEW" then
            tagColor = C.border
        end
        local tag = make("Frame", {
            Size = UDim2.fromOffset(74, 20),
            Position = UDim2.fromOffset(6, 6),
            BackgroundColor3 = tagColor,
            BorderSizePixel = 0,
            Parent = card,
        }, { corner(4) }) :: Frame
        make("TextLabel", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Text = item.tag,
            Font = Enum.Font.GothamBlack,
            TextSize = 10,
            TextColor3 = Color3.fromRGB(10, 10, 10),
            Parent = tag,
        })
    end

    if item.discount then
        local disc = make("Frame", {
            Size = UDim2.fromOffset(46, 20),
            Position = UDim2.new(1, -52, 0, 6),
            BackgroundColor3 = C.red,
            BorderSizePixel = 0,
            Parent = card,
        }, { corner(4) }) :: Frame
        make("TextLabel", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Text = "-" .. item.discount .. "%",
            Font = Enum.Font.GothamBlack,
            TextSize = 10,
            TextColor3 = Color3.fromRGB(255, 255, 255),
            Parent = disc,
        })
    end

    make("ImageLabel", {
        Size = UDim2.fromOffset(72, 72),
        Position = UDim2.new(0.5, -36, 0, 38),
        BackgroundTransparency = 1,
        Image = item.icon,
        ScaleType = Enum.ScaleType.Fit,
        Parent = card,
    })

    local rarityPill = make("Frame", {
        Size = UDim2.fromOffset(82, 20),
        Position = UDim2.new(0.5, -41, 0, 116),
        BackgroundColor3 = C.bg,
        BackgroundTransparency = 0.3,
        BorderSizePixel = 0,
        Parent = card,
    }, { corner(10), stroke(rarity.color, 1, 0.4) }) :: Frame
    make("TextLabel", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = rarity.name,
        Font = Enum.Font.GothamBlack,
        TextSize = 10,
        TextColor3 = rarity.color,
        Parent = rarityPill,
    })

    make("TextLabel", {
        Size = UDim2.new(1, -24, 0, 22),
        Position = UDim2.fromOffset(12, 144),
        BackgroundTransparency = 1,
        Text = item.name,
        Font = Enum.Font.GothamBold,
        TextSize = 15,
        TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = card,
    })

    make("TextLabel", {
        Size = UDim2.new(1, -24, 0, 32),
        Position = UDim2.fromOffset(12, 168),
        BackgroundTransparency = 1,
        Text = item.desc,
        Font = Enum.Font.Gotham,
        TextSize = 12,
        TextColor3 = C.textDim,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextWrapped = true,
        TextYAlignment = Enum.TextYAlignment.Top,
        Parent = card,
    })

    local btnColor = item.currency == "robux" and C.blueDark or C.greenDark
    local btnText = (item.currency == "robux" and "BUY  R$ " or "BUY  $ ") .. formatPrice(item.price)

    local btn = make("TextButton", {
        Size = UDim2.new(1, -24, 0, 34),
        Position = UDim2.new(0, 12, 1, -46),
        BackgroundColor3 = btnColor,
        BorderSizePixel = 0,
        Text = btnText,
        Font = Enum.Font.GothamBlack,
        TextSize = 13,
        TextColor3 = C.text,
        AutoButtonColor = false,
        Parent = card,
    }, { corner(6), stroke(Color3.fromRGB(255, 255, 255), 1, 0.75) }) :: TextButton

    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.15), {
            BackgroundColor3 = btnColor:Lerp(Color3.new(1, 1, 1), 0.1),
        }):Play()
    end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.15), { BackgroundColor3 = btnColor }):Play()
    end)
    btn.MouseButton1Click:Connect(function()
        print("[MenuWindowV2] Buy:", item.name)
    end)

    return card
end

local function buildFeaturedBanner(parent: Instance): Frame
    local rarity = rarityFor(FEATURED.rarity)

    local banner = make("Frame", {
        Name = "Featured",
        Size = UDim2.new(1, 0, 0, 170),
        BackgroundColor3 = rarity.color,
        BackgroundTransparency = 0.55,
        BorderSizePixel = 0,
        Parent = parent,
        LayoutOrder = 1,
    }, { corner(12), stroke(rarity.color, 1, 0.3), padding(18) }) :: Frame

    make("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, rarity.color),
            ColorSequenceKeypoint.new(1, C.bg),
        }),
        Rotation = 30,
        Parent = banner,
    })

    local tagPill = make("Frame", {
        Size = UDim2.fromOffset(88, 22),
        Position = UDim2.fromOffset(0, 0),
        BackgroundColor3 = C.yellow,
        BackgroundTransparency = 0.2,
        BorderSizePixel = 0,
        Parent = banner,
    }, { corner(6), stroke(C.yellow, 1, 0.3) }) :: Frame
    make("TextLabel", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = "★ " .. (FEATURED.tag or "FEATURED"),
        Font = Enum.Font.GothamBlack,
        TextSize = 11,
        TextColor3 = Color3.fromRGB(30, 20, 10),
        Parent = tagPill,
    })

    make("TextLabel", {
        Size = UDim2.fromOffset(200, 18),
        Position = UDim2.fromOffset(0, 28),
        BackgroundTransparency = 1,
        Text = rarity.name,
        Font = Enum.Font.GothamBlack,
        TextSize = 14,
        TextColor3 = rarity.color,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = banner,
    })
    make("TextLabel", {
        Size = UDim2.fromOffset(400, 44),
        Position = UDim2.fromOffset(0, 48),
        BackgroundTransparency = 1,
        Text = FEATURED.name,
        Font = Enum.Font.GothamBlack,
        TextSize = 34,
        TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = banner,
    })
    make("TextLabel", {
        Size = UDim2.fromOffset(400, 20),
        Position = UDim2.fromOffset(0, 94),
        BackgroundTransparency = 1,
        Text = FEATURED.desc,
        Font = Enum.Font.Gotham,
        TextSize = 14,
        TextColor3 = C.textDim,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = banner,
    })

    make("ImageLabel", {
        Size = UDim2.fromOffset(110, 110),
        Position = UDim2.new(1, -134, 0.5, -55),
        BackgroundTransparency = 1,
        Image = FEATURED.icon,
        ScaleType = Enum.ScaleType.Fit,
        Parent = banner,
    })

    local btn = make("TextButton", {
        Size = UDim2.fromOffset(160, 38),
        Position = UDim2.new(0, 0, 1, -38),
        BackgroundColor3 = C.blue,
        BorderSizePixel = 0,
        Text = "BUY NOW  R$ " .. formatPrice(FEATURED.price),
        Font = Enum.Font.GothamBlack,
        TextSize = 13,
        TextColor3 = C.text,
        AutoButtonColor = false,
        Parent = banner,
    }, { corner(8), stroke(Color3.fromRGB(255, 255, 255), 1, 0.7) }) :: TextButton

    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.15), {
            BackgroundColor3 = C.blue:Lerp(Color3.new(1, 1, 1), 0.1),
        }):Play()
    end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.15), { BackgroundColor3 = C.blue }):Play()
    end)
    btn.MouseButton1Click:Connect(function()
        print("[MenuWindowV2] Buy featured:", FEATURED.name)
    end)

    return banner
end

local function buildSectionTitle(text: string, subtitle: string?, order: number, parent: Instance)
    local titleRow = make("Frame", {
        Size = UDim2.new(1, 0, 0, 44),
        BackgroundTransparency = 1,
        LayoutOrder = order,
        Parent = parent,
    }) :: Frame

    -- Subtitle Y=2 keeps its bottom clear of the title that sits at Y=20.
    if subtitle then
        make("TextLabel", {
            Size = UDim2.fromOffset(500, 16),
            Position = UDim2.fromOffset(2, 2),
            BackgroundTransparency = 1,
            Text = subtitle,
            Font = Enum.Font.Gotham,
            TextSize = 11,
            TextColor3 = C.textDim,
            TextXAlignment = Enum.TextXAlignment.Left,
            Parent = titleRow,
        })
    end

    make("TextLabel", {
        Size = UDim2.fromOffset(500, 24),
        Position = UDim2.fromOffset(2, subtitle and 20 or 10),
        BackgroundTransparency = 1,
        Text = text,
        Font = Enum.Font.GothamBlack,
        TextSize = 20,
        TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = titleRow,
    })
end

local function buildHeroCard(
    parent: Instance,
    opts: {
        icon: string,
        iconTint: Color3?,
        eyebrow: string?,
        title: string,
        bigLine: string?,
        body: string,
        actionText: string?,
        actionColor: Color3?,
        onAction: (() -> ())?,
    }
)
    local card = make("Frame", {
        Size = UDim2.new(1, 0, 0, 280),
        BackgroundColor3 = C.bgGlass,
        BackgroundTransparency = 0.25,
        BorderSizePixel = 0,
        Parent = parent,
        LayoutOrder = 1,
    }, { padding(24), corner(12), stroke(Color3.fromRGB(255, 255, 255), 1, 0.92) }) :: Frame

    -- Icon slot (left)
    local iconHolder = make("Frame", {
        Size = UDim2.fromOffset(140, 140),
        Position = UDim2.fromOffset(0, 20),
        BackgroundColor3 = opts.iconTint or C.border,
        BackgroundTransparency = 0.65,
        BorderSizePixel = 0,
        Parent = card,
    }, { corner(12), stroke(opts.iconTint or C.border, 1, 0.3) }) :: Frame
    make("ImageLabel", {
        Size = UDim2.new(1, -16, 1, -16),
        Position = UDim2.fromOffset(8, 8),
        BackgroundTransparency = 1,
        Image = opts.icon,
        ScaleType = Enum.ScaleType.Fit,
        Parent = iconHolder,
    })

    -- Text column (right of icon)
    local textX = 164
    if opts.eyebrow then
        make("TextLabel", {
            Size = UDim2.fromOffset(500, 18),
            Position = UDim2.fromOffset(textX, 24),
            BackgroundTransparency = 1,
            Text = opts.eyebrow,
            Font = Enum.Font.GothamBlack,
            TextSize = 12,
            TextColor3 = C.border,
            TextXAlignment = Enum.TextXAlignment.Left,
            Parent = card,
        })
    end

    make("TextLabel", {
        Size = UDim2.fromOffset(600, 36),
        Position = UDim2.fromOffset(textX, opts.eyebrow and 46 or 28),
        BackgroundTransparency = 1,
        Text = opts.title,
        Font = Enum.Font.GothamBlack,
        TextSize = 28,
        TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = card,
    })

    local bigLabel: TextLabel? = nil
    if opts.bigLine then
        bigLabel = make("TextLabel", {
            Name = "BigLine",
            Size = UDim2.fromOffset(600, 50),
            Position = UDim2.fromOffset(textX, opts.eyebrow and 88 or 70),
            BackgroundTransparency = 1,
            Text = opts.bigLine,
            Font = Enum.Font.GothamBlack,
            TextSize = 44,
            TextColor3 = C.yellow,
            TextXAlignment = Enum.TextXAlignment.Left,
            Parent = card,
        }) :: TextLabel
    end

    local bodyTop = bigLabel and (opts.eyebrow and 142 or 124) or (opts.eyebrow and 88 or 70)
    make("TextLabel", {
        Size = UDim2.new(1, -textX - 20, 0, 48),
        Position = UDim2.fromOffset(textX, bodyTop),
        BackgroundTransparency = 1,
        Text = opts.body,
        Font = Enum.Font.Gotham,
        TextSize = 14,
        TextColor3 = C.textDim,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = true,
        Parent = card,
    })

    if opts.actionText then
        local btnColor = opts.actionColor or C.blue
        local btn = make("TextButton", {
            Size = UDim2.fromOffset(220, 42),
            Position = UDim2.new(0, textX, 1, -42),
            BackgroundColor3 = btnColor,
            BorderSizePixel = 0,
            Text = opts.actionText,
            Font = Enum.Font.GothamBlack,
            TextSize = 14,
            TextColor3 = C.text,
            AutoButtonColor = false,
            Parent = card,
        }, { corner(8), stroke(Color3.fromRGB(255, 255, 255), 1, 0.7) }) :: TextButton

        btn.MouseEnter:Connect(function()
            TweenService:Create(btn, TweenInfo.new(0.15), {
                BackgroundColor3 = btnColor:Lerp(Color3.new(1, 1, 1), 0.1),
            }):Play()
        end)
        btn.MouseLeave:Connect(function()
            TweenService:Create(btn, TweenInfo.new(0.15), { BackgroundColor3 = btnColor }):Play()
        end)
        if opts.onAction then
            btn.MouseButton1Click:Connect(opts.onAction)
        end
    end

    return card, bigLabel
end

-- =============================================================================
-- VIEWS
-- =============================================================================

local Views = {} :: { [string]: (parent: Instance) -> () }

Views.Shop = function(parent: Instance)
    make("UIListLayout", {
        Padding = UDim.new(0, 14),
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = parent,
    })
    buildFeaturedBanner(parent)
    buildSectionTitle("ALL SHOP", "Cash packs & boosters", 2, parent)
    local grid = make("Frame", {
        Size = UDim2.fromScale(1, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        LayoutOrder = 3,
        Parent = parent,
    }) :: Frame
    make("UIGridLayout", {
        CellSize = UDim2.fromOffset(210, 272),
        CellPadding = UDim2.fromOffset(16, 16),
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = grid,
    })
    for i, item in ipairs(CASH_PACKS) do
        buildProductCard(item, i, grid)
    end
end

local function styleHoverBtn(btn: TextButton, baseColor: Color3)
    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.15), {
            BackgroundColor3 = baseColor:Lerp(Color3.new(1, 1, 1), 0.1),
        }):Play()
    end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.15), { BackgroundColor3 = baseColor }):Play()
    end)
end

local function buildGearCard(gear, idx: number, parent: Instance): Frame
    local rarity = rarityFor(gearRarity(gear))
    local isOwned = ownedGears[gear.id] == true
    local cashPrice = gear.price or 0
    local robuxPrice = gear.robuxPrice or 0
    local hasCash = cashPrice > 0
    local hasRobux = robuxPrice > 0

    -- Compact stacked card (mirrors StarterPack/ProPack layout in the Shop).
    -- Width left -40 so there's clear breathing room on the sides; height 150
    -- so ~3–4 cards stay visible without wasted whitespace.
    local card = make("Frame", {
        Name = "Card_" .. gear.id,
        Size = UDim2.new(1, -40, 0, 150),
        LayoutOrder = idx,
        BackgroundColor3 = Color3.fromRGB(10, 18, 24),
        BackgroundTransparency = 0.2,
        BorderSizePixel = 0,
        Parent = parent,
    }, {
        padding(12),
        corner(8),
        stroke(Color3.fromRGB(76, 227, 90), 4, 0),
    }) :: Frame

    -- Owned badge (top-left) when owned
    -- LEFT: name + rarity + description + OWNED badge + button(s) pinned to bottom.
    local left = make("Frame", {
        Name = "Left",
        Size = UDim2.new(0, 220, 1, 0),
        Position = UDim2.fromOffset(0, 0),
        BackgroundTransparency = 1,
        Parent = card,
    }) :: Frame

    make("TextLabel", {
        Name = "Name",
        Size = UDim2.new(1, 0, 0, 24),
        Position = UDim2.fromOffset(0, 0),
        BackgroundTransparency = 1,
        Text = gear.name,
        Font = Enum.Font.GothamBlack,
        TextSize = 18,
        TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = left,
    })

    local rarityPill = make("Frame", {
        Name = "RarityPill",
        Size = UDim2.fromOffset(76, 20),
        Position = UDim2.fromOffset(0, 28),
        BackgroundColor3 = C.bg,
        BackgroundTransparency = 0.3,
        BorderSizePixel = 0,
        Parent = left,
    }, { corner(6) :: Instance, stroke(rarity.color, 1, 0.3) :: Instance }) :: Frame
    make("TextLabel", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = rarity.name,
        Font = Enum.Font.GothamBlack,
        TextSize = 10,
        TextColor3 = rarity.color,
        Parent = rarityPill,
    })

    if isOwned then
        -- OWNED badge right next to the rarity pill so the row stays compact.
        local ownedBadge = make("Frame", {
            Name = "OwnedBadge",
            Size = UDim2.fromOffset(68, 20),
            Position = UDim2.fromOffset(82, 28),
            BackgroundColor3 = C.green,
            BackgroundTransparency = 0.15,
            BorderSizePixel = 0,
            Parent = left,
        }, { corner(4) :: Instance, stroke(C.green, 1, 0.3) :: Instance }) :: Frame
        make("TextLabel", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Text = "OWNED",
            Font = Enum.Font.GothamBlack,
            TextSize = 10,
            TextColor3 = Color3.fromRGB(187, 247, 208),
            Parent = ownedBadge,
        })
    end

    make("TextLabel", {
        Name = "Description",
        Size = UDim2.new(1, 0, 0, 30),
        Position = UDim2.fromOffset(0, 54),
        BackgroundTransparency = 1,
        Text = gear.description or "",
        Font = Enum.Font.Gotham,
        TextSize = 11,
        TextColor3 = C.textDim,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = true,
        Parent = left,
    })

    if isOwned then
        local refund = math.floor(cashPrice * 0.5)
        local sellColor = Color3.fromRGB(170, 40, 40)
        local btn = make("TextButton", {
            Size = UDim2.new(1, 0, 0, 32),
            Position = UDim2.new(0, 0, 1, -32),
            BackgroundColor3 = sellColor,
            BorderSizePixel = 0,
            Text = "SELL  $ " .. formatPrice(refund),
            Font = Enum.Font.GothamBlack,
            TextSize = 13,
            TextColor3 = C.text,
            AutoButtonColor = false,
            Parent = left,
        }, { corner(6), stroke(Color3.fromRGB(255, 255, 255), 1, 0.75) }) :: TextButton
        styleHoverBtn(btn, sellColor)
        btn.MouseButton1Click:Connect(function()
            Remotes.SellGear:FireServer(gear.id)
        end)
    elseif hasCash and hasRobux then
        local cashBtn = make("TextButton", {
            Size = UDim2.new(0.5, -4, 0, 32),
            Position = UDim2.new(0, 0, 1, -32),
            BackgroundColor3 = C.greenDark,
            BorderSizePixel = 0,
            Text = "$ " .. formatPrice(cashPrice),
            Font = Enum.Font.GothamBlack,
            TextSize = 12,
            TextColor3 = C.text,
            AutoButtonColor = false,
            Parent = left,
        }, { corner(6), stroke(Color3.fromRGB(255, 255, 255), 1, 0.75) }) :: TextButton
        styleHoverBtn(cashBtn, C.greenDark)
        cashBtn.MouseButton1Click:Connect(function()
            Remotes.BuyGear:FireServer(gear.id)
            ownedGears[gear.id] = true
            if isOpen and currentView == "Gears" then
                setView("Gears")
            end
        end)

        local robuxBtn = make("TextButton", {
            Size = UDim2.new(0.5, -4, 0, 32),
            Position = UDim2.new(0.5, 4, 1, -32),
            BackgroundColor3 = C.blueDark,
            BorderSizePixel = 0,
            Text = "R$ " .. formatPrice(robuxPrice),
            Font = Enum.Font.GothamBlack,
            TextSize = 12,
            TextColor3 = C.text,
            AutoButtonColor = false,
            Parent = left,
        }, { corner(6), stroke(Color3.fromRGB(255, 255, 255), 1, 0.75) }) :: TextButton
        styleHoverBtn(robuxBtn, C.blueDark)
        robuxBtn.MouseButton1Click:Connect(function()
            local productId = GameConfig.DEV_PRODUCTS and GameConfig.DEV_PRODUCTS[gear.devProductKey]
            if productId and productId > 0 then
                MarketplaceService:PromptProductPurchase(localPlayer, productId)
            else
                warn("[MenuWindowV2] DevProduct not configured for: " .. tostring(gear.devProductKey))
            end
        end)
    else
        local useCash = hasCash
        local btnColor = useCash and C.greenDark or C.blueDark
        local btnText = useCash and ("BUY  $ " .. formatPrice(cashPrice)) or ("BUY  R$ " .. formatPrice(robuxPrice))
        local btn = make("TextButton", {
            Size = UDim2.new(1, 0, 0, 32),
            Position = UDim2.new(0, 0, 1, -32),
            BackgroundColor3 = btnColor,
            BorderSizePixel = 0,
            Text = btnText,
            Font = Enum.Font.GothamBlack,
            TextSize = 13,
            TextColor3 = C.text,
            AutoButtonColor = false,
            Parent = left,
        }, { corner(6), stroke(Color3.fromRGB(255, 255, 255), 1, 0.75) }) :: TextButton
        styleHoverBtn(btn, btnColor)
        btn.MouseButton1Click:Connect(function()
            if useCash then
                Remotes.BuyGear:FireServer(gear.id)
            else
                local productId = GameConfig.DEV_PRODUCTS and GameConfig.DEV_PRODUCTS[gear.devProductKey]
                if productId and productId > 0 then
                    MarketplaceService:PromptProductPurchase(localPlayer, productId)
                end
            end
        end)
    end

    -- RIGHT: centered big gear icon (keeps Patrick's existing image assets).
    local right = make("Frame", {
        Name = "Right",
        Size = UDim2.new(1, -234, 1, 0),
        Position = UDim2.fromOffset(234, 0),
        BackgroundTransparency = 1,
        Parent = card,
    }) :: Frame

    make("ImageLabel", {
        Name = "Icon",
        Size = UDim2.fromOffset(120, 120),
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        BackgroundTransparency = 1,
        Image = GearIcons.getShop(gear.id),
        ScaleType = Enum.ScaleType.Fit,
        Parent = right,
    })

    return card
end

Views.Gears = function(parent: Instance)
    make("UIListLayout", {
        Padding = UDim.new(0, 14),
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = parent,
    })
    buildSectionTitle("ALL GEARS", "Equip one in your hotbar", 1, parent)
    local grid = make("Frame", {
        Size = UDim2.fromScale(1, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        LayoutOrder = 2,
        Parent = parent,
    }) :: Frame
    make("UIListLayout", {
        FillDirection = Enum.FillDirection.Vertical,
        Padding = UDim.new(0, 12),
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = grid,
    })
    for i, gear in ipairs(ShopData.gears) do
        buildGearCard(gear, i, grid)
    end
end

Views.Playtime = function(parent: Instance)
    make("UIListLayout", {
        Padding = UDim.new(0, 14),
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = parent,
    })
    local _, timerLabel = buildHeroCard(parent, {
        icon = "rbxassetid://0",
        iconTint = C.border,
        eyebrow = "⏱  SESSION TIMER",
        title = "Playtime Rewards",
        bigLine = Util.formatTime(math.floor(os.clock() - playtimeStart)),
        body = "Stay in the game to earn rewards. More unlocks coming soon.",
    })
    if timerLabel then
        playtimeHeartbeatConn = RunService.Heartbeat:Connect(function()
            if timerLabel.Parent then
                timerLabel.Text = Util.formatTime(math.floor(os.clock() - playtimeStart))
            end
        end)
    end
end

Views.Rebirth = function(parent: Instance)
    make("UIListLayout", {
        Padding = UDim.new(0, 14),
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = parent,
    })

    -- Fetch current rebirth state (async). Render skeleton, then patch.
    local level = 0
    local nextCost = 0
    local boostPct = 0

    local card, bigLabel = buildHeroCard(parent, {
        icon = "rbxassetid://0",
        iconTint = Color3.fromRGB(168, 85, 247),
        eyebrow = "♻  REBIRTH",
        title = "Rebirth " .. level,
        bigLine = "+" .. boostPct .. "% INCOME",
        body = "Next rebirth: "
            .. Util.formatMoney(nextCost)
            .. ". Reset your progress to gain a permanent income boost.",
        actionText = "REBIRTH  (" .. Util.formatMoney(nextCost) .. ")",
        actionColor = Color3.fromRGB(168, 85, 247),
        onAction = function()
            Remotes.RequestRebirth:FireServer()
        end,
    })

    task.spawn(function()
        local data = Remotes.GetPlayerData:InvokeServer()
        if not data or not card.Parent then
            return
        end
        level = data.rebirthLevel or 0
        boostPct = level * GameConfig.REBIRTH_BOOST_PER_LEVEL
        nextCost = Util.getRebirthCost(level + 1, GameConfig.REBIRTH_COSTS)

        -- Patch labels (re-find by traversing the built card)
        for _, c in ipairs(card:GetChildren()) do
            if c:IsA("TextLabel") and c.TextSize == 28 then
                c.Text = "Rebirth " .. level
            elseif c:IsA("TextLabel") and c.TextSize == 14 and c.TextXAlignment == Enum.TextXAlignment.Left then
                c.Text = "Next rebirth: "
                    .. Util.formatMoney(nextCost)
                    .. ". Reset your progress to gain a permanent income boost."
            elseif c:IsA("TextButton") then
                c.Text = "REBIRTH  (" .. Util.formatMoney(nextCost) .. ")"
            end
        end
        if bigLabel then
            bigLabel.Text = "+" .. boostPct .. "% INCOME"
        end
    end)
end

Views.VIP = function(parent: Instance)
    make("UIListLayout", {
        Padding = UDim.new(0, 14),
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = parent,
    })
    buildHeroCard(parent, {
        icon = "rbxassetid://0",
        iconTint = C.yellow,
        eyebrow = "👑  V.I.P. STATUS",
        title = "Become V.I.P.",
        bigLine = "R$ 299",
        body = "Exclusive perks, chat tag and VIP-only events. Support the game.",
        actionText = "BUY  R$ 299",
        actionColor = C.blueDark,
        onAction = function()
            local productId = GameConfig.DEV_PRODUCTS and GameConfig.DEV_PRODUCTS.VIP
            if productId and productId > 0 then
                MarketplaceService:PromptProductPurchase(localPlayer, productId)
            end
        end,
    })
end

Views.Invite = function(parent: Instance)
    make("UIListLayout", {
        Padding = UDim.new(0, 14),
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = parent,
    })
    buildHeroCard(parent, {
        icon = "rbxassetid://0",
        iconTint = C.green,
        eyebrow = "➕  INVITE A FRIEND",
        title = "Bring your friends in",
        body = "Friends make the base harder to steal from. Invite them and earn a reward.",
        actionText = "INVITE FRIENDS",
        actionColor = C.greenDark,
        onAction = function()
            local ok, err = pcall(function()
                SocialService:PromptGameInvite(localPlayer)
            end)
            if not ok then
                warn("[MenuWindowV2] Invite failed: " .. tostring(err))
            end
        end,
    })
end

Views.Index = function(parent: Instance)
    make("UIListLayout", {
        Padding = UDim.new(0, 14),
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = parent,
    })
    buildHeroCard(parent, {
        icon = "rbxassetid://0",
        iconTint = C.border,
        eyebrow = "📖  COLLECTION INDEX",
        title = "Brainrot Index",
        body = "Your collected brainrots will be displayed here. (Content coming soon — "
            .. "tell Patrick the exact spec for this view.)",
    })
end

Views.Trade = function(parent: Instance)
    make("UIListLayout", {
        Padding = UDim.new(0, 14),
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = parent,
    })
    buildHeroCard(parent, {
        icon = "rbxassetid://0",
        iconTint = C.blue,
        eyebrow = "🔁  TRADING",
        title = "Trade with other players",
        body = "Trading UI coming soon. Tell Patrick the exact trade-flow you want "
            .. "and I'll build it into this view.",
    })
end

-- =============================================================================
-- VIEW SWITCH
-- =============================================================================

local function refreshIndexCount()
    if not indexCountLabel or currentView ~= "Index" then
        return
    end
    task.spawn(function()
        local ok, data = pcall(function()
            return Remotes.GetPlayerData:InvokeServer()
        end)
        if not ok or type(data) ~= "table" then
            return
        end
        local count = 0
        if type(data.inventory) == "table" then
            for _ in pairs(data.inventory) do
                count += 1
            end
        end
        if type(data.placedBrainrots) == "table" then
            for _ in pairs(data.placedBrainrots) do
                count += 1
            end
        end
        if type(data.hotbarBrainrots) == "table" then
            for _ in pairs(data.hotbarBrainrots) do
                count += 1
            end
        end
        if indexCountLabel and currentView == "Index" then
            indexCountLabel.Text = count .. " / " .. INDEX_BRAINROT_CAP .. " BRAINROTS"
        end
    end)
end

setView = function(name: string)
    if not contentFrame or not titleLabel then
        return
    end
    clearContent()
    titleLabel.Text = string.upper(name)
    if indexCountLabel then
        indexCountLabel.Visible = (name == "Index")
    end
    local builder = Views[name]
    if builder then
        builder(contentFrame)
    else
        make("TextLabel", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Text = "Unknown view: " .. name,
            Font = Enum.Font.Gotham,
            TextSize = 16,
            TextColor3 = C.textDim,
            Parent = contentFrame,
        })
    end
    currentView = name
    if name == "Index" then
        refreshIndexCount()
    end
end

-- =============================================================================
-- PUBLIC API
-- =============================================================================

function MenuWindowV2.open(name: string)
    buildChrome()
    setView(name)
    if screenGui then
        screenGui.Enabled = true
        isOpen = true
    end
end

function MenuWindowV2.close()
    if screenGui then
        screenGui.Enabled = false
        isOpen = false
    end
    if playtimeHeartbeatConn then
        playtimeHeartbeatConn:Disconnect()
        playtimeHeartbeatConn = nil
    end
end

function MenuWindowV2.toggle(name: string)
    if isOpen and currentView == name then
        MenuWindowV2.close()
    else
        MenuWindowV2.open(name)
    end
end

function MenuWindowV2.init()
    buildChrome()

    -- Initial pull: cash + owned gears
    task.spawn(function()
        local data = Remotes.GetPlayerData:InvokeServer()
        if not data then
            return
        end
        if typeof(data.money) == "number" then
            currentCash = data.money
            if cashLabel then
                cashLabel.Text = "$ " .. Util.formatMoney(currentCash):sub(2)
            end
        end
        if type(data.ownedGears) == "table" then
            ownedGears = data.ownedGears
        end
    end)

    -- Live cash updates
    Remotes.UpdateMoney.OnClientEvent:Connect(function(newMoney: number)
        currentCash = newMoney
        if cashLabel then
            cashLabel.Text = "$ " .. Util.formatMoney(currentCash):sub(2)
        end
    end)

    -- Live gear state (owned list) — re-render Gears view on change so buy
    -- buttons swap to SELL (and vice versa) without the player having to
    -- close+reopen the window.
    Remotes.UpdateGearState.OnClientEvent:Connect(function(state)
        if type(state) == "table" and type(state.ownedGears) == "table" then
            ownedGears = state.ownedGears
            if isOpen and currentView == "Gears" then
                setView("Gears")
            end
        end
        -- hotbarBrainrots / inventory may have shifted → refresh Index counter.
        refreshIndexCount()
    end)

    -- Inventory pushes (placement/pickup/lucky block/rebirth/admin)
    Remotes.UpdateInventory.OnClientEvent:Connect(function()
        refreshIndexCount()
    end)

    -- Income changes whenever brainrots are placed/removed on the plot.
    -- Proxy signal for placedBrainrots mutations (no dedicated remote exists).
    Remotes.UpdateIncome.OnClientEvent:Connect(function()
        refreshIndexCount()
    end)

    -- Reset the playtime anchor whenever the character respawns. Keeps the
    -- session timer aligned with the actual session, not the module load.
    localPlayer.CharacterAdded:Connect(function()
        playtimeStart = os.clock()
    end)
end

return MenuWindowV2
