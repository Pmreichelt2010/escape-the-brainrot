--[[
	LeaderboardsManager Module
	Stand up the three in-world leaderboards (Time / Money / Rebirth) and
	keep them in sync with the OrderedDataStore tier.

	Layout decision: boards are placed behind their thematic shop so each
	board sits where its stat is earned. All boards still face -Z (player
	approaches from lower Z) because the panel GUI is hard-coded to that
	face in LeaderboardBoard.

	    Playtime  ( 73, 0, 35)    cyan  — behind GearsStand (grind time → gear)
	    Money    (-73, 0, 35)    green — west side (sell → money)
	    Rebirth  (  0, 0, 60)    red   — behind UpgradeStand (ultimate upgrade)

	The three boards share one write pass per player (auto-save tick + leave)
	to avoid blasting the DataStore.
]]

local Players = game:GetService("Players")

local Util = require(game.ReplicatedStorage.Shared.Util)

local LeaderboardBoard = require(script.Parent.LeaderboardBoard)
local PlayerManager = require(script.Parent.Parent.PlayerManager)

local LeaderboardsManager = {}

local REFRESH_INTERVAL = 60
local WRITE_INTERVAL = 120

-- ============================================================
-- BOARD CONFIGS
-- ============================================================

--- Format duration (seconds) as "266h 19m" / "12m".
local function formatDuration(seconds: number): string
    seconds = math.max(0, math.floor(seconds))
    local hours = math.floor(seconds / 3600)
    local minutes = math.floor((seconds % 3600) / 60)
    if hours >= 1 then
        return string.format("%dh %dm", hours, minutes)
    end
    return string.format("%dm", minutes)
end

local BOARD_CONFIGS = {
    {
        key = "playtime",
        title = "MOST TIME",
        subtitle = "Top 9 most time played",
        storeName = "BrainroadV1_PlaytimeTotal",
        accent = Color3.fromRGB(80, 220, 255),
        position = Vector3.new(73, 0, 35),
        topN = 9,
        -- For playtime we include the live session so the board reflects
        -- the current state; we compute it from PlayerManager inline.
        getScore = function(data, _player, liveTotalSeconds)
            return liveTotalSeconds or (data.playtime or 0)
        end,
        formatValue = formatDuration,
    },
    {
        key = "money",
        title = "MOST MONEY",
        subtitle = "Top 9 richest of all time",
        storeName = "BrainroadV1_MoneyTotal",
        accent = Color3.fromRGB(80, 220, 120),
        position = Vector3.new(-73, 0, 35),
        topN = 9,
        getScore = function(data)
            return data.money or 0
        end,
        formatValue = Util.formatMoneyCompact,
    },
    {
        key = "rebirth",
        title = "MOST REBIRTH",
        subtitle = "Top 9 highest rebirth levels",
        storeName = "BrainroadV1_RebirthTotal",
        accent = Color3.fromRGB(255, 120, 90),
        position = Vector3.new(0, 0, 60),
        topN = 9,
        getScore = function(data)
            return data.rebirthLevel or 0
        end,
        formatValue = function(n)
            return tostring(math.floor(n))
        end,
    },
}

-- ============================================================
-- STATE
-- ============================================================

local boards: { any } = {}

-- ============================================================
-- WRITE PIPELINE
-- ============================================================

local function writePlayerToAllBoards(player: Player, force: boolean?)
    local data = PlayerManager.getData and PlayerManager.getData(player)
    if not data then
        return
    end

    -- Fold live session into data.playtime so the money + rebirth writes
    -- see a consistent snapshot and the playtime write sees an up-to-date total.
    local liveTotalSeconds = 0
    if PlayerManager.flushPlaytime then
        PlayerManager.flushPlaytime(player)
        liveTotalSeconds = PlayerManager.getTotalPlaytime and PlayerManager.getTotalPlaytime(player)
            or (data.playtime or 0)
    end

    for _, board in ipairs(boards) do
        -- For playtime, inject liveTotalSeconds so it's the authoritative value.
        local score
        if board.key == "playtime" then
            score = liveTotalSeconds
        else
            score = board.getScore(data, player)
        end
        if type(score) == "number" then
            -- Re-inject the score into board.writePlayer via a synthetic data table
            -- so the generic implementation stays agnostic.
            board:writePlayer(player, { _score = score }, force)
        end
    end
end

-- The generic board reads `data` via config.getScore. To keep that clean, we
-- give each board's config a getScore that accepts our synthetic `{_score=n}`.
-- We do that by wrapping the original getScore at board-construction time.
local function wrapGetScore(originalGetScore)
    return function(data, player)
        if data and data._score ~= nil then
            return data._score
        end
        return originalGetScore(data, player)
    end
end

-- ============================================================
-- INIT
-- ============================================================

function LeaderboardsManager.init()
    for _, cfg in ipairs(BOARD_CONFIGS) do
        local wrapped = table.clone(cfg)
        wrapped.getScore = wrapGetScore(cfg.getScore)
        table.insert(boards, LeaderboardBoard.new(wrapped))
    end

    -- Final-state write when a player leaves (runs after PlayerManager.flushPlaytime)
    Players.PlayerRemoving:Connect(function(player)
        writePlayerToAllBoards(player, true)
    end)

    -- Periodic write loop for long-running sessions.
    task.spawn(function()
        while true do
            task.wait(WRITE_INTERVAL)
            for _, player in ipairs(Players:GetPlayers()) do
                writePlayerToAllBoards(player)
            end
        end
    end)

    -- Periodic refresh of visible boards. Stagger so we don't hit the
    -- DataStore limit with 3 GetSortedAsync calls in the same frame.
    task.spawn(function()
        task.wait(10) -- initial delay so players have had a chance to load
        while true do
            for _, board in ipairs(boards) do
                board:refresh()
                task.wait(2) -- stagger between boards
            end
            task.wait(math.max(0, REFRESH_INTERVAL - (#boards * 2)))
        end
    end)

    print("[LeaderboardsManager] " .. #boards .. " boards live.")
end

return LeaderboardsManager
