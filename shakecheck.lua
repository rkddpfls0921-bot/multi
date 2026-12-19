-- 화면 흔들림 원인 확인 (진단용 - 로더에는 들어가지 않음)
-- 사용법: 흔들림이 생기는 곳에서 실행 → "5초 측정"을 누르고 흔들리는 동안 기다림 → 결과를 복사해서 보내기
-- 정확하게 재려면 필터제거와 넉백방지는 끄고 측정하세요
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

local env = (getgenv and getgenv()) or {}
if env.MC_ShakeCheck_Cleanup then pcall(env.MC_ShakeCheck_Cleanup) end

local parent = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}
local binds = {}

local MEASURE_TIME = 5
local EPS_ANG = 0.01   -- 도 (이보다 작은 변화는 무시)
local EPS_POS = 0.002  -- 스터드

---------------------------------------------------------------
-- 화면
---------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_ShakeCheck"
gui.ResetOnSpawn = false
gui.DisplayOrder = 100
gui.Parent = parent

local frame = Instance.new("Frame", gui)
frame.Size = UDim2.new(0, 360, 0, 320)
frame.Position = UDim2.new(0.5, -180, 0.5, -160)
frame.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
frame.BorderSizePixel = 0
frame.Active = true

local function makeBtn(text, x, w, color)
    local b = Instance.new("TextButton", frame)
    b.Size = UDim2.new(0, w, 0, 30)
    b.Position = UDim2.new(0, x, 0, 5)
    b.BackgroundColor3 = color
    b.BorderSizePixel = 0
    b.TextColor3 = Color3.fromRGB(255, 255, 255)
    b.Font = Enum.Font.SourceSansBold
    b.TextSize = 13
    b.Text = text
    return b
end

local startBtn = makeBtn("▶ " .. MEASURE_TIME .. "초 측정", 5, 150, Color3.fromRGB(30, 100, 30))
local copyBtn = makeBtn("📋 복사", 160, 95, Color3.fromRGB(50, 50, 90))
local closeBtn = makeBtn("✖ 닫기", 260, 95, Color3.fromRGB(90, 40, 40))

local scroll = Instance.new("ScrollingFrame", frame)
scroll.Size = UDim2.new(1, -10, 1, -45)
scroll.Position = UDim2.new(0, 5, 0, 40)
scroll.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 5
scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y

local out = Instance.new("TextLabel", scroll)
out.Size = UDim2.new(1, -8, 0, 0)
out.AutomaticSize = Enum.AutomaticSize.Y
out.BackgroundTransparency = 1
out.TextColor3 = Color3.fromRGB(230, 230, 230)
out.Font = Enum.Font.Code
out.TextSize = 12
out.TextWrapped = true
out.TextXAlignment = Enum.TextXAlignment.Left
out.TextYAlignment = Enum.TextYAlignment.Top
out.Text = "화면이 흔들릴 때 ▶ 측정을 누르세요.\n(정확하게 재려면 필터제거·넉백방지는 끄세요)"

local report = ""

---------------------------------------------------------------
-- 프레임마다 카메라를 여러 순서에서 찍어 보기
-- 로블록스 기본 카메라는 Camera(200) 순서에서 카메라를 계산함
-- → 그 뒤 순서에서 카메라가 또 바뀌면, 다른 코드가 카메라를 건드린 것
---------------------------------------------------------------
local CAMERA = Enum.RenderPriority.Camera.Value
local LAST = Enum.RenderPriority.Last.Value
local STAGES = {
    { name = "프레임 시작(0)", pri = Enum.RenderPriority.First.Value },
    { name = "입력 후(100)", pri = Enum.RenderPriority.Input.Value },
    { name = "기본 카메라 직전(199)", pri = CAMERA - 1 },
    { name = "기본 카메라 직후(201)", pri = CAMERA + 1 },
    { name = "캐릭터(300)", pri = Enum.RenderPriority.Character.Value },
    { name = "마지막(2000)", pri = LAST },
    { name = "맨 마지막(2200)", pri = LAST + 200 },
}

local measuring = false
local frameNo = 0
local snap = {}        -- [stage] = {frame, cf}
local trans = {}       -- [stage] = 직전 단계 → 이 단계에서 바뀐 통계
local hbTrans          -- 화면 그린 뒤(Heartbeat 등) → 다음 프레임 시작
local frames = 0

local camOffsetChanges, camOffsetMax = 0, 0
local fovMin, fovMax, fovChanges = math.huge, -math.huge, 0
local cfSignalCount = 0
local subjects = {}
-- 카메라 거리(카메라 ↔ 바라보는 점) 들락날락 측정
local distMin, distMax, distFlips, distSum, distN, lastDist, lastDistDir = math.huge, -math.huge, 0, 0, 0, nil, 0
local zoomLimitChanges = 0
local hitCounts = {}   -- [파트] = 카메라 쪽으로 쏜 선에 걸린 횟수
-- 기본 카메라 직후 기준: 카메라/바라보는 점/몸이 프레임마다 얼마나, 어느 방향으로 움직였는지
local mv = {}
local function newMv() return { sum = 0, n = 0, flips = 0, last = nil, lastD = nil } end
local function addMv(m, pos)
    if m.last then
        local d = pos - m.last
        m.sum += d.Magnitude
        m.n += 1
        if m.lastD and d.Magnitude > 0.01 and m.lastD.Magnitude > 0.01 and d:Dot(m.lastD) < 0 then
            m.flips += 1 -- 직전 프레임과 반대 방향으로 움직임 (왔다 갔다)
        end
        m.lastD = d
    end
    m.last = pos
end
local hrpStage = {}    -- [단계] = 직전 단계 → 이 단계에서 몸 위치가 바뀐 통계
local hrpSnap = {}
local stateCount, floorCount = {}, {}
local velSum, velN = 0, 0

-- 흔들림 점수 (프레임 사이 변화가 들쭉날쭉한 정도)
local lastFinal, lastRotVec, lastRelPos, lastRelVel
local rotJitter, posJitter, rotMove, jitterN = 0, 0, 0, 0
local lastHrpPos, lastHrpVel, hrpJitter, hrpN = nil, nil, 0, 0

local function newStat() return { n = 0, ang = 0, pos = 0, maxAng = 0, maxPos = 0 } end

local function rotVec(a, b)
    local axis, ang = a:ToObjectSpace(b):ToAxisAngle()
    return axis * ang
end

local function addDiff(st, a, b)
    local ang = math.deg(rotVec(a, b).Magnitude)
    local pos = (a.Position - b.Position).Magnitude
    if ang > EPS_ANG or pos > EPS_POS then
        st.n += 1
        st.ang += ang
        st.pos += pos
        st.maxAng = math.max(st.maxAng, ang)
        st.maxPos = math.max(st.maxPos, pos)
    end
end

local function cam() return workspace.CurrentCamera end

local function hrp()
    local c = p.Character
    return c and c:FindFirstChild("HumanoidRootPart")
end

local function resetStats()
    frames, frameNo = 0, 0
    table.clear(snap)
    trans = {}
    for i = 1, #STAGES do trans[i] = newStat() end
    hbTrans = newStat()
    camOffsetChanges, camOffsetMax = 0, 0
    fovMin, fovMax, fovChanges = math.huge, -math.huge, 0
    cfSignalCount = 0
    table.clear(subjects)
    distMin, distMax, distFlips, distSum, distN, lastDist, lastDistDir = math.huge, -math.huge, 0, 0, 0, nil, 0
    zoomLimitChanges = 0
    table.clear(hitCounts)
    mv = { cam = newMv(), focus = newMv(), body = newMv() }
    hrpStage = {}
    for k = 1, #STAGES do hrpStage[k] = newStat() end
    table.clear(hrpSnap)
    table.clear(stateCount)
    table.clear(floorCount)
    velSum, velN = 0, 0
    lastFinal, lastRotVec, lastRelPos, lastRelVel = nil, nil, nil, nil
    rotJitter, posJitter, rotMove, jitterN = 0, 0, 0, 0
    lastHrpPos, lastHrpVel, hrpJitter, hrpN = nil, nil, 0, 0
end
resetStats()

local lastHeartbeatCF

for i, st in ipairs(STAGES) do
    local name = "MC_ShakeCheck_" .. i
    table.insert(binds, name)
    RunService:BindToRenderStep(name, st.pri, function()
        if not measuring then return end
        local c = cam()
        if not c then return end
        if i == 1 then
            frameNo += 1
            frames += 1
            if lastHeartbeatCF then addDiff(hbTrans, lastHeartbeatCF, c.CFrame) end
        end
        local cf = c.CFrame
        local prev = snap[i - 1]
        if i > 1 and prev and prev.frame == frameNo then
            addDiff(trans[i], prev.cf, cf)
        end
        snap[i] = { frame = frameNo, cf = cf }
        local root = hrp()
        if root then
            local hcf = root.CFrame
            local hp = hrpSnap[i - 1]
            if i > 1 and hp and hp.frame == frameNo then addDiff(hrpStage[i], hp.cf, hcf) end
            hrpSnap[i] = { frame = frameNo, cf = hcf }
        end
        if STAGES[i].pri == CAMERA + 1 then
            addMv(mv.cam, cf.Position)
            addMv(mv.focus, c.Focus.Position)
            if root then addMv(mv.body, root.Position) end
        end
        if STAGES[i].pri == CAMERA + 1 then
            local d = (cf.Position - c.Focus.Position).Magnitude
            distMin, distMax = math.min(distMin, d), math.max(distMax, d)
            distSum += d
            distN += 1
            if lastDist then
                local dd = d - lastDist
                if math.abs(dd) > 0.05 then
                    local dir = dd > 0 and 1 or -1
                    if lastDistDir ~= 0 and dir ~= lastDistDir then distFlips += 1 end
                    lastDistDir = dir
                end
            end
            lastDist = d
        end
    end)
end

-- 화면을 다 그린 뒤: 최종 카메라 흔들림 점수 + 캐릭터 떨림 + 기타
table.insert(conns, RunService.Heartbeat:Connect(function()
    if not measuring then return end
    local c = cam()
    if not c then return end
    local final = snap[#STAGES] and snap[#STAGES].frame == frameNo and snap[#STAGES].cf or c.CFrame
    lastHeartbeatCF = c.CFrame

    local root = hrp()
    if lastFinal then
        local rv = rotVec(lastFinal, final)
        rotMove += math.deg(rv.Magnitude)
        local rel = root and (final.Position - root.Position) or final.Position
        if lastRotVec and lastRelPos then
            rotJitter += math.deg((rv - lastRotVec).Magnitude)
            local vel = rel - lastRelPos
            if lastRelVel then posJitter += (vel - lastRelVel).Magnitude end
            lastRelVel = vel
            jitterN += 1
        end
        lastRotVec, lastRelPos = rv, rel
    end
    lastFinal = final

    if root then
        local pos = root.Position
        if lastHrpPos then
            local vel = pos - lastHrpPos
            if lastHrpVel then
                hrpJitter += (vel - lastHrpVel).Magnitude
                hrpN += 1
            end
            lastHrpVel = vel
        end
        lastHrpPos = pos
    end

    local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
    if hum then
        local stName = hum:GetState().Name
        stateCount[stName] = (stateCount[stName] or 0) + 1
    end
    if root then
        velSum += root.AssemblyLinearVelocity.Magnitude
        velN += 1
        pcall(function()
            local params = RaycastParams.new()
            params.FilterType = Enum.RaycastFilterType.Exclude
            params.FilterDescendantsInstances = { p.Character }
            local hit = workspace:Raycast(root.Position, Vector3.new(0, -8, 0), params)
            local key = hit and string.format("%s (움직임 %.2f)", hit.Instance:GetFullName(), hit.Instance.AssemblyLinearVelocity.Magnitude) or "발밑에 없음"
            floorCount[key] = (floorCount[key] or 0) + 1
        end)
    end
    if hum and hum.CameraOffset.Magnitude > 0.001 then
        camOffsetMax = math.max(camOffsetMax, hum.CameraOffset.Magnitude)
    end
    local fov = c.FieldOfView
    fovMin, fovMax = math.min(fovMin, fov), math.max(fovMax, fov)
    pcall(function()
        local focus = c.Focus.Position
        local dir = c.CFrame.Position - focus
        if dir.Magnitude > 0.01 then
            dir = dir.Unit * math.max(p.CameraMaxZoomDistance, dir.Magnitude) -- 카메라 뒤쪽까지 (최대 줌 거리)
            local ignore = { p.Character }
            local params = RaycastParams.new()
            params.FilterType = Enum.RaycastFilterType.Exclude
            for _ = 1, 6 do
                params.FilterDescendantsInstances = ignore
                local hit = workspace:Raycast(focus, dir, params)
                if not hit then break end
                hitCounts[hit.Instance] = (hitCounts[hit.Instance] or 0) + 1
                table.insert(ignore, hit.Instance)
            end
        end
    end)
    local subj = c.CameraSubject
    local key = subj and (subj.ClassName .. " " .. subj:GetFullName()) or "없음"
    subjects[key] = (subjects[key] or 0) + 1
end))

local watched = {}
local function watchCamera(c)
    for _, cn in ipairs(watched) do cn:Disconnect() end
    table.clear(watched)
    if not c then return end
    table.insert(watched, c:GetPropertyChangedSignal("CFrame"):Connect(function()
        if measuring then cfSignalCount += 1 end
    end))
    table.insert(watched, c:GetPropertyChangedSignal("FieldOfView"):Connect(function()
        if measuring then fovChanges += 1 end
    end))
end
watchCamera(cam())
table.insert(conns, workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function() watchCamera(cam()) end))

local humWatch
local function watchHum(char)
    if humWatch then humWatch:Disconnect() humWatch = nil end
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if hum then
        humWatch = hum:GetPropertyChangedSignal("CameraOffset"):Connect(function()
            if measuring then camOffsetChanges += 1 end
        end)
    end
end
watchHum(p.Character)
table.insert(conns, p:GetPropertyChangedSignal("CameraMaxZoomDistance"):Connect(function()
    if measuring then zoomLimitChanges += 1 end
end))
table.insert(conns, p:GetPropertyChangedSignal("CameraMinZoomDistance"):Connect(function()
    if measuring then zoomLimitChanges += 1 end
end))
table.insert(conns, p.CharacterAdded:Connect(function(c) c:WaitForChild("Humanoid", 10) watchHum(c) end))

---------------------------------------------------------------
-- 측정 외 정보: 기본 카메라 상태, 카메라를 쓰는 연결, 카메라 관련 스크립트
---------------------------------------------------------------
local function cameraModuleInfo(lines)
    local ps = p:FindFirstChildOfClass("PlayerScripts")
    if not ps then
        table.insert(lines, "PlayerScripts: 안 보임 (실행기에서 접근 불가)")
        return
    end
    local names = {}
    for _, ch in ipairs(ps:GetChildren()) do table.insert(names, ch.Name .. "(" .. ch.ClassName .. ")") end
    table.insert(lines, "PlayerScripts 안: " .. (#names > 0 and table.concat(names, ", ") or "비어 있음"))
    local pm = ps:FindFirstChild("PlayerModule")
    if not pm then
        table.insert(lines, "→ PlayerModule 없음: 게임이 기본 카메라/조작을 자기 것으로 바꿈")
        return
    end
    local ok, mod = pcall(require, pm)
    if not ok then
        table.insert(lines, "→ PlayerModule 불러오기 실패: " .. tostring(mod))
        return
    end
    local ok2, cams = pcall(function() return mod:GetCameras() end)
    if not ok2 or type(cams) ~= "table" then
        table.insert(lines, "→ GetCameras 실패: " .. tostring(cams))
        return
    end
    local ctrl = rawget(cams, "activeCameraController")
    table.insert(lines, "→ 기본 카메라 있음. Update 함수: " .. type(cams.Update)
        .. ", 현재 카메라 종류: " .. tostring(ctrl and (rawget(ctrl, "Name") or "있음") or "없음"))
end

local function connInfo(lines)
    if type(getconnections) ~= "function" then
        table.insert(lines, "(이 실행기는 getconnections가 없어서 연결 목록은 못 봄)")
        return
    end
    local c = cam()
    local signals = {
        { "RenderStepped", RunService.RenderStepped },
        { "Heartbeat", RunService.Heartbeat },
        { "Stepped", RunService.Stepped },
        { "Camera.CFrame 변경", c and c:GetPropertyChangedSignal("CFrame") },
    }
    for _, s in ipairs(signals) do
        if s[2] then
            local ok, list = pcall(getconnections, s[2])
            if ok and type(list) == "table" then
                local bySrc = {}
                for _, cn in ipairs(list) do
                    local okf, f = pcall(function() return cn.Function end)
                    local src = "(알 수 없음)"
                    if okf and type(f) == "function" then
                        local oks, sname = pcall(debug.info, f, "s")
                        if oks and sname and sname ~= "" then src = sname end
                    end
                    bySrc[src] = (bySrc[src] or 0) + 1
                end
                table.insert(lines, s[1] .. " 연결 " .. #list .. "개:")
                for src, n in pairs(bySrc) do
                    table.insert(lines, "   - " .. src .. (n > 1 and (" ×" .. n) or ""))
                end
            end
        end
    end
end

local KEYWORDS = { "cam", "shake", "quake", "jitter", "bob", "sway", "tilt", "recoil" }
local function scriptInfo(lines)
    local roots = {
        p:FindFirstChildOfClass("PlayerScripts"), p:FindFirstChildOfClass("PlayerGui"), p.Character,
        game:GetService("ReplicatedFirst"), game:GetService("ReplicatedStorage"), cam(),
        game:GetService("StarterPlayer"),
    }
    local found, seen = {}, {}
    for _, root in ipairs(roots) do
        if root then
            local ok, desc = pcall(function() return root:GetDescendants() end)
            if ok then
                for _, d in ipairs(desc) do
                    if d:IsA("LuaSourceContainer") and not seen[d] then
                        local n = string.lower(d.Name)
                        for _, k in ipairs(KEYWORDS) do
                            if string.find(n, k, 1, true) then
                                seen[d] = true
                                table.insert(found, d:GetFullName() .. " (" .. d.ClassName .. ")")
                                break
                            end
                        end
                    end
                end
            end
        end
        if #found >= 40 then break end
    end
    table.insert(lines, "이름에 카메라/흔들림 관련 단어가 있는 스크립트 " .. #found .. "개:")
    for _, f in ipairs(found) do table.insert(lines, "   - " .. f) end
end

---------------------------------------------------------------
-- 결과 정리
---------------------------------------------------------------
local function fmt(n) return string.format("%.3f", n) end

local function buildReport()
    local L = {}
    local c = cam()
    table.insert(L, "=== 화면 흔들림 진단 (" .. frames .. "프레임) ===")
    table.insert(L, "카메라 종류: " .. tostring(c and c.CameraType.Name) .. " / 카메라 대상: "
        .. (next(subjects) and (function()
            local t = {}
            for k, n in pairs(subjects) do table.insert(t, k .. " (" .. n .. ")") end
            return table.concat(t, ", ")
        end)() or "-"))
    table.insert(L, "")
    table.insert(L, "[1] 프레임 안에서 카메라가 바뀐 순서 (바뀐 프레임 수 / 평균 각도° / 평균 이동 / 최대 각도°)")
    local suspects = {}
    for i = 2, #STAGES do
        local st = trans[i]
        local label = STAGES[i - 1].name .. " → " .. STAGES[i].name
        local pct = frames > 0 and math.floor(st.n / frames * 100 + 0.5) or 0
        table.insert(L, string.format("  %s: %d%% / %s° / %s / %s°", label, pct,
            fmt(st.n > 0 and st.ang / st.n or 0), fmt(st.n > 0 and st.pos / st.n or 0), fmt(st.maxAng)))
        if STAGES[i - 1].pri >= CAMERA + 1 and pct >= 10 then table.insert(suspects, label) end
    end
    local hpct = frames > 0 and math.floor(hbTrans.n / frames * 100 + 0.5) or 0
    table.insert(L, string.format("  화면 그린 뒤 → 다음 프레임 시작: %d%% / %s° / %s / %s°", hpct,
        fmt(hbTrans.n > 0 and hbTrans.ang / hbTrans.n or 0), fmt(hbTrans.n > 0 and hbTrans.pos / hbTrans.n or 0), fmt(hbTrans.maxAng)))
    table.insert(L, "  카메라 CFrame 변경 신호: 프레임당 " .. (frames > 0 and string.format("%.2f", cfSignalCount / frames) or "0") .. "번")
    table.insert(L, "")
    table.insert(L, "[2] 흔들림 점수 (프레임마다 변화가 들쭉날쭉한 정도, 클수록 심함)")
    table.insert(L, "  카메라 회전 떨림: " .. fmt(jitterN > 0 and rotJitter / jitterN or 0) .. "° (평균 회전량 " .. fmt(jitterN > 0 and rotMove / jitterN or 0) .. "°)")
    table.insert(L, "  카메라 위치 떨림(캐릭터 기준): " .. fmt(jitterN > 0 and posJitter / jitterN or 0))
    table.insert(L, "  캐릭터 몸 떨림: " .. fmt(hrpN > 0 and hrpJitter / hrpN or 0))
    table.insert(L, "  CameraOffset 변경: " .. camOffsetChanges .. "번 (최대 " .. fmt(camOffsetMax) .. ")")
    table.insert(L, "  시야각(FOV): " .. (fovMin < math.huge and (fmt(fovMin) .. " ~ " .. fmt(fovMax)) or "-") .. ", 변경 " .. fovChanges .. "번")
    table.insert(L, "")
    table.insert(L, "[2-1] 카메라 거리 (카메라 ↔ 캐릭터 쪽 바라보는 점)")
    table.insert(L, "  평균 " .. fmt(distN > 0 and distSum / distN or 0) .. " / 최소 " .. fmt(distMin < math.huge and distMin or 0)
        .. " / 최대 " .. fmt(distMax > -math.huge and distMax or 0) .. " / 들락날락 " .. distFlips .. "번")
    table.insert(L, "  줌 한도(최소/최대) 변경: " .. zoomLimitChanges .. "번 (지금 " .. fmt(p.CameraMinZoomDistance) .. " ~ " .. fmt(p.CameraMaxZoomDistance) .. ")")
    local hits = {}
    for part, n in pairs(hitCounts) do table.insert(hits, { part = part, n = n }) end
    table.sort(hits, function(a, b) return a.n > b.n end)
    table.insert(L, "  캐릭터와 카메라 사이(카메라 뒤 최대 줌 거리까지)에 걸린 물체 " .. #hits .. "개:")
    for k = 1, math.min(#hits, 12) do
        local h = hits[k]
        local part = h.part
        local info = "?"
        pcall(function()
            info = string.format("%s [%s] 투명도 %.2f, 충돌 %s, 고정 %s",
                part:GetFullName(), part.ClassName, part.Transparency, tostring(part.CanCollide), tostring(part.Anchored))
        end)
        local pct = frames > 0 and math.floor(h.n / frames * 100 + 0.5) or 0
        table.insert(L, "   - " .. pct .. "% 프레임: " .. info)
    end
    table.insert(L, "")
    table.insert(L, "[2-2] 프레임마다 움직인 거리 (기본 카메라 직후 기준, 평균 / 왔다갔다 비율)")
    local function mvLine(name, m)
        local avg = m.n > 0 and m.sum / m.n or 0
        local fp = m.n > 1 and math.floor(m.flips / (m.n - 1) * 100 + 0.5) or 0
        table.insert(L, string.format("  %s: %s / %d%%", name, fmt(avg), fp))
        return avg, fp
    end
    local camAvg, camFlip = mvLine("카메라", mv.cam)
    local focusAvg = mvLine("바라보는 점(Focus)", mv.focus)
    local bodyAvg, bodyFlip = mvLine("몸(화면 그릴 때)", mv.body)
    table.insert(L, "  몸 속도(물리 계산 뒤): 평균 " .. fmt(velN > 0 and velSum / velN or 0) .. " 스터드/초")
    table.insert(L, "  화면 그리는 중 몸 위치가 바뀐 순서:")
    for k = 2, #STAGES do
        local st = hrpStage[k]
        if st.n > 0 then
            table.insert(L, string.format("    %s → %s: %d%% / 평균 %s", STAGES[k - 1].name, STAGES[k].name,
                math.floor(st.n / math.max(frames, 1) * 100 + 0.5), fmt(st.pos / st.n)))
        end
    end
    local sl = {}
    for k, n in pairs(stateCount) do table.insert(sl, k .. " " .. n) end
    table.insert(L, "  캐릭터 상태: " .. (#sl > 0 and table.concat(sl, ", ") or "-"))
    local fl = {}
    for k, n in pairs(floorCount) do table.insert(fl, { k = k, n = n }) end
    table.sort(fl, function(a, b) return a.n > b.n end)
    table.insert(L, "  발밑:")
    for k = 1, math.min(#fl, 4) do table.insert(L, "    - " .. fl[k].k .. " ×" .. fl[k].n) end
    table.insert(L, "")
    table.insert(L, "[3] 추정 원인")
    local any = false
    if #suspects > 0 then
        any = true
        table.insert(L, "  • 기본 카메라 계산 뒤에 다른 코드가 카메라를 또 바꿈: " .. table.concat(suspects, ", "))
    end
    if hpct >= 10 then
        any = true
        table.insert(L, "  • 화면을 그린 뒤(RenderStepped 연결/Heartbeat 등)에 카메라를 바꾸는 코드가 있음")
    end
    if camOffsetChanges > frames * 0.3 and frames > 0 then
        any = true
        table.insert(L, "  • 캐릭터의 CameraOffset을 계속 바꿔서 흔듦")
    end
    if fovChanges > frames * 0.3 and frames > 0 then
        any = true
        table.insert(L, "  • 시야각(FOV)을 계속 바꿈 (확대/축소처럼 출렁임)")
    end
    if hrpN > 0 and hrpJitter / hrpN > 0.05 then
        any = true
        table.insert(L, "  • 캐릭터 몸 자체가 떨림 (카메라가 몸을 따라 흔들림: 물리 충돌, 넉백, 다른 기능끼리 충돌 등)")
    end
    if camAvg > 0.05 and camFlip >= 30 then
        any = true
        if bodyAvg > 0.05 and bodyFlip >= 30 then
            table.insert(L, "  • 카메라가 왔다갔다 흔들림 ← 화면 그릴 때 몸이 왔다갔다함 (몸을 흔드는 코드나 흔들리는 바닥)")
        elseif focusAvg > 0.05 then
            table.insert(L, "  • 카메라가 왔다갔다 흔들림 ← 카메라가 바라보는 점이 흔들림 (몸은 그대로)")
        else
            table.insert(L, "  • 카메라 위치만 왔다갔다 흔들림")
        end
    end
    if distFlips > frames * 0.2 and frames > 0 then
        any = true
        table.insert(L, "  • 카메라 거리가 계속 들락날락함 (기본 카메라가 벽 감지로 당겼다 놨다 반복 → 위 [2-1] 물체가 원인일 가능성)")
    end
    if zoomLimitChanges > frames * 0.2 and frames > 0 then
        any = true
        table.insert(L, "  • 게임이 줌 한도(최소/최대 거리)를 계속 바꿈")
    end
    if not any then
        table.insert(L, "  • 뚜렷한 원인을 못 찾음 (측정 중에 흔들렸는지 확인하고 다시 재 보세요)")
    end
    table.insert(L, "")
    table.insert(L, "[4] 기본 카메라 상태")
    cameraModuleInfo(L)
    table.insert(L, "")
    table.insert(L, "[5] 매 프레임 실행되는 연결")
    connInfo(L)
    table.insert(L, "")
    table.insert(L, "[6] 관련 스크립트")
    scriptInfo(L)
    return table.concat(L, "\n")
end

---------------------------------------------------------------
-- 버튼
---------------------------------------------------------------
local busy = false
table.insert(conns, startBtn.Activated:Connect(function()
    if busy then return end
    busy = true
    resetStats()
    measuring = true
    for t = MEASURE_TIME, 1, -1 do
        startBtn.Text = "측정 중... " .. t
        out.Text = "측정 중이에요. 흔들리는 상태를 유지해 주세요. (" .. t .. "초)"
        task.wait(1)
    end
    measuring = false
    startBtn.Text = "분석 중..."
    local ok, res = pcall(buildReport)
    report = ok and res or ("결과 만들기 실패: " .. tostring(res))
    out.Text = report
    print(report)
    startBtn.Text = "▶ 다시 측정"
    busy = false
end))

table.insert(conns, copyBtn.Activated:Connect(function()
    if report == "" then return end
    local clip = setclipboard or toclipboard or (syn and syn.write_clipboard)
    if clip then
        pcall(clip, report)
        copyBtn.Text = "✔ 복사됨"
    else
        copyBtn.Text = "복사 불가(콘솔 확인)"
        print(report)
    end
    task.delay(1.5, function() if copyBtn.Parent then copyBtn.Text = "📋 복사" end end)
end))

env.MC_ShakeCheck_Cleanup = function()
    measuring = false
    for _, name in ipairs(binds) do pcall(function() RunService:UnbindFromRenderStep(name) end) end
    for _, cn in ipairs(conns) do cn:Disconnect() end
    for _, cn in ipairs(watched) do cn:Disconnect() end
    if humWatch then humWatch:Disconnect() end
    gui:Destroy()
end

table.insert(conns, closeBtn.Activated:Connect(function() env.MC_ShakeCheck_Cleanup() end))
