--[[
	Util Module
	Shared utility functions used across client and server scripts.
]]

local Util = {}

--- Format a number with comma separators for display (e.g., 1250000 -> "$1,250,000")
--- @param amount number The money value to format
--- @return string The formatted string with $ prefix
function Util.formatMoney(amount: number): string
    local formatted = tostring(math.floor(amount))
    -- Insert commas from right to left
    local result = ""
    local count = 0
    for i = #formatted, 1, -1 do
        count = count + 1
        result = string.sub(formatted, i, i) .. result
        if count % 3 == 0 and i > 1 then
            result = "," .. result
        end
    end
    return "$" .. result
end

--- Compact money format for tight UI spaces (e.g. 1_250_000 -> "$1.2M").
--- Uses short-scale suffixes up to Decillion so it can render the late-game
--- gear prices (Nebula Carpet etc.) without wrapping.
local MONEY_SUFFIXES = {
    { 1e33, "Dc" },
    { 1e30, "No" },
    { 1e27, "Oc" },
    { 1e24, "Sp" },
    { 1e21, "Sx" },
    { 1e18, "Qi" },
    { 1e15, "Qa" },
    { 1e12, "T" },
    { 1e9, "B" },
    { 1e6, "M" },
    { 1e3, "K" },
}

function Util.formatMoneyCompact(amount: number): string
    if amount < 1000 then
        return "$" .. tostring(math.floor(amount))
    end
    for _, pair in ipairs(MONEY_SUFFIXES) do
        local threshold, suffix = pair[1], pair[2]
        if amount >= threshold then
            local value = amount / threshold
            -- One decimal for single-digit, none for two-digit+ (keeps width tight)
            if value < 10 then
                return string.format("$%.1f%s", value, suffix)
            end
            return string.format("$%d%s", math.floor(value), suffix)
        end
    end
    return "$" .. tostring(math.floor(amount))
end

--- Format seconds into human-readable time string (e.g., 3661 -> "1h 1m 1s")
--- @param seconds number Total seconds
--- @return string Formatted time string
function Util.formatTime(seconds: number): string
    local s = math.floor(seconds)
    local h = math.floor(s / 3600)
    local m = math.floor((s % 3600) / 60)
    local sec = s % 60
    return string.format("%dh %dm %ds", h, m, sec)
end

--- Format seconds into MM:SS countdown string (e.g., 185 -> "3:05")
--- @param seconds number Remaining seconds
--- @return string Formatted countdown
function Util.formatCountdown(seconds: number): string
    local s = math.max(0, math.floor(seconds))
    local m = math.floor(s / 60)
    local sec = s % 60
    return string.format("%d:%02d", m, sec)
end

--- Pick a random entry from a weighted pool table.
--- Each entry must have a `weight` field (number).
--- @param pool table Array of {weight = number, ...} entries
--- @return table The selected entry from the pool
function Util.weightedRandom(pool: { any }): any
    local totalWeight = 0
    for _, entry in ipairs(pool) do
        totalWeight = totalWeight + entry.weight
    end

    local roll = math.random() * totalWeight
    local cumulative = 0
    for _, entry in ipairs(pool) do
        cumulative = cumulative + entry.weight
        if roll <= cumulative then
            return entry
        end
    end

    -- Fallback (should never reach here)
    return pool[#pool]
end

--- Calculate the rebirth cost for a given rebirth level.
--- Uses the table from GameConfig for levels 1-4, then x5 multiplier for 5+.
--- @param level number The rebirth level the player wants to reach (1-indexed)
--- @param costTable table The rebirth costs table from GameConfig
--- @return number The cost in in-game dollars
function Util.getRebirthCost(level: number, costTable: { [number]: number }): number
    if costTable[level] then
        return costTable[level]
    end

    -- For levels beyond the table: find the highest defined cost and multiply by 5
    local maxDefined = 0
    local maxCost = 0
    for lvl, cost in pairs(costTable) do
        if lvl > maxDefined then
            maxDefined = lvl
            maxCost = cost
        end
    end

    -- Each level beyond maxDefined costs 5x the previous
    local result = maxCost
    for _ = maxDefined + 1, level do
        result = result * 5
    end
    return result
end

--- Deep copy a table (used for cloning default player data)
--- @param original table The table to copy
--- @return table A new independent copy
function Util.deepCopy(original: any): any
    if type(original) ~= "table" then
        return original
    end
    local copy = {}
    for key, value in pairs(original) do
        copy[Util.deepCopy(key)] = Util.deepCopy(value)
    end
    return copy
end

return Util
