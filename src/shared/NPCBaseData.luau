--[[
	NPCBaseData Module
	Defines all NPC base configurations that can spawn on the map.
	Each NPC base has a name, visual style, brainrot loadout, and spawn parameters.

	Fields:
	  displayName  - Name shown on the base sign
	  color        - Base platform color
	  brainrots    - List of brainrot names to populate the base with
	  spawnWeight  - Higher value = more likely to be selected for spawning
	  tier         - Difficulty zone this base belongs to
	  respawnTime  - Seconds until this base type can respawn after being emptied
]]

return {
    -- ============================================================
    -- EASY ZONE
    -- ============================================================
    ["Sammy"] = {
        displayName = "Sammy's Base",
        color = Color3.fromRGB(255, 100, 100),
        brainrots = {
            "Tralalelo Tralala",
            "Bombardiro Crocodilo",
            "Tralalelo Tralala",
        },
        spawnWeight = 10,
        tier = "Easy",
        respawnTime = 1200,
    },
    ["Noobster"] = {
        displayName = "Noobster's Base",
        color = Color3.fromRGB(100, 255, 100),
        brainrots = {
            "Bombardiro Crocodilo",
            "Tralalelo Tralala",
        },
        spawnWeight = 10,
        tier = "Easy",
        respawnTime = 1200,
    },

    -- ============================================================
    -- MEDIUM ZONE
    -- ============================================================
    ["Trader Joe"] = {
        displayName = "Trader Joe's Base",
        color = Color3.fromRGB(200, 180, 120),
        brainrots = {
            "Bombombini Gusini",
            "Cappucino Assassino",
            "Tralalelo Tralala",
        },
        spawnWeight = 7,
        tier = "Medium",
        respawnTime = 1200,
    },

    -- ============================================================
    -- NORMAL ZONE
    -- ============================================================
    ["BlueMaster"] = {
        displayName = "BlueMaster's Base",
        color = Color3.fromRGB(80, 130, 220),
        brainrots = {
            "Glorbo Fruttodrillo",
            "Bombombini Gusini",
            "Cappucino Assassino",
        },
        spawnWeight = 5,
        tier = "Normal",
        respawnTime = 1500,
    },

    -- ============================================================
    -- HARD ZONE
    -- ============================================================
    ["BigBoss"] = {
        displayName = "BigBoss's Base",
        color = Color3.fromRGB(255, 165, 0),
        brainrots = {
            "Lirili Larila",
            "Shrimpo Dimplo",
            "Glorbo Fruttodrillo",
        },
        spawnWeight = 3,
        tier = "Hard",
        respawnTime = 1800,
    },

    -- ============================================================
    -- ULTIMATE ZONE
    -- ============================================================
    ["GoldKing"] = {
        displayName = "GoldKing's Base",
        color = Color3.fromRGB(255, 215, 0),
        brainrots = {
            "Granadaio Fruttifero",
            "Lirili Larila",
            "Shrimpo Dimplo",
            "Frigo Camelo",
        },
        spawnWeight = 2,
        tier = "Ultimate",
        respawnTime = 2400,
    },

    -- ============================================================
    -- INSANE ZONE
    -- ============================================================
    ["DarkLord"] = {
        displayName = "DarkLord's Base",
        color = Color3.fromRGB(139, 0, 0),
        brainrots = {
            "Il Cacto del Destino",
            "Granadaio Fruttifero",
            "Shrimpo Dimplo",
            "Lirili Larila",
        },
        spawnWeight = 1,
        tier = "Insane",
        respawnTime = 2400,
    },

    -- ============================================================
    -- NIGHTMARE ZONE
    -- ============================================================
    ["ShadowQueen"] = {
        displayName = "ShadowQueen's Base",
        color = Color3.fromRGB(40, 0, 40),
        brainrots = {
            "Brr Brr Patapim",
            "Il Cacto del Destino",
            "Granadaio Fruttifero",
            "Lirili Larila",
            "Shrimpo Dimplo",
        },
        spawnWeight = 1,
        tier = "Nightmare",
        respawnTime = 3000,
    },

    -- ============================================================
    -- ANCIENT ZONE (endgame)
    -- ============================================================
    ["AncientOne"] = {
        displayName = "The Ancient One's Base",
        color = Color3.fromRGB(50, 50, 120),
        brainrots = {
            "Tung Tung Tung Sahur",
            "Ballerina Cappuccina",
            "Brr Brr Patapim",
            "Il Cacto del Destino",
            "Granadaio Fruttifero",
            "Shrimpo Dimplo",
        },
        spawnWeight = 1,
        tier = "Ancient",
        respawnTime = 3600,
    },
}
