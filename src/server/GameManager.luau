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

-- Require all managers
local PlayerManager = require(script.Parent.PlayerManager)
local MoneyManager = require(script.Parent.MoneyManager)
local BaseBuilder = require(script.Parent.BaseBuilder)
local MapSetup = require(script.Parent.MapSetup)
local StealManager = require(script.Parent.StealManager)
local NPCBaseManager = require(script.Parent.NPCBaseManager)
local LuckyBlockManager = require(script.Parent.LuckyBlockManager)
local ShopManager = require(script.Parent.ShopManager)
local RebirthManager = require(script.Parent.RebirthManager)
local EventManager = require(script.Parent.EventManager)
local AdminManager = require(script.Parent.AdminManager)

-- ============================================================
-- INITIALIZATION
-- ============================================================

-- Wire BaseBuilder into PlayerManager (dependency injection)
PlayerManager.setBaseBuilder(BaseBuilder)

-- Initialize managers in dependency order
PlayerManager.init()
MoneyManager.init()
MapSetup.init()
NPCBaseManager.init()
StealManager.init()
ShopManager.init()
LuckyBlockManager.init()
RebirthManager.init()
EventManager.init()
AdminManager.init()

-- ============================================================
-- REMOTE FUNCTION HANDLERS
-- ============================================================

--- Return the player's inventory data
Remotes.GetInventory.OnServerInvoke = function(player: Player)
	local data = PlayerManager.getData(player)
	if not data then return {} end
	return data.inventory
end

--- Return player data snapshot for client UI
Remotes.GetPlayerData.OnServerInvoke = function(player: Player)
	local data = PlayerManager.getData(player)
	if not data then return nil end

	return {
		money = data.money,
		rebirthLevel = data.rebirthLevel,
		inventory = data.inventory,
		placedBrainrots = data.placedBrainrots,
		ownedGears = data.ownedGears,
		premiumPerks = data.premiumPerks,
		playtime = data.playtime,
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
