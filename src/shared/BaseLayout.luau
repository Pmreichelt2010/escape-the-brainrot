--[[
	BaseLayout Module
	Computes the 4x2 grid of 8 identical rectangular bases from the two
	reference corner coordinates in GameConfig.

	The base size (X and Z extents) is derived from |CORNER_A - CORNER_B|.
	Base 1 sits exactly where CORNER_A/CORNER_B define it; bases 2..8 are
	offset by (baseSize + spacing) along X (columns) and Z (rows).
]]

local GameConfig = require(script.Parent.GameConfig)

local BaseLayout = {}

local function computeBaseSize(): Vector3
    local a = GameConfig.BASE_CORNER_A
    local b = GameConfig.BASE_CORNER_B
    local sizeX = math.abs(a.X - b.X)
    local sizeZ = math.abs(a.Z - b.Z)
    return Vector3.new(sizeX, GameConfig.BASE_PLATE_THICKNESS, sizeZ)
end

local function computeBaseCenterY(): number
    -- Both reference corners share the same Y — treat it as the top surface.
    -- Center Y is therefore that Y minus half the plate thickness.
    local topY = GameConfig.BASE_CORNER_A.Y
    return topY - (GameConfig.BASE_PLATE_THICKNESS * 0.5)
end

--- Return the base plate size (Vector3) shared by all bases.
function BaseLayout.getBaseSize(): Vector3
    return computeBaseSize()
end

--- Get the world-space center position of the base at (col, row) [1-indexed].
--- Base index layout:
---   Row 1: indices 1..4 (columns 1..4)
---   Row 2: indices 5..8 (columns 1..4)
function BaseLayout.getCenterForIndex(index: number): Vector3
    local cols = GameConfig.BASE_GRID_COLUMNS
    local rows = GameConfig.BASE_GRID_ROWS

    assert(index >= 1 and index <= cols * rows, "BaseLayout: invalid index " .. tostring(index))

    local col = ((index - 1) % cols) + 1 -- 1..cols
    local row = math.floor((index - 1) / cols) + 1 -- 1..rows

    local size = computeBaseSize()
    local spacing = GameConfig.BASE_GRID_SPACING

    -- Minimum X/Z of base 1 (col 1, row 1) from reference corners
    local minX = math.min(GameConfig.BASE_CORNER_A.X, GameConfig.BASE_CORNER_B.X)
    local minZ = math.min(GameConfig.BASE_CORNER_A.Z, GameConfig.BASE_CORNER_B.Z)

    -- Top-left corner of base 1 (min X, min Z) — other bases step in +X and +Z
    local centerX = minX + size.X * 0.5 + (col - 1) * (size.X + spacing)
    local centerZ = minZ + size.Z * 0.5 + (row - 1) * (size.Z + spacing)
    local centerY = computeBaseCenterY()

    return Vector3.new(centerX, centerY, centerZ)
end

--- Return the world-space slot positions (top surface) for a base given
--- its center. Slots are arranged in a 2x4 grid (2 rows, 4 cols) on the
--- plate surface, evenly spaced with a margin from the edges.
function BaseLayout.getSlotPositions(baseCenter: Vector3): { Vector3 }
    local size = computeBaseSize()
    local slotCols = 4
    local slotRows = 2

    -- Margin from plate edge so slots aren't flush against the border
    local marginX = size.X * 0.12
    local marginZ = size.Z * 0.18
    local usableX = size.X - marginX * 2
    local usableZ = size.Z - marginZ * 2
    local stepX = usableX / (slotCols - 1)
    local stepZ = usableZ / (slotRows - 1)

    local topY = baseCenter.Y + GameConfig.BASE_PLATE_THICKNESS * 0.5
    local originX = baseCenter.X - usableX * 0.5
    local originZ = baseCenter.Z - usableZ * 0.5

    local positions = {}
    for r = 1, slotRows do
        for c = 1, slotCols do
            local x = originX + (c - 1) * stepX
            local z = originZ + (r - 1) * stepZ
            positions[#positions + 1] = Vector3.new(x, topY, z)
        end
    end
    return positions
end

--- Return the maximum number of bases that fit in the grid (cols * rows).
function BaseLayout.getBaseCount(): number
    return GameConfig.BASE_GRID_COLUMNS * GameConfig.BASE_GRID_ROWS
end

return BaseLayout
