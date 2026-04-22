--[[
	RarityConfig Module
	Defines the 7 rarity tiers with their visual properties and income rates.
	Used by BrainrotData, BaseBuilder, and UI modules.
]]

return {
    Common = {
        name = "Common",
        level = 1,
        color = Color3.fromRGB(150, 150, 150), -- Gray
        incomePerSec = 1,
        stealCostType = "InGame",
    },
    Uncommon = {
        name = "Uncommon",
        level = 2,
        color = Color3.fromRGB(50, 200, 50), -- Green
        incomePerSec = 5,
        stealCostType = "InGame",
    },
    Rare = {
        name = "Rare",
        level = 3,
        color = Color3.fromRGB(50, 100, 220), -- Blue
        incomePerSec = 15,
        stealCostType = "InGame",
    },
    Epic = {
        name = "Epic",
        level = 4,
        color = Color3.fromRGB(128, 0, 255), -- Purple
        incomePerSec = 50,
        stealCostType = "InGame",
    },
    Legendary = {
        name = "Legendary",
        level = 5,
        color = Color3.fromRGB(255, 165, 0), -- Gold/Orange
        incomePerSec = 200,
        stealCostType = "Robux",
    },
    Mythic = {
        name = "Mythic",
        level = 6,
        color = Color3.fromRGB(220, 0, 120), -- Magenta/Red
        incomePerSec = 1000,
        stealCostType = "Robux",
    },
    Secret = {
        name = "Secret",
        level = 7,
        color = Color3.fromRGB(255, 215, 0), -- Base gold (animated rainbow in-game)
        incomePerSec = 10000,
        stealCostType = "Robux",
        isAnimated = true, -- rainbow color loop in BaseBuilder
    },
}
