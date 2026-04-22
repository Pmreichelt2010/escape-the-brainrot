--[[
	MapSetup Module
	Creates the entire map geometry at runtime: central pathway, zone signs,
	player base spawn points, NPC base spawn points, sell/gear stands,
	lucky block spawn points, ancient portal, and decorations.

	All positions are defined in CONFIG tables at the top for easy tuning.
]]

local CollectionService = game:GetService("CollectionService")

local BaseLayout = require(game.ReplicatedStorage.Shared.BaseLayout)

local MapSetup = {}

-- ============================================================
-- POSITION / LAYOUT CONFIG
-- ============================================================

-- The map is oriented along the Z axis: spawn at Z=0, Ancient Portal at Z=-300
-- Player bases line up along both sides of a central pathway.
-- Zones progress from Easy (near spawn) to Ancient (far end).

local PATH_LENGTH = 300
local PATH_WIDTH = 10
local PATH_Y = 0.5

-- Player base spawn points: computed from BaseLayout as a clean 4x2 grid
-- using the two reference corner coordinates defined in GameConfig.
local PLAYER_SPAWN_POINTS = {}
for i = 1, BaseLayout.getBaseCount() do
    PLAYER_SPAWN_POINTS[i] = {
        name = "BaseSpawn_" .. i,
        pos = BaseLayout.getCenterForIndex(i),
    }
end

-- NPC base spawn points: spread across zones
local NPC_SPAWN_POINTS = {
    { name = "NPCSpawn_Easy_1", pos = Vector3.new(-50, 1, -20) },
    { name = "NPCSpawn_Easy_2", pos = Vector3.new(50, 1, -20) },
    { name = "NPCSpawn_Medium_1", pos = Vector3.new(-50, 1, -60) },
    { name = "NPCSpawn_Normal_1", pos = Vector3.new(50, 1, -100) },
    { name = "NPCSpawn_Hard_1", pos = Vector3.new(-50, 1, -140) },
    { name = "NPCSpawn_Ultimate_1", pos = Vector3.new(50, 1, -180) },
    { name = "NPCSpawn_Insane_1", pos = Vector3.new(-50, 1, -220) },
    { name = "NPCSpawn_Nightmare_1", pos = Vector3.new(50, 1, -250) },
    { name = "NPCSpawn_Ancient_1", pos = Vector3.new(-50, 1, -280) },
    { name = "NPCSpawn_Ancient_2", pos = Vector3.new(50, 1, -280) },
}

-- Zone signs along the pathway
local ZONE_SIGNS = {
    { name = "Easy", pos = Vector3.new(0, 5, -5), color = Color3.fromRGB(100, 255, 100) },
    { name = "Medium", pos = Vector3.new(0, 5, -40), color = Color3.fromRGB(255, 255, 100) },
    { name = "Normal", pos = Vector3.new(0, 5, -80), color = Color3.fromRGB(100, 180, 255) },
    { name = "Hard", pos = Vector3.new(0, 5, -120), color = Color3.fromRGB(255, 165, 0) },
    { name = "Ultimate", pos = Vector3.new(0, 5, -160), color = Color3.fromRGB(255, 80, 80) },
    { name = "Insane", pos = Vector3.new(0, 5, -200), color = Color3.fromRGB(180, 0, 0) },
    { name = "Nightmare", pos = Vector3.new(0, 5, -240), color = Color3.fromRGB(100, 0, 100) },
    { name = "Ancient", pos = Vector3.new(0, 5, -280), color = Color3.fromRGB(220, 0, 180) },
}

-- Gears stand position
local GEARS_STAND_POS = Vector3.new(73.99, 2.99, 16.33)

-- Upgrade shop stand (new area, red themed)
local UPGRADE_STAND_POS = Vector3.new(0, 1, 40)

-- Teleport landing points (invisible anchors, slightly in front of each stand)
-- Z offset of -5 places the player just outside the platform edge (facing the stand)
local TELEPORT_POINTS = {
    { name = "SpawnTeleportPoint", pos = Vector3.new(0, 4, 5) },
    { name = "GearsTeleportPoint", pos = Vector3.new(73.99, 5.99, 11.33) },
}

-- Lucky block spawn positions
local LUCKY_BLOCK_SPAWNS = {
    { name = "LuckyBlockSpawn_1", pos = Vector3.new(-25, 1, -150) },
    { name = "LuckyBlockSpawn_2", pos = Vector3.new(25, 1, -200) },
}

-- Ancient portal at the far end
local PORTAL_POS = Vector3.new(0, 1, -305)

-- ============================================================
-- PRIVATE HELPERS
-- ============================================================

--- Create a BillboardGui sign on a part (guards against duplicates)
local function addBillboard(parent: Instance, text: string, color: Color3, size: UDim2?, studOffset: Vector3?)
    -- Guard: skip if this parent already has a billboard (e.g. from Rojo static content)
    local existing = parent:FindFirstChild("Sign")
    if existing then
        return existing
    end

    local billboard = Instance.new("BillboardGui")
    billboard.Name = "Sign"
    billboard.Size = size or UDim2.new(6, 0, 2, 0)
    billboard.StudsOffset = studOffset or Vector3.new(0, 3, 0)
    billboard.AlwaysOnTop = false
    billboard.MaxDistance = 100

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

--- Create a simple anchored part (guards against duplicates from Rojo sync)
local function createPart(
    name: string,
    size: Vector3,
    position: Vector3,
    color: Color3,
    material: Enum.Material?,
    parent: Instance
): Part
    -- Guard: reuse existing part if already present (e.g. from Rojo-synced static content)
    local existing = parent:FindFirstChild(name)
    if existing and existing:IsA("BasePart") then
        return existing
    end

    local part = Instance.new("Part")
    part.Name = name
    part.Size = size
    part.Position = position
    part.Anchored = true
    part.Color = color
    part.Material = material or Enum.Material.SmoothPlastic
    part.Parent = parent
    return part
end

-- ============================================================
-- MAP BUILDING
-- ============================================================

local function buildCentralPath(decorations: Folder)
    -- Main pathway from spawn to Ancient Portal
    createPart(
        "CentralPath",
        Vector3.new(PATH_WIDTH, 0.5, PATH_LENGTH),
        Vector3.new(0, PATH_Y, -PATH_LENGTH / 2),
        Color3.fromRGB(120, 100, 140),
        Enum.Material.Slate,
        decorations
    )
end

local function buildPlayerSpawnPoints(spawnPointsFolder: Folder)
    for _, spData in ipairs(PLAYER_SPAWN_POINTS) do
        local existing = spawnPointsFolder:FindFirstChild(spData.name)
        if existing then
            CollectionService:AddTag(existing, "PlayerBaseSpawn")
            continue
        end
        local marker = Instance.new("Part")
        marker.Name = spData.name
        marker.Size = Vector3.new(2, 0.1, 2)
        marker.Position = spData.pos
        marker.Anchored = true
        marker.Transparency = 1 -- invisible markers
        marker.CanCollide = false
        marker.Parent = spawnPointsFolder
        CollectionService:AddTag(marker, "PlayerBaseSpawn")
    end
end

local function buildNPCSpawnPoints(spawnPointsFolder: Folder)
    for _, spData in ipairs(NPC_SPAWN_POINTS) do
        local existing = spawnPointsFolder:FindFirstChild(spData.name)
        if existing then
            CollectionService:AddTag(existing, "NPCBaseSpawnPoint")
            continue
        end
        local marker = Instance.new("Part")
        marker.Name = spData.name
        marker.Size = Vector3.new(2, 0.1, 2)
        marker.Position = spData.pos
        marker.Anchored = true
        marker.Transparency = 1
        marker.CanCollide = false
        marker.Parent = spawnPointsFolder
        CollectionService:AddTag(marker, "NPCBaseSpawnPoint")
    end
end

local function buildZoneSigns(decorations: Folder)
    for _, zoneData in ipairs(ZONE_SIGNS) do
        local signPost = createPart(
            "ZoneSign_" .. zoneData.name,
            Vector3.new(0.5, 6, 0.5),
            zoneData.pos,
            Color3.fromRGB(60, 60, 60),
            Enum.Material.Metal,
            decorations
        )
        addBillboard(
            signPost,
            "== " .. string.upper(zoneData.name) .. " ZONE ==",
            zoneData.color,
            UDim2.new(8, 0, 2, 0),
            Vector3.new(0, 4, 0)
        )
    end
end

local function buildGearsStand(shopsFolder: Folder)
    -- Platform
    local platform = createPart(
        "GearsStand_Platform",
        Vector3.new(10, 0.5, 8),
        GEARS_STAND_POS,
        Color3.fromRGB(80, 180, 80),
        Enum.Material.SmoothPlastic,
        shopsFolder
    )

    -- Roof (blue/white striped)
    createPart(
        "GearsStand_Roof_Green",
        Vector3.new(10, 0.3, 4),
        GEARS_STAND_POS + Vector3.new(0, 5, -2),
        Color3.fromRGB(60, 200, 60),
        Enum.Material.SmoothPlastic,
        shopsFolder
    )
    createPart(
        "GearsStand_Roof_White",
        Vector3.new(10, 0.3, 4),
        GEARS_STAND_POS + Vector3.new(0, 5, 2),
        Color3.fromRGB(240, 240, 240),
        Enum.Material.SmoothPlastic,
        shopsFolder
    )

    -- Pillars
    createPart(
        "GearsStand_Pillar1",
        Vector3.new(0.5, 5, 0.5),
        GEARS_STAND_POS + Vector3.new(-4.5, 2.5, -3.5),
        Color3.fromRGB(100, 100, 100),
        Enum.Material.Metal,
        shopsFolder
    )
    createPart(
        "GearsStand_Pillar2",
        Vector3.new(0.5, 5, 0.5),
        GEARS_STAND_POS + Vector3.new(4.5, 2.5, -3.5),
        Color3.fromRGB(100, 100, 100),
        Enum.Material.Metal,
        shopsFolder
    )
    createPart(
        "GearsStand_Pillar3",
        Vector3.new(0.5, 5, 0.5),
        GEARS_STAND_POS + Vector3.new(-4.5, 2.5, 3.5),
        Color3.fromRGB(100, 100, 100),
        Enum.Material.Metal,
        shopsFolder
    )
    createPart(
        "GearsStand_Pillar4",
        Vector3.new(0.5, 5, 0.5),
        GEARS_STAND_POS + Vector3.new(4.5, 2.5, 3.5),
        Color3.fromRGB(100, 100, 100),
        Enum.Material.Metal,
        shopsFolder
    )

    -- Red glowing ring around the stand (a flat neon cylinder sitting on floor)
    if not shopsFolder:FindFirstChild("GearsStand_RedRing") then
        local ring = Instance.new("Part")
        ring.Name = "GearsStand_RedRing"
        ring.Shape = Enum.PartType.Cylinder
        ring.Size = Vector3.new(0.5, 16, 16)
        ring.CFrame = CFrame.new(GEARS_STAND_POS + Vector3.new(0, -0.3, 0)) * CFrame.Angles(0, 0, math.rad(90))
        ring.Anchored = true
        ring.CanCollide = false
        ring.Material = Enum.Material.Neon
        ring.Color = Color3.fromRGB(255, 40, 40)
        ring.Transparency = 0.3
        ring.Parent = shopsFolder

        -- Subtle pulsing glow via PointLight
        local light = Instance.new("PointLight")
        light.Color = Color3.fromRGB(255, 60, 60)
        light.Brightness = 2
        light.Range = 18
        light.Parent = ring
    end

    -- Big red "GEARS" signpost above the stand
    if not platform:FindFirstChild("GearsSign") then
        local sign = Instance.new("BillboardGui")
        sign.Name = "GearsSign"
        sign.Size = UDim2.new(10, 0, 3.5, 0)
        sign.StudsOffset = Vector3.new(0, 8, 0)
        sign.AlwaysOnTop = false
        sign.MaxDistance = 120
        sign.Parent = platform

        local label = Instance.new("TextLabel")
        label.Size = UDim2.fromScale(1, 1)
        label.BackgroundTransparency = 1
        label.Text = "GEARS"
        label.TextColor3 = Color3.fromRGB(255, 40, 40)
        label.TextStrokeColor3 = Color3.fromRGB(60, 0, 0)
        label.TextStrokeTransparency = 0
        label.TextScaled = true
        label.Font = Enum.Font.FredokaOne
        label.Parent = sign
    end

    -- ProximityPrompt — reconfigured so the client knows it's the gear shop.
    local prompt = platform:FindFirstChild("GearsPrompt")
    if not prompt then
        prompt = Instance.new("ProximityPrompt")
        prompt.Name = "GearsPrompt"
        prompt.Parent = platform
    end
    prompt.ActionText = "Open Gears Shop"
    prompt.ObjectText = "Gears"
    prompt.KeyboardKeyCode = Enum.KeyCode.E
    prompt.HoldDuration = 0
    prompt.MaxActivationDistance = 10
    prompt:SetAttribute("OpensGearShop", true)
end

local function buildUpgradeStand(shopsFolder: Folder)
    -- Platform
    local platform = createPart(
        "UpgradeStand_Platform",
        Vector3.new(10, 0.5, 8),
        UPGRADE_STAND_POS,
        Color3.fromRGB(200, 50, 50),
        Enum.Material.SmoothPlastic,
        shopsFolder
    )

    -- Neon accent glow on platform
    local neon = createPart(
        "UpgradeStand_Neon",
        Vector3.new(10, 0.2, 8),
        UPGRADE_STAND_POS + Vector3.new(0, 0.3, 0),
        Color3.fromRGB(255, 60, 60),
        Enum.Material.Neon,
        shopsFolder
    )
    neon.Transparency = 0.5

    -- Roof (red/white striped)
    createPart(
        "UpgradeStand_Roof_Red",
        Vector3.new(10, 0.3, 4),
        UPGRADE_STAND_POS + Vector3.new(0, 5, -2),
        Color3.fromRGB(220, 40, 40),
        Enum.Material.SmoothPlastic,
        shopsFolder
    )
    createPart(
        "UpgradeStand_Roof_White",
        Vector3.new(10, 0.3, 4),
        UPGRADE_STAND_POS + Vector3.new(0, 5, 2),
        Color3.fromRGB(240, 240, 240),
        Enum.Material.SmoothPlastic,
        shopsFolder
    )

    -- Pillars
    createPart(
        "UpgradeStand_Pillar1",
        Vector3.new(0.5, 5, 0.5),
        UPGRADE_STAND_POS + Vector3.new(-4.5, 2.5, -3.5),
        Color3.fromRGB(100, 100, 100),
        Enum.Material.Metal,
        shopsFolder
    )
    createPart(
        "UpgradeStand_Pillar2",
        Vector3.new(0.5, 5, 0.5),
        UPGRADE_STAND_POS + Vector3.new(4.5, 2.5, -3.5),
        Color3.fromRGB(100, 100, 100),
        Enum.Material.Metal,
        shopsFolder
    )
    createPart(
        "UpgradeStand_Pillar3",
        Vector3.new(0.5, 5, 0.5),
        UPGRADE_STAND_POS + Vector3.new(-4.5, 2.5, 3.5),
        Color3.fromRGB(100, 100, 100),
        Enum.Material.Metal,
        shopsFolder
    )
    createPart(
        "UpgradeStand_Pillar4",
        Vector3.new(0.5, 5, 0.5),
        UPGRADE_STAND_POS + Vector3.new(4.5, 2.5, 3.5),
        Color3.fromRGB(100, 100, 100),
        Enum.Material.Metal,
        shopsFolder
    )

    -- Sign
    addBillboard(platform, "UPGRADES", Color3.fromRGB(255, 80, 80), UDim2.new(6, 0, 2, 0), Vector3.new(0, 7, 0))

    -- ProximityPrompt (guard against duplicates)
    if not platform:FindFirstChild("UpgradesPrompt") then
        local prompt = Instance.new("ProximityPrompt")
        prompt.Name = "UpgradesPrompt"
        prompt.ActionText = "Browse"
        prompt.ObjectText = "Upgrade Shop"
        prompt.HoldDuration = 0
        prompt.MaxActivationDistance = 10
        prompt.Parent = platform
    end
end

local function buildTeleportAnchors(parent: Folder)
    for _, tp in ipairs(TELEPORT_POINTS) do
        if parent:FindFirstChild(tp.name) then
            continue
        end
        local marker = Instance.new("Part")
        marker.Name = tp.name
        marker.Size = Vector3.new(1, 1, 1)
        marker.Position = tp.pos
        marker.Anchored = true
        marker.Transparency = 1
        marker.CanCollide = false
        marker.Parent = parent
    end
end

local function buildLuckyBlockSpawns(luckyBlocksFolder: Folder)
    for _, lbData in ipairs(LUCKY_BLOCK_SPAWNS) do
        local existing = luckyBlocksFolder:FindFirstChild(lbData.name)
        if existing then
            CollectionService:AddTag(existing, "LuckyBlockSpawn")
            addBillboard(existing, "?", Color3.fromRGB(255, 220, 50), UDim2.new(2, 0, 2, 0), Vector3.new(0, 2, 0))
            continue
        end
        local marker = Instance.new("Part")
        marker.Name = lbData.name
        marker.Size = Vector3.new(3, 0.2, 3)
        marker.Position = lbData.pos
        marker.Anchored = true
        marker.Transparency = 0.5
        marker.Color = Color3.fromRGB(255, 220, 50)
        marker.Material = Enum.Material.Neon
        marker.CanCollide = false
        marker.Parent = luckyBlocksFolder
        CollectionService:AddTag(marker, "LuckyBlockSpawn")
        addBillboard(marker, "?", Color3.fromRGB(255, 220, 50), UDim2.new(2, 0, 2, 0), Vector3.new(0, 2, 0))
    end
end

local function buildAncientPortal(decorations: Folder)
    local portalBase = PORTAL_POS

    -- Left pillar
    createPart(
        "Portal_PillarL",
        Vector3.new(3, 20, 3),
        portalBase + Vector3.new(-8, 10, 0),
        Color3.fromRGB(60, 40, 80),
        Enum.Material.Slate,
        decorations
    )

    -- Right pillar
    createPart(
        "Portal_PillarR",
        Vector3.new(3, 20, 3),
        portalBase + Vector3.new(8, 10, 0),
        Color3.fromRGB(60, 40, 80),
        Enum.Material.Slate,
        decorations
    )

    -- Arch across the top
    createPart(
        "Portal_Arch",
        Vector3.new(19, 3, 3),
        portalBase + Vector3.new(0, 21, 0),
        Color3.fromRGB(60, 40, 80),
        Enum.Material.Slate,
        decorations
    )

    -- Glowing portal entrance
    local portalGlow = createPart(
        "Portal_Glow",
        Vector3.new(13, 18, 1),
        portalBase + Vector3.new(0, 10, 0),
        Color3.fromRGB(220, 0, 180),
        Enum.Material.Neon,
        decorations
    )
    portalGlow.Transparency = 0.3
    portalGlow.CanCollide = false

    -- Portal sign
    addBillboard(
        portalGlow,
        "ANCIENT PORTAL",
        Color3.fromRGB(255, 50, 220),
        UDim2.new(8, 0, 2, 0),
        Vector3.new(0, 12, 0)
    )
end

local function buildDecorations(decorations: Folder)
    -- Ocean plane (large blue part below the baseplate)
    local ocean = createPart(
        "Ocean",
        Vector3.new(1000, 1, 1000),
        Vector3.new(0, -1, -150),
        Color3.fromRGB(30, 80, 160),
        Enum.Material.SmoothPlastic,
        decorations
    )
    ocean.Transparency = 0.3

    -- Spawn area decoration
    createPart(
        "SpawnPlatform",
        Vector3.new(20, 0.5, 20),
        Vector3.new(0, 0.5, 20),
        Color3.fromRGB(200, 200, 200),
        Enum.Material.Marble,
        decorations
    )
    addBillboard(
        decorations:FindFirstChild("SpawnPlatform"),
        "STEAL AN ITEM!",
        Color3.fromRGB(255, 255, 255),
        UDim2.new(8, 0, 2, 0),
        Vector3.new(0, 8, 0)
    )
end

-- ============================================================
-- INITIALIZATION
-- ============================================================

function MapSetup.init()
    -- Get workspace folders (created by default.project.json)
    local spawnPointsFolder = game.Workspace:FindFirstChild("SpawnPoints")
    local luckyBlocksFolder = game.Workspace:FindFirstChild("LuckyBlocks")
    local shopsFolder = game.Workspace:FindFirstChild("Shops")
    local decorationsFolder = game.Workspace:FindFirstChild("Decorations")
    local zonesFolder = game.Workspace:FindFirstChild("Zones")

    -- Build everything. Player-base spawn points are NOT generated anymore —
    -- Patrick's 4 manually-built "Base" models in Workspace are handled by
    -- BaseRegistry instead (see src/server/BaseRegistry.luau).
    buildCentralPath(decorationsFolder)
    buildNPCSpawnPoints(spawnPointsFolder)
    buildZoneSigns(decorationsFolder)
    buildGearsStand(shopsFolder)
    buildUpgradeStand(shopsFolder)
    buildTeleportAnchors(decorationsFolder)
    buildLuckyBlockSpawns(luckyBlocksFolder)
    buildAncientPortal(decorationsFolder)
    buildDecorations(decorationsFolder)

    print(
        "[MapSetup] Map created: "
            .. #NPC_SPAWN_POINTS
            .. " NPC spawns, "
            .. #ZONE_SIGNS
            .. " zones. (Player bases handled by BaseRegistry.)"
    )
end

return MapSetup
