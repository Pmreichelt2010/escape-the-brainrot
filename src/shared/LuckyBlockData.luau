--[[
	LuckyBlockData Module
	Defines the three Lucky Block types with their costs and weighted brainrot loot pools.
	Weights are relative: a brainrot with weight 70 is 14x more likely than one with weight 5.
]]

return {
    -- ============================================================
    -- NORMAL LUCKY BLOCK (Yellow, In-Game currency)
    -- ============================================================
    Normal = {
        name = "Lucky Block",
        color = Color3.fromRGB(255, 220, 50), -- Yellow
        cost = 10000,
        costType = "InGame",
        -- Weighted pool: rarity name -> weight (must sum conceptually, but raw weights work)
        pool = {
            { rarity = "Common", weight = 70 },
            { rarity = "Uncommon", weight = 25 },
            { rarity = "Rare", weight = 5 },
        },
    },

    -- ============================================================
    -- GOLD LUCKY BLOCK (Gold, In-Game or Robux)
    -- ============================================================
    Gold = {
        name = "Gold Lucky Block",
        color = Color3.fromRGB(255, 185, 15), -- Gold
        cost = 100000,
        costType = "InGame", -- also available for 49 R$ via Robux Shop
        pool = {
            { rarity = "Uncommon", weight = 40 },
            { rarity = "Rare", weight = 35 },
            { rarity = "Epic", weight = 20 },
            { rarity = "Legendary", weight = 5 },
        },
    },

    -- ============================================================
    -- PURPLE LUCKY BLOCK (Purple, Robux only)
    -- ============================================================
    Purple = {
        name = "Purple Lucky Block",
        color = Color3.fromRGB(150, 50, 200), -- Purple
        cost = 99,
        costType = "Robux",
        pool = {
            { rarity = "Rare", weight = 30 },
            { rarity = "Epic", weight = 40 },
            { rarity = "Legendary", weight = 25 },
            { rarity = "Mythic", weight = 5 },
        },
    },
}
