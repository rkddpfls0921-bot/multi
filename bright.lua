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
--  1순위: 로블록스 기본 카메라가 위치를 계산한 "바로 그 순간"의 카메라를 기억해 두었다가,
--         프레임 마지막에 그대로 되돌림 → 그 뒤에 게임이 넣은 흔들림(방향+위치)이 모두 사라짐
--  2순위(게임이 자기만의 카메라를 써서 1순위가 안 될 때):
--         게임 카메라 대신 흔들림 없는 카메라를 직접 계산해서 씀 (드래그로 돌리기, 휠/두 손가락으로 줌)
local SHAKE_BIND = "MC_NoShake"
local FRAME_BIND = "MC_NoShakeFrame"

local frameNo = 0
local cleanCF, cleanFrame = nil, -1
local camModule, origUpdateRaw, hooked = nil, nil, false
local own = { ready = false, yaw = 0, pitch = 0, zoom = 12, goal = 12, vel = 0, t = 0 } -- 자체 카메라 상태 (2순위용)

local function hookCamera()
    if hooked then return true end
    local ok, err = pcall(function()
        local ps = p:FindFirstChildOfClass("PlayerScripts")
        local pm = ps and ps:FindFirstChild("PlayerModule")
        local mod = pm and require(pm)
        local cams = mod and mod.GetCameras and mod:GetCameras()
        if type(cams) ~= "table" or type(cams.Update) ~= "function" then error("기본 카메라 없음") end
        local original = cams.Update
        origUpdateRaw = rawget(cams, "Update") -- 보통 nil (원래는 공용 함수를 씀)
        rawset(cams, "Update", function(self, ...)
            local r = table.pack(original(self, ...))
            local cam = workspace.CurrentCamera
            if cam then cleanCF, cleanFrame = cam.CFrame, frameNo end
            return table.unpack(r, 1, r.n)
        end)
        camModule = cams
    end)
    hooked = ok
    if not ok then warn("[Bright] 기본 카메라를 못 써서 자체 카메라로 흔들림을 없애요 (이유: " .. tostring(err) .. ")") end
    return ok
end

local function unhookCamera()
    if camModule then
        pcall(function() rawset(camModule, "Update", origUpdateRaw) end)
    end
    camModule, origUpdateRaw, hooked = nil, nil, false
    cleanCF = nil
    own.ready = false
end

---------------------------------------------------------------
-- 자체 카메라 (2순위): 게임 카메라가 무엇을 하든 매 프레임 마지막에 이 카메라로 덮어씀
---------------------------------------------------------------
local CamUIS = game:GetService("UserInputService")
local MOUSE_SENS = Vector2.new(0.002 * math.pi, 0.0015 * math.pi)    -- 로블록스 기본 카메라와 같은 감도
local TOUCH_SENS = Vector2.new(0.00945 * math.pi, 0.003375 * math.pi)
local PITCH_LIMIT = math.rad(80)
-- 줌 속도 (로블록스 기본 카메라와 같은 값)
local ZOOM_WHEEL = 1        -- 휠 한 칸
local ZOOM_PINCH = 0.04     -- 두 손가락 벌리기/모으기 1픽셀
local ZOOM_KEYS = 0.1       -- I/O 키 (프레임마다)
local ZOOM_CURVE = 0.5      -- 멀리 있을수록 더 빨리 줌
local ZOOM_SMOOTH = 4.5     -- 줌이 따라가는 빠르기(초당 진동수, 로블록스 기본과 같음). 클수록 빠르고 덜 부드러움

local mouseRot, touchRot, zoomAcc = Vector2.zero, Vector2.zero, 0
local rmbDown = false
local camTouches = {}   -- 화면(버튼/조이스틱 말고)을 누른 터치들
local pinchDist = nil

local sensCache, sensAt = 1, -math.huge
local function mouseSens()
    local now = os.clock()
    if now - sensAt > 1 then -- 설정 값은 1초에 한 번만 읽음
        sensAt = now
        local ok, v = pcall(function()
            return UserSettings():GetService("UserGameSettings").MouseSensitivity
        end)
        sensCache = (ok and v) or 1
    end
    return sensCache
end

-- 이동 조이스틱/점프 버튼을 누른 터치인지 (그 터치는 카메라를 돌리지 않음)
local CamGui = game:GetService("GuiService")
local STICK_NAMES = { DynamicThumbstickFrame = true, ThumbstickFrame = true, JumpButton = true }

local function inRect(q, a, sz)
    return q.X >= a.X and q.X <= a.X + sz.X and q.Y >= a.Y and q.Y <= a.Y + sz.Y
end

local function onMoveControls(pos)
    pos = Vector2.new(pos.X, pos.Y)
    local pg = p:FindFirstChildOfClass("PlayerGui")
    local tg = pg and pg:FindFirstChild("TouchGui")
    if not tg then
        -- 기본 조이스틱이 없는 게임: 화면 왼쪽 아래(조이스틱 자리)는 카메라로 안 씀
        local cam = workspace.CurrentCamera
        local vs = cam and cam.ViewportSize or Vector2.new(1000, 600)
        return pos.X < vs.X * 0.4 and pos.Y > vs.Y * 0.4
    end
    local inset = CamGui:GetGuiInset()
    for _, d in ipairs(tg:GetDescendants()) do
        if STICK_NAMES[d.Name] and d:IsA("GuiObject") and d.Visible then
            local a, sz = d.AbsolutePosition, d.AbsoluteSize
            -- 화면 위쪽 여백(상단바) 기준이 달라도 맞도록 세 가지로 확인
            if inRect(pos, a, sz) or inRect(pos - inset, a, sz) or inRect(pos + inset, a, sz) then
                return true
            end
        end
    end
    return false
end

local function touchList()
    local t = {}
    for i in pairs(camTouches) do table.insert(t, i) end
    return t
end

table.insert(conns, CamUIS.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        rmbDown = true
    elseif input.UserInputType == Enum.UserInputType.Touch then
        if onMoveControls(input.Position) then return end
        camTouches[input] = true
        pinchDist = nil
    end
end))

table.insert(conns, CamUIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        rmbDown = false
    elseif input.UserInputType == Enum.UserInputType.Touch then
        camTouches[input] = nil
        pinchDist = nil
    end
end))

table.insert(conns, CamUIS.InputChanged:Connect(function(input, gpe)
    local t = input.UserInputType
    if t == Enum.UserInputType.MouseMovement then
        if rmbDown or CamUIS.MouseBehavior ~= Enum.MouseBehavior.Default then
            mouseRot += Vector2.new(input.Delta.X, input.Delta.Y)
        end
    elseif t == Enum.UserInputType.MouseWheel then
        if not gpe then zoomAcc -= input.Position.Z * ZOOM_WHEEL end
    elseif t == Enum.UserInputType.Touch and camTouches[input] then
        local list = touchList()
        if #list == 1 then
            touchRot += Vector2.new(input.Delta.X, input.Delta.Y)
        elseif #list >= 2 then
            local d = (list[1].Position - list[2].Position).Magnitude
            if pinchDist then zoomAcc -= (d - pinchDist) * ZOOM_PINCH end
            pinchDist = d
        end
    end
end))

local function subjectPos()
    local c = p.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    return hrp and (hrp.Position + Vector3.new(0, 1.5, 0)) or nil
end

local keyFrame = -1

-- 몸 떨림 거르기 (One Euro 필터)
-- 땅이 흔들리거나 물리 충돌로 캐릭터 몸이 떨리면, 카메라가 몸을 따라가다 화면 전체가 흔들림
-- → 카메라가 따라가는 점만 부드럽게: 가만히 있을 땐 떨림을 강하게 거르고, 빨리 움직일 땐 바로 따라감
local SMOOTH_BODY = false      -- 몸이 떨리는 게임에서만 true로 (켜면 달릴 때 카메라가 살짝 늦게 따라옴)
local SMOOTH_MIN_CUTOFF = 1.0  -- 가만히 있을 때 거르는 정도 (낮을수록 더 부드럽지만 반응이 느림)
local SMOOTH_BETA = 0.4        -- 빠르게 움직일수록 덜 거르는 정도 (클수록 달리기/점프를 바로 따라감)
local SMOOTH_DCUTOFF = 1.0     -- 속도 계산을 부드럽게 하는 정도
local TELEPORT_DIST = 20       -- 한 번에 이만큼 넘게 움직이면 순간이동으로 보고 바로 따라감

local fPos, fRaw, fVel, fT = nil, nil, Vector3.zero, 0

local function lowpassAlpha(cutoff, dt)
    local tau = 1 / (2 * math.pi * cutoff)
    return 1 / (1 + tau / dt)
end

local function resetFilter()
    fPos, fRaw, fVel, fT = nil, nil, Vector3.zero, 0
end

local function filterPos(raw)
    local now = os.clock()
    if not fPos then
        fPos, fRaw, fVel, fT = raw, raw, Vector3.zero, now
        return raw
    end
    local dt = now - fT
    if dt < 1e-4 then return fPos end -- 같은 프레임에 또 불림
    fT = now
    if dt > 0.5 or (raw - fPos).Magnitude > TELEPORT_DIST then
        fPos, fRaw, fVel = raw, raw, Vector3.zero
        return raw
    end
    local vel = (raw - fRaw) / dt
    fRaw = raw
    fVel = fVel:Lerp(vel, lowpassAlpha(SMOOTH_DCUTOFF, dt))
    local cutoff = SMOOTH_MIN_CUTOFF + SMOOTH_BETA * fVel.Magnitude
    fPos = fPos:Lerp(raw, lowpassAlpha(cutoff, dt))
    return fPos
end

local castParams = RaycastParams.new()
castParams.FilterType = Enum.RaycastFilterType.Exclude
local passList, passChar, passAt = {}, nil, -math.huge

-- 한 프레임에 두 번 불려도 계산은 한 번만 (두 번째는 계산해 둔 값을 다시 넣기만 함)
local ownFrame, ownCF, ownFocus = -1, nil, nil

local function ownCamera(cam)
    if ownFrame == frameNo and ownCF then
        cam.CFrame = ownCF
        cam.Focus = ownFocus
        return
    end
    local raw = subjectPos()
    if not raw then return end
    if not own.ready then resetFilter() end
    local sp = SMOOTH_BODY and filterPos(raw) or raw
    local minZ = math.max(p.CameraMinZoomDistance, 0.5)
    local maxZ = math.max(p.CameraMaxZoomDistance, minZ)

    if not own.ready then
        -- 켜는 순간의 카메라 각도/거리에서 이어서 시작
        local look = cam.CFrame.LookVector
        own.yaw = math.atan2(-look.X, -look.Z)
        own.pitch = math.asin(math.clamp(look.Y, -1, 1))
        own.zoom = (cam.CFrame.Position - sp).Magnitude
        own.goal, own.vel, own.t = own.zoom, 0, os.clock()
        own.ready = true
        mouseRot, touchRot, zoomAcc = Vector2.zero, Vector2.zero, 0
    end

    local ms = mouseSens()
    own.yaw -= mouseRot.X * MOUSE_SENS.X * ms + touchRot.X * TOUCH_SENS.X
    own.pitch = math.clamp(own.pitch - mouseRot.Y * MOUSE_SENS.Y * ms - touchRot.Y * TOUCH_SENS.Y, -PITCH_LIMIT, PITCH_LIMIT)
    if keyFrame ~= frameNo and not CamUIS:GetFocusedTextBox() then -- 한 프레임에 한 번만
        keyFrame = frameNo
        if CamUIS:IsKeyDown(Enum.KeyCode.I) then zoomAcc -= ZOOM_KEYS end
        if CamUIS:IsKeyDown(Enum.KeyCode.O) then zoomAcc += ZOOM_KEYS end
    end
    -- 목표 거리만 바로 바꾸고, 실제 카메라 거리는 스프링처럼 부드럽게 따라감
    own.goal = math.clamp(own.goal + zoomAcc * (1 + own.goal * ZOOM_CURVE), minZ, maxZ)
    local now = os.clock()
    local dt = math.min(now - own.t, 0.1)
    own.t = now
    if dt > 0 then
        local w = ZOOM_SMOOTH * 2 * math.pi -- 진동수 → 각속도 (로블록스 기본 카메라와 같은 계산)
        local d = own.zoom - own.goal
        local e = math.exp(-w * dt)
        own.zoom = own.goal + (d + (own.vel + w * d) * dt) * e
        own.vel = (own.vel - (own.vel + w * d) * w * dt) * e
    end
    own.zoom = math.clamp(own.zoom, minZ, maxZ)
    mouseRot, touchRot, zoomAcc = Vector2.zero, Vector2.zero, 0

    local rot = CFrame.Angles(0, own.yaw, 0) * CFrame.Angles(own.pitch, 0, 0)
    local camPos = sp - rot.LookVector * own.zoom

    -- 벽 뒤로 카메라가 들어가지 않게
    -- (로블록스 기본 카메라처럼 통과 가능한 파트, 투명한 파트, 다른 캐릭터, 이 스크립트들이 만든 파트는 무시)
    local tnow = os.clock()
    if p.Character ~= passChar or tnow - passAt > 3 then
        -- 3초마다(또는 리스폰하면) 목록을 새로 만듦 (파트가 바뀌는 경우 대비)
        passChar, passAt = p.Character, tnow
        passList = { p.Character }
        castParams.FilterDescendantsInstances = passList
    end
    local hit
    for _ = 1, 6 do
        hit = workspace:Raycast(sp, camPos - sp, castParams)
        if not hit then break end
        local part = hit.Instance
        local model = part:FindFirstAncestorOfClass("Model")
        local blocks = part.CanCollide and part.Transparency < 0.9
            and string.sub(part.Name, 1, 3) ~= "MC_"
            and not (model and model:FindFirstChildOfClass("Humanoid"))
        if blocks then break end
        table.insert(passList, part) -- 통과 가능한 파트: 다음 프레임부터는 아예 안 맞게
        castParams.FilterDescendantsInstances = passList
        hit = nil
    end
    if hit then
        local back = sp - hit.Position
        camPos = hit.Position + (back.Magnitude > 0.01 and back.Unit * 0.3 or Vector3.zero)
    end

    ownCF, ownFocus, ownFrame = CFrame.new(camPos) * rot, CFrame.new(sp), frameNo
    cam.CFrame = ownCF
    cam.Focus = ownFocus
end

local function fixShake()
    if not filterOn or not NO_SHAKE then return end
    local cam = workspace.CurrentCamera
    if not cam then return end
    -- 게임이 직접 움직이는 카메라(컷신 등)는 건드리지 않음
    local ct = cam.CameraType
    if ct ~= Enum.CameraType.Custom and ct ~= Enum.CameraType.Follow then
        own.ready = false -- 컷신이 끝나면 그때 카메라에서 다시 시작
        return
    end
    pcall(function()
        -- 캐릭터 카메라 위치를 흔드는 방식(CameraOffset)도 막음
        local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
        if hum and hum.CameraOffset ~= Vector3.zero then hum.CameraOffset = Vector3.zero end

        if hooked and cleanCF and cleanFrame == frameNo then
            if cam.CFrame ~= cleanCF then cam.CFrame = cleanCF end
            return
        end

        ownCamera(cam)
    end)
end

local function unbindShake()
    pcall(function() rs:UnbindFromRenderStep(SHAKE_BIND) end)
    pcall(function() rs:UnbindFromRenderStep(FRAME_BIND) end)
    unhookCamera()
end

local function bindShake()
    unbindShake()
    if not NO_SHAKE then return end
    hookCamera()
    -- 프레임 시작 표시 (이번 프레임에 기억한 카메라인지 구분용)
    rs:BindToRenderStep(FRAME_BIND, Enum.RenderPriority.First.Value, function() frameNo += 1 end)
    -- 게임의 흔들림 코드보다 늦게 실행되도록 가장 마지막 순서로 등록
    rs:BindToRenderStep(SHAKE_BIND, Enum.RenderPriority.Last.Value + 100, fixShake)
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
