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

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local BaseRegistry = require(script.Parent.BaseRegistry)
local BrainrotData = require(game.ReplicatedStorage.Shared.BrainrotData)
local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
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
    inventory = {}, -- Overflow storage for brainrots (cap: MAX_INVENTORY_SIZE)
    placedBrainrots = {}, -- {["F<floor>_S<slot>"] = brainrotName}
    ownedGears = {}, -- {[gearId] = true}
    hotbar = {}, -- {[slot1..9] = gearId} — sparse; nil = slot is not a gear
    hotbarBrainrots = {}, -- {[slot1..9] = {brainrotName, rarity, stolenFrom, timestamp}} — sparse
    equippedSlot = 0, -- 0 = nothing equipped, 1..9 = currently held hotbar slot
    premiumPerks = {}, -- {doubleMoney = true, vip = true, ...}
    playtime = 0,
    claimedFreeStarter = false, -- true once the player has claimed the free starter pack
    migratedHotbarV2 = true, -- on first post-migration login: wipe inventory + init hotbarBrainrots
    migratedInventoryWipeV3 = true, -- on first post-migration login: clear stale overflow inventory once
}

-- Hard cap on overflow inventory. Brainrots exceeding this on a steal are rejected.
local MAX_INVENTORY_SIZE = 40

-- Legacy gear IDs that were removed when the 9-gear shop replaced them.
-- Players who own these get refunded and the id is cleared on load.
local LEGACY_GEAR_REFUNDS = {
    speed_coil = 5000,
    grappling_gun = 25000,
    double_collector = 100000,
}

-- ============================================================
-- STATE
-- ============================================================
local PlayerManager = {}
local playerDataCache = {} -- [userId] = playerData table
local sessionStart = {} -- [userId] = os.clock() snapshot since last flush
local dataStore = nil -- initialized in init()
local baseBuilderRef = nil -- set by GameManager after BaseBuilder is loaded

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

        warn(
            "[PlayerManager] DataStore load failed for "
                .. userId
                .. " (attempt "
                .. attempt
                .. "): "
                .. tostring(result)
        )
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

--- Migrate legacy gear IDs: refund the original price in in-game money, then
--- wipe them from ownedGears + hotbar so the new 9-gear catalog is canonical.
--- Returns the total refunded amount (0 if nothing to migrate).
local function migrateLegacyGears(data: any): number
    local refunded = 0
    if type(data.ownedGears) ~= "table" then
        data.ownedGears = {}
        return 0
    end

    for gearId, _ in pairs(data.ownedGears) do
        local refund = LEGACY_GEAR_REFUNDS[gearId]
        if refund then
            refunded = refunded + refund
            data.ownedGears[gearId] = nil
        end
    end

    -- Also clear legacy ids from any existing hotbar slots
    if type(data.hotbar) == "table" then
        for slot, gearId in pairs(data.hotbar) do
            if LEGACY_GEAR_REFUNDS[gearId] then
                data.hotbar[slot] = nil
            end
        end
    end

    if refunded > 0 then
        data.money = (data.money or 0) + refunded
    end
    return refunded
end

--- One-time migration that clears leftover brainrot inventories from the
--- old unbounded-inventory design. Safe idempotent — runs once per player,
--- guarded by data.migratedHotbarV2. Also initializes hotbarBrainrots if
--- it's missing from a legacy save.
local function migrateHotbarV2(data: any): boolean
    local ranMigration = false
    if data.migratedHotbarV2 ~= true then
        data.inventory = {}
        ranMigration = true
    end
    if type(data.hotbarBrainrots) ~= "table" then
        data.hotbarBrainrots = {}
    end
    data.migratedHotbarV2 = true
    return ranMigration
end

--- One-shot cleanup requested 2026-04-19: wipe any stale overflow brainrots
--- accumulated during pre-release testing. Guarded by migratedInventoryWipeV3
--- so it runs exactly once per player on first login after this change.
local function migrateInventoryWipeV3(data: any): boolean
    if data.migratedInventoryWipeV3 == true then
        return false
    end
    data.inventory = {}
    data.migratedInventoryWipeV3 = true
    return true
end

--- Restore saved brainrots onto a player's assigned manual base.
--- Keys are in the form "F<floor>_S<slot>". Legacy numeric-only keys from
--- a prior implementation are ignored (those placements are lost; no players
--- had shipped data yet).
local function restorePlacedBrainrots(baseModel: Model, data: any)
    if not baseBuilderRef then
        return
    end
    for key, brainrotName in pairs(data.placedBrainrots) do
        if type(key) == "string" and BrainrotData[brainrotName] then
            local floorStr, slotStr = key:match("^F(%d+)_S(%d+)$")
            local floorIndex = tonumber(floorStr)
            local slotIndex = tonumber(slotStr)
            if floorIndex and slotIndex then
                baseBuilderRef.placeBrainrotInBase(baseModel, brainrotName, floorIndex, slotIndex)
            end
        end
    end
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

--- Add a brainrot to the player's overflow inventory.
--- Returns true on success, false if the inventory is at MAX_INVENTORY_SIZE.
function PlayerManager.addToInventory(player: Player, brainrotName: string, stolenFrom: string?): boolean
    local data = playerDataCache[player.UserId]
    if not data then
        return false
    end
    if type(data.inventory) ~= "table" then
        data.inventory = {}
    end
    if #data.inventory >= MAX_INVENTORY_SIZE then
        return false
    end

    table.insert(data.inventory, {
        brainrotName = brainrotName,
        rarity = BrainrotData[brainrotName] and BrainrotData[brainrotName].rarity or "Common",
        stolenFrom = stolenFrom or "Unknown",
        timestamp = os.time(),
    })
    return true
end

--- Try to place a brainrot in the first free hotbar slot. A slot is free
--- only if BOTH data.hotbar[slot] and data.hotbarBrainrots[slot] are nil
--- (gears and brainrots share the same 9-slot space). Returns the slot
--- number placed into, or nil if the hotbar has no free slot.
function PlayerManager.addBrainrotToHotbar(player: Player, brainrotName: string, stolenFrom: string?): number?
    local data = playerDataCache[player.UserId]
    if not data then
        return nil
    end
    if type(data.hotbarBrainrots) ~= "table" then
        data.hotbarBrainrots = {}
    end
    if type(data.hotbar) ~= "table" then
        data.hotbar = {}
    end

    for slot = 1, 9 do
        if not data.hotbar[slot] and not data.hotbarBrainrots[slot] then
            data.hotbarBrainrots[slot] = {
                brainrotName = brainrotName,
                rarity = BrainrotData[brainrotName] and BrainrotData[brainrotName].rarity or "Common",
                stolenFrom = stolenFrom or "Unknown",
                timestamp = os.time(),
            }
            return slot
        end
    end
    return nil
end

--- Number of brainrots currently in the overflow inventory.
function PlayerManager.getInventorySize(player: Player): number
    local data = playerDataCache[player.UserId]
    if not data or type(data.inventory) ~= "table" then
        return 0
    end
    return #data.inventory
end

--- Exposed so other managers don't hard-code the 40 cap.
function PlayerManager.getMaxInventorySize(): number
    return MAX_INVENTORY_SIZE
end

--- Remove a brainrot from inventory by index
function PlayerManager.removeFromInventory(player: Player, index: number): boolean
    local data = playerDataCache[player.UserId]
    if not data or not data.inventory[index] then
        return false
    end
    table.remove(data.inventory, index)
    return true
end

--- Place a brainrot from inventory into a base slot (floor + slot).
function PlayerManager.placeBrainrot(
    player: Player,
    inventoryIndex: number,
    floorIndex: number,
    slotIndex: number
): boolean
    local data = playerDataCache[player.UserId]
    if not data then
        return false
    end

    local item = data.inventory[inventoryIndex]
    if not item then
        return false
    end

    if floorIndex < 1 or floorIndex > 4 then
        return false
    end
    if slotIndex < 1 or slotIndex > 8 then
        return false
    end

    local key = "F" .. floorIndex .. "_S" .. slotIndex
    if data.placedBrainrots[key] then
        return false
    end

    data.placedBrainrots[key] = item.brainrotName
    table.remove(data.inventory, inventoryIndex)
    return true
end

--- Get the player data cache table (for MoneyManager iteration)
function PlayerManager.getAllPlayerData(): { [number]: any }
    return playerDataCache
end

--- Force save a specific player
function PlayerManager.save(player: Player): boolean
    local data = playerDataCache[player.UserId]
    if not data then
        return false
    end
    return saveData(player.UserId, data)
end

--- Admin tool: load an offline player's DataStore entry directly.
--- Returns (ok, data). If the user is currently in this server, returns the
--- live cache instead (so mutations are visible immediately).
function PlayerManager.loadOfflineData(userId: number): (boolean, any)
    if playerDataCache[userId] then
        return true, playerDataCache[userId]
    end
    return loadData(userId)
end

--- Admin tool: save a data table to DataStore for a user who may be offline.
--- If the user is online locally, the cache is already authoritative; we
--- still write through so the change survives a server crash.
function PlayerManager.saveOfflineData(userId: number, data: any): boolean
    if playerDataCache[userId] then
        -- Replace cache with the modified table in-place so the live player
        -- sees the change without needing a re-login.
        playerDataCache[userId] = data
    end
    return saveData(userId, data)
end

--- Get a deep copy of the default data template (for /resetstats).
function PlayerManager.getDefaultData(): any
    return Util.deepCopy(DEFAULT_DATA)
end

--- Fold the time elapsed since the last flush into data.playtime and reset
--- the session counter. Called periodically + on leave so the accumulated
--- total stays up to date for the global leaderboard.
function PlayerManager.flushPlaytime(player: Player): number
    local data = playerDataCache[player.UserId]
    if not data then
        return 0
    end
    local start = sessionStart[player.UserId]
    if start then
        local elapsed = os.clock() - start
        if elapsed > 0 then
            data.playtime = (data.playtime or 0) + elapsed
        end
    end
    sessionStart[player.UserId] = os.clock()
    return data.playtime or 0
end

--- Return the player's total playtime in seconds (including the live session).
function PlayerManager.getTotalPlaytime(player: Player): number
    local data = playerDataCache[player.UserId]
    if not data then
        return 0
    end
    local base = data.playtime or 0
    local start = sessionStart[player.UserId]
    if start then
        base = base + (os.clock() - start)
    end
    return base
end

--- Set the BaseBuilder reference (called by GameManager)
function PlayerManager.setBaseBuilder(builder)
    baseBuilderRef = builder
end

--- Get a player's base model (delegates to BaseRegistry).
function PlayerManager.getPlayerBase(player: Player): Model?
    return BaseRegistry.getBaseForPlayer(player)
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

        -- One-time migration: refund legacy gears that don't exist in the new shop.
        local legacyRefund = migrateLegacyGears(data)
        if legacyRefund > 0 then
            print("[PlayerManager] Refunded $" .. legacyRefund .. " to " .. player.Name .. " for removed legacy gears.")
        end

        -- One-time Hotbar-V2 migration: wipe stale overflow inventory, init hotbarBrainrots.
        if migrateHotbarV2(data) then
            print("[PlayerManager] Wiped legacy brainrot inventory for " .. player.Name .. " (HotbarV2 migration).")
        end

        -- One-shot (2026-04-19) overflow-inventory cleanup.
        if migrateInventoryWipeV3(data) then
            print("[PlayerManager] Wiped stale overflow inventory for " .. player.Name .. " (InventoryWipeV3).")
        end

        playerDataCache[player.UserId] = data
        sessionStart[player.UserId] = os.clock()
        createLeaderstats(player, data)

        -- Assign one of Patrick's 4 manually-built bases (no runtime creation).
        local base = BaseRegistry.findAvailableBase()
        if base then
            BaseRegistry.attachPlayerToBase(player, base)
            restorePlacedBrainrots(base, data)
        else
            warn("[PlayerManager] No available manual base for " .. player.Name)
        end

        if GameConfig.DEBUG_MODE then
            print(
                "[PlayerManager] "
                    .. player.Name
                    .. " joined. Money: "
                    .. data.money
                    .. ", Rebirth: "
                    .. data.rebirthLevel
            )
        end
    end)

    -- Handle player leaving: save data and release the manual base (do NOT
    -- destroy — the base is Patrick's handmade model and persists between sessions).
    Players.PlayerRemoving:Connect(function(player: Player)
        PlayerManager.flushPlaytime(player)

        local data = playerDataCache[player.UserId]
        if data then
            saveData(player.UserId, data)
            playerDataCache[player.UserId] = nil
        end
        sessionStart[player.UserId] = nil

        BaseRegistry.detachPlayer(player)

        if GameConfig.DEBUG_MODE then
            print("[PlayerManager] " .. player.Name .. " left. Data saved.")
        end
    end)

    -- Save all players on server shutdown
    game:BindToClose(function()
        for _, player in ipairs(Players:GetPlayers()) do
            PlayerManager.flushPlaytime(player)
        end
        for userId, data in pairs(playerDataCache) do
            saveData(userId, data)
        end
    end)

    -- Auto-save loop (staggered to avoid DataStore throttling). Before each
    -- save we fold the session playtime into data.playtime so the persisted
    -- number reflects time played up to this moment.
    task.spawn(function()
        while true do
            task.wait(GameConfig.AUTO_SAVE_INTERVAL)
            for _, player in ipairs(Players:GetPlayers()) do
                PlayerManager.flushPlaytime(player)
            end
            for userId, data in pairs(playerDataCache) do
                saveData(userId, data)
                task.wait(1) -- stagger saves 1 second apart
            end
            if GameConfig.DEBUG_MODE then
                print("[PlayerManager] Auto-save complete for all players.")
            end
        end
    end)

    -- (Removed: the previous block tried to call `Players.PlayerAdded:Fire()`,
    --  which throws because :Fire() is only valid on BindableEvents, not on
    --  real RBXScriptSignals. In Studio Play, the local player's PlayerAdded
    --  event fires after server scripts load anyway, so this loop is not needed.)

    print("[PlayerManager] Initialized.")
end

return PlayerManager
