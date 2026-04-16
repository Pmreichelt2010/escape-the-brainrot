--[[
	InventoryClient Module
	Inventory window showing all collected brainrots with Place and Sell actions.

	Features:
	- Grid view of inventory items with rarity-colored borders
	- "Place" button: select a free slot in your base
	- "Sell" button: sell for 50% of steal cost
	- Updates in real-time via UpdateInventory remote
]]

local Players = game:GetService("Players")

local BrainrotData = require(game.ReplicatedStorage.Shared.BrainrotData)
local RarityConfig = require(game.ReplicatedStorage.Shared.RarityConfig)
local Util = require(game.ReplicatedStorage.Shared.Util)
local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)

local Remotes = game.ReplicatedStorage.Remotes
local localPlayer = Players.LocalPlayer

local InventoryClient = {}

-- ============================================================
-- STATE
-- ============================================================

local inventoryData = {}
local inventoryFrame = nil
local itemsContainer = nil
local screenGui = nil
local isVisible = false

-- ============================================================
-- UI CREATION
-- ============================================================

local COLORS = {
	bg = Color3.fromRGB(20, 20, 35),
	cardBg = Color3.fromRGB(30, 30, 50),
	text = Color3.fromRGB(220, 220, 230),
	accent = Color3.fromRGB(0, 200, 150),
	sell = Color3.fromRGB(255, 80, 80),
	place = Color3.fromRGB(80, 200, 80),
}

local function createInventoryUI()
	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "InventoryUI"
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	-- Main frame (centered)
	inventoryFrame = Instance.new("Frame")
	inventoryFrame.Name = "InventoryFrame"
	inventoryFrame.Size = UDim2.new(0, 450, 0, 400)
	inventoryFrame.Position = UDim2.new(0.5, -225, 0.5, -200)
	inventoryFrame.BackgroundColor3 = COLORS.bg
	inventoryFrame.Visible = false
	inventoryFrame.Parent = screenGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = inventoryFrame

	local stroke = Instance.new("UIStroke")
	stroke.Color = COLORS.accent
	stroke.Thickness = 2
	stroke.Parent = inventoryFrame

	-- Title bar
	local titleBar = Instance.new("Frame")
	titleBar.Name = "TitleBar"
	titleBar.Size = UDim2.new(1, 0, 0, 40)
	titleBar.BackgroundColor3 = Color3.fromRGB(15, 15, 25)
	titleBar.Parent = inventoryFrame

	local titleCorner = Instance.new("UICorner")
	titleCorner.CornerRadius = UDim.new(0, 12)
	titleCorner.Parent = titleBar

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -50, 1, 0)
	title.Position = UDim2.new(0, 15, 0, 0)
	title.BackgroundTransparency = 1
	title.Text = "Inventory"
	title.TextColor3 = COLORS.accent
	title.TextScaled = true
	title.Font = Enum.Font.GothamBold
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = titleBar

	-- Close button
	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseBtn"
	closeBtn.Size = UDim2.new(0, 30, 0, 30)
	closeBtn.Position = UDim2.new(1, -35, 0, 5)
	closeBtn.BackgroundColor3 = Color3.fromRGB(200, 50, 50)
	closeBtn.Text = "X"
	closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	closeBtn.TextScaled = true
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.Parent = titleBar

	local closeBtnCorner = Instance.new("UICorner")
	closeBtnCorner.CornerRadius = UDim.new(0, 6)
	closeBtnCorner.Parent = closeBtn

	closeBtn.MouseButton1Click:Connect(function()
		InventoryClient.hide()
	end)

	-- Scrolling items container
	local scrollFrame = Instance.new("ScrollingFrame")
	scrollFrame.Name = "ItemsScroll"
	scrollFrame.Size = UDim2.new(1, -20, 1, -50)
	scrollFrame.Position = UDim2.new(0, 10, 0, 45)
	scrollFrame.BackgroundTransparency = 1
	scrollFrame.ScrollBarThickness = 6
	scrollFrame.ScrollBarImageColor3 = COLORS.accent
	scrollFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
	scrollFrame.Parent = inventoryFrame

	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, 6)
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.Parent = scrollFrame

	-- Auto-resize canvas
	listLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		scrollFrame.CanvasSize = UDim2.new(0, 0, 0, listLayout.AbsoluteContentSize.Y + 10)
	end)

	itemsContainer = scrollFrame
	screenGui.Parent = localPlayer.PlayerGui
end

-- ============================================================
-- ITEM RENDERING
-- ============================================================

local function clearItems()
	for _, child in ipairs(itemsContainer:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
end

local function renderItems()
	clearItems()

	if #inventoryData == 0 then
		local emptyLabel = Instance.new("TextLabel")
		emptyLabel.Name = "EmptyLabel"
		emptyLabel.Size = UDim2.new(1, 0, 0, 40)
		emptyLabel.BackgroundTransparency = 1
		emptyLabel.Text = "No brainrots yet. Go steal some!"
		emptyLabel.TextColor3 = Color3.fromRGB(120, 120, 120)
		emptyLabel.TextScaled = true
		emptyLabel.Font = Enum.Font.Gotham

		-- Wrap in a frame for UIListLayout compatibility
		local wrapper = Instance.new("Frame")
		wrapper.Size = UDim2.new(1, 0, 0, 40)
		wrapper.BackgroundTransparency = 1
		emptyLabel.Parent = wrapper
		wrapper.Parent = itemsContainer
		return
	end

	for index, item in ipairs(inventoryData) do
		local brainrotInfo = BrainrotData[item.brainrotName]
		local rarityInfo = brainrotInfo and RarityConfig[brainrotInfo.rarity]
		local rarityColor = rarityInfo and rarityInfo.color or Color3.fromRGB(150, 150, 150)

		local card = Instance.new("Frame")
		card.Name = "Item_" .. index
		card.Size = UDim2.new(1, 0, 0, 55)
		card.BackgroundColor3 = COLORS.cardBg

		local cardCorner = Instance.new("UICorner")
		cardCorner.CornerRadius = UDim.new(0, 8)
		cardCorner.Parent = card

		local cardStroke = Instance.new("UIStroke")
		cardStroke.Color = rarityColor
		cardStroke.Thickness = 2
		cardStroke.Transparency = 0.3
		cardStroke.Parent = card

		-- Rarity color indicator
		local indicator = Instance.new("Frame")
		indicator.Size = UDim2.new(0, 4, 1, -8)
		indicator.Position = UDim2.new(0, 4, 0, 4)
		indicator.BackgroundColor3 = rarityColor
		indicator.Parent = card

		local indicatorCorner = Instance.new("UICorner")
		indicatorCorner.CornerRadius = UDim.new(0, 2)
		indicatorCorner.Parent = indicator

		-- Name + rarity
		local nameLabel = Instance.new("TextLabel")
		nameLabel.Size = UDim2.new(0.5, -20, 0, 22)
		nameLabel.Position = UDim2.new(0, 14, 0, 4)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Text = item.brainrotName
		nameLabel.TextColor3 = rarityColor
		nameLabel.TextScaled = true
		nameLabel.Font = Enum.Font.GothamBold
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.Parent = card

		-- Rarity + income
		local infoText = "[" .. (item.rarity or "?") .. "]"
		if brainrotInfo then
			infoText = infoText .. " " .. Util.formatMoney(brainrotInfo.incomePerSec) .. "/s"
		end

		local infoLabel = Instance.new("TextLabel")
		infoLabel.Size = UDim2.new(0.5, -20, 0, 18)
		infoLabel.Position = UDim2.new(0, 14, 0, 28)
		infoLabel.BackgroundTransparency = 1
		infoLabel.Text = infoText
		infoLabel.TextColor3 = Color3.fromRGB(160, 160, 170)
		infoLabel.TextScaled = true
		infoLabel.Font = Enum.Font.Gotham
		infoLabel.TextXAlignment = Enum.TextXAlignment.Left
		infoLabel.Parent = card

		-- Place button
		local placeBtn = Instance.new("TextButton")
		placeBtn.Name = "PlaceBtn"
		placeBtn.Size = UDim2.new(0, 60, 0, 30)
		placeBtn.Position = UDim2.new(1, -135, 0.5, -15)
		placeBtn.BackgroundColor3 = COLORS.place
		placeBtn.Text = "Place"
		placeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		placeBtn.TextScaled = true
		placeBtn.Font = Enum.Font.GothamBold
		placeBtn.Parent = card

		local placeBtnCorner = Instance.new("UICorner")
		placeBtnCorner.CornerRadius = UDim.new(0, 6)
		placeBtnCorner.Parent = placeBtn

		placeBtn.MouseButton1Click:Connect(function()
			Remotes.PlaceBrainrot:FireServer(index)
		end)

		-- Sell button
		local sellBtn = Instance.new("TextButton")
		sellBtn.Name = "SellBtn"
		sellBtn.Size = UDim2.new(0, 60, 0, 30)
		sellBtn.Position = UDim2.new(1, -68, 0.5, -15)
		sellBtn.BackgroundColor3 = COLORS.sell
		sellBtn.Text = "Sell"
		sellBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		sellBtn.TextScaled = true
		sellBtn.Font = Enum.Font.GothamBold
		sellBtn.Parent = card

		local sellBtnCorner = Instance.new("UICorner")
		sellBtnCorner.CornerRadius = UDim.new(0, 6)
		sellBtnCorner.Parent = sellBtn

		sellBtn.MouseButton1Click:Connect(function()
			Remotes.SellBrainrot:FireServer(index)
		end)

		card.Parent = itemsContainer
	end
end

-- ============================================================
-- PUBLIC API
-- ============================================================

function InventoryClient.show()
	if inventoryFrame then
		inventoryFrame.Visible = true
		isVisible = true

		-- Refresh from server
		task.spawn(function()
			local data = Remotes.GetInventory:InvokeServer()
			if data then
				inventoryData = data
				renderItems()
			end
		end)
	end
end

function InventoryClient.hide()
	if inventoryFrame then
		inventoryFrame.Visible = false
		isVisible = false
	end
end

function InventoryClient.toggle()
	if isVisible then
		InventoryClient.hide()
	else
		InventoryClient.show()
	end
end

function InventoryClient.isVisible(): boolean
	return isVisible
end

-- ============================================================
-- INITIALIZATION
-- ============================================================

function InventoryClient.init()
	createInventoryUI()

	-- Listen for inventory updates from server
	Remotes.UpdateInventory.OnClientEvent:Connect(function(newInventory)
		inventoryData = newInventory or {}
		if isVisible then
			renderItems()
		end
	end)

	-- Listen for successful brainrot placement
	Remotes.BrainrotPlaced.OnClientEvent:Connect(function()
		-- Refresh inventory
		task.spawn(function()
			local data = Remotes.GetInventory:InvokeServer()
			if data then
				inventoryData = data
				if isVisible then
					renderItems()
				end
			end
		end)
	end)

	print("[InventoryClient] Initialized.")
end

return InventoryClient
