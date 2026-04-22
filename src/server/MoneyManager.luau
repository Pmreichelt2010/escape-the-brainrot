--[[
	MoneyManager Module
	Handles passive income generation (deltaTime-based), money add/remove, and
	client sync.

	Per spec:
	- Income is applied every frame:  money += incomePerSec * dt
	- Fractional money is kept in a high-resolution field and flushed to
	  the integer `data.money` whenever whole dollars accrue.
	- UpdateMoney is throttled to at most ~10 Hz to avoid remote spam.
	- UpdateIncome is pushed whenever a player's per-second income changes.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local BrainrotData = require(game.ReplicatedStorage.Shared.BrainrotData)
local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)

local Remotes = game.ReplicatedStorage.Remotes
local UpdateMoney = Remotes.UpdateMoney
local UpdateIncome = Remotes.UpdateIncome

local PlayerManager

local MoneyManager = {}

-- Fractional accumulator per player (dollars below one cent of a dollar)
local fractionalMoney: { [number]: number } = {}

-- Last income we broadcast to each client (to detect changes)
local lastIncomeBroadcast: { [number]: number } = {}

-- Throttle state for money broadcasts (accumulated time since last send)
local moneyBroadcastTimer: { [number]: number } = {}
local MONEY_BROADCAST_INTERVAL = 0.1 -- 10 Hz

-- ============================================================
-- PRIVATE FUNCTIONS
-- ============================================================

local function calculateIncome(data): number
    local baseIncome = 0
    for _, brainrotName in pairs(data.placedBrainrots) do
        local info = BrainrotData[brainrotName]
        if info then
            baseIncome = baseIncome + info.incomePerSec
        end
    end

    local rebirthMultiplier = 1 + (data.rebirthLevel * GameConfig.REBIRTH_BOOST_PER_LEVEL / 100)
    local income = baseIncome * rebirthMultiplier

    if data.premiumPerks and data.premiumPerks.doubleMoney then
        income = income * 2
    end

    return income
end

local function flushMoney(player: Player, data)
    local leaderstats = player:FindFirstChild("leaderstats")
    if leaderstats then
        local moneyValue = leaderstats:FindFirstChild("Money")
        if moneyValue then
            moneyValue.Value = data.money
        end
    end
    UpdateMoney:FireClient(player, data.money)
end

-- ============================================================
-- PUBLIC API
-- ============================================================

function MoneyManager.addMoney(player: Player, amount: number)
    local data = PlayerManager.getData(player)
    if not data then
        return
    end
    data.money = data.money + amount
    flushMoney(player, data)
end

function MoneyManager.removeMoney(player: Player, amount: number): boolean
    local data = PlayerManager.getData(player)
    if not data then
        return false
    end
    if data.money < amount then
        return false
    end
    data.money = data.money - amount
    flushMoney(player, data)
    return true
end

--- Set a player's money to an exact amount (admin use).
function MoneyManager.setMoney(player: Player, amount: number): boolean
    local data = PlayerManager.getData(player)
    if not data then
        return false
    end
    data.money = math.max(0, amount)
    flushMoney(player, data)
    return true
end

function MoneyManager.getMoney(player: Player): number
    local data = PlayerManager.getData(player)
    if not data then
        return 0
    end
    return data.money
end

function MoneyManager.getIncomePerSec(player: Player): number
    local data = PlayerManager.getData(player)
    if not data then
        return 0
    end
    return calculateIncome(data)
end

-- ============================================================
-- INITIALIZATION
-- ============================================================

function MoneyManager.init()
    PlayerManager = require(script.Parent.PlayerManager)

    -- DeltaTime-based passive income. Each frame:
    --   fractional += income * dt
    --   whole     = floor(fractional)
    --   money     += whole
    --   fractional -= whole
    RunService.Heartbeat:Connect(function(dt: number)
        for _, player in ipairs(Players:GetPlayers()) do
            local data = PlayerManager.getData(player)
            if data then
                local income = calculateIncome(data)

                -- Broadcast income changes immediately (not throttled)
                local userId = player.UserId
                local last = lastIncomeBroadcast[userId]
                if last ~= income then
                    lastIncomeBroadcast[userId] = income
                    UpdateIncome:FireClient(player, income)
                end

                if income > 0 then
                    local frac = (fractionalMoney[userId] or 0) + income * dt
                    local whole = math.floor(frac)
                    if whole > 0 then
                        data.money = data.money + whole
                        frac = frac - whole

                        local leaderstats = player:FindFirstChild("leaderstats")
                        if leaderstats then
                            local moneyValue = leaderstats:FindFirstChild("Money")
                            if moneyValue then
                                moneyValue.Value = data.money
                            end
                        end

                        -- Throttle client broadcast to ~10 Hz
                        local t = (moneyBroadcastTimer[userId] or 0) + dt
                        if t >= MONEY_BROADCAST_INTERVAL then
                            UpdateMoney:FireClient(player, data.money)
                            t = 0
                        end
                        moneyBroadcastTimer[userId] = t
                    end
                    fractionalMoney[userId] = frac
                else
                    fractionalMoney[userId] = 0
                end
            end
        end
    end)

    Players.PlayerRemoving:Connect(function(player)
        fractionalMoney[player.UserId] = nil
        lastIncomeBroadcast[player.UserId] = nil
        moneyBroadcastTimer[player.UserId] = nil
    end)

    print("[MoneyManager] Initialized (deltaTime mode).")
end

return MoneyManager
