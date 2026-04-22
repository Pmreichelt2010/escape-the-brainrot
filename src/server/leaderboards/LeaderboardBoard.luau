--[[
	LeaderboardBoard Module
	Constructor for a single world-facing leaderboard monument + its backing
	OrderedDataStore. One instance = one board (Playtime / Money / Rebirth).

	Design matches the existing gear-shop & HUD: dark slate podest, neon
	accent bar, SurfaceGui with top-N rows (gold/silver/bronze for ranks 1-3).

	Usage:
	    local board = LeaderboardBoard.new({
	        key         = "money",
	        title       = "TOP MONEY",
	        subtitle    = "Top 9 all-time richest",
	        storeName   = "BrainroadV1_MoneyTotal",
	        accent      = Color3.fromRGB(80, 220, 120),
	        position    = Vector3.new(0, 0, 35),
	        topN        = 9,
	        getScore    = function(data) return math.floor(data.money or 0) end,
	        formatValue = function(score) return Util.formatMoneyCompact(score) end,
	    })
	    board:startRefreshLoop()
	    board:writePlayer(player, true)
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local LeaderboardBoard = {}
LeaderboardBoard.__index = LeaderboardBoard

local REFRESH_INTERVAL = 60
local WRITE_THROTTLE = 120
local PANEL_SIZE = Vector3.new(14, 10, 0.6)

-- ============================================================
-- VISUAL HELPERS
-- ============================================================

local FALLBACK_TEXT = Color3.fromRGB(235, 235, 240)
local MUTED = Color3.fromRGB(150, 150, 160)
local ROW_BG = Color3.fromRGB(24, 24, 38)
local ROW_BG_TOP = Color3.fromRGB(40, 32, 14)
local GOLD = Color3.fromRGB(255, 215, 80)
local SILVER = Color3.fromRGB(210, 210, 220)
local BRONZE = Color3.fromRGB(220, 150, 90)

local function rankColor(rank: number): Color3
    if rank == 1 then
        return GOLD
    end
    if rank == 2 then
        return SILVER
    end
    if rank == 3 then
        return BRONZE
    end
    return FALLBACK_TEXT
end

-- ============================================================
-- CONSTRUCTION
-- ============================================================

function LeaderboardBoard.new(config)
    assert(type(config) == "table", "config table required")
    assert(type(config.key) == "string", "config.key required")
    assert(typeof(config.position) == "Vector3", "config.position required")
    assert(type(config.getScore) == "function", "config.getScore required")
    assert(type(config.formatValue) == "function", "config.formatValue required")

    local self = setmetatable({
        key = config.key,
        title = config.title or string.upper(config.key),
        subtitle = config.subtitle or "",
        storeName = config.storeName or ("BrainroadV1_LB_" .. config.key),
        accent = config.accent or Color3.fromRGB(80, 220, 255),
        position = config.position,
        topN = config.topN or 9,
        getScore = config.getScore,
        formatValue = config.formatValue,
        rowLabels = {},
        lastWriteAt = {},
    }, LeaderboardBoard)

    local ok, store = pcall(function()
        return DataStoreService:GetOrderedDataStore(self.storeName)
    end)
    if ok then
        self.store = store
    else
        warn("[LeaderboardBoard:" .. self.key .. "] OrderedDataStore unavailable: " .. tostring(store))
    end

    self:_buildMonument()
    return self
end

function LeaderboardBoard:_buildMonument()
    local folder = Workspace:FindFirstChild("Decorations") or Workspace
    local name = "LeaderboardMonument_" .. self.key

    -- Remove any prior monument with the same key (prevents duplicates on reload)
    local existing = folder:FindFirstChild(name)
    if existing then
        existing:Destroy()
    end

    local root = Instance.new("Model")
    root.Name = name

    local podest = Instance.new("Part")
    podest.Name = "Podest"
    podest.Size = Vector3.new(16, 1, 6)
    podest.Position = self.position + Vector3.new(0, 0.5, 0)
    podest.Anchored = true
    podest.Material = Enum.Material.Slate
    podest.Color = Color3.fromRGB(60, 60, 75)
    podest.TopSurface = Enum.SurfaceType.Smooth
    podest.Parent = root

    local leftPillar = Instance.new("Part")
    leftPillar.Name = "PillarL"
    leftPillar.Size = Vector3.new(0.6, 9, 0.6)
    leftPillar.Position = self.position + Vector3.new(-6, 5.5, 0)
    leftPillar.Anchored = true
    leftPillar.Material = Enum.Material.Metal
    leftPillar.Color = Color3.fromRGB(90, 95, 110)
    leftPillar.Parent = root

    local rightPillar = leftPillar:Clone()
    rightPillar.Name = "PillarR"
    rightPillar.Position = self.position + Vector3.new(6, 5.5, 0)
    rightPillar.Parent = root

    local panel = Instance.new("Part")
    panel.Name = "Panel"
    panel.Size = PANEL_SIZE
    panel.Position = self.position + Vector3.new(0, 6, 0)
    panel.Anchored = true
    panel.Material = Enum.Material.SmoothPlastic
    panel.Color = Color3.fromRGB(14, 14, 22)
    panel.Parent = root
    root.PrimaryPart = panel

    local accentBar = Instance.new("Part")
    accentBar.Name = "AccentBar"
    accentBar.Size = Vector3.new(PANEL_SIZE.X, 0.25, PANEL_SIZE.Z + 0.05)
    accentBar.Position = panel.Position + Vector3.new(0, PANEL_SIZE.Y * 0.5 - 0.2, 0)
    accentBar.Anchored = true
    accentBar.Material = Enum.Material.Neon
    accentBar.Color = self.accent
    accentBar.Parent = root

    local light = Instance.new("PointLight")
    light.Color = self.accent
    light.Brightness = 1.5
    light.Range = 16
    light.Parent = accentBar

    -- SurfaceGui on the -Z face so players walking out from spawn (at smaller Z)
    -- look at the front of the board.
    local gui = Instance.new("SurfaceGui")
    gui.Name = "Display"
    gui.Face = Enum.NormalId.Back
    gui.CanvasSize = Vector2.new(700, 500)
    gui.PixelsPerStud = 50
    gui.LightInfluence = 0
    gui.Brightness = 1.5
    gui.Parent = panel
    self.gui = gui

    local title = Instance.new("TextLabel")
    title.Name = "Title"
    title.Size = UDim2.new(1, 0, 0, 64)
    title.Position = UDim2.fromOffset(0, 10)
    title.BackgroundTransparency = 1
    title.Text = self.title
    title.TextColor3 = self.accent
    title.TextSize = 44
    title.Font = Enum.Font.GothamBold
    title.Parent = gui

    local subtitle = Instance.new("TextLabel")
    subtitle.Name = "Subtitle"
    subtitle.Size = UDim2.new(1, 0, 0, 22)
    subtitle.Position = UDim2.fromOffset(0, 62)
    subtitle.BackgroundTransparency = 1
    subtitle.Text = self.subtitle
    subtitle.TextColor3 = MUTED
    subtitle.TextSize = 16
    subtitle.Font = Enum.Font.Gotham
    subtitle.Parent = gui

    local rowsFrame = Instance.new("Frame")
    rowsFrame.Name = "Rows"
    rowsFrame.Size = UDim2.new(1, -40, 1, -100)
    rowsFrame.Position = UDim2.fromOffset(20, 90)
    rowsFrame.BackgroundTransparency = 1
    rowsFrame.Parent = gui

    local list = Instance.new("UIListLayout")
    list.Padding = UDim.new(0, 4)
    list.SortOrder = Enum.SortOrder.LayoutOrder
    list.Parent = rowsFrame

    for rank = 1, self.topN do
        local row = Instance.new("Frame")
        row.Name = "Row_" .. rank
        row.Size = UDim2.new(1, 0, 0, 36)
        row.BackgroundColor3 = (rank == 1) and ROW_BG_TOP or ROW_BG
        row.BackgroundTransparency = 0.05
        row.BorderSizePixel = 0
        row.LayoutOrder = rank
        row.Parent = rowsFrame

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 6)
        corner.Parent = row

        local stroke = Instance.new("UIStroke")
        stroke.Color = rankColor(rank)
        stroke.Thickness = (rank <= 3) and 2 or 1
        stroke.Transparency = (rank == 1) and 0.1 or 0.5
        stroke.Parent = row

        local rankLabel = Instance.new("TextLabel")
        rankLabel.Name = "Rank"
        rankLabel.Size = UDim2.fromOffset(60, 36)
        rankLabel.BackgroundTransparency = 1
        rankLabel.Text = "#" .. rank
        rankLabel.TextColor3 = rankColor(rank)
        rankLabel.TextSize = 20
        rankLabel.Font = Enum.Font.GothamBold
        rankLabel.TextXAlignment = Enum.TextXAlignment.Center
        rankLabel.Parent = row

        local nameLabel = Instance.new("TextLabel")
        nameLabel.Name = "Name"
        nameLabel.Position = UDim2.fromOffset(66, 0)
        nameLabel.Size = UDim2.new(1, -200, 1, 0)
        nameLabel.BackgroundTransparency = 1
        nameLabel.Text = "—"
        nameLabel.TextColor3 = FALLBACK_TEXT
        nameLabel.TextSize = 18
        nameLabel.Font = Enum.Font.GothamBold
        nameLabel.TextXAlignment = Enum.TextXAlignment.Left
        nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
        nameLabel.Parent = row

        local valueLabel = Instance.new("TextLabel")
        valueLabel.Name = "Value"
        valueLabel.AnchorPoint = Vector2.new(1, 0)
        valueLabel.Position = UDim2.new(1, -10, 0, 0)
        valueLabel.Size = UDim2.fromOffset(130, 36)
        valueLabel.BackgroundTransparency = 1
        valueLabel.Text = ""
        valueLabel.TextColor3 = MUTED
        valueLabel.TextSize = 18
        valueLabel.Font = Enum.Font.GothamBold
        valueLabel.TextXAlignment = Enum.TextXAlignment.Right
        valueLabel.Parent = row

        self.rowLabels[rank] = { rank = rankLabel, name = nameLabel, value = valueLabel, row = row }
    end

    root.Parent = folder
    self.model = root
end

-- ============================================================
-- DATA STORE WRITE
-- ============================================================

function LeaderboardBoard:writePlayer(player: Player, data: any, force: boolean?)
    if not self.store then
        return
    end
    if not data then
        return
    end

    local now = os.clock()
    if not force and (now - (self.lastWriteAt[player.UserId] or 0)) < WRITE_THROTTLE then
        return
    end

    local score = self.getScore(data)
    if type(score) ~= "number" then
        return
    end
    -- OrderedDataStore keys must be integers.
    score = math.max(0, math.floor(score))
    self.lastWriteAt[player.UserId] = now

    task.spawn(function()
        local ok, err = pcall(function()
            self.store:SetAsync(tostring(player.UserId), score)
        end)
        if not ok then
            warn("[LeaderboardBoard:" .. self.key .. "] Write failed for " .. player.Name .. ": " .. tostring(err))
        end
    end)
end

-- ============================================================
-- FETCH + RENDER
-- ============================================================

function LeaderboardBoard:_fetchTop()
    if not self.store then
        return {}
    end
    local results = {}
    local ok, pages = pcall(function()
        return self.store:GetSortedAsync(false, self.topN)
    end)
    if not ok or not pages then
        warn("[LeaderboardBoard:" .. self.key .. "] GetSortedAsync failed: " .. tostring(pages))
        return results
    end
    local page = pages:GetCurrentPage()
    for _, entry in ipairs(page) do
        local userId = tonumber(entry.key)
        local score = tonumber(entry.value) or 0
        if userId then
            local name: string? = nil
            local live = Players:GetPlayerByUserId(userId)
            if live then
                name = live.DisplayName ~= "" and live.DisplayName or live.Name
            else
                local nameOk, resolved = pcall(function()
                    return Players:GetNameFromUserIdAsync(userId)
                end)
                if nameOk and type(resolved) == "string" then
                    name = resolved
                end
            end
            table.insert(results, {
                userId = userId,
                name = name or ("User " .. userId),
                score = score,
            })
        end
    end
    return results
end

function LeaderboardBoard:_render(entries)
    for rank = 1, self.topN do
        local row = self.rowLabels[rank]
        if row then
            local entry = entries[rank]
            if entry then
                row.name.Text = entry.name
                row.value.Text = self.formatValue(entry.score)
                row.value.TextColor3 = rankColor(rank)
            else
                row.name.Text = "—"
                row.value.Text = ""
            end
        end
    end
end

--- Refresh the visible board once right now.
function LeaderboardBoard:refresh()
    local entries = self:_fetchTop()
    self:_render(entries)
end

return LeaderboardBoard
