--[[
	StarterPackPedestal Module
	Builds a decorative physical pedestal at spawn that players interact with
	(press E) to open the Starter Pack UI. Server-side build only — the client
	handles the actual UI open via ProximityPrompt.Triggered.

	All parts use Block shape for maximum compatibility (no Cylinder/rotation
	edge cases). Build is wrapped in pcall so any error is visible in the
	server console instead of silently aborting the GameManager init chain.
]]

local StarterPackPedestal = {}

-- ============================================================
-- CONFIG
-- ============================================================

-- World position of the pedestal center (XZ). Y values of each sub-part are
-- stacked on top of this base at ground level.
local PEDESTAL_POS = Vector3.new(0, 0, 8)

-- ============================================================
-- PRIVATE HELPERS
-- ============================================================

--- Create an anchored block part inside the pedestal model
local function makeBlock(
    name: string,
    size: Vector3,
    offset: Vector3,
    color: Color3,
    material: Enum.Material,
    parent: Instance
): Part
    local part = Instance.new("Part")
    part.Name = name
    part.Shape = Enum.PartType.Block
    part.Size = size
    part.Position = PEDESTAL_POS + offset
    part.Anchored = true
    part.CanCollide = false
    part.Color = color
    part.Material = material
    part.Parent = parent
    return part
end

-- ============================================================
-- BUILD
-- ============================================================

local function build(parentFolder: Folder): Model
    local model = Instance.new("Model")
    model.Name = "StarterPackPedestal"

    -- Base pedestal (wide, flat stone platform)
    local base = makeBlock(
        "Base",
        Vector3.new(5, 0.6, 5),
        Vector3.new(0, 0.3, 0),
        Color3.fromRGB(70, 70, 80),
        Enum.Material.Slate,
        model
    )

    -- Support column (narrower stone block)
    makeBlock(
        "Column",
        Vector3.new(2.5, 2.5, 2.5),
        Vector3.new(0, 1.85, 0),
        Color3.fromRGB(110, 110, 120),
        Enum.Material.Slate,
        model
    )

    -- Crate body (deep burgundy wood)
    makeBlock(
        "Crate",
        Vector3.new(3, 2.5, 3),
        Vector3.new(0, 4.4, 0),
        Color3.fromRGB(120, 30, 40),
        Enum.Material.Wood,
        model
    )

    -- Three gold neon trim bands wrapping the crate
    local bandColor = Color3.fromRGB(255, 200, 80)
    local bandHeights = { 3.5, 4.4, 5.3 }
    for i, yBand in ipairs(bandHeights) do
        makeBlock(
            "GoldBand_" .. i,
            Vector3.new(3.15, 0.2, 3.15),
            Vector3.new(0, yBand, 0),
            bandColor,
            Enum.Material.Neon,
            model
        )
    end

    -- Crate lid (golden top)
    makeBlock(
        "Lid",
        Vector3.new(3.2, 0.3, 3.2),
        Vector3.new(0, 5.8, 0),
        Color3.fromRGB(220, 170, 60),
        Enum.Material.Neon,
        model
    )

    -- Glowing orb floating above the crate (a small cube so we skip ball-shape quirks)
    local orb = makeBlock(
        "Orb",
        Vector3.new(1, 1, 1),
        Vector3.new(0, 7, 0),
        Color3.fromRGB(255, 220, 80),
        Enum.Material.Neon,
        model
    )

    -- Gold point light emitted from the orb
    local light = Instance.new("PointLight")
    light.Name = "Glow"
    light.Color = Color3.fromRGB(255, 210, 80)
    light.Range = 18
    light.Brightness = 2
    light.Parent = orb

    -- Upward sparkle particles from the orb
    local particle = Instance.new("ParticleEmitter")
    particle.Name = "Sparkles"
    particle.Texture = "rbxassetid://241876158" -- Roblox default sparkle texture
    particle.Color = ColorSequence.new(Color3.fromRGB(255, 230, 120))
    particle.LightEmission = 1
    particle.Size = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0.6),
        NumberSequenceKeypoint.new(1, 0),
    })
    particle.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0),
        NumberSequenceKeypoint.new(1, 1),
    })
    particle.Lifetime = NumberRange.new(1.2, 1.8)
    particle.Rate = 15
    particle.Speed = NumberRange.new(1.5, 2.5)
    particle.SpreadAngle = Vector2.new(25, 25)
    particle.Acceleration = Vector3.new(0, 2, 0)
    particle.Rotation = NumberRange.new(-45, 45)
    particle.Parent = orb

    -- Billboard label above the orb (AlwaysOnTop so it's visible from far away)
    local billboard = Instance.new("BillboardGui")
    billboard.Name = "Label"
    billboard.Size = UDim2.new(12, 0, 3, 0)
    billboard.StudsOffset = Vector3.new(0, 3, 0)
    billboard.AlwaysOnTop = true
    billboard.MaxDistance = 120
    billboard.Parent = orb

    local textLabel = Instance.new("TextLabel")
    textLabel.Name = "Text"
    textLabel.Size = UDim2.fromScale(1, 1)
    textLabel.BackgroundTransparency = 1
    textLabel.Text = "STARTER PACK"
    textLabel.TextColor3 = Color3.fromRGB(255, 230, 120)
    textLabel.TextScaled = true
    textLabel.Font = Enum.Font.GothamBlack
    textLabel.TextStrokeColor3 = Color3.fromRGB(80, 40, 0)
    textLabel.TextStrokeTransparency = 0
    textLabel.Parent = billboard

    -- ProximityPrompt on the crate (easier to hit than the column)
    local crate = model:FindFirstChild("Crate")
    local prompt = Instance.new("ProximityPrompt")
    prompt.Name = "OpenPrompt"
    prompt.ActionText = "Open"
    prompt.ObjectText = "Starter Packs"
    prompt.KeyboardKeyCode = Enum.KeyCode.E
    prompt.HoldDuration = 0
    prompt.MaxActivationDistance = 12
    prompt.RequiresLineOfSight = false
    prompt.Parent = crate or base

    model.PrimaryPart = base
    model.Parent = parentFolder

    return model
end

-- ============================================================
-- PUBLIC API
-- ============================================================

function StarterPackPedestal.init()
    print("[StarterPackPedestal] init() starting...")

    local shopsFolder = game.Workspace:FindFirstChild("Shops")
    if not shopsFolder then
        warn("[StarterPackPedestal] Workspace.Shops folder is missing — skipping build.")
        return
    end

    -- Guard against Rojo re-sync duplicates
    if shopsFolder:FindFirstChild("StarterPackPedestal") then
        print("[StarterPackPedestal] Pedestal already exists, skipping.")
        return
    end

    -- Wrap build in pcall so any geometry error is logged visibly instead of
    -- silently breaking the init chain.
    local ok, err = pcall(build, shopsFolder)
    if not ok then
        warn("[StarterPackPedestal] Build failed: " .. tostring(err))
        return
    end

    print("[StarterPackPedestal] Pedestal built at spawn (0, 0, 8).")
end

return StarterPackPedestal
