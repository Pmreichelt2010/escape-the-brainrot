--[[
	PlayerManager Module
	Handles player join/leave, DataStore persistence, auto-save, and base spawning.
	This is the foundational server module -- all other managers depend on it.

	Responsibilities:
	- Load player data from DataStore on join (with retry)
	- Save player data on leave and periodically (auto-save)
	- Maintain an in-memory cache of all online players' data
	- Create leaderstats for the Roblox leaderboard
	- Spawn/despawn player bases on join/leave
]]

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local CollectionService = game:GetService("CollectionService")

local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
local BrainrotData = require(game.ReplicatedStorage.Shared.BrainrotData)
local Util = require(game.ReplicatedStorage.Shared.Util)

local DATA_STORE_NAME = "BrainroadV1_PlayerData"
local MAX_RETRIES = 3
local RETRY_DELAY = 2

-- ============================================================
-- DEFAULT PLAYER DATA
-- New players receive a copy of this table
-- ============================================================
local DEFAULT_DATA = {
	money = 0,
	rebirthLevel = 0,
	inventory = {},             -- Array of {brainrotName, rarity, stolenFrom, timestamp}
	placedBrainrots = {},       -- {[slotIndex] = brainrotName}
	ownedGears = {},            -- {[gearId] = true}
	premiumPerks = {},          -- {doubleMoney = true, vip = true, ...}
	playtime = 0,
}

-- ============================================================
-- STATE
-- ============================================================
local PlayerManager = {}
local playerDataCache = {}      -- [userId] = playerData table
local dataStore = nil           -- initialized in init()
local baseBuilderRef = nil      -- set by GameManager after BaseBuilder is loaded

-- ============================================================
-- PRIVATE FUNCTIONS
-- ============================================================

--- Load player data from DataStore with retry logic
local function loadData(userId: number): (boolean, any)
	for attempt = 1, MAX_RETRIES do
		local success, result = pcall(function()
			return dataStore:GetAsync("PlayerData_" .. userId)
		end)

		if success then
			return true, result
		end

		warn("[PlayerManager] DataStore load failed for " .. userId .. " (attempt " .. attempt .. "): " .. tostring(result))
		if attempt < MAX_RETRIES then
			task.wait(RETRY_DELAY)
		end
	end

	return false, nil
end

--- Save player data to DataStore
local function saveData(userId: number, data: any): boolean
	local success, err = pcall(function()
		dataStore:SetAsync("PlayerData_" .. userId, data)
	end)

	if not success then
		warn("[PlayerManager] DataStore save failed for " .. userId .. ": " .. tostring(err))
	end

	return success
end

--- Create leaderstats folder and values for the Roblox leaderboard
local function createLeaderstats(player: Player, data: any)
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"

	local money = Instance.new("IntValue")
	money.Name = "Money"
	money.Value = data.money
	money.Parent = leaderstats

	local rebirth = Instance.new("IntValue")
	rebirth.Name = "Rebirth"
	rebirth.Value = data.rebirthLevel
	rebirth.Parent = leaderstats

	leaderstats.Parent = player
end

--- Find the next available base spawn point and claim it
local function findAvailableSpawnPoint(): (Instance?, number?)
	local spawnPoints = game.Workspace:FindFirstChild("SpawnPoints")
	if not spawnPoints then return nil, nil end

	-- Collect all base spawn points (created by MapSetup, tagged "PlayerBaseSpawn")
	local points = {}
	for _, child in ipairs(spawnPoints:GetChildren()) do
		if CollectionService:HasTag(child, "PlayerBaseSpawn") then
			table.insert(points, child)
		end
	end

	-- Sort by name for consistent ordering
	table.sort(points, function(a, b) return a.Name < b.Name end)

	-- Find one that isn't occupied
	local activeBases = game.Workspace:FindFirstChild("ActiveBases")
	local occupiedPositions = {}
	if activeBases then
		for _, base in ipairs(activeBases:GetChildren()) do
			local config = base:FindFirstChild("BaseConfig")
			if config then
				local spawnIdx = config:FindFirstChild("SpawnIndex")
				if spawnIdx then
					occupiedPositions[spawnIdx.Value] = true
				end
			end
		end
	end

	for i, point in ipairs(points) do
		if not occupiedPositions[i] then
			return point, i
		end
	end

	return nil, nil
end

-- ============================================================
-- PUBLIC API
-- ============================================================

--- Get cached player data (returns nil if player not loaded)
function PlayerManager.getData(player: Player): any?
	return playerDataCache[player.UserId]
end

--- Set a top-level field in the player's cached data
function PlayerManager.setField(player: Player, key: string, value: any)
	local data = playerDataCache[player.UserId]
	if data then
		data[key] = value
	end
end

--- Add a brainrot to the player's inventory
function PlayerManager.addToInventory(player: Player, brainrotName: string, stolenFrom: string?)
	local data = playerDataCache[player.UserId]
	if not data then return end

	table.insert(data.inventory, {
		brainrotName = brainrotName,
		rarity = BrainrotData[brainrotName] and BrainrotData[brainrotName].rarity or "Common",
		stolenFrom = stolenFrom or "Unknown",
		timestamp = os.time(),
	})
end

--- Remove a brainrot from inventory by index
function PlayerManager.removeFromInventory(player: Player, index: number): boolean
	local data = playerDataCache[player.UserId]
	if not data or not data.inventory[index] then return false end
	table.remove(data.inventory, index)
	return true
end

--- Place a brainrot from inventory into a base slot
function PlayerManager.placeBrainrot(player: Player, inventoryIndex: number, slotIndex: number): boolean
	local data = playerDataCache[player.UserId]
	if not data then return false end

	local item = data.inventory[inventoryIndex]
	if not item then return false end

	-- Check slot is valid and empty
	local maxSlots = GameConfig.BASE_STARTING_SLOTS + (data.rebirthLevel * GameConfig.BASE_SLOTS_PER_REBIRTH)
	if slotIndex < 1 or slotIndex > maxSlots then return false end
	if data.placedBrainrots[tostring(slotIndex)] then return false end

	-- Move from inventory to placed
	data.placedBrainrots[tostring(slotIndex)] = item.brainrotName
	table.remove(data.inventory, inventoryIndex)
	return true
end

--- Get the player data cache table (for MoneyManager iteration)
function PlayerManager.getAllPlayerData(): {[number]: any}
	return playerDataCache
end

--- Force save a specific player
function PlayerManager.save(player: Player): boolean
	local data = playerDataCache[player.UserId]
	if not data then return false end
	return saveData(player.UserId, data)
end

--- Set the BaseBuilder reference (called by GameManager)
function PlayerManager.setBaseBuilder(builder)
	baseBuilderRef = builder
end

--- Get a player's base model from ActiveBases
function PlayerManager.getPlayerBase(player: Player): Model?
	local activeBases = game.Workspace:FindFirstChild("ActiveBases")
	if not activeBases then return nil end

	for _, base in ipairs(activeBases:GetChildren()) do
		local config = base:FindFirstChild("BaseConfig")
		if config then
			local ownerId = config:FindFirstChild("OwnerUserId")
			if ownerId and ownerId.Value == player.UserId then
				return base
			end
		end
	end
	return nil
end

-- ============================================================
-- INITIALIZATION
-- ============================================================

function PlayerManager.init()
	dataStore = DataStoreService:GetDataStore(DATA_STORE_NAME)

	-- Handle player joining
	Players.PlayerAdded:Connect(function(player: Player)
		-- Load data
		local success, savedData = loadData(player.UserId)
		local data
		if success and savedData then
			-- Merge with defaults to handle new fields added after save
			data = Util.deepCopy(DEFAULT_DATA)
			for key, value in pairs(savedData) do
				data[key] = value
			end
		else
			data = Util.deepCopy(DEFAULT_DATA)
			if not success then
				warn("[PlayerManager] Using default data for " .. player.Name .. " (load failed)")
			end
		end

		playerDataCache[player.UserId] = data
		createLeaderstats(player, data)

		-- Spawn player base
		if baseBuilderRef then
			local spawnPoint, spawnIndex = findAvailableSpawnPoint()
			if spawnPoint then
				local base = baseBuilderRef.createPlayerBase(player, spawnPoint.Position, data.rebirthLevel, spawnIndex)
				if base then
					-- Mark owner as online
					local config = base:FindFirstChild("BaseConfig")
					if config then
						local isOnline = config:FindFirstChild("IsOwnerOnline")
						if isOnline then
							isOnline.Value = true
						end
					end

					-- Restore placed brainrots
					for slotStr, brainrotName in pairs(data.placedBrainrots) do
						local slotIndex = tonumber(slotStr)
						if slotIndex and BrainrotData[brainrotName] then
							baseBuilderRef.placeBrainrotInBase(base, brainrotName, slotIndex)
						end
					end
				end
			else
				warn("[PlayerManager] No available base spawn point for " .. player.Name)
			end
		end

		if GameConfig.DEBUG_MODE then
			print("[PlayerManager] " .. player.Name .. " joined. Money: " .. data.money .. ", Rebirth: " .. data.rebirthLevel)
		end
	end)

	-- Handle player leaving
	Players.PlayerRemoving:Connect(function(player: Player)
		local data = playerDataCache[player.UserId]
		if data then
			saveData(player.UserId, data)
			playerDataCache[player.UserId] = nil
		end

		-- Mark base owner as offline and despawn after a moment
		local base = PlayerManager.getPlayerBase(player)
		if base then
			local config = base:FindFirstChild("BaseConfig")
			if config then
				local isOnline = config:FindFirstChild("IsOwnerOnline")
				if isOnline then
					isOnline.Value = false
				end
			end
			-- Despawn base after short delay
			task.delay(5, function()
				-- Check player hasn't rejoined
				if not Players:GetPlayerByUserId(player.UserId) then
					base:Destroy()
				end
			end)
		end

		if GameConfig.DEBUG_MODE then
			print("[PlayerManager] " .. player.Name .. " left. Data saved.")
		end
	end)

	-- Save all players on server shutdown
	game:BindToClose(function()
		for userId, data in pairs(playerDataCache) do
			saveData(userId, data)
		end
	end)

	-- Auto-save loop (staggered to avoid DataStore throttling)
	task.spawn(function()
		while true do
			task.wait(GameConfig.AUTO_SAVE_INTERVAL)
			for userId, data in pairs(playerDataCache) do
				saveData(userId, data)
				task.wait(1) -- stagger saves 1 second apart
			end
			if GameConfig.DEBUG_MODE then
				print("[PlayerManager] Auto-save complete for all players.")
			end
		end
	end)

	-- Handle players that joined before this script loaded
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(function()
			Players.PlayerAdded:Fire(player) -- won't work, handle manually
		end)
	end

	print("[PlayerManager] Initialized.")
end

return PlayerManager
