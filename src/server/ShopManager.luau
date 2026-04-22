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

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local BrainrotData = require(game.ReplicatedStorage.Shared.BrainrotData)
local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
local ShopData = require(game.ReplicatedStorage.Shared.ShopData)
local StarterPackData = require(game.ReplicatedStorage.Shared.StarterPackData)

local Remotes = game.ReplicatedStorage.Remotes

local PlayerManager -- set in init()
local MoneyManager -- set in init()
local AntiCheat -- set in init()
local BaseBuilder -- set in init()
local LuckyBlockManager -- set in init()
local HeldBrainrotManager -- set in init()

local ShopManager = {}

-- ============================================================
-- GEAR SHOP (buy / sell / equip / hotbar)
-- ============================================================

local HOTBAR_SIZE = ShopData.HOTBAR_SIZE or 9

--- Look up a gear definition by id. nil if unknown.
local function findGear(gearId: string)
    for _, gear in ipairs(ShopData.gears) do
        if gear.id == gearId then
            return gear
        end
    end
    return nil
end

--- Find the first empty hotbar slot (1..HOTBAR_SIZE). A slot is "empty" when
--- neither a gear nor a brainrot occupies it. Returns nil if full.
local function firstFreeHotbarSlot(data: any): number?
    for slot = 1, HOTBAR_SIZE do
        if not data.hotbar[slot] and not (data.hotbarBrainrots and data.hotbarBrainrots[slot]) then
            return slot
        end
    end
    return nil
end

--- Find the hotbar slot holding gearId, or nil.
local function findHotbarSlotFor(data: any, gearId: string): number?
    for slot = 1, HOTBAR_SIZE do
        if data.hotbar[slot] == gearId then
            return slot
        end
    end
    return nil
end

--- Compact the hotbar so there are no empty slots between occupied ones.
--- Preserves relative order (slot 1 stays < slot 2 etc.). Returns nothing.
local function compactHotbar(data: any)
    local kept = {}
    for slot = 1, HOTBAR_SIZE do
        if data.hotbar[slot] then
            table.insert(kept, data.hotbar[slot])
        end
        data.hotbar[slot] = nil
    end
    for i, gearId in ipairs(kept) do
        data.hotbar[i] = gearId
    end
end

--- Broadcast the authoritative gear+brainrot hotbar state to the client.
local function pushGearState(player: Player)
    local data = PlayerManager.getData(player)
    if not data then
        return
    end

    -- Dense arrays: one entry per slot, "" / false-ish for empty so the
    -- table round-trips across the Remote without being sparse-truncated.
    local hotbarArr = {}
    local hotbarBrainrotsArr: { [number]: any } = {}
    for slot = 1, HOTBAR_SIZE do
        hotbarArr[slot] = data.hotbar[slot] or ""
        local br = data.hotbarBrainrots and data.hotbarBrainrots[slot]
        hotbarBrainrotsArr[slot] = br or false
    end

    Remotes.UpdateGearState:FireClient(player, {
        ownedGears = data.ownedGears,
        hotbar = hotbarArr,
        hotbarBrainrots = hotbarBrainrotsArr,
        equippedSlot = data.equippedSlot or 0,
        inventory = data.inventory or {},
    })
end

--- BuyGear: in-game currency path.
--- Robux path goes through ProcessReceipt below (setupProcessReceipt).
local function handleBuyGear(player: Player, gearId: string)
    if not AntiCheat.checkRateLimit(player, "buyGear", 1) then
        return
    end
    if type(gearId) ~= "string" then
        return
    end

    local gearInfo = findGear(gearId)
    if not gearInfo then
        Remotes.StealFailed:FireClient(player, "Unknown gear.")
        return
    end

    local data = PlayerManager.getData(player)
    if not data then
        return
    end

    if data.ownedGears[gearId] then
        Remotes.StealFailed:FireClient(player, "You already own " .. gearInfo.name .. "!")
        return
    end

    if not gearInfo.price or gearInfo.price <= 0 then
        Remotes.StealFailed:FireClient(player, gearInfo.name .. " is Robux-only.")
        return
    end

    -- Reserve a hotbar slot up front so we don't charge a player who has no room.
    local targetSlot = firstFreeHotbarSlot(data)
    if not targetSlot then
        Remotes.StealFailed:FireClient(player, "Inventar ist voll.")
        return
    end

    if not MoneyManager.removeMoney(player, gearInfo.price) then
        Remotes.StealFailed:FireClient(player, "Not enough money for " .. gearInfo.name .. "!")
        return
    end

    data.ownedGears[gearId] = true
    data.hotbar[targetSlot] = gearId

    Remotes.StealSuccess:FireClient(player, gearInfo.name, "Gear")
    pushGearState(player)

    if GameConfig.DEBUG_MODE then
        print("[ShopManager] " .. player.Name .. " bought gear " .. gearInfo.name .. " -> hotbar slot " .. targetSlot)
    end
end

--- Grant a gear that was purchased via Robux (called from ProcessReceipt).
--- Skips money check. Handles hotbar placement + state push.
local function grantRobuxGear(player: Player, gearId: string): boolean
    local gearInfo = findGear(gearId)
    if not gearInfo then
        return false
    end
    local data = PlayerManager.getData(player)
    if not data then
        return false
    end
    if data.ownedGears[gearId] then
        -- Already owned — Robux was charged anyway. Don't double-add, just ack.
        pushGearState(player)
        return true
    end
    local targetSlot = firstFreeHotbarSlot(data)
    if targetSlot then
        data.hotbar[targetSlot] = gearId
    end
    data.ownedGears[gearId] = true
    Remotes.StealSuccess:FireClient(player, gearInfo.name, "Gear")
    pushGearState(player)
    return true
end

--- SellGear: refund in-game price, remove from owned + hotbar.
--- If the sold gear was equipped, it gets unequipped.
local function handleSellGear(player: Player, gearId: string)
    if not AntiCheat.checkRateLimit(player, "sellGear", 0.5) then
        return
    end
    if type(gearId) ~= "string" then
        return
    end

    local gearInfo = findGear(gearId)
    if not gearInfo then
        return
    end

    local data = PlayerManager.getData(player)
    if not data or not data.ownedGears[gearId] then
        return
    end

    -- Sell refund = 50% of the in-game cash price, regardless of whether the
    -- player originally bought with cash or Robux. Robux is never refunded.
    local refund = math.floor((gearInfo.price or 0) * 0.5)
    if refund > 0 then
        MoneyManager.addMoney(player, refund)
    end

    data.ownedGears[gearId] = nil

    -- Record which gear (if any) was equipped BEFORE we mutate the hotbar,
    -- so we can re-point equippedSlot at its new position after compaction.
    local previouslyEquippedGearId: string? = nil
    if data.equippedSlot > 0 then
        previouslyEquippedGearId = data.hotbar[data.equippedSlot]
    end

    local slot = findHotbarSlotFor(data, gearId)
    if slot then
        data.hotbar[slot] = nil
        compactHotbar(data)

        -- Re-resolve equipped slot after compaction
        if previouslyEquippedGearId and previouslyEquippedGearId ~= gearId then
            data.equippedSlot = findHotbarSlotFor(data, previouslyEquippedGearId) or 0
        else
            data.equippedSlot = 0
        end
    end

    pushGearState(player)

    if GameConfig.DEBUG_MODE then
        print("[ShopManager] " .. player.Name .. " sold gear " .. gearInfo.name .. " (+$" .. refund .. ")")
    end
end

--- Spawn + weld a fresh brainrot model from slot metadata onto the player's hand.
--- Called when the equipped slot points at a brainrot (not a gear).
local function equipBrainrotFromSlot(player: Player, meta: any)
    if not meta or type(meta.brainrotName) ~= "string" then
        return
    end
    local character = player.Character
    local hrp = character and character:FindFirstChild("HumanoidRootPart")
    local spawnPos: Vector3
    if hrp then
        spawnPos = (hrp :: BasePart).Position + Vector3.new(0, 2, 0)
    else
        spawnPos = Vector3.new(0, 10, 0)
    end
    local model = BaseBuilder.createBrainrotModel(meta.brainrotName, spawnPos)
    if model then
        model.Parent = game.Workspace
        HeldBrainrotManager.attach(player, model)
    end
end

--- SelectHotbarSlot: the player pressed 1..9 or clicked a slot.
--- slot == 0 (or the currently-equipped slot) = unequip.
--- Handles gears (visual effect via GearClient) and brainrots (in-hand model).
local function handleSelectHotbarSlot(player: Player, slot: number)
    if not AntiCheat.checkRateLimit(player, "equip", 0.1) then
        return
    end
    if typeof(slot) ~= "number" then
        return
    end
    slot = math.floor(slot)
    if slot < 0 or slot > HOTBAR_SIZE then
        return
    end

    local data = PlayerManager.getData(player)
    if not data then
        return
    end

    local previousSlot = data.equippedSlot or 0
    local previousHadBrainrot = previousSlot > 0 and data.hotbarBrainrots and data.hotbarBrainrots[previousSlot] ~= nil

    local wantsUnequip = (slot == 0) or (slot == previousSlot)
    local targetIsGear = (not wantsUnequip) and data.hotbar[slot] ~= nil
    local targetIsBrainrot = (not wantsUnequip) and data.hotbarBrainrots and data.hotbarBrainrots[slot] ~= nil

    -- Any transition ends the currently-held brainrot. Gears don't need
    -- server-side cleanup (they're client-side effects in GearClient).
    if previousHadBrainrot then
        HeldBrainrotManager.detach(player)
    end

    if wantsUnequip or (not targetIsGear and not targetIsBrainrot) then
        -- Unequip, or clicked an empty slot.
        data.equippedSlot = 0
    elseif targetIsBrainrot then
        data.equippedSlot = slot
        equipBrainrotFromSlot(player, data.hotbarBrainrots[slot])
    else
        -- Gear equip.
        data.equippedSlot = slot
    end

    pushGearState(player)
end

--- SwapHotbarSlots: drag-drop within the hotbar. Swaps whatever occupies
--- slot A (gear OR brainrot) with slot B. Empty slots are fine on either side.
--- If the equipped slot was involved in the swap, equippedSlot follows the item.
local function handleSwapHotbarSlots(player: Player, fromSlot: any, toSlot: any)
    if not AntiCheat.checkRateLimit(player, "swapHotbar", 0.1) then
        return
    end
    local a = AntiCheat.sanitizeNumber(fromSlot, 1, HOTBAR_SIZE)
    local b = AntiCheat.sanitizeNumber(toSlot, 1, HOTBAR_SIZE)
    if not a or not b or a == b then
        return
    end
    a = math.floor(a)
    b = math.floor(b)

    local data = PlayerManager.getData(player)
    if not data then
        return
    end

    local gearA = data.hotbar[a]
    local gearB = data.hotbar[b]
    local brA = data.hotbarBrainrots and data.hotbarBrainrots[a]
    local brB = data.hotbarBrainrots and data.hotbarBrainrots[b]

    data.hotbar[a], data.hotbar[b] = gearB, gearA
    if type(data.hotbarBrainrots) == "table" then
        data.hotbarBrainrots[a], data.hotbarBrainrots[b] = brB, brA
    end

    -- Re-point equippedSlot so the player keeps holding what they were holding.
    if data.equippedSlot == a then
        data.equippedSlot = b
    elseif data.equippedSlot == b then
        data.equippedSlot = a
    end

    pushGearState(player)
end

--- MoveToInventory: take whatever is in hotbar slot X and push it into the
--- overflow inventory (brainrot) / mark the slot free (gear stays "owned"
--- but off-hotbar). Rejects if the inventory is full for brainrots.
local function handleMoveToInventory(player: Player, fromSlot: any)
    if not AntiCheat.checkRateLimit(player, "moveToInv", 0.1) then
        return
    end
    local slot = AntiCheat.sanitizeNumber(fromSlot, 1, HOTBAR_SIZE)
    if not slot then
        return
    end
    slot = math.floor(slot)

    local data = PlayerManager.getData(player)
    if not data then
        return
    end

    local brainrotMeta = data.hotbarBrainrots and data.hotbarBrainrots[slot]
    if brainrotMeta then
        -- Check overflow capacity first.
        if #(data.inventory or {}) >= PlayerManager.getMaxInventorySize() then
            Remotes.StealFailed:FireClient(player, "Inventar ist voll")
            return
        end
        table.insert(data.inventory, brainrotMeta)
        data.hotbarBrainrots[slot] = nil
        if data.equippedSlot == slot then
            data.equippedSlot = 0
            HeldBrainrotManager.detach(player)
        end
        Remotes.UpdateInventory:FireClient(player, data.inventory)
        pushGearState(player)
        return
    end

    local gearId = data.hotbar[slot]
    if gearId then
        -- Gears aren't brainrots — they stay in ownedGears but leave hotbar.
        data.hotbar[slot] = nil
        if data.equippedSlot == slot then
            data.equippedSlot = 0
        end
        pushGearState(player)
        return
    end
end

--- MoveFromInventory: promote an overflow-inventory brainrot into a hotbar slot.
--- If toSlot is provided and occupied, the existing item there gets swapped
--- into the inventory index (3-way swap).
local function handleMoveFromInventory(player: Player, inventoryIndex: any, toSlot: any)
    if not AntiCheat.checkRateLimit(player, "moveFromInv", 0.1) then
        return
    end
    local idx = AntiCheat.sanitizeNumber(inventoryIndex, 1, 1000)
    if not idx then
        return
    end
    idx = math.floor(idx)

    local data = PlayerManager.getData(player)
    if not data then
        return
    end
    local item = data.inventory and data.inventory[idx]
    if not item then
        return
    end

    local slot = AntiCheat.sanitizeNumber(toSlot, 1, HOTBAR_SIZE)
    if not slot then
        -- No target slot — pick first free hotbar slot.
        for s = 1, HOTBAR_SIZE do
            if not data.hotbar[s] and not (data.hotbarBrainrots and data.hotbarBrainrots[s]) then
                slot = s
                break
            end
        end
        if not slot then
            -- Hotbar full — can't auto-promote.
            return
        end
    else
        slot = math.floor(slot)
    end

    local existingGear = data.hotbar[slot]
    local existingBrainrot = data.hotbarBrainrots and data.hotbarBrainrots[slot]

    if existingGear then
        -- Can't cleanly swap a gear into the inventory slot (different type).
        -- Refuse so we don't silently drop the gear.
        return
    end

    -- Move inventory → hotbar. If there was a brainrot already in that slot,
    -- swap it back into the inventory at the same index.
    table.remove(data.inventory, idx)
    if existingBrainrot then
        table.insert(data.inventory, idx, existingBrainrot)
    end
    if type(data.hotbarBrainrots) ~= "table" then
        data.hotbarBrainrots = {}
    end
    data.hotbarBrainrots[slot] = item

    Remotes.UpdateInventory:FireClient(player, data.inventory)
    pushGearState(player)
end

--- EquipGearFromInventory: player clicked an owned-but-unslotted gear in
--- the inventory panel. Place it into the first free hotbar slot; if the
--- hotbar is full, swap into the currently-equipped slot (or slot 1).
local function handleEquipGearFromInventory(player: Player, gearId: any)
    if not AntiCheat.checkRateLimit(player, "equipFromInv", 0.25) then
        return
    end
    local id = AntiCheat.sanitizeString(gearId, 64)
    if not id then
        return
    end

    local data = PlayerManager.getData(player)
    if not data then
        return
    end
    if not data.ownedGears[id] then
        return
    end
    -- No-op if already on the hotbar.
    if findHotbarSlotFor(data, id) then
        return
    end

    local freeSlot = firstFreeHotbarSlot(data)
    if freeSlot then
        data.hotbar[freeSlot] = id
    else
        local target = (data.equippedSlot and data.equippedSlot > 0) and data.equippedSlot or 1
        data.hotbar[target] = id
    end

    pushGearState(player)
end

-- Exposed so PlayerManager/StarterPack hooks can refresh client state.
function ShopManager.pushGearState(player: Player)
    pushGearState(player)
end

-- ============================================================
-- SELL BRAINROT
-- ============================================================

local function handleSellBrainrot(player: Player, inventoryIndex: number)
    if not AntiCheat.checkRateLimit(player, "sell", 0.5) then
        return
    end

    local idx = AntiCheat.sanitizeNumber(inventoryIndex, 1, 1000)
    if not idx then
        return
    end

    local data = PlayerManager.getData(player)
    if not data then
        return
    end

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

local function handlePlaceBrainrot(player: Player, inventoryIndex: number, _slotIndex: number?)
    if not AntiCheat.checkRateLimit(player, "place", 0.5) then
        return
    end

    local idx = AntiCheat.sanitizeNumber(inventoryIndex, 1, 1000)
    if not idx then
        return
    end

    local data = PlayerManager.getData(player)
    if not data then
        return
    end

    -- Search for the first free (floor, slot) pair across the 4 manual floors.
    -- The inventory-UI flow doesn't know floors — hold-E is the primary flow.
    local targetFloor, targetSlot
    for f = 1, 4 do
        for s = 1, 8 do
            if not data.placedBrainrots["F" .. f .. "_S" .. s] then
                targetFloor, targetSlot = f, s
                break
            end
        end
        if targetFloor then
            break
        end
    end

    if not targetFloor then
        Remotes.StealFailed:FireClient(player, "No free slots on your base!")
        return
    end

    local item = data.inventory[idx]
    if not item then
        Remotes.StealFailed:FireClient(player, "Invalid item.")
        return
    end

    local success = PlayerManager.placeBrainrot(player, idx, targetFloor, targetSlot)
    if not success then
        Remotes.StealFailed:FireClient(player, "Could not place brainrot.")
        return
    end

    -- Create the visual model in the base
    local base = PlayerManager.getPlayerBase(player)
    if base and BaseBuilder then
        BaseBuilder.placeBrainrotInBase(base, item.brainrotName, targetFloor, targetSlot)
    end

    -- Notify client (legacy single-slot payload kept for UI compatibility)
    Remotes.BrainrotPlaced:FireClient(player, item.brainrotName, targetSlot)
    Remotes.UpdateInventory:FireClient(player, data.inventory)

    if GameConfig.DEBUG_MODE then
        print(
            "[ShopManager] "
                .. player.Name
                .. " placed "
                .. item.brainrotName
                .. " on Floor "
                .. targetFloor
                .. " Slot "
                .. targetSlot
        )
    end
end

-- ============================================================
-- ROBUX DEVELOPER PRODUCT HANDLING
-- ============================================================

--- Look up a starter pack by its Robux developer product ID (or nil).
local function findStarterPackByProductId(productId: number)
    for _, pack in ipairs(StarterPackData) do
        if pack.devProductKey then
            local configuredId = GameConfig.DEV_PRODUCTS[pack.devProductKey]
            if configuredId and configuredId > 0 and configuredId == productId then
                return pack
            end
        end
    end
    return nil
end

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

        -- Starter-pack Robux products: grant reward and notify client UI.
        local starterPack = findStarterPackByProductId(productId)
        if starterPack then
            MoneyManager.addMoney(player, starterPack.reward)
            Remotes.StarterClaimed:FireClient(player, starterPack.id, true, starterPack.reward)
            PlayerManager.save(player)
            if GameConfig.DEBUG_MODE then
                print(
                    "[ShopManager] " .. player.Name .. " bought " .. starterPack.id .. " pack: $" .. starterPack.reward
                )
            end
            return Enum.ProductPurchaseDecision.PurchaseGranted
        end

        -- Match product ID to gear Robux purchases (each gear has an optional devProductKey)
        for _, gear in ipairs(ShopData.gears) do
            if gear.devProductKey then
                local gearProductId = GameConfig.DEV_PRODUCTS[gear.devProductKey]
                if gearProductId and gearProductId > 0 and gearProductId == productId then
                    grantRobuxGear(player, gear.id)
                    PlayerManager.save(player)
                    return Enum.ProductPurchaseDecision.PurchaseGranted
                end
            end
        end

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
                if
                    info.rarity == "Common"
                    or info.rarity == "Uncommon"
                    or info.rarity == "Rare"
                    or info.rarity == "Epic"
                then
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
            -- Grant a Gold Lucky Block opening (server-side, no remote roundtrip).
            LuckyBlockManager.grantRobuxBlock(player, "Gold")
        elseif productId == GameConfig.DEV_PRODUCTS.LUCKY_BLOCK_PURPLE then
            LuckyBlockManager.grantRobuxBlock(player, "Purple")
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
    LuckyBlockManager = require(script.Parent.LuckyBlockManager)
    HeldBrainrotManager = require(script.Parent.HeldBrainrotManager)

    -- Wire up remote event listeners
    Remotes.BuyGear.OnServerEvent:Connect(handleBuyGear)
    Remotes.SellGear.OnServerEvent:Connect(handleSellGear)
    Remotes.SelectHotbarSlot.OnServerEvent:Connect(handleSelectHotbarSlot)
    Remotes.EquipGearFromInventory.OnServerEvent:Connect(handleEquipGearFromInventory)
    Remotes.SwapHotbarSlots.OnServerEvent:Connect(handleSwapHotbarSlots)
    Remotes.MoveToInventory.OnServerEvent:Connect(handleMoveToInventory)
    Remotes.MoveFromInventory.OnServerEvent:Connect(handleMoveFromInventory)
    Remotes.SellBrainrot.OnServerEvent:Connect(handleSellBrainrot)
    Remotes.PlaceBrainrot.OnServerEvent:Connect(handlePlaceBrainrot)

    -- Push the initial gear state to each joining player (after their data loads).
    Players.PlayerAdded:Connect(function(player)
        task.delay(2, function()
            if player.Parent then
                pushGearState(player)
            end
        end)
    end)

    -- Setup Robux receipt processing
    setupProcessReceipt()

    print("[ShopManager] Initialized.")
end

return ShopManager
