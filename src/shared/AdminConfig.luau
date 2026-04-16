--[[
	AdminConfig Module
	Lists admin user IDs who can access the Admin Panel and use chat commands.
	Replace placeholder IDs with real Roblox User IDs before release.
]]

return {
	-- Map of UserId -> true for O(1) lookup
	adminUserIds = {
		[123456789] = true,   -- Replace with Patrick's real UserId
		[987654321] = true,   -- Replace with friend's real UserId
	},
}
