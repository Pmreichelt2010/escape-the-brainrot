--[[
	NPCBaseManager Module
	Spawns and manages NPC bases on the map using weighted random selection.

	Responsibilities:
	- Spawn initial NPC bases on server start
	- Periodically spawn new NPC bases up to the max limit
	- Track active NPC bases and handle despawn when emptied
	- Support event-driven base spawning (Gold Shower, etc.)
]]

local CollectionService = game:GetService("CollectionService")

local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
local NPCBaseData = require(game.ReplicatedStorage.Shared.NPCBaseData)
local Util = require(game.ReplicatedStorage.Shared.Util)

local BaseBuilder -- set in init()

local NPCBaseManager = {}

-- Active NPC bases: [baseModel] = { npcId, spawnIndex, isEmpty }
local activeBases = {}

-- ============================================================
-- PRIVATE FUNCTIONS
-- ============================================================

--- Build a weighted pool from NPCBaseData for random selection
local function buildSpawnPool(): { { npcId: string, weight: number } }
    local pool = {}
    for npcId, data in pairs(NPCBaseData) do
        table.insert(pool, {
            npcId = npcId,
            weight = data.spawnWeight,
        })
    end
    return pool
end

--- Find an available NPC spawn point
local function findAvailableNPCSpawn(): (Instance?, number?)
    local spawnPoints = game.Workspace:FindFirstChild("SpawnPoints")
    if not spawnPoints then
        return nil, nil
    end

    local points = {}
    for _, child in ipairs(spawnPoints:GetChildren()) do
        if CollectionService:HasTag(child, "NPCBaseSpawnPoint") then
            table.insert(points, child)
        end
    end

    table.sort(points, function(a, b)
        return a.Name < b.Name
    end)

    -- Find which spawn indices are occupied
    local occupiedIndices = {}
    for baseModel, info in pairs(activeBases) do
        if baseModel.Parent then -- still in workspace
            occupiedIndices[info.spawnIndex] = true
        end
    end

    for i, point in ipairs(points) do
        if not occupiedIndices[i] then
            return point, i
        end
    end

    return nil, nil
end

--- Count currently active (non-destroyed) NPC bases
local function countActiveBases(): number
    local count = 0
    for baseModel, _ in pairs(activeBases) do
        if baseModel.Parent then
            count = count + 1
        else
            -- Clean up destroyed references
            activeBases[baseModel] = nil
        end
    end
    return count
end

--- Check if an NPC base has been fully emptied of brainrots
local function isBaseEmpty(baseModel: Model): boolean
    local slotsFolder = baseModel:FindFirstChild("Slots")
    if not slotsFolder then
        return true
    end

    for _, slot in ipairs(slotsFolder:GetChildren()) do
        for _, child in ipairs(slot:GetChildren()) do
            if child:IsA("Model") and CollectionService:HasTag(child, "Brainrot") then
                return false
            end
        end
    end

    return true
end

--- Monitor an NPC base for when it becomes empty
local function monitorBase(baseModel: Model)
    task.spawn(function()
        while baseModel.Parent do
            task.wait(5) -- check every 5 seconds

            if isBaseEmpty(baseModel) then
                if GameConfig.DEBUG_MODE then
                    print(
                        "[NPCBaseManager] Base "
                            .. baseModel.Name
                            .. " emptied. Despawning in "
                            .. GameConfig.NPC_BASE_EMPTY_DESPAWN_DELAY
                            .. "s"
                    )
                end

                task.wait(GameConfig.NPC_BASE_EMPTY_DESPAWN_DELAY)

                -- Double-check it's still empty and still exists
                if baseModel.Parent and isBaseEmpty(baseModel) then
                    activeBases[baseModel] = nil
                    baseModel:Destroy()

                    if GameConfig.DEBUG_MODE then
                        print("[NPCBaseManager] Base despawned. Active: " .. countActiveBases())
                    end
                end

                return
            end
        end
    end)
end

-- ============================================================
-- PUBLIC API
-- ============================================================

--- Spawn a specific NPC base at a given spawn point
function NPCBaseManager.spawnBase(npcId: string, spawnPointIndex: number?): Model?
    local npcData = NPCBaseData[npcId]
    if not npcData then
        warn("[NPCBaseManager] Unknown NPC ID: " .. tostring(npcId))
        return nil
    end

    local spawnPoint, spawnIndex
    if spawnPointIndex then
        -- Use specific spawn point
        local spawnPoints = game.Workspace:FindFirstChild("SpawnPoints")
        if spawnPoints then
            local points = {}
            for _, child in ipairs(spawnPoints:GetChildren()) do
                if CollectionService:HasTag(child, "NPCBaseSpawnPoint") then
                    table.insert(points, child)
                end
            end
            table.sort(points, function(a, b)
                return a.Name < b.Name
            end)
            spawnPoint = points[spawnPointIndex]
            spawnIndex = spawnPointIndex
        end
    else
        spawnPoint, spawnIndex = findAvailableNPCSpawn()
    end

    if not spawnPoint or not spawnIndex then
        warn("[NPCBaseManager] No available NPC spawn point")
        return nil
    end

    local base = BaseBuilder.createNPCBase(npcData, spawnPoint.Position, spawnIndex)
    if base then
        activeBases[base] = {
            npcId = npcId,
            spawnIndex = spawnIndex,
            isEmpty = false,
        }
        monitorBase(base)

        if GameConfig.DEBUG_MODE then
            print(
                "[NPCBaseManager] Spawned "
                    .. npcData.displayName
                    .. " at index "
                    .. spawnIndex
                    .. ". Active: "
                    .. countActiveBases()
            )
        end
    end

    return base
end

--- Despawn a specific NPC base
function NPCBaseManager.despawnBase(baseModel: Model)
    activeBases[baseModel] = nil
    if baseModel.Parent then
        baseModel:Destroy()
    end
end

--- Get all active NPC base models
function NPCBaseManager.getActiveBases(): { Model }
    local result = {}
    for baseModel, _ in pairs(activeBases) do
        if baseModel.Parent then
            table.insert(result, baseModel)
        end
    end
    return result
end

--- Get the count of active NPC bases
function NPCBaseManager.getActiveCount(): number
    return countActiveBases()
end

-- ============================================================
-- INITIALIZATION
-- ============================================================

function NPCBaseManager.init()
    BaseBuilder = require(script.Parent.BaseBuilder)

    local spawnPool = buildSpawnPool()

    -- Spawn initial NPC bases (fill up to about half the max)
    local initialCount = math.min(math.ceil(GameConfig.MAX_SIMULTANEOUS_NPC_BASES / 2), #spawnPool)
    for _ = 1, initialCount do
        if countActiveBases() >= GameConfig.MAX_SIMULTANEOUS_NPC_BASES then
            break
        end

        local selected = Util.weightedRandom(spawnPool)
        if selected then
            NPCBaseManager.spawnBase(selected.npcId)
        end
    end

    -- Periodic spawn loop
    task.spawn(function()
        while true do
            task.wait(GameConfig.NPC_BASE_SPAWN_INTERVAL)

            if countActiveBases() < GameConfig.MAX_SIMULTANEOUS_NPC_BASES then
                local selected = Util.weightedRandom(spawnPool)
                if selected then
                    NPCBaseManager.spawnBase(selected.npcId)
                end
            end
        end
    end)

    print("[NPCBaseManager] Initialized with " .. countActiveBases() .. " NPC bases.")
end

return NPCBaseManager
