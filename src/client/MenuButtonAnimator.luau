--!strict
--[[
	MenuButtonAnimator
	Re-usable hover / press / idle / appear animator for the 8 hand-authored
	MenuButton_* instances in StarterGui.MainMenuGui.MainMenu. Each button
	gets a UIScale child (added if missing) and a personality-specific idle
	oscillation. Appear tweens stagger based on appearIndex so the bar of
	buttons pops in one after the other when the GUI first loads.

	Public API: MenuButtonAnimator.attach(btn, personality, appearIndex)
		btn           GuiButton  the hand-authored MenuButton_ TextButton
		personality   string?    one of the IDLE keys below, default "pop"
		appearIndex   number?    0-based index for staggered intro

	All 8 buttons share a single Heartbeat connection that drives idle +
	lerp transitions — O(8) work per frame, no per-button Heartbeat.
]]

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local MenuButtonAnimator = {}

-- Tuning ---------------------------------------------------------------------

local HOVER_SCALE = 1.08
local PRESS_SCALE = 0.92
local APPEAR_STAGGER = 0.05
local APPEAR_TIME = 0.40
local LERP_SPEED = 16 -- higher = snappier return-to-target

local HOVER_STROKE_THICKNESS = 2
local HOVER_STROKE_TRANSPARENCY = 0
local IDLE_STROKE_THICKNESS = 1
local IDLE_STROKE_TRANSPARENCY = 0.3

-- Idle personalities ---------------------------------------------------------
-- Each function takes t (seconds, monotonic) and returns
-- (scaleOffset, rotationDegrees). Kept tiny so the UI feels "alive"
-- without being distracting.

type IdleFn = (t: number) -> (number, number)

local IDLE: { [string]: IdleFn } = {
    -- Shop: subtle shimmer-like breath
    shine = function(t)
        return math.sin(t * 2.6) * 0.012, 0
    end,
    -- Index: clean small pop rhythm
    pop = function(t)
        return math.sin(t * 3.7) * 0.014, 0
    end,
    -- Gears: soft bounce (abs sine never goes negative → feels like a little
    -- hop)
    bounce = function(t)
        return math.abs(math.sin(t * 2.2)) * 0.016, 0
    end,
    -- Playtime: steady pulse
    pulse = function(t)
        return math.sin(t * 3.9) * 0.020, 0
    end,
    -- Rebirth: slow rotational drift
    rotate = function(t)
        return 0, math.sin(t * 1.8) * 2.2
    end,
    -- Trade: tiny directional tilt
    slide = function(t)
        return 0, math.sin(t * 1.4) * 1.1
    end,
    -- VIP: elegant slow breath
    glow = function(t)
        return math.sin(t * 2.0) * 0.010, 0
    end,
    -- Invite: friendly tilt + slight scale, out-of-phase
    friendly = function(t)
        return math.sin(t * 2.3 + math.pi / 2) * 0.013, math.sin(t * 2.3) * 1.4
    end,
}

-- Per-button state ------------------------------------------------------------

type ButtonInfo = {
    btn: GuiButton,
    uiScale: UIScale,
    stroke: UIStroke?,
    fn: IdleFn,
    currentScale: number,
    targetScale: number,
    isHovered: boolean,
    appearing: boolean,
}

local infos: { ButtonInfo } = {}
local started = false

local function ensureScale(btn: GuiButton): UIScale
    local existing = btn:FindFirstChildOfClass("UIScale")
    if existing then
        return existing
    end
    local n = Instance.new("UIScale")
    n.Parent = btn
    return n
end

local function startLoop()
    if started then
        return
    end
    started = true
    local t = 0
    RunService.Heartbeat:Connect(function(dt)
        t = t + dt
        local lerpAmount = math.min(1, dt * LERP_SPEED)
        for _, info in ipairs(infos) do
            if not info.btn.Parent or info.appearing then
                continue
            end
            info.currentScale = info.currentScale + (info.targetScale - info.currentScale) * lerpAmount
            local sOff, rOff = info.fn(t)
            info.uiScale.Scale = math.max(0, info.currentScale + sOff)
            info.btn.Rotation = rOff
        end
    end)
end

-- Public ----------------------------------------------------------------------

function MenuButtonAnimator.attach(btn: GuiButton, personality: string?, appearIndex: number?)
    local uiScale = ensureScale(btn)
    uiScale.Scale = 0.001 -- collapsed until appear tween runs

    local info: ButtonInfo = {
        btn = btn,
        uiScale = uiScale,
        stroke = btn:FindFirstChildOfClass("UIStroke"),
        fn = IDLE[personality or "pop"] or IDLE.pop,
        currentScale = 1,
        targetScale = 1,
        isHovered = false,
        appearing = true,
    }
    table.insert(infos, info)

    -- Appear: staggered scale-in with Back overshoot
    task.delay(APPEAR_STAGGER * (appearIndex or 0), function()
        if not btn.Parent then
            return
        end
        local tween = TweenService:Create(
            uiScale,
            TweenInfo.new(APPEAR_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
            { Scale = 1 }
        )
        tween:Play()
        tween.Completed:Connect(function()
            info.appearing = false
        end)
    end)

    -- Hover (desktop only — touch devices skip this silently)
    btn.MouseEnter:Connect(function()
        info.isHovered = true
        info.targetScale = HOVER_SCALE
        if info.stroke then
            TweenService:Create(info.stroke, TweenInfo.new(0.15), {
                Thickness = HOVER_STROKE_THICKNESS,
                Transparency = HOVER_STROKE_TRANSPARENCY,
            }):Play()
        end
    end)
    btn.MouseLeave:Connect(function()
        info.isHovered = false
        info.targetScale = 1
        if info.stroke then
            TweenService:Create(info.stroke, TweenInfo.new(0.18), {
                Thickness = IDLE_STROKE_THICKNESS,
                Transparency = IDLE_STROKE_TRANSPARENCY,
            }):Play()
        end
    end)

    -- Press feedback (fires on both desktop mouse and mobile touch)
    btn.MouseButton1Down:Connect(function()
        info.targetScale = PRESS_SCALE
    end)
    btn.MouseButton1Up:Connect(function()
        info.targetScale = info.isHovered and HOVER_SCALE or 1
    end)

    startLoop()
end

return MenuButtonAnimator
