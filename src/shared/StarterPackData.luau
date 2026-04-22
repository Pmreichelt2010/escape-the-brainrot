--[[
	StarterPackData Module
	Defines the starter packs shown to new players.
	First entry is the free pack; others are Robux developer products.
]]

return {
    {
        id = "free",
        name = "Welcome Pack",
        description = "Free starter bonus for new players",
        reward = 500,
        cost = 0,
        currency = "Free",
        buttonText = "Claim!",
        color = Color3.fromRGB(80, 200, 80), -- green
        order = 1,
    },
    {
        id = "small",
        name = "Small Pack",
        description = "Kickstart your progress",
        reward = 10000,
        cost = 100,
        currency = "Robux",
        devProductKey = "STARTER_PACK_SMALL",
        color = Color3.fromRGB(80, 150, 255), -- blue
        order = 2,
    },
    {
        id = "medium",
        name = "Medium Pack",
        description = "Serious boost for ambitious players",
        reward = 100000,
        cost = 500,
        currency = "Robux",
        devProductKey = "STARTER_PACK_MEDIUM",
        color = Color3.fromRGB(180, 120, 255), -- purple
        order = 3,
    },
    {
        id = "large",
        name = "Mega Pack",
        description = "Skip the grind entirely",
        reward = 1000000,
        cost = 200,
        currency = "Robux",
        devProductKey = "STARTER_PACK_LARGE",
        color = Color3.fromRGB(255, 180, 60), -- gold
        order = 4,
    },
}
