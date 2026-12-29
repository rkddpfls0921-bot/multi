-- 렉 / 오류 진단 (전시형 게임용, 어느 게임에서나 실행 가능)
-- 사용법: 렉이 걸리는 곳에서 실행 → 10초 기다림 → "복사"를 눌러 결과 보내기
-- 게임의 값은 바꾸지 않고 읽기만 함
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local LogService = game:GetService("LogService")
local Stats = game:GetService("Stats")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

local env = (getgenv and getgenv()) or {}
if env.MC_LagCheck_Cleanup then pcall(env.MC_LagCheck_Cleanup) end

local container = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}
local MEASURE_TIME = 10

---------------------------------------------------------------
-- 화면
---------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "MCCheck_Lag"
gui.ResetOnSpawn = false
gui.DisplayOrder = 100
gui.Parent = container

local frame = Instance.new("Frame", gui)
frame.Size = UDim2.new(0, 360, 0, 300)
frame.Position = UDim2.new(0.5, -180, 0.5, -150)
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

local runBtn = makeBtn("▶ 다시 진단", 5, 150, Color3.fromRGB(30, 100, 30))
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

---------------------------------------------------------------
-- 측정
---------------------------------------------------------------
local function safe(fn, fallback)
    local ok, v = pcall(fn)
    if ok and v ~= nil then return v end
    return fallback
end

local function memoryMb()
    return safe(function() return Stats:GetTotalMemoryUsageMb() end, 0)
end

local function pingMs()
    return safe(function() return Stats.Network.ServerStatsItem["Data Ping"]:GetValue() end,
        safe(function() return p:GetNetworkPing() * 2000 end, 0))
end

-- 몇 초 동안 프레임 시간, 새로 생기는/사라지는 물체 수를 잼
local function measure()
    local times, added, removed, addedNames = {}, 0, 0, {}
    local c1 = RunService.RenderStepped:Connect(function(dt) table.insert(times, dt) end)
    local c2 = workspace.DescendantAdded:Connect(function(d)
        added += 1
        local key = d.ClassName .. " '" .. string.sub(d.Name, 1, 30) .. "'"
        addedNames[key] = (addedNames[key] or 0) + 1
    end)
    local c3 = workspace.DescendantRemoving:Connect(function() removed += 1 end)
    local mem0 = memoryMb()
    for t = MEASURE_TIME, 1, -1 do
        if not gui.Parent then break end
        out.Text = "측정 중이에요. 렉이 걸리는 상태를 유지해 주세요. (" .. t .. "초)"
        task.wait(1)
    end
    c1:Disconnect() c2:Disconnect() c3:Disconnect()

    local total, spikes = 0, 0
    for _, dt in ipairs(times) do
        total += dt
        if dt > 0.1 then spikes += 1 end
    end
    table.sort(times, function(a, b) return a > b end)
    -- 가장 느린 1% 프레임의 평균
    local n1 = math.max(1, math.floor(#times * 0.01))
    local slow = 0
    for i = 1, math.min(n1, #times) do slow += times[i] end
    return {
        fps = total > 0 and #times / total or 0,
        low = slow > 0 and n1 / slow or 0,
        worst = (times[1] or 0) * 1000,
        spikes = spikes,
        added = added, removed = removed, addedNames = addedNames,
        mem0 = mem0, mem1 = memoryMb(),
    }
end

-- 맵의 물체 세기 + 무거운 모델 찾기
local function scanWorld()
    local c = { total = 0, part = 0, mesh = 0, particle = 0, light = 0, unanchored = 0,
        texture = 0, sound = 0, playing = 0, board = 0, highlight = 0, viewport = 0, motor = 0 }
    local models = {} -- [모델] = 그 안의 파트/효과 수
    local function topModel(d)
        -- workspace 바로 아래 폴더들 안에서 가장 바깥쪽 모델(전시물 단위)
        local found
        local cur = d.Parent
        while cur and cur ~= workspace do
            if cur:IsA("Model") then found = cur end
            cur = cur.Parent
        end
        return found
    end
    for i, d in ipairs(workspace:GetDescendants()) do
        if i % 5000 == 0 then task.wait() end -- 진단 때문에 멈추지 않게
        c.total += 1
        local heavy = false
        if d:IsA("BasePart") then
            c.part += 1
            heavy = true
            if d:IsA("MeshPart") or d:IsA("UnionOperation") then c.mesh += 1 end
            if not d.Anchored then c.unanchored += 1 end
        elseif d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") or d:IsA("Fire") or d:IsA("Smoke") or d:IsA("Sparkles") then
            if safe(function() return d.Enabled end, false) then c.particle += 1 heavy = true end
        elseif d:IsA("Light") then
            if d.Enabled then c.light += 1 end
        elseif d:IsA("Decal") or d:IsA("SurfaceAppearance") then
            c.texture += 1
        elseif d:IsA("Sound") then
            c.sound += 1
            if d.IsPlaying then c.playing += 1 end
        elseif d:IsA("BillboardGui") or d:IsA("SurfaceGui") then
            c.board += 1
        elseif d:IsA("Highlight") then
            c.highlight += 1
        elseif d:IsA("ViewportFrame") then
            c.viewport += 1
        elseif d:IsA("Motor6D") then
            c.motor += 1
        end
        if heavy then
            local m = topModel(d)
            if m then models[m] = (models[m] or 0) + 1 end
        end
    end

    local list = {}
    for m, n in pairs(models) do table.insert(list, { m = m, n = n }) end
    table.sort(list, function(a, b) return a.n > b.n end)

    local tracks = 0
    for _, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("Animator") then
            tracks += #safe(function() return d:GetPlayingAnimationTracks() end, {})
        end
    end
    c.tracks = tracks
    return c, list
end

local function topCounts(map, limit)
    local list = {}
    for k, n in pairs(map) do table.insert(list, { k = k, n = n }) end
    table.sort(list, function(a, b) return a.n > b.n end)
    local res = {}
    for i = 1, math.min(limit, #list) do table.insert(res, list[i]) end
    return res, #list
end

-- 콘솔의 오류/경고를 같은 것끼리 묶기
local function scanLog()
    local errors, warns = {}, {}
    local history = safe(function() return LogService:GetLogHistory() end, nil)
    if not history then return nil end
    for _, e in ipairs(history) do
        local key = string.sub((string.gsub(e.message, "%d+", "#")), 1, 200) -- 숫자만 다른 것은 같은 것으로
        if e.messageType == Enum.MessageType.MessageError then
            errors[key] = (errors[key] or 0) + 1
        elseif e.messageType == Enum.MessageType.MessageWarning then
            warns[key] = (warns[key] or 0) + 1
        end
    end
    return errors, warns
end

---------------------------------------------------------------
-- 실행
---------------------------------------------------------------
local report = ""
local busy = false

local function run()
    if busy then return end
    busy = true
    runBtn.Text = "진단 중..."

    local ok, err = pcall(function()
        local m = measure()
        out.Text = "맵을 분석하는 중..."
        local c, models = scanWorld()
        local errors, warns = scanLog()
        local ping = pingMs()

        local cause, L = {}, {}
        local function add(s) table.insert(L, s) end
        local function why(s) table.insert(cause, "  ! " .. s) end

        -- 판단
        if m.fps < 40 then why(string.format("평균 프레임이 낮음 (%.0f FPS)", m.fps)) end
        if m.spikes >= 3 then why("순간 멈춤이 " .. m.spikes .. "번 있었음 (0.1초 넘게)") end
        if ping > 200 then why(string.format("핑이 높음 (%.0f ms): 화면이 아니라 통신이 느림", ping)) end
        if c.part > 30000 then why("파트가 아주 많음 (" .. c.part .. "개): 전시물이 많아서 무거울 수 있음") end
        if c.particle > 150 then why("켜져 있는 파티클/빔이 많음 (" .. c.particle .. "개): 전시물 이펙트가 원인일 가능성") end
        if c.light > 100 then why("켜져 있는 조명이 많음 (" .. c.light .. "개)") end
        if c.highlight > 20 then why("Highlight가 많음 (" .. c.highlight .. "개)") end
        if c.board > 300 then why("머리 위/벽 글자판(Billboard/SurfaceGui)이 많음 (" .. c.board .. "개)") end
        if c.tracks > 150 then why("동시에 재생 중인 애니메이션이 많음 (" .. c.tracks .. "개)") end
        if c.unanchored > 3000 then why("고정 안 된 파트가 많음 (" .. c.unanchored .. "개): 물리 계산 부담") end
        if m.added > MEASURE_TIME * 300 then why("물체가 계속 새로 생김 (10초에 " .. m.added .. "개)") end
        if m.mem1 - m.mem0 > 100 then why(string.format("10초 동안 메모리가 %.0f MB 늘어남 (오래 있으면 더 느려지거나 튕길 수 있음)", m.mem1 - m.mem0)) end
        if m.mem1 > 3000 then why(string.format("메모리를 많이 씀 (%.0f MB)", m.mem1)) end

        add("=== 렉/오류 진단 (PlaceId " .. game.PlaceId .. ", 서버 " .. #Players:GetPlayers() .. "명) ===")
        add("")
        add("■ 추정 원인")
        if #cause == 0 then
            add("  뚜렷한 원인 없음 (렉이 걸리는 순간에 다시 재 보세요)")
        else
            for _, s in ipairs(cause) do add(s) end
        end
        add("")
        add("[1] 프레임/통신")
        add(string.format("  평균 %.0f FPS / 느린 1%% %.0f FPS / 최악 %.0f ms / 멈춤 %d번", m.fps, m.low, m.worst, m.spikes))
        add(string.format("  핑 %.0f ms / 메모리 %.0f MB (10초 변화 %+.0f MB)", ping, m.mem1, m.mem1 - m.mem0))
        add("")
        add("[2] 맵에 있는 것")
        add("  전체 " .. c.total .. " / 파트 " .. c.part .. " (메시 " .. c.mesh .. ", 고정 안 됨 " .. c.unanchored .. ")")
        add("  파티클·빔 " .. c.particle .. " / 조명 " .. c.light .. " / Highlight " .. c.highlight .. " / ViewportFrame " .. c.viewport)
        add("  글자판 " .. c.board .. " / 그림 " .. c.texture .. " / 소리 " .. c.playing .. "/" .. c.sound .. " 재생 / 애니메이션 " .. c.tracks .. " / 관절 " .. c.motor)
        add("")
        add("[3] 가장 무거운 모델 (파트+켜진 효과 수)")
        for i = 1, math.min(10, #models) do
            local path = safe(function() return models[i].m:GetFullName() end, "?")
            add("  " .. models[i].n .. "  " .. path)
        end
        add("")
        add("[4] 10초 동안 새로 생김 " .. m.added .. " / 사라짐 " .. m.removed)
        for _, it in ipairs((topCounts(m.addedNames, 6))) do add("  " .. it.n .. "  " .. it.k) end
        add("")
        add("[5] 콘솔 오류/경고 (같은 것끼리 묶음, 숫자는 #)")
        if not errors then
            add("  콘솔 기록을 읽을 수 없음")
        else
            local el, en = topCounts(errors, 12)
            local wl, wn = topCounts(warns, 6)
            add("  오류 " .. en .. "종류")
            for _, it in ipairs(el) do add("   ×" .. it.n .. " " .. it.k) end
            add("  경고 " .. wn .. "종류")
            for _, it in ipairs(wl) do add("   ×" .. it.n .. " " .. it.k) end
        end
        report = table.concat(L, "\n")
    end)

    if not ok then report = "진단 실패: " .. tostring(err) end
    if gui.Parent then
        out.Text = report
        runBtn.Text = "▶ 다시 진단"
    end
    print(report)
    busy = false
end

table.insert(conns, runBtn.Activated:Connect(run))

table.insert(conns, copyBtn.Activated:Connect(function()
    if report == "" then return end
    local clip = setclipboard or toclipboard
    if clip then
        pcall(clip, report)
        copyBtn.Text = "✔ 복사됨"
    else
        copyBtn.Text = "콘솔 확인"
    end
    task.delay(1.5, function() if copyBtn.Parent then copyBtn.Text = "📋 복사" end end)
end))

env.MC_LagCheck_Cleanup = function()
    for _, cn in ipairs(conns) do cn:Disconnect() end
    gui:Destroy()
end

table.insert(conns, closeBtn.Activated:Connect(function() env.MC_LagCheck_Cleanup() end))

task.spawn(run)
