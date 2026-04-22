--[[
	BrainrotData Module
	Central registry of all Brainrot figures in the game.
	All brainrot references in game logic MUST go through this module.
	Never hardcode brainrot names in scripts -- always look them up here.

	Fields per entry:
	  name           - Display name
	  rarity         - Rarity tier key (matches RarityConfig)
	  incomePerSec   - Passive money generated per second when placed
	  stealCostType  - "InGame" (in-game $) or "Robux" (real currency)
	  stealCost      - Cost to steal this brainrot
	  description    - Flavor text
	  placeholderColor - Color3 for the placeholder sphere model
]]

local RarityConfig = require(script.Parent.RarityConfig)

return {
    -- ============================================================
    -- COMMON ($1/sec, $100 In-Game to steal)
    -- ============================================================
    ["Tralalelo Tralala"] = {
        name = "Tralalelo Tralala",
        rarity = "Common",
        incomePerSec = 1,
        stealCostType = "InGame",
        stealCost = 100,
        description = "A classic Brainrot. Nothing special.",
        placeholderColor = RarityConfig.Common.color,
    },
    ["Bombardiro Crocodilo"] = {
        name = "Bombardiro Crocodilo",
        rarity = "Common",
        incomePerSec = 1,
        stealCostType = "InGame",
        stealCost = 100,
        description = "Half bomber, half crocodile. All brainrot.",
        placeholderColor = RarityConfig.Common.color,
    },

    -- ============================================================
    -- UNCOMMON ($5/sec, $500 In-Game to steal)
    -- ============================================================
    ["Bombombini Gusini"] = {
        name = "Bombombini Gusini",
        rarity = "Uncommon",
        incomePerSec = 5,
        stealCostType = "InGame",
        stealCost = 500,
        description = "A goose with explosive tendencies.",
        placeholderColor = RarityConfig.Uncommon.color,
    },
    ["Cappucino Assassino"] = {
        name = "Cappucino Assassino",
        rarity = "Uncommon",
        incomePerSec = 5,
        stealCostType = "InGame",
        stealCost = 500,
        description = "The deadliest coffee you'll ever meet.",
        placeholderColor = RarityConfig.Uncommon.color,
    },

    -- ============================================================
    -- RARE ($15/sec, $2,000 In-Game to steal)
    -- ============================================================
    ["Glorbo Fruttodrillo"] = {
        name = "Glorbo Fruttodrillo",
        rarity = "Rare",
        incomePerSec = 15,
        stealCostType = "InGame",
        stealCost = 2000,
        description = "A fruity creature from the deep internet.",
        placeholderColor = RarityConfig.Rare.color,
    },
    ["Frigo Camelo"] = {
        name = "Frigo Camelo",
        rarity = "Rare",
        incomePerSec = 15,
        stealCostType = "InGame",
        stealCost = 2000,
        description = "A camel that lives inside a fridge.",
        placeholderColor = RarityConfig.Rare.color,
    },

    -- ============================================================
    -- EPIC ($50/sec, $10,000 In-Game to steal)
    -- ============================================================
    ["Lirili Larila"] = {
        name = "Lirili Larila",
        rarity = "Epic",
        incomePerSec = 50,
        stealCostType = "InGame",
        stealCost = 10000,
        description = "Sings an enchanting melody that generates wealth.",
        placeholderColor = RarityConfig.Epic.color,
    },
    ["Shrimpo Dimplo"] = {
        name = "Shrimpo Dimplo",
        rarity = "Epic",
        incomePerSec = 50,
        stealCostType = "InGame",
        stealCost = 10000,
        description = "A tiny shrimp with enormous power.",
        placeholderColor = RarityConfig.Epic.color,
    },

    -- ============================================================
    -- LEGENDARY ($200/sec, 50 Robux to steal)
    -- ============================================================
    ["Granadaio Fruttifero"] = {
        name = "Granadaio Fruttifero",
        rarity = "Legendary",
        incomePerSec = 200,
        stealCostType = "Robux",
        stealCost = 50,
        description = "A legendary fruit warrior. Very profitable.",
        placeholderColor = RarityConfig.Legendary.color,
    },
    ["Il Cacto del Destino"] = {
        name = "Il Cacto del Destino",
        rarity = "Legendary",
        incomePerSec = 200,
        stealCostType = "Robux",
        stealCost = 50,
        description = "The Cactus of Destiny. Prickly but rich.",
        placeholderColor = RarityConfig.Legendary.color,
    },

    -- ============================================================
    -- MYTHIC ($1,000/sec, 200 Robux to steal)
    -- ============================================================
    ["Brr Brr Patapim"] = {
        name = "Brr Brr Patapim",
        rarity = "Mythic",
        incomePerSec = 1000,
        stealCostType = "Robux",
        stealCost = 200,
        description = "The rhythm of pure chaos. Incredibly valuable.",
        placeholderColor = RarityConfig.Mythic.color,
    },
    ["Ballerina Cappuccina"] = {
        name = "Ballerina Cappuccina",
        rarity = "Mythic",
        incomePerSec = 1000,
        stealCostType = "Robux",
        stealCost = 200,
        description = "A dancing coffee cup of mythical proportions.",
        placeholderColor = RarityConfig.Mythic.color,
    },

    -- ============================================================
    -- SECRET ($10,000/sec, 500 Robux to steal)
    -- ============================================================
    ["Tung Tung Tung Sahur"] = {
        name = "Tung Tung Tung Sahur",
        rarity = "Secret",
        incomePerSec = 10000,
        stealCostType = "Robux",
        stealCost = 500,
        description = "The rarest brainrot in existence. A rainbow legend.",
        placeholderColor = RarityConfig.Secret.color,
    },
}
