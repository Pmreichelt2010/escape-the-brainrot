--[[
	YourBaseIndicator Module
	Shows a downward arrow + "Your Base" label above the local player's own
	base plate. Other players' bases get no such indicator for this client.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local localPlayer = Players.LocalPlayer

local YourBaseIndicator = {}

local currentIndicator: BillboardGui? = nil
local trackedBase: Model? = nil

local function ownsBase(baseModel: Model): boolean
    local ownerId = baseModel:GetAttribute("OwnerUserId")
    return type(ownerId) == "number" and ownerId == localPlayer.UserId
end

local function findOwnBase(): Model?
    for _, base in ipairs(CollectionService:GetTagged("PlayerBase")) do
        if base:IsA("Model") and ownsBase(base) then
            return base
        end
    end
    return nil
end

--- Find the walkable surface BasePart inside a Floor Model (largest XZ footprint).
--- Mirrors the same heuristic used server-side in BaseRegistry.
local function findFloorSurface(floor: Instance): BasePart?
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

--- Pick the anchor for the "Your Base" label: prefer Floor 2's walkable
--- surface so the label hangs at the ceiling above Floor 1 (per Patrick's
--- request). Falls back to higher floors, then any BasePart.
local function findIndicatorAnchor(baseModel: Model): BasePart?
    local floor2 = baseModel:FindFirstChild("Floor 2")
    if floor2 then
        local surface = findFloorSurface(floor2)
        if surface then
            return surface
        end
    end
    -- Fallback chain
    for _, name in ipairs({ "Floor 3", "Floor 4", "Floor 1" }) do
        local floor = baseModel:FindFirstChild(name)
        if floor then
            local surface = findFloorSurface(floor)
            if surface then
                return surface
            end
        end
    end
    if baseModel.PrimaryPart then
        return baseModel.PrimaryPart
    end
    for _, descendant in ipairs(baseModel:GetDescendants()) do
        if descendant:IsA("BasePart") then
            return descendant
        end
    end
    return nil
end

local function createIndicator(baseModel: Model)
    local plate = findIndicatorAnchor(baseModel)
    if not plate then
        return
    end

    local gui = Instance.new("BillboardGui")
    gui.Name = "YourBaseIndicator"
    gui.Size = UDim2.new(10, 0, 4, 0)
    -- Label h\u00e4ngt **unter** Floor 2 (= Decke \u00fcber Floor 1). StudsOffset geht
    -- negativ Y von der Adornee-Mitte aus, um unter die Platte zu kommen.
    -- -(halbe Plattenh\u00f6he + 2) = knapp unter der Unterkante.
    gui.StudsOffset = Vector3.new(0, -(plate.Size.Y * 0.5 + 2), 0)
    gui.AlwaysOnTop = true
    gui.Adornee = plate
    gui.Parent = localPlayer.PlayerGui

    local frame = Instance.new("Frame")
    frame.Size = UDim2.fromScale(1, 1)
    frame.BackgroundTransparency = 1
    frame.Parent = gui

    local label = Instance.new("TextLabel")
    label.Name = "Label"
    label.Size = UDim2.new(1, 0, 0.6, 0)
    label.Position = UDim2.new(0, 0, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = "Your Base"
    label.TextColor3 = Color3.fromRGB(80, 255, 120)
    label.TextStrokeColor3 = Color3.fromRGB(0, 30, 0)
    label.TextStrokeTransparency = 0
    label.TextScaled = true
    label.Font = Enum.Font.GothamBold
    label.Parent = frame

    local arrow = Instance.new("TextLabel")
    arrow.Name = "Arrow"
    arrow.Size = UDim2.new(1, 0, 0.4, 0)
    arrow.Position = UDim2.new(0, 0, 0.6, 0)
    arrow.BackgroundTransparency = 1
    arrow.Text = "▼"
    arrow.TextColor3 = Color3.fromRGB(80, 255, 120)
    arrow.TextStrokeColor3 = Color3.fromRGB(0, 30, 0)
    arrow.TextStrokeTransparency = 0
    arrow.TextScaled = true
    arrow.Font = Enum.Font.GothamBold
    arrow.Parent = frame

    -- Gentle bounce animation on the arrow
    task.spawn(function()
        local t = 0
        while gui.Parent do
            t = t + 0.05
            arrow.Position = UDim2.new(0, 0, 0.6 + math.sin(t) * 0.04, 0)
            task.wait(0.05)
        end
    end)

    currentIndicator = gui
    trackedBase = baseModel
end

local function clearIndicator()
    if currentIndicator then
        currentIndicator:Destroy()
        currentIndicator = nil
    end
    trackedBase = nil
end

local function ensureIndicator()
    -- If base was destroyed (player left and rejoined), refresh
    if trackedBase and not trackedBase.Parent then
        clearIndicator()
    end
    if not trackedBase then
        local own = findOwnBase()
        if own then
            createIndicator(own)
        end
    end
end

function YourBaseIndicator.init()
    CollectionService:GetInstanceAddedSignal("PlayerBase"):Connect(function()
        task.wait(0.1)
        ensureIndicator()
    end)

    CollectionService:GetInstanceRemovedSignal("PlayerBase"):Connect(function(base)
        if base == trackedBase then
            clearIndicator()
        end
    end)

    -- Periodic fallback check (attribute may replicate after the tag)
    task.spawn(function()
        while true do
            ensureIndicator()
            task.wait(1)
        end
    end)

    print("[YourBaseIndicator] Initialized.")
end

return YourBaseIndicator
