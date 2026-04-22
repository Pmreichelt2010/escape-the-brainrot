--[[
	BaseSlotClient Module
	Client-side hold-E slot interaction on the player's own manual base.

	Responsibilities:
	- Detect proximity to slots on the LOCAL PLAYER'S assigned base only
	- Show a floating "[E] Place / Pick Up" prompt above the nearest slot
	- On hold-E (1 second), fire SlotInteract(baseModel, floorIndex, slotIndex)
	- Draw a progress bar inside the prompt while E is held
	- Ignore other players' bases entirely (no prompt, no interaction)
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Remotes = game.ReplicatedStorage.Remotes
local localPlayer = Players.LocalPlayer

local BaseSlotClient = {}

local INTERACT_RADIUS = 10
local SCAN_INTERVAL = 0.15
local HOLD_DURATION = 1.0

local currentSlot: BasePart? = nil
local promptGui: BillboardGui? = nil
local promptLabel: TextLabel? = nil
local progressFill: Frame? = nil
local scanTimer = 0

local holding = false
local holdProgress = 0 -- 0..1
local holdSlot: BasePart? = nil

-- ============================================================
-- UI
-- ============================================================

local function createPromptGui()
    local gui = Instance.new("BillboardGui")
    gui.Name = "SlotInteractPrompt"
    gui.Size = UDim2.new(6, 0, 2.2, 0)
    gui.StudsOffset = Vector3.new(0, 3, 0)
    gui.AlwaysOnTop = true
    gui.Enabled = false
    gui.Parent = localPlayer.PlayerGui

    local frame = Instance.new("Frame")
    frame.Size = UDim2.fromScale(1, 1)
    frame.BackgroundColor3 = Color3.fromRGB(15, 15, 25)
    frame.BackgroundTransparency = 0.25
    frame.Parent = gui

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 8)
    corner.Parent = frame

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(255, 220, 60)
    stroke.Thickness = 2
    stroke.Parent = frame

    local label = Instance.new("TextLabel")
    label.Name = "ActionLabel"
    label.Size = UDim2.new(1, 0, 0.65, 0)
    label.Position = UDim2.fromScale(0, 0)
    label.BackgroundTransparency = 1
    label.Text = "[E] Place"
    label.TextColor3 = Color3.fromRGB(255, 235, 120)
    label.TextScaled = true
    label.Font = Enum.Font.GothamBold
    label.Parent = frame

    -- Progress bar container
    local barBg = Instance.new("Frame")
    barBg.Name = "ProgressBg"
    barBg.Size = UDim2.new(0.85, 0, 0.18, 0)
    barBg.Position = UDim2.new(0.075, 0, 0.72, 0)
    barBg.BackgroundColor3 = Color3.fromRGB(40, 40, 55)
    barBg.BorderSizePixel = 0
    barBg.Parent = frame

    local bgCorner = Instance.new("UICorner")
    bgCorner.CornerRadius = UDim.new(0, 4)
    bgCorner.Parent = barBg

    local fill = Instance.new("Frame")
    fill.Name = "ProgressFill"
    fill.Size = UDim2.fromScale(0, 1)
    fill.BackgroundColor3 = Color3.fromRGB(255, 220, 60)
    fill.BorderSizePixel = 0
    fill.Parent = barBg

    local fillCorner = Instance.new("UICorner")
    fillCorner.CornerRadius = UDim.new(0, 4)
    fillCorner.Parent = fill

    promptGui = gui
    promptLabel = label
    progressFill = fill
end

-- ============================================================
-- OWNERSHIP + PROXIMITY
-- ============================================================

local function ownsBase(baseModel: Model): boolean
    local ownerId = baseModel:GetAttribute("OwnerUserId")
    return type(ownerId) == "number" and ownerId == localPlayer.UserId
end

local function slotHasBrainrot(slotPart: BasePart): boolean
    for _, child in ipairs(slotPart:GetChildren()) do
        if child:IsA("Model") and child.PrimaryPart and child.PrimaryPart:GetAttribute("BrainrotName") then
            return true
        end
    end
    return false
end

local function playerIsHolding(): boolean
    local character = localPlayer.Character
    if not character then
        return false
    end
    return character:FindFirstChild("HeldBrainrot") ~= nil
end

--- Resolve the Base Model ancestor of a slot part (slot → floor → base).
local function getBaseForSlot(slotPart: BasePart): Model?
    local floor = slotPart.Parent
    if not floor then
        return nil
    end
    local base = floor.Parent
    if base and base:IsA("Model") then
        return base
    end
    return nil
end

local function findNearestOwnSlot(): BasePart?
    local character = localPlayer.Character
    if not character then
        return nil
    end
    local hrp = character:FindFirstChild("HumanoidRootPart")
    if not hrp then
        return nil
    end
    local playerPos = hrp.Position

    local best: BasePart? = nil
    local bestDist = INTERACT_RADIUS

    for _, slot in ipairs(CollectionService:GetTagged("BaseSlot")) do
        if slot:IsA("BasePart") then
            local baseModel = getBaseForSlot(slot)
            if baseModel and ownsBase(baseModel) then
                local dist = (slot.Position - playerPos).Magnitude
                if dist < bestDist then
                    bestDist = dist
                    best = slot
                end
            end
        end
    end
    return best
end

-- ============================================================
-- PROMPT STATE
-- ============================================================

local function setProgress(p: number)
    if not progressFill then
        return
    end
    progressFill.Size = UDim2.fromScale(math.clamp(p, 0, 1), 1)
end

local function updatePrompt()
    if not promptGui or not promptLabel then
        return
    end
    if not currentSlot or not currentSlot.Parent then
        promptGui.Enabled = false
        promptGui.Adornee = nil
        return
    end

    local isHolding = playerIsHolding()
    local occupied = slotHasBrainrot(currentSlot)

    if isHolding and not occupied then
        promptLabel.Text = "[E] Place"
        promptGui.Adornee = currentSlot
        promptGui.Enabled = true
    elseif (not isHolding) and occupied then
        promptLabel.Text = "[E] Pick Up"
        promptGui.Adornee = currentSlot
        promptGui.Enabled = true
    else
        promptGui.Enabled = false
        promptGui.Adornee = nil
    end
end

-- ============================================================
-- INPUT + HOLD LOGIC
-- ============================================================

local function resetHold()
    holding = false
    holdProgress = 0
    holdSlot = nil
    setProgress(0)
end

local function fireForSlot(slot: BasePart)
    local baseModel = getBaseForSlot(slot)
    if not baseModel then
        return
    end

    local floorIndex = slot:GetAttribute("FloorIndex")
    local slotIndex = slot:GetAttribute("SlotIndex")
    if typeof(floorIndex) ~= "number" or typeof(slotIndex) ~= "number" then
        return
    end

    Remotes.SlotInteract:FireServer(baseModel, floorIndex, slotIndex)
end

local function onInputBegan(input: InputObject, gameProcessed: boolean)
    if gameProcessed then
        return
    end
    if input.KeyCode ~= Enum.KeyCode.E then
        return
    end
    if not currentSlot or not promptGui or not promptGui.Enabled then
        return
    end

    holding = true
    holdProgress = 0
    holdSlot = currentSlot
end

local function onInputEnded(input: InputObject, _gameProcessed: boolean)
    if input.KeyCode ~= Enum.KeyCode.E then
        return
    end
    resetHold()
end

-- ============================================================
-- LOOP
-- ============================================================

local function onHeartbeat(dt: number)
    scanTimer = scanTimer + dt
    if scanTimer >= SCAN_INTERVAL then
        scanTimer = 0
        currentSlot = findNearestOwnSlot()
    end
    updatePrompt()

    -- Abort hold if the target slot changed or the prompt is no longer valid.
    if holding then
        if currentSlot ~= holdSlot or not promptGui or not promptGui.Enabled then
            resetHold()
            return
        end
        holdProgress = holdProgress + dt / HOLD_DURATION
        setProgress(holdProgress)
        if holdProgress >= 1 then
            local slot = holdSlot
            resetHold()
            if slot then
                fireForSlot(slot)
            end
        end
    else
        -- Ensure the bar stays empty when not holding.
        if progressFill and progressFill.Size.X.Scale ~= 0 then
            setProgress(0)
        end
    end
end

-- ============================================================
-- INIT
-- ============================================================

function BaseSlotClient.init()
    createPromptGui()
    UserInputService.InputBegan:Connect(onInputBegan)
    UserInputService.InputEnded:Connect(onInputEnded)
    RunService.Heartbeat:Connect(onHeartbeat)
    print("[BaseSlotClient] Initialized (hold-E mode).")
end

return BaseSlotClient
