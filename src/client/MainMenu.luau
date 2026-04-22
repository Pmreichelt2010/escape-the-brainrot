--[[
	MainMenu Module  (Studio-owned — do NOT regenerate)

	╔════════════════════════════════════════════════════════════════════╗
	║  ⚠  SOURCE OF TRUTH IS  game.StarterGui.MainMenuGui                ║
	║                                                                    ║
	║  Patrick editiert Layout, Icons, Farben und Bilder der UI direkt   ║
	║  in Roblox Studio. Die Instanzen (MainMenu + 7 Popup-Windows + die ║
	║  8 MenuButton_* mit ihren ImageLabel-Icons) liegen persistent in   ║
	║  StarterGui und werden von Roblox beim Spawn in PlayerGui geklont. ║
	║                                                                    ║
	║  Dieses Script darf:                                               ║
	║    • auf die bereits vorhandenen Instanzen warten                  ║
	║    • Events an sie binden (Button-Klicks, Label-Updates)           ║
	║                                                                    ║
	║  Dieses Script darf NICHT:                                         ║
	║    • Instance.new("ScreenGui") / Frame / Button-Strukturen bauen   ║
	║    • eine buildIntoStarterGui / createUI / createWindow Funktion   ║
	║      wiedereinführen                                               ║
	║    • game.StarterGui.MainMenuGui oder dessen Kinder verändern      ║
	║    • Patricks Hand-Arbeit überschreiben oder regenerieren          ║
	║                                                                    ║
	║  Siehe CLAUDE.md → "UI-Eigentum (Pflicht-Hands-off)".              ║
	╚════════════════════════════════════════════════════════════════════╝
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local GameConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameConfig"))

-- LocalPlayer / PlayerGui lazy resolver. Module-scope WaitForChild would hang
-- in Studio's Edit-mode plugin context.
local function getPlayerGui(): Instance?
    local p = Players.LocalPlayer
    return p and p:WaitForChild("PlayerGui") or nil
end

local MainMenu = {}

-- Button names as they appear in StarterGui.MainMenuGui.MainMenu.MenuButton_*.
-- Used to iterate the static tree in extractRefs().
local MENU_BUTTONS = {
    { name = "Shop" },
    { name = "Index" },
    { name = "Gears" },
    { name = "Playtime" },
    { name = "Rebirth" },
    { name = "Trade" },
    { name = "VIP" },
    { name = "Invite" },
}

-- ============================================================
-- STATIC-TREE WALKERS
-- ============================================================

-- Resolves references inside the StarterGui-cloned ScreenGui in PlayerGui.
local function extractRefs(screenGui: ScreenGui)
    local menuFrame = screenGui:WaitForChild("MainMenu")
    local buttons = {}
    local windows = {}
    for _, info in ipairs(MENU_BUTTONS) do
        buttons[info.name] = menuFrame:WaitForChild("MenuButton_" .. info.name)
        if info.name ~= "Shop" then
            local w = screenGui:FindFirstChild(info.name .. "Window")
            if w then
                windows[info.name] = w
            end
        end
    end
    return {
        screenGui = screenGui,
        menuFrame = menuFrame,
        buttons = buttons,
        windows = windows,
    }
end

-- ============================================================
-- INIT
-- ============================================================

function MainMenu.init(shopFrame, shopOpener, shopCloser)
    local pg = getPlayerGui()
    assert(pg, "[MainMenu] PlayerGui unavailable — run this on the client.")

    local screenGui = pg:WaitForChild("MainMenuGui")
    local ui = extractRefs(screenGui)

    if shopFrame then
        ui.windows["Shop"] = shopFrame
    end

    -- Force-hide the old hand-authored sub-windows. They stay in StarterGui
    -- for rollback, but every MenuButton now routes to MenuWindowV2 so the
    -- old windows must never appear.
    for _, window in pairs(ui.windows) do
        if window:IsA("GuiObject") then
            window.Visible = false
        end
    end

    local MenuWindowV2 = require(script.Parent:WaitForChild("MenuWindowV2"))
    local MenuButtonAnimator = require(script.Parent:WaitForChild("MenuButtonAnimator"))

    -- Per-button idle personality (matches the feel Patrick requested —
    -- subtle but each button has a distinct micro-motion).
    local PERSONALITIES: { [string]: string } = {
        Shop = "shine",
        Index = "pop",
        Gears = "bounce",
        Playtime = "pulse",
        Rebirth = "rotate",
        Trade = "slide",
        VIP = "glow",
        Invite = "friendly",
    }

    -- Attach animations. Iterate in the MENU_BUTTONS order so the appear
    -- stagger is deterministic (Shop first, Invite last).
    for i, entry in ipairs(MENU_BUTTONS) do
        local btn = ui.buttons[entry.name]
        if btn and btn:IsA("GuiButton") then
            MenuButtonAnimator.attach(btn, PERSONALITIES[entry.name], i - 1)
        end
    end

    local localPlayer = Players.LocalPlayer

    for name, btn in pairs(ui.buttons) do
        if btn:IsA("GuiButton") then
            btn.MouseButton1Click:Connect(function()
                if name == "Shop" and shopOpener then
                    MenuWindowV2.close()
                    shopOpener()
                elseif name == "Invite" then
                    -- Skip the menu entirely — fire the Roblox invite prompt directly.
                    if localPlayer then
                        local ok, err = pcall(function()
                            SocialService:PromptGameInvite(localPlayer)
                        end)
                        if not ok then
                            warn("[MainMenu] PromptGameInvite failed: " .. tostring(err))
                        end
                    end
                elseif name == "VIP" then
                    -- Direct GamePass purchase prompt, no menu window.
                    local gpId = (GameConfig :: any).GAMEPASSES and (GameConfig :: any).GAMEPASSES.VIP
                    if typeof(gpId) == "number" and gpId > 0 and localPlayer then
                        pcall(function()
                            MarketplaceService:PromptGamePassPurchase(localPlayer, gpId)
                        end)
                    end
                    return
                else
                    if shopCloser then
                        shopCloser()
                    end
                    MenuWindowV2.toggle(name)
                end
            end)
        end
    end
end

return MainMenu
