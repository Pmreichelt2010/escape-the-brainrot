--!strict
--[[
	InventoryClient Module  (Studio-owned — do NOT regenerate)

	╔════════════════════════════════════════════════════════════════════╗
	║  ⚠  SOURCE OF TRUTH IS  game.StarterGui.InventoryGui               ║
	║                                                                    ║
	║  Patrick editiert Panel-Layout, Backpack-Icon, Farben und          ║
	║  Slot-Grafiken direkt in Roblox Studio. Die Instanzen              ║
	║  (ToggleButton + Panel + 9 HotbarSlot_N + SlotTemplate) liegen     ║
	║  persistent in StarterGui und werden von Roblox beim Spawn in      ║
	║  PlayerGui geklont.                                                ║
	║                                                                    ║
	║  Dieses Script darf:                                               ║
	║    • auf die vorhandenen Instanzen warten                          ║
	║    • Events an sie binden (Button-Klicks, Slot-Klicks)             ║
	║    • SlotTemplate KLONEN, um Overflow-Einträge zu rendern          ║
	║    • Labels, Stroke-Farbe, Icon-Image der geklonten Slots setzen   ║
	║                                                                    ║
	║  Dieses Script darf NICHT:                                         ║
	║    • Instance.new("ScreenGui")/Frame/Button-Strukturen neu bauen   ║
	║    • InventoryGui oder dessen hand-authorisierte Kinder verändern  ║
	║    • die alte dynamische ScreenGui "InventoryUI" wiedereinführen   ║
	║                                                                    ║
	║  Siehe CLAUDE.md → "UI-Eigentum (Pflicht-Hands-off)".              ║
	║                                                                    ║
	║  Required tree (names are load-bearing):                           ║
	║    InventoryGui (ScreenGui, ResetOnSpawn=false, IgnoreGuiInset=t)  ║
	║    ├─ ToggleButton (ImageButton, top-left, circular)               ║
	║    │    └─ HoverScale (UIScale)                                    ║
	║    └─ Panel (Frame, Visible=false)                                 ║
	║         ├─ UIScale                                                 ║
	║         ├─ TitleBar > CloseButton (TextButton)                     ║
	║         ├─ HotbarSection > SlotRow > HotbarSlot_1..HotbarSlot_9    ║
	║         └─ OverflowSection                                         ║
	║              ├─ ScrollFrame (ScrollingFrame)                       ║
	║              ├─ SlotTemplate (Frame, Visible=false)                ║
	║              └─ EmptyLabel (TextLabel)                             ║
	║                                                                    ║
	║  Each slot (HotbarSlot_N and SlotTemplate) must contain:           ║
	║    UIStroke, NameLabel, RarityBar, Icon (ImageLabel),              ║
	║    ClickDetector (TextButton that fills the slot).                 ║
	╚════════════════════════════════════════════════════════════════════╝
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local BrainrotData = require(game.ReplicatedStorage.Shared.BrainrotData)
local RarityConfig = require(game.ReplicatedStorage.Shared.RarityConfig)
local ShopData = require(game.ReplicatedStorage.Shared.ShopData)

local GearIcons = require(script.Parent:WaitForChild("GearIcons"))

local Remotes = game.ReplicatedStorage.Remotes

local InventoryClient = {}

-- ============================================================
-- TYPES
-- ============================================================

type BrainrotEntry = {
    brainrotName: string,
    rarity: string?,
    stolenFrom: any?,
    timestamp: number?,
}

type GearState = {
    ownedGears: { [string]: boolean },
    hotbar: { [number]: string }, -- sparse; empty slots omitted
    hotbarBrainrots: { [number]: BrainrotEntry }, -- sparse; empty slots omitted
    equippedSlot: number,
}

type Refs = {
    screenGui: ScreenGui,
    panel: Frame,
    panelScale: UIScale,
    toggleButton: ImageButton,
    hoverScale: UIScale,
    closeButton: TextButton,
    hotbarSlots: { [number]: Frame },
    scrollFrame: ScrollingFrame,
    slotTemplate: Frame,
    emptyLabel: TextLabel,
}

-- ============================================================
-- CONSTANTS
-- ============================================================

local HOTBAR_SIZE: number = ShopData.HOTBAR_SIZE or 9
local DEFAULT_STROKE: Color3 = Color3.fromRGB(140, 90, 220)
local TWEEN_HOVER = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local TWEEN_TAP_DOWN = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local TWEEN_TAP_UP = TweenInfo.new(0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local TWEEN_OPEN = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local TWEEN_CLOSE = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

-- ============================================================
-- STATE
-- ============================================================

local refs: Refs? = nil
local isOpen: boolean = false
local lastGearState: GearState = { ownedGears = {}, hotbar = {}, hotbarBrainrots = {}, equippedSlot = 0 }
local lastInventory: { BrainrotEntry } = {}
local overflowSlots: { Frame } = {}
local slotConnections: { [Instance]: RBXScriptConnection } = {}

-- Drag-and-drop state. When the user presses MouseButton1 on a slot, we
-- remember what's underneath and start tracking mouse position. Drop on
-- another slot fires the appropriate remote.
type DragSource = {
    kind: "hotbar" | "inventory",
    slot: number?, -- hotbar slot if kind == "hotbar"
    index: number?, -- inventory index if kind == "inventory"
    ghost: Frame?,
}
local activeDrag: DragSource? = nil
local dragMoveConn: RBXScriptConnection? = nil
local dragEndConn: RBXScriptConnection? = nil
local overflowSlotToIndex: { [Frame]: number } = {}

-- ============================================================
-- HELPERS
-- ============================================================

local function findGearById(id: string): any?
    for _, g in ipairs(ShopData.gears) do
        if g.id == id then
            return g
        end
    end
    return nil
end

--- UpdateGearState sends hotbar as a dense array of gearId strings with ""
--- for empty slots. GetPlayerData returns the raw sparse map. Normalize both
--- to a sparse map {[slot] = gearId} where empty slots are nil.
local function normalizeHotbar(raw: { [number]: any }): { [number]: string }
    local out: { [number]: string } = {}
    for slot = 1, HOTBAR_SIZE do
        local v = raw[slot]
        if type(v) == "string" and v ~= "" then
            out[slot] = v
        end
    end
    return out
end

--- Normalize hotbarBrainrots (dense with `false` for empty, or sparse) to
--- sparse `{[slot] = brainrotEntry}`.
local function normalizeHotbarBrainrots(raw: { [number]: any }): { [number]: BrainrotEntry }
    local out: { [number]: BrainrotEntry } = {}
    if type(raw) ~= "table" then
        return out
    end
    for slot = 1, HOTBAR_SIZE do
        local v = raw[slot]
        if type(v) == "table" and type(v.brainrotName) == "string" then
            out[slot] = v
        end
    end
    return out
end

local function tweenScale(obj: UIScale, target: number, info: TweenInfo)
    TweenService:Create(obj, info, { Scale = target }):Play()
end

-- ============================================================
-- EXTRACT REFS  (walks the hand-authored StarterGui tree)
-- ============================================================

local function extractRefs(screenGui: ScreenGui): Refs
    local toggleButton = screenGui:WaitForChild("ToggleButton") :: ImageButton
    local hoverScale = toggleButton:WaitForChild("HoverScale") :: UIScale

    local panel = screenGui:WaitForChild("Panel") :: Frame
    local panelScale = panel:WaitForChild("UIScale") :: UIScale

    local titleBar = panel:WaitForChild("TitleBar") :: Frame
    local closeButton = titleBar:WaitForChild("CloseButton") :: TextButton

    local hotbarSection = panel:WaitForChild("HotbarSection") :: Frame
    local slotRow = hotbarSection:WaitForChild("SlotRow") :: Frame
    local hotbarSlots: { [number]: Frame } = {}
    for i = 1, HOTBAR_SIZE do
        hotbarSlots[i] = slotRow:WaitForChild("HotbarSlot_" .. i) :: Frame
    end

    local overflowSection = panel:WaitForChild("OverflowSection") :: Frame
    local scrollFrame = overflowSection:WaitForChild("ScrollFrame") :: ScrollingFrame
    local slotTemplate = overflowSection:WaitForChild("SlotTemplate") :: Frame
    local emptyLabel = overflowSection:WaitForChild("EmptyLabel") :: TextLabel

    return {
        screenGui = screenGui,
        panel = panel,
        panelScale = panelScale,
        toggleButton = toggleButton,
        hoverScale = hoverScale,
        closeButton = closeButton,
        hotbarSlots = hotbarSlots,
        scrollFrame = scrollFrame,
        slotTemplate = slotTemplate,
        emptyLabel = emptyLabel,
    }
end

-- ============================================================
-- SLOT PAINTING
-- ============================================================

local function paintSlot(slot: Frame, tint: Color3, name: string, iconImage: string, isEquipped: boolean)
    local stroke = slot:FindFirstChildOfClass("UIStroke")
    if stroke then
        stroke.Color = tint
        stroke.Thickness = isEquipped and 3 or 2
    end
    local rarityBar = slot:FindFirstChild("RarityBar")
    if rarityBar and rarityBar:IsA("GuiObject") then
        rarityBar.BackgroundColor3 = tint
        rarityBar.Visible = true
    end
    local nameLabel = slot:FindFirstChild("NameLabel")
    if nameLabel and nameLabel:IsA("TextLabel") then
        nameLabel.Text = name
    end
    local icon = slot:FindFirstChild("Icon")
    if icon and icon:IsA("ImageLabel") then
        if iconImage ~= "" then
            icon.Image = iconImage
            icon.ImageColor3 = Color3.fromRGB(255, 255, 255)
        else
            icon.ImageColor3 = tint
        end
    end
end

local function clearSlot(slot: Frame)
    local stroke = slot:FindFirstChildOfClass("UIStroke")
    if stroke then
        stroke.Color = DEFAULT_STROKE
        stroke.Thickness = 2
    end
    local rarityBar = slot:FindFirstChild("RarityBar")
    if rarityBar and rarityBar:IsA("GuiObject") then
        rarityBar.Visible = false
    end
    local nameLabel = slot:FindFirstChild("NameLabel")
    if nameLabel and nameLabel:IsA("TextLabel") then
        nameLabel.Text = ""
    end
    local icon = slot:FindFirstChild("Icon")
    if icon and icon:IsA("ImageLabel") then
        icon.Image = ""
        icon.ImageColor3 = Color3.fromRGB(255, 255, 255)
    end
end

local function wireSlotClick(slot: Frame, onClick: () -> ())
    local btn = slot:FindFirstChild("ClickDetector")
    if not (btn and btn:IsA("TextButton")) then
        return
    end
    local old = slotConnections[btn]
    if old then
        old:Disconnect()
    end
    slotConnections[btn] = (btn :: TextButton).MouseButton1Click:Connect(onClick)
end

-- ============================================================
-- RENDER
-- ============================================================

local function renderHotbar()
    local r = refs
    if not r then
        return
    end
    for slot = 1, HOTBAR_SIZE do
        local slotFrame = r.hotbarSlots[slot]
        local gearId = lastGearState.hotbar[slot]
        local brainrot = lastGearState.hotbarBrainrots[slot]
        if gearId and gearId ~= "" then
            local gear = findGearById(gearId)
            local tint = (gear and gear.colors and gear.colors.primary) or DEFAULT_STROKE
            local name = (gear and gear.name) or gearId
            local icon = GearIcons.getHotbar(gearId)
            paintSlot(slotFrame, tint, name, icon, slot == lastGearState.equippedSlot)
        elseif brainrot and type(brainrot) == "table" then
            local name = brainrot.brainrotName or "?"
            local rarityKey = brainrot.rarity or (BrainrotData[name] and BrainrotData[name].rarity) or "Common"
            local rarityInfo = RarityConfig[rarityKey]
            local tint = (rarityInfo and rarityInfo.color) or DEFAULT_STROKE
            paintSlot(slotFrame, tint, name, "", slot == lastGearState.equippedSlot)
        else
            clearSlot(slotFrame)
        end
        local slotNumber = slot
        -- Click = equip/unequip (server is authoritative; no-op on empty slots).
        wireSlotClick(slotFrame, function()
            Remotes.SelectHotbarSlot:FireServer(slotNumber)
        end)
    end
end

local function clearOverflow()
    for _, s in ipairs(overflowSlots) do
        local btn = s:FindFirstChild("ClickDetector")
        if btn then
            local conn = slotConnections[btn]
            if conn then
                conn:Disconnect()
                slotConnections[btn] = nil
            end
        end
        s:Destroy()
    end
    table.clear(overflowSlots)
end

local function buildOverflowSlot(): Frame
    local r = assert(refs, "[InventoryClient] refs unresolved")
    local cloned = r.slotTemplate:Clone()
    cloned.Name = "OverflowSlot"
    cloned.Visible = true
    cloned.Parent = r.scrollFrame
    table.insert(overflowSlots, cloned)
    return cloned
end

local function renderOverflow()
    local r = refs
    if not r then
        return
    end
    clearOverflow()
    table.clear(overflowSlotToIndex)

    local total = #lastInventory
    r.emptyLabel.Visible = total == 0

    for index, item in ipairs(lastInventory) do
        local slot = buildOverflowSlot()
        local info = BrainrotData[item.brainrotName]
        local rarityKey = (info and info.rarity) or item.rarity or "Common"
        local rarityInfo = RarityConfig[rarityKey]
        local tint = (rarityInfo and rarityInfo.color) or Color3.fromRGB(150, 150, 150)
        local name = item.brainrotName or "?"
        paintSlot(slot, tint, name, "", false)
        overflowSlotToIndex[slot] = index
        local idx = index
        -- Click: auto-promote into first free hotbar slot.
        wireSlotClick(slot, function()
            Remotes.MoveFromInventory:FireServer(idx)
        end)
    end
end

-- Forward declarations: these are called earlier in the file than their bodies.
local wireDragOnSlots: () -> ()
local cancelDrag: () -> ()

local function refreshAll()
    renderHotbar()
    renderOverflow()
    wireDragOnSlots() -- re-bind after DOM mutations (overflow slots recloned each render)
end

-- ============================================================
-- DRAG & DROP
-- ============================================================

local DRAG_THRESHOLD_PX = 6
local HIGHLIGHT_COLOR = Color3.fromRGB(255, 220, 60)
local HIGHLIGHT_THICKNESS = 3

-- The slot currently painted with the drop-target highlight (if any).
-- Tracked so we can revert its stroke when the mouse moves off it.
local highlightedSlot: Frame? = nil
local highlightedOriginalColor: Color3? = nil
local highlightedOriginalThickness: number? = nil

local function pointInFrame(frame: GuiObject, x: number, y: number): boolean
    local pos = frame.AbsolutePosition
    local size = frame.AbsoluteSize
    return x >= pos.X and x <= pos.X + size.X and y >= pos.Y and y <= pos.Y + size.Y
end

local function clearHighlight()
    if highlightedSlot and highlightedSlot.Parent then
        local stroke = highlightedSlot:FindFirstChildOfClass("UIStroke")
        if stroke then
            if highlightedOriginalColor then
                stroke.Color = highlightedOriginalColor
            end
            if highlightedOriginalThickness then
                stroke.Thickness = highlightedOriginalThickness
            end
        end
    end
    highlightedSlot = nil
    highlightedOriginalColor = nil
    highlightedOriginalThickness = nil
end

local function setHighlight(slotFrame: Frame?)
    if slotFrame == highlightedSlot then
        return
    end
    clearHighlight()
    if not slotFrame then
        return
    end
    local stroke = slotFrame:FindFirstChildOfClass("UIStroke")
    if not stroke then
        return
    end
    highlightedSlot = slotFrame
    highlightedOriginalColor = stroke.Color
    highlightedOriginalThickness = stroke.Thickness
    stroke.Color = HIGHLIGHT_COLOR
    stroke.Thickness = HIGHLIGHT_THICKNESS
end

local function resolveDropTarget(mouseX: number, mouseY: number): DragSource?
    local r = refs
    if not r then
        return nil
    end
    for slotNum = 1, HOTBAR_SIZE do
        local f = r.hotbarSlots[slotNum]
        if f and pointInFrame(f, mouseX, mouseY) then
            return { kind = "hotbar" :: "hotbar", slot = slotNum }
        end
    end
    for frame, idx in pairs(overflowSlotToIndex) do
        if frame.Parent and pointInFrame(frame, mouseX, mouseY) then
            return { kind = "inventory" :: "inventory", index = idx }
        end
    end
    -- Dropping inside the scroll frame (but not on a specific slot) also counts
    -- as "to inventory" — picks a free index.
    if pointInFrame(r.scrollFrame, mouseX, mouseY) then
        return { kind = "inventory" :: "inventory" }
    end
    return nil
end

local function destroyGhost()
    if activeDrag and activeDrag.ghost then
        activeDrag.ghost:Destroy()
        activeDrag.ghost = nil
    end
end

local function createGhost(source: Frame): Frame
    local r = assert(refs, "[InventoryClient] refs unresolved")
    local ghost = source:Clone()
    ghost.Name = "DragGhost"
    ghost.Size = UDim2.fromOffset(source.AbsoluteSize.X, source.AbsoluteSize.Y)
    ghost.AnchorPoint = Vector2.new(0.5, 0.5)
    ghost.Active = false
    ghost.Parent = r.screenGui
    -- Disable any click detector on the ghost so it doesn't steal input.
    for _, desc in ipairs(ghost:GetDescendants()) do
        if desc:IsA("TextButton") or desc:IsA("ImageButton") then
            desc.Active = false
            desc.AutoButtonColor = false
        end
    end
    return ghost
end

--- Find the actual slot Frame at (x, y). Used for visual highlighting.
local function resolveDropTargetFrame(mouseX: number, mouseY: number): Frame?
    local r = refs
    if not r then
        return nil
    end
    for slotNum = 1, HOTBAR_SIZE do
        local f = r.hotbarSlots[slotNum]
        if f and pointInFrame(f, mouseX, mouseY) then
            return f
        end
    end
    for frame, _ in pairs(overflowSlotToIndex) do
        if frame.Parent and pointInFrame(frame, mouseX, mouseY) then
            return frame
        end
    end
    return nil
end

--- Tear down all drag state without firing any server remote. Called from
--- endDrag after a commit, and from closePanel / safety nets to abort a
--- drag that should not complete.
cancelDrag = function()
    destroyGhost()
    clearHighlight()
    if dragMoveConn then
        dragMoveConn:Disconnect()
        dragMoveConn = nil
    end
    if dragEndConn then
        dragEndConn:Disconnect()
        dragEndConn = nil
    end
    activeDrag = nil
end

local function endDrag(mouseX: number, mouseY: number, committed: boolean)
    if not activeDrag then
        return
    end
    local source = activeDrag
    local target = committed and resolveDropTarget(mouseX, mouseY) or nil
    cancelDrag()

    if not target then
        return
    end

    if source.kind == "hotbar" and target.kind == "hotbar" then
        if source.slot ~= target.slot then
            Remotes.SwapHotbarSlots:FireServer(source.slot, target.slot)
        end
    elseif source.kind == "hotbar" and target.kind == "inventory" then
        Remotes.MoveToInventory:FireServer(source.slot)
    elseif source.kind == "inventory" and target.kind == "hotbar" then
        Remotes.MoveFromInventory:FireServer(source.index, target.slot)
    end
    -- inventory → inventory drops are intentionally ignored (reordering within
    -- inventory is not a supported server-side operation yet).
end

local function beginDrag(source: DragSource, sourceFrame: Frame, startX: number, startY: number)
    source.ghost = createGhost(sourceFrame)
    activeDrag = source

    local function updateGhost(x: number, y: number)
        if activeDrag and activeDrag.ghost then
            activeDrag.ghost.Position = UDim2.fromOffset(x, y)
        end
        setHighlight(resolveDropTargetFrame(x, y))
    end
    updateGhost(startX, startY)

    dragMoveConn = UserInputService.InputChanged:Connect(function(input)
        if
            input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch
        then
            updateGhost(input.Position.X, input.Position.Y)
        end
    end)
    dragEndConn = UserInputService.InputEnded:Connect(function(input)
        if
            input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch
        then
            endDrag(input.Position.X, input.Position.Y, true)
        end
    end)
end

local function attachDragToSlot(slotFrame: Frame, source: DragSource)
    local clickDetector = slotFrame:FindFirstChild("ClickDetector")
    if not (clickDetector and clickDetector:IsA("TextButton")) then
        return
    end
    clickDetector.MouseButton1Down:Connect(function(x, y)
        -- Hotbar slots with nothing in them shouldn't start a drag.
        if source.kind == "hotbar" and source.slot then
            local s = source.slot :: number
            local hasGear = lastGearState.hotbar[s] and lastGearState.hotbar[s] ~= ""
            local hasBrainrot = lastGearState.hotbarBrainrots[s] and type(lastGearState.hotbarBrainrots[s]) == "table"
            if not hasGear and not hasBrainrot then
                return
            end
        end
        -- Start drag after a small movement threshold (so plain clicks still
        -- register as equip/unequip via the existing MouseButton1Click handler).
        local startX, startY = x, y
        local moveConn
        moveConn = UserInputService.InputChanged:Connect(function(input)
            if input.UserInputType ~= Enum.UserInputType.MouseMovement then
                return
            end
            local dx = input.Position.X - startX
            local dy = input.Position.Y - startY
            if (dx * dx + dy * dy) >= DRAG_THRESHOLD_PX * DRAG_THRESHOLD_PX then
                if moveConn then
                    moveConn:Disconnect()
                    moveConn = nil
                end
                beginDrag(source, slotFrame, input.Position.X, input.Position.Y)
            end
        end)
        local upConn
        upConn = UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 then
                if moveConn then
                    moveConn:Disconnect()
                end
                if upConn then
                    upConn:Disconnect()
                end
            end
        end)
    end)
end

wireDragOnSlots = function()
    local r = refs
    if not r then
        return
    end
    -- Re-binding is fine because Down-handlers close over the slot frame; stale
    -- connections on destroyed/recloned frames GC automatically.
    for slot = 1, HOTBAR_SIZE do
        attachDragToSlot(r.hotbarSlots[slot], { kind = "hotbar", slot = slot })
    end
    for frame, idx in pairs(overflowSlotToIndex) do
        attachDragToSlot(frame, { kind = "inventory", index = idx })
    end
end

-- ============================================================
-- OPEN / CLOSE
-- ============================================================

local function openPanel()
    local r = refs
    if not r or isOpen then
        return
    end
    isOpen = true
    r.panel.Visible = true
    r.panelScale.Scale = 0.9
    tweenScale(r.panelScale, 1, TWEEN_OPEN)
    refreshAll()
end

local function closePanel()
    local r = refs
    if not r or not isOpen then
        return
    end
    -- Abort any in-flight drag so the ghost / highlight don't outlive the panel.
    if activeDrag then
        cancelDrag()
    end
    isOpen = false
    local tween = TweenService:Create(r.panelScale, TWEEN_CLOSE, { Scale = 0.9 })
    tween:Play()
    tween.Completed:Connect(function()
        if not isOpen and refs then
            refs.panel.Visible = false
        end
    end)
end

local function togglePanel()
    if isOpen then
        closePanel()
    else
        openPanel()
    end
end

-- ============================================================
-- BUTTON WIRING
-- ============================================================

local function wireToggleButton()
    local r = assert(refs, "[InventoryClient] refs unresolved")
    r.toggleButton.MouseButton1Click:Connect(togglePanel)
    r.toggleButton.MouseEnter:Connect(function()
        tweenScale(r.hoverScale, 1.08, TWEEN_HOVER)
    end)
    r.toggleButton.MouseLeave:Connect(function()
        tweenScale(r.hoverScale, 1.0, TWEEN_HOVER)
    end)
    r.toggleButton.MouseButton1Down:Connect(function()
        tweenScale(r.hoverScale, 0.92, TWEEN_TAP_DOWN)
    end)
    r.toggleButton.MouseButton1Up:Connect(function()
        tweenScale(r.hoverScale, 1.08, TWEEN_TAP_UP)
    end)
end

local function wireCloseButton()
    local r = assert(refs, "[InventoryClient] refs unresolved")
    r.closeButton.MouseButton1Click:Connect(closePanel)
end

-- ============================================================
-- PUBLIC API
-- ============================================================

function InventoryClient.open()
    openPanel()
end

function InventoryClient.close()
    closePanel()
end

function InventoryClient.toggle()
    togglePanel()
end

function InventoryClient.isVisible(): boolean
    return isOpen
end

-- ============================================================
-- INIT
-- ============================================================

function InventoryClient.init()
    local player = Players.LocalPlayer
    assert(player, "[InventoryClient] LocalPlayer missing — run this on the client.")

    local pg = player:WaitForChild("PlayerGui")
    local screenGui = pg:WaitForChild("InventoryGui") :: ScreenGui

    refs = extractRefs(screenGui)

    local r = assert(refs, "[InventoryClient] extractRefs returned nil")
    r.panel.Visible = false
    r.emptyLabel.Visible = true

    wireToggleButton()
    wireCloseButton()

    -- Pull initial state. Panel is closed so a background fetch is enough;
    -- later UpdateGearState / UpdateInventory pushes will keep us in sync.
    task.spawn(function()
        local data = Remotes.GetPlayerData:InvokeServer()
        if type(data) == "table" then
            lastGearState = {
                ownedGears = data.ownedGears or {},
                hotbar = normalizeHotbar(data.hotbar or {}),
                hotbarBrainrots = normalizeHotbarBrainrots(data.hotbarBrainrots or {}),
                equippedSlot = data.equippedSlot or 0,
            }
        end
        local inv = Remotes.GetInventory:InvokeServer()
        if type(inv) == "table" then
            lastInventory = inv
        end
        refreshAll()
    end)

    Remotes.UpdateGearState.OnClientEvent:Connect(function(payload)
        if typeof(payload) ~= "table" then
            return
        end
        lastGearState = {
            ownedGears = payload.ownedGears or {},
            hotbar = normalizeHotbar(payload.hotbar or {}),
            hotbarBrainrots = normalizeHotbarBrainrots(payload.hotbarBrainrots or {}),
            equippedSlot = payload.equippedSlot or 0,
        }
        -- UpdateGearState also carries the overflow inventory now, so keep both
        -- in sync in one push.
        if type(payload.inventory) == "table" then
            lastInventory = payload.inventory
        end
        if isOpen then
            refreshAll()
        end
    end)

    Remotes.UpdateInventory.OnClientEvent:Connect(function(newInventory)
        lastInventory = newInventory or {}
        if isOpen then
            refreshAll()
        end
    end)

    Remotes.BrainrotPlaced.OnClientEvent:Connect(function()
        task.spawn(function()
            local inv = Remotes.GetInventory:InvokeServer()
            if type(inv) == "table" then
                lastInventory = inv
                if isOpen then
                    refreshAll()
                end
            end
        end)
    end)

    print("[InventoryClient] Initialized.")
end

return InventoryClient
