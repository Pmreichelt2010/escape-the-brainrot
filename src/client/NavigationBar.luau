--[[
	NavigationBar Module
	Top-center navigation bar with 1 teleport button:
	  SPAWN (blue)
	Teleporting is client-side via HumanoidRootPart CFrame.

	The Gears teleport was retired — the MainMenu (StarterGui.MainMenuGui) has
	a Gears icon that opens GearShopUI directly, so the top-bar duplicate is
	redundant.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local NavigationBar = {}

-- ============================================================
-- CONFIGURATION
-- ============================================================

-- Teleport destinations (direct coordinates)
-- Positions land the player slightly in front of each stand (Z offset -5 from center)
-- Y offset +3 studs so the character drops cleanly onto the ground
local TELEPORT_POSITIONS = {
    Spawn = Vector3.new(0, 4, 5),
}

local BUTTONS = {
    { name = "Spawn", color = Color3.fromRGB(60, 120, 220), teleportKey = "Spawn", order = 1 },
}

local BAR_HEIGHT = 44
local BUTTON_WIDTH = 120
local BUTTON_HEIGHT = 36
local BUTTON_GAP = 8
local CORNER_RADIUS = 8

-- ============================================================
-- TELEPORT
-- ============================================================

-- Reusable teleport: moves the local player to the given world position
local function teleportTo(position: Vector3)
    local character = player.Character
    if not character then
        character = player.CharacterAdded:Wait()
    end

    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.Health <= 0 then
        return
    end

    local hrp = character:FindFirstChild("HumanoidRootPart")
    if not hrp then
        return
    end

    hrp.CFrame = CFrame.new(position)
end

-- ============================================================
-- UI CREATION
-- ============================================================

local function createBar()
    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = "NavigationBarGui"
    screenGui.ResetOnSpawn = false
    screenGui.IgnoreGuiInset = true -- ignore Roblox topbar inset so bar sits higher
    screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    -- Container: top center, semi-transparent dark background
    local totalWidth = #BUTTONS * BUTTON_WIDTH + (#BUTTONS - 1) * BUTTON_GAP
    local container = Instance.new("Frame")
    container.Name = "NavBar"
    container.AnchorPoint = Vector2.new(0.5, 0)
    container.Position = UDim2.new(0.5, 0, 0, 4)
    container.Size = UDim2.fromOffset(totalWidth + 16, BAR_HEIGHT)
    container.BackgroundColor3 = Color3.fromRGB(20, 20, 30)
    container.BackgroundTransparency = 0.3
    container.BorderSizePixel = 0
    container.Parent = screenGui

    local containerCorner = Instance.new("UICorner")
    containerCorner.CornerRadius = UDim.new(0, CORNER_RADIUS)
    containerCorner.Parent = container

    local layout = Instance.new("UIListLayout")
    layout.FillDirection = Enum.FillDirection.Horizontal
    layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    layout.VerticalAlignment = Enum.VerticalAlignment.Center
    layout.SortOrder = Enum.SortOrder.LayoutOrder -- sort by LayoutOrder, not alphabetically by name
    layout.Padding = UDim.new(0, BUTTON_GAP)
    layout.Parent = container

    for _, btnInfo in ipairs(BUTTONS) do
        local btn = Instance.new("TextButton")
        btn.Name = "NavBtn_" .. btnInfo.name
        btn.Size = UDim2.fromOffset(BUTTON_WIDTH, BUTTON_HEIGHT)
        btn.BackgroundColor3 = btnInfo.color
        btn.BorderSizePixel = 0
        btn.Text = btnInfo.name
        btn.TextColor3 = Color3.fromRGB(255, 255, 255)
        btn.TextScaled = true
        btn.Font = Enum.Font.GothamBold

        -- Cap text size so short labels don't blow up, while long labels shrink to fit
        local textConstraint = Instance.new("UITextSizeConstraint")
        textConstraint.MaxTextSize = 15
        textConstraint.MinTextSize = 10
        textConstraint.Parent = btn
        btn.LayoutOrder = btnInfo.order
        btn.AutoButtonColor = false
        btn.Parent = container

        local btnCorner = Instance.new("UICorner")
        btnCorner.CornerRadius = UDim.new(0, 6)
        btnCorner.Parent = btn

        -- Subtle glow stroke matching button color
        local stroke = Instance.new("UIStroke")
        stroke.Color = btnInfo.color
        stroke.Thickness = 1
        stroke.Transparency = 0.6
        stroke.Parent = btn

        -- Hover: brighten color
        btn.MouseEnter:Connect(function()
            TweenService:Create(btn, TweenInfo.new(0.15), {
                BackgroundColor3 = Color3.new(
                    math.min(btnInfo.color.R + 0.15, 1),
                    math.min(btnInfo.color.G + 0.15, 1),
                    math.min(btnInfo.color.B + 0.15, 1)
                ),
            }):Play()
            TweenService:Create(stroke, TweenInfo.new(0.15), {
                Transparency = 0.2,
            }):Play()
        end)

        btn.MouseLeave:Connect(function()
            TweenService:Create(btn, TweenInfo.new(0.15), {
                BackgroundColor3 = btnInfo.color,
            }):Play()
            TweenService:Create(stroke, TweenInfo.new(0.15), {
                Transparency = 0.6,
            }):Play()
        end)

        -- Click: quick press animation + teleport
        btn.MouseButton1Click:Connect(function()
            local origSize = btn.Size
            TweenService:Create(btn, TweenInfo.new(0.06), {
                Size = UDim2.fromOffset(BUTTON_WIDTH - 4, BUTTON_HEIGHT - 4),
            }):Play()
            task.wait(0.06)
            TweenService:Create(btn, TweenInfo.new(0.06), {
                Size = origSize,
            }):Play()

            local dest = TELEPORT_POSITIONS[btnInfo.teleportKey]
            if dest then
                teleportTo(dest)
            end
        end)
    end

    screenGui.Parent = playerGui
end

-- ============================================================
-- INIT
-- ============================================================

function NavigationBar.init()
    createBar()
    print("[NavigationBar] Initialized.")
end

return NavigationBar
