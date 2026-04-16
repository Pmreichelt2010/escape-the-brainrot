--[[
	ShopUI Module
	Creates and manages the Shop window and its item entries.
]]

local Players = game:GetService("Players")
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- ============================================================
-- CONFIGURATION
-- ============================================================

local COLORS = {
	panelBackground = Color3.fromRGB(30, 30, 30),
	titleBar = Color3.fromRGB(40, 40, 40),
	titleText = Color3.fromRGB(255, 255, 255),
	itemBackground = Color3.fromRGB(45, 45, 45),
	itemText = Color3.fromRGB(230, 230, 230),
	accent = Color3.fromRGB(0, 170, 255),
	buttonBorder = Color3.fromRGB(0, 0, 0),
	scrollBar = Color3.fromRGB(80, 80, 80),
}

-- ============================================================
-- UI CREATION
-- ============================================================

local ShopUI = {}

function ShopUI.create()
	-- ScreenGui
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "ShopGui"
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	-- --------------------------------------------------------
	-- Shop Frame (centered popup)
	-- --------------------------------------------------------
	local shopFrame = Instance.new("Frame")
	shopFrame.Name = "ShopFrame"
	shopFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	shopFrame.Position = UDim2.fromScale(0.5, 0.5)
	shopFrame.Size = UDim2.fromOffset(340, 400)
	shopFrame.BackgroundColor3 = COLORS.panelBackground
	shopFrame.BackgroundTransparency = 0.05
	shopFrame.BorderSizePixel = 0
	shopFrame.Visible = false
	shopFrame.Parent = screenGui

	local frameCorner = Instance.new("UICorner")
	frameCorner.CornerRadius = UDim.new(0, 8)
	frameCorner.Parent = shopFrame

	local frameStroke = Instance.new("UIStroke")
	frameStroke.Color = COLORS.accent
	frameStroke.Thickness = 1
	frameStroke.Transparency = 0.5
	frameStroke.Parent = shopFrame

	-- Title bar
	local titleBar = Instance.new("Frame")
	titleBar.Name = "TitleBar"
	titleBar.Size = UDim2.new(1, 0, 0, 40)
	titleBar.BackgroundColor3 = COLORS.titleBar
	titleBar.BorderSizePixel = 0
	titleBar.Parent = shopFrame

	local titleCorner = Instance.new("UICorner")
	titleCorner.CornerRadius = UDim.new(0, 8)
	titleCorner.Parent = titleBar

	-- Bottom mask to square off title bar bottom corners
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
	titleLabel.Text = "Shop"
	titleLabel.TextColor3 = COLORS.titleText
	titleLabel.TextSize = 20
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.Parent = titleBar

	-- Close button (X)
	local closeButton = Instance.new("TextButton")
	closeButton.Name = "CloseButton"
	closeButton.AnchorPoint = Vector2.new(1, 0)
	closeButton.Position = UDim2.new(1, -6, 0, 6)
	closeButton.Size = UDim2.fromOffset(28, 28)
	closeButton.BackgroundTransparency = 1
	closeButton.Text = "X"
	closeButton.TextColor3 = COLORS.titleText
	closeButton.TextSize = 16
	closeButton.Font = Enum.Font.GothamBold
	closeButton.Parent = titleBar

	-- --------------------------------------------------------
	-- Scrolling content area
	-- --------------------------------------------------------
	local shopScroll = Instance.new("ScrollingFrame")
	shopScroll.Name = "ShopScroll"
	shopScroll.Position = UDim2.new(0, 0, 0, 44)
	shopScroll.Size = UDim2.new(1, 0, 1, -44)
	shopScroll.BackgroundTransparency = 1
	shopScroll.BorderSizePixel = 0
	shopScroll.ScrollBarThickness = 4
	shopScroll.ScrollBarImageColor3 = COLORS.scrollBar
	shopScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	shopScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	shopScroll.Parent = shopFrame

	local listLayout = Instance.new("UIListLayout")
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 8)
	listLayout.Parent = shopScroll

	local scrollPadding = Instance.new("UIPadding")
	scrollPadding.PaddingTop = UDim.new(0, 8)
	scrollPadding.PaddingBottom = UDim.new(0, 8)
	scrollPadding.PaddingLeft = UDim.new(0, 10)
	scrollPadding.PaddingRight = UDim.new(0, 10)
	scrollPadding.Parent = shopScroll

	-- --------------------------------------------------------
	-- Populate Robux shop items from ShopData
	-- --------------------------------------------------------
	local ShopData = require(game.ReplicatedStorage.Shared.ShopData)
	local Remotes = game.ReplicatedStorage.Remotes

	for _, item in ipairs(ShopData.robuxItems) do
		local itemFrame = Instance.new("Frame")
		itemFrame.Name = "Item_" .. item.id
		itemFrame.Size = UDim2.new(1, 0, 0, 55)
		itemFrame.BackgroundColor3 = COLORS.itemBackground
		itemFrame.BorderSizePixel = 0
		itemFrame.LayoutOrder = item.order
		itemFrame.Parent = shopScroll

		local itemCorner = Instance.new("UICorner")
		itemCorner.CornerRadius = UDim.new(0, 6)
		itemCorner.Parent = itemFrame

		-- Robux icon
		local robuxIcon = Instance.new("TextLabel")
		robuxIcon.Name = "RobuxIcon"
		robuxIcon.Position = UDim2.new(0, 10, 0, 0)
		robuxIcon.Size = UDim2.new(0, 30, 1, 0)
		robuxIcon.BackgroundTransparency = 1
		robuxIcon.Text = "R$"
		robuxIcon.TextColor3 = COLORS.accent
		robuxIcon.TextSize = 18
		robuxIcon.Font = Enum.Font.GothamBold
		robuxIcon.Parent = itemFrame

		-- Item name + description
		local nameLabel = Instance.new("TextLabel")
		nameLabel.Name = "NameLabel"
		nameLabel.Position = UDim2.new(0, 44, 0, 4)
		nameLabel.Size = UDim2.new(1, -120, 0, 20)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Text = item.name
		nameLabel.TextColor3 = COLORS.itemText
		nameLabel.TextSize = 14
		nameLabel.Font = Enum.Font.GothamBold
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.Parent = itemFrame

		local descLabel = Instance.new("TextLabel")
		descLabel.Name = "DescLabel"
		descLabel.Position = UDim2.new(0, 44, 0, 24)
		descLabel.Size = UDim2.new(1, -120, 0, 22)
		descLabel.BackgroundTransparency = 1
		descLabel.Text = item.description
		descLabel.TextColor3 = Color3.fromRGB(160, 160, 160)
		descLabel.TextSize = 11
		descLabel.Font = Enum.Font.Gotham
		descLabel.TextXAlignment = Enum.TextXAlignment.Left
		descLabel.TextWrapped = true
		descLabel.Parent = itemFrame

		-- Buy button with price
		local buyBtn = Instance.new("TextButton")
		buyBtn.Name = "BuyBtn"
		buyBtn.AnchorPoint = Vector2.new(1, 0.5)
		buyBtn.Position = UDim2.new(1, -8, 0.5, 0)
		buyBtn.Size = UDim2.fromOffset(65, 30)
		buyBtn.BackgroundColor3 = COLORS.accent
		buyBtn.Text = item.robuxPrice .. " R$"
		buyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		buyBtn.TextSize = 13
		buyBtn.Font = Enum.Font.GothamBold
		buyBtn.Parent = itemFrame

		local buyCorner = Instance.new("UICorner")
		buyCorner.CornerRadius = UDim.new(0, 6)
		buyCorner.Parent = buyBtn

		-- Buy handler: prompt Robux purchase via MarketplaceService
		local MarketplaceService = game:GetService("MarketplaceService")
		local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)

		buyBtn.MouseButton1Click:Connect(function()
			local productId = GameConfig.DEV_PRODUCTS[item.devProductKey]
			if productId and productId > 0 then
				MarketplaceService:PromptProductPurchase(player, productId)
			else
				-- Dev products not configured yet
				warn("[ShopUI] DevProduct not configured for: " .. item.devProductKey)
			end
		end)
	end

	-- --------------------------------------------------------
	-- Parent to PlayerGui
	-- --------------------------------------------------------
	screenGui.Parent = playerGui

	return {
		screenGui = screenGui,
		shopFrame = shopFrame,
		closeButton = closeButton,
		shopScroll = shopScroll,
	}
end

-- ============================================================
-- LOGIC
-- ============================================================

function ShopUI.init()
	local ui = ShopUI.create()

	ui.closeButton.MouseButton1Click:Connect(function()
		ui.shopFrame.Visible = false
	end)

	-- Return the shop frame so the MainMenu can reference it
	return ui.shopFrame
end

return ShopUI
