--[[
	ShopData Module
	Central gear & Robux-shop definitions used by both server and client.

	Gear data schema (per entry):
		id            unique string id (persists in player data)
		name          display name
		description   short UI text (1 line)
		order         sort order in shop UI (1..9)
		kind          "coin" | "carpet" — drives visuals and effect behaviour
		price         in-game price (0 = no in-game purchase path)
		robuxPrice    Robux price (0 = no Robux path)
		devProductKey matches a key in GameConfig.DEV_PRODUCTS (nil if no Robux)
		effect        table describing runtime behaviour:
		                { type = "gravity",  multiplier = number }   (coin)
		                { type = "walkSpeed", multiplier = number }  (coin)
		                { type = "fly",       speed = number }       (carpet)
		colors        { primary = Color3, secondary = Color3 } — UI + in-world tints
]]

local GearKinds = {
    COIN = "coin",
    CARPET = "carpet",
}

-- All carpets share the same flight speed per Patrick's spec.
local CARPET_FLY_SPEED = 60

return {
    -- ============================================================
    -- GEARS (9 items, in the order defined in the Gear-Shop PDF)
    -- ============================================================
    gears = {
        {
            id = "gravity_coin_1",
            name = "Gravity Coin 1",
            description = "Reduces gravity by 75%. Jump higher, fall slower.",
            order = 1,
            kind = GearKinds.COIN,
            price = 250,
            robuxPrice = 0,
            devProductKey = nil,
            effect = { type = "gravity", multiplier = 0.25 }, -- 100% - 75% = 25%
            colors = {
                primary = Color3.fromRGB(80, 150, 255), -- blau
                secondary = Color3.fromRGB(200, 230, 255),
            },
        },
        {
            id = "speed_coin_1",
            name = "Speed Coin 1",
            description = "50% faster walking (1.5x).",
            order = 2,
            kind = GearKinds.COIN,
            price = 1200,
            robuxPrice = 0,
            devProductKey = nil,
            effect = { type = "walkSpeed", multiplier = 1.5 },
            colors = {
                primary = Color3.fromRGB(230, 60, 60), -- rot
                secondary = Color3.fromRGB(255, 180, 180),
            },
        },
        {
            id = "speed_coin_2",
            name = "Speed Coin 2",
            description = "75% faster walking (1.75x).",
            order = 3,
            kind = GearKinds.COIN,
            price = 12500,
            robuxPrice = 0,
            devProductKey = nil,
            effect = { type = "walkSpeed", multiplier = 1.75 },
            colors = {
                primary = Color3.fromRGB(170, 80, 230), -- lila
                secondary = Color3.fromRGB(220, 180, 255),
            },
        },
        {
            id = "speed_coin_3",
            name = "Speed Coin 3",
            description = "100% faster walking (2.0x).",
            order = 4,
            kind = GearKinds.COIN,
            price = 100000,
            robuxPrice = 50,
            devProductKey = "GEAR_SPEED_COIN_3",
            effect = { type = "walkSpeed", multiplier = 2.0 },
            colors = {
                primary = Color3.fromRGB(70, 210, 90), -- grün
                secondary = Color3.fromRGB(180, 255, 200),
            },
        },
        {
            id = "rainbow_carpet",
            name = "Rainbow Carpet",
            description = "Fly. Look up to ascend, look down to descend.",
            order = 5,
            kind = GearKinds.CARPET,
            price = 100000000, -- 100M
            robuxPrice = 150,
            devProductKey = "GEAR_RAINBOW_CARPET",
            effect = { type = "fly", speed = CARPET_FLY_SPEED },
            colors = {
                primary = Color3.fromRGB(255, 100, 180), -- rainbow-ish base
                secondary = Color3.fromRGB(120, 200, 255),
            },
        },
        {
            id = "dark_matter_speed_coin",
            name = "Dark Matter Speed Coin",
            description = "Triple walk speed (3.0x).",
            order = 6,
            kind = GearKinds.COIN,
            price = 20000, -- 20k per PDF
            robuxPrice = 200,
            devProductKey = "GEAR_DARK_MATTER_SPEED",
            effect = { type = "walkSpeed", multiplier = 3.0 },
            colors = {
                primary = Color3.fromRGB(60, 20, 90), -- void
                secondary = Color3.fromRGB(140, 80, 200),
            },
        },
        {
            id = "dark_matter_carpet",
            name = "Dark Matter Carpet",
            description = "Fly (same speed as Rainbow Carpet). Void look.",
            order = 7,
            kind = GearKinds.CARPET,
            price = 2000000000000, -- 2 Billionen (DE) = 2e12
            robuxPrice = 500,
            devProductKey = "GEAR_DARK_MATTER_CARPET",
            effect = { type = "fly", speed = CARPET_FLY_SPEED },
            colors = {
                primary = Color3.fromRGB(30, 10, 60),
                secondary = Color3.fromRGB(120, 60, 200),
            },
        },
        {
            id = "nebula_speed_coin",
            name = "Nebula Speed Coin",
            description = "5x walk speed.",
            order = 8,
            kind = GearKinds.COIN,
            -- 1.2 Trilliarden (DE, kurze Skala) = 1.2e21. Above float precision —
            -- exact comparisons become lossy but adequate for idle-game balance.
            price = 1.2e21,
            robuxPrice = 300,
            devProductKey = "GEAR_NEBULA_SPEED",
            effect = { type = "walkSpeed", multiplier = 5.0 },
            colors = {
                primary = Color3.fromRGB(40, 230, 220), -- türkis
                secondary = Color3.fromRGB(150, 255, 240),
            },
        },
        {
            id = "nebula_carpet",
            name = "Nebula Carpet",
            description = "Fly (same speed as other carpets). Nebula look.",
            order = 9,
            kind = GearKinds.CARPET,
            price = 1e22, -- 10 Trilliarden
            robuxPrice = 299,
            devProductKey = "GEAR_NEBULA_CARPET",
            effect = { type = "fly", speed = CARPET_FLY_SPEED },
            colors = {
                primary = Color3.fromRGB(80, 40, 180),
                secondary = Color3.fromRGB(200, 100, 255),
            },
        },
    },

    -- Exported so callers don't re-declare kind strings.
    GearKinds = GearKinds,
    CARPET_FLY_SPEED = CARPET_FLY_SPEED,
    HOTBAR_SIZE = 9,

    -- ============================================================
    -- ROBUX SHOP (unchanged — used by other windows, not the Gear Shop)
    -- ============================================================
    robuxItems = {
        {
            id = "double_money",
            name = "Double Money",
            robuxPrice = 99,
            devProductKey = "DOUBLE_MONEY",
            description = "2x passive money generation (permanent)",
            order = 1,
        },
        {
            id = "freeze_guards",
            name = "Freeze Guards 60s",
            robuxPrice = 49,
            devProductKey = "FREEZE_GUARDS",
            description = "Protect your base from theft for 60 seconds",
            order = 2,
        },
        {
            id = "random_brainrot",
            name = "Random Brainrot",
            robuxPrice = 19,
            devProductKey = "RANDOM_BRAINROT",
            description = "Get a random Common-Epic brainrot instantly",
            order = 3,
        },
        {
            id = "lucky_block_gold",
            name = "Gold Lucky Block",
            robuxPrice = 49,
            devProductKey = "LUCKY_BLOCK_GOLD",
            description = "Open a Gold Lucky Block (high chance for Rare+)",
            order = 4,
        },
        {
            id = "vip",
            name = "V.I.P.",
            robuxPrice = 299,
            devProductKey = "VIP",
            description = "VIP status with exclusive perks and badge",
            order = 5,
        },
    },
}
