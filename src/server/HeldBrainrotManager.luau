--[[
	HeldBrainrotManager Module
	Manages brainrots physically attached to (carried by) players.

	A held brainrot is welded to the player's RightHand (R15) / Right Arm (R6)
	and moves with the character. It remains visible to all players. Cleaned up
	automatically on character respawn, death, or player leave.

	Placement / drop logic is intentionally NOT handled here yet.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local HeldBrainrotManager = {}

-- Tracking table: [player] = Model
local heldBrainrots: { [Player]: Model } = {}

-- ============================================================
-- PRIVATE HELPERS
-- ============================================================

--- Find a suitable body part to attach the brainrot to (R15 → R6 → fallback)
local function getAttachPart(character: Model): BasePart?
    return character:FindFirstChild("RightHand")
        or character:FindFirstChild("Right Arm")
        or character:FindFirstChild("HumanoidRootPart")
end

--- Destroy the currently held brainrot for a player without clearing tracking
--- (internal helper; public API is detach())
local function destroyHeld(model: Model?)
    if model and model.Parent then
        model:Destroy()
    end
end

-- ============================================================
-- PUBLIC API
-- ============================================================

--- Attach a brainrot model to the player's character.
--- If the player already holds one, the old one is discarded.
function HeldBrainrotManager.attach(player: Player, brainrotModel: Model)
    if not brainrotModel or not brainrotModel:IsA("Model") then
        return
    end

    local primaryPart = brainrotModel.PrimaryPart
    if not primaryPart then
        warn("[HeldBrainrotManager] Cannot attach: model has no PrimaryPart (" .. brainrotModel.Name .. ")")
        return
    end

    local character = player.Character
    if not character then
        return
    end

    local attachPart = getAttachPart(character)
    if not attachPart then
        warn("[HeldBrainrotManager] Cannot attach: no suitable body part on " .. player.Name)
        return
    end

    -- Replace any existing held brainrot
    destroyHeld(heldBrainrots[player])
    heldBrainrots[player] = nil

    -- Remove the "Brainrot" tag so client proximity scan doesn't re-target it
    -- while being carried (would otherwise be the closest brainrot to the player).
    if CollectionService:HasTag(brainrotModel, "Brainrot") then
        CollectionService:RemoveTag(brainrotModel, "Brainrot")
    end

    brainrotModel.Name = "HeldBrainrot"

    -- Prepare physics: unanchor, disable collisions, make massless so it
    -- doesn't affect character movement.
    primaryPart.Anchored = false
    primaryPart.CanCollide = false
    primaryPart.Massless = true

    -- Position in front of the attach part before welding
    primaryPart.CFrame = attachPart.CFrame * CFrame.new(0, 0, -2)

    -- Rigid weld so it moves perfectly with the body part
    local weld = Instance.new("WeldConstraint")
    weld.Name = "HeldWeld"
    weld.Part0 = attachPart
    weld.Part1 = primaryPart
    weld.Parent = primaryPart

    brainrotModel.Parent = character
    heldBrainrots[player] = brainrotModel
end

--- Remove and destroy the player's currently held brainrot (if any).
function HeldBrainrotManager.detach(player: Player)
    destroyHeld(heldBrainrots[player])
    heldBrainrots[player] = nil
end

--- Return the currently held brainrot model for a player (or nil).
function HeldBrainrotManager.getHeld(player: Player): Model?
    return heldBrainrots[player]
end

-- ============================================================
-- INITIALIZATION
-- ============================================================

function HeldBrainrotManager.init()
    -- Clean up when a player leaves
    Players.PlayerRemoving:Connect(function(player)
        HeldBrainrotManager.detach(player)
    end)

    -- Clean up tracking when the character is removed (death/respawn).
    -- The model itself is a child of the character so it gets destroyed
    -- automatically; we only need to clear the tracking entry.
    Players.PlayerAdded:Connect(function(player)
        player.CharacterRemoving:Connect(function()
            heldBrainrots[player] = nil
        end)
    end)

    -- Handle already-connected players (late init safety)
    for _, player in ipairs(Players:GetPlayers()) do
        player.CharacterRemoving:Connect(function()
            heldBrainrots[player] = nil
        end)
    end

    print("[HeldBrainrotManager] Initialized.")
end

return HeldBrainrotManager
