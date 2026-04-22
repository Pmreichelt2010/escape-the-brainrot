--[[
	GearClient Module
	Applies gear effects client-side driven by the hotbar state:

	- Coin gears:
	    - Gravity Coin: reduces Workspace.Gravity effect on the local char via
	      per-character force; resets cleanly on unequip.
	    - Speed Coins: multiplies Humanoid.WalkSpeed from a known baseline.
	    - A visible coin-shaped Model is welded to the player's RightHand while
	      equipped.

	- Carpet gears:
	    - A flat rug-shaped Model is welded under the player's HumanoidRootPart.
	    - While equipped the HRP uses a LinearVelocity driven by the camera
	      look-vector (look-up = ascend, look-down = descend, neutral = forward).
	    - All carpets share CARPET_FLY_SPEED; only colors differ.

	State is driven entirely by HotbarUI.getEquippedGearId() — whenever that
	changes, we unequip the previous gear fully, then apply the new one.
	Swapping gears NEVER stacks effects.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local HotbarUI = require(script.Parent:WaitForChild("HotbarUI"))
local ShopData = require(game.ReplicatedStorage.Shared.ShopData)

local localPlayer = Players.LocalPlayer

local GearClient = {}

-- ============================================================
-- STATE
-- ============================================================

local DEFAULT_WALK_SPEED = 16
local DEFAULT_JUMP_POWER = 50
local DEFAULT_GRAVITY = Workspace.Gravity

local GEAR_BY_ID = {}
for _, gear in ipairs(ShopData.gears) do
    GEAR_BY_ID[gear.id] = gear
end

local activeGearId: string? = nil

-- Held attachments we must destroy on unequip
local activeModel: Model? = nil -- coin tool or carpet
local activeWeld: WeldConstraint? = nil
local gravityForce: VectorForce? = nil
local flyVelocity: LinearVelocity? = nil
local flyAttachment: Attachment? = nil
local flyHeartbeatConn: RBXScriptConnection? = nil

-- ============================================================
-- HELPERS
-- ============================================================

local function getCharacterAndHumanoid()
    local character = localPlayer.Character
    if not character then
        return nil, nil, nil
    end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local hrp = character:FindFirstChild("HumanoidRootPart")
    return character, humanoid, hrp
end

local function getHandAttachPart(character: Model): BasePart?
    return character:FindFirstChild("RightHand")
        or character:FindFirstChild("Right Arm")
        or character:FindFirstChild("HumanoidRootPart")
end

--- Create a small floating coin model in the player's hand.
local function buildCoinModel(gear): Model
    local model = Instance.new("Model")
    model.Name = "Gear_" .. gear.id

    local part = Instance.new("Part")
    part.Name = "Coin"
    part.Shape = Enum.PartType.Cylinder
    part.Size = Vector3.new(0.3, 1.4, 1.4)
    part.Color = gear.colors.primary
    part.Material = Enum.Material.Neon
    part.Anchored = false
    part.CanCollide = false
    part.Massless = true
    part.Parent = model
    model.PrimaryPart = part

    -- Subtle rim accent part
    local rim = Instance.new("Part")
    rim.Name = "Rim"
    rim.Shape = Enum.PartType.Cylinder
    rim.Size = Vector3.new(0.35, 1.6, 1.6)
    rim.Color = gear.colors.secondary
    rim.Material = Enum.Material.SmoothPlastic
    rim.Transparency = 0.5
    rim.Anchored = false
    rim.CanCollide = false
    rim.Massless = true
    rim.Parent = model

    local rimWeld = Instance.new("WeldConstraint")
    rimWeld.Part0 = part
    rimWeld.Part1 = rim
    rimWeld.Parent = rim

    return model
end

--- Create a flat rug model the player stands on while flying.
local function buildCarpetModel(gear): Model
    local model = Instance.new("Model")
    model.Name = "Gear_" .. gear.id

    local pad = Instance.new("Part")
    pad.Name = "Pad"
    pad.Size = Vector3.new(6, 0.3, 4)
    pad.Color = gear.colors.primary
    pad.Material = Enum.Material.Neon
    pad.Anchored = false
    pad.CanCollide = false
    pad.Massless = true
    pad.Parent = model
    model.PrimaryPart = pad

    local fringe = Instance.new("Part")
    fringe.Name = "Fringe"
    fringe.Size = Vector3.new(6.2, 0.1, 4.2)
    fringe.Color = gear.colors.secondary
    fringe.Material = Enum.Material.SmoothPlastic
    fringe.Transparency = 0.2
    fringe.Anchored = false
    fringe.CanCollide = false
    fringe.Massless = true
    fringe.Parent = model

    local fringeWeld = Instance.new("WeldConstraint")
    fringeWeld.Part0 = pad
    fringeWeld.Part1 = fringe
    fringeWeld.Parent = fringe
    fringe.CFrame = pad.CFrame * CFrame.new(0, -0.12, 0)

    return model
end

-- ============================================================
-- EFFECT APPLY / REMOVE
-- ============================================================

local function resetHumanoid()
    local _, humanoid = getCharacterAndHumanoid()
    if humanoid then
        humanoid.WalkSpeed = DEFAULT_WALK_SPEED
        humanoid.JumpPower = DEFAULT_JUMP_POWER
        humanoid.UseJumpPower = true
    end
end

local function cleanupActiveAttachments()
    if flyHeartbeatConn then
        flyHeartbeatConn:Disconnect()
        flyHeartbeatConn = nil
    end
    if flyVelocity then
        flyVelocity:Destroy()
        flyVelocity = nil
    end
    if flyAttachment then
        flyAttachment:Destroy()
        flyAttachment = nil
    end
    if gravityForce then
        gravityForce:Destroy()
        gravityForce = nil
    end
    if activeWeld then
        activeWeld:Destroy()
        activeWeld = nil
    end
    if activeModel then
        activeModel:Destroy()
        activeModel = nil
    end
end

local function applyGravityCoin(gear)
    local character, _humanoid, hrp = getCharacterAndHumanoid()
    if not character or not hrp then
        return
    end

    -- If an admin has pinned this player's gravity via /gravity, don't fight
    -- that override. The coin stays "equipped" (visible in hand) but its
    -- physics effect is suppressed until the admin override is cleared.
    if character:GetAttribute("AdminGravityOverride") ~= nil then
        return
    end

    -- Counter-gravity force equal to (1 - multiplier) * gravity * mass
    local assemblyMass = hrp.AssemblyMass
    local attachment = Instance.new("Attachment")
    attachment.Name = "GravityAttachment"
    attachment.Parent = hrp

    local vf = Instance.new("VectorForce")
    vf.Name = "GravityCoinForce"
    vf.Attachment0 = attachment
    vf.RelativeTo = Enum.ActuatorRelativeTo.World
    vf.ApplyAtCenterOfMass = true
    vf.Force = Vector3.new(0, (1 - gear.effect.multiplier) * DEFAULT_GRAVITY * assemblyMass, 0)
    vf.Parent = hrp

    gravityForce = vf
    flyAttachment = attachment -- reuse the same slot name for cleanup
end

local function applySpeedCoin(gear)
    local _, humanoid = getCharacterAndHumanoid()
    if humanoid then
        humanoid.WalkSpeed = DEFAULT_WALK_SPEED * gear.effect.multiplier
    end
end

local function applyCoinVisual(gear)
    local character = localPlayer.Character
    if not character then
        return
    end
    local attach = getHandAttachPart(character)
    if not attach then
        return
    end

    local model = buildCoinModel(gear)
    model.Parent = character
    local part = model.PrimaryPart
    if not part then
        return
    end

    -- Position in front of the hand before welding
    part.CFrame = attach.CFrame * CFrame.new(0, 0, -1.5) * CFrame.Angles(0, 0, math.rad(90))

    local weld = Instance.new("WeldConstraint")
    weld.Part0 = attach
    weld.Part1 = part
    weld.Parent = part

    activeModel = model
    activeWeld = weld
end

local function applyCarpet(gear)
    local character, humanoid, hrp = getCharacterAndHumanoid()
    if not character or not humanoid or not hrp then
        return
    end

    -- Build and weld carpet directly under HRP
    local model = buildCarpetModel(gear)
    model.Parent = character
    local pad = model.PrimaryPart
    if not pad then
        return
    end

    pad.CFrame = hrp.CFrame * CFrame.new(0, -3.2, 0)

    local weld = Instance.new("WeldConstraint")
    weld.Part0 = hrp
    weld.Part1 = pad
    weld.Parent = pad

    activeModel = model
    activeWeld = weld

    -- Prevent normal falling — cancel gravity with a VectorForce at HRP
    local assemblyMass = hrp.AssemblyMass
    local attachment = Instance.new("Attachment")
    attachment.Name = "CarpetAttachment"
    attachment.Parent = hrp
    flyAttachment = attachment

    local antiGravity = Instance.new("VectorForce")
    antiGravity.Name = "CarpetAntiGravity"
    antiGravity.Attachment0 = attachment
    antiGravity.RelativeTo = Enum.ActuatorRelativeTo.World
    antiGravity.ApplyAtCenterOfMass = true
    antiGravity.Force = Vector3.new(0, Workspace.Gravity * assemblyMass, 0)
    antiGravity.Parent = hrp
    gravityForce = antiGravity

    -- LinearVelocity drives movement based on the camera's look direction.
    local lv = Instance.new("LinearVelocity")
    lv.Name = "CarpetVelocity"
    lv.Attachment0 = attachment
    lv.MaxForce = math.huge
    lv.RelativeTo = Enum.ActuatorRelativeTo.World
    lv.VectorVelocity = Vector3.zero
    lv.Parent = hrp
    flyVelocity = lv

    humanoid.PlatformStand = false -- keep character upright
    humanoid.JumpPower = 0 -- no jumping off the carpet

    -- Steer the velocity each frame by camera look direction.
    -- If look nearly horizontal (|y| small): glide forward at fly speed.
    -- If look down/up: vertical component dominates.
    local flySpeed = gear.effect.speed
    flyHeartbeatConn = RunService.RenderStepped:Connect(function()
        local camera = Workspace.CurrentCamera
        if not camera then
            return
        end
        local look = camera.CFrame.LookVector
        -- Horizontal projection for smoother steering, plus vertical from pitch.
        local horizontal = Vector3.new(look.X, 0, look.Z)
        if horizontal.Magnitude > 0.05 then
            horizontal = horizontal.Unit
        else
            horizontal = Vector3.zero
        end
        local vertical = Vector3.new(0, look.Y, 0)
        local target = (horizontal + vertical * 1.2).Unit * flySpeed
        -- When player releases movement keys, they still glide forward on carpet.
        lv.VectorVelocity = target
    end)
end

-- ============================================================
-- EQUIP / UNEQUIP
-- ============================================================

local function unequipCurrent()
    if not activeGearId then
        return
    end
    resetHumanoid()
    cleanupActiveAttachments()
    activeGearId = nil
end

local function equipGear(gearId: string)
    local gear = GEAR_BY_ID[gearId]
    if not gear then
        return
    end

    -- Always unequip first to prevent stacking
    unequipCurrent()

    activeGearId = gearId

    if gear.kind == "coin" then
        applyCoinVisual(gear)
        if gear.effect.type == "gravity" then
            applyGravityCoin(gear)
        elseif gear.effect.type == "walkSpeed" then
            applySpeedCoin(gear)
        end
    elseif gear.kind == "carpet" then
        applyCarpet(gear)
    end
end

local function syncFromState()
    local gearId = HotbarUI.getEquippedGearId()
    if gearId == activeGearId then
        return
    end
    if gearId then
        equipGear(gearId)
    else
        unequipCurrent()
    end
end

-- ============================================================
-- CHARACTER LIFECYCLE
-- ============================================================

local function onCharacterAdded(character: Model)
    -- Wait for humanoid + HRP to fully exist
    character:WaitForChild("Humanoid", 5)
    character:WaitForChild("HumanoidRootPart", 5)
    -- Reset state and re-apply whatever the hotbar says is equipped.
    activeGearId = nil
    activeModel = nil
    activeWeld = nil
    gravityForce = nil
    flyVelocity = nil
    flyAttachment = nil
    if flyHeartbeatConn then
        flyHeartbeatConn:Disconnect()
        flyHeartbeatConn = nil
    end
    resetHumanoid()
    task.wait(0.25) -- let the character settle
    syncFromState()
end

-- ============================================================
-- PUBLIC API
-- ============================================================

function GearClient.getActiveGearId(): string?
    return activeGearId
end

-- ============================================================
-- INIT
-- ============================================================

function GearClient.init()
    HotbarUI.onStateChanged(function()
        syncFromState()
    end)

    localPlayer.CharacterAdded:Connect(onCharacterAdded)
    if localPlayer.Character then
        task.spawn(onCharacterAdded, localPlayer.Character)
    end

    print("[GearClient] Initialized.")
end

return GearClient
