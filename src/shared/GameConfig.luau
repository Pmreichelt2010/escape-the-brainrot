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
    MONEY_UPDATE_INTERVAL = 1, -- seconds between passive income ticks
    AUTO_SAVE_INTERVAL = 60, -- seconds between DataStore auto-saves
    STARTING_MONEY = 0,
    SELL_PRICE_FACTOR = 0.5, -- sell price = steal cost * this factor

    -- ============================================================
    -- STEAL MECHANIC
    -- ============================================================
    STEAL_PROXIMITY_RADIUS = 8, -- studs (client-side proximity check)
    STEAL_SERVER_RADIUS = 15, -- studs (server-side check, larger for latency)
    STEAL_HOLD_DURATION = 3, -- seconds player must hold to steal
    STEAL_COOLDOWN = 1, -- seconds between steal attempts per player

    -- ============================================================
    -- BASES
    -- ============================================================
    -- Every base has exactly 8 slots; rebirth does not add slots.
    BASE_STARTING_SLOTS = 8,
    BASE_SLOTS_PER_REBIRTH = 0,
    BASE_PLATE_SIZE = 20, -- legacy (unused by rectangular grid bases)

    -- Reference rectangle (opposite corners) defining ONE base footprint.
    -- Size is derived from these; all 8 bases are clones of this size.
    BASE_CORNER_A = Vector3.new(99.58019256591797, 2.9980251789093018, 106.96250915527344),
    BASE_CORNER_B = Vector3.new(60.272525787353516, 2.9980249404907227, 79.32623291015625),

    -- Grid: 4 columns (X) x 2 rows (Z), placed next to each other with even gaps.
    BASE_GRID_COLUMNS = 4,
    BASE_GRID_ROWS = 2,
    BASE_GRID_SPACING = 8, -- studs gap between adjacent bases

    -- Plate thickness. The reference corner Y is treated as the top surface.
    BASE_PLATE_THICKNESS = 1,

    -- Fixed slot count per base
    BASE_SLOTS_PER_BASE = 8,

    -- ============================================================
    -- NPC BASES
    -- ============================================================
    NPC_BASE_SPAWN_INTERVAL = 1200, -- seconds (20 minutes) between NPC base spawns
    MAX_SIMULTANEOUS_NPC_BASES = 6,
    NPC_BASE_EMPTY_DESPAWN_DELAY = 30, -- seconds before empty NPC base disappears

    -- ============================================================
    -- LUCKY BLOCKS
    -- ============================================================
    LUCKY_BLOCK_RESPAWN_TIME = 300, -- seconds (5 minutes)
    MAX_FREE_LUCKY_BLOCKS_ON_MAP = 2,

    -- ============================================================
    -- REBIRTH
    -- ============================================================
    REBIRTH_BOOST_PER_LEVEL = 10, -- percent per rebirth level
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
    EVENT_DURATION = 180, -- seconds (3 minutes)
    GOLD_SHOWER_NPC_COUNT = 3, -- golden NPC bases spawned during Gold Shower

    -- ============================================================
    -- ROBUX DEVELOPER PRODUCT IDS
    -- Replace 0 with real IDs from Roblox Creator Hub before release
    -- ============================================================
    DEV_PRODUCTS = {
        DOUBLE_MONEY = 0, -- 99 R$ - 2x passive income
        FREEZE_GUARDS = 0, -- 49 R$ - protect base 60s
        RANDOM_BRAINROT = 0, -- 19 R$ - random Common-Epic brainrot
        LUCKY_BLOCK_GOLD = 0, -- 49 R$ - open Gold Lucky Block
        LUCKY_BLOCK_PURPLE = 0, -- 99 R$ - open Purple Lucky Block
        VIP = 0, -- 299 R$ - VIP status
        STARTER_PACK_SMALL = 0, -- 100 R$ - $10k in-game
        STARTER_PACK_MEDIUM = 0, -- 500 R$ - $100k in-game
        STARTER_PACK_LARGE = 0, -- 200 R$ - $1M in-game

        -- CashShop (ShopGui) dev products. Keys mirror `ProductKey` attributes
        -- on the buy-buttons in game.StarterGui.ShopGui, upper-cased.
        CASH_25K = 0, -- 5 R$  - +$25K
        CASH_100K = 0, -- 8 R$  - +$100K
        CASH_500K = 0, -- 12 R$ - +$500K
        CASH_MILLIONAIRE = 0, -- 35 R$ - +$2.5M
        SPECIAL_OFFER = 0, -- 9 R$
        X2_CASH = 0, -- 149 R$ - 2x cash perk
        SERVER_LUCK = 0, -- 19 R$ - server-wide luck x2 (15 min)
        STARTER_PACK = 0, -- 9 R$   - starter bundle
        PRO_PACK = 0, -- 49 R$
        MASTER_PACK = 0, -- 99 R$
        MYTHICALS = 0, -- 99 R$
        SECRETS = 0, -- 149 R$
        GODLYS = 0, -- 449 R$
        EXCLUSIVES = 0, -- 599 R$
        CELESTIALS = 0, -- 899 R$
        DIVINES = 0, -- 1099 R$

        -- Gear shop Robux upgrades (create as Developer Products in Creator Hub)
        GEAR_SPEED_COIN_3 = 0, -- 50 R$  - Speed Coin 3 (2.0x)
        GEAR_RAINBOW_CARPET = 0, -- 150 R$ - Rainbow Carpet (flight)
        GEAR_DARK_MATTER_SPEED = 0, -- 200 R$ - Dark Matter Speed Coin (3.0x)
        GEAR_DARK_MATTER_CARPET = 0, -- 500 R$ - Dark Matter Carpet (flight)
        GEAR_NEBULA_SPEED = 0, -- 300 R$ - Nebula Speed Coin (5.0x)
        GEAR_NEBULA_CARPET = 0, -- 299 R$ - Nebula Carpet (flight)
    },

    -- ============================================================
    -- ROBLOX GAME PASS IDS (one-time purchases, persistent ownership)
    -- Use MarketplaceService:PromptGamePassPurchase + UserOwnsGamePassAsync.
    -- ============================================================
    GAMEPASSES = {
        VIP = 1799726867, -- 149 R$ — permanent VIP status
    },

    -- ============================================================
    -- ANTI-CHEAT
    -- ============================================================
    MAX_REMOTE_EVENT_FREQUENCY = 0.5, -- min seconds between any remote events per player

    -- ============================================================
    -- DEBUG
    -- ============================================================
    DEBUG_MODE = true, -- true during development, false for release
}
