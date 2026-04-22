--[[
	StealClient Module
	Client-side steal mechanic: proximity detection, hold-to-steal UI, and result handling.

	Flow:
	1. Every 0.2s scan for nearby Brainrot-tagged models within STEAL_PROXIMITY_RADIUS
	2. Show steal prompt UI when a target is in range
	3. On mouse hold: fill progress bar over STEAL_HOLD_DURATION seconds
	4. On complete: fire RequestSteal remote
	5. Listen for StealSuccess / StealFailed for feedback
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local BrainrotData = require(game.ReplicatedStorage.Shared.BrainrotData)
local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
local RarityConfig = require(game.ReplicatedStorage.Shared.RarityConfig)
local Util = require(game.ReplicatedStorage.Shared.Util)

local Remotes = game.ReplicatedStorage.Remotes
local localPlayer = Players.LocalPlayer

local StealClient = {}

-- ============================================================
-- STATE
-- ============================================================

local currentTarget = nil -- the closest Brainrot model in range
local isHolding = false -- is the player holding the steal button
local holdProgress = 0 -- 0 to 1
local stealUI = nil -- ScreenGui reference
local progressBar = nil -- Frame inside stealUI
local targetLabel = nil -- TextLabel showing brainrot info
local resultLabel = nil -- TextLabel for success/fail feedback
local scanTimer = 0
local SCAN_INTERVAL = 0.2

-- ============================================================
-- UI CREATION
-- ============================================================

local function createStealUI()
    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = "StealUI"
    screenGui.ResetOnSpawn = false
    screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    -- Container at bottom center
    local container = Instance.new("Frame")
    container.Name = "Container"
    container.Size = UDim2.new(0, 320, 0, 80)
    container.Position = UDim2.new(0.5, -160, 1, -120)
    container.BackgroundColor3 = Color3.fromRGB(20, 20, 30)
    container.BackgroundTransparency = 0.2
    container.Visible = false
    container.Parent = screenGui

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 10)
    corner.Parent = container

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(80, 80, 120)
    stroke.Thickness = 2
    stroke.Parent = container

    -- Target info label
    local infoLabel = Instance.new("TextLabel")
    infoLabel.Name = "TargetLabel"
    infoLabel.Size = UDim2.new(1, -20, 0, 30)
    infoLabel.Position = UDim2.new(0, 10, 0, 5)
    infoLabel.BackgroundTransparency = 1
    infoLabel.Text = ""
    infoLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
    infoLabel.TextScaled = true
    infoLabel.Font = Enum.Font.GothamBold
    infoLabel.TextXAlignment = Enum.TextXAlignment.Left
    infoLabel.Parent = container

    -- Progress bar background
    local barBg = Instance.new("Frame")
    barBg.Name = "BarBg"
    barBg.Size = UDim2.new(1, -20, 0, 16)
    barBg.Position = UDim2.new(0, 10, 0, 38)
    barBg.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
    barBg.Parent = container

    local barCorner = Instance.new("UICorner")
    barCorner.CornerRadius = UDim.new(0, 4)
    barCorner.Parent = barBg

    -- Progress bar fill
    local barFill = Instance.new("Frame")
    barFill.Name = "BarFill"
    barFill.Size = UDim2.new(0, 0, 1, 0)
    barFill.BackgroundColor3 = Color3.fromRGB(0, 200, 100)
    barFill.Parent = barBg

    local fillCorner = Instance.new("UICorner")
    fillCorner.CornerRadius = UDim.new(0, 4)
    fillCorner.Parent = barFill

    -- Hold instruction
    local holdLabel = Instance.new("TextLabel")
    holdLabel.Name = "HoldLabel"
    holdLabel.Size = UDim2.new(1, -20, 0, 18)
    holdLabel.Position = UDim2.new(0, 10, 0, 57)
    holdLabel.BackgroundTransparency = 1
    holdLabel.Text = "Hold Click / Tap to Steal"
    holdLabel.TextColor3 = Color3.fromRGB(180, 180, 180)
    holdLabel.TextScaled = true
    holdLabel.Font = Enum.Font.Gotham
    holdLabel.Parent = container

    -- Result feedback label (above the container)
    local result = Instance.new("TextLabel")
    result.Name = "ResultLabel"
    result.Size = UDim2.new(0, 320, 0, 30)
    result.Position = UDim2.new(0.5, -160, 1, -155)
    result.BackgroundTransparency = 1
    result.Text = ""
    result.TextColor3 = Color3.fromRGB(100, 255, 100)
    result.TextScaled = true
    result.Font = Enum.Font.GothamBold
    result.TextTransparency = 1
    result.Parent = screenGui

    screenGui.Parent = localPlayer.PlayerGui

    stealUI = container
    progressBar = barFill
    targetLabel = infoLabel
    resultLabel = result

    return screenGui
end

-- ============================================================
-- PROXIMITY SCANNING
-- ============================================================

local function getClosestBrainrot(): Model?
    local character = localPlayer.Character
    if not character then
        return nil
    end

    local hrp = character:FindFirstChild("HumanoidRootPart")
    if not hrp then
        return nil
    end

    local playerPos = hrp.Position
    local closest = nil
    local closestDist = GameConfig.STEAL_PROXIMITY_RADIUS

    for _, model in ipairs(CollectionService:GetTagged("Brainrot")) do
        if model:IsA("Model") and model.PrimaryPart then
            local dist = (model.PrimaryPart.Position - playerPos).Magnitude
            if dist < closestDist then
                closestDist = dist
                closest = model
            end
        end
    end

    return closest
end

local function updateTargetUI()
    if not stealUI then
        return
    end

    if currentTarget and currentTarget.PrimaryPart then
        local brainrotName = currentTarget.PrimaryPart:GetAttribute("BrainrotName")
        local brainrotInfo = brainrotName and BrainrotData[brainrotName]

        if brainrotInfo then
            local rarityInfo = RarityConfig[brainrotInfo.rarity]
            local costText
            if brainrotInfo.stealCostType == "InGame" then
                costText = Util.formatMoney(brainrotInfo.stealCost)
            else
                costText = brainrotInfo.stealCost .. " R$"
            end

            targetLabel.Text = brainrotName .. " [" .. brainrotInfo.rarity .. "] - " .. costText
            targetLabel.TextColor3 = rarityInfo and rarityInfo.color or Color3.fromRGB(255, 255, 255)

            -- Color the progress bar by rarity
            progressBar.BackgroundColor3 = rarityInfo and rarityInfo.color or Color3.fromRGB(0, 200, 100)
        end

        stealUI.Visible = true
    else
        stealUI.Visible = false
        holdProgress = 0
        isHolding = false
    end
end

-- ============================================================
-- RESULT FEEDBACK
-- ============================================================

local function showResult(text: string, color: Color3)
    if not resultLabel then
        return
    end

    resultLabel.Text = text
    resultLabel.TextColor3 = color
    resultLabel.TextTransparency = 0

    -- Fade out after 2 seconds
    task.delay(2, function()
        for i = 0, 10 do
            resultLabel.TextTransparency = i / 10
            task.wait(0.05)
        end
    end)
end

-- ============================================================
-- INPUT HANDLING
-- ============================================================

local function onInputBegan(input: InputObject, gameProcessed: boolean)
    if gameProcessed then
        return
    end

    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        isHolding = true
        holdProgress = 0
    end
end

local function onInputEnded(input: InputObject)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        isHolding = false
        holdProgress = 0
        if progressBar then
            progressBar.Size = UDim2.new(0, 0, 1, 0)
        end
    end
end

-- ============================================================
-- MAIN UPDATE LOOP
-- ============================================================

local function onHeartbeat(dt: number)
    -- Throttled proximity scan
    scanTimer = scanTimer + dt
    if scanTimer >= SCAN_INTERVAL then
        scanTimer = 0
        currentTarget = getClosestBrainrot()
        updateTargetUI()
    end

    -- Hold-to-steal progress
    if isHolding and currentTarget and currentTarget.PrimaryPart then
        holdProgress = holdProgress + dt / GameConfig.STEAL_HOLD_DURATION

        if progressBar then
            progressBar.Size = UDim2.new(math.clamp(holdProgress, 0, 1), 0, 1, 0)
        end

        if holdProgress >= 1 then
            -- Fire steal request
            Remotes.RequestSteal:FireServer(currentTarget)
            isHolding = false
            holdProgress = 0
            if progressBar then
                progressBar.Size = UDim2.new(0, 0, 1, 0)
            end
            currentTarget = nil
            if stealUI then
                stealUI.Visible = false
            end
        end
    elseif not isHolding and progressBar then
        -- Reset bar when not holding
        if holdProgress > 0 then
            holdProgress = 0
            progressBar.Size = UDim2.new(0, 0, 1, 0)
        end
    end
end

-- ============================================================
-- INITIALIZATION
-- ============================================================

function StealClient.init()
    createStealUI()

    -- Input listeners
    UserInputService.InputBegan:Connect(onInputBegan)
    UserInputService.InputEnded:Connect(onInputEnded)

    -- Update loop
    RunService.Heartbeat:Connect(onHeartbeat)

    -- Result listeners
    Remotes.StealSuccess.OnClientEvent:Connect(function(brainrotName: string, rarity: string)
        local rarityInfo = RarityConfig[rarity]
        local color = rarityInfo and rarityInfo.color or Color3.fromRGB(100, 255, 100)
        showResult("Stolen: " .. brainrotName .. "!", color)
    end)

    Remotes.StealFailed.OnClientEvent:Connect(function(reason: string)
        showResult(reason, Color3.fromRGB(255, 80, 80))
    end)

    Remotes.NotifySteal.OnClientEvent:Connect(function(thiefName: string, brainrotName: string)
        showResult(thiefName .. " stole " .. brainrotName .. " from you!", Color3.fromRGB(255, 200, 50))
    end)

    print("[StealClient] Initialized.")
end

return StealClient
