--[[
	BaseRegistry Module
	Scans the Workspace for the 4 manually-built "Base" models that Patrick
	placed in Studio, tags them with "PlayerBase", and generates 32 invisible
	slot parts per base (4 Floors x 8 slots) that the interaction system uses.

	The slot parts are unparented helpers — they live directly on the Floor
	parts so server (BaseSlotManager) and client (BaseSlotClient) can resolve
	them via CollectionService + attributes. Visually they are invisible;
	the player-facing markings are the painted fields on Patrick's Floor meshes.

	Ownership is stored as an attribute on the Base model and mirrored into a
	BaseConfig folder (for StealManager/older code that reads the folder).
]]

local CollectionService = game:GetService("CollectionService")

local BaseRegistry = {}

local SLOT_COLS = 4
local SLOT_ROWS = 2
local SLOTS_PER_FLOOR = SLOT_COLS * SLOT_ROWS
local FLOORS_PER_BASE = 4
local MARGIN_X_RATIO = 0.12
local MARGIN_Z_RATIO = 0.18

-- [userId] = Model of assigned base
local baseByPlayer: { [number]: Model } = {}

-- ============================================================
-- PRIVATE HELPERS
-- ============================================================

--- Find the BasePart inside a Floor that represents the walkable top surface.
--- Strategy: pick the BasePart with the largest XZ footprint — that's the
--- painted slab, not a small support pillar underneath. For Floors that are
--- themselves a single BasePart (e.g. MeshPart / UnionOperation), return it.
--- Skips markers from prior scans (BaseSlot_*) so re-scanning is idempotent.
local function findSurfaceBasePart(floor: Instance): BasePart?
    if floor:IsA("BasePart") then
        return floor
    end
    local best: BasePart? = nil
    local bestArea = 0
    for _, desc in ipairs(floor:GetDescendants()) do
        if desc:IsA("BasePart") and not desc.Name:match("^BaseSlot_") then
            local area = desc.Size.X * desc.Size.Z
            if area > bestArea then
                bestArea = area
                best = desc
            end
        end
    end
    return best
end

--- Remove any slot parts this function previously created (idempotent rescan).
local function clearExistingSlots(floor: Instance)
    for _, desc in ipairs(floor:GetDescendants()) do
        if desc:IsA("BasePart") and desc.Name:match("^BaseSlot_") then
            desc:Destroy()
        end
    end
end

--- Build 8 invisible slot parts centered on the visible top surface of a floor.
--- Works uniformly for Models (multi-part floors) and single BaseParts
--- (MeshPart / UnionOperation / Part). Uses world-axis-aligned grid, which
--- assumes the Floor is not rotated — matching how Patrick built the bases.
local function buildFloorSlots(floor: Instance, floorIndex: number)
    clearExistingSlots(floor)

    local surface = findSurfaceBasePart(floor)
    if not surface then
        return 0
    end

    local centerPos = surface.Position
    local size = surface.Size

    local marginX = size.X * MARGIN_X_RATIO
    local marginZ = size.Z * MARGIN_Z_RATIO
    local usableX = size.X - marginX * 2
    local usableZ = size.Z - marginZ * 2
    local stepX = usableX / (SLOT_COLS - 1)
    local stepZ = usableZ / (SLOT_ROWS - 1)

    local topY = centerPos.Y + size.Y * 0.5 + 0.05
    local originX = centerPos.X - usableX * 0.5
    local originZ = centerPos.Z - usableZ * 0.5

    local created = 0
    local slotIndex = 0
    for r = 1, SLOT_ROWS do
        for c = 1, SLOT_COLS do
            slotIndex = slotIndex + 1
            local worldPos = Vector3.new(originX + (c - 1) * stepX, topY, originZ + (r - 1) * stepZ)

            local marker = Instance.new("Part")
            marker.Name = "BaseSlot_F" .. floorIndex .. "_S" .. slotIndex
            marker.Size = Vector3.new(3, 0.1, 3)
            marker.CFrame = CFrame.new(worldPos)
            marker.Anchored = true
            marker.CanCollide = false
            marker.CanQuery = true
            marker.CanTouch = false
            marker.Transparency = 1
            marker.Massless = true
            marker:SetAttribute("FloorIndex", floorIndex)
            marker:SetAttribute("SlotIndex", slotIndex)
            marker.Parent = floor
            CollectionService:AddTag(marker, "BaseSlot")
            created = created + 1
        end
    end
    return created
end

--- Ensure a BaseConfig folder exists with the standard values (idempotent).
local function ensureBaseConfig(baseModel: Model)
    local config = baseModel:FindFirstChild("BaseConfig")
    if not config then
        config = Instance.new("Folder")
        config.Name = "BaseConfig"
        config.Parent = baseModel
    end

    if not config:FindFirstChild("OwnerUserId") then
        local v = Instance.new("IntValue")
        v.Name = "OwnerUserId"
        v.Value = 0
        v.Parent = config
    end

    if not config:FindFirstChild("IsOwnerOnline") then
        local v = Instance.new("BoolValue")
        v.Name = "IsOwnerOnline"
        v.Value = false
        v.Parent = config
    end
end

--- Iterate the numbered floors on a base ("Floor 1" .. "Floor 4").
local function forEachFloor(baseModel: Model, callback: (Instance, number) -> ())
    for i = 1, FLOORS_PER_BASE do
        local floor = baseModel:FindFirstChild("Floor " .. i)
        if floor then
            callback(floor, i)
        end
    end
end

-- ============================================================
-- PUBLIC API
-- ============================================================

--- Decide whether a Workspace child looks like a player-base model.
--- Accepts any Model that has at least one "Floor N" child (N in 1..4).
--- This tolerates models named "Base", "Base1", "Plot1", etc.
local function looksLikeBase(inst: Instance): boolean
    if not inst:IsA("Model") then
        return false
    end
    for i = 1, FLOORS_PER_BASE do
        if inst:FindFirstChild("Floor " .. i) then
            return true
        end
    end
    return false
end

--- Recursive search so Bases can live directly in Workspace OR inside a
--- grouping folder (e.g. Workspace.Bases.Base1).
local function collectBases(root: Instance, out: { Model }, depth: number)
    if depth > 4 then
        return
    end
    for _, child in ipairs(root:GetChildren()) do
        if looksLikeBase(child) then
            table.insert(out, child :: Model)
        elseif child:IsA("Folder") or (child:IsA("Model") and not looksLikeBase(child)) then
            collectBases(child, out, depth + 1)
        end
    end
end

--- Scan Workspace for player-base models, tag them, build slot parts.
--- Returns the list of base models found (sorted by name for stable order).
function BaseRegistry.scanAndInit(): { Model }
    local bases: { Model } = {}
    collectBases(game.Workspace, bases, 0)

    -- Stable ordering (so "first available" is deterministic across runs).
    table.sort(bases, function(a, b)
        if a.Name == b.Name then
            return a:GetFullName() < b:GetFullName()
        end
        return a.Name < b.Name
    end)

    local totalSlots = 0
    for _, base in ipairs(bases) do
        CollectionService:AddTag(base, "PlayerBase")
        ensureBaseConfig(base)

        local floorsFound = 0
        forEachFloor(base, function(floor, floorIndex)
            floorsFound = floorsFound + 1
            totalSlots = totalSlots + buildFloorSlots(floor, floorIndex)
        end)

        print(string.format("[BaseRegistry]   - %s  (%d floors)", base:GetFullName(), floorsFound))
    end

    if #bases == 0 then
        warn(
            "[BaseRegistry] No bases found! Make sure each base Model in Workspace has children named exactly 'Floor 1', 'Floor 2', 'Floor 3', 'Floor 4'."
        )
    end

    print(string.format("[BaseRegistry] Found %d bases, created %d slots total.", #bases, totalSlots))
    return bases
end

--- Find the first base with no owner assigned (OwnerUserId == 0 / missing).
function BaseRegistry.findAvailableBase(): Model?
    for _, base in ipairs(CollectionService:GetTagged("PlayerBase")) do
        if base:IsA("Model") and base.Name == "Base" then
            local ownerAttr = base:GetAttribute("OwnerUserId")
            if not ownerAttr or ownerAttr == 0 then
                return base
            end
        end
    end
    return nil
end

--- Claim a base for a player. Writes OwnerUserId attribute + BaseConfig.
function BaseRegistry.attachPlayerToBase(player: Player, baseModel: Model)
    ensureBaseConfig(baseModel)
    baseModel:SetAttribute("OwnerUserId", player.UserId)

    local config = baseModel:FindFirstChild("BaseConfig")
    if config then
        local ownerValue = config:FindFirstChild("OwnerUserId")
        if ownerValue then
            ownerValue.Value = player.UserId
        end
        local isOnline = config:FindFirstChild("IsOwnerOnline")
        if isOnline then
            isOnline.Value = true
        end
    end

    baseByPlayer[player.UserId] = baseModel
end

--- Release a base (player left). Keeps the model, clears ownership.
function BaseRegistry.detachPlayer(player: Player)
    local baseModel = baseByPlayer[player.UserId]
    baseByPlayer[player.UserId] = nil
    if not baseModel or not baseModel.Parent then
        return
    end

    baseModel:SetAttribute("OwnerUserId", 0)

    local config = baseModel:FindFirstChild("BaseConfig")
    if config then
        local ownerValue = config:FindFirstChild("OwnerUserId")
        if ownerValue then
            ownerValue.Value = 0
        end
        local isOnline = config:FindFirstChild("IsOwnerOnline")
        if isOnline then
            isOnline.Value = false
        end
    end

    -- Clear any brainrot models placed on the base so the next owner starts clean.
    -- (Persistence means the previous owner's placements are still saved and
    --  will be restored when they rejoin — possibly to a different base.)
    forEachFloor(baseModel, function(floor, _floorIndex)
        for _, slotMarker in ipairs(floor:GetChildren()) do
            if slotMarker:IsA("BasePart") and slotMarker.Name:match("^BaseSlot_") then
                for _, grandchild in ipairs(slotMarker:GetChildren()) do
                    if grandchild:IsA("Model") and CollectionService:HasTag(grandchild, "Brainrot") then
                        grandchild:Destroy()
                    end
                end
            end
        end
    end)
end

--- Return the base assigned to a player, or nil.
function BaseRegistry.getBaseForPlayer(player: Player): Model?
    return baseByPlayer[player.UserId]
end

--- Resolve a Floor instance on a base by 1-indexed floor number.
function BaseRegistry.getFloor(baseModel: Model, floorIndex: number): Instance?
    return baseModel:FindFirstChild("Floor " .. floorIndex)
end

--- Resolve the slot Part on a base by (floor, slot).
function BaseRegistry.getSlotPart(baseModel: Model, floorIndex: number, slotIndex: number): BasePart?
    local floor = BaseRegistry.getFloor(baseModel, floorIndex)
    if not floor then
        return nil
    end
    for _, child in ipairs(floor:GetChildren()) do
        if child:IsA("BasePart") and child:GetAttribute("SlotIndex") == slotIndex then
            return child
        end
    end
    return nil
end

return BaseRegistry
