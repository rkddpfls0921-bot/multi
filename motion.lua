local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local rs = game:GetService("RunService")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

local env = (getgenv and getgenv()) or {}
if env.MC_Motion_Cleanup then pcall(env.MC_Motion_Cleanup) end

local parent = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}

local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_Motion"
gui.ResetOnSpawn = false
gui.Parent = parent

local function makeSlider(y, min, max, step, default, fmt, onChange)
    local track = Instance.new("Frame", gui)
    track.Size = UDim2.new(0, 110, 0, 40)
    track.Position = UDim2.new(1, -280, 0, y)
    track.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
    track.BorderSizePixel = 0
    track.Active = true

    local fill = Instance.new("Frame", track)
    fill.BackgroundColor3 = Color3.fromRGB(70, 130, 70)
    fill.BorderSizePixel = 0

    local label = Instance.new("TextLabel", track)
    label.Size = UDim2.new(1, 0, 1, 0)
    label.BackgroundTransparency = 1
    label.TextColor3 = Color3.fromRGB(255, 255, 255)
    label.Font = Enum.Font.SourceSansBold
    label.TextSize = 14

    local function set(v)
        v = min + math.floor((v - min) / step + 0.5) * step
        v = math.clamp(math.floor(v * 1000 + 0.5) / 1000, min, max)
        fill.Size = UDim2.new((v - min) / (max - min), 0, 1, 0)
        label.Text = string.format(fmt, v)
        onChange(v)
    end

    local function fromInput(input)
        local rel = math.clamp((input.Position.X - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
        set(min + rel * (max - min))
    end

    local dragInput
    table.insert(conns, track.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.Touch
            or input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragInput = input
            fromInput(input)
            local c
            c = input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragInput = nil
                    c:Disconnect()
                end
            end)
        end
    end))
    table.insert(conns, UIS.InputChanged:Connect(function(input)
        if not dragInput then return end
        if input == dragInput
            or (dragInput.UserInputType == Enum.UserInputType.MouseButton1
                and input.UserInputType == Enum.UserInputType.MouseMovement) then
            fromInput(input)
        end
    end))

    set(default)
end

-- 모션가속 버튼 + 슬라이더
local btn = Instance.new("TextButton", gui)
btn.Size = UDim2.new(0, 140, 0, 40)
btn.Position = UDim2.new(1, -160, 0, 20)
btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
btn.TextColor3 = Color3.fromRGB(255, 255, 255)
btn.Text = "모션가속 : OFF"
btn.Font = Enum.Font.SourceSansBold
btn.TextSize = 13

local MULT = 2
makeSlider(20, 0.1, 3, 0.1, MULT, "%.1f배", function(v) MULT = v end)

-- 모션고정 버튼 (슬라이더 왼쪽)
local holdBtn = Instance.new("TextButton", gui)
holdBtn.Size = UDim2.new(0, 70, 0, 40)
holdBtn.Position = UDim2.new(1, -360, 0, 20)
holdBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
holdBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
holdBtn.Text = "고정 : OFF"
holdBtn.Font = Enum.Font.SourceSansBold
holdBtn.TextSize = 12

local function getAnimator()
    local c = p.Character
    local h = c and c:FindFirstChildOfClass("Humanoid")
    return h and h:FindFirstChildOfClass("Animator")
end

---------------------------------------------------------------
-- 모션가속
---------------------------------------------------------------
local motionOn = false
local touched = setmetatable({}, {__mode = "k"}) -- track -> {orig, set}
local EPS = 0.001

local function restoreSpeed()
    for t, st in pairs(touched) do
        pcall(function() t:AdjustSpeed(st.orig) end)
    end
    table.clear(touched)
end

table.insert(conns, btn.Activated:Connect(function()
    motionOn = not motionOn
    btn.Text = motionOn and "모션가속 : ON" or "모션가속 : OFF"
    btn.BackgroundColor3 = motionOn and Color3.fromRGB(30, 100, 30) or Color3.fromRGB(45, 45, 45)
    if not motionOn then restoreSpeed() end
end))

table.insert(conns, rs.RenderStepped:Connect(function()
    if not motionOn then return end
    local anim = getAnimator()
    if not anim then return end
    for _, t in ipairs(anim:GetPlayingAnimationTracks()) do
        local cur = t.Speed
        if cur > 0 then
            local st = touched[t]
            if not st then
                st = {orig = cur, set = cur}
                touched[t] = st
            elseif math.abs(cur - st.set) > EPS then
                st.orig = cur
            end
            local v = st.orig * MULT
            if math.abs(cur - v) > EPS then t:AdjustSpeed(v) end
            st.set = v
        end
    end
end))

---------------------------------------------------------------
-- 모션고정: 켜는 순간 재생 중인 모션을 이동/점프 중에도 유지
---------------------------------------------------------------
local holdOn = false
local held = {}        -- {track, weight, prio, time, replayed}
local holdAnimator
local holdGen = 0       -- 고정을 켜고 끌 때마다 증가 (진행 중인 되살리기 무효화용)

local function setHoldUI(on)
    holdBtn.Text = on and "고정 : ON" or "고정 : OFF"
    holdBtn.BackgroundColor3 = on and Color3.fromRGB(30, 100, 30) or Color3.fromRGB(45, 45, 45)
end

local function stopHold()
    for _, h in ipairs(held) do
        pcall(function()
            h.track.Priority = h.prio
            if h.replayed then h.track:Stop(0.2) end -- 우리가 되살린 모션은 정리
        end)
    end
    table.clear(held)
    holdAnimator = nil
    holdOn = false
    holdGen += 1
    setHoldUI(false)
end

-- 걷기/가만히 서 있기 같은 기본 동작은 고정하지 않음
-- (같이 고정하면 춤과 같은 우선순위로 섞여서 춤이 뭉개짐)
local MOVE_FOLDERS = {
    idle = true, walk = true, run = true, jump = true, fall = true, climb = true,
    swim = true, swimidle = true, sit = true, toolnone = true, toolslash = true, toollunge = true,
}

local function movementAnimIds()
    local set = {}
    local c = p.Character
    local animate = c and c:FindFirstChild("Animate")
    if animate then
        for _, f in ipairs(animate:GetChildren()) do
            if MOVE_FOLDERS[string.lower(f.Name)] then
                for _, a in ipairs(f:GetDescendants()) do
                    if a:IsA("Animation") then set[a.AnimationId] = true end
                end
            end
        end
    end
    return set
end

local function startHold()
    local anim = getAnimator()
    if not anim then return false end
    table.clear(held)
    local skip = movementAnimIds()
    for _, t in ipairs(anim:GetPlayingAnimationTracks()) do
        local animObj = t.Animation
        local id = animObj and animObj.AnimationId or nil
        -- 기본 동작이거나 이미 꺼지는 중인 모션(무게 0으로 가는 중)은 제외
        if not (id and skip[id]) and t.WeightTarget > 0.01 then
            table.insert(held, {
                track = t,
                animId = id, -- 리스폰 후 새 캐릭터에 다시 재생할 때 사용
                weight = t.WeightTarget,
                prio = t.Priority,
                time = t.TimePosition,
                replayed = false,
            })
        end
    end
    holdAnimator = anim
    holdOn = true
    holdGen += 1
    setHoldUI(true)
    return true
end

table.insert(conns, holdBtn.Activated:Connect(function()
    if holdOn then stopHold() else startHold() end
end))

-- 죽고 리스폰해서 애니메이터가 새로 생겼을 때: 죽기 전 모션을 새 캐릭터에 다시 재생
-- 새 캐릭터가 완전히 준비될 때까지 기다렸다가 불러오고, 실패하면 1초 뒤 다시 시도
local rebinding = false

local function rebindHold(newAnim)
    if rebinding then return end
    rebinding = true
    local gen = holdGen
    local saved = held
    task.spawn(function()
        while holdOn and holdGen == gen and getAnimator() == newAnim do
            local c = p.Character
            local hum = c and c:FindFirstChildOfClass("Humanoid")
            -- 캐릭터가 workspace에 들어오고 살아 있어야 모션을 불러올 수 있음
            if c and c:IsDescendantOf(workspace) and hum and hum.Health > 0 then
                task.wait(0.3) -- 기본 Animate 스크립트가 먼저 자리 잡도록 잠깐 대기
                if not (holdOn and holdGen == gen and getAnimator() == newAnim) then break end
                local newHeld = {}
                for _, h in ipairs(saved) do
                    if h.animId and h.animId ~= "" then
                        -- 모션검색이 이미 같은 모션을 다시 틀었으면 그걸 사용 (두 번 겹쳐 재생 방지)
                        local existing
                        for _, pt in ipairs(newAnim:GetPlayingAnimationTracks()) do
                            if pt.Animation and pt.Animation.AnimationId == h.animId then existing = pt break end
                        end
                        local ok, nt = true, existing
                        if not existing then
                            ok, nt = pcall(function()
                                local a = Instance.new("Animation")
                                a.AnimationId = h.animId
                                return newAnim:LoadAnimation(a)
                            end)
                        end
                        if ok and nt then
                            pcall(function()
                                nt.Priority = Enum.AnimationPriority.Action4
                                nt.Looped = true
                                nt:Play(0, h.weight, 1)
                                nt.TimePosition = h.time
                            end)
                            table.insert(newHeld, {
                                track = nt,
                                animId = h.animId,
                                weight = h.weight,
                                prio = h.prio,
                                time = h.time,
                                replayed = true, -- 우리가 만든 모션이므로 끌 때 정리
                            })
                        end
                    end
                end
                if #newHeld > 0 or #saved == 0 then
                    held = newHeld
                    holdAnimator = newAnim
                    break
                end
            end
            task.wait(1)
        end
        rebinding = false
    end)
end

local function keepHold()
    if not holdOn then return end
    -- 리스폰으로 애니메이터가 바뀌면 죽기 전 모션을 새 캐릭터에 이어서 적용 (해제하지 않음)
    local curAnim = getAnimator()
    if curAnim ~= holdAnimator then
        if curAnim then rebindHold(curAnim) end
        return
    end
    for _, h in ipairs(held) do
        local t = h.track
        pcall(function()
            if t.Priority ~= Enum.AnimationPriority.Action4 then
                t.Priority = Enum.AnimationPriority.Action4 -- 걷기/점프 모션이 덮어쓰지 못하게
            end
            if not t.IsPlaying then
                t:Play(0)
                t.TimePosition = h.time
                h.replayed = true
            end
            if not t.Looped then t.Looped = true end
            if math.abs(t.WeightTarget - h.weight) > 0.01 then
                t:AdjustWeight(h.weight, 0)
            end
            h.time = t.TimePosition
        end)
    end
end

table.insert(conns, rs.Stepped:Connect(keepHold))
table.insert(conns, rs.RenderStepped:Connect(keepHold))

env.MC_Motion_Cleanup = function()
    motionOn = false
    restoreSpeed()
    if holdOn then stopHold() end
    for _, c in ipairs(conns) do c:Disconnect() end
    gui:Destroy()
end
