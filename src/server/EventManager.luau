--[[
	EventManager Module
	Manages server-wide events: Gold Shower, Exclusive Spawn, Celestial Spawn.

	Events can be triggered by AdminManager or scheduled timers.
	Each event spawns special NPC bases and notifies all clients.
]]

local Players = game:GetService("Players")

local EventData = require(game.ReplicatedStorage.Shared.EventData)
local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)

local Remotes = game.ReplicatedStorage.Remotes

local NPCBaseManager -- set in init()
local BaseBuilder -- set in init()

local EventManager = {}

-- ============================================================
-- STATE
-- ============================================================

local activeEvent = nil -- { eventId, eventData, endTime, spawnedBases }

-- ============================================================
-- PUBLIC API
-- ============================================================

--- Start a server-wide event
function EventManager.startEvent(eventId: string)
    if activeEvent then
        warn("[EventManager] Event already active: " .. activeEvent.eventId)
        return false
    end

    local eventInfo = EventData[eventId]
    if not eventInfo then
        warn("[EventManager] Unknown event: " .. tostring(eventId))
        return false
    end

    local spawnedBases = {}

    -- Spawn special NPC bases for this event
    if eventInfo.npcBasesToSpawn and eventInfo.npcBasesToSpawn > 0 then
        for i = 1, eventInfo.npcBasesToSpawn do
            -- Create a temporary NPC data from event config
            local brainrots = {}
            for _, name in ipairs(eventInfo.brainrotPool) do
                table.insert(brainrots, name)
            end

            local tempNPCData = {
                displayName = eventInfo.name .. " Base #" .. i,
                color = eventInfo.baseColor or Color3.fromRGB(255, 215, 0),
                brainrots = brainrots,
                spawnWeight = 1,
                tier = "Event",
                respawnTime = 9999, -- events don't respawn normally
            }

            -- Find an NPC spawn point and create the base directly via BaseBuilder
            local CollectionService = game:GetService("CollectionService")
            local spawnPoints = game.Workspace:FindFirstChild("SpawnPoints")
            if spawnPoints then
                local points = {}
                for _, child in ipairs(spawnPoints:GetChildren()) do
                    if CollectionService:HasTag(child, "NPCBaseSpawnPoint") then
                        table.insert(points, child)
                    end
                end

                -- Find an unoccupied point
                for _, point in ipairs(points) do
                    local occupied = false
                    local npcBases = game.Workspace:FindFirstChild("NPCBases")
                    if npcBases then
                        for _, base in ipairs(npcBases:GetChildren()) do
                            local bp = base:FindFirstChild("BasePlate")
                            if bp and (bp.Position - point.Position).Magnitude < 5 then
                                occupied = true
                                break
                            end
                        end
                    end

                    if not occupied then
                        local base = BaseBuilder.createNPCBase(tempNPCData, point.Position, i)
                        if base then
                            table.insert(spawnedBases, base)
                        end
                        break
                    end
                end
            end
        end
    end

    activeEvent = {
        eventId = eventId,
        eventData = eventInfo,
        endTime = tick() + eventInfo.duration,
        spawnedBases = spawnedBases,
    }

    -- Notify all clients
    for _, p in ipairs(Players:GetPlayers()) do
        Remotes.EventStarted:FireClient(p, eventInfo.name, eventInfo.announcement)
    end

    -- Auto-end timer
    task.delay(eventInfo.duration, function()
        EventManager.endEvent()
    end)

    if GameConfig.DEBUG_MODE then
        print("[EventManager] Started event: " .. eventInfo.name .. " (" .. eventInfo.duration .. "s)")
    end

    return true
end

--- End the currently active event
function EventManager.endEvent()
    if not activeEvent then
        return
    end

    local eventInfo = activeEvent.eventData

    -- Clean up event bases (unless noRespawn bases were already looted)
    for _, base in ipairs(activeEvent.spawnedBases) do
        if base.Parent then
            base:Destroy()
        end
    end

    -- Notify all clients
    for _, p in ipairs(Players:GetPlayers()) do
        Remotes.EventEnded:FireClient(p, eventInfo.name)
    end

    if GameConfig.DEBUG_MODE then
        print("[EventManager] Ended event: " .. eventInfo.name)
    end

    activeEvent = nil
end

--- Get the currently active event info (or nil)
function EventManager.getActiveEvent()
    return activeEvent
end

--- Check if an event is currently active
function EventManager.isEventActive(): boolean
    return activeEvent ~= nil
end

-- ============================================================
-- INITIALIZATION
-- ============================================================

function EventManager.init()
    NPCBaseManager = require(script.Parent.NPCBaseManager)
    BaseBuilder = require(script.Parent.BaseBuilder)

    print("[EventManager] Initialized.")
end

return EventManager
