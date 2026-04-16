--[[
	ShopManager Module
	Handles gear purchases (in-game currency), Robux product purchases,
	brainrot selling, and brainrot placement in bases.

	Responsibilities:
	- BuyGear: validate ownership + money, grant gear
	- SellBrainrot: remove from inventory, give money
	- PlaceBrainrot: move from inventory to base slot
	- ProcessReceipt: handle Robux developer product purchases
]]

local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")

local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
local ShopData = require(game.ReplicatedStorage.Shared.ShopData)
local BrainrotData = require(game.ReplicatedStorage.Shared.BrainrotData)

local Remotes = game.ReplicatedStorage.Remotes

local PlayerManager -- set in init()
local MoneyManager  -- set in init()
local AntiCheat     -- set in init()
local BaseBuilder   -- set in init()

local ShopManager = {}

-- ============================================================
-- GEAR PURCHASE
-- ============================================================

local function handleBuyGear(player: Player, gearId: string)
	if not AntiCheat.checkRateLimit(player, "buyGear", 1) then return end

	if type(gearId) ~= "string" then return end

	-- Find gear in ShopData
	local gearInfo = nil
	for _, gear in ipairs(ShopData.gears) do
		if gear.id == gearId then
			gearInfo = gear
			break
		end
	end

	if not gearInfo then
		Remotes.StealFailed:FireClient(player, "Unknown gear.")
		return
	end

	if gearInfo.disabled then
		Remotes.StealFailed:FireClient(player, "This gear is not yet available.")
		return
	end

	-- Check if already owned
	local data = PlayerManager.getData(player)
	if not data then return end

	if data.ownedGears[gearId] then
		Remotes.StealFailed:FireClient(player, "You already own " .. gearInfo.name .. "!")
		return
	end

	-- Check money
	if not MoneyManager.removeMoney(player, gearInfo.price) then
		Remotes.StealFailed:FireClient(player, "Not enough money for " .. gearInfo.name .. "!")
		return
	end

	-- Grant gear
	data.ownedGears[gearId] = true

	Remotes.StealSuccess:FireClient(player, gearInfo.name, "Gear")

	if GameConfig.DEBUG_MODE then
		print("[ShopManager] " .. player.Name .. " bought gear: " .. gearInfo.name)
	end
end

-- ============================================================
-- SELL BRAINROT
-- ============================================================

local function handleSellBrainrot(player: Player, inventoryIndex: number)
	if not AntiCheat.checkRateLimit(player, "sell", 0.5) then return end

	local idx = AntiCheat.sanitizeNumber(inventoryIndex, 1, 1000)
	if not idx then return end

	local data = PlayerManager.getData(player)
	if not data then return end

	local item = data.inventory[idx]
	if not item then
		Remotes.StealFailed:FireClient(player, "Invalid item.")
		return
	end

	local brainrotInfo = BrainrotData[item.brainrotName]
	if not brainrotInfo then
		Remotes.StealFailed:FireClient(player, "Unknown brainrot.")
		return
	end

	-- Calculate sell price: steal cost * SELL_PRICE_FACTOR (only for InGame cost types)
	local sellPrice = 0
	if brainrotInfo.stealCostType == "InGame" then
		sellPrice = math.floor(brainrotInfo.stealCost * GameConfig.SELL_PRICE_FACTOR)
	else
		-- Robux brainrots sell for a flat rate based on rarity income
		sellPrice = brainrotInfo.incomePerSec * 100
	end

	-- Apply Double Collector gear bonus
	if data.ownedGears["double_collector"] then
		sellPrice = sellPrice * 2
	end

	-- Remove from inventory
	table.remove(data.inventory, idx)

	-- Add money
	MoneyManager.addMoney(player, sellPrice)

	-- Update client
	Remotes.UpdateInventory:FireClient(player, data.inventory)

	if GameConfig.DEBUG_MODE then
		print("[ShopManager] " .. player.Name .. " sold " .. item.brainrotName .. " for $" .. sellPrice)
	end
end

-- ============================================================
-- PLACE BRAINROT
-- ============================================================

local function handlePlaceBrainrot(player: Player, inventoryIndex: number, slotIndex: number?)
	if not AntiCheat.checkRateLimit(player, "place", 0.5) then return end

	local idx = AntiCheat.sanitizeNumber(inventoryIndex, 1, 1000)
	if not idx then return end

	local data = PlayerManager.getData(player)
	if not data then return end

	-- If no slot specified, find the first available slot
	local targetSlot = slotIndex
	if not targetSlot then
		local maxSlots = GameConfig.BASE_STARTING_SLOTS + (data.rebirthLevel * GameConfig.BASE_SLOTS_PER_REBIRTH)
		for i = 1, maxSlots do
			if not data.placedBrainrots[tostring(i)] then
				targetSlot = i
				break
			end
		end
	end

	if not targetSlot then
		Remotes.StealFailed:FireClient(player, "No free slots! Rebirth for more slots.")
		return
	end

	-- Use PlayerManager's placeBrainrot which validates and moves data
	local item = data.inventory[idx]
	if not item then
		Remotes.StealFailed:FireClient(player, "Invalid item.")
		return
	end

	local success = PlayerManager.placeBrainrot(player, idx, targetSlot)
	if not success then
		Remotes.StealFailed:FireClient(player, "Could not place brainrot.")
		return
	end

	-- Create the visual model in the base
	local base = PlayerManager.getPlayerBase(player)
	if base and BaseBuilder then
		BaseBuilder.placeBrainrotInBase(base, item.brainrotName, targetSlot)
	end

	-- Notify client
	Remotes.BrainrotPlaced:FireClient(player, item.brainrotName, targetSlot)
	Remotes.UpdateInventory:FireClient(player, data.inventory)

	if GameConfig.DEBUG_MODE then
		print("[ShopManager] " .. player.Name .. " placed " .. item.brainrotName .. " in slot " .. targetSlot)
	end
end

-- ============================================================
-- ROBUX DEVELOPER PRODUCT HANDLING
-- ============================================================

local function setupProcessReceipt()
	MarketplaceService.ProcessReceipt = function(receiptInfo)
		local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
		if not player then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end

		local data = PlayerManager.getData(player)
		if not data then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end

		local productId = receiptInfo.ProductId

		-- Match product ID to our dev products
		if productId == GameConfig.DEV_PRODUCTS.DOUBLE_MONEY then
			data.premiumPerks.doubleMoney = true
			Remotes.StealSuccess:FireClient(player, "Double Money", "Premium")

		elseif productId == GameConfig.DEV_PRODUCTS.FREEZE_GUARDS then
			-- Freeze the player's base for 60 seconds
			local base = PlayerManager.getPlayerBase(player)
			if base then
				local config = base:FindFirstChild("BaseConfig")
				if config then
					local frozen = Instance.new("BoolValue")
					frozen.Name = "IsFrozen"
					frozen.Value = true
					frozen.Parent = config
					task.delay(60, function()
						if frozen.Parent then
							frozen:Destroy()
						end
					end)
				end
			end
			Remotes.StealSuccess:FireClient(player, "Freeze Guards (60s)", "Premium")

		elseif productId == GameConfig.DEV_PRODUCTS.RANDOM_BRAINROT then
			-- Give a random Common-Epic brainrot
			local candidates = {}
			for name, info in pairs(BrainrotData) do
				if info.rarity == "Common" or info.rarity == "Uncommon" or info.rarity == "Rare" or info.rarity == "Epic" then
					table.insert(candidates, name)
				end
			end
			if #candidates > 0 then
				local picked = candidates[math.random(1, #candidates)]
				PlayerManager.addToInventory(player, picked, "RobuxShop")
				Remotes.StealSuccess:FireClient(player, picked, BrainrotData[picked].rarity)
				Remotes.UpdateInventory:FireClient(player, data.inventory)
			end

		elseif productId == GameConfig.DEV_PRODUCTS.LUCKY_BLOCK_GOLD then
			-- Grant a Gold Lucky Block opening
			Remotes.OpenLuckyBlock:FireClient(player, "Gold")

		elseif productId == GameConfig.DEV_PRODUCTS.LUCKY_BLOCK_PURPLE then
			Remotes.OpenLuckyBlock:FireClient(player, "Purple")

		elseif productId == GameConfig.DEV_PRODUCTS.VIP then
			data.premiumPerks.vip = true
			Remotes.StealSuccess:FireClient(player, "V.I.P. Status", "Premium")

		else
			warn("[ShopManager] Unknown product ID: " .. productId)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end

		-- Save immediately after purchase
		PlayerManager.save(player)
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
end

-- ============================================================
-- INITIALIZATION
-- ============================================================

function ShopManager.init()
	PlayerManager = require(script.Parent.PlayerManager)
	MoneyManager = require(script.Parent.MoneyManager)
	AntiCheat = require(script.Parent.AntiCheat)
	BaseBuilder = require(script.Parent.BaseBuilder)

	-- Wire up remote event listeners
	Remotes.BuyGear.OnServerEvent:Connect(handleBuyGear)
	Remotes.SellBrainrot.OnServerEvent:Connect(handleSellBrainrot)
	Remotes.PlaceBrainrot.OnServerEvent:Connect(handlePlaceBrainrot)

	-- Setup Robux receipt processing
	setupProcessReceipt()

	print("[ShopManager] Initialized.")
end

return ShopManager
