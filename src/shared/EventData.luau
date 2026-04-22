--[[
	EventData Module
	Defines server-wide events that admins can trigger.
	Each event has a duration, description, and special NPC base spawning rules.
]]

return {
    -- ============================================================
    -- GOLD SHOWER EVENT
    -- ============================================================
    GoldShower = {
        name = "Gold Shower",
        duration = 180, -- 3 minutes
        description = "Golden NPC bases spawn with rare brainrots!",
        announcement = "GOLD SHOWER EVENT! Collect rare Brainrots!",
        npcBasesToSpawn = 3,
        -- These NPC bases use special golden brainrot loadouts
        brainrotPool = {
            "Granadaio Fruttifero",
            "Il Cacto del Destino",
            "Brr Brr Patapim",
            "Ballerina Cappuccina",
        },
        baseColor = Color3.fromRGB(255, 215, 0), -- Gold
    },

    -- ============================================================
    -- EXCLUSIVE SPAWN EVENT
    -- ============================================================
    ExclusiveSpawn = {
        name = "Exclusive Spawn",
        duration = 300, -- 5 minutes
        description = "A special exclusive base has spawned!",
        announcement = "EXCLUSIVE BASE SPAWNED! Find it!",
        npcBasesToSpawn = 1,
        brainrotPool = {
            "Tung Tung Tung Sahur",
            "Brr Brr Patapim",
            "Ballerina Cappuccina",
        },
        baseColor = Color3.fromRGB(255, 100, 200), -- Pink
        noRespawn = true, -- does not respawn after emptied
    },

    -- ============================================================
    -- CELESTIAL SPAWN EVENT
    -- ============================================================
    CelestialSpawn = {
        name = "Celestial Spawn",
        duration = 300,
        description = "A celestial base has descended from the sky!",
        announcement = "CELESTIAL BASE SPAWNED! Find it!",
        npcBasesToSpawn = 1,
        brainrotPool = {
            "Tung Tung Tung Sahur",
            "Brr Brr Patapim",
        },
        baseColor = Color3.fromRGB(100, 200, 255), -- Celestial blue
        noRespawn = true,
        hasParticleEffects = true, -- special glow/particle effects
    },
}
