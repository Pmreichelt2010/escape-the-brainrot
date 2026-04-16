--[[
	MainMenu Module
	Creates a 2-column grid menu with 8 buttons and their popup windows.
]]

local Players = game:GetService("Players")
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- ============================================================
-- CONFIGURATION
-- ============================================================

local COLORS = {
	buttonBackground = Color3.fromRGB(50, 50, 50),
	buttonBorder = Color3.fromRGB(0, 0, 0),
	buttonText = Color3.fromRGB(255, 255, 255),
	iconPlaceholder = Color3.fromRGB(180, 180, 180),
	panelBackground = Color3.fromRGB(35, 35, 35),
	titleBar = Color3.fromRGB(45, 45, 45),
	titleText = Color3.fromRGB(255, 255, 255),
	contentText = Color3.fromRGB(220, 220, 220),
	itemBackground = Color3.fromRGB(50, 50, 50),
	tradeGreen = Color3.fromRGB(40, 180, 70),
	scrollBar = Color3.fromRGB(80, 80, 80),
	accent = Color3.fromRGB(0, 170, 255),
}

local BUTTON_SIZE = 82
local GRID_PADDING = 8
local WINDOW_SIZE = UDim2.fromOffset(360, 420)

-- Replace 0 with your uploaded Shop.png asset ID (e.g. 123456789)
local SHOP_ICON_ASSET = "rbxassetid://0"

-- Image config: aspect ratio and detail level drive adaptive sizing
-- aspectRatio: width / height of the source image (1.0 = square)
-- detail: "low" = simple icon, "medium" = some gradients, "high" = very detailed
local SHOP_ICON_CONFIG = {
	aspectRatio = 1.0,
	detail = "medium",
}

local MENU_BUTTONS = {
	{ name = "Shop",     icon = SHOP_ICON_ASSET, isImage = true, order = 1 },
	{ name = "Index",    icon = "I",  order = 2 },
	{ name = "Gears",    icon = "G",  order = 3 },
	{ name = "Playtime", icon = "P",  order = 4 },
	{ name = "Rebirth",  icon = "R",  order = 5 },
	{ name = "Trade",    icon = "T",  order = 6 },
	{ name = "VIP",      icon = "V",  order = 7 },
	{ name = "Invite",   icon = "Iv", order = 8 },
}

-- ============================================================
-- HELPERS
-- ============================================================

local MainMenu = {}

-- Compute icon size adaptively based on aspect ratio and detail level
-- Returns width, height that fit within the button with consistent padding
local function computeIconSize(config)
	local padding = 12 -- px reserved on each side for spacing
	local maxExtent = BUTTON_SIZE - padding * 2 -- available space (upper area)

	-- Scale slightly larger for detailed images so gradients stay readable
	local detailScale = { low = 0.80, medium = 0.90, high = 1.0 }
	local scale = detailScale[config.detail] or 0.90

	local baseSize = math.floor(maxExtent * scale)

	-- Adapt to aspect ratio: fit the icon within a baseSize box
	local ar = config.aspectRatio
	local w, h
	if ar >= 1.0 then
		w = baseSize
		h = math.floor(baseSize / ar)
	else
		h = baseSize
		w = math.floor(baseSize * ar)
	end

	return w, h
end

local function createWindow(parent, title)
	local frame = Instance.new("Frame")
	frame.Name = title .. "Window"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = WINDOW_SIZE
	frame.BackgroundColor3 = COLORS.panelBackground
	frame.BackgroundTransparency = 0.03
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = COLORS.accent
	stroke.Thickness = 1
	stroke.Transparency = 0.5
	stroke.Parent = frame

	-- Title bar
	local titleBar = Instance.new("Frame")
	titleBar.Name = "TitleBar"
	titleBar.Size = UDim2.new(1, 0, 0, 40)
	titleBar.BackgroundColor3 = COLORS.titleBar
	titleBar.BorderSizePixel = 0
	titleBar.Parent = frame

	local titleCorner = Instance.new("UICorner")
	titleCorner.CornerRadius = UDim.new(0, 8)
	titleCorner.Parent = titleBar

	local titleMask = Instance.new("Frame")
	titleMask.Name = "BottomMask"
	titleMask.Position = UDim2.new(0, 0, 1, -8)
	titleMask.Size = UDim2.new(1, 0, 0, 8)
	titleMask.BackgroundColor3 = COLORS.titleBar
	titleMask.BorderSizePixel = 0
	titleMask.Parent = titleBar

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "TitleLabel"
	titleLabel.Size = UDim2.fromScale(1, 1)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Text = title
	titleLabel.TextColor3 = COLORS.titleText
	titleLabel.TextSize = 20
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.Parent = titleBar

	-- Close button
	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.new(1, -6, 0, 6)
	closeBtn.Size = UDim2.fromOffset(28, 28)
	closeBtn.BackgroundTransparency = 1
	closeBtn.Text = "X"
	closeBtn.TextColor3 = COLORS.titleText
	closeBtn.TextSize = 16
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.Parent = titleBar

	closeBtn.MouseButton1Click:Connect(function()
		frame.Visible = false
	end)

	-- Content area
	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Position = UDim2.new(0, 0, 0, 44)
	content.Size = UDim2.new(1, 0, 1, -44)
	content.BackgroundTransparency = 1
	content.Parent = frame

	return frame, content
end

local function createScrollingContent(parent)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ScrollContent"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = COLORS.scrollBar
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.Parent = scroll

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 10)
	padding.PaddingBottom = UDim.new(0, 10)
	padding.PaddingLeft = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 12)
	padding.Parent = scroll

	return scroll
end

-- ============================================================
-- WINDOW CONTENT BUILDERS
-- ============================================================

local function buildIndexContent(content)
	local BrainrotData = require(game.ReplicatedStorage.Shared.BrainrotData)
	local RarityConfig = require(game.ReplicatedStorage.Shared.RarityConfig)
	local scroll = createScrollingContent(content)

	local header = Instance.new("TextLabel")
	header.Name = "IndexHeader"
	header.Size = UDim2.new(1, 0, 0, 30)
	header.BackgroundTransparency = 1
	header.Text = "Brainrot Index"
	header.TextColor3 = COLORS.contentText
	header.TextSize = 16
	header.Font = Enum.Font.GothamBold
	header.LayoutOrder = 1
	header.Parent = scroll

	-- Sort by rarity level then alphabetically
	local sorted = {}
	for name, data in pairs(BrainrotData) do
		local rarityInfo = RarityConfig[data.rarity]
		table.insert(sorted, { name = name, data = data, level = rarityInfo and rarityInfo.level or 0 })
	end
	table.sort(sorted, function(a, b)
		if a.level == b.level then return a.name < b.name end
		return a.level < b.level
	end)

	for i, entry in ipairs(sorted) do
		local rarityInfo = RarityConfig[entry.data.rarity]
		local color = rarityInfo and rarityInfo.color or Color3.fromRGB(150, 150, 150)

		local card = Instance.new("Frame")
		card.Name = "Index_" .. entry.name
		card.Size = UDim2.new(1, 0, 0, 40)
		card.BackgroundColor3 = COLORS.itemBackground
		card.BorderSizePixel = 0
		card.LayoutOrder = i + 1
		card.Parent = scroll

		local cardCorner = Instance.new("UICorner")
		cardCorner.CornerRadius = UDim.new(0, 6)
		cardCorner.Parent = card

		-- Color dot
		local dot = Instance.new("Frame")
		dot.Size = UDim2.new(0, 8, 0, 8)
		dot.Position = UDim2.new(0, 10, 0.5, -4)
		dot.BackgroundColor3 = color
		dot.Parent = card
		local dotCorner = Instance.new("UICorner")
		dotCorner.CornerRadius = UDim.new(1, 0)
		dotCorner.Parent = dot

		local nameLabel = Instance.new("TextLabel")
		nameLabel.Position = UDim2.new(0, 24, 0, 0)
		nameLabel.Size = UDim2.new(0.55, -24, 1, 0)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Text = entry.name
		nameLabel.TextColor3 = color
		nameLabel.TextSize = 13
		nameLabel.Font = Enum.Font.GothamBold
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.Parent = card

		local infoLabel = Instance.new("TextLabel")
		infoLabel.Position = UDim2.new(0.55, 0, 0, 0)
		infoLabel.Size = UDim2.new(0.45, -8, 1, 0)
		infoLabel.BackgroundTransparency = 1
		infoLabel.Text = "[" .. entry.data.rarity .. "] $" .. entry.data.incomePerSec .. "/s"
		infoLabel.TextColor3 = Color3.fromRGB(170, 170, 180)
		infoLabel.TextSize = 12
		infoLabel.Font = Enum.Font.Gotham
		infoLabel.TextXAlignment = Enum.TextXAlignment.Right
		infoLabel.Parent = card
	end
end

local function buildGearsContent(content)
	local ShopData = require(game.ReplicatedStorage.Shared.ShopData)
	local Util = require(game.ReplicatedStorage.Shared.Util)
	local Remotes = game.ReplicatedStorage.Remotes
	local scroll = createScrollingContent(content)

	for _, gear in ipairs(ShopData.gears) do
		local card = Instance.new("Frame")
		card.Name = "Gear_" .. gear.id
		card.Size = UDim2.new(1, 0, 0, 55)
		card.BackgroundColor3 = COLORS.itemBackground
		card.BorderSizePixel = 0
		card.LayoutOrder = gear.order
		card.Parent = scroll

		local cardCorner = Instance.new("UICorner")
		cardCorner.CornerRadius = UDim.new(0, 6)
		cardCorner.Parent = card

		local nameLabel = Instance.new("TextLabel")
		nameLabel.Position = UDim2.new(0, 12, 0, 4)
		nameLabel.Size = UDim2.new(0.6, -12, 0, 20)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Text = gear.name
		nameLabel.TextColor3 = gear.disabled and Color3.fromRGB(100, 100, 100) or COLORS.contentText
		nameLabel.TextSize = 14
		nameLabel.Font = Enum.Font.GothamBold
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.Parent = card

		local descLabel = Instance.new("TextLabel")
		descLabel.Position = UDim2.new(0, 12, 0, 24)
		descLabel.Size = UDim2.new(0.6, -12, 0, 22)
		descLabel.BackgroundTransparency = 1
		descLabel.Text = gear.description
		descLabel.TextColor3 = Color3.fromRGB(150, 150, 150)
		descLabel.TextSize = 11
		descLabel.Font = Enum.Font.Gotham
		descLabel.TextXAlignment = Enum.TextXAlignment.Left
		descLabel.TextWrapped = true
		descLabel.Parent = card

		if not gear.disabled then
			local buyBtn = Instance.new("TextButton")
			buyBtn.Name = "BuyBtn"
			buyBtn.AnchorPoint = Vector2.new(1, 0.5)
			buyBtn.Position = UDim2.new(1, -8, 0.5, 0)
			buyBtn.Size = UDim2.fromOffset(80, 28)
			buyBtn.BackgroundColor3 = COLORS.accent
			buyBtn.Text = Util.formatMoney(gear.price)
			buyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
			buyBtn.TextSize = 12
			buyBtn.Font = Enum.Font.GothamBold
			buyBtn.Parent = card

			local buyCorner = Instance.new("UICorner")
			buyCorner.CornerRadius = UDim.new(0, 6)
			buyCorner.Parent = buyBtn

			buyBtn.MouseButton1Click:Connect(function()
				Remotes.BuyGear:FireServer(gear.id)
			end)
		end
	end
end

local function buildPlaytimeContent(content)
	local Util = require(game.ReplicatedStorage.Shared.Util)

	local label = Instance.new("TextLabel")
	label.Name = "PlaytimeLabel"
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0, 20)
	label.Size = UDim2.new(1, -24, 0, 30)
	label.BackgroundTransparency = 1
	label.Text = "Your Playtime: 0h 0m 0s"
	label.TextColor3 = COLORS.contentText
	label.TextSize = 16
	label.Font = Enum.Font.GothamBold
	label.Parent = content

	-- Live playtime counter
	local startTime = os.clock()
	task.spawn(function()
		while label and label.Parent do
			local elapsed = math.floor(os.clock() - startTime)
			label.Text = "Your Playtime: " .. Util.formatTime(elapsed)
			task.wait(1)
		end
	end)
end

local function buildRebirthContent(content)
	local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
	local Util = require(game.ReplicatedStorage.Shared.Util)
	local Remotes = game.ReplicatedStorage.Remotes

	-- Current level display
	local levelLabel = Instance.new("TextLabel")
	levelLabel.Name = "LevelLabel"
	levelLabel.AnchorPoint = Vector2.new(0.5, 0)
	levelLabel.Position = UDim2.new(0.5, 0, 0, 15)
	levelLabel.Size = UDim2.new(1, -24, 0, 25)
	levelLabel.BackgroundTransparency = 1
	levelLabel.Text = "Rebirth Level: 0"
	levelLabel.TextColor3 = Color3.fromRGB(80, 200, 255)
	levelLabel.TextSize = 18
	levelLabel.Font = Enum.Font.GothamBold
	levelLabel.Parent = content

	-- Boost info
	local boostLabel = Instance.new("TextLabel")
	boostLabel.Name = "BoostLabel"
	boostLabel.AnchorPoint = Vector2.new(0.5, 0)
	boostLabel.Position = UDim2.new(0.5, 0, 0, 45)
	boostLabel.Size = UDim2.new(1, -24, 0, 20)
	boostLabel.BackgroundTransparency = 1
	boostLabel.Text = "Income Boost: +0%"
	boostLabel.TextColor3 = Color3.fromRGB(150, 255, 150)
	boostLabel.TextSize = 14
	boostLabel.Font = Enum.Font.Gotham
	boostLabel.Parent = content

	-- Cost info
	local costLabel = Instance.new("TextLabel")
	costLabel.Name = "CostLabel"
	costLabel.AnchorPoint = Vector2.new(0.5, 0)
	costLabel.Position = UDim2.new(0.5, 0, 0, 75)
	costLabel.Size = UDim2.new(1, -24, 0, 20)
	costLabel.BackgroundTransparency = 1
	costLabel.Text = "Next Rebirth Cost: ..."
	costLabel.TextColor3 = Color3.fromRGB(255, 200, 80)
	costLabel.TextSize = 14
	costLabel.Font = Enum.Font.Gotham
	costLabel.Parent = content

	-- Perks info
	local perksLabel = Instance.new("TextLabel")
	perksLabel.Name = "PerksLabel"
	perksLabel.AnchorPoint = Vector2.new(0.5, 0)
	perksLabel.Position = UDim2.new(0.5, 0, 0, 105)
	perksLabel.Size = UDim2.new(1, -24, 0, 40)
	perksLabel.BackgroundTransparency = 1
	perksLabel.Text = "Rebirth resets your money but gives:\n+10% income boost, +2 base slots"
	perksLabel.TextColor3 = Color3.fromRGB(180, 180, 190)
	perksLabel.TextSize = 12
	perksLabel.Font = Enum.Font.Gotham
	perksLabel.TextWrapped = true
	perksLabel.Parent = content

	-- Rebirth button
	local rebirthBtn = Instance.new("TextButton")
	rebirthBtn.Name = "RebirthButton"
	rebirthBtn.AnchorPoint = Vector2.new(0.5, 0)
	rebirthBtn.Position = UDim2.new(0.5, 0, 0, 160)
	rebirthBtn.Size = UDim2.fromOffset(160, 40)
	rebirthBtn.BackgroundColor3 = Color3.fromRGB(80, 200, 255)
	rebirthBtn.Text = "REBIRTH"
	rebirthBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	rebirthBtn.TextSize = 18
	rebirthBtn.Font = Enum.Font.GothamBold
	rebirthBtn.Parent = content

	local btnCorner = Instance.new("UICorner")
	btnCorner.CornerRadius = UDim.new(0, 8)
	btnCorner.Parent = rebirthBtn

	rebirthBtn.MouseButton1Click:Connect(function()
		Remotes.RequestRebirth:FireServer()
	end)

	-- Fetch and update data
	task.spawn(function()
		local data = Remotes.GetPlayerData:InvokeServer()
		if data then
			local level = data.rebirthLevel or 0
			levelLabel.Text = "Rebirth Level: " .. level
			boostLabel.Text = "Income Boost: +" .. (level * GameConfig.REBIRTH_BOOST_PER_LEVEL) .. "%"
			local nextCost = Util.getRebirthCost(level + 1, GameConfig.REBIRTH_COSTS)
			costLabel.Text = "Next Rebirth Cost: " .. Util.formatMoney(nextCost)
		end
	end)
end

local function buildTradeContent(content)
	local label = Instance.new("TextLabel")
	label.Name = "TradeComingSoon"
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.new(0.5, 0, 0.5, 0)
	label.Size = UDim2.new(1, -24, 0, 40)
	label.BackgroundTransparency = 1
	label.Text = "Trading coming soon in v2!"
	label.TextColor3 = Color3.fromRGB(180, 180, 180)
	label.TextSize = 16
	label.Font = Enum.Font.GothamBold
	label.Parent = content
end

local function buildVIPContent(content)
	local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
	local MarketplaceService = game:GetService("MarketplaceService")

	local title = Instance.new("TextLabel")
	title.Name = "VIPTitle"
	title.AnchorPoint = Vector2.new(0.5, 0)
	title.Position = UDim2.new(0.5, 0, 0, 15)
	title.Size = UDim2.new(1, -24, 0, 30)
	title.BackgroundTransparency = 1
	title.Text = "V.I.P. - 299 Robux"
	title.TextColor3 = Color3.fromRGB(255, 215, 0)
	title.TextSize = 20
	title.Font = Enum.Font.GothamBold
	title.Parent = content

	local perks = Instance.new("TextLabel")
	perks.Name = "VIPPerks"
	perks.AnchorPoint = Vector2.new(0.5, 0)
	perks.Position = UDim2.new(0.5, 0, 0, 55)
	perks.Size = UDim2.new(1, -24, 0, 80)
	perks.BackgroundTransparency = 1
	perks.Text = "VIP Perks:\n- Exclusive VIP badge\n- VIP chat tag\n- Special base glow effect\n- Priority server join"
	perks.TextColor3 = Color3.fromRGB(200, 200, 210)
	perks.TextSize = 13
	perks.Font = Enum.Font.Gotham
	perks.TextWrapped = true
	perks.TextYAlignment = Enum.TextYAlignment.Top
	perks.Parent = content

	local buyBtn = Instance.new("TextButton")
	buyBtn.Name = "BuyVIP"
	buyBtn.AnchorPoint = Vector2.new(0.5, 0)
	buyBtn.Position = UDim2.new(0.5, 0, 0, 150)
	buyBtn.Size = UDim2.fromOffset(160, 40)
	buyBtn.BackgroundColor3 = Color3.fromRGB(255, 215, 0)
	buyBtn.Text = "Purchase VIP"
	buyBtn.TextColor3 = Color3.fromRGB(30, 30, 30)
	buyBtn.TextSize = 16
	buyBtn.Font = Enum.Font.GothamBold
	buyBtn.Parent = content

	local btnCorner = Instance.new("UICorner")
	btnCorner.CornerRadius = UDim.new(0, 8)
	btnCorner.Parent = buyBtn

	buyBtn.MouseButton1Click:Connect(function()
		local productId = GameConfig.DEV_PRODUCTS.VIP
		if productId and productId > 0 then
			MarketplaceService:PromptProductPurchase(player, productId)
		end
	end)
end

local function buildInviteContent(content)
	local SocialService = game:GetService("SocialService")

	local label = Instance.new("TextLabel")
	label.Name = "InviteText"
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0, 20)
	label.Size = UDim2.new(1, -24, 0, 30)
	label.BackgroundTransparency = 1
	label.Text = "Invite your friends to play!"
	label.TextColor3 = COLORS.contentText
	label.TextSize = 16
	label.Font = Enum.Font.GothamBold
	label.Parent = content

	local inviteBtn = Instance.new("TextButton")
	inviteBtn.Name = "InviteButton"
	inviteBtn.AnchorPoint = Vector2.new(0.5, 0)
	inviteBtn.Position = UDim2.new(0.5, 0, 0, 60)
	inviteBtn.Size = UDim2.fromOffset(160, 40)
	inviteBtn.BackgroundColor3 = COLORS.accent
	inviteBtn.BorderSizePixel = 0
	inviteBtn.Text = "Send Invite"
	inviteBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	inviteBtn.TextSize = 16
	inviteBtn.Font = Enum.Font.GothamBold
	inviteBtn.Parent = content

	local inviteBtnCorner = Instance.new("UICorner")
	inviteBtnCorner.CornerRadius = UDim.new(0, 8)
	inviteBtnCorner.Parent = inviteBtn

	inviteBtn.MouseButton1Click:Connect(function()
		local ok, err = pcall(function()
			SocialService:PromptGameInvite(player)
		end)
		if not ok then
			warn("[MainMenu] Invite failed: " .. tostring(err))
		end
	end)
end

local CONTENT_BUILDERS = {
	Index    = buildIndexContent,
	Gears    = buildGearsContent,
	Playtime = buildPlaytimeContent,
	Rebirth  = buildRebirthContent,
	Trade    = buildTradeContent,
	VIP      = buildVIPContent,
	Invite   = buildInviteContent,
}

-- ============================================================
-- MAIN MENU CREATION
-- ============================================================

function MainMenu.create()
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "MainMenuGui"
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	-- Container for the grid (left side, vertically centered)
	local columns = 2
	local totalW = columns * BUTTON_SIZE + (columns - 1) * GRID_PADDING
	local rows = math.ceil(#MENU_BUTTONS / columns)
	local totalH = rows * BUTTON_SIZE + (rows - 1) * GRID_PADDING

	local menuFrame = Instance.new("Frame")
	menuFrame.Name = "MainMenu"
	menuFrame.AnchorPoint = Vector2.new(0, 0.5)
	menuFrame.Position = UDim2.new(0, 12, 0.5, 0)
	menuFrame.Size = UDim2.fromOffset(totalW, totalH)
	menuFrame.BackgroundTransparency = 1
	menuFrame.Parent = screenGui

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.fromOffset(BUTTON_SIZE, BUTTON_SIZE)
	gridLayout.CellPadding = UDim2.fromOffset(GRID_PADDING, GRID_PADDING)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.FillDirection = Enum.FillDirection.Horizontal
	gridLayout.Parent = menuFrame

	-- Track all windows so we can close others when opening one
	local windows = {}

	-- Create windows for non-Shop buttons
	for _, info in ipairs(MENU_BUTTONS) do
		if info.name ~= "Shop" then
			local builder = CONTENT_BUILDERS[info.name]
			if builder then
				local window, content = createWindow(screenGui, info.name)
				builder(content)
				windows[info.name] = window
			end
		end
	end

	-- Create grid buttons
	local buttons = {}
	for _, info in ipairs(MENU_BUTTONS) do
		local btn = Instance.new("TextButton")
		btn.Name = "MenuButton_" .. info.name
		btn.Size = UDim2.fromOffset(BUTTON_SIZE, BUTTON_SIZE)
		btn.BackgroundTransparency = 1
		btn.BorderSizePixel = 0
		btn.Text = ""
		btn.LayoutOrder = info.order
		btn.Parent = menuFrame

		local btnCorner = Instance.new("UICorner")
		btnCorner.CornerRadius = UDim.new(0, 8)
		btnCorner.Parent = btn

		local btnStroke = Instance.new("UIStroke")
		btnStroke.Color = COLORS.buttonBorder
		btnStroke.Thickness = 2
		btnStroke.Parent = btn

		-- Icon: image for Shop, placeholder letter for others
		if info.isImage then
			local iconW, iconH = computeIconSize(SHOP_ICON_CONFIG)
			local iconImage = Instance.new("ImageLabel")
			iconImage.Name = "Icon"
			iconImage.AnchorPoint = Vector2.new(0.5, 0)
			iconImage.Position = UDim2.new(0.5, 0, 0, 8)
			iconImage.Size = UDim2.fromOffset(iconW, iconH)
			iconImage.BackgroundTransparency = 1
			iconImage.Image = info.icon
			iconImage.ScaleType = Enum.ScaleType.Fit
			iconImage.Parent = btn
		else
			local iconLabel = Instance.new("TextLabel")
			iconLabel.Name = "Icon"
			iconLabel.AnchorPoint = Vector2.new(0.5, 0)
			iconLabel.Position = UDim2.new(0.5, 0, 0, 10)
			iconLabel.Size = UDim2.new(1, 0, 0, 44)
			iconLabel.BackgroundTransparency = 1
			iconLabel.Text = info.icon
			iconLabel.TextColor3 = COLORS.iconPlaceholder
			iconLabel.TextSize = 32
			iconLabel.Font = Enum.Font.GothamBold
			iconLabel.Parent = btn
		end

		-- Button label
		local label = Instance.new("TextLabel")
		label.Name = "Label"
		label.AnchorPoint = Vector2.new(0.5, 1)
		label.Position = UDim2.new(0.5, 0, 1, -8)
		label.Size = UDim2.new(1, 0, 0, 16)
		label.BackgroundTransparency = 1
		label.Text = info.name
		label.TextColor3 = COLORS.buttonText
		label.TextSize = 13
		label.Font = Enum.Font.GothamBold
		label.Parent = btn

		buttons[info.name] = btn
	end

	screenGui.Parent = playerGui

	return {
		screenGui = screenGui,
		menuFrame = menuFrame,
		buttons = buttons,
		windows = windows,
	}
end

-- ============================================================
-- LOGIC
-- ============================================================

function MainMenu.init(shopFrame)
	local ui = MainMenu.create()

	-- Register the existing ShopFrame so it participates in close-others logic
	if shopFrame then
		ui.windows["Shop"] = shopFrame
	end

	local function closeAllWindows()
		for _, window in pairs(ui.windows) do
			window.Visible = false
		end
	end

	-- Wire up each button to toggle its window (closing others first)
	for name, btn in pairs(ui.buttons) do
		local window = ui.windows[name]
		if window then
			btn.MouseButton1Click:Connect(function()
				local wasVisible = window.Visible
				closeAllWindows()
				window.Visible = not wasVisible
			end)
		end
	end
end

return MainMenu
