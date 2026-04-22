--[[
	AntiCheat Module
	Server-side validation utilities to prevent common exploits.

	Responsibilities:
	- Rate limiting per player per action
	- Distance/magnitude validation
	- Input sanitization
]]

local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)

local AntiCheat = {}

-- Track last action timestamps: [userId] = { [actionName] = tick() }
local lastActionTime = {}

-- ============================================================
-- PUBLIC API
-- ============================================================

--- Check if a player's action is within rate limit.
--- Returns true if allowed, false if too fast.
function AntiCheat.checkRateLimit(player: Player, action: string, cooldown: number?): boolean
    local userId = player.UserId
    local cd = cooldown or GameConfig.MAX_REMOTE_EVENT_FREQUENCY

    if not lastActionTime[userId] then
        lastActionTime[userId] = {}
    end

    local now = tick()
    local lastTime = lastActionTime[userId][action]

    if lastTime and (now - lastTime) < cd then
        return false
    end

    lastActionTime[userId][action] = now
    return true
end

--- Validate that two positions are within a maximum distance.
function AntiCheat.validateMagnitude(pos1: Vector3, pos2: Vector3, maxDist: number): boolean
    return (pos1 - pos2).Magnitude <= maxDist
end

--- Sanitize a string input (nil-safe, type-checked, length-limited).
function AntiCheat.sanitizeString(input: any, maxLength: number?): string?
    if type(input) ~= "string" then
        return nil
    end
    local limit = maxLength or 200
    if #input > limit then
        return nil
    end
    return input
end

--- Sanitize a number input (nil-safe, type-checked, range-limited).
function AntiCheat.sanitizeNumber(input: any, min: number?, max: number?): number?
    if type(input) ~= "number" then
        return nil
    end
    if input ~= input then
        return nil
    end -- NaN check
    if min and input < min then
        return nil
    end
    if max and input > max then
        return nil
    end
    return input
end

--- Clean up tracking data when a player leaves
function AntiCheat.cleanup(player: Player)
    lastActionTime[player.UserId] = nil
end

return AntiCheat
