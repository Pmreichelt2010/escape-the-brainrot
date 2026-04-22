--[[
	LuckyBlockManager Module
	Spawns Lucky Blocks on the map and handles opening logic.

	Responsibilities:
	- Spawn Normal Lucky Blocks at fixed map positions
	- Handle OpenLuckyBlock remote: validate, roll loot, add to inventory
	- Respawn blocks after a cooldown timer
	- Support Gold/Purple blocks (via Robux shop integration)
]]

local CollectionService = game:GetService("CollectionService")

local BrainrotData = require(game.ReplicatedStorage.Shared.BrainrotData)
local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
local LuckyBlockData = require(game.ReplicatedStorage.Shared.LuckyBlockData)
local RarityConfig = require(game.ReplicatedStorage.Shared.RarityConfig)
local Util = require(game.ReplicatedStorage.Shared.Util)

local Remotes = game.ReplicatedStorage.Remotes

local PlayerManager -- set in init()
local MoneyManager -- set in init()
local AntiCheat -- set in init()

local LuckyBlockManager = {}

-- Active lucky block parts: [blockPart] = { blockType, spawnPosition }
local activeBlocks = {}

-- ============================================================
-- PRIVATE FUNCTIONS
-- ============================================================

--- Get all brainrots of a specific rarity
local function getBrainrotsByRarity(rarity: string): { string }
    local result = {}
    for name, data in pairs(BrainrotData) do
        if data.rarity == rarity then
            table.insert(result, name)
        end
    end
    return result
end

--- Roll a random brainrot from a lucky block's weighted pool
local function rollLoot(blockType: string): string?
    local blockData = LuckyBlockData[blockType]
    if not blockData then
        return nil
    end

    -- Pick a rarity tier using weighted random
    local rarityEntry = Util.weightedRandom(blockData.pool)
    if not rarityEntry then
        return nil
    end

    -- Pick a random brainrot of that rarity
    local candidates = getBrainrotsByRarity(rarityEntry.rarity)
    if #candidates == 0 then
        return nil
    end

    return candidates[math.random(1, #candidates)]
end

--- Create a Lucky Block part at a position
local function createBlockPart(blockType: string, position: Vector3): Part?
    local blockData = LuckyBlockData[blockType]
    if not blockData then
        return nil
    end

    local block = Instance.new("Part")
    block.Name = "LuckyBlock_" .. blockType
    block.Size = Vector3.new(4, 4, 4)
    block.Position = position + Vector3.new(0, 3, 0)
    block.Anchored = true
    block.CanCollide = true
    block.Color = blockData.color
    block.Material = Enum.Material.Neon

    -- Tag for identification
    CollectionService:AddTag(block, "LuckyBlock")
    block:SetAttribute("BlockType", blockType)

    -- Billboard label
    local billboard = Instance.new("BillboardGui")
    billboard.Name = "Label"
    billboard.Size = UDim2.new(4, 0, 2, 0)
    billboard.StudsOffset = Vector3.new(0, 4, 0)
    billboard.AlwaysOnTop = false
    billboard.MaxDistance = 50

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, 0, 1, 0)
    label.BackgroundTransparency = 1
    label.Text = blockData.name
        .. "\n"
        .. (blockData.costType == "Robux" and (blockData.cost .. " R$") or Util.formatMoney(blockData.cost))
    label.TextColor3 = blockData.color
    label.TextScaled = true
    label.Font = Enum.Font.GothamBold
    label.Parent = billboard

    billboard.Parent = block

    -- "?" text on the block face
    local surfaceGui = Instance.new("SurfaceGui")
    surfaceGui.Face = Enum.NormalId.Front
    surfaceGui.CanvasSize = Vector2.new(100, 100)

    local questionMark = Instance.new("TextLabel")
    questionMark.Size = UDim2.new(1, 0, 1, 0)
    questionMark.BackgroundTransparency = 1
    questionMark.Text = "?"
    questionMark.TextColor3 = Color3.fromRGB(255, 255, 255)
    questionMark.TextScaled = true
    questionMark.Font = Enum.Font.GothamBold
    questionMark.Parent = surfaceGui

    surfaceGui.Parent = block

    -- ProximityPrompt
    local prompt = Instance.new("ProximityPrompt")
    prompt.Name = "OpenPrompt"
    prompt.ActionText = "Open"
    prompt.ObjectText = blockData.name
    prompt.HoldDuration = 1
    prompt.MaxActivationDistance = 8
    prompt.Parent = block

    -- Handle proximity prompt triggered
    prompt.Triggered:Connect(function(player)
        LuckyBlockManager.openBlock(player, block)
    end)

    local luckyBlocksFolder = game.Workspace:FindFirstChild("LuckyBlocks")
    if luckyBlocksFolder then
        block.Parent = luckyBlocksFolder
    end

    return block
end

-- ============================================================
-- PUBLIC API
-- ============================================================

--- Spawn a lucky block at a position
function LuckyBlockManager.spawnBlock(blockType: string, position: Vector3): Part?
    local block = createBlockPart(blockType, position)
    if block then
        activeBlocks[block] = {
            blockType = blockType,
            spawnPosition = position,
        }
    end
    return block
end

--- Grant the loot from a Robux-purchased Lucky Block (no cost check).
--- Called server-side from ShopManager's ProcessReceipt after payment.
function LuckyBlockManager.grantRobuxBlock(player: Player, blockType: string)
    local brainrotName = rollLoot(blockType)
    if not brainrotName then
        warn("[LuckyBlockManager] grantRobuxBlock: rollLoot failed for " .. tostring(blockType))
        return
    end

    PlayerManager.addToInventory(player, brainrotName, "LuckyBlock")

    local brainrotInfo = BrainrotData[brainrotName]
    local rarity = brainrotInfo and brainrotInfo.rarity or "Common"
    Remotes.StealSuccess:FireClient(player, brainrotName, rarity)

    local data = PlayerManager.getData(player)
    if data then
        Remotes.UpdateInventory:FireClient(player, data.inventory)
    end
end

--- Open a lucky block (triggered by ProximityPrompt or remote)
function LuckyBlockManager.openBlock(player: Player, blockPart: Instance)
    if not blockPart or not blockPart.Parent then
        return
    end

    -- Rate limit
    if not AntiCheat.checkRateLimit(player, "luckyblock", 2) then
        return
    end

    local blockType = blockPart:GetAttribute("BlockType")
    if not blockType then
        return
    end

    local blockData = LuckyBlockData[blockType]
    if not blockData then
        return
    end

    -- Check cost
    if blockData.costType == "InGame" then
        if not MoneyManager.removeMoney(player, blockData.cost) then
            Remotes.StealFailed:FireClient(player, "Not enough money for " .. blockData.name .. "!")
            return
        end
    elseif blockData.costType == "Robux" then
        -- Robux blocks handled via ShopManager product purchase flow
        Remotes.StealFailed:FireClient(player, "Purchase this from the Robux Shop!")
        return
    end

    -- Roll loot
    local brainrotName = rollLoot(blockType)
    if not brainrotName then
        -- Refund on error
        if blockData.costType == "InGame" then
            MoneyManager.addMoney(player, blockData.cost)
        end
        warn("[LuckyBlockManager] Failed to roll loot for " .. blockType)
        return
    end

    -- Add to inventory
    PlayerManager.addToInventory(player, brainrotName, "LuckyBlock")

    -- Notify player
    local brainrotInfo = BrainrotData[brainrotName]
    local rarity = brainrotInfo and brainrotInfo.rarity or "Common"
    Remotes.StealSuccess:FireClient(player, brainrotName, rarity)

    -- Update inventory on client
    local data = PlayerManager.getData(player)
    if data then
        Remotes.UpdateInventory:FireClient(player, data.inventory)
    end

    if GameConfig.DEBUG_MODE then
        print(
            "[LuckyBlockManager] "
                .. player.Name
                .. " opened "
                .. blockData.name
                .. " -> "
                .. brainrotName
                .. " ["
                .. rarity
                .. "]"
        )
    end

    -- Destroy block and schedule respawn
    local blockInfo = activeBlocks[blockPart]
    activeBlocks[blockPart] = nil
    blockPart:Destroy()

    if blockInfo then
        task.delay(GameConfig.LUCKY_BLOCK_RESPAWN_TIME, function()
            LuckyBlockManager.spawnBlock(blockInfo.blockType, blockInfo.spawnPosition)
        end)
    end
end

-- ============================================================
-- INITIALIZATION
-- ============================================================

function LuckyBlockManager.init()
    PlayerManager = require(script.Parent.PlayerManager)
    MoneyManager = require(script.Parent.MoneyManager)
    AntiCheat = require(script.Parent.AntiCheat)

    -- Spawn initial Normal lucky blocks at tagged spawn points
    local spawnPoints = game.Workspace:FindFirstChild("LuckyBlocks")
    if spawnPoints then
        -- Look for spawn markers created by MapSetup
        for _, child in ipairs(spawnPoints:GetChildren()) do
            if CollectionService:HasTag(child, "LuckyBlockSpawn") then
                LuckyBlockManager.spawnBlock("Normal", child.Position)
            end
        end
    end

    -- (No OpenLuckyBlock.OnServerEvent listener: that would let any client fire
    -- the remote from the console and receive free Purple-tier loot. Robux-
    -- purchased blocks are granted server-side via LuckyBlockManager.grantRobuxBlock
    -- from ShopManager's ProcessReceipt.)

    print("[LuckyBlockManager] Initialized.")
end

return LuckyBlockManager
