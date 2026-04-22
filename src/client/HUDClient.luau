--[[
	HUDClient Module
	Persistent on-screen HUD (bottom-left) showing live money and income/sec.

	Per spec:
	- Money: total money label (live)
	- Income: money per second (live, updates immediately when slots change)
	- Smooth update uses deltaTime: displayedMoney grows by income*dt each
	  frame between server snapshots, so the counter moves continuously and
	  doesn't wait for the next network tick.
	- When the server sends an authoritative UpdateMoney, we snap to it.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
local Util = require(game.ReplicatedStorage.Shared.Util)

local Remotes = game.ReplicatedStorage.Remotes
local localPlayer = Players.LocalPlayer

local HUDClient = {}

local displayedMoney = 0 -- float, shown on screen (continuously grows)
local authoritativeMoney = 0 -- last value received from server
local incomePerSec = 0

local moneyLabel: TextLabel? = nil
local boostLabel: TextLabel? = nil
local incomeLabel: TextLabel? = nil

-- ============================================================
-- UI CREATION
-- ============================================================

local function createHUD()
    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = "HUD"
    screenGui.ResetOnSpawn = false
    screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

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
-- INCOME + DISPLAY
-- ============================================================

local function setIncome(value: number)
    incomePerSec = value
    if incomeLabel then
        if value > 0 then
            incomeLabel.Text = Util.formatMoney(value) .. "/sec"
        else
            incomeLabel.Text = "Place brainrots to earn!"
        end
    end
end

local function applyPlayerData(data)
    if not data then
        return
    end

    authoritativeMoney = data.money or 0
    displayedMoney = authoritativeMoney

    local rebirthLevel = data.rebirthLevel or 0
    if rebirthLevel > 0 and boostLabel then
        local boostPercent = rebirthLevel * GameConfig.REBIRTH_BOOST_PER_LEVEL
        boostLabel.Text = "Rebirth Boost: +" .. boostPercent .. "%"
    elseif boostLabel then
        boostLabel.Text = ""
    end

    setIncome(data.incomePerSec or 0)
end

-- ============================================================
-- INITIALIZATION
-- ============================================================

function HUDClient.init()
    createHUD()

    task.spawn(function()
        local data = Remotes.GetPlayerData:InvokeServer()
        applyPlayerData(data)
    end)

    -- Authoritative money snapshots from the server
    Remotes.UpdateMoney.OnClientEvent:Connect(function(newMoney: number)
        authoritativeMoney = newMoney
        -- Only snap backwards (e.g., on spend). Forward drift from passive
        -- income is already being shown locally via deltaTime; snapping
        -- forward would cause visible jumps.
        if newMoney < displayedMoney then
            displayedMoney = newMoney
        elseif newMoney > displayedMoney + 1 then
            -- Catch up if the client has fallen behind (e.g., after lag)
            displayedMoney = newMoney
        end
    end)

    Remotes.UpdateIncome.OnClientEvent:Connect(function(newIncome: number)
        setIncome(newIncome)
    end)

    -- Smooth live display using deltaTime
    RunService.Heartbeat:Connect(function(dt: number)
        if incomePerSec > 0 then
            displayedMoney = displayedMoney + incomePerSec * dt
            -- Safety: don't drift too far past the authoritative value
            local upperBound = authoritativeMoney + incomePerSec * 2
            if displayedMoney > upperBound then
                displayedMoney = upperBound
            end
        end
        if moneyLabel then
            moneyLabel.Text = Util.formatMoney(displayedMoney)
        end
    end)

    print("[HUDClient] Initialized.")
end

return HUDClient
