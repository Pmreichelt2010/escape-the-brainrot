--[[
	NotificationClient Module
	Toast notification system: slide-in from right, auto-dismiss after 3s.

	Used for:
	- Steal success/failure messages
	- Base theft alerts
	- Event start/end announcements
	- General system messages
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local localPlayer = Players.LocalPlayer

local NotificationClient = {}

-- ============================================================
-- STATE
-- ============================================================

local screenGui = nil
local notifContainer = nil
local activeNotifs = {} -- queue of notification frames
local MAX_VISIBLE = 5

-- ============================================================
-- UI CREATION
-- ============================================================

local function createNotificationUI()
    screenGui = Instance.new("ScreenGui")
    screenGui.Name = "NotificationUI"
    screenGui.ResetOnSpawn = false
    screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    -- Container on the right side
    notifContainer = Instance.new("Frame")
    notifContainer.Name = "NotifContainer"
    notifContainer.Size = UDim2.new(0, 300, 1, -20)
    notifContainer.Position = UDim2.new(1, -310, 0, 10)
    notifContainer.BackgroundTransparency = 1
    notifContainer.Parent = screenGui

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 6)
    layout.FillDirection = Enum.FillDirection.Vertical
    layout.VerticalAlignment = Enum.VerticalAlignment.Top
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Parent = notifContainer

    screenGui.Parent = localPlayer.PlayerGui
end

-- ============================================================
-- NOTIFICATION LOGIC
-- ============================================================

local nextOrder = 0

--- Show a toast notification
function NotificationClient.show(text: string, color: Color3?, duration: number?)
    if not notifContainer then
        return
    end

    local notifColor = color or Color3.fromRGB(50, 200, 100)
    local dismissTime = duration or 3

    -- Create notification frame
    local notif = Instance.new("Frame")
    notif.Name = "Notif"
    notif.Size = UDim2.new(1, 0, 0, 45)
    notif.BackgroundColor3 = Color3.fromRGB(20, 20, 35)
    notif.BackgroundTransparency = 0.1
    notif.LayoutOrder = nextOrder
    nextOrder = nextOrder + 1

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 8)
    corner.Parent = notif

    local stroke = Instance.new("UIStroke")
    stroke.Color = notifColor
    stroke.Thickness = 2
    stroke.Transparency = 0.3
    stroke.Parent = notif

    -- Color accent bar on left
    local accent = Instance.new("Frame")
    accent.Size = UDim2.new(0, 4, 1, -8)
    accent.Position = UDim2.new(0, 4, 0, 4)
    accent.BackgroundColor3 = notifColor
    accent.Parent = notif

    local accentCorner = Instance.new("UICorner")
    accentCorner.CornerRadius = UDim.new(0, 2)
    accentCorner.Parent = accent

    -- Text
    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -20, 1, -6)
    label.Position = UDim2.new(0, 14, 0, 3)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = Color3.fromRGB(230, 230, 240)
    label.TextScaled = true
    label.Font = Enum.Font.GothamBold
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.TextWrapped = true
    label.Parent = notif

    -- Slide in from right
    notif.Position = UDim2.new(1, 0, 0, 0)
    notif.Parent = notifContainer

    local slideIn = TweenService:Create(notif, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
        Position = UDim2.new(0, 0, 0, 0),
    })
    slideIn:Play()

    -- Track active
    table.insert(activeNotifs, notif)

    -- Remove oldest if too many
    while #activeNotifs > MAX_VISIBLE do
        local oldest = table.remove(activeNotifs, 1)
        if oldest and oldest.Parent then
            oldest:Destroy()
        end
    end

    -- Auto-dismiss
    task.delay(dismissTime, function()
        if notif and notif.Parent then
            local slideOut =
                TweenService:Create(notif, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
                    BackgroundTransparency = 1,
                })
            -- Also fade text
            local labelRef = notif:FindFirstChild("TextLabel") or label
            if labelRef then
                TweenService:Create(labelRef, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
            end
            slideOut:Play()
            slideOut.Completed:Wait()

            if notif.Parent then
                notif:Destroy()
            end

            -- Remove from active list
            for i, n in ipairs(activeNotifs) do
                if n == notif then
                    table.remove(activeNotifs, i)
                    break
                end
            end
        end
    end)
end

-- ============================================================
-- INITIALIZATION
-- ============================================================

function NotificationClient.init()
    createNotificationUI()

    local Remotes = game.ReplicatedStorage.Remotes

    -- Steal notifications
    Remotes.StealSuccess.OnClientEvent:Connect(function(brainrotName: string, rarity: string)
        local RarityConfig = require(game.ReplicatedStorage.Shared.RarityConfig)
        local rarityInfo = RarityConfig[rarity]
        local color = rarityInfo and rarityInfo.color or Color3.fromRGB(100, 255, 100)
        NotificationClient.show("Stolen: " .. brainrotName .. " [" .. rarity .. "]!", color)
    end)

    Remotes.StealFailed.OnClientEvent:Connect(function(reason: string)
        NotificationClient.show(reason, Color3.fromRGB(255, 80, 80))
    end)

    Remotes.NotifySteal.OnClientEvent:Connect(function(thiefName: string, brainrotName: string)
        NotificationClient.show(
            thiefName .. " stole " .. brainrotName .. " from your base!",
            Color3.fromRGB(255, 200, 50),
            5
        )
    end)

    -- Starter-pack claim notification ("+$500 received!" bottom-right).
    Remotes.StarterClaimed.OnClientEvent:Connect(function(packId: string, success: boolean, payload: any)
        if not success then
            local reason = (type(payload) == "string") and payload or "Claim failed."
            NotificationClient.show(reason, Color3.fromRGB(255, 80, 80))
            return
        end
        local reward = tonumber(payload) or 0
        local label = (packId == "free") and "Welcome Pack claimed" or "Pack purchased"
        NotificationClient.show(label .. ": +$" .. reward .. "!", Color3.fromRGB(80, 220, 120), 4)
    end)

    -- Event notifications
    Remotes.EventStarted.OnClientEvent:Connect(function(eventName: string, announcement: string)
        NotificationClient.show(announcement or ("EVENT: " .. eventName), Color3.fromRGB(255, 215, 0), 6)
    end)

    Remotes.EventEnded.OnClientEvent:Connect(function(eventName: string)
        NotificationClient.show("Event ended: " .. eventName, Color3.fromRGB(180, 180, 180), 4)
    end)

    print("[NotificationClient] Initialized.")
end

return NotificationClient
