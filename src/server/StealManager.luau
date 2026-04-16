--[[
	StealManager Module
	Handles the server-side steal mechanic: validation, execution, and notifications.

	Flow:
	1. Client fires RequestSteal with the brainrot Model reference
	2. Server validates: rate limit, instance exists, distance, base type, cost
	3. On success: remove brainrot from source base, add to player inventory,
	   fire StealSuccess to stealer, NotifySteal to base owner
	4. On failure: fire StealFailed with reason
]]

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")

local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
local BrainrotData = require(game.ReplicatedStorage.Shared.BrainrotData)

local Remotes = game.ReplicatedStorage.Remotes

local PlayerManager -- set in init()
local MoneyManager  -- set in init()
local AntiCheat     -- set in init()

local StealManager = {}

-- ============================================================
-- PRIVATE HELPERS
-- ============================================================

--- Find the base model that contains a brainrot model
local function findParentBase(brainrotModel: Model): (Model?, boolean)
	-- Brainrot is parented to a Slot part, which is in a Slots folder, which is in a base model
	local slot = brainrotModel.Parent
	if not slot then return nil, false end

	local slotsFolder = slot.Parent
	if not slotsFolder or slotsFolder.Name ~= "Slots" then return nil, false end

	local baseModel = slotsFolder.Parent
	if not baseModel then return nil, false end

	local config = baseModel:FindFirstChild("BaseConfig")
	if not config then return nil, false end

	local isNPC = config:FindFirstChild("IsNPC")
	return baseModel, isNPC and isNPC.Value or false
end

--- Get the slot index from a brainrot's parent slot part
local function getSlotIndex(brainrotModel: Model): number?
	local slot = brainrotModel.Parent
	if not slot then return nil end

	local match = slot.Name:match("^Slot_(%d+)$")
	return match and tonumber(match) or nil
end

-- ============================================================
-- PUBLIC API
-- ============================================================

function StealManager.processSteal(player: Player, brainrotModel: Instance)
	-- 1. Validate brainrot model is a tagged Model that still exists
	if not brainrotModel or not brainrotModel:IsA("Model") then
		Remotes.StealFailed:FireClient(player, "Invalid target.")
		return
	end

	if not CollectionService:HasTag(brainrotModel, "Brainrot") then
		Remotes.StealFailed:FireClient(player, "Not a brainrot.")
		return
	end

	local body = brainrotModel.PrimaryPart
	if not body then
		Remotes.StealFailed:FireClient(player, "Target no longer exists.")
		return
	end

	-- 2. Get brainrot info
	local brainrotName = body:GetAttribute("BrainrotName")
	if not brainrotName or not BrainrotData[brainrotName] then
		Remotes.StealFailed:FireClient(player, "Unknown brainrot.")
		return
	end

	local brainrotInfo = BrainrotData[brainrotName]

	-- 3. Distance check
	local character = player.Character
	if not character then
		Remotes.StealFailed:FireClient(player, "No character.")
		return
	end

	local humanoidRootPart = character:FindFirstChild("HumanoidRootPart")
	if not humanoidRootPart then
		Remotes.StealFailed:FireClient(player, "No character.")
		return
	end

	if not AntiCheat.validateMagnitude(humanoidRootPart.Position, body.Position, GameConfig.STEAL_SERVER_RADIUS) then
		Remotes.StealFailed:FireClient(player, "Too far away.")
		return
	end

	-- 4. Find parent base and check type
	local baseModel, isNPC = findParentBase(brainrotModel)
	if not baseModel then
		Remotes.StealFailed:FireClient(player, "Brainrot not in a valid base.")
		return
	end

	local config = baseModel:FindFirstChild("BaseConfig")

	-- 5. Check if stealing from a player base: owner must be online
	if not isNPC then
		local ownerIdValue = config:FindFirstChild("OwnerUserId")
		if ownerIdValue then
			-- Can't steal from your own base
			if ownerIdValue.Value == player.UserId then
				Remotes.StealFailed:FireClient(player, "Can't steal from your own base!")
				return
			end

			local isOnline = config:FindFirstChild("IsOwnerOnline")
			if not isOnline or not isOnline.Value then
				Remotes.StealFailed:FireClient(player, "Owner is offline. Can't steal.")
				return
			end
		end
	end

	-- 6. Check cost
	if brainrotInfo.stealCostType == "InGame" then
		if not MoneyManager.removeMoney(player, brainrotInfo.stealCost) then
			Remotes.StealFailed:FireClient(player, "Not enough money! Need $" .. brainrotInfo.stealCost)
			return
		end
	elseif brainrotInfo.stealCostType == "Robux" then
		-- Robux purchases are handled via MarketplaceService:PromptProductPurchase()
		-- For now, fire a failed message; ShopManager will handle Robux flow
		Remotes.StealFailed:FireClient(player, "Robux purchase required. Use the shop.")
		return
	end

	-- 7. Execute the steal
	local slotIndex = getSlotIndex(brainrotModel)

	-- Remove from source base
	brainrotModel:Destroy()

	-- Show slot marker again
	if slotIndex and baseModel:FindFirstChild("Slots") then
		local slotMarker = baseModel.Slots:FindFirstChild("Slot_" .. slotIndex)
		if slotMarker then
			slotMarker.Transparency = 0.7
			local label = slotMarker:FindFirstChild("Label")
			if label then
				label.Enabled = true
			end
		end
	end

	-- Remove from source player's placedBrainrots data (if player base)
	if not isNPC then
		local ownerIdValue = config:FindFirstChild("OwnerUserId")
		if ownerIdValue then
			local ownerPlayer = Players:GetPlayerByUserId(ownerIdValue.Value)
			if ownerPlayer then
				local ownerData = PlayerManager.getData(ownerPlayer)
				if ownerData and slotIndex then
					ownerData.placedBrainrots[tostring(slotIndex)] = nil
				end

				-- Notify the victim
				Remotes.NotifySteal:FireClient(ownerPlayer, player.Name, brainrotName)
			end
		end
	end

	-- Add to stealer's inventory
	local stolenFrom = isNPC and (config:FindFirstChild("NPCId") and config.NPCId.Value or "NPC") or "Player"
	PlayerManager.addToInventory(player, brainrotName, stolenFrom)

	-- Notify success
	Remotes.StealSuccess:FireClient(player, brainrotName, brainrotInfo.rarity)

	-- Update inventory on client
	local data = PlayerManager.getData(player)
	if data then
		Remotes.UpdateInventory:FireClient(player, data.inventory)
	end

	if GameConfig.DEBUG_MODE then
		print("[StealManager] " .. player.Name .. " stole " .. brainrotName .. " from " .. (isNPC and "NPC" or "player") .. " base")
	end
end

-- ============================================================
-- INITIALIZATION
-- ============================================================

function StealManager.init()
	PlayerManager = require(script.Parent.PlayerManager)
	MoneyManager = require(script.Parent.MoneyManager)
	AntiCheat = require(script.Parent.AntiCheat)

	-- Listen for steal requests
	Remotes.RequestSteal.OnServerEvent:Connect(function(player: Player, brainrotModel: Instance)
		-- Rate limit
		if not AntiCheat.checkRateLimit(player, "steal", GameConfig.STEAL_COOLDOWN) then
			Remotes.StealFailed:FireClient(player, "Too fast! Wait a moment.")
			return
		end

		StealManager.processSteal(player, brainrotModel)
	end)

	-- Clean up anti-cheat data on leave
	Players.PlayerRemoving:Connect(function(player)
		AntiCheat.cleanup(player)
	end)

	print("[StealManager] Initialized.")
end

return StealManager
