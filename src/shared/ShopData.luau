--[[
	ShopData Module
	Defines all purchasable items in the Gears Shop and Robux Shop.
	Gears are bought with in-game money; premium items with Robux.
]]

return {
	-- ============================================================
	-- GEARS SHOP (In-Game currency)
	-- ============================================================
	gears = {
		{
			id = "speed_coil",
			name = "Speed Coil",
			price = 5000,
			currencyType = "InGame",
			description = "+50% movement speed",
			effect = "walkSpeedBoost",
			effectValue = 1.5,   -- multiplier on base WalkSpeed (16 * 1.5 = 24)
			order = 1,
		},
		{
			id = "grappling_gun",
			name = "Grappling Gun",
			price = 25000,
			currencyType = "InGame",
			description = "Pull yourself to bases with a grappling hook",
			effect = "grapplingHook",
			effectValue = 100,   -- max grapple range in studs
			order = 2,
		},
		{
			id = "double_collector",
			name = "Double Collector",
			price = 100000,
			currencyType = "InGame",
			description = "2x money from selling brainrots",
			effect = "doubleSellMultiplier",
			effectValue = 2,
			order = 3,
		},
		-- Placeholder gear slots for future expansion
		{
			id = "placeholder_gear_4",
			name = "Coming Soon",
			price = 0,
			currencyType = "InGame",
			description = "A mysterious gear...",
			effect = "none",
			effectValue = 0,
			order = 4,
			disabled = true,
		},
		{
			id = "placeholder_gear_5",
			name = "Coming Soon",
			price = 0,
			currencyType = "InGame",
			description = "Another mysterious gear...",
			effect = "none",
			effectValue = 0,
			order = 5,
			disabled = true,
		},
	},

	-- ============================================================
	-- ROBUX SHOP (premium currency)
	-- Dev Product IDs are set in GameConfig.DEV_PRODUCTS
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
