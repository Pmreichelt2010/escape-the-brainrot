--!strict
--[[
	DoubleJumpClient
	Allows a single mid-air jump that adds vertical velocity and plays an
	optional roll animation. Resets on landing. No-ops while the humanoid
	has JumpPower = 0 (e.g. carpet fly equipped), so fly-gears aren't
	fought by a second jump.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local localPlayer = Players.LocalPlayer

local DoubleJumpClient = {}

local BOOST_Y_VELOCITY = 55
local ROLL_FADE_IN = 0.1

local humanoid: Humanoid? = nil
local hrp: BasePart? = nil
local rollTrack: AnimationTrack? = nil
local inFreefall = false
local hasUsedDoubleJump = false

local function loadRollTrack(hum: Humanoid): AnimationTrack?
    local folder = ReplicatedStorage:FindFirstChild("Animations")
    if not folder then
        return nil
    end
    local anim = folder:FindFirstChild("DoubleJumpRoll")
    if not anim or not anim:IsA("Animation") or anim.AnimationId == "" then
        return nil
    end
    local animator = hum:FindFirstChildOfClass("Animator") or hum
    return animator:LoadAnimation(anim)
end

local function canDoubleJump(): boolean
    if not humanoid or humanoid.Health <= 0 then
        return false
    end
    if hasUsedDoubleJump then
        return false
    end
    if humanoid.JumpPower <= 0 then
        return false
    end
    return inFreefall
end

local function performDoubleJump()
    if not hrp or not humanoid then
        return
    end
    hasUsedDoubleJump = true
    local v = hrp.AssemblyLinearVelocity
    hrp.AssemblyLinearVelocity = Vector3.new(v.X, BOOST_Y_VELOCITY, v.Z)
    if rollTrack then
        rollTrack:Play(ROLL_FADE_IN)
    end
end

local function onStateChanged(_: Enum.HumanoidStateType, new: Enum.HumanoidStateType)
    if new == Enum.HumanoidStateType.Freefall then
        inFreefall = true
    elseif
        new == Enum.HumanoidStateType.Landed
        or new == Enum.HumanoidStateType.Running
        or new == Enum.HumanoidStateType.RunningNoPhysics
    then
        inFreefall = false
        hasUsedDoubleJump = false
        if rollTrack and rollTrack.IsPlaying then
            rollTrack:Stop(0.1)
        end
    end
end

local function onCharacterAdded(char: Model)
    local hum = char:WaitForChild("Humanoid", 5) :: Humanoid
    local root = char:WaitForChild("HumanoidRootPart", 5) :: BasePart
    humanoid = hum
    hrp = root
    inFreefall = false
    hasUsedDoubleJump = false
    rollTrack = nil
    if hum then
        rollTrack = loadRollTrack(hum)
        hum.StateChanged:Connect(onStateChanged)
    end
end

function DoubleJumpClient.init()
    UserInputService.JumpRequest:Connect(function()
        if canDoubleJump() then
            performDoubleJump()
        end
    end)
    localPlayer.CharacterAdded:Connect(onCharacterAdded)
    if localPlayer.Character then
        task.spawn(onCharacterAdded, localPlayer.Character)
    end
end

return DoubleJumpClient
