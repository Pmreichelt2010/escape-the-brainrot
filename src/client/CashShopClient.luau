--!strict
--[[
	CashShopClient  (Studio-owned — do NOT regenerate ShopGui)

	╔════════════════════════════════════════════════════════════════════╗
	║  ⚠  SOURCE OF TRUTH IS  game.StarterGui.ShopGui                    ║
	║                                                                    ║
	║  Die statische ScreenGui `ShopGui` lebt persistent in StarterGui   ║
	║  (Header, Special Offer, 4 Cash-Packs, VIP/X2, Server Luck, 9      ║
	║  Kategorie-Karten, Settings-Panel). Patrick editiert Icons, Bilder ║
	║  und Feinheiten direkt im Studio.                                  ║
	║                                                                    ║
	║  Dieses Script darf NICHT:                                         ║
	║    • Instance.new für UI-Struktur nutzen                           ║
	║    • game.StarterGui.ShopGui oder dessen Kinder neu bauen          ║
	║    • `createWindow` / `buildIntoStarterGui` wiederbeleben          ║
	║                                                                    ║
	║  Dieses Script darf:                                               ║
	║    • Static-Tree walken (extractRefs)                              ║
	║    • Events verdrahten (MouseButton1Click → PromptProductPurchase) ║
	║    • Animationen auf existierenden UIGradients / Frames laufen     ║
	║    • i18n-Text per Attribute `I18nKey` umschalten                  ║
	║                                                                    ║
	║  Siehe CLAUDE.md → "UI-Eigentum (Pflicht-Hands-off)".              ║
	╚════════════════════════════════════════════════════════════════════╝
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameConfig"))

local CashShopClient = {}

-- ============================================================
-- I18N
-- ============================================================

local I18N: { [string]: { [string]: string } } = {
    en = {
        shop_title = "Shop",
        sale = "SALE",
        special_title = "SPECIAL OFFER",
        special_sub = "Limited time boost \u{2022} Grab it before it's gone!",
        pack_small = "Small Cash Pack",
        pack_medium = "Medium Cash Pack",
        pack_big = "Big Cash Stack",
        pack_million = "Millionaire Bag",
        limited_time = "Limited Time",
        server_luck = "SERVER LUCK!",
        server_time = "+15 MINUTES!",
        upgrade_now = "UPGRADE NOW!",
        settings_title = "SETTINGS",
        set_header = "HEADER COLOR",
        set_accent = "ACCENT COLOR",
        set_bg = "SHOP BACKGROUND",
        set_bg_hint = "0% = transparent \u{00B7} 100% = solid",
        set_lang = "LANGUAGE",
        vip = "VIP",
        x2_cash = "x2 CASH",
        starter_pack = "STARTER PACK",
        pro_pack = "PRO PACK",
        master_pack = "MASTER PACK",
        mythicals = "MYTHICALS",
        secrets = "SECRETS",
        godlys = "GODLYS",
        exclusives = "EXCLUSIVES",
        celestials = "CELESTIALS",
        divines = "DIVINES",
    },
    de = {
        shop_title = "Shop",
        sale = "SALE",
        special_title = "SPEZIAL ANGEBOT",
        special_sub = "Nur kurze Zeit \u{2022} Schnell sein lohnt sich!",
        pack_small = "Kleines Cash Pack",
        pack_medium = "Mittleres Cash Pack",
        pack_big = "Großer Cash Stack",
        pack_million = "Millionär Beutel",
        limited_time = "Limitierte Zeit",
        server_luck = "SERVER GLÜCK!",
        server_time = "+15 MINUTEN!",
        upgrade_now = "JETZT UPGRADEN!",
        settings_title = "EINSTELLUNGEN",
        set_header = "HEADER FARBE",
        set_accent = "AKZENT FARBE",
        set_bg = "SHOP HINTERGRUND",
        set_bg_hint = "0% = durchsichtig \u{00B7} 100% = voll",
        set_lang = "SPRACHE",
        vip = "VIP",
        x2_cash = "x2 CASH",
        starter_pack = "STARTER PACK",
        pro_pack = "PRO PACK",
        master_pack = "MASTER PACK",
        mythicals = "MYTHICALS",
        secrets = "SECRETS",
        godlys = "GODLYS",
        exclusives = "EXCLUSIVES",
        celestials = "CELESTIALS",
        divines = "DIVINES",
    },
    ru = {
        shop_title = "Магазин",
        sale = "АКЦИЯ",
        special_title = "СПЕЦ ПРЕДЛОЖЕНИЕ",
        special_sub = "Только сейчас \u{2022} Успей забрать!",
        pack_small = "Малый Набор",
        pack_medium = "Средний Набор",
        pack_big = "Большая Пачка",
        pack_million = "Мешок Миллионера",
        limited_time = "Ограничено",
        server_luck = "УДАЧА СЕРВЕРА!",
        server_time = "+15 МИНУТ!",
        upgrade_now = "УЛУЧШИТЬ!",
        settings_title = "НАСТРОЙКИ",
        set_header = "ЦВЕТ ШАПКИ",
        set_accent = "АКЦЕНТ",
        set_bg = "ФОН МАГАЗИНА",
        set_bg_hint = "0% = прозрачный \u{00B7} 100% = плотный",
        set_lang = "ЯЗЫК",
        vip = "VIP",
        x2_cash = "x2 КЕШ",
        starter_pack = "СТАРТ ПАК",
        pro_pack = "ПРО ПАК",
        master_pack = "МАСТЕР ПАК",
        mythicals = "МИФИЧЕСКИЕ",
        secrets = "СЕКРЕТНЫЕ",
        godlys = "БОЖЕСТВ.",
        exclusives = "ЭКСКЛЮЗИВЫ",
        celestials = "НЕБЕСНЫЕ",
        divines = "БОГИ",
    },
    es = {
        shop_title = "Tienda",
        sale = "OFERTA",
        special_title = "OFERTA ESPECIAL",
        special_sub = "Tiempo limitado \u{2022} ¡Aprovecha ya!",
        pack_small = "Paquete Pequeño",
        pack_medium = "Paquete Mediano",
        pack_big = "Gran Paquete",
        pack_million = "Bolsa Millonaria",
        limited_time = "Tiempo Limitado",
        server_luck = "¡SUERTE DEL SERVIDOR!",
        server_time = "¡+15 MINUTOS!",
        upgrade_now = "¡MEJORAR YA!",
        settings_title = "AJUSTES",
        set_header = "COLOR DE CABECERA",
        set_accent = "COLOR DE ACENTO",
        set_bg = "FONDO DE TIENDA",
        set_bg_hint = "0% = transparente \u{00B7} 100% = sólido",
        set_lang = "IDIOMA",
        vip = "VIP",
        x2_cash = "x2 CASH",
        starter_pack = "PAQ. INICIAL",
        pro_pack = "PAQ. PRO",
        master_pack = "PAQ. MAESTRO",
        mythicals = "MÍTICOS",
        secrets = "SECRETOS",
        godlys = "DIVINOS",
        exclusives = "EXCLUSIVOS",
        celestials = "CELESTIALES",
        divines = "DIVINOS",
    },
    fr = {
        shop_title = "Boutique",
        sale = "PROMO",
        special_title = "OFFRE SPÉCIALE",
        special_sub = "Durée limitée \u{2022} À saisir vite !",
        pack_small = "Petit Pack",
        pack_medium = "Pack Moyen",
        pack_big = "Gros Paquet",
        pack_million = "Sac Millionnaire",
        limited_time = "Temps Limité",
        server_luck = "CHANCE SERVEUR !",
        server_time = "+15 MINUTES !",
        upgrade_now = "AMÉLIORER !",
        settings_title = "PARAMÈTRES",
        set_header = "COULEUR D'EN-TÊTE",
        set_accent = "COULEUR D'ACCENT",
        set_bg = "FOND DE BOUTIQUE",
        set_bg_hint = "0% = transparent \u{00B7} 100% = opaque",
        set_lang = "LANGUE",
        vip = "VIP",
        x2_cash = "x2 CASH",
        starter_pack = "PACK DÉBUT",
        pro_pack = "PACK PRO",
        master_pack = "PACK MAÎTRE",
        mythicals = "MYTHIQUES",
        secrets = "SECRETS",
        godlys = "DIVINS",
        exclusives = "EXCLUSIFS",
        celestials = "CÉLESTES",
        divines = "DIVINS",
    },
}

-- ============================================================
-- STATE
-- ============================================================

type State = {
    lang: string,
    opacity: number,
    isOpen: boolean,
    headerA: Color3,
    headerB: Color3,
    accentA: Color3,
    accentB: Color3,
    accentC: Color3,
}

local state: State = {
    lang = "en",
    opacity = 0.5,
    isOpen = false,
    headerA = Color3.fromRGB(255, 194, 31),
    headerB = Color3.fromRGB(255, 138, 0),
    accentA = Color3.fromRGB(76, 227, 90),
    accentB = Color3.fromRGB(22, 160, 43),
    accentC = Color3.fromRGB(11, 92, 24),
}

-- ============================================================
-- REFS
-- ============================================================

type AnimatedGrad = { gradient: UIGradient, variant: string }

type Refs = {
    gui: ScreenGui,
    root: Frame,
    window: Frame,
    header: Frame,
    body: Frame,
    shopPanel: ScrollingFrame,
    settingsPanel: Frame,
    closeBtn: TextButton,
    settingsBtn: TextButton,
    backBtn: TextButton,
    buyButtons: { [string]: TextButton },
    i18nLabels: { [Instance]: string },
    animatedGradients: { AnimatedGrad },
    headerGradient: UIGradient?,
    packIcons: { ImageLabel },
    serverLuckShine: UIGradient?,
    buyShines: { UIGradient },
    opacitySlider: Frame?,
    opacityFill: Frame?,
    opacityVal: TextLabel?,
    langButtons: { [string]: TextButton },
    headerSwatches: { TextButton },
    accentSwatches: { TextButton },
}

local refs: Refs? = nil

-- ============================================================
-- HELPERS
-- ============================================================

local function getPlayerGui(): Instance?
    local p = Players.LocalPlayer
    return p and p:WaitForChild("PlayerGui") or nil
end

local function getProductId(productKey: string): number
    local key = string.upper(productKey)
    local products = (GameConfig :: any).DEV_PRODUCTS
    local id = products and products[key]
    return (typeof(id) == "number") and id or 0
end

local function getGamePassId(productKey: string): number
    local key = string.upper(productKey)
    local passes = (GameConfig :: any).GAMEPASSES
    local id = passes and passes[key]
    return (typeof(id) == "number") and id or 0
end

-- ============================================================
-- EXTRACT REFS
-- ============================================================

local function extractRefs(gui: ScreenGui): Refs
    local root = gui:WaitForChild("Root") :: Frame
    local window = root:WaitForChild("ShopWindow") :: Frame
    local header = window:WaitForChild("Header") :: Frame
    local body = window:WaitForChild("Body") :: Frame
    local shopPanel = body:WaitForChild("ShopPanel") :: ScrollingFrame
    local settingsPanel = body:WaitForChild("SettingsPanel") :: Frame
    local btnRow = header:WaitForChild("BtnRow")

    local r: Refs = {
        gui = gui,
        root = root,
        window = window,
        header = header,
        body = body,
        shopPanel = shopPanel,
        settingsPanel = settingsPanel,
        closeBtn = btnRow:WaitForChild("CloseBtn") :: TextButton,
        settingsBtn = btnRow:WaitForChild("SettingsBtn") :: TextButton,
        backBtn = (settingsPanel:WaitForChild("Head") :: Instance):WaitForChild("BackBtn") :: TextButton,
        buyButtons = {},
        i18nLabels = {},
        animatedGradients = {},
        headerGradient = nil,
        packIcons = {},
        serverLuckShine = nil,
        buyShines = {},
        opacitySlider = nil,
        opacityFill = nil,
        opacityVal = nil,
        langButtons = {},
        headerSwatches = {},
        accentSwatches = {},
    }

    for _, c in ipairs(header:GetChildren()) do
        if c:IsA("UIGradient") then
            r.headerGradient = c
            break
        end
    end

    local h4 = shopPanel:FindFirstChild("Holder4")
    local sl = h4 and h4:FindFirstChild("ServerLuck")
    local sw = sl and sl:FindFirstChild("Sweep")
    if sw then
        for _, ch in ipairs(sw:GetChildren()) do
            if ch:IsA("UIGradient") and ch:GetAttribute("ServerLuckShine") == true then
                r.serverLuckShine = ch
                break
            end
        end
    end

    local h2 = shopPanel:FindFirstChild("Holder2")
    local pg = h2 and h2:FindFirstChild("PackGrid")
    if pg then
        for _, card in ipairs(pg:GetChildren()) do
            local slot = card:FindFirstChild("IconSlot")
            if slot and slot:IsA("ImageLabel") then
                table.insert(r.packIcons, slot)
            end
        end
    end

    for _, d in ipairs(gui:GetDescendants()) do
        if d:IsA("TextLabel") or d:IsA("TextButton") then
            local key = d:GetAttribute("I18nKey")
            if typeof(key) == "string" then
                r.i18nLabels[d] = key
            end
        end
        if d:IsA("TextButton") then
            local pk = d:GetAttribute("ProductKey")
            if typeof(pk) == "string" then
                r.buyButtons[pk] = d
            end
            local lang = d:GetAttribute("LangCode")
            if typeof(lang) == "string" then
                r.langButtons[lang] = d
            end
            if typeof(d:GetAttribute("HeaderA")) == "Color3" then
                table.insert(r.headerSwatches, d)
            end
            if typeof(d:GetAttribute("AccentA")) == "Color3" then
                table.insert(r.accentSwatches, d)
            end
        end
        if d:IsA("UIGradient") then
            local v = d:GetAttribute("AnimVariant")
            if typeof(v) == "string" then
                table.insert(r.animatedGradients, { gradient = d, variant = v })
            end
            if d:GetAttribute("BuyShine") == true then
                table.insert(r.buyShines, d)
            end
        end
    end

    local body2 = settingsPanel:FindFirstChild("Body2")
    local bgCard = body2 and body2:FindFirstChild("BgOpacityCard")
    if bgCard then
        local slider = bgCard:FindFirstChild("Slider")
        if slider and slider:IsA("Frame") then
            r.opacitySlider = slider
            local fill = slider:FindFirstChild("Fill")
            if fill and fill:IsA("Frame") then
                r.opacityFill = fill
            end
        end
        local vt = bgCard:FindFirstChild("ValText")
        if vt and vt:IsA("TextLabel") then
            r.opacityVal = vt
        end
    end

    return r
end

-- ============================================================
-- ICON SYNC
-- Patrick setzt Bilder in `ShopGui.Icons/<Kategorie>/<name>.icon`
-- (flacher Studio-Baum). Der Client spiegelt die `Image`-Property
-- auf den tatsächlichen Karten-Slot. Live-Update bei jeder Änderung.
-- ============================================================

type IconBinding = { folder: string, name: string, dst: string }

local ICON_BINDINGS: { IconBinding } = {
    {
        folder = "Geld",
        name = "25k.icon",
        dst = "Root/ShopWindow/Body/ShopPanel/Holder2/PackGrid/Cash25K/IconSlot",
    },
    {
        folder = "Geld",
        name = "100k.icon",
        dst = "Root/ShopWindow/Body/ShopPanel/Holder2/PackGrid/Cash100K/IconSlot",
    },
    {
        folder = "Geld",
        name = "500k.icon",
        dst = "Root/ShopWindow/Body/ShopPanel/Holder2/PackGrid/Cash500K/IconSlot",
    },
    {
        folder = "Geld",
        name = "Millionaire.icon",
        dst = "Root/ShopWindow/Body/ShopPanel/Holder2/PackGrid/CashMillionaire/IconSlot",
    },
    {
        folder = "VIP",
        name = "VIP.icon",
        dst = "Root/ShopWindow/Body/ShopPanel/Holder3/PerkRow/VIPCard/IconSlot/Image",
    },
    {
        folder = "X2Cash",
        name = "X2Cash.icon",
        dst = "Root/ShopWindow/Body/ShopPanel/Holder3/PerkRow/X2CashCard/IconSlot/Image",
    },
    {
        folder = "ServerLuck",
        name = "ServerLuck.icon",
        dst = "Root/ShopWindow/Body/ShopPanel/Holder4/ServerLuck/IconSlot/Image",
    },
}

local PACK_NAMES = {
    "StarterPack",
    "ProPack",
    "MasterPack",
    "Mythicals",
    "Secrets",
    "Godlys",
    "Exclusives",
    "Celestials",
    "Divines",
}
for _, pname in ipairs(PACK_NAMES) do
    for i = 1, 3 do
        table.insert(ICON_BINDINGS, {
            folder = pname,
            name = "Slot" .. i .. ".icon",
            dst = "Root/ShopWindow/Body/ShopPanel/Holder5/CategoryStack/"
                .. pname
                .. "/Inner/Right/Slot"
                .. i
                .. "/Image",
        })
    end
end

local function getByPath(root: Instance, path: string): Instance?
    local cur: Instance? = root
    for part in path:gmatch("[^/]+") do
        if not cur then
            return nil
        end
        cur = cur:FindFirstChild(part)
    end
    return cur
end

local function enforceHidden(inst: Instance)
    if inst:IsA("ImageLabel") or inst:IsA("ImageButton") then
        (inst :: any).Visible = false
    end
end

local function syncIcons(gui: ScreenGui)
    local iconsRoot = gui:FindFirstChild("Icons")
    if not iconsRoot then
        return
    end

    -- Defensive: storage ImageLabels in Icons/ must never render on screen.
    -- Folders don't clip rendering of ScreenGui descendants, so we hide them explicitly.
    for _, d in ipairs(iconsRoot:GetDescendants()) do
        enforceHidden(d)
    end
    iconsRoot.DescendantAdded:Connect(enforceHidden)

    for _, b in ipairs(ICON_BINDINGS) do
        local folder = iconsRoot:FindFirstChild(b.folder)
        local src = folder and folder:FindFirstChild(b.name)
        local dst = getByPath(gui, b.dst)
        if src and src:IsA("ImageLabel") and dst and dst:IsA("ImageLabel") then
            if src.Image ~= "" then
                dst.Image = src.Image
            end
            src:GetPropertyChangedSignal("Image"):Connect(function()
                dst.Image = src.Image
            end)
        end
    end
end

-- ============================================================
-- I18N APPLY
-- ============================================================

local function applyI18n()
    local r = refs
    if not r then
        return
    end
    local dict = I18N[state.lang] or I18N.en
    for inst, key in pairs(r.i18nLabels) do
        local txt = dict[key]
        if txt then
            (inst :: any).Text = txt
        end
    end
end

-- ============================================================
-- PRESS EFFECT
-- ============================================================

local function playPress(btn: TextButton)
    TweenService:Create(btn, TweenInfo.new(0.08), { Position = UDim2.fromOffset(6, 3) }):Play()
    task.delay(0.08, function()
        TweenService:Create(btn, TweenInfo.new(0.12), { Position = UDim2.fromOffset(6, 0) }):Play()
    end)
end

-- ============================================================
-- WIRING
-- ============================================================

local function wireButtons()
    local r = refs
    if not r then
        return
    end

    r.closeBtn.MouseButton1Click:Connect(function()
        CashShopClient.close()
    end)
    r.settingsBtn.MouseButton1Click:Connect(function()
        CashShopClient.showSettings(true)
    end)
    r.backBtn.MouseButton1Click:Connect(function()
        CashShopClient.showSettings(false)
    end)

    for pk, btn in pairs(r.buyButtons) do
        btn.MouseButton1Click:Connect(function()
            local gpId = getGamePassId(pk)
            if gpId ~= 0 then
                pcall(function()
                    MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, gpId)
                end)
            else
                local id = getProductId(pk)
                if id ~= 0 then
                    pcall(function()
                        MarketplaceService:PromptProductPurchase(Players.LocalPlayer, id)
                    end)
                else
                    warn(("[CashShop] No DevProduct/GamePass ID for '%s'"):format(pk))
                end
            end
            playPress(btn)
        end)
    end

    for lang, btn in pairs(r.langButtons) do
        btn.MouseButton1Click:Connect(function()
            CashShopClient.setLanguage(lang)
        end)
    end

    for _, btn in ipairs(r.headerSwatches) do
        btn.MouseButton1Click:Connect(function()
            local a = btn:GetAttribute("HeaderA")
            local b = btn:GetAttribute("HeaderB")
            if typeof(a) == "Color3" and typeof(b) == "Color3" then
                CashShopClient.setHeaderColors(a, b)
            end
        end)
    end

    for _, btn in ipairs(r.accentSwatches) do
        btn.MouseButton1Click:Connect(function()
            local a = btn:GetAttribute("AccentA")
            local b = btn:GetAttribute("AccentB")
            local c = btn:GetAttribute("AccentC")
            if typeof(a) == "Color3" and typeof(b) == "Color3" and typeof(c) == "Color3" then
                CashShopClient.setAccentColors(a, b, c)
            end
        end)
    end
end

-- ============================================================
-- OPACITY SLIDER
-- ============================================================

local function wireOpacitySlider()
    local r = refs
    if not r or not r.opacitySlider or not r.opacityFill or not r.opacityVal then
        return
    end
    local slider = r.opacitySlider :: Frame
    local fill = r.opacityFill :: Frame
    local valTxt = r.opacityVal :: TextLabel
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
    UserInputService.InputChanged:Connect(function(io)
        if not dragging then
            return
        end
        if io.UserInputType == Enum.UserInputType.MouseMovement or io.UserInputType == Enum.UserInputType.Touch then
            local rel = io.Position.X - slider.AbsolutePosition.X
            local pct = math.clamp(rel / math.max(slider.AbsoluteSize.X, 1), 0, 1)
            CashShopClient.setOpacity(math.floor(pct * 100))
            fill.Size = UDim2.fromScale(pct, 1)
            valTxt.Text = math.floor(pct * 100) .. "%"
        end
    end)
end

-- ============================================================
-- ANIMATIONS
-- ============================================================

local function animateGradient(entry: AnimatedGrad)
    local g = entry.gradient
    local v = entry.variant
    local duration: number, style: Enum.EasingStyle, dir: Enum.EasingDirection
    if v == "mythical" then
        duration, style, dir = 4.0, Enum.EasingStyle.Linear, Enum.EasingDirection.Out
    elseif v == "secret" then
        duration, style, dir = 4.0, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut
    elseif v == "godly" then
        duration, style, dir = 3.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut
    elseif v == "exclusive" or v == "celestial" or v == "divine" then
        duration, style, dir = 1.25, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut
    else
        return
    end

    task.spawn(function()
        while g.Parent do
            TweenService:Create(g, TweenInfo.new(duration, style, dir), { Offset = Vector2.new(1, 0) }):Play()
            task.wait(duration)
            if v == "mythical" then
                g.Offset = Vector2.new(-1, 0)
            end
            TweenService:Create(g, TweenInfo.new(duration, style, dir), { Offset = Vector2.new(0, 0) }):Play()
            task.wait(duration)
        end
    end)
end

local function animatePackIcon(slot: ImageLabel, idx: number)
    local offsets = { -6, -10, -8, -7 }
    local off = offsets[idx] or -8
    task.spawn(function()
        while slot.Parent do
            TweenService:Create(
                slot,
                TweenInfo.new(1.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
                { Position = UDim2.fromOffset(6, 6 + off) }
            ):Play()
            task.wait(1.8)
            TweenService:Create(
                slot,
                TweenInfo.new(1.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
                { Position = UDim2.fromOffset(6, 6) }
            ):Play()
            task.wait(1.8)
        end
    end)
end

local function animateServerLuckShine(g: UIGradient)
    task.spawn(function()
        while g.Parent do
            g.Offset = Vector2.new(-1.2, 0)
            TweenService:Create(
                g,
                TweenInfo.new(3.0, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
                { Offset = Vector2.new(1.2, 0) }
            ):Play()
            task.wait(3.0 + 1.0)
        end
    end)
end

local function animateBuyShine(g: UIGradient, stagger: number)
    task.spawn(function()
        task.wait(stagger)
        while g.Parent do
            g.Offset = Vector2.new(-1.2, 0)
            TweenService:Create(
                g,
                TweenInfo.new(5.0, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
                { Offset = Vector2.new(1.2, 0) }
            ):Play()
            task.wait(5.0 + 2.0)
        end
    end)
end

local function startAnimations()
    local r = refs
    if not r then
        return
    end
    for _, entry in ipairs(r.animatedGradients) do
        animateGradient(entry)
    end
    for i, slot in ipairs(r.packIcons) do
        animatePackIcon(slot, i)
    end
    if r.serverLuckShine then
        animateServerLuckShine(r.serverLuckShine)
    end
    for _, g in ipairs(r.buyShines) do
        animateBuyShine(g, math.random() * 4)
    end
end

-- ============================================================
-- PUBLIC API
-- ============================================================

function CashShopClient.open()
    local r = refs
    if not r then
        return
    end
    state.isOpen = true
    r.root.Visible = true
    r.shopPanel.Position = UDim2.fromScale(0, 0)
    r.settingsPanel.Position = UDim2.fromScale(1, 0)
end

function CashShopClient.close()
    local r = refs
    if not r then
        return
    end
    state.isOpen = false
    r.root.Visible = false
end

function CashShopClient.toggle()
    if state.isOpen then
        CashShopClient.close()
    else
        CashShopClient.open()
    end
end

function CashShopClient.showSettings(show: boolean)
    local r = refs
    if not r then
        return
    end
    local ti = TweenInfo.new(0.32, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
    if show then
        TweenService:Create(r.shopPanel, ti, { Position = UDim2.fromScale(-1, 0) }):Play()
        TweenService:Create(r.settingsPanel, ti, { Position = UDim2.fromScale(0, 0) }):Play()
    else
        TweenService:Create(r.shopPanel, ti, { Position = UDim2.fromScale(0, 0) }):Play()
        TweenService:Create(r.settingsPanel, ti, { Position = UDim2.fromScale(1, 0) }):Play()
    end
end

function CashShopClient.setOpacity(pct: number)
    state.opacity = math.clamp(pct / 100, 0, 1)
    local r = refs
    if r then
        r.window.BackgroundTransparency = 1 - state.opacity
    end
end

function CashShopClient.setLanguage(lang: string)
    if I18N[lang] then
        state.lang = lang
        applyI18n()
    end
end

function CashShopClient.setHeaderColors(a: Color3, b: Color3)
    state.headerA, state.headerB = a, b
    local r = refs
    if not r then
        return
    end
    r.header.BackgroundColor3 = a
    if r.headerGradient then
        r.headerGradient.Color = ColorSequence.new(a, b)
    end
end

function CashShopClient.setAccentColors(a: Color3, b: Color3, c: Color3)
    state.accentA, state.accentB, state.accentC = a, b, c
    local r = refs
    if r then
        r.shopPanel.ScrollBarImageColor3 = a
    end
end

function CashShopClient.init(): Refs?
    local pg = getPlayerGui()
    if not pg then
        warn("[CashShopClient] PlayerGui unavailable")
        return nil
    end
    local gui = pg:WaitForChild("ShopGui") :: ScreenGui
    gui.Enabled = true
    refs = extractRefs(gui)
    -- Ensure opening/closing state matches
    local r = refs
    if r then
        r.root.Visible = false
        r.shopPanel.Position = UDim2.fromScale(0, 0)
        r.settingsPanel.Position = UDim2.fromScale(1, 0)
    end
    applyI18n()
    syncIcons(gui)
    wireButtons()
    wireOpacitySlider()
    startAnimations()
    return refs
end

return CashShopClient
