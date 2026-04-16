--[[
	AdminClient Module
	Admin panel GUI visible only to players in AdminConfig.
	Provides quick-action buttons for events, player management, and server controls.
]]

local Players = game:GetService("Players")

local AdminConfig = require(game.ReplicatedStorage.Shared.AdminConfig)

local Remotes = game.ReplicatedStorage.Remotes
local localPlayer = Players.LocalPlayer

local AdminClient = {}

-- ============================================================
-- STATE
-- ============================================================

local screenGui = nil
local adminFrame = nil
local isVisible = false

-- ============================================================
-- UI CREATION
-- ============================================================

local COLORS = {
	bg = Color3.fromRGB(20, 20, 35),
	btn = Color3.fromRGB(50, 50, 70),
	btnHover = Color3.fromRGB(70, 70, 100),
	accent = Color3.fromRGB(255, 100, 100),
	text = Color3.fromRGB(220, 220, 230),
	gold = Color3.fromRGB(255, 215, 0),
	pink = Color3.fromRGB(255, 100, 200),
	cyan = Color3.fromRGB(100, 200, 255),
}

local function createButton(parent, text, color, layoutOrder, callback)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -10, 0, 32)
	btn.BackgroundColor3 = color or COLORS.btn
	btn.Text = text
	btn.TextColor3 = COLORS.text
	btn.TextSize = 13
	btn.Font = Enum.Font.GothamBold
	btn.LayoutOrder = layoutOrder
	btn.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = btn

	btn.MouseButton1Click:Connect(callback)
	return btn
end

local function createAdminPanel()
	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "AdminUI"
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	-- Main panel (top-right)
	adminFrame = Instance.new("Frame")
	adminFrame.Name = "AdminPanel"
	adminFrame.Size = UDim2.new(0, 220, 0, 400)
	adminFrame.Position = UDim2.new(1, -235, 0, 60)
	adminFrame.BackgroundColor3 = COLORS.bg
	adminFrame.BackgroundTransparency = 0.1
	adminFrame.Visible = false
	adminFrame.Parent = screenGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = adminFrame

	local stroke = Instance.new("UIStroke")
	stroke.Color = COLORS.accent
	stroke.Thickness = 2
	stroke.Parent = adminFrame

	-- Title
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 35)
	title.BackgroundColor3 = Color3.fromRGB(30, 10, 10)
	title.Text = "ADMIN PANEL"
	title.TextColor3 = COLORS.accent
	title.TextSize = 16
	title.Font = Enum.Font.GothamBold
	title.Parent = adminFrame

	local titleCorner = Instance.new("UICorner")
	titleCorner.CornerRadius = UDim.new(0, 10)
	titleCorner.Parent = title

	-- Scrollable content
	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.new(1, -10, 1, -45)
	scroll.Position = UDim2.new(0, 5, 0, 40)
	scroll.BackgroundTransparency = 1
	scroll.ScrollBarThickness = 4
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = adminFrame

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 5)
	layout.Parent = scroll

	-- Section: Events
	local eventsHeader = Instance.new("TextLabel")
	eventsHeader.Size = UDim2.new(1, 0, 0, 22)
	eventsHeader.BackgroundTransparency = 1
	eventsHeader.Text = "-- EVENTS --"
	eventsHeader.TextColor3 = COLORS.gold
	eventsHeader.TextSize = 12
	eventsHeader.Font = Enum.Font.GothamBold
	eventsHeader.LayoutOrder = 1
	eventsHeader.Parent = scroll

	createButton(scroll, "Gold Shower", COLORS.gold, 2, function()
		Remotes.AdminCommand:FireServer("goldshower", {})
	end)

	createButton(scroll, "Exclusive Spawn", COLORS.pink, 3, function()
		Remotes.AdminCommand:FireServer("exclusivespawn", {})
	end)

	createButton(scroll, "Celestial Spawn", COLORS.cyan, 4, function()
		Remotes.AdminCommand:FireServer("celestialspawn", {})
	end)

	-- Section: Server
	local serverHeader = Instance.new("TextLabel")
	serverHeader.Size = UDim2.new(1, 0, 0, 22)
	serverHeader.BackgroundTransparency = 1
	serverHeader.Text = "-- SERVER --"
	serverHeader.TextColor3 = COLORS.accent
	serverHeader.TextSize = 12
	serverHeader.Font = Enum.Font.GothamBold
	serverHeader.LayoutOrder = 10
	serverHeader.Parent = scroll

	createButton(scroll, "Clear NPC Bases", COLORS.btn, 11, function()
		Remotes.AdminCommand:FireServer("clearbases", {})
	end)

	createButton(scroll, "Spawn Sammy Base", COLORS.btn, 12, function()
		Remotes.AdminCommand:FireServer("spawnbase", {"Sammy"})
	end)

	createButton(scroll, "Spawn BigBoss Base", COLORS.btn, 13, function()
		Remotes.AdminCommand:FireServer("spawnbase", {"BigBoss"})
	end)

	createButton(scroll, "Spawn GoldKing Base", COLORS.btn, 14, function()
		Remotes.AdminCommand:FireServer("spawnbase", {"GoldKing"})
	end)

	-- Section: Player actions
	local playerHeader = Instance.new("TextLabel")
	playerHeader.Size = UDim2.new(1, 0, 0, 22)
	playerHeader.BackgroundTransparency = 1
	playerHeader.Text = "-- SELF --"
	playerHeader.TextColor3 = Color3.fromRGB(100, 255, 100)
	playerHeader.TextSize = 12
	playerHeader.Font = Enum.Font.GothamBold
	playerHeader.LayoutOrder = 20
	playerHeader.Parent = scroll

	createButton(scroll, "Give $1,000,000", Color3.fromRGB(50, 150, 50), 21, function()
		Remotes.AdminCommand:FireServer("givemoney", {localPlayer.Name, "1000000"})
	end)

	createButton(scroll, "Give Tung Tung Tung Sahur", Color3.fromRGB(50, 150, 50), 22, function()
		Remotes.AdminCommand:FireServer("givebrainrot", {localPlayer.Name, "Tung", "Tung", "Tung", "Sahur"})
	end)

	-- Toggle button (always visible)
	local toggleBtn = Instance.new("TextButton")
	toggleBtn.Name = "AdminToggle"
	toggleBtn.Size = UDim2.new(0, 80, 0, 25)
	toggleBtn.Position = UDim2.new(1, -95, 0, 5)
	toggleBtn.BackgroundColor3 = COLORS.accent
	toggleBtn.Text = "Admin"
	toggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	toggleBtn.TextSize = 12
	toggleBtn.Font = Enum.Font.GothamBold
	toggleBtn.Parent = screenGui

	local toggleCorner = Instance.new("UICorner")
	toggleCorner.CornerRadius = UDim.new(0, 6)
	toggleCorner.Parent = toggleBtn

	toggleBtn.MouseButton1Click:Connect(function()
		isVisible = not isVisible
		adminFrame.Visible = isVisible
	end)

	screenGui.Parent = localPlayer.PlayerGui
end

-- ============================================================
-- INITIALIZATION
-- ============================================================

function AdminClient.init()
	-- Only create admin panel for admins
	if not AdminConfig.adminUserIds[localPlayer.UserId] then
		return
	end

	createAdminPanel()
	print("[AdminClient] Admin panel created for " .. localPlayer.Name)
end

return AdminClient
