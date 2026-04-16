--[[
	GameConfig Module
	Central configuration for all game tuning values.
	Change values HERE, never hardcode them in game scripts.
]]

return {
	-- ============================================================
	-- SERVER
	-- ============================================================
	MAX_PLAYERS_PER_SERVER = 8,

	-- ============================================================
	-- MONEY / ECONOMY
	-- ============================================================
	MONEY_UPDATE_INTERVAL = 1,        -- seconds between passive income ticks
	AUTO_SAVE_INTERVAL = 60,          -- seconds between DataStore auto-saves
	STARTING_MONEY = 0,
	SELL_PRICE_FACTOR = 0.5,          -- sell price = steal cost * this factor

	-- ============================================================
	-- STEAL MECHANIC
	-- ============================================================
	STEAL_PROXIMITY_RADIUS = 8,       -- studs (client-side proximity check)
	STEAL_SERVER_RADIUS = 15,         -- studs (server-side check, larger for latency)
	STEAL_HOLD_DURATION = 3,          -- seconds player must hold to steal
	STEAL_COOLDOWN = 1,               -- seconds between steal attempts per player

	-- ============================================================
	-- BASES
	-- ============================================================
	BASE_STARTING_SLOTS = 4,          -- brainrot slots at rebirth level 0
	BASE_SLOTS_PER_REBIRTH = 2,       -- additional slots per rebirth
	BASE_PLATE_SIZE = 20,             -- studs (width and depth of base platform)

	-- ============================================================
	-- NPC BASES
	-- ============================================================
	NPC_BASE_SPAWN_INTERVAL = 1200,   -- seconds (20 minutes) between NPC base spawns
	MAX_SIMULTANEOUS_NPC_BASES = 6,
	NPC_BASE_EMPTY_DESPAWN_DELAY = 30, -- seconds before empty NPC base disappears

	-- ============================================================
	-- LUCKY BLOCKS
	-- ============================================================
	LUCKY_BLOCK_RESPAWN_TIME = 300,   -- seconds (5 minutes)
	MAX_FREE_LUCKY_BLOCKS_ON_MAP = 2,

	-- ============================================================
	-- REBIRTH
	-- ============================================================
	REBIRTH_BOOST_PER_LEVEL = 10,     -- percent per rebirth level
	REBIRTH_COSTS = {
		[1] = 500000,
		[2] = 2000000,
		[3] = 10000000,
		[4] = 50000000,
		-- Level 5+: previous cost * 5 (calculated dynamically)
	},

	-- ============================================================
	-- EVENTS
	-- ============================================================
	EVENT_DURATION = 180,             -- seconds (3 minutes)
	GOLD_SHOWER_NPC_COUNT = 3,        -- golden NPC bases spawned during Gold Shower

	-- ============================================================
	-- ROBUX DEVELOPER PRODUCT IDS
	-- Replace 0 with real IDs from Roblox Creator Hub before release
	-- ============================================================
	DEV_PRODUCTS = {
		DOUBLE_MONEY = 0,             -- 99 R$ - 2x passive income
		FREEZE_GUARDS = 0,            -- 49 R$ - protect base 60s
		RANDOM_BRAINROT = 0,          -- 19 R$ - random Common-Epic brainrot
		LUCKY_BLOCK_GOLD = 0,         -- 49 R$ - open Gold Lucky Block
		LUCKY_BLOCK_PURPLE = 0,       -- 99 R$ - open Purple Lucky Block
		VIP = 0,                      -- 299 R$ - VIP status
	},

	-- ============================================================
	-- ANTI-CHEAT
	-- ============================================================
	MAX_REMOTE_EVENT_FREQUENCY = 0.5, -- min seconds between any remote events per player

	-- ============================================================
	-- DEBUG
	-- ============================================================
	DEBUG_MODE = true,                -- true during development, false for release
}
