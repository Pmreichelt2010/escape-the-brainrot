--[[
	GameManager Module
	Master orchestrator that initializes all server managers in the correct order
	and wires up RemoteFunction handlers.

	Init order matters:
	1. PlayerManager  (data foundation -- everything depends on this)
	2. MoneyManager   (passive income, depends on PlayerManager)
	3. MapSetup       (creates world geometry and spawn points)
	4. NPCBaseManager (spawns NPC bases at map points)
	5. StealManager   (core gameplay loop)
	6. ShopManager    (gear purchases, Robux processing)
	7. LuckyBlockManager
	8. RebirthManager
	9. EventManager
	10. AdminManager
]]

local Players = game:GetService("Players")

local Remotes = game.ReplicatedStorage.Remotes
local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
local StarterPackData = require(game.ReplicatedStorage.Shared.StarterPackData)

-- Require all managers
local AdminManager = require(script.Parent.AdminManager)
local BaseBuilder = require(script.Parent.BaseBuilder)
local BaseRegistry = require(script.Parent.BaseRegistry)
local BaseSlotManager = require(script.Parent.BaseSlotManager)
local EventManager = require(script.Parent.EventManager)
local HeldBrainrotManager = require(script.Parent.HeldBrainrotManager)
local LeaderboardsManager = require(script.Parent.leaderboards.LeaderboardsManager)
local LuckyBlockManager = require(script.Parent.LuckyBlockManager)
local MapSetup = require(script.Parent.MapSetup)
local MoneyManager = require(script.Parent.MoneyManager)
local NPCBaseManager = require(script.Parent.NPCBaseManager)
local PlayerManager = require(script.Parent.PlayerManager)
local RebirthManager = require(script.Parent.RebirthManager)
local ShopManager = require(script.Parent.ShopManager)
local StarterPackManager = require(script.Parent.StarterPackManager)
local StarterPackPedestal = require(script.Parent.StarterPackPedestal)
local StealManager = require(script.Parent.StealManager)

-- ============================================================
-- STARTER PACK CLAIM HANDLER (installed at module load)
-- ============================================================
-- Wired here — NOT inside StarterPackManager.init() — so the connection is
-- guaranteed to exist even if any downstream init fails. This is the handler
-- that credits the player $500 when they press Claim! at the pedestal UI.
do
    local freeReward = 500
    for _, pack in ipairs(StarterPackData) do
        if pack.id == "free" then
            freeReward = pack.reward or 500
            break
        end
    end

    print("[GameManager] Installing ClaimFreeStarter handler (reward=$" .. freeReward .. ")")

    Remotes.ClaimFreeStarter.OnServerEvent:Connect(function(player: Player)
        print("[GameManager] ClaimFreeStarter fired by " .. player.Name)

        local data = PlayerManager.getData(player)
        if not data then
            warn("[GameManager] No data for " .. player.Name .. " — claim ignored.")
            return
        end

        if data.claimedFreeStarter and not GameConfig.DEBUG_MODE then
            Remotes.StarterClaimed:FireClient(player, "free", false, "Already claimed.")
            return
        end

        data.claimedFreeStarter = true
        data.money = (data.money or 0) + freeReward

        local leaderstats = player:FindFirstChild("leaderstats")
        if leaderstats then
            local moneyValue = leaderstats:FindFirstChild("Money")
            if moneyValue then
                moneyValue.Value = data.money
            end
        end

        Remotes.UpdateMoney:FireClient(player, data.money)
        Remotes.StarterClaimed:FireClient(player, "free", true, freeReward)

        print("[GameManager] " .. player.Name .. " received $" .. freeReward .. " (balance: $" .. data.money .. ")")
    end)
end

-- ============================================================
-- INITIALIZATION
-- ============================================================

-- Wire BaseBuilder into PlayerManager (dependency injection)
PlayerManager.setBaseBuilder(BaseBuilder)

-- Initialize managers in dependency order.
-- Each init is wrapped in a pcall so a single failure does not halt the
-- entire chain — this makes it much easier to diagnose which module is
-- breaking (any failing init logs a warn) and lets independent features
-- (like the starter pack pedestal) still build even if an unrelated
-- system errors during setup.
local function runInit(name: string, initFn: () -> ())
    local ok, err = pcall(initFn)
    if not ok then
        warn("[GameManager] " .. name .. ".init() FAILED: " .. tostring(err))
    end
end

runInit("PlayerManager", PlayerManager.init)
runInit("MoneyManager", MoneyManager.init)
runInit("MapSetup", MapSetup.init)
runInit("BaseRegistry", BaseRegistry.scanAndInit)
runInit("NPCBaseManager", NPCBaseManager.init)
runInit("StealManager", StealManager.init)
runInit("HeldBrainrotManager", HeldBrainrotManager.init)
runInit("ShopManager", ShopManager.init)
runInit("LuckyBlockManager", LuckyBlockManager.init)
runInit("RebirthManager", RebirthManager.init)
runInit("EventManager", EventManager.init)
runInit("AdminManager", AdminManager.init)
runInit("StarterPackManager", StarterPackManager.init)
runInit("StarterPackPedestal", StarterPackPedestal.init)
runInit("BaseSlotManager", BaseSlotManager.init)
runInit("LeaderboardsManager", LeaderboardsManager.init)

-- Diagnostic: print actual contents of Workspace.Shops so we can see what
-- really got built versus what's missing.
do
    local shops = game.Workspace:FindFirstChild("Shops")
    if shops then
        local names = {}
        for _, child in ipairs(shops:GetChildren()) do
            table.insert(names, child.Name)
        end
        print("[GameManager] Workspace.Shops contains: " .. table.concat(names, ", "))
    else
        warn("[GameManager] Workspace.Shops is missing entirely!")
    end
end

-- ============================================================
-- REMOTE FUNCTION HANDLERS
-- ============================================================

--- Return the player's inventory data
Remotes.GetInventory.OnServerInvoke = function(player: Player)
    local data = PlayerManager.getData(player)
    if not data then
        return {}
    end
    return data.inventory
end

--- Return player data snapshot for client UI
Remotes.GetPlayerData.OnServerInvoke = function(player: Player)
    local data = PlayerManager.getData(player)
    if not data then
        return nil
    end

    return {
        money = data.money,
        rebirthLevel = data.rebirthLevel,
        inventory = data.inventory,
        placedBrainrots = data.placedBrainrots,
        ownedGears = data.ownedGears,
        hotbar = data.hotbar,
        equippedSlot = data.equippedSlot,
        premiumPerks = data.premiumPerks,
        playtime = data.playtime,
        claimedFreeStarter = data.claimedFreeStarter,
        incomePerSec = MoneyManager.getIncomePerSec(player),
    }
end

--- Return leaderboard data (top players by money)
Remotes.GetLeaderboard.OnServerInvoke = function(_player: Player)
    local leaderboard = {}
    for _, player in ipairs(Players:GetPlayers()) do
        local data = PlayerManager.getData(player)
        if data then
            table.insert(leaderboard, {
                name = player.Name,
                money = data.money,
                rebirthLevel = data.rebirthLevel,
            })
        end
    end

    -- Sort by money descending
    table.sort(leaderboard, function(a, b)
        return a.money > b.money
    end)

    return leaderboard
end

print("[GameManager] All systems initialized.")

-- A ModuleScript MUST return exactly one value. Without this, the require
-- call in init.server.luau throws "Module code did not return exactly one
-- value", which destroys the Server script — and with it, every RemoteEvent
-- and RemoteFunction callback registered on its thread (including the
-- ClaimFreeStarter handler above). That's why the Claim button looked dead.
return true
