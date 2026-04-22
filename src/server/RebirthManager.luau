--[[
	RebirthManager Module
	Handles the rebirth (prestige) system.

	When a player rebirths:
	- Money is reset to 0
	- Rebirth level increases by 1
	- Base gains +2 additional slots
	- Permanent income boost: +REBIRTH_BOOST_PER_LEVEL% per level
	- Brainrots and gears are kept
]]

local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
local Util = require(game.ReplicatedStorage.Shared.Util)

local Remotes = game.ReplicatedStorage.Remotes

local PlayerManager -- set in init()
local MoneyManager -- set in init()
local BaseBuilder -- set in init()
local AntiCheat -- set in init()

local RebirthManager = {}

-- ============================================================
-- PUBLIC API
-- ============================================================

--- Get the cost for the next rebirth level
function RebirthManager.getRebirthCost(currentLevel: number): number
    return Util.getRebirthCost(currentLevel + 1, GameConfig.REBIRTH_COSTS)
end

-- ============================================================
-- INITIALIZATION
-- ============================================================

function RebirthManager.init()
    PlayerManager = require(script.Parent.PlayerManager)
    MoneyManager = require(script.Parent.MoneyManager)
    BaseBuilder = require(script.Parent.BaseBuilder)
    AntiCheat = require(script.Parent.AntiCheat)

    Remotes.RequestRebirth.OnServerEvent:Connect(function(player: Player)
        if not AntiCheat.checkRateLimit(player, "rebirth", 3) then
            return
        end

        local data = PlayerManager.getData(player)
        if not data then
            return
        end

        local cost = RebirthManager.getRebirthCost(data.rebirthLevel)

        -- Check if player has enough money
        if data.money < cost then
            Remotes.StealFailed:FireClient(player, "Not enough money! Need " .. Util.formatMoney(cost))
            return
        end

        -- Execute rebirth
        data.money = 0
        data.rebirthLevel = data.rebirthLevel + 1

        -- Update leaderstats
        local leaderstats = player:FindFirstChild("leaderstats")
        if leaderstats then
            local moneyValue = leaderstats:FindFirstChild("Money")
            if moneyValue then
                moneyValue.Value = 0
            end
            local rebirthValue = leaderstats:FindFirstChild("Rebirth")
            if rebirthValue then
                rebirthValue.Value = data.rebirthLevel
            end
        end

        -- Expand base with new slots
        local base = PlayerManager.getPlayerBase(player)
        if base and BaseBuilder then
            local newSlots = GameConfig.BASE_STARTING_SLOTS + (data.rebirthLevel * GameConfig.BASE_SLOTS_PER_REBIRTH)
            BaseBuilder.expandBase(base, newSlots)
        end

        -- Sync to client
        Remotes.UpdateMoney:FireClient(player, data.money)
        Remotes.UpdateInventory:FireClient(player, data.inventory)

        -- Notify success
        local boostPercent = data.rebirthLevel * GameConfig.REBIRTH_BOOST_PER_LEVEL
        Remotes.StealSuccess:FireClient(
            player,
            "Rebirth Level " .. data.rebirthLevel .. " (+" .. boostPercent .. "% boost!)",
            "Rebirth"
        )

        if GameConfig.DEBUG_MODE then
            print("[RebirthManager] " .. player.Name .. " rebirthed to level " .. data.rebirthLevel)
        end
    end)

    print("[RebirthManager] Initialized.")
end

return RebirthManager
