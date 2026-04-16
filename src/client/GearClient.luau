--[[
	GearClient Module
	Client-side gear effects: Speed Coil, Grappling Gun, Double Collector display.

	Responsibilities:
	- Speed Coil: modify WalkSpeed when equipped
	- Grappling Gun: raycast + BodyVelocity pull mechanic
	- Track equipped/unequipped state
	- Double Collector is passive (server-side), just shows HUD icon
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local ShopData = require(game.ReplicatedStorage.Shared.ShopData)

local Remotes = game.ReplicatedStorage.Remotes
local localPlayer = Players.LocalPlayer

local GearClient = {}

-- ============================================================
-- STATE
-- ============================================================

local equippedGear = nil  -- currently equipped gear ID
local ownedGears = {}     -- { [gearId] = true }
local DEFAULT_WALK_SPEED = 16

-- ============================================================
-- GEAR EFFECTS
-- ============================================================

local function applySpeedCoil()
	local character = localPlayer.Character
	if not character then return end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = DEFAULT_WALK_SPEED * 1.5 -- 24
	end
end

local function removeSpeedCoil()
	local character = localPlayer.Character
	if not character then return end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = DEFAULT_WALK_SPEED
	end
end

local function fireGrapplingGun()
	local character = localPlayer.Character
	if not character then return end
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if not hrp then return end

	-- Raycast forward from camera look direction
	local camera = game.Workspace.CurrentCamera
	if not camera then return end

	local rayOrigin = hrp.Position
	local rayDirection = camera.CFrame.LookVector * 100 -- 100 stud range

	local raycastParams = RaycastParams.new()
	raycastParams.FilterDescendantsInstances = { character }
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude

	local result = game.Workspace:Raycast(rayOrigin, rayDirection, raycastParams)
	if not result then return end

	-- Apply body velocity toward hit point
	local direction = (result.Position - hrp.Position).Unit
	local bodyVelocity = Instance.new("BodyVelocity")
	bodyVelocity.Velocity = direction * 80
	bodyVelocity.MaxForce = Vector3.new(50000, 50000, 50000)
	bodyVelocity.Parent = hrp

	-- Remove after 0.5 seconds
	task.delay(0.5, function()
		if bodyVelocity.Parent then
			bodyVelocity:Destroy()
		end
	end)
end

-- ============================================================
-- PUBLIC API
-- ============================================================

function GearClient.equip(gearId: string)
	if not ownedGears[gearId] then return end

	-- Unequip current
	if equippedGear then
		GearClient.unequip()
	end

	equippedGear = gearId

	if gearId == "speed_coil" then
		applySpeedCoil()
	end

	Remotes.EquipGear:FireServer(gearId)
end

function GearClient.unequip()
	if not equippedGear then return end

	if equippedGear == "speed_coil" then
		removeSpeedCoil()
	end

	equippedGear = nil
end

function GearClient.getEquipped(): string?
	return equippedGear
end

function GearClient.isOwned(gearId: string): boolean
	return ownedGears[gearId] == true
end

function GearClient.setOwnedGears(gears: { [string]: boolean })
	ownedGears = gears or {}
end

-- ============================================================
-- INITIALIZATION
-- ============================================================

function GearClient.init()
	-- Fetch initial gear ownership from server
	task.spawn(function()
		local data = Remotes.GetPlayerData:InvokeServer()
		if data and data.ownedGears then
			ownedGears = data.ownedGears
		end
	end)

	-- Re-apply speed coil on respawn
	localPlayer.CharacterAdded:Connect(function()
		task.wait(0.5) -- wait for humanoid
		if equippedGear == "speed_coil" then
			applySpeedCoil()
		end
	end)

	-- Grappling gun: activate on key press (E) or right-click
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then return end

		if equippedGear == "grappling_gun" then
			if input.KeyCode == Enum.KeyCode.E or input.UserInputType == Enum.UserInputType.MouseButton2 then
				fireGrapplingGun()
			end
		end
	end)

	print("[GearClient] Initialized.")
end

return GearClient
