--[[
	BaseBuilder Module
	Creates player bases, NPC bases, and brainrot models in the workspace.

	Player bases (per spec):
	- Flat rectangular grey platform derived from BaseLayout
	- NO walls / borders — players walk on freely
	- Exactly 8 fixed slots arranged in a 2x4 grid on the surface
	- Ownership recorded via BaseConfig.OwnerUserId
]]

local CollectionService = game:GetService("CollectionService")

local BaseLayout = require(game.ReplicatedStorage.Shared.BaseLayout)
local BrainrotData = require(game.ReplicatedStorage.Shared.BrainrotData)
local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
local RarityConfig = require(game.ReplicatedStorage.Shared.RarityConfig)
local Util = require(game.ReplicatedStorage.Shared.Util)

local BaseBuilder = {}

-- ============================================================
-- PRIVATE HELPERS
-- ============================================================

local function createBillboardLabel(parent: Instance, text: string, color: Color3, size: UDim2?, studOffset: Vector3?)
    local billboard = Instance.new("BillboardGui")
    billboard.Name = "Label"
    billboard.Size = size or UDim2.new(4, 0, 1.5, 0)
    billboard.StudsOffset = studOffset or Vector3.new(0, 3, 0)
    billboard.AlwaysOnTop = false
    billboard.MaxDistance = 60

    local label = Instance.new("TextLabel")
    label.Name = "Text"
    label.Size = UDim2.new(1, 0, 1, 0)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = color
    label.TextScaled = true
    label.Font = Enum.Font.GothamBold
    label.Parent = billboard

    billboard.Parent = parent
    return billboard
end

--- Create the 8 fixed slot markers on a player base, positioned in a 2x4 grid.
local function createPlayerBaseSlots(baseModel: Model, baseCenter: Vector3)
    local slotsFolder = Instance.new("Folder")
    slotsFolder.Name = "Slots"
    slotsFolder.Parent = baseModel

    local slotPositions = BaseLayout.getSlotPositions(baseCenter)
    for i, pos in ipairs(slotPositions) do
        local marker = Instance.new("Part")
        marker.Name = "Slot_" .. i
        marker.Size = Vector3.new(3, 0.2, 3)
        marker.Anchored = true
        marker.CanCollide = false
        marker.Transparency = 1
        marker.Position = pos + Vector3.new(0, 0.2, 0)
        marker:SetAttribute("SlotIndex", i)
        marker.Parent = slotsFolder

        CollectionService:AddTag(marker, "BaseSlot")
    end
end

--- Legacy helper retained for NPC bases — keeps the prior single-row layout.
local function createNPCBaseSlots(baseModel: Model, numSlots: number, plateSize: number)
    local slotsFolder = Instance.new("Folder")
    slotsFolder.Name = "Slots"
    slotsFolder.Parent = baseModel

    local basePlate = baseModel:FindFirstChild("BasePlate")
    if not basePlate then
        return
    end

    local basePos = basePlate.Position
    local spacing = plateSize / (numSlots + 1)

    for i = 1, numSlots do
        local marker = Instance.new("Part")
        marker.Name = "Slot_" .. i
        marker.Size = Vector3.new(2, 0.2, 2)
        marker.Anchored = true
        marker.CanCollide = false
        marker.Transparency = 1

        local offsetX = (i - (numSlots + 1) / 2) * spacing
        marker.Position = basePos + Vector3.new(offsetX, 0.6, 0)
        marker.Parent = slotsFolder

        createBillboardLabel(
            marker,
            "Slot " .. i,
            Color3.fromRGB(200, 200, 200),
            UDim2.new(2, 0, 0.8, 0),
            Vector3.new(0, 1.5, 0)
        )
    end
end

-- ============================================================
-- PUBLIC API
-- ============================================================

--- Create a brainrot model (colored sphere with name label)
function BaseBuilder.createBrainrotModel(brainrotName: string, position: Vector3): Model?
    local brainrotInfo = BrainrotData[brainrotName]
    if not brainrotInfo then
        return nil
    end

    local rarityInfo = RarityConfig[brainrotInfo.rarity]
    if not rarityInfo then
        return nil
    end

    local model = Instance.new("Model")
    model.Name = brainrotName

    local sphere = Instance.new("Part")
    sphere.Name = "Body"
    sphere.Shape = Enum.PartType.Ball
    sphere.Size = Vector3.new(3, 3, 3)
    sphere.Anchored = true
    sphere.CanCollide = false
    sphere.Color = brainrotInfo.placeholderColor
    sphere.Material = Enum.Material.SmoothPlastic
    sphere.Position = position
    sphere.Parent = model

    model.PrimaryPart = sphere

    CollectionService:AddTag(model, "Brainrot")

    local labelText = brainrotName
        .. "\n["
        .. brainrotInfo.rarity
        .. "] "
        .. Util.formatMoney(brainrotInfo.incomePerSec)
        .. "/s"
    createBillboardLabel(sphere, labelText, rarityInfo.color, UDim2.new(5, 0, 2, 0), Vector3.new(0, 3, 0))

    sphere:SetAttribute("BrainrotName", brainrotName)
    sphere:SetAttribute("Rarity", brainrotInfo.rarity)
    sphere:SetAttribute("IncomePerSec", brainrotInfo.incomePerSec)
    sphere:SetAttribute("StealCostType", brainrotInfo.stealCostType)
    sphere:SetAttribute("StealCost", brainrotInfo.stealCost)

    return model
end

--- Resolve the slot Part on a base at (floorIndex, slotIndex). Returns nil if
--- the base is a legacy NPC base (no "Floor N" children).
local function resolveFloorSlot(baseModel: Model, floorIndex: number, slotIndex: number): BasePart?
    local floor = baseModel:FindFirstChild("Floor " .. floorIndex)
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

--- Resolve a legacy NPC-base slot Part (Slots folder + Slot_<n>).
local function resolveLegacyNPCSlot(baseModel: Model, slotIndex: number): BasePart?
    local slotsFolder = baseModel:FindFirstChild("Slots")
    if not slotsFolder then
        return nil
    end
    local slot = slotsFolder:FindFirstChild("Slot_" .. slotIndex)
    if slot and slot:IsA("BasePart") then
        return slot
    end
    return nil
end

--- Place a brainrot model into a base slot.
--- Call shapes:
---   Manual player base: placeBrainrotInBase(base, name, floorIndex, slotIndex)
---   Legacy NPC base:    placeBrainrotInBase(base, name, slotIndex)
function BaseBuilder.placeBrainrotInBase(
    baseModel: Model,
    brainrotName: string,
    floorIndex: number,
    slotIndex: number?
): Model?
    local slotMarker: BasePart?
    local resolvedFloor: number? = nil
    local resolvedSlot: number

    if slotIndex ~= nil then
        -- 4-arg form: manual player base (Floor + Slot)
        slotMarker = resolveFloorSlot(baseModel, floorIndex, slotIndex)
        resolvedFloor = floorIndex
        resolvedSlot = slotIndex
    else
        -- 3-arg form: legacy NPC base (flat slot index in Slots folder)
        slotMarker = resolveLegacyNPCSlot(baseModel, floorIndex)
        resolvedSlot = floorIndex
    end

    if not slotMarker then
        return nil
    end

    for _, child in ipairs(slotMarker:GetChildren()) do
        if child:IsA("Model") and CollectionService:HasTag(child, "Brainrot") then
            child:Destroy()
        end
    end

    local brainrotModel = BaseBuilder.createBrainrotModel(brainrotName, slotMarker.Position + Vector3.new(0, 2, 0))
    if brainrotModel then
        local body = brainrotModel.PrimaryPart
        if body then
            body:SetAttribute("BaseModel", baseModel.Name)
            body:SetAttribute("SlotIndex", resolvedSlot)
            if resolvedFloor then
                body:SetAttribute("FloorIndex", resolvedFloor)
            end
        end
        brainrotModel.Parent = slotMarker
    end

    return brainrotModel
end

--- Remove a brainrot from a base slot.
--- Call shapes:
---   Manual player base: removeBrainrotFromBase(base, floorIndex, slotIndex)
---   Legacy NPC base:    removeBrainrotFromBase(base, slotIndex)
function BaseBuilder.removeBrainrotFromBase(baseModel: Model, floorIndex: number, slotIndex: number?)
    local slotMarker: BasePart?
    if slotIndex ~= nil then
        slotMarker = resolveFloorSlot(baseModel, floorIndex, slotIndex)
    else
        slotMarker = resolveLegacyNPCSlot(baseModel, floorIndex)
    end
    if not slotMarker then
        return
    end

    for _, child in ipairs(slotMarker:GetChildren()) do
        if child:IsA("Model") and CollectionService:HasTag(child, "Brainrot") then
            child:Destroy()
        end
    end
end

--- Create a player base model at the given position
function BaseBuilder.createPlayerBase(
    player: Player,
    position: Vector3,
    _rebirthLevel: number,
    spawnIndex: number
): Model?
    local activeBases = game.Workspace:FindFirstChild("ActiveBases")
    if not activeBases then
        return nil
    end

    local size = BaseLayout.getBaseSize()

    local baseModel = Instance.new("Model")
    baseModel.Name = player.Name .. "_Base"

    -- Flat rectangular grey platform (no walls, no name sign)
    local basePlate = Instance.new("Part")
    basePlate.Name = "BasePlate"
    basePlate.Size = size
    basePlate.Anchored = true
    basePlate.Position = position
    basePlate.Color = Color3.fromRGB(130, 130, 130)
    basePlate.Material = Enum.Material.SmoothPlastic
    basePlate.TopSurface = Enum.SurfaceType.Smooth
    basePlate.BottomSurface = Enum.SurfaceType.Smooth
    basePlate.Parent = baseModel

    baseModel.PrimaryPart = basePlate
    baseModel:SetAttribute("OwnerUserId", player.UserId)

    -- Walk-on ramps: the plate top sits a few studs above ground, so without
    -- a ramp the player would have to jump. Two wedge ramps (front/left) give
    -- free walking access without adding any walls.
    do
        local topY = position.Y + size.Y * 0.5
        local rampHeight = topY -- height above ground (ground ~= y 0)
        local rampLength = math.max(rampHeight * 2.5, 4) -- shallow slope

        -- Front ramp (−Z side), full base width
        local rampFront = Instance.new("WedgePart")
        rampFront.Name = "Ramp_Front"
        rampFront.Size = Vector3.new(size.X, rampHeight, rampLength)
        rampFront.Anchored = true
        rampFront.CanCollide = true
        rampFront.Color = Color3.fromRGB(130, 130, 130)
        rampFront.Material = Enum.Material.SmoothPlastic
        rampFront.CFrame = CFrame.new(position.X, rampHeight * 0.5, position.Z - size.Z * 0.5 - rampLength * 0.5)
            * CFrame.Angles(0, math.rad(180), 0)
        rampFront.Parent = baseModel

        -- Left ramp (−X side), full base depth, perpendicular
        local rampLeft = Instance.new("WedgePart")
        rampLeft.Name = "Ramp_Left"
        rampLeft.Size = Vector3.new(size.Z, rampHeight, rampLength)
        rampLeft.Anchored = true
        rampLeft.CanCollide = true
        rampLeft.Color = Color3.fromRGB(130, 130, 130)
        rampLeft.Material = Enum.Material.SmoothPlastic
        rampLeft.CFrame = CFrame.new(position.X - size.X * 0.5 - rampLength * 0.5, rampHeight * 0.5, position.Z)
            * CFrame.Angles(0, math.rad(90), 0)
        rampLeft.Parent = baseModel
    end

    -- BaseConfig metadata (kept for compatibility with StealManager etc.)
    local config = Instance.new("Folder")
    config.Name = "BaseConfig"

    local ownerUserId = Instance.new("IntValue")
    ownerUserId.Name = "OwnerUserId"
    ownerUserId.Value = player.UserId
    ownerUserId.Parent = config

    local rebirthValue = Instance.new("IntValue")
    rebirthValue.Name = "RebirthLevel"
    rebirthValue.Value = _rebirthLevel
    rebirthValue.Parent = config

    local isOnline = Instance.new("BoolValue")
    isOnline.Name = "IsOwnerOnline"
    isOnline.Value = true
    isOnline.Parent = config

    local spawnIdx = Instance.new("IntValue")
    spawnIdx.Name = "SpawnIndex"
    spawnIdx.Value = spawnIndex
    spawnIdx.Parent = config

    config.Parent = baseModel

    CollectionService:AddTag(baseModel, "PlayerBase")

    -- 8 fixed slots in a 2x4 grid
    createPlayerBaseSlots(baseModel, position)

    baseModel.Parent = activeBases
    return baseModel
end

--- Create an NPC base model
function BaseBuilder.createNPCBase(npcData, spawnPosition: Vector3, spawnIndex: number): Model?
    local npcBases = game.Workspace:FindFirstChild("NPCBases")
    if not npcBases then
        return nil
    end

    local plateSize = GameConfig.BASE_PLATE_SIZE
    local numSlots = #npcData.brainrots

    local baseModel = Instance.new("Model")
    baseModel.Name = "NPCBase_" .. npcData.displayName

    local basePlate = Instance.new("Part")
    basePlate.Name = "BasePlate"
    basePlate.Size = Vector3.new(plateSize, 1, plateSize)
    basePlate.Anchored = true
    basePlate.Position = spawnPosition
    basePlate.Color = npcData.color
    basePlate.Material = Enum.Material.SmoothPlastic
    basePlate.Parent = baseModel

    baseModel.PrimaryPart = basePlate

    local wallHeight = 3
    local wallThickness = 0.5
    local wallPositions = {
        {
            pos = Vector3.new(0, wallHeight / 2 + 0.5, plateSize / 2),
            size = Vector3.new(plateSize, wallHeight, wallThickness),
        },
        {
            pos = Vector3.new(0, wallHeight / 2 + 0.5, -plateSize / 2),
            size = Vector3.new(plateSize, wallHeight, wallThickness),
        },
        {
            pos = Vector3.new(plateSize / 2, wallHeight / 2 + 0.5, 0),
            size = Vector3.new(wallThickness, wallHeight, plateSize),
        },
        {
            pos = Vector3.new(-plateSize / 2, wallHeight / 2 + 0.5, 0),
            size = Vector3.new(wallThickness, wallHeight, plateSize),
        },
    }

    for i, wallData in ipairs(wallPositions) do
        local wall = Instance.new("Part")
        wall.Name = "Wall_" .. i
        wall.Size = wallData.size
        wall.Anchored = true
        wall.Position = spawnPosition + wallData.pos
        wall.Color = npcData.color
        wall.Material = Enum.Material.SmoothPlastic
        wall.Transparency = 0.4
        wall.Parent = baseModel
    end

    createBillboardLabel(
        basePlate,
        npcData.displayName .. " [" .. npcData.tier .. "]",
        npcData.color,
        UDim2.new(6, 0, 1.5, 0),
        Vector3.new(0, 5, 0)
    )

    local config = Instance.new("Folder")
    config.Name = "BaseConfig"

    local isNPC = Instance.new("BoolValue")
    isNPC.Name = "IsNPC"
    isNPC.Value = true
    isNPC.Parent = config

    local npcId = Instance.new("StringValue")
    npcId.Name = "NPCId"
    npcId.Value = npcData.displayName
    npcId.Parent = config

    local tier = Instance.new("StringValue")
    tier.Name = "Tier"
    tier.Value = npcData.tier
    tier.Parent = config

    local spawnIdx = Instance.new("IntValue")
    spawnIdx.Name = "SpawnIndex"
    spawnIdx.Value = spawnIndex
    spawnIdx.Parent = config

    local isOnline = Instance.new("BoolValue")
    isOnline.Name = "IsOwnerOnline"
    isOnline.Value = true
    isOnline.Parent = config

    config.Parent = baseModel

    createNPCBaseSlots(baseModel, numSlots, plateSize)

    for slotIndex, brainrotName in ipairs(npcData.brainrots) do
        BaseBuilder.placeBrainrotInBase(baseModel, brainrotName, slotIndex)
    end

    CollectionService:AddTag(baseModel, "NPCBase")

    baseModel.Parent = npcBases
    return baseModel
end

--- Player bases always have 8 slots; this is now a no-op, kept for callers.
function BaseBuilder.expandBase(_baseModel: Model, _newTotalSlots: number) end

print("[BaseBuilder] Loaded.")

return BaseBuilder
