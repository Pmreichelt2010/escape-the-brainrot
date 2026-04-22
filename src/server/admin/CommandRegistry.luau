--[[
	CommandRegistry Module
	Server-side registry + dispatcher for admin commands.

	A command definition looks like:
	    {
	        name = "money",
	        aliases = {},
	        usage = "/money <user> <amount>",
	        description = "Setzt das Geld eines Spielers",
	        category = "money",
	        args = {
	            { name = "target", type = "player" },
	            { name = "amount", type = "number", min = 0 },
	        },
	        handler = function(ctx, target, amount) ... end,
	    }

	Arg types:
	    - "player"        -> resolveOnline(name) -> Player
	    - "offlinePlayer" -> resolveOnlineOrOffline(name) -> { online, userId, name }
	    - "number"        -> tonumber + optional min/max
	    - "string"        -> single token
	    - "text"          -> remaining tokens joined (must be the last arg)
	    - "gear"          -> ShopData.gears entry by id / camelCase / display

	A handler receives:
	    ctx   = { admin: Player, reply: (msg)->, success: (msg)->, error: (msg)-> }
	    ...   = the resolved arguments in definition order

	Handlers return nothing; they communicate via ctx.{reply,success,error}.
]]

local Players = game:GetService("Players")

local ShopData = require(game.ReplicatedStorage.Shared.ShopData)

local CommandRegistry = {}

local commands: { [string]: any } = {} -- keyed by lowercase name/alias
local registered: { any } = {} -- insertion order, for /help

-- ============================================================
-- GEAR-NAME RESOLVER
-- ============================================================

local gearIndex = nil :: any

local function normalizeName(s: string): string
    return string.lower(string.gsub(s, "[%s_%-]", ""))
end

local function buildGearIndex()
    gearIndex = {}
    for _, gear in ipairs(ShopData.gears) do
        gearIndex[normalizeName(gear.id)] = gear -- "gravitycoin1"
        gearIndex[normalizeName(gear.name)] = gear -- "gravitycoin1"
    end
end

function CommandRegistry.resolveGear(input: string)
    if not gearIndex then
        buildGearIndex()
    end
    if type(input) ~= "string" then
        return nil
    end
    return gearIndex[normalizeName(input)]
end

-- ============================================================
-- PLAYER RESOLVERS
-- ============================================================

--- Resolve an online player by exact/case-insensitive/prefix-unique match.
--- Returns (player, error_string). Ambiguous prefix = error.
function CommandRegistry.resolvePlayer(name: string): (Player?, string?)
    if type(name) ~= "string" or name == "" then
        return nil, "Kein Username angegeben"
    end
    local lower = string.lower(name)

    -- Exact
    for _, p in ipairs(Players:GetPlayers()) do
        if p.Name == name then
            return p, nil
        end
    end
    -- Case-insensitive
    local matches = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if string.lower(p.Name) == lower then
            return p, nil
        end
    end
    -- Prefix
    for _, p in ipairs(Players:GetPlayers()) do
        if string.sub(string.lower(p.Name), 1, #lower) == lower then
            table.insert(matches, p)
        end
        if string.lower(p.DisplayName) == lower then
            table.insert(matches, p)
        end
    end
    if #matches == 1 then
        return matches[1], nil
    end
    if #matches > 1 then
        return nil, "Mehrdeutig — mehrere Spieler matchen '" .. name .. "'"
    end
    return nil, "Spieler nicht gefunden: '" .. name .. "'"
end

--- Resolve a player online OR via Roblox's GetUserIdFromNameAsync.
--- For DATA-ONLY commands (/money /addmoney /removemoney /givegear etc).
--- Returns ({online, userId, name}, error_string).
function CommandRegistry.resolvePlayerOrOffline(name: string): (any?, string?)
    local player = CommandRegistry.resolvePlayer(name)
    if player then
        return { online = player, userId = player.UserId, name = player.Name }, nil
    end
    -- Offline lookup via Roblox API (may throw, always pcall)
    local ok, userId = pcall(function()
        return Players:GetUserIdFromNameAsync(name)
    end)
    if ok and type(userId) == "number" and userId > 0 then
        return { online = nil, userId = userId, name = name }, nil
    end
    return nil, "Spieler nicht gefunden (online/offline): '" .. name .. "'"
end

-- ============================================================
-- PARSER
-- ============================================================

--- Split a command line by whitespace, respecting simple double-quoted tokens.
local function tokenize(line: string): { string }
    local tokens = {}
    local buf = ""
    local inQuote = false
    for i = 1, #line do
        local c = string.sub(line, i, i)
        if c == '"' then
            inQuote = not inQuote
        elseif (c == " " or c == "\t") and not inQuote then
            if buf ~= "" then
                table.insert(tokens, buf)
                buf = ""
            end
        else
            buf = buf .. c
        end
    end
    if buf ~= "" then
        table.insert(tokens, buf)
    end
    return tokens
end

--- Strip a leading slash and split into (command, argsTable).
local function parseLine(line: string): (string?, { string })
    if type(line) ~= "string" then
        return nil, {}
    end
    line = (string.gsub(line, "^%s+", ""))
    line = (string.gsub(line, "%s+$", ""))
    if line == "" then
        return nil, {}
    end
    if string.sub(line, 1, 1) == "/" then
        line = string.sub(line, 2)
    end
    local tokens = tokenize(line)
    if #tokens == 0 then
        return nil, {}
    end
    local cmd = string.lower(table.remove(tokens, 1))
    return cmd, tokens
end

-- ============================================================
-- ARG COERCION
-- ============================================================

local function coerceArg(spec, rawValue: any, remaining: { string }, argIndex: number): (any?, string?)
    local t = spec.type

    if t == "player" then
        if type(rawValue) ~= "string" then
            return nil, "Arg '" .. spec.name .. "' fehlt"
        end
        local p, err = CommandRegistry.resolvePlayer(rawValue)
        if not p then
            return nil, err
        end
        return p, nil
    end

    if t == "offlinePlayer" then
        if type(rawValue) ~= "string" then
            return nil, "Arg '" .. spec.name .. "' fehlt"
        end
        return CommandRegistry.resolvePlayerOrOffline(rawValue)
    end

    if t == "number" then
        local n = tonumber(rawValue)
        if not n then
            return nil, "Arg '" .. spec.name .. "' muss eine Zahl sein"
        end
        if spec.min ~= nil and n < spec.min then
            return nil, "Arg '" .. spec.name .. "' muss >= " .. spec.min .. " sein"
        end
        if spec.max ~= nil and n > spec.max then
            return nil, "Arg '" .. spec.name .. "' muss <= " .. spec.max .. " sein"
        end
        return n, nil
    end

    if t == "string" then
        if type(rawValue) ~= "string" or rawValue == "" then
            return nil, "Arg '" .. spec.name .. "' fehlt"
        end
        return rawValue, nil
    end

    if t == "text" then
        -- Consume rawValue + everything still in `remaining`
        local parts = { tostring(rawValue or "") }
        for _, extra in ipairs(remaining) do
            table.insert(parts, extra)
        end
        local joined = table.concat(parts, " ")
        if spec.optional and joined == "" then
            return "", nil
        end
        if joined == "" then
            return nil, "Arg '" .. spec.name .. "' fehlt"
        end
        return joined, nil
    end

    if t == "gear" then
        if type(rawValue) ~= "string" then
            return nil, "Arg '" .. spec.name .. "' fehlt"
        end
        local gear = CommandRegistry.resolveGear(rawValue)
        if not gear then
            return nil, "Gear nicht gefunden: '" .. rawValue .. "'"
        end
        return gear, nil
    end

    return nil, "Unbekannter Arg-Typ: " .. tostring(t)
end

-- ============================================================
-- REGISTRY + DISPATCH
-- ============================================================

function CommandRegistry.register(def)
    assert(type(def.name) == "string" and def.name ~= "", "Command needs a name")
    assert(type(def.handler) == "function", "Command needs a handler")
    def.args = def.args or {}
    def.aliases = def.aliases or {}

    local key = string.lower(def.name)
    if commands[key] then
        warn("[CommandRegistry] Overwriting command: " .. def.name)
    end
    commands[key] = def
    for _, alias in ipairs(def.aliases) do
        commands[string.lower(alias)] = def
    end
    table.insert(registered, def)
end

function CommandRegistry.getCommand(name: string)
    if type(name) ~= "string" then
        return nil
    end
    return commands[string.lower(name)]
end

function CommandRegistry.getAllCommands()
    return registered
end

local function makeContext(admin: Player, logFn)
    local function line(level: string, msg: string)
        logFn(level, msg)
    end
    return {
        admin = admin,
        reply = function(msg)
            line("info", msg)
        end,
        success = function(msg)
            line("success", msg)
        end,
        error = function(msg)
            line("error", msg)
        end,
        -- allow handlers to talk to other admins
        broadcast = function(level, msg)
            logFn(level, msg, true)
        end,
    }
end

--- Dispatch a command line. `logFn(level, msg, broadcast?)` is how the
--- context talks back to the admin (or all admins if broadcast = true).
function CommandRegistry.dispatch(admin: Player, line: string, logFn: (string, string, boolean?) -> ())
    local cmdName, args = parseLine(line)
    if not cmdName then
        logFn("error", "Leerer Befehl")
        return
    end

    local def = commands[cmdName]
    if not def then
        logFn("error", "Unbekannter Befehl: /" .. cmdName .. "  (/help zeigt alle)")
        return
    end

    -- Coerce args in order
    local resolved = {}
    for i, spec in ipairs(def.args) do
        local raw = args[i]
        -- Pass remaining tokens for "text" types so they can join the rest.
        local remaining = {}
        if spec.type == "text" then
            for j = i + 1, #args do
                table.insert(remaining, args[j])
            end
        end
        local value, err = coerceArg(spec, raw, remaining, i)
        if err then
            logFn("error", err .. "  (Usage: " .. (def.usage or ("/" .. def.name)) .. ")")
            return
        end
        resolved[i] = value
        -- If this was a "text" consumer, stop reading further args
        if spec.type == "text" then
            break
        end
    end

    local ctx = makeContext(admin, logFn)

    local ok, err = pcall(def.handler, ctx, table.unpack(resolved))
    if not ok then
        warn("[CommandRegistry] Handler error for /" .. def.name .. ": " .. tostring(err))
        logFn("error", "Interner Fehler: " .. tostring(err))
    end
end

return CommandRegistry
