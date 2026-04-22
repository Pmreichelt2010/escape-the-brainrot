--[[
	AdminConfig Module
	Canonical list of admin UserIds and their display names.

	Security: this file is in ReplicatedStorage so clients CAN read it. That's
	only used to decide whether to build the admin panel UI. All real
	authorization must happen server-side via adminUserIds[player.UserId].
]]

local ADMINS = {
    { userId = 2572276248, displayName = "Patrick" },
    { userId = 10066710408, displayName = "Miko" },
    { userId = 7407727058, displayName = "Piete" },
    { userId = 10758625128, displayName = "Pat" },
}

-- Build O(1) lookup tables for both directions.
local adminUserIds: { [number]: boolean } = {}
local adminDisplayNames: { [number]: string } = {}
for _, admin in ipairs(ADMINS) do
    adminUserIds[admin.userId] = true
    adminDisplayNames[admin.userId] = admin.displayName
end

return {
    adminUserIds = adminUserIds,
    adminDisplayNames = adminDisplayNames,
    adminList = ADMINS, -- preserved order for /listadmins
}
