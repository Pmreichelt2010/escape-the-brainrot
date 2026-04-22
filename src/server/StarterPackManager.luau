--[[
	StarterPackManager Module
	Handles the starter pack system:
	- Free pack: one-time claim via "ClaimFreeStarter" remote
	- Paid packs: MarketplaceService Robux developer products

	Server-authoritative: the free-claim state is stored in persistent player data
	so a player can only claim it once per account.
]]

local StarterPackManager = {}

function StarterPackManager.init()
    -- The ClaimFreeStarter handler is wired in GameManager.luau at module
    -- load time to guarantee it's always connected. Robux starter-pack
    -- purchases are handled by ShopManager.setupProcessReceipt so that
    -- MarketplaceService.ProcessReceipt stays a single, non-chained callback.
    print("[StarterPackManager] Initialized (claim handler lives in GameManager).")
end

return StarterPackManager
