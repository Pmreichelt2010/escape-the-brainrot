--[[
	EventClient Module
	Displays event banners and countdown timers when server events are active.

	Shows a top-center banner with the event name, announcement, and countdown.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local EventData = require(game.ReplicatedStorage.Shared.EventData)
local Util = require(game.ReplicatedStorage.Shared.Util)

local Remotes = game.ReplicatedStorage.Remotes
local localPlayer = Players.LocalPlayer

local EventClient = {}

-- ============================================================
-- STATE
-- ============================================================

local screenGui = nil
local bannerFrame = nil
local eventLabel = nil
local countdownLabel = nil
local countdownThread = nil

-- ============================================================
-- UI CREATION
-- ============================================================

local function createEventUI()
    screenGui = Instance.new("ScreenGui")
    screenGui.Name = "EventUI"
    screenGui.ResetOnSpawn = false
    screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    -- Banner at top-center
    bannerFrame = Instance.new("Frame")
    bannerFrame.Name = "EventBanner"
    bannerFrame.Size = UDim2.new(0, 400, 0, 60)
    bannerFrame.Position = UDim2.new(0.5, -200, 0, -70) -- starts hidden above screen
    bannerFrame.BackgroundColor3 = Color3.fromRGB(20, 20, 35)
    bannerFrame.BackgroundTransparency = 0.15
    bannerFrame.Visible = false
    bannerFrame.Parent = screenGui

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 10)
    corner.Parent = bannerFrame

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(255, 215, 0)
    stroke.Thickness = 2
    stroke.Parent = bannerFrame

    -- Event name/announcement
    eventLabel = Instance.new("TextLabel")
    eventLabel.Name = "EventLabel"
    eventLabel.Size = UDim2.new(1, -20, 0, 30)
    eventLabel.Position = UDim2.new(0, 10, 0, 5)
    eventLabel.BackgroundTransparency = 1
    eventLabel.Text = ""
    eventLabel.TextColor3 = Color3.fromRGB(255, 215, 0)
    eventLabel.TextScaled = true
    eventLabel.Font = Enum.Font.GothamBold
    eventLabel.Parent = bannerFrame

    -- Countdown timer
    countdownLabel = Instance.new("TextLabel")
    countdownLabel.Name = "CountdownLabel"
    countdownLabel.Size = UDim2.new(1, -20, 0, 20)
    countdownLabel.Position = UDim2.new(0, 10, 0, 35)
    countdownLabel.BackgroundTransparency = 1
    countdownLabel.Text = ""
    countdownLabel.TextColor3 = Color3.fromRGB(200, 200, 210)
    countdownLabel.TextScaled = true
    countdownLabel.Font = Enum.Font.Gotham
    countdownLabel.Parent = bannerFrame

    screenGui.Parent = localPlayer.PlayerGui
end

-- ============================================================
-- BANNER LOGIC
-- ============================================================

local function showBanner(eventName: string, announcement: string, duration: number?)
    if not bannerFrame then
        return
    end

    eventLabel.Text = announcement or eventName
    bannerFrame.Visible = true

    -- Slide in from top
    bannerFrame.Position = UDim2.new(0.5, -200, 0, -70)
    local slideIn =
        TweenService:Create(bannerFrame, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            Position = UDim2.new(0.5, -200, 0, 10),
        })
    slideIn:Play()

    -- Start countdown if duration provided
    if duration and duration > 0 then
        -- Cancel any existing countdown
        if countdownThread then
            task.cancel(countdownThread)
        end

        local endTime = tick() + duration
        countdownThread = task.spawn(function()
            while tick() < endTime do
                local remaining = math.max(0, endTime - tick())
                countdownLabel.Text = "Time remaining: " .. Util.formatCountdown(remaining)
                task.wait(0.5)
            end
            countdownLabel.Text = "Event ending..."
        end)
    end
end

local function hideBanner()
    if not bannerFrame then
        return
    end

    -- Cancel countdown
    if countdownThread then
        task.cancel(countdownThread)
        countdownThread = nil
    end

    -- Slide out
    local slideOut =
        TweenService:Create(bannerFrame, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
            Position = UDim2.new(0.5, -200, 0, -70),
        })
    slideOut:Play()
    slideOut.Completed:Wait()
    bannerFrame.Visible = false
end

-- ============================================================
-- INITIALIZATION
-- ============================================================

function EventClient.init()
    createEventUI()

    Remotes.EventStarted.OnClientEvent:Connect(function(eventName: string, announcement: string)
        -- Try to find the event's duration from EventData
        local duration = nil
        for _, eventInfo in pairs(EventData) do
            if eventInfo.name == eventName then
                duration = eventInfo.duration
                break
            end
        end

        showBanner(eventName, announcement, duration)
    end)

    Remotes.EventEnded.OnClientEvent:Connect(function(_eventName: string)
        hideBanner()
    end)

    print("[EventClient] Initialized.")
end

return EventClient
