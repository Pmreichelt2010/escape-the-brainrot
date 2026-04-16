--[[
	BaseBuilder Module
	Creates player bases, NPC bases, and brainrot models in the workspace.

	Responsibilities:
	- Build player base models (platform, walls, name sign, slot markers)
	- Build NPC base models with NPC-specific styling
	- Create brainrot placeholder models (colored spheres with BillboardGui)
	- Place/remove brainrots in base slots
]]

local CollectionService = game:GetService("CollectionService")

local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
local BrainrotData = require(game.ReplicatedStorage.Shared.BrainrotData)
local RarityConfig = require(game.ReplicatedStorage.Shared.RarityConfig)
local Util = require(game.ReplicatedStorage.Shared.Util)

local BaseBuilder = {}

-- ============================================================
-- PRIVATE HELPERS
-- ============================================================

--- Create a BillboardGui label attached to a part
local function createBillboardLabel(parent: Instance, text: string, color: Color3, size: UDim2?, studOffset: Vector3?)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Label"
	billboard.Size = size or UDim2.new(4, 0, 1.5, 0)
	billboard.StudsOffset = studOffset or Vector3.new(0, 3, 0)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 60

	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = color
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Parent = billboard

	billboard.Parent = parent
	return billboard
end

--- Create slot marker parts inside a base
local function createSlotMarkers(baseModel: Model, numSlots: number, plateSize: number)
	local slotsFolder = Instance.new("Folder")
	slotsFolder.Name = "Slots"
	slotsFolder.Parent = baseModel

	local basePlate = baseModel:FindFirstChild("BasePlate")
	if not basePlate then return end

	local basePos = basePlate.Position
	local spacing = plateSize / (numSlots + 1)

	for i = 1, numSlots do
		local marker = Instance.new("Part")
		marker.Name = "Slot_" .. i
		marker.Size = Vector3.new(2, 0.2, 2)
		marker.Anchored = true
		marker.CanCollide = false
		marker.Transparency = 0.7
		marker.Color = Color3.fromRGB(100, 255, 100)
		marker.Material = Enum.Material.Neon

		-- Arrange slots in a row across the base
		local offsetX = (i - (numSlots + 1) / 2) * spacing
		marker.Position = basePos + Vector3.new(offsetX, 0.6, 0)
		marker.Parent = slotsFolder

		-- Small label showing slot number
		createBillboardLabel(marker, "Slot " .. i, Color3.fromRGB(200, 200, 200), UDim2.new(2, 0, 0.8, 0), Vector3.new(0, 1.5, 0))
	end
end

-- ============================================================
-- PUBLIC API
-- ============================================================

--- Create a brainrot model (colored sphere with name label)
function BaseBuilder.createBrainrotModel(brainrotName: string, position: Vector3): Model?
	local brainrotInfo = BrainrotData[brainrotName]
	if not brainrotInfo then return nil end

	local rarityInfo = RarityConfig[brainrotInfo.rarity]
	if not rarityInfo then return nil end

	local model = Instance.new("Model")
	model.Name = brainrotName

	-- Sphere body
	local sphere = Instance.new("Part")
	sphere.Name = "Body"
	sphere.Shape = Enum.PartType.Ball
	sphere.Size = Vector3.new(3, 3, 3)
	sphere.Anchored = true
	sphere.CanCollide = false
	sphere.Color = brainrotInfo.placeholderColor
	sphere.Material = Enum.Material.SmoothPlastic
	sphere.Position = position
	sphere.Parent = model

	model.PrimaryPart = sphere

	-- Tag for CollectionService (used by StealClient proximity detection)
	CollectionService:AddTag(model, "Brainrot")

	-- Name + rarity + income label
	local labelText = brainrotName .. "\n[" .. brainrotInfo.rarity .. "] " .. Util.formatMoney(brainrotInfo.incomePerSec) .. "/s"
	createBillboardLabel(sphere, labelText, rarityInfo.color, UDim2.new(5, 0, 2, 0), Vector3.new(0, 3, 0))

	-- Store brainrot info as attributes for server-side lookup
	sphere:SetAttribute("BrainrotName", brainrotName)
	sphere:SetAttribute("Rarity", brainrotInfo.rarity)
	sphere:SetAttribute("IncomePerSec", brainrotInfo.incomePerSec)
	sphere:SetAttribute("StealCostType", brainrotInfo.stealCostType)
	sphere:SetAttribute("StealCost", brainrotInfo.stealCost)

	return model
end

--- Place a brainrot model into a base slot
function BaseBuilder.placeBrainrotInBase(baseModel: Model, brainrotName: string, slotIndex: number): Model?
	local slotsFolder = baseModel:FindFirstChild("Slots")
	if not slotsFolder then return nil end

	local slotMarker = slotsFolder:FindFirstChild("Slot_" .. slotIndex)
	if not slotMarker then return nil end

	-- Remove existing brainrot in this slot if any
	for _, child in ipairs(slotMarker:GetChildren()) do
		if child:IsA("Model") and CollectionService:HasTag(child, "Brainrot") then
			child:Destroy()
		end
	end

	-- Create and position the brainrot
	local brainrotModel = BaseBuilder.createBrainrotModel(brainrotName, slotMarker.Position + Vector3.new(0, 2, 0))
	if brainrotModel then
		-- Store which base and slot this brainrot belongs to
		local body = brainrotModel.PrimaryPart
		if body then
			body:SetAttribute("BaseModel", baseModel.Name)
			body:SetAttribute("SlotIndex", slotIndex)
		end
		brainrotModel.Parent = slotMarker
	end

	-- Hide slot marker since it's occupied
	slotMarker.Transparency = 1
	local label = slotMarker:FindFirstChild("Label")
	if label then
		label.Enabled = false
	end

	return brainrotModel
end

--- Remove a brainrot from a base slot
function BaseBuilder.removeBrainrotFromBase(baseModel: Model, slotIndex: number)
	local slotsFolder = baseModel:FindFirstChild("Slots")
	if not slotsFolder then return end

	local slotMarker = slotsFolder:FindFirstChild("Slot_" .. slotIndex)
	if not slotMarker then return end

	-- Remove brainrot model
	for _, child in ipairs(slotMarker:GetChildren()) do
		if child:IsA("Model") and CollectionService:HasTag(child, "Brainrot") then
			child:Destroy()
		end
	end

	-- Show slot marker again
	slotMarker.Transparency = 0.7
	local label = slotMarker:FindFirstChild("Label")
	if label then
		label.Enabled = true
	end
end

--- Create a player base model at the given position
function BaseBuilder.createPlayerBase(player: Player, position: Vector3, rebirthLevel: number, spawnIndex: number): Model?
	local activeBases = game.Workspace:FindFirstChild("ActiveBases")
	if not activeBases then return nil end

	local plateSize = GameConfig.BASE_PLATE_SIZE
	local numSlots = GameConfig.BASE_STARTING_SLOTS + (rebirthLevel * GameConfig.BASE_SLOTS_PER_REBIRTH)

	local baseModel = Instance.new("Model")
	baseModel.Name = player.Name .. "_Base"

	-- Base platform
	local basePlate = Instance.new("Part")
	basePlate.Name = "BasePlate"
	basePlate.Size = Vector3.new(plateSize, 1, plateSize)
	basePlate.Anchored = true
	basePlate.Position = position
	basePlate.Color = Color3.fromRGB(80, 80, 80)
	basePlate.Material = Enum.Material.SmoothPlastic
	basePlate.Parent = baseModel

	baseModel.PrimaryPart = basePlate

	-- Low walls (4 sides)
	local wallHeight = 3
	local wallThickness = 0.5
	local wallColor = Color3.fromRGB(60, 60, 60)
	local wallPositions = {
		{pos = Vector3.new(0, wallHeight / 2 + 0.5, plateSize / 2), size = Vector3.new(plateSize, wallHeight, wallThickness)},
		{pos = Vector3.new(0, wallHeight / 2 + 0.5, -plateSize / 2), size = Vector3.new(plateSize, wallHeight, wallThickness)},
		{pos = Vector3.new(plateSize / 2, wallHeight / 2 + 0.5, 0), size = Vector3.new(wallThickness, wallHeight, plateSize)},
		{pos = Vector3.new(-plateSize / 2, wallHeight / 2 + 0.5, 0), size = Vector3.new(wallThickness, wallHeight, plateSize)},
	}

	for i, wallData in ipairs(wallPositions) do
		local wall = Instance.new("Part")
		wall.Name = "Wall_" .. i
		wall.Size = wallData.size
		wall.Anchored = true
		wall.Position = position + wallData.pos
		wall.Color = wallColor
		wall.Material = Enum.Material.SmoothPlastic
		wall.Transparency = 0.3
		wall.Parent = baseModel
	end

	-- Player name sign
	createBillboardLabel(basePlate, player.Name .. "'s Base", Color3.fromRGB(255, 255, 255), UDim2.new(6, 0, 1.5, 0), Vector3.new(0, 5, 0))

	-- BaseConfig folder with metadata values
	local config = Instance.new("Folder")
	config.Name = "BaseConfig"

	local ownerUserId = Instance.new("IntValue")
	ownerUserId.Name = "OwnerUserId"
	ownerUserId.Value = player.UserId
	ownerUserId.Parent = config

	local rebirthValue = Instance.new("IntValue")
	rebirthValue.Name = "RebirthLevel"
	rebirthValue.Value = rebirthLevel
	rebirthValue.Parent = config

	local isOnline = Instance.new("BoolValue")
	isOnline.Name = "IsOwnerOnline"
	isOnline.Value = true
	isOnline.Parent = config

	local spawnIdx = Instance.new("IntValue")
	spawnIdx.Name = "SpawnIndex"
	spawnIdx.Value = spawnIndex
	spawnIdx.Parent = config

	config.Parent = baseModel

	-- Create slot markers
	createSlotMarkers(baseModel, numSlots, plateSize)

	baseModel.Parent = activeBases
	return baseModel
end

--- Create an NPC base model
function BaseBuilder.createNPCBase(npcData, spawnPosition: Vector3, spawnIndex: number): Model?
	local npcBases = game.Workspace:FindFirstChild("NPCBases")
	if not npcBases then return nil end

	local plateSize = GameConfig.BASE_PLATE_SIZE
	local numSlots = #npcData.brainrots

	local baseModel = Instance.new("Model")
	baseModel.Name = "NPCBase_" .. npcData.displayName

	-- Base platform with NPC-specific color
	local basePlate = Instance.new("Part")
	basePlate.Name = "BasePlate"
	basePlate.Size = Vector3.new(plateSize, 1, plateSize)
	basePlate.Anchored = true
	basePlate.Position = spawnPosition
	basePlate.Color = npcData.color
	basePlate.Material = Enum.Material.SmoothPlastic
	basePlate.Parent = baseModel

	baseModel.PrimaryPart = basePlate

	-- Low walls with NPC color
	local wallHeight = 3
	local wallThickness = 0.5
	local wallPositions = {
		{pos = Vector3.new(0, wallHeight / 2 + 0.5, plateSize / 2), size = Vector3.new(plateSize, wallHeight, wallThickness)},
		{pos = Vector3.new(0, wallHeight / 2 + 0.5, -plateSize / 2), size = Vector3.new(plateSize, wallHeight, wallThickness)},
		{pos = Vector3.new(plateSize / 2, wallHeight / 2 + 0.5, 0), size = Vector3.new(wallThickness, wallHeight, plateSize)},
		{pos = Vector3.new(-plateSize / 2, wallHeight / 2 + 0.5, 0), size = Vector3.new(wallThickness, wallHeight, plateSize)},
	}

	for i, wallData in ipairs(wallPositions) do
		local wall = Instance.new("Part")
		wall.Name = "Wall_" .. i
		wall.Size = wallData.size
		wall.Anchored = true
		wall.Position = spawnPosition + wallData.pos
		wall.Color = npcData.color
		wall.Material = Enum.Material.SmoothPlastic
		wall.Transparency = 0.4
		wall.Parent = baseModel
	end

	-- NPC name sign
	createBillboardLabel(basePlate, npcData.displayName .. " [" .. npcData.tier .. "]", npcData.color, UDim2.new(6, 0, 1.5, 0), Vector3.new(0, 5, 0))

	-- NPC BaseConfig
	local config = Instance.new("Folder")
	config.Name = "BaseConfig"

	local isNPC = Instance.new("BoolValue")
	isNPC.Name = "IsNPC"
	isNPC.Value = true
	isNPC.Parent = config

	local npcId = Instance.new("StringValue")
	npcId.Name = "NPCId"
	npcId.Value = npcData.displayName
	npcId.Parent = config

	local tier = Instance.new("StringValue")
	tier.Name = "Tier"
	tier.Value = npcData.tier
	tier.Parent = config

	local spawnIdx = Instance.new("IntValue")
	spawnIdx.Name = "SpawnIndex"
	spawnIdx.Value = spawnIndex
	spawnIdx.Parent = config

	local isOnline = Instance.new("BoolValue")
	isOnline.Name = "IsOwnerOnline"
	isOnline.Value = true -- NPC bases are always "online" (stealable)
	isOnline.Parent = config

	config.Parent = baseModel

	-- Create slot markers
	createSlotMarkers(baseModel, numSlots, plateSize)

	-- Place all brainrots from NPC loadout
	for slotIndex, brainrotName in ipairs(npcData.brainrots) do
		BaseBuilder.placeBrainrotInBase(baseModel, brainrotName, slotIndex)
	end

	-- Tag for CollectionService
	CollectionService:AddTag(baseModel, "NPCBase")

	baseModel.Parent = npcBases
	return baseModel
end

--- Add more slots to an existing base (used after rebirth)
function BaseBuilder.expandBase(baseModel: Model, newTotalSlots: number)
	local slotsFolder = baseModel:FindFirstChild("Slots")
	if not slotsFolder then return end

	local basePlate = baseModel:FindFirstChild("BasePlate")
	if not basePlate then return end

	local plateSize = basePlate.Size.X
	local basePos = basePlate.Position

	-- Count existing slots
	local existingSlots = 0
	for _, child in ipairs(slotsFolder:GetChildren()) do
		if child.Name:match("^Slot_%d+$") then
			existingSlots = existingSlots + 1
		end
	end

	if newTotalSlots <= existingSlots then return end

	-- Reposition all slot markers for even spacing
	local spacing = plateSize / (newTotalSlots + 1)

	for i = 1, newTotalSlots do
		local marker = slotsFolder:FindFirstChild("Slot_" .. i)
		if not marker then
			-- Create new slot marker
			marker = Instance.new("Part")
			marker.Name = "Slot_" .. i
			marker.Size = Vector3.new(2, 0.2, 2)
			marker.Anchored = true
			marker.CanCollide = false
			marker.Transparency = 0.7
			marker.Color = Color3.fromRGB(100, 255, 100)
			marker.Material = Enum.Material.Neon
			marker.Parent = slotsFolder

			createBillboardLabel(marker, "Slot " .. i, Color3.fromRGB(200, 200, 200), UDim2.new(2, 0, 0.8, 0), Vector3.new(0, 1.5, 0))
		end

		local offsetX = (i - (newTotalSlots + 1) / 2) * spacing
		marker.Position = basePos + Vector3.new(offsetX, 0.6, 0)

		-- Reposition any brainrot model in this slot
		for _, child in ipairs(marker:GetChildren()) do
			if child:IsA("Model") and CollectionService:HasTag(child, "Brainrot") then
				local body = child.PrimaryPart
				if body then
					body.Position = marker.Position + Vector3.new(0, 2, 0)
				end
			end
		end
	end
end

print("[BaseBuilder] Loaded.")

return BaseBuilder
