--[[
	HUDClient Module
	Persistent on-screen HUD showing money, rebirth boost, and income per second.

	Layout (bottom-left corner):
	- Money display: "$1,250,000" in green with animated count-up
	- Rebirth boost: "Rebirth Boost: +10%" in cyan
	- Income rate: "$50/sec" in light green
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
local Util = require(game.ReplicatedStorage.Shared.Util)

local Remotes = game.ReplicatedStorage.Remotes
local localPlayer = Players.LocalPlayer

local HUDClient = {}

-- ============================================================
-- STATE
-- ============================================================

local displayedMoney = 0
local actualMoney = 0
local moneyLabel = nil
local boostLabel = nil
local incomeLabel = nil

-- ============================================================
-- UI CREATION
-- ============================================================

local function createHUD()
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "HUD"
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	-- Container at bottom-left
	local container = Instance.new("Frame")
	container.Name = "MoneyContainer"
	container.Size = UDim2.new(0, 260, 0, 80)
	container.Position = UDim2.new(0, 15, 1, -100)
	container.BackgroundColor3 = Color3.fromRGB(15, 15, 25)
	container.BackgroundTransparency = 0.3
	container.Parent = screenGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = container

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(50, 200, 50)
	stroke.Thickness = 2
	stroke.Transparency = 0.5
	stroke.Parent = container

	-- Money label
	moneyLabel = Instance.new("TextLabel")
	moneyLabel.Name = "MoneyLabel"
	moneyLabel.Size = UDim2.new(1, -15, 0, 30)
	moneyLabel.Position = UDim2.new(0, 10, 0, 5)
	moneyLabel.BackgroundTransparency = 1
	moneyLabel.Text = "$0"
	moneyLabel.TextColor3 = Color3.fromRGB(50, 255, 50)
	moneyLabel.TextScaled = true
	moneyLabel.Font = Enum.Font.GothamBold
	moneyLabel.TextXAlignment = Enum.TextXAlignment.Left
	moneyLabel.Parent = container

	-- Rebirth boost label
	boostLabel = Instance.new("TextLabel")
	boostLabel.Name = "BoostLabel"
	boostLabel.Size = UDim2.new(1, -15, 0, 18)
	boostLabel.Position = UDim2.new(0, 10, 0, 35)
	boostLabel.BackgroundTransparency = 1
	boostLabel.Text = ""
	boostLabel.TextColor3 = Color3.fromRGB(80, 200, 255)
	boostLabel.TextScaled = true
	boostLabel.Font = Enum.Font.Gotham
	boostLabel.TextXAlignment = Enum.TextXAlignment.Left
	boostLabel.Parent = container

	-- Income per second label
	incomeLabel = Instance.new("TextLabel")
	incomeLabel.Name = "IncomeLabel"
	incomeLabel.Size = UDim2.new(1, -15, 0, 18)
	incomeLabel.Position = UDim2.new(0, 10, 0, 55)
	incomeLabel.BackgroundTransparency = 1
	incomeLabel.Text = "$0/sec"
	incomeLabel.TextColor3 = Color3.fromRGB(150, 255, 150)
	incomeLabel.TextScaled = true
	incomeLabel.Font = Enum.Font.Gotham
	incomeLabel.TextXAlignment = Enum.TextXAlignment.Left
	incomeLabel.Parent = container

	screenGui.Parent = localPlayer.PlayerGui
	return screenGui
end

-- ============================================================
-- ANIMATED MONEY COUNTER
-- ============================================================

local function animateMoneyTo(target: number)
	actualMoney = target

	-- Animate from displayed to actual over ~0.5s
	local startMoney = displayedMoney
	local diff = target - startMoney
	if diff == 0 then return end

	local steps = 15
	local stepTime = 0.5 / steps

	task.spawn(function()
		for i = 1, steps do
			local t = i / steps
			-- Ease out
			local eased = 1 - (1 - t) * (1 - t)
			displayedMoney = math.floor(startMoney + diff * eased)
			if moneyLabel then
				moneyLabel.Text = Util.formatMoney(displayedMoney)
			end
			task.wait(stepTime)
		end
		-- Ensure final value is exact
		displayedMoney = target
		if moneyLabel then
			moneyLabel.Text = Util.formatMoney(target)
		end
	end)
end

-- ============================================================
-- DATA UPDATES
-- ============================================================

local function updateFromPlayerData(data)
	if not data then return end

	animateMoneyTo(data.money or 0)

	local rebirthLevel = data.rebirthLevel or 0
	if rebirthLevel > 0 then
		local boostPercent = rebirthLevel * GameConfig.REBIRTH_BOOST_PER_LEVEL
		boostLabel.Text = "Rebirth Boost: +" .. boostPercent .. "%"
	else
		boostLabel.Text = ""
	end

	local incomePerSec = data.incomePerSec or 0
	if incomePerSec > 0 then
		incomeLabel.Text = Util.formatMoney(incomePerSec) .. "/sec"
	else
		incomeLabel.Text = "Place brainrots to earn!"
	end
end

-- ============================================================
-- INITIALIZATION
-- ============================================================

function HUDClient.init()
	createHUD()

	-- Fetch initial data
	task.spawn(function()
		local data = Remotes.GetPlayerData:InvokeServer()
		updateFromPlayerData(data)
	end)

	-- Listen for money updates from server
	Remotes.UpdateMoney.OnClientEvent:Connect(function(newMoney: number)
		animateMoneyTo(newMoney)
	end)

	print("[HUDClient] Initialized.")
end

return HUDClient
