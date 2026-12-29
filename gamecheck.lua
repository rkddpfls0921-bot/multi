-- MultiControl 게임 진단 (로더에는 들어가지 않음)
-- 사용법: 게임에서 로더를 실행한 뒤 → 이 파일 실행 → "복사"를 눌러 결과 보내기
-- 게임이나 기능의 값은 바꾸지 않고 확인만 함
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local LogService = game:GetService("LogService")
local HttpService = game:GetService("HttpService")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

local env = (getgenv and getgenv()) or {}
if env.MC_GameCheck_Cleanup then pcall(env.MC_GameCheck_Cleanup) end

local container = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}

---------------------------------------------------------------
-- 화면
---------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "MCCheck_Game" -- MultiControl_ 로 시작하지 않아서 크기 축소/숨기기 영향을 안 받음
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
-- 확인할 스크립트 목록: { 파일, 정리 함수 이름, 화면 이름 }
---------------------------------------------------------------
local SCRIPTS = {
    { "motion.lua", "Motion", "Motion" },
    { "fly.lua", "Fly", "Fly" },
    { "speedjump.lua", "SpeedJump", "SpeedJump" },
    { "bright.lua", "Bright", "Bright" },
    { "follow.lua", "Follow", "Follow" },
    { "noclip.lua", "Noclip", "Noclip" },
    { "airwalk.lua", "AirWalk", "AirWalk" },
    { "batcombo.lua", "BatCombo", "BatCombo" },
    { "drop.lua", "Drop", "Drop", mobileOnly = true },
    { "fling.lua", "Fling", "Fling" },
    { "BringHitbox.lua", "Hitbox", "BringHitbox", pcName = "bringhitbox.lua" },
    { "motionsearch.lua", "MotionSearch", "MotionSearch" },
    { "autochat.lua", "AutoChat", "AutoChat" },
    { "antiafk.lua", "AntiAfk", "AntiAfk" },
    { "respawn.lua", "Respawn", "Respawn" },
    { "antiknock.lua", "AntiKnock", "AntiKnock" },
    { "hideui.lua", "HideUI", "HideUI" },
}

local function findGui(name)
    local full = "MultiControl_" .. name
    local g = container:FindFirstChild(full)
    if not g then
        local pg = p:FindFirstChildOfClass("PlayerGui")
        g = pg and pg:FindFirstChild(full)
    end
    return g
end

-- PC판인지: PC판 버튼에는 "(F)"처럼 단축키가 적혀 있음
local function isPC()
    local g = findGui("Fly")
    if g then
        for _, d in ipairs(g:GetChildren()) do
            if d:IsA("TextButton") and string.find(d.Text, "(", 1, true) then return true end
        end
        return false
    end
    return UIS.KeyboardEnabled and not UIS.TouchEnabled
end

---------------------------------------------------------------
-- 진단 항목
---------------------------------------------------------------
local problems -- 고쳐야 할 것
local notes    -- 참고
local lines

local function add(s) table.insert(lines, s) end
local function problem(s) table.insert(problems, s) end
local function note(s) table.insert(notes, s) end

local function checkExecutor()
    add("[1] 실행기 기능")
    local list = {
        { "getgenv", getgenv, "다시 실행할 때 버튼이 겹칠 수 있음" },
        { "gethui", gethui, "버튼이 게임 UI(PlayerGui)에 만들어짐" },
        { "writefile", writefile, "즐겨찾기/목록/채팅이 저장 안 됨" },
        { "readfile", readfile, "저장한 것을 못 불러옴" },
        { "isfile", isfile, "저장한 것을 못 불러옴" },
        { "setclipboard", setclipboard or toclipboard, "결과 복사 버튼이 안 됨" },
    }
    for _, it in ipairs(list) do
        local ok = type(it[2]) == "function"
        add("  " .. (ok and "O " or "X ") .. it[1])
        if not ok then note(it[1] .. " 없음: " .. it[3]) end
    end
end

local function checkScripts(pc)
    add("")
    add("[2] 스크립트 (" .. (pc and "PC판" or "모바일판") .. ")")
    local base = "https://raw.githubusercontent.com/rkddpfls0921-bot/" .. (pc and "multipc" or "multi") .. "/main/"
    for _, s in ipairs(SCRIPTS) do
        if not (pc and s.mobileOnly) then
            local file = (pc and s.pcName) or s[1]
            local loaded = type(env["MC_" .. s[2] .. "_Cleanup"]) == "function"
            local hasGui = findGui(s[3]) ~= nil

            local fetch = "받기 O"
            local ok, src = pcall(function() return game:HttpGet(base .. file .. "?t=" .. os.time()) end)
            if not ok then
                fetch = "받기 X"
                problem(file .. " 다운로드 실패: " .. tostring(src))
            elseif loadstring then
                local fn, err = loadstring(src) -- 문법만 확인, 실행하지 않음
                if not fn then
                    fetch = "문법 X"
                    problem(file .. " 문법 오류: " .. tostring(err))
                end
            end

            local state = "정상"
            if getgenv then
                if not loaded then
                    state = "실행 안 됨"
                    problem(file .. " 이 실행되지 않음 (로더를 실행했는지, 아래 [5] 오류 확인)")
                elseif not hasGui then
                    state = "버튼 사라짐"
                    problem(file .. " 의 버튼이 없음 (게임이 UI를 지웠을 수 있음)")
                end
            else
                state = hasGui and "버튼 있음" or "버튼 없음"
            end
            add("  " .. file .. ": " .. state .. " / " .. fetch)
        end
    end
end

local function checkGame()
    add("")
    add("[3] 이 게임에서 쓸 수 있는지")
    local c = p.Character
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    if not hum or not hrp then
        add("  캐릭터를 못 찾음")
        problem("캐릭터(Humanoid/HumanoidRootPart)를 못 찾음: 살아 있을 때 다시 진단하세요")
    else
        add("  캐릭터: " .. hum.RigType.Name .. ", 걷기속도 " .. string.format("%.1f", hum.WalkSpeed)
            .. ", 점프 " .. (hum.UseJumpPower and ("파워 " .. string.format("%.1f", hum.JumpPower)) or ("높이 " .. string.format("%.1f", hum.JumpHeight))))
        if not hum:FindFirstChildOfClass("Animator") then
            problem("Animator 없음: 모션검색/모션고정이 안 될 수 있음")
        end
        local animate = c:FindFirstChild("Animate")
        add("  Animate 스크립트: " .. (animate and "있음" or "없음"))
        if not animate then note("Animate 없음: 모션팩은 이 게임에서 적용 안 됨") end
    end

    local chat = "없음"
    pcall(function()
        local TCS = game:GetService("TextChatService")
        if TCS.ChatVersion == Enum.ChatVersion.TextChatService then
            local ch = TCS:FindFirstChild("TextChannels")
            chat = (ch and ch:FindFirstChild("RBXGeneral")) and "새 채팅" or "없음"
        else
            local ev = game:GetService("ReplicatedStorage"):FindFirstChild("DefaultChatSystemChatEvents")
            chat = (ev and ev:FindFirstChild("SayMessageRequest")) and "옛 채팅" or "없음"
        end
    end)
    add("  채팅: " .. chat)
    if chat == "없음" then note("채팅 창구를 못 찾음: 자동채팅이 안 됨") end

    local zones, slaps, bats = 0, {}, {}
    for _, d in ipairs(workspace:GetDescendants()) do
        local n = string.lower(d.Name)
        if n == "safezones" or n == "safe zone" or n == "safezone" then zones += 1 end
    end
    for _, holder in ipairs({ c, p:FindFirstChildOfClass("Backpack") }) do
        for _, t in ipairs(holder:GetChildren()) do
            if t:IsA("Tool") then
                local n = string.lower(t.Name)
                if string.find(n, "slap", 1, true) then table.insert(slaps, t.Name) end
                if string.find(n, "%f[%a]bat%f[%A]") then table.insert(bats, t.Name) end
            end
        end
    end
    add("  안전구역: " .. zones .. "개 / 슬랩: " .. (#slaps > 0 and table.concat(slaps, ", ") or "없음")
        .. " / 배트: " .. (#bats > 0 and table.concat(bats, ", ") or "없음"))
    if zones == 0 then note("안전구역을 못 찾음: 타겟고정이 안전구역 안의 사람도 끌어올 수 있음") end
    if #slaps == 0 then note("가방/손에 slap 도구 없음: 타겟고정 자동 공격은 안 함") end
    if #bats == 0 then note("가방/손에 bat 도구 없음: 연속배트는 작동 안 함") end
end

local function checkScreen()
    add("")
    add("[4] 버튼 위치")
    local cam = workspace.CurrentCamera
    local view = cam and cam.ViewportSize or Vector2.new(0, 0)
    add("  화면 크기: " .. math.floor(view.X) .. " x " .. math.floor(view.Y))
    local buttons = {}
    for _, s in ipairs(SCRIPTS) do
        local g = findGui(s[3])
        if g then
            for _, b in ipairs(g:GetChildren()) do
                if b:IsA("TextButton") and b.Visible then
                    table.insert(buttons, { name = b.Text, pos = b.AbsolutePosition, size = b.AbsoluteSize })
                end
            end
        end
    end
    local bad = 0
    for i, a in ipairs(buttons) do
        -- 상단바 높이만큼 좌표가 어긋날 수 있어 여유를 둠
        if a.pos.X < -2 or a.pos.Y < -60 or a.pos.X + a.size.X > view.X + 2 or a.pos.Y + a.size.Y > view.Y + 2 then
            bad += 1
            problem("화면 밖으로 잘린 버튼: " .. a.name)
        end
        for j = i + 1, #buttons do
            local b = buttons[j]
            local w = math.min(a.pos.X + a.size.X, b.pos.X + b.size.X) - math.max(a.pos.X, b.pos.X)
            local h = math.min(a.pos.Y + a.size.Y, b.pos.Y + b.size.Y) - math.max(a.pos.Y, b.pos.Y)
            if w > 2 and h > 2 then
                bad += 1
                problem("겹친 버튼: " .. a.name .. " ↔ " .. b.name)
            end
        end
    end
    add("  버튼 " .. #buttons .. "개 확인, 잘림/겹침 " .. bad .. "건")
end

local function checkErrors()
    add("")
    add("[5] 콘솔의 스크립트 오류 (실행기로 실행한 코드 것만)")
    local ok, history = pcall(function() return LogService:GetLogHistory() end)
    if not ok then
        add("  콘솔 기록을 읽을 수 없음")
        return
    end
    local found, count = {}, {}
    for _, e in ipairs(history) do
        local m = e.message
        local ours = string.find(m, "[MultiControl]", 1, true) or string.find(m, "[MotionSearch]", 1, true)
            or string.find(m, "[Bright]", 1, true) or string.find(m, "[AntiAfk]", 1, true)
            or (e.messageType == Enum.MessageType.MessageError and string.find(m, '[string "', 1, true))
        if ours then
            local key = string.sub(m, 1, 220)
            if not count[key] then table.insert(found, key) end
            count[key] = (count[key] or 0) + 1
        end
    end
    if #found == 0 then add("  없음") end
    for i = math.max(1, #found - 14), #found do
        add("  - " .. found[i] .. (count[found[i]] > 1 and (" ×" .. count[found[i]]) or ""))
    end
    if #found > 0 then problem("콘솔 오류/경고 " .. #found .. "종류 (아래 [5] 참고)") end
end

local function checkFiles()
    add("")
    add("[6] 저장 파일")
    if not (isfile and readfile) then
        add("  실행기가 파일을 지원하지 않음")
        return
    end
    for _, f in ipairs({ "MultiControl_MotionFavorites.json", "MultiControl_HitboxLists.json", "MultiControl_AutoChat.txt" }) do
        local state = "아직 없음"
        pcall(function()
            if isfile(f) then
                local data = readfile(f)
                state = #data .. "바이트"
                if string.sub(f, -5) == ".json" then
                    local ok = pcall(function() HttpService:JSONDecode(data) end)
                    if not ok then
                        state = "손상됨"
                        problem(f .. " 파일이 손상됨: 지우면 새로 만들어짐")
                    end
                end
            end
        end)
        add("  " .. f .. ": " .. state)
    end
end

local function checkFps()
    add("")
    add("[7] 성능 (3초 측정)")
    local frames, total, worst = 0, 0, 0
    local c = RunService.RenderStepped:Connect(function(dt)
        frames += 1
        total += dt
        worst = math.max(worst, dt)
    end)
    task.wait(3)
    c:Disconnect()
    local fps = total > 0 and frames / total or 0
    add(string.format("  평균 %.0f FPS / 가장 길게 끊긴 시간 %.0f ms", fps, worst * 1000))
    if fps < 30 then problem(string.format("프레임이 낮음 (%.0f FPS): 기능을 하나씩 끄며 다시 재 보세요", fps)) end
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
    out.Text = "진단 중이에요. 10초쯤 기다려 주세요."
    problems, notes, lines = {}, {}, {}
    local pc = isPC()
    for _, step in ipairs({ checkExecutor, function() checkScripts(pc) end, checkGame, checkScreen, checkErrors, checkFiles, checkFps }) do
        local ok, err = pcall(step)
        if not ok then add("  (이 항목 확인 실패: " .. tostring(err) .. ")") end
    end

    local head = { "=== MultiControl 게임 진단 (PlaceId " .. game.PlaceId .. ") ===", "", "■ 고칠 것 " .. #problems .. "건" }
    for _, s in ipairs(problems) do table.insert(head, "  ! " .. s) end
    if #problems == 0 then table.insert(head, "  없음") end
    table.insert(head, "")
    table.insert(head, "■ 참고 " .. #notes .. "건")
    for _, s in ipairs(notes) do table.insert(head, "  · " .. s) end
    table.insert(head, "")

    report = table.concat(head, "\n") .. "\n" .. table.concat(lines, "\n")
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

env.MC_GameCheck_Cleanup = function()
    for _, cn in ipairs(conns) do cn:Disconnect() end
    gui:Destroy()
end

table.insert(conns, closeBtn.Activated:Connect(function() env.MC_GameCheck_Cleanup() end))

task.spawn(run)
