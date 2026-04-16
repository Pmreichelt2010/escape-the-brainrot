--[[
	AdminManager Module
	Processes admin commands from the AdminCommand remote and chat commands.

	Commands:
	- goldshower: Start Gold Shower event
	- exclusivespawn: Start Exclusive Spawn event
	- celestialspawn: Start Celestial Spawn event
	- spawnbase [npcId]: Spawn a specific NPC base
	- givemoney [playerName] [amount]: Give money to a player
	- givebrainrot [playerName] [brainrotName]: Give a brainrot to a player
	- freeze [playerName] [seconds]: Freeze a player
	- kick [playerName]: Kick a player
	- clearbases: Despawn all NPC bases
	- announce [message]: Send server-wide announcement
]]

local Players = game:GetService("Players")

local AdminConfig = require(game.ReplicatedStorage.Shared.AdminConfig)
local BrainrotData = require(game.ReplicatedStorage.Shared.BrainrotData)
local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)

local Remotes = game.ReplicatedStorage.Remotes

local PlayerManager  -- set in init()
local MoneyManager   -- set in init()
local NPCBaseManager -- set in init()
local EventManager   -- set in init()

local AdminManager = {}

-- ============================================================
-- PRIVATE HELPERS
-- ============================================================

local function isAdmin(player: Player): boolean
	return AdminConfig.adminUserIds[player.UserId] == true
end

local function findPlayerByName(name: string): Player?
	for _, p in ipairs(Players:GetPlayers()) do
		if string.lower(p.Name) == string.lower(name) then
			return p
		end
	end
	return nil
end

local function notifyAdmin(player: Player, message: string)
	-- Reuse StealSuccess remote for admin feedback
	Remotes.StealSuccess:FireClient(player, message, "Admin")
end

-- ============================================================
-- COMMAND HANDLERS
-- ============================================================

local function processCommand(player: Player, command: string, args: { string })
	local cmd = string.lower(command)

	if cmd == "goldshower" then
		EventManager.startEvent("GoldShower")
		notifyAdmin(player, "Gold Shower event started!")

	elseif cmd == "exclusivespawn" then
		EventManager.startEvent("ExclusiveSpawn")
		notifyAdmin(player, "Exclusive Spawn event started!")

	elseif cmd == "celestialspawn" then
		EventManager.startEvent("CelestialSpawn")
		notifyAdmin(player, "Celestial Spawn event started!")

	elseif cmd == "spawnbase" then
		local npcId = args[1]
		if npcId then
			local base = NPCBaseManager.spawnBase(npcId)
			if base then
				notifyAdmin(player, "Spawned NPC base: " .. npcId)
			else
				notifyAdmin(player, "Failed to spawn: " .. npcId)
			end
		else
			notifyAdmin(player, "Usage: spawnbase [npcId]")
		end

	elseif cmd == "givemoney" then
		local targetName = args[1]
		local amount = tonumber(args[2])
		if targetName and amount and amount > 0 then
			local target = findPlayerByName(targetName)
			if target then
				MoneyManager.addMoney(target, amount)
				notifyAdmin(player, "Gave $" .. amount .. " to " .. target.Name)
			else
				notifyAdmin(player, "Player not found: " .. targetName)
			end
		else
			notifyAdmin(player, "Usage: givemoney [player] [amount]")
		end

	elseif cmd == "givebrainrot" then
		local targetName = args[1]
		-- Brainrot name may have spaces, join remaining args
		local brainrotName = table.concat(args, " ", 2)
		if targetName and brainrotName ~= "" then
			local target = findPlayerByName(targetName)
			if target then
				if BrainrotData[brainrotName] then
					PlayerManager.addToInventory(target, brainrotName, "Admin")
					local data = PlayerManager.getData(target)
					if data then
						Remotes.UpdateInventory:FireClient(target, data.inventory)
					end
					notifyAdmin(player, "Gave " .. brainrotName .. " to " .. target.Name)
				else
					notifyAdmin(player, "Unknown brainrot: " .. brainrotName)
				end
			else
				notifyAdmin(player, "Player not found: " .. targetName)
			end
		else
			notifyAdmin(player, "Usage: givebrainrot [player] [brainrotName]")
		end

	elseif cmd == "freeze" then
		local targetName = args[1]
		local duration = tonumber(args[2]) or 60
		if targetName then
			local target = findPlayerByName(targetName)
			if target and target.Character then
				local humanoid = target.Character:FindFirstChildOfClass("Humanoid")
				if humanoid then
					humanoid.WalkSpeed = 0
					task.delay(duration, function()
						if humanoid and humanoid.Parent then
							humanoid.WalkSpeed = 16
						end
					end)
					notifyAdmin(player, "Froze " .. target.Name .. " for " .. duration .. "s")
				end
			else
				notifyAdmin(player, "Player not found or no character: " .. (targetName or "?"))
			end
		else
			notifyAdmin(player, "Usage: freeze [player] [seconds]")
		end

	elseif cmd == "kick" then
		local targetName = args[1]
		if targetName then
			local target = findPlayerByName(targetName)
			if target then
				target:Kick("Kicked by admin.")
				notifyAdmin(player, "Kicked " .. targetName)
			else
				notifyAdmin(player, "Player not found: " .. targetName)
			end
		else
			notifyAdmin(player, "Usage: kick [player]")
		end

	elseif cmd == "clearbases" then
		local bases = NPCBaseManager.getActiveBases()
		for _, base in ipairs(bases) do
			NPCBaseManager.despawnBase(base)
		end
		notifyAdmin(player, "Cleared " .. #bases .. " NPC bases")

	elseif cmd == "announce" then
		local message = table.concat(args, " ")
		if message ~= "" then
			for _, p in ipairs(Players:GetPlayers()) do
				Remotes.EventStarted:FireClient(p, "Announcement", message)
			end
			notifyAdmin(player, "Announcement sent")
		else
			notifyAdmin(player, "Usage: announce [message]")
		end

	else
		notifyAdmin(player, "Unknown command: " .. command)
	end
end

-- ============================================================
-- INITIALIZATION
-- ============================================================

function AdminManager.init()
	PlayerManager = require(script.Parent.PlayerManager)
	MoneyManager = require(script.Parent.MoneyManager)
	NPCBaseManager = require(script.Parent.NPCBaseManager)
	EventManager = require(script.Parent.EventManager)

	-- Remote event handler
	Remotes.AdminCommand.OnServerEvent:Connect(function(player: Player, command: string, args: any)
		if not isAdmin(player) then
			warn("[AdminManager] Non-admin tried admin command: " .. player.Name)
			return
		end

		if type(command) ~= "string" then return end
		if type(args) ~= "table" then args = {} end

		processCommand(player, command, args)
	end)

	-- Chat command handler (/ prefix)
	Players.PlayerAdded:Connect(function(p)
		p.Chatted:Connect(function(message)
			if not isAdmin(p) then return end
			if not string.sub(message, 1, 1) == "/" then return end

			local parts = string.split(string.sub(message, 2), " ")
			local cmd = parts[1]
			local args = {}
			for i = 2, #parts do
				table.insert(args, parts[i])
			end

			processCommand(p, cmd, args)
		end)
	end)

	-- Handle players already in server
	for _, p in ipairs(Players:GetPlayers()) do
		if isAdmin(p) then
			p.Chatted:Connect(function(message)
				if not string.sub(message, 1, 1) == "/" then return end

				local parts = string.split(string.sub(message, 2), " ")
				local cmd = parts[1]
				local args = {}
				for i = 2, #parts do
					table.insert(args, parts[i])
				end

				processCommand(p, cmd, args)
			end)
		end
	end

	print("[AdminManager] Initialized.")
end

return AdminManager
