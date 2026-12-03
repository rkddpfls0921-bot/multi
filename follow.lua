local Players = game:GetService("Players")
local rs = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Stats = game:GetService("Stats")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

-- 이전에 실행된 텔레포트 스크립트 정리 (중복 실행 방지)
local env = (getgenv and getgenv()) or {}
if env.MC_Teleport_Cleanup then pcall(env.MC_Teleport_Cleanup) end

local parent = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}

---------------------------------------------------------------
-- 설정
---------------------------------------------------------------
local BTN_POS = UDim2.new(1, -160, 0, 270)   -- 버튼 위치 (다른 버튼과 겹치면 여기만 바꾸세요)
local WIN_POS = UDim2.new(1, -370, 0, 270)   -- 창 위치

local distance = 0               -- 대상 뒤 몇 스터드에 도착할지 (창에서 조절)
local DIST_MIN, DIST_MAX, DIST_STEP = 0, 6, 0.5
local PREDICT_AUTO = true        -- true: 내 핑만큼 상대 이동을 예측해서 도착 (움직이는 상대용)
local PREDICT_MAX = 0.25         -- 예측 최대 시간(초)
local FALLBACK_NEAREST = true    -- true: 고른 대상이 죽었거나 로드되지 않으면 가장 가까운 다른 사람에게 이동
local CHECK_DIST = 5             -- 지난 이동 지점에서 (걸어갈 수 있는 거리 + 이 값)보다 벗어나면 되돌려진 것으로 표시

local INTERVALS = { 0.03, 0.05, 0.1, 0.2, 0.3, 0.5 }  -- 반복 이동 간격(초) 선택지
local intervalIdx = 3                                  -- 기본 0.1초 (초당 10회)

---------------------------------------------------------------
-- 상태
---------------------------------------------------------------
local windowOn = false
local lastTarget = nil           -- 고른 대상 (Player)
local lastWasAuto = false        -- true면 가장 가까운 사람을 매번 다시 찾음
local lastOrigin = nil           -- 이동을 시작하기 직전 내 위치 (원위치용)

local repeatCount, rollbackCount, lastRollbackAt = 0, 0, -math.huge
local repLastSet, repLastHrp = nil, nil
local lastRepeatAt, lastStatusAt = 0, 0

-- 창이 열려 있고 대상(또는 자동)이 골라져 있으면 계속 이동 중
local function isActive()
    return windowOn and (lastTarget ~= nil or lastWasAuto)
end

---------------------------------------------------------------
-- UI
---------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_Teleport"
gui.ResetOnSpawn = false
gui.Parent = parent

local btn = Instance.new("TextButton", gui)
btn.Size = UDim2.new(0, 140, 0, 40)
btn.Position = BTN_POS
btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
btn.TextColor3 = Color3.fromRGB(255, 255, 255)
btn.Text = "텔레포트 : OFF"
btn.Font = Enum.Font.SourceSansBold
btn.TextSize = 13

local win = Instance.new("Frame", gui)
win.Size = UDim2.new(0, 200, 0, 322)
win.Position = WIN_POS
win.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
win.BorderSizePixel = 0
win.Visible = false

-- 드래그용 제목 줄 (창 바로 위에 붙어 있음, 눌러서 끌면 창이 이동)
local titleBar = Instance.new("Frame", win)
titleBar.Size = UDim2.new(1, 0, 0, 24)
titleBar.Position = UDim2.new(0, 0, 0, -24)
titleBar.BackgroundColor3 = Color3.fromRGB(22, 22, 22)
titleBar.BorderSizePixel = 0
titleBar.Active = true

local titleText = Instance.new("TextLabel", titleBar)
titleText.Size = UDim2.new(1, 0, 1, 0)
titleText.BackgroundTransparency = 1
titleText.Text = "≡ 텔레포트 (끌어서 이동)"
titleText.TextColor3 = Color3.fromRGB(180, 180, 180)
titleText.TextSize = 11
titleText.Font = Enum.Font.SourceSansBold

local dragging = false
local dragInput, dragStart, startPos

table.insert(conns, titleBar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragInput = input
        dragStart = input.Position
        startPos = win.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
            end
        end)
    end
end))

table.insert(conns, UIS.InputChanged:Connect(function(input)
    if not dragging then return end
    if input == dragInput or input.UserInputType == Enum.UserInputType.MouseMovement then
        local delta = input.Position - dragStart
        local screen = gui.AbsoluteSize
        local ax = screen.X * startPos.X.Scale + startPos.X.Offset + delta.X
        local ay = screen.Y * startPos.Y.Scale + startPos.Y.Offset + delta.Y
        -- 화면 밖으로 완전히 사라지지 않게 제한
        ax = math.clamp(ax, 0, math.max(0, screen.X - 60))
        ay = math.clamp(ay, 24, math.max(24, screen.Y - 30))
        win.Position = UDim2.new(0, ax, 0, ay)
    end
end))

local status = Instance.new("TextLabel", win)
status.Size = UDim2.new(1, -10, 0, 34)
status.Position = UDim2.new(0, 5, 0, 4)
status.BackgroundTransparency = 1
status.TextColor3 = Color3.fromRGB(200, 200, 200)
status.Text = "대상을 누르면 계속 따라붙어요"
status.TextSize = 10
status.Font = Enum.Font.SourceSans
status.TextWrapped = true
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextYAlignment = Enum.TextYAlignment.Top

local function setStatus(text, warn)
    status.Text = text
    status.TextColor3 = warn and Color3.fromRGB(255, 120, 120) or Color3.fromRGB(200, 200, 200)
end

local searchBox = Instance.new("TextBox", win)
searchBox.Size = UDim2.new(1, -10, 0, 26)
searchBox.Position = UDim2.new(0, 5, 0, 40)
searchBox.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
searchBox.TextColor3 = Color3.fromRGB(255, 255, 255)
searchBox.PlaceholderColor3 = Color3.fromRGB(150, 150, 150)
searchBox.PlaceholderText = "플레이어 검색..."
searchBox.Text = ""
searchBox.TextSize = 12
searchBox.Font = Enum.Font.SourceSans
searchBox.ClearTextOnFocus = false

local scroll = Instance.new("ScrollingFrame", win)
scroll.Size = UDim2.new(1, -10, 0, 150)
scroll.Position = UDim2.new(0, 5, 0, 70)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
scroll.ScrollBarThickness = 5

local list = Instance.new("UIListLayout", scroll)
list.SortOrder = Enum.SortOrder.LayoutOrder
list.Padding = UDim.new(0, 3)

table.insert(conns, list:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
    scroll.CanvasSize = UDim2.new(0, 0, 0, list.AbsoluteContentSize.Y + 6)
end))

local function makeBtn(text, color, size, pos, textSize)
    local b = Instance.new("TextButton", win)
    b.Size = size
    b.Position = pos
    b.BackgroundColor3 = color
    b.BorderSizePixel = 0
    b.TextColor3 = Color3.fromRGB(255, 255, 255)
    b.Text = text
    b.Font = Enum.Font.SourceSansBold
    b.TextSize = textSize or 12
    return b
end

local function makeLabel(size, pos)
    local l = Instance.new("TextLabel", win)
    l.Size = size
    l.Position = pos
    l.BackgroundTransparency = 1
    l.TextColor3 = Color3.fromRGB(255, 255, 255)
    l.Font = Enum.Font.SourceSansBold
    l.TextSize = 12
    return l
end

-- 줄 1: [↩ 멈추고 원위치]
local backBtn = makeBtn("↩ 멈추고 원위치로", Color3.fromRGB(50, 50, 90), UDim2.new(1, -10, 0, 26), UDim2.new(0, 5, 0, 226))

-- 줄 2: 도착 거리 [-] [+]
local dMinus = makeBtn("−", Color3.fromRGB(60, 60, 60), UDim2.new(0, 40, 0, 28), UDim2.new(0, 5, 0, 258), 18)
local dPlus = makeBtn("+", Color3.fromRGB(60, 60, 60), UDim2.new(0, 40, 0, 28), UDim2.new(1, -45, 0, 258), 18)
local distLabel = makeLabel(UDim2.new(1, -100, 0, 28), UDim2.new(0, 50, 0, 258))

-- 줄 3: 이동 간격 [-] [+]
local iMinus = makeBtn("−", Color3.fromRGB(60, 60, 60), UDim2.new(0, 40, 0, 28), UDim2.new(0, 5, 0, 290), 18)
local iPlus = makeBtn("+", Color3.fromRGB(60, 60, 60), UDim2.new(0, 40, 0, 28), UDim2.new(1, -45, 0, 290), 18)
local intervalLabel = makeLabel(UDim2.new(1, -100, 0, 28), UDim2.new(0, 50, 0, 290))

local function updateLabels()
    distLabel.Text = string.format("도착 거리 %.1f", distance)
    local v = INTERVALS[intervalIdx]
    intervalLabel.Text = string.format("간격 %.2f초 (초당 %d회)", v, math.floor(1 / v + 0.5))
end
updateLabels()

table.insert(conns, dMinus.Activated:Connect(function()
    distance = math.max(DIST_MIN, distance - DIST_STEP)
    updateLabels()
end))
table.insert(conns, dPlus.Activated:Connect(function()
    distance = math.min(DIST_MAX, distance + DIST_STEP)
    updateLabels()
end))
table.insert(conns, iMinus.Activated:Connect(function()
    intervalIdx = math.max(1, intervalIdx - 1)
    updateLabels()
end))
table.insert(conns, iPlus.Activated:Connect(function()
    intervalIdx = math.min(#INTERVALS, intervalIdx + 1)
    updateLabels()
end))

local function updateMainBtn()
    if windowOn and isActive() then
        btn.Text = "텔레포트 : 이동중"
        btn.BackgroundColor3 = Color3.fromRGB(30, 120, 120)
    elseif windowOn then
        btn.Text = "텔레포트 : ON"
        btn.BackgroundColor3 = Color3.fromRGB(30, 100, 30)
    else
        btn.Text = "텔레포트 : OFF"
        btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
    end
end

---------------------------------------------------------------
-- 대상 찾기 / 텔레포트
---------------------------------------------------------------
local function aliveHrp(plr)
    local c = plr and plr.Character
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    local root = c and c:FindFirstChild("HumanoidRootPart")
    if hum and root and hum.Health > 0 then return root end
    return nil
end

local function nearestHrp(myPos)
    local best, bestDist = nil, math.huge
    for _, pl in ipairs(Players:GetPlayers()) do
        if pl ~= p then
            local r = aliveHrp(pl)
            if r then
                local d = (myPos - r.Position).Magnitude
                if d < bestDist then
                    best, bestDist = r, d
                end
            end
        end
    end
    return best
end

local pingSec, lastPingAt = 0, -math.huge
local function getPing()
    local now = os.clock()
    if now - lastPingAt > 0.5 then
        lastPingAt = now
        local ok, v = pcall(function()
            return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
        end)
        pingSec = (ok and tonumber(v) or 0) / 1000
    end
    return pingSec
end

-- 실제 이동. plr == nil 이면 가장 가까운 사람. 반환: 성공여부, 이름 또는 오류문구, 도착 CFrame, 내 HRP
local function doTeleport(plr)
    local c = p.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum or hum.Health <= 0 then
        return false, "내 캐릭터가 없어요"
    end

    local targetHrp
    local replacedFor = nil   -- 원래 대상 대신 다른 사람에게 갔을 때, 원래 대상 이름
    if plr then
        targetHrp = aliveHrp(plr)
        if not targetHrp then
            if FALLBACK_NEAREST then
                targetHrp = nearestHrp(hrp.Position)
                replacedFor = plr.Name
            end
            if not targetHrp then
                return false, plr.Name .. "님이 죽었거나 아직 로드되지 않았어요"
            end
        end
    else
        targetHrp = nearestHrp(hrp.Position)
        if not targetHrp then
            return false, "이동할 수 있는 대상이 없어요"
        end
    end

    -- 대상 뒤쪽에 도착 + 핑만큼 앞선 예측
    local goal = targetHrp.CFrame * CFrame.new(0, 0, distance)
    if PREDICT_AUTO then
        goal = goal + targetHrp.AssemblyLinearVelocity * math.min(getPing(), PREDICT_MAX)
    end

    hrp.CFrame = goal
    hrp.AssemblyLinearVelocity = Vector3.zero
    hrp.AssemblyAngularVelocity = Vector3.zero

    local owner = Players:GetPlayerFromCharacter(targetHrp.Parent)
    local name = owner and owner.Name or "?"
    if replacedFor then
        name = name .. " (" .. replacedFor .. " 대신)"
    end
    return true, name, goal, hrp
end

---------------------------------------------------------------
-- 반복 이동 (텔레포트를 짧은 간격으로 계속 반복해서 따라붙음)
---------------------------------------------------------------
local function repeatStep()
    if not isActive() then return end
    local now = os.clock()
    local interval = INTERVALS[intervalIdx]
    if now - lastRepeatAt < interval then return end
    lastRepeatAt = now

    -- 롤백 확인: 지난 이동 지점에서 (걸어서 갈 수 있는 거리 + 여유)보다 더 벗어나 있으면 되돌려진 것으로 센다
    local c = p.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    if hrp and hum and repLastSet and repLastHrp == hrp then
        local allowed = CHECK_DIST + hum.WalkSpeed * interval
        if (hrp.Position - repLastSet).Magnitude > allowed then
            rollbackCount += 1
            lastRollbackAt = now
        end
    end

    local ok, info, goal, myHrp = doTeleport(lastTarget)
    if ok then
        repLastSet, repLastHrp = goal.Position, myHrp
        repeatCount += 1
        if now - lastStatusAt > 0.3 then
            lastStatusAt = now
            local recent = now - lastRollbackAt < 2
            setStatus(string.format("따라붙는 중: %s\n이동 %d회 | 롤백 %d회%s",
                info, repeatCount, rollbackCount, recent and " ⚠" or ""), recent)
        end
    else
        repLastSet = nil
        if now - lastStatusAt > 0.3 then
            lastStatusAt = now
            setStatus("대기 중: " .. info, true)
        end
    end
end

local preSim = rs.PreSimulation or rs.Stepped
table.insert(conns, preSim:Connect(repeatStep))

---------------------------------------------------------------
-- 대상 선택 / 멈추기
---------------------------------------------------------------
local refreshList

-- 대상을 고르면 그때부터 계속 이동 (plr == nil 이면 가장 가까운 사람)
local function selectTarget(plr)
    local wasActive = isActive()
    lastTarget = plr
    lastWasAuto = (plr == nil)
    repLastSet, repLastHrp = nil, nil
    lastRepeatAt = 0  -- 바로 이동

    if not wasActive then
        repeatCount, rollbackCount, lastRollbackAt = 0, 0, -math.huge
        local c = p.Character
        local hrp = c and c:FindFirstChild("HumanoidRootPart")
        if hrp then lastOrigin = hrp.CFrame end  -- 이동 시작 직전 위치 저장
    end

    updateMainBtn()
    if refreshList then refreshList() end
end

local function stopAndReturn()
    lastTarget, lastWasAuto = nil, false
    repLastSet, repLastHrp = nil, nil
    local c = p.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    if hrp and lastOrigin then
        hrp.CFrame = lastOrigin
        hrp.AssemblyLinearVelocity = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero
        setStatus("멈추고 원위치로 돌아왔어요")
    else
        setStatus("멈췄어요 (돌아갈 위치가 없어요)")
    end
    updateMainBtn()
    if refreshList then refreshList() end
end

table.insert(conns, backBtn.Activated:Connect(stopAndReturn))

---------------------------------------------------------------
-- 대상 목록
---------------------------------------------------------------
local function addRow(order, text, selected, onClick)
    local b = Instance.new("TextButton", scroll)
    b.Size = UDim2.new(1, 0, 0, 28)
    b.BackgroundColor3 = selected and Color3.fromRGB(30, 100, 30) or Color3.fromRGB(50, 50, 50)
    b.BorderSizePixel = 0
    b.TextColor3 = Color3.fromRGB(255, 255, 255)
    b.Text = text
    b.Font = Enum.Font.SourceSans
    b.TextSize = 12
    b.TextXAlignment = Enum.TextXAlignment.Left
    b.TextTruncate = Enum.TextTruncate.AtEnd
    b.LayoutOrder = order
    b.Activated:Connect(onClick)
end

function refreshList()
    for _, c in ipairs(scroll:GetChildren()) do
        if c:IsA("TextButton") then c:Destroy() end
    end

    addRow(0, "⚡ 가장 가까운 사람", lastWasAuto, function()
        selectTarget(nil)
    end)

    local q = string.lower(searchBox.Text)
    local others = {}
    for _, pl in ipairs(Players:GetPlayers()) do
        if pl ~= p then
            if q == "" or string.find(string.lower(pl.Name), q, 1, true)
                or string.find(string.lower(pl.DisplayName), q, 1, true) then
                table.insert(others, pl)
            end
        end
    end
    table.sort(others, function(a, b) return string.lower(a.Name) < string.lower(b.Name) end)

    for i, pl in ipairs(others) do
        addRow(i, pl.DisplayName .. " (@" .. pl.Name .. ")", (not lastWasAuto) and lastTarget == pl, function()
            selectTarget(pl)
        end)
    end
end

table.insert(conns, searchBox:GetPropertyChangedSignal("Text"):Connect(refreshList))
table.insert(conns, Players.PlayerAdded:Connect(function()
    if windowOn then refreshList() end
end))
table.insert(conns, Players.PlayerRemoving:Connect(function(leaving)
    -- 고른 대상이 게임을 나가면 가장 가까운 사람으로 이어서 따라붙음
    if lastTarget == leaving then
        lastTarget = nil
        lastWasAuto = true
        updateMainBtn()
    end
    if windowOn then task.defer(refreshList) end
end))

---------------------------------------------------------------
-- 켜기 / 끄기 (OFF로 하면 이동을 완전히 멈추고 창을 닫음)
---------------------------------------------------------------
table.insert(conns, btn.Activated:Connect(function()
    windowOn = not windowOn
    win.Visible = windowOn
    if windowOn then
        searchBox.Text = ""
        setStatus("대상을 누르면 계속 따라붙어요")
        refreshList()
    else
        lastTarget, lastWasAuto = nil, false
        repLastSet, repLastHrp = nil, nil
    end
    updateMainBtn()
end))

env.MC_Teleport_Cleanup = function()
    windowOn = false
    lastTarget, lastWasAuto = nil, false
    for _, c in ipairs(conns) do c:Disconnect() end
    gui:Destroy()
end
