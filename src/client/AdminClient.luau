--[[
	AdminClient Module
	Admin-only console UI: toggled with F2, shows quick-action buttons
	(top), a scrolling log (middle), and a command input line (bottom).

	Hard guarantee: the panel and toggle button are NOT created for non-
	admin clients — the early return in init() skips all instance creation.
	(Even so, the server is the final authority; see AdminManager.)
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local AdminConfig = require(game.ReplicatedStorage.Shared.AdminConfig)

local Remotes = game.ReplicatedStorage.Remotes
local localPlayer = Players.LocalPlayer

local AdminClient = {}

-- ============================================================
-- VISUAL CONSTANTS
-- ============================================================

local COLORS = {
    bg = Color3.fromRGB(14, 14, 20),
    title = Color3.fromRGB(28, 10, 10),
    accent = Color3.fromRGB(255, 90, 90),
    text = Color3.fromRGB(230, 230, 235),
    muted = Color3.fromRGB(150, 150, 160),
    input = Color3.fromRGB(26, 26, 36),
    logBg = Color3.fromRGB(10, 10, 16),
    success = Color3.fromRGB(110, 220, 120),
    error = Color3.fromRGB(255, 100, 100),
    info = Color3.fromRGB(230, 230, 235),
    echo = Color3.fromRGB(180, 200, 255),
    quickBtn = Color3.fromRGB(40, 40, 55),
}

local MAX_LOG_LINES = 120

-- ============================================================
-- STATE
-- ============================================================

local screenGui: ScreenGui? = nil
local panel: Frame? = nil
local toggleBtn: TextButton? = nil
local logScroll: ScrollingFrame? = nil
local logLayout: UIListLayout? = nil
local inputBox: TextBox? = nil
local isVisible = false

-- ============================================================
-- LOG
-- ============================================================

local function trimOldLines()
    if not logScroll then
        return
    end
    local children = {}
    for _, child in ipairs(logScroll:GetChildren()) do
        if child:IsA("TextLabel") then
            table.insert(children, child)
        end
    end
    -- Sort by LayoutOrder so oldest goes first
    table.sort(children, function(a, b)
        return a.LayoutOrder < b.LayoutOrder
    end)
    while #children > MAX_LOG_LINES do
        local oldest = table.remove(children, 1)
        oldest:Destroy()
    end
end

local logCounter = 0

local function colorFor(level: string): Color3
    if level == "success" then
        return COLORS.success
    end
    if level == "error" then
        return COLORS.error
    end
    if level == "echo" then
        return COLORS.echo
    end
    return COLORS.info
end

local function appendLog(level: string, text: string)
    if not logScroll then
        return
    end
    logCounter = logCounter + 1

    local prefix = ""
    if level == "echo" then
        prefix = "> "
    elseif level == "error" then
        prefix = "× "
    elseif level == "success" then
        prefix = "✓ "
    end

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -6, 0, 0)
    lbl.AutomaticSize = Enum.AutomaticSize.Y
    lbl.BackgroundTransparency = 1
    lbl.Text = prefix .. text
    lbl.TextColor3 = colorFor(level)
    lbl.TextSize = 12
    lbl.Font = Enum.Font.Code
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextYAlignment = Enum.TextYAlignment.Top
    lbl.TextWrapped = true
    lbl.LayoutOrder = logCounter
    lbl.Parent = logScroll

    trimOldLines()

    -- Auto-scroll to bottom
    task.defer(function()
        if not logScroll then
            return
        end
        local canvasHeight = logScroll.AbsoluteCanvasSize.Y
        logScroll.CanvasPosition = Vector2.new(0, math.max(0, canvasHeight))
    end)
end

--- Parse the "[level] msg" format sent by the server.
local function parseServerLine(line: string): (string, string)
    local level, rest = string.match(line, "^%[(%w+)%]%s*(.*)$")
    if level and rest then
        return level, rest
    end
    return "info", line
end

-- ============================================================
-- INPUT / DISPATCH
-- ============================================================

local function sendCommand(raw: string)
    if type(raw) ~= "string" then
        return
    end
    raw = string.gsub(raw, "^%s+", "")
    raw = string.gsub(raw, "%s+$", "")
    if raw == "" then
        return
    end
    Remotes.AdminCommand:FireServer(raw)
end

-- ============================================================
-- UI
-- ============================================================

local function makeButton(parent, text: string, layoutOrder: number, onClick)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -6, 0, 28)
    btn.BackgroundColor3 = COLORS.quickBtn
    btn.Text = text
    btn.TextColor3 = COLORS.text
    btn.TextSize = 12
    btn.Font = Enum.Font.GothamBold
    btn.AutoButtonColor = true
    btn.LayoutOrder = layoutOrder
    btn.Parent = parent

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 4)
    corner.Parent = btn

    btn.MouseButton1Click:Connect(onClick)
    return btn
end

local function buildPanel()
    screenGui = Instance.new("ScreenGui")
    screenGui.Name = "AdminConsoleGui"
    screenGui.ResetOnSpawn = false
    screenGui.IgnoreGuiInset = false
    screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    screenGui.Parent = localPlayer:WaitForChild("PlayerGui")

    -- Toggle button (always visible for admins)
    toggleBtn = Instance.new("TextButton")
    toggleBtn.Name = "AdminToggle"
    toggleBtn.AnchorPoint = Vector2.new(1, 0)
    toggleBtn.Position = UDim2.new(1, -12, 0, 10)
    toggleBtn.Size = UDim2.fromOffset(80, 26)
    toggleBtn.BackgroundColor3 = COLORS.accent
    toggleBtn.Text = "ADMIN"
    toggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    toggleBtn.TextSize = 12
    toggleBtn.Font = Enum.Font.GothamBold
    toggleBtn.Parent = screenGui
    local tbCorner = Instance.new("UICorner")
    tbCorner.CornerRadius = UDim.new(0, 6)
    tbCorner.Parent = toggleBtn

    -- Main panel (top-right)
    panel = Instance.new("Frame")
    panel.Name = "AdminPanel"
    panel.AnchorPoint = Vector2.new(1, 0)
    panel.Position = UDim2.new(1, -12, 0, 44)
    panel.Size = UDim2.fromOffset(320, 440)
    panel.BackgroundColor3 = COLORS.bg
    panel.BackgroundTransparency = 0.08
    panel.BorderSizePixel = 0
    panel.Visible = false
    panel.Parent = screenGui

    local pCorner = Instance.new("UICorner")
    pCorner.CornerRadius = UDim.new(0, 10)
    pCorner.Parent = panel

    local pStroke = Instance.new("UIStroke")
    pStroke.Color = COLORS.accent
    pStroke.Thickness = 2
    pStroke.Transparency = 0.3
    pStroke.Parent = panel

    -- Title bar
    local titleBar = Instance.new("Frame")
    titleBar.Size = UDim2.new(1, 0, 0, 32)
    titleBar.BackgroundColor3 = COLORS.title
    titleBar.BorderSizePixel = 0
    titleBar.Parent = panel
    local titleCorner = Instance.new("UICorner")
    titleCorner.CornerRadius = UDim.new(0, 10)
    titleCorner.Parent = titleBar

    local titleLbl = Instance.new("TextLabel")
    titleLbl.AnchorPoint = Vector2.new(0, 0.5)
    titleLbl.Position = UDim2.new(0, 12, 0.5, 0)
    titleLbl.Size = UDim2.new(1, -56, 1, 0)
    titleLbl.BackgroundTransparency = 1
    titleLbl.Text = "ADMIN CONSOLE"
    titleLbl.TextColor3 = COLORS.accent
    titleLbl.TextSize = 14
    titleLbl.Font = Enum.Font.GothamBold
    titleLbl.TextXAlignment = Enum.TextXAlignment.Left
    titleLbl.Parent = titleBar

    local hint = Instance.new("TextLabel")
    hint.AnchorPoint = Vector2.new(1, 0.5)
    hint.Position = UDim2.new(1, -10, 0.5, 0)
    hint.Size = UDim2.fromOffset(36, 18)
    hint.BackgroundTransparency = 1
    hint.Text = "F2"
    hint.TextColor3 = COLORS.muted
    hint.TextSize = 11
    hint.Font = Enum.Font.Gotham
    hint.Parent = titleBar

    -- Quick-action buttons (top)
    local quickFrame = Instance.new("Frame")
    quickFrame.Position = UDim2.new(0, 6, 0, 38)
    quickFrame.Size = UDim2.new(1, -12, 0, 120)
    quickFrame.BackgroundTransparency = 1
    quickFrame.Parent = panel

    local quickLayout = Instance.new("UIGridLayout")
    quickLayout.CellSize = UDim2.new(0.5, -3, 0, 26)
    quickLayout.CellPadding = UDim2.fromOffset(6, 4)
    quickLayout.SortOrder = Enum.SortOrder.LayoutOrder
    quickLayout.Parent = quickFrame

    local myName = localPlayer.Name
    makeButton(quickFrame, "Give $1M", 1, function()
        sendCommand("addmoney " .. myName .. " 1000000")
    end)
    makeButton(quickFrame, "Fill Inventory", 2, function()
        sendCommand("fillinventory " .. myName)
    end)
    makeButton(quickFrame, "Gold Shower", 3, function()
        sendCommand("goldshower")
    end)
    makeButton(quickFrame, "Exclusive Spawn", 4, function()
        sendCommand("exclusivespawn")
    end)
    makeButton(quickFrame, "Celestial Spawn", 5, function()
        sendCommand("celestialspawn")
    end)
    makeButton(quickFrame, "Clear NPC Bases", 6, function()
        sendCommand("clearbases")
    end)
    makeButton(quickFrame, "Heal Me", 7, function()
        sendCommand("heal " .. myName)
    end)
    makeButton(quickFrame, "Help", 8, function()
        sendCommand("help")
    end)

    -- Log area (middle)
    local logBg = Instance.new("Frame")
    logBg.Position = UDim2.new(0, 6, 0, 164)
    logBg.Size = UDim2.new(1, -12, 1, -212)
    logBg.BackgroundColor3 = COLORS.logBg
    logBg.BorderSizePixel = 0
    logBg.Parent = panel

    local logBgCorner = Instance.new("UICorner")
    logBgCorner.CornerRadius = UDim.new(0, 6)
    logBgCorner.Parent = logBg

    logScroll = Instance.new("ScrollingFrame")
    logScroll.Size = UDim2.new(1, -6, 1, -6)
    logScroll.Position = UDim2.fromOffset(3, 3)
    logScroll.BackgroundTransparency = 1
    logScroll.BorderSizePixel = 0
    logScroll.ScrollBarThickness = 4
    logScroll.ScrollBarImageColor3 = COLORS.accent
    logScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    logScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    logScroll.Parent = logBg

    logLayout = Instance.new("UIListLayout")
    logLayout.Padding = UDim.new(0, 2)
    logLayout.SortOrder = Enum.SortOrder.LayoutOrder
    logLayout.Parent = logScroll

    local logPadding = Instance.new("UIPadding")
    logPadding.PaddingLeft = UDim.new(0, 4)
    logPadding.PaddingRight = UDim.new(0, 4)
    logPadding.PaddingTop = UDim.new(0, 4)
    logPadding.PaddingBottom = UDim.new(0, 4)
    logPadding.Parent = logScroll

    -- Input row (bottom)
    local inputRow = Instance.new("Frame")
    inputRow.AnchorPoint = Vector2.new(0, 1)
    inputRow.Position = UDim2.new(0, 6, 1, -8)
    inputRow.Size = UDim2.new(1, -12, 0, 34)
    inputRow.BackgroundTransparency = 1
    inputRow.Parent = panel

    inputBox = Instance.new("TextBox")
    inputBox.Size = UDim2.new(1, -78, 1, 0)
    inputBox.BackgroundColor3 = COLORS.input
    inputBox.BorderSizePixel = 0
    inputBox.PlaceholderText = "/money Patrick 5000"
    inputBox.PlaceholderColor3 = COLORS.muted
    inputBox.Text = ""
    inputBox.TextColor3 = COLORS.text
    inputBox.TextSize = 12
    inputBox.Font = Enum.Font.Code
    inputBox.TextXAlignment = Enum.TextXAlignment.Left
    inputBox.ClearTextOnFocus = false
    inputBox.Parent = inputRow
    local iCorner = Instance.new("UICorner")
    iCorner.CornerRadius = UDim.new(0, 6)
    iCorner.Parent = inputBox
    local iPadding = Instance.new("UIPadding")
    iPadding.PaddingLeft = UDim.new(0, 8)
    iPadding.PaddingRight = UDim.new(0, 8)
    iPadding.Parent = inputBox

    local runBtn = Instance.new("TextButton")
    runBtn.AnchorPoint = Vector2.new(1, 0)
    runBtn.Position = UDim2.new(1, 0, 0, 0)
    runBtn.Size = UDim2.fromOffset(72, 34)
    runBtn.BackgroundColor3 = COLORS.accent
    runBtn.Text = "Ausführen"
    runBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    runBtn.TextSize = 12
    runBtn.Font = Enum.Font.GothamBold
    runBtn.Parent = inputRow
    local rCorner = Instance.new("UICorner")
    rCorner.CornerRadius = UDim.new(0, 6)
    rCorner.Parent = runBtn

    local function submit()
        local text = inputBox.Text
        if text ~= "" then
            sendCommand(text)
            inputBox.Text = ""
        end
    end

    runBtn.MouseButton1Click:Connect(submit)
    inputBox.FocusLost:Connect(function(enterPressed)
        if enterPressed then
            submit()
        end
    end)
end

-- ============================================================
-- TOGGLE
-- ============================================================

local function setVisible(v: boolean)
    isVisible = v
    if panel then
        panel.Visible = v
    end
    if v and inputBox then
        inputBox:CaptureFocus()
    end
end

-- ============================================================
-- INIT
-- ============================================================

function AdminClient.init()
    -- Hard early-return: non-admins never get a panel instance.
    if not AdminConfig.adminUserIds[localPlayer.UserId] then
        return
    end

    buildPanel()

    toggleBtn.MouseButton1Click:Connect(function()
        setVisible(not isVisible)
    end)

    UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if gameProcessed then
            return
        end
        if input.KeyCode == Enum.KeyCode.F2 then
            setVisible(not isVisible)
        end
    end)

    Remotes.AdminLog.OnClientEvent:Connect(function(line)
        if type(line) ~= "string" then
            return
        end
        local level, msg = parseServerLine(line)
        appendLog(level, msg)
    end)

    appendLog("info", "Admin console ready. Press F2 to toggle. Try /help.")
    print("[AdminClient] Admin console ready for " .. localPlayer.Name)
end

return AdminClient
