local Players = game:GetService("Players")
local rs = game:GetService("RunService")
local lighting = game:GetService("Lighting")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

local env = (getgenv and getgenv()) or {}
if env.MC_Bright_Cleanup then pcall(env.MC_Bright_Cleanup) end

local parent = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}

local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_Bright"
gui.ResetOnSpawn = false
gui.Parent = parent

local btn = Instance.new("TextButton", gui)
btn.Size = UDim2.new(0, 140, 0, 40)
btn.Position = UDim2.new(1, -160, 0, 220)
btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
btn.TextColor3 = Color3.fromRGB(255, 255, 255)
btn.Text = "필터제거 : OFF"
btn.Font = Enum.Font.SourceSansBold
btn.TextSize = 13

local HIDE_OVERLAYS = true -- 화면 전체를 덮는 UI 필터 숨기기
local NO_SHAKE = true      -- 지진 같은 카메라 흔들림 없애기

local black = Color3.fromRGB(0, 0, 0)
local filterOn = false
local savedLight = nil
local savedAtmo = setmetatable({}, {__mode = "k"})
local savedFx = setmetatable({}, {__mode = "k"})
local savedGui = setmetatable({}, {__mode = "k"})
local fxConns = {}

-- 후처리 효과(블러, 블룸, 색보정, 심도, 햇살) 끄기
-- (이 효과들은 Lighting이나 카메라 안에 있을 때만 화면에 보이므로 그 두 곳만 확인)
local function killFx(o)
    if o:IsA("PostEffect") and o.Enabled then
        savedFx[o] = true
        o.Enabled = false
    end
end

local function scanFx()
    for _, o in ipairs(lighting:GetDescendants()) do killFx(o) end
    local cam = workspace.CurrentCamera
    if cam then
        for _, o in ipairs(cam:GetDescendants()) do killFx(o) end
    end
end

local function restoreFx()
    for o in pairs(savedFx) do
        if o.Parent then pcall(function() o.Enabled = true end) end
    end
    table.clear(savedFx)
end

-- 색 틱 + 안개 제거 (매 프레임)
local function applyLighting()
    pcall(function()
        if lighting.ColorShift_Top ~= black then lighting.ColorShift_Top = black end
        if lighting.ColorShift_Bottom ~= black then lighting.ColorShift_Bottom = black end
        if lighting.FogEnd < 99999 then
            lighting.FogStart = 99999
            lighting.FogEnd = 100000
        end
    end)
    for _, o in ipairs(lighting:GetChildren()) do
        if o:IsA("Atmosphere") then
            if not savedAtmo[o] then
                savedAtmo[o] = {Density = o.Density, Haze = o.Haze}
            end
            pcall(function()
                o.Density = 0
                o.Haze = 0
            end)
        end
    end
end

-- 화면 전체를 덮는 UI 오버레이 숨기기
local function isOverlay(o)
    if not o.Visible then return false end
    if o:IsA("Frame") then
        if o.BackgroundTransparency > 0.98 then return false end
    elseif o:IsA("ImageLabel") then
        if o.ImageTransparency > 0.98 then return false end
    else
        return false
    end
    local s = o.Size
    return s.X.Scale >= 0.95 and s.Y.Scale >= 0.95
end

local function scanOverlays()
    if not HIDE_OVERLAYS then return end
    local pg = p:FindFirstChild("PlayerGui")
    if not pg then return end
    for _, g in ipairs(pg:GetChildren()) do
        if g:IsA("ScreenGui") and g ~= gui then
            for _, o in ipairs(g:GetChildren()) do
                if (o:IsA("Frame") or o:IsA("ImageLabel")) and isOverlay(o) then
                    savedGui[o] = true
                    o.Visible = false
                end
            end
        end
    end
end

local function restoreOverlays()
    for o in pairs(savedGui) do
        if o.Parent then pcall(function() o.Visible = true end) end
    end
    table.clear(savedGui)
end

-- 카메라 흔들림 제거
-- 흔들림 효과는 보통 카메라 방향만 살짝살짝 비틀고, 카메라가 바라보는 중심점(Focus)은 그대로 둠
-- → 매 프레임 마지막에 카메라가 다시 중심점을 똑바로 보게 돌려 놓으면 흔들림이 사라짐
local SHAKE_BIND = "MC_NoShake"

local function fixShake()
    if not filterOn or not NO_SHAKE then return end
    local cam = workspace.CurrentCamera
    if not cam then return end
    -- 게임이 직접 움직이는 카메라(컷신 등)는 건드리지 않음
    local ct = cam.CameraType
    if ct ~= Enum.CameraType.Custom and ct ~= Enum.CameraType.Follow then return end
    pcall(function()
        -- 캐릭터 카메라 위치를 흔드는 방식(CameraOffset)도 막음
        local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
        if hum and hum.CameraOffset ~= Vector3.zero then hum.CameraOffset = Vector3.zero end

        local cf = cam.CFrame
        local focus = cam.Focus.Position
        if (focus - cf.Position).Magnitude >= 1 then
            cam.CFrame = CFrame.lookAt(cf.Position, focus)
        else
            -- 1인칭(중심점과 너무 가까움): 옆으로 기울어진 것만 바로잡음
            local look = cf.LookVector
            if math.abs(look.Y) < 0.99 then
                cam.CFrame = CFrame.lookAt(cf.Position, cf.Position + look)
            end
        end
    end)
end

local function bindShake()
    pcall(function() rs:UnbindFromRenderStep(SHAKE_BIND) end)
    -- 게임의 흔들림 코드보다 늦게 실행되도록 가장 마지막 순서로 등록
    rs:BindToRenderStep(SHAKE_BIND, Enum.RenderPriority.Last.Value + 100, fixShake)
end

local function unbindShake()
    pcall(function() rs:UnbindFromRenderStep(SHAKE_BIND) end)
end

local function restore()
    unbindShake()
    for _, c in ipairs(fxConns) do c:Disconnect() end
    table.clear(fxConns)
    if savedLight then
        pcall(function()
            lighting.ColorShift_Top = savedLight.top
            lighting.ColorShift_Bottom = savedLight.bottom
            lighting.FogStart = savedLight.fogStart
            lighting.FogEnd = savedLight.fogEnd
        end)
        savedLight = nil
    end
    for o, v in pairs(savedAtmo) do
        if o.Parent then
            pcall(function()
                o.Density = v.Density
                o.Haze = v.Haze
            end)
        end
    end
    table.clear(savedAtmo)
    restoreFx()
    restoreOverlays()
end

table.insert(conns, btn.Activated:Connect(function()
    filterOn = not filterOn
    btn.Text = filterOn and "필터제거 : ON" or "필터제거 : OFF"
    btn.BackgroundColor3 = filterOn and Color3.fromRGB(30, 100, 30) or Color3.fromRGB(45, 45, 45)
    if filterOn then
        savedLight = {
            top = lighting.ColorShift_Top,
            bottom = lighting.ColorShift_Bottom,
            fogStart = lighting.FogStart,
            fogEnd = lighting.FogEnd,
        }
        applyLighting()
        bindShake()
        scanFx()
        scanOverlays()
        -- 새로 생기는 효과도 즉시 끄기
        table.insert(fxConns, lighting.DescendantAdded:Connect(killFx))
    else
        restore()
    end
end))

-- 조명 값은 매 프레임, 효과/오버레이는 0.5초마다 재확인
local acc = 0
table.insert(conns, rs.RenderStepped:Connect(function(dt)
    if not filterOn then return end
    applyLighting()
    fixShake()
    acc += dt
    if acc >= 0.5 then
        acc = 0
        scanFx()
        scanOverlays()
    end
end))

env.MC_Bright_Cleanup = function()
    if filterOn then
        filterOn = false
        restore()
    end
    for _, c in ipairs(conns) do c:Disconnect() end
    gui:Destroy()
end
