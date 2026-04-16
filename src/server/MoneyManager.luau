--[[
	MoneyManager Module
	Handles passive income generation, money add/remove, and client sync.

	Responsibilities:
	- Run a 1-second income loop for all online players
	- Calculate income from placed brainrots + rebirth boost + premium perks
	- Provide addMoney / removeMoney helpers for other managers
	- Fire UpdateMoney remote to keep clients in sync
]]

local Players = game:GetService("Players")

local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
local BrainrotData = require(game.ReplicatedStorage.Shared.BrainrotData)

local Remotes = game.ReplicatedStorage.Remotes
local UpdateMoney = Remotes.UpdateMoney

local PlayerManager -- set in init() to avoid circular require

local MoneyManager = {}

-- ============================================================
-- PRIVATE FUNCTIONS
-- ============================================================

--- Calculate total income per second for a player
local function calculateIncome(data): number
	local baseIncome = 0

	-- Sum income from all placed brainrots
	for _, brainrotName in pairs(data.placedBrainrots) do
		local brainrotInfo = BrainrotData[brainrotName]
		if brainrotInfo then
			baseIncome = baseIncome + brainrotInfo.incomePerSec
		end
	end

	-- Apply rebirth boost: +REBIRTH_BOOST_PER_LEVEL% per rebirth level
	local rebirthMultiplier = 1 + (data.rebirthLevel * GameConfig.REBIRTH_BOOST_PER_LEVEL / 100)
	local income = baseIncome * rebirthMultiplier

	-- Apply double money perk
	if data.premiumPerks and data.premiumPerks.doubleMoney then
		income = income * 2
	end

	return income
end

-- ============================================================
-- PUBLIC API
-- ============================================================

--- Add money to a player and sync to client
function MoneyManager.addMoney(player: Player, amount: number)
	local data = PlayerManager.getData(player)
	if not data then return end

	data.money = data.money + amount

	-- Update leaderstats
	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		local moneyValue = leaderstats:FindFirstChild("Money")
		if moneyValue then
			moneyValue.Value = data.money
		end
	end

	-- Sync to client
	UpdateMoney:FireClient(player, data.money)
end

--- Remove money from a player. Returns true if successful (had enough).
function MoneyManager.removeMoney(player: Player, amount: number): boolean
	local data = PlayerManager.getData(player)
	if not data then return false end

	if data.money < amount then
		return false
	end

	data.money = data.money - amount

	-- Update leaderstats
	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		local moneyValue = leaderstats:FindFirstChild("Money")
		if moneyValue then
			moneyValue.Value = data.money
		end
	end

	-- Sync to client
	UpdateMoney:FireClient(player, data.money)
	return true
end

--- Get a player's current money
function MoneyManager.getMoney(player: Player): number
	local data = PlayerManager.getData(player)
	if not data then return 0 end
	return data.money
end

--- Get income per second for display purposes
function MoneyManager.getIncomePerSec(player: Player): number
	local data = PlayerManager.getData(player)
	if not data then return 0 end
	return calculateIncome(data)
end

-- ============================================================
-- INITIALIZATION
-- ============================================================

function MoneyManager.init()
	PlayerManager = require(script.Parent.PlayerManager)

	-- Passive income loop: every MONEY_UPDATE_INTERVAL seconds
	task.spawn(function()
		while true do
			task.wait(GameConfig.MONEY_UPDATE_INTERVAL)

			for _, player in ipairs(Players:GetPlayers()) do
				local data = PlayerManager.getData(player)
				if data then
					local income = calculateIncome(data)
					if income > 0 then
						data.money = data.money + income

						-- Update leaderstats
						local leaderstats = player:FindFirstChild("leaderstats")
						if leaderstats then
							local moneyValue = leaderstats:FindFirstChild("Money")
							if moneyValue then
								moneyValue.Value = data.money
							end
						end

						-- Sync to client
						UpdateMoney:FireClient(player, data.money)
					end
				end
			end

			if GameConfig.DEBUG_MODE then
				-- Only log occasionally to reduce spam
				-- (every 60 ticks = ~60 seconds)
			end
		end
	end)

	print("[MoneyManager] Initialized.")
end

return MoneyManager
