--[[
	AdminCommands Module
	All concrete admin commands live here. Registration happens at module load.

	Commands are grouped by category; each registration is a single self-
	contained block so adding a new command is trivial.

	Handler semantics:
	    - ctx.success(msg)  -> green feedback
	    - ctx.error(msg)    -> red feedback
	    - ctx.reply(msg)    -> neutral info line
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local AdminConfig = require(game.ReplicatedStorage.Shared.AdminConfig)
local BrainrotData = require(game.ReplicatedStorage.Shared.BrainrotData)
local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
local RarityConfig = require(game.ReplicatedStorage.Shared.RarityConfig)
local ShopData = require(game.ReplicatedStorage.Shared.ShopData)
local Util = require(game.ReplicatedStorage.Shared.Util)

local Registry = require(script.Parent.CommandRegistry)

local Remotes = game.ReplicatedStorage.Remotes

local PlayerManager -- resolved on init
local MoneyManager
local ShopManager
local NPCBaseManager
local EventManager

local DEFAULT_WALK_SPEED = 16
local DEFAULT_JUMP_POWER = 50
local DEFAULT_GRAVITY = 196.2
local HOTBAR_SIZE = ShopData.HOTBAR_SIZE or 9

-- ============================================================
-- DATA HELPERS (support both online + offline targets)
-- ============================================================

--- Mutate a target's data using a writer function. Handles online + offline.
--- writer(data) is called with the current data table; mutations are saved.
--- Returns (ok, dataRef) — the dataRef reflects the post-mutation state.
local function mutateData(target, writer)
    local ok, data = PlayerManager.loadOfflineData(target.userId)
    if not ok or not data then
        return false, nil, "Daten von " .. target.name .. " konnten nicht geladen werden"
    end
    writer(data)
    PlayerManager.saveOfflineData(target.userId, data)
    return true, data
end

--- Push client-side refresh for gear state if target is online.
local function pushGearStateIfOnline(target)
    if target.online and ShopManager and ShopManager.pushGearState then
        ShopManager.pushGearState(target.online)
    end
end

local function pushInventoryIfOnline(target, data)
    if target.online then
        Remotes.UpdateInventory:FireClient(target.online, data.inventory)
    end
end

local function pushMoneyIfOnline(target, data)
    if target.online then
        Remotes.UpdateMoney:FireClient(target.online, data.money)
        local ls = target.online:FindFirstChild("leaderstats")
        if ls then
            local m = ls:FindFirstChild("Money")
            if m then
                m.Value = data.money
            end
        end
    end
end

local function firstFreeHotbarSlot(data): number?
    for slot = 1, HOTBAR_SIZE do
        if not data.hotbar[slot] then
            return slot
        end
    end
    return nil
end

local function findHotbarSlotFor(data, gearId: string): number?
    for slot = 1, HOTBAR_SIZE do
        if data.hotbar[slot] == gearId then
            return slot
        end
    end
    return nil
end

-- ============================================================
-- CHARACTER HELPERS (online only)
-- ============================================================

local function getCharHumRoot(player: Player)
    local character = player.Character
    if not character then
        return nil, nil, nil
    end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local hrp = character:FindFirstChild("HumanoidRootPart")
    return character, humanoid, hrp
end

-- ============================================================
-- GELD COMMANDS
-- ============================================================

Registry.register({
    name = "money",
    usage = "/money <user> <amount>",
    description = "Setzt das Geld eines Spielers auf einen exakten Wert",
    category = "Geld",
    args = {
        { name = "target", type = "offlinePlayer" },
        { name = "amount", type = "number", min = 0 },
    },
    handler = function(ctx, target, amount)
        if target.online then
            if MoneyManager.setMoney(target.online, amount) then
                ctx.success(target.name .. " hat jetzt $" .. amount)
            else
                ctx.error("setMoney fehlgeschlagen")
            end
        else
            local ok = mutateData(target, function(data)
                data.money = math.max(0, amount)
            end)
            if ok then
                ctx.success("Offline: " .. target.name .. " hat jetzt $" .. amount)
            else
                ctx.error("Konnte Offline-Daten nicht schreiben")
            end
        end
    end,
})

Registry.register({
    name = "addmoney",
    usage = "/addmoney <user> <amount>",
    description = "Fügt Geld hinzu",
    category = "Geld",
    args = {
        { name = "target", type = "offlinePlayer" },
        { name = "amount", type = "number", min = 1 },
    },
    handler = function(ctx, target, amount)
        if target.online then
            MoneyManager.addMoney(target.online, amount)
            ctx.success("+$" .. amount .. " an " .. target.name)
        else
            local ok = mutateData(target, function(data)
                data.money = (data.money or 0) + amount
            end)
            if ok then
                ctx.success("Offline: +$" .. amount .. " an " .. target.name)
            else
                ctx.error("Konnte Offline-Daten nicht schreiben")
            end
        end
    end,
})

Registry.register({
    name = "removemoney",
    usage = "/removemoney <user> <amount>",
    description = "Zieht Geld ab (nicht unter 0)",
    category = "Geld",
    args = {
        { name = "target", type = "offlinePlayer" },
        { name = "amount", type = "number", min = 1 },
    },
    handler = function(ctx, target, amount)
        if target.online then
            MoneyManager.setMoney(target.online, math.max(0, (MoneyManager.getMoney(target.online) - amount)))
            ctx.success("-$" .. amount .. " von " .. target.name)
        else
            mutateData(target, function(data)
                data.money = math.max(0, (data.money or 0) - amount)
            end)
            ctx.success("Offline: -$" .. amount .. " von " .. target.name)
        end
    end,
})

-- ============================================================
-- GEARS / INVENTAR
-- ============================================================

Registry.register({
    name = "givegear",
    usage = "/givegear <user> <gearName>",
    description = "Gibt einem Spieler ein Gear (RainbowCarpet, gravity_coin_1, ...)",
    category = "Gears",
    args = {
        { name = "target", type = "offlinePlayer" },
        { name = "gear", type = "gear" },
    },
    handler = function(ctx, target, gear)
        local result = mutateData(target, function(data)
            data.ownedGears = data.ownedGears or {}
            data.hotbar = data.hotbar or {}
            if data.ownedGears[gear.id] then
                return
            end
            data.ownedGears[gear.id] = true
            local slot = firstFreeHotbarSlot(data)
            if slot then
                data.hotbar[slot] = gear.id
            end
        end)
        if result then
            pushGearStateIfOnline(target)
            ctx.success(gear.name .. " an " .. target.name .. " vergeben")
        else
            ctx.error("Konnte Gear nicht vergeben")
        end
    end,
})

Registry.register({
    name = "removegear",
    usage = "/removegear <user> <gearName>",
    description = "Entfernt ein Gear ohne Refund",
    category = "Gears",
    args = {
        { name = "target", type = "offlinePlayer" },
        { name = "gear", type = "gear" },
    },
    handler = function(ctx, target, gear)
        mutateData(target, function(data)
            data.ownedGears = data.ownedGears or {}
            data.hotbar = data.hotbar or {}
            data.ownedGears[gear.id] = nil
            local slot = findHotbarSlotFor(data, gear.id)
            if slot then
                data.hotbar[slot] = nil
                if data.equippedSlot == slot then
                    data.equippedSlot = 0
                end
            end
        end)
        pushGearStateIfOnline(target)
        ctx.success(gear.name .. " von " .. target.name .. " entfernt")
    end,
})

Registry.register({
    name = "clearinventory",
    usage = "/clearinventory <user>",
    description = "Leert Brainrot-Inventar + alle Gears + Hotbar",
    category = "Gears",
    args = { { name = "target", type = "offlinePlayer" } },
    handler = function(ctx, target)
        local ok, data = mutateData(target, function(data)
            data.inventory = {}
            data.ownedGears = {}
            data.hotbar = {}
            data.equippedSlot = 0
        end)
        if ok then
            pushInventoryIfOnline(target, data)
            pushGearStateIfOnline(target)
            ctx.success("Inventar von " .. target.name .. " geleert")
        else
            ctx.error("Konnte Inventar nicht leeren")
        end
    end,
})

Registry.register({
    name = "fillinventory",
    usage = "/fillinventory <user>",
    description = "Test: gibt 1 von jedem Gear und je 1 Brainrot pro Rarität",
    category = "Gears",
    args = { { name = "target", type = "offlinePlayer" } },
    handler = function(ctx, target)
        local ok, data = mutateData(target, function(data)
            data.ownedGears = data.ownedGears or {}
            data.hotbar = data.hotbar or {}
            data.inventory = data.inventory or {}

            -- Give every gear + fill hotbar slots 1..9
            for i, gear in ipairs(ShopData.gears) do
                data.ownedGears[gear.id] = true
                if i <= HOTBAR_SIZE then
                    data.hotbar[i] = gear.id
                end
            end

            -- One brainrot per rarity (first match per rarity tier)
            local seenRarity = {}
            for name, info in pairs(BrainrotData) do
                if not seenRarity[info.rarity] then
                    seenRarity[info.rarity] = true
                    table.insert(data.inventory, {
                        brainrotName = name,
                        rarity = info.rarity,
                        stolenFrom = "Admin",
                        timestamp = os.time(),
                    })
                end
            end
        end)
        if ok then
            pushInventoryIfOnline(target, data)
            pushGearStateIfOnline(target)
            ctx.success("Test-Inventar für " .. target.name .. " gefüllt")
        else
            ctx.error("Konnte Test-Inventar nicht füllen")
        end
    end,
})

Registry.register({
    name = "gearlist",
    usage = "/gearlist",
    description = "Listet alle Gear-IDs und Display-Namen",
    category = "Utility",
    args = {},
    handler = function(ctx)
        ctx.reply("Verfügbare Gears:")
        for _, gear in ipairs(ShopData.gears) do
            ctx.reply(string.format("  %s  |  %s  |  %s", gear.name, gear.id, gear.kind))
        end
    end,
})

-- ============================================================
-- SPIELER-UTILITY (online only)
-- ============================================================

local function requireOnline(ctx, player)
    if not player or not player.Parent then
        ctx.error("Spieler muss online sein")
        return false
    end
    return true
end

Registry.register({
    name = "heal",
    usage = "/heal <user>",
    description = "Setzt Leben auf Maximum",
    category = "Spieler",
    args = { { name = "target", type = "player" } },
    handler = function(ctx, target)
        if not requireOnline(ctx, target) then
            return
        end
        local _, humanoid = getCharHumRoot(target)
        if humanoid then
            humanoid.Health = humanoid.MaxHealth
            ctx.success(target.Name .. " geheilt")
        else
            ctx.error("Kein Humanoid")
        end
    end,
})

Registry.register({
    name = "kill",
    usage = "/kill <user>",
    description = "Tötet den Spieler sofort",
    category = "Spieler",
    args = { { name = "target", type = "player" } },
    handler = function(ctx, target)
        if not requireOnline(ctx, target) then
            return
        end
        local _, humanoid = getCharHumRoot(target)
        if humanoid then
            humanoid.Health = 0
            ctx.success(target.Name .. " wurde gekillt")
        else
            ctx.error("Kein Humanoid")
        end
    end,
})

Registry.register({
    name = "speed",
    usage = "/speed <user> <value>",
    description = "Setzt WalkSpeed (0..500)",
    category = "Spieler",
    args = {
        { name = "target", type = "player" },
        { name = "value", type = "number", min = 0, max = 500 },
    },
    handler = function(ctx, target, value)
        if not requireOnline(ctx, target) then
            return
        end
        local _, humanoid = getCharHumRoot(target)
        if humanoid then
            humanoid.WalkSpeed = value
            ctx.success(target.Name .. " WalkSpeed = " .. value)
        else
            ctx.error("Kein Humanoid")
        end
    end,
})

Registry.register({
    name = "jump",
    usage = "/jump <user> <value>",
    description = "Setzt JumpPower (0..1000)",
    category = "Spieler",
    args = {
        { name = "target", type = "player" },
        { name = "value", type = "number", min = 0, max = 1000 },
    },
    handler = function(ctx, target, value)
        if not requireOnline(ctx, target) then
            return
        end
        local _, humanoid = getCharHumRoot(target)
        if humanoid then
            humanoid.UseJumpPower = true
            humanoid.JumpPower = value
            ctx.success(target.Name .. " JumpPower = " .. value)
        else
            ctx.error("Kein Humanoid")
        end
    end,
})

Registry.register({
    name = "gravity",
    usage = "/gravity <user> <value>",
    description = "Setzt Gravity pro Spieler via VectorForce (Default 196.2)",
    category = "Spieler",
    args = {
        { name = "target", type = "player" },
        { name = "value", type = "number", min = 0, max = 500 },
    },
    handler = function(ctx, target, value)
        if not requireOnline(ctx, target) then
            return
        end
        local _, _, hrp = getCharHumRoot(target)
        if not hrp then
            ctx.error("Kein HumanoidRootPart")
            return
        end

        -- Remove any existing admin override first
        local existingForce = hrp:FindFirstChild("AdminGravityForce")
        local existingAttach = hrp:FindFirstChild("AdminGravityAttachment")
        if existingForce then
            existingForce:Destroy()
        end
        if existingAttach then
            existingAttach:Destroy()
        end
        target.Character:SetAttribute("AdminGravityOverride", nil)

        -- Default → no override at all
        if math.abs(value - DEFAULT_GRAVITY) < 0.01 then
            ctx.success(target.Name .. " Gravity auf Default gesetzt")
            return
        end

        local attach = Instance.new("Attachment")
        attach.Name = "AdminGravityAttachment"
        attach.Parent = hrp

        local vf = Instance.new("VectorForce")
        vf.Name = "AdminGravityForce"
        vf.Attachment0 = attach
        vf.RelativeTo = Enum.ActuatorRelativeTo.World
        vf.ApplyAtCenterOfMass = true
        -- Counter (DEFAULT_GRAVITY - value) * mass so effective gravity = value
        vf.Force = Vector3.new(0, (DEFAULT_GRAVITY - value) * hrp.AssemblyMass, 0)
        vf.Parent = hrp

        target.Character:SetAttribute("AdminGravityOverride", value)
        ctx.success(target.Name .. " Gravity = " .. value)
    end,
})

Registry.register({
    name = "freeze",
    usage = "/freeze <user>",
    description = "Friert den Spieler ein (WalkSpeed + JumpPower auf 0)",
    category = "Spieler",
    args = { { name = "target", type = "player" } },
    handler = function(ctx, target)
        if not requireOnline(ctx, target) then
            return
        end
        local character, humanoid = getCharHumRoot(target)
        if not humanoid then
            ctx.error("Kein Humanoid")
            return
        end
        humanoid.WalkSpeed = 0
        humanoid.JumpPower = 0
        character:SetAttribute("AdminFrozen", true)
        ctx.success(target.Name .. " eingefroren")
    end,
})

Registry.register({
    name = "unfreeze",
    usage = "/unfreeze <user>",
    description = "Taut einen eingefrorenen Spieler auf",
    category = "Spieler",
    args = { { name = "target", type = "player" } },
    handler = function(ctx, target)
        if not requireOnline(ctx, target) then
            return
        end
        local character, humanoid = getCharHumRoot(target)
        if not humanoid then
            ctx.error("Kein Humanoid")
            return
        end
        humanoid.WalkSpeed = DEFAULT_WALK_SPEED
        humanoid.JumpPower = DEFAULT_JUMP_POWER
        character:SetAttribute("AdminFrozen", nil)
        ctx.success(target.Name .. " aufgetaut")
    end,
})

Registry.register({
    name = "bring",
    usage = "/bring <user>",
    description = "Teleportiert den Spieler zu dir",
    category = "Spieler",
    args = { { name = "target", type = "player" } },
    handler = function(ctx, target)
        if not requireOnline(ctx, target) then
            return
        end
        if not ctx.admin.Character or not target.Character then
            ctx.error("Character fehlt")
            return
        end
        local adminPivot = ctx.admin.Character:GetPivot()
        target.Character:PivotTo(adminPivot * CFrame.new(3, 0, 0))
        ctx.success(target.Name .. " zu dir gebracht")
    end,
})

Registry.register({
    name = "goto",
    usage = "/goto <user>",
    description = "Teleportiert dich zum Spieler",
    category = "Spieler",
    args = { { name = "target", type = "player" } },
    handler = function(ctx, target)
        if not requireOnline(ctx, target) then
            return
        end
        if not ctx.admin.Character or not target.Character then
            ctx.error("Character fehlt")
            return
        end
        ctx.admin.Character:PivotTo(target.Character:GetPivot() * CFrame.new(3, 0, 0))
        ctx.success("Zu " .. target.Name .. " teleportiert")
    end,
})

Registry.register({
    name = "respawn",
    usage = "/respawn <user>",
    description = "Lädt den Character neu",
    category = "Spieler",
    args = { { name = "target", type = "player" } },
    handler = function(ctx, target)
        if not requireOnline(ctx, target) then
            return
        end
        target:LoadCharacter()
        ctx.success(target.Name .. " respawned")
    end,
})

-- ============================================================
-- MODERATION
-- ============================================================

Registry.register({
    name = "kick",
    usage = "/kick <user> <reason>",
    description = "Kickt einen Spieler",
    category = "Moderation",
    args = {
        { name = "target", type = "player" },
        { name = "reason", type = "text", optional = true },
    },
    handler = function(ctx, target, reason)
        if not requireOnline(ctx, target) then
            return
        end
        reason = (reason ~= "" and reason) or "Kicked by admin"
        target:Kick(reason)
        ctx.success(target.Name .. " gekickt: " .. reason)
    end,
})

Registry.register({
    name = "announce",
    usage = "/announce <text>",
    description = "Sendet eine serverweite Nachricht an alle Spieler",
    category = "Moderation",
    args = { { name = "message", type = "text" } },
    handler = function(ctx, message)
        for _, p in ipairs(Players:GetPlayers()) do
            Remotes.EventStarted:FireClient(p, "Announcement", message)
        end
        ctx.success('Announcement gesendet: "' .. message .. '"')
    end,
})

Registry.register({
    name = "resetstats",
    usage = "/resetstats <user>",
    description = "Setzt alle Spielerdaten auf den Default-Zustand zurück",
    category = "Moderation",
    args = { { name = "target", type = "offlinePlayer" } },
    handler = function(ctx, target)
        local fresh = PlayerManager.getDefaultData()
        PlayerManager.saveOfflineData(target.userId, fresh)
        if target.online then
            pushMoneyIfOnline(target, fresh)
            pushInventoryIfOnline(target, fresh)
            pushGearStateIfOnline(target)
        end
        ctx.success(target.name .. " Stats zurückgesetzt")
    end,
})

-- ============================================================
-- UTILITY / INTROSPECTION
-- ============================================================

Registry.register({
    name = "whoami",
    usage = "/whoami",
    description = "Zeigt deine UserId + Admin-Status",
    category = "Utility",
    args = {},
    handler = function(ctx)
        local display = AdminConfig.adminDisplayNames[ctx.admin.UserId] or ctx.admin.Name
        ctx.reply("Name: " .. ctx.admin.Name)
        ctx.reply("UserId: " .. ctx.admin.UserId)
        ctx.reply("Admin: " .. display)
    end,
})

Registry.register({
    name = "listadmins",
    usage = "/listadmins",
    description = "Listet alle konfigurierten Admins",
    category = "Utility",
    args = {},
    handler = function(ctx)
        ctx.reply("Admins (" .. #AdminConfig.adminList .. "):")
        for _, admin in ipairs(AdminConfig.adminList) do
            local online = Players:GetPlayerByUserId(admin.userId)
            local status = online and " [online]" or " [offline]"
            ctx.reply(string.format("  %s  (%d)%s", admin.displayName, admin.userId, status))
        end
    end,
})

Registry.register({
    name = "help",
    usage = "/help",
    description = "Zeigt alle verfügbaren Commands",
    category = "Utility",
    args = {},
    handler = function(ctx)
        local all = Registry.getAllCommands()
        local byCategory = {}
        for _, def in ipairs(all) do
            local cat = def.category or "Misc"
            byCategory[cat] = byCategory[cat] or {}
            table.insert(byCategory[cat], def)
        end
        local categories = {}
        for cat in pairs(byCategory) do
            table.insert(categories, cat)
        end
        table.sort(categories)

        for _, cat in ipairs(categories) do
            ctx.reply("-- " .. cat .. " --")
            table.sort(byCategory[cat], function(a, b)
                return a.name < b.name
            end)
            for _, def in ipairs(byCategory[cat]) do
                ctx.reply(string.format("  %s  -  %s", def.usage or ("/" .. def.name), def.description or ""))
            end
        end
    end,
})

-- ============================================================
-- EVENT COMMANDS (kept for backward compatibility with old quick-action buttons)
-- ============================================================

Registry.register({
    name = "goldshower",
    usage = "/goldshower",
    description = "Startet das Gold-Shower-Event",
    category = "Events",
    args = {},
    handler = function(ctx)
        EventManager.startEvent("GoldShower")
        ctx.success("Gold Shower gestartet")
    end,
})

Registry.register({
    name = "exclusivespawn",
    usage = "/exclusivespawn",
    description = "Startet das Exclusive-Spawn-Event",
    category = "Events",
    args = {},
    handler = function(ctx)
        EventManager.startEvent("ExclusiveSpawn")
        ctx.success("Exclusive Spawn gestartet")
    end,
})

Registry.register({
    name = "celestialspawn",
    usage = "/celestialspawn",
    description = "Startet das Celestial-Spawn-Event",
    category = "Events",
    args = {},
    handler = function(ctx)
        EventManager.startEvent("CelestialSpawn")
        ctx.success("Celestial Spawn gestartet")
    end,
})

Registry.register({
    name = "spawnbase",
    usage = "/spawnbase <npcId>",
    description = "Spawnt eine NPC-Base",
    category = "Events",
    args = { { name = "npcId", type = "string" } },
    handler = function(ctx, npcId)
        local base = NPCBaseManager.spawnBase(npcId)
        if base then
            ctx.success("NPC-Base gespawnt: " .. npcId)
        else
            ctx.error("Spawn fehlgeschlagen: " .. npcId)
        end
    end,
})

Registry.register({
    name = "clearbases",
    usage = "/clearbases",
    description = "Despawnt alle NPC-Bases",
    category = "Events",
    args = {},
    handler = function(ctx)
        local bases = NPCBaseManager.getActiveBases()
        for _, base in ipairs(bases) do
            NPCBaseManager.despawnBase(base)
        end
        ctx.success(#bases .. " NPC-Bases entfernt")
    end,
})

-- ============================================================
-- MODULE INIT (resolve server dependencies)
-- ============================================================

local AdminCommands = {}

function AdminCommands.init(deps)
    PlayerManager = deps.PlayerManager
    MoneyManager = deps.MoneyManager
    ShopManager = deps.ShopManager
    NPCBaseManager = deps.NPCBaseManager
    EventManager = deps.EventManager
end

return AdminCommands
