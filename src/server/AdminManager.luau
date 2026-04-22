--[[
	AdminManager Module
	Thin dispatcher that routes admin chat messages + AdminCommand-Remote
	calls through the CommandRegistry. All real authorization lives here —
	no one below this layer is allowed to execute a command without the
	isAdmin() check passing.

	Security guarantees:
	    - Commands fire ONLY if player.UserId is in AdminConfig.adminUserIds
	    - Non-admin attempts are logged (warn) and silently dropped
	    - The client never touches player data directly; it sends a string
	      command line, server parses and validates everything
]]

local Players = game:GetService("Players")

local AdminCommands = require(script.Parent.admin.AdminCommands)
local AdminConfig = require(game.ReplicatedStorage.Shared.AdminConfig)
local Registry = require(script.Parent.admin.CommandRegistry)

local Remotes = game.ReplicatedStorage.Remotes

local AdminManager = {}

-- ============================================================
-- AUTH
-- ============================================================

local function isAdmin(player: Player): boolean
    return AdminConfig.adminUserIds[player.UserId] == true
end

-- ============================================================
-- LOG PIPELINE
-- ============================================================

--- Build a logFn that sends output back to the admin (and optionally
--- broadcasts to every admin currently online).
local function makeLogFn(admin: Player)
    return function(level: string, msg: string, broadcast: boolean?)
        -- Server-side console log for forensics
        if level == "error" then
            warn("[Admin/" .. admin.Name .. "] ERROR: " .. msg)
        else
            print("[Admin/" .. admin.Name .. "] " .. msg)
        end
        -- Admin UI log
        local line = string.format("[%s] %s", level, msg)
        if broadcast then
            for _, p in ipairs(Players:GetPlayers()) do
                if isAdmin(p) then
                    Remotes.AdminLog:FireClient(p, line)
                end
            end
        else
            Remotes.AdminLog:FireClient(admin, line)
        end
    end
end

-- ============================================================
-- COMMAND LINE DISPATCH
-- ============================================================

local function runCommandLine(admin: Player, line: string)
    if not isAdmin(admin) then
        warn("[AdminManager] Non-admin attempt: " .. admin.Name .. " line=" .. tostring(line))
        return
    end
    if type(line) ~= "string" or line == "" then
        return
    end
    local logFn = makeLogFn(admin)
    -- Echo the line so the admin sees what was sent
    logFn("echo", line)
    Registry.dispatch(admin, line, logFn)
end

-- ============================================================
-- REMOTE-EVENT COMPAT
-- ============================================================

--- Accept BOTH calling shapes:
---   1) FireServer(line: string)                 -- new console
---   2) FireServer(command: string, args: {})    -- old quick-button UI
local function handleRemote(admin: Player, a: any, b: any)
    if type(a) ~= "string" then
        return
    end

    -- Shape 2: legacy (command, argsTable)
    if type(b) == "table" then
        local parts = { a }
        for _, v in ipairs(b) do
            table.insert(parts, tostring(v))
        end
        runCommandLine(admin, table.concat(parts, " "))
        return
    end

    -- Shape 1: a single line
    runCommandLine(admin, a)
end

-- ============================================================
-- CHAT DISPATCH
-- ============================================================

local function attachChatHandler(player: Player)
    player.Chatted:Connect(function(message)
        if type(message) ~= "string" then
            return
        end
        if string.sub(message, 1, 1) ~= "/" then
            return
        end
        if not isAdmin(player) then
            return
        end
        runCommandLine(player, message)
    end)
end

-- ============================================================
-- INIT
-- ============================================================

function AdminManager.init()
    -- Wire the command module to its server-side dependencies.
    AdminCommands.init({
        PlayerManager = require(script.Parent.PlayerManager),
        MoneyManager = require(script.Parent.MoneyManager),
        ShopManager = require(script.Parent.ShopManager),
        NPCBaseManager = require(script.Parent.NPCBaseManager),
        EventManager = require(script.Parent.EventManager),
    })

    Remotes.AdminCommand.OnServerEvent:Connect(handleRemote)

    Players.PlayerAdded:Connect(attachChatHandler)
    for _, p in ipairs(Players:GetPlayers()) do
        attachChatHandler(p)
    end

    print("[AdminManager] Initialized with " .. #Registry.getAllCommands() .. " commands.")
end

return AdminManager
