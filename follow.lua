local Players = game:GetService("Players")
local rs = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

-- 이전에 실행된 궤도 스크립트 정리 (중복 실행 방지)
local env = (getgenv and getgenv()) or {}
if env.MC_Orbit_Cleanup then pcall(env.MC_Orbit_Cleanup) end

local parent = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}

---------------------------------------------------------------
-- 설정
---------------------------------------------------------------
local BTN_POS = UDim2.new(1, -160, 0, 270)   -- 버튼 위치 (다른 버튼과 겹치면 여기만 바꾸세요)
local WIN_POS = UDim2.new(1, -370, 0, 270)   -- 창 위치

local radius = 4                             -- 상대 중심에서 몇 스터드 안에서 움직일지 (기본값, 창에서 조절 가능)
local R_MIN, R_MAX, R_STEP = 1, 4, 1          -- 반경 조절 범위: 최소 1 ~ 최대 4
local SPEEDS = { -240, -120, -60, 0, 60, 120, 240 }  -- 자동 회전 속도 (도/초). 0이면 회전 없이 직접 움직임
local speedIdx = 4                                    -- 기본 0 (직접 움직이기)
local FALLBACK_NEAREST = true    -- true: 고른 대상이 죽었거나 로드되지 않으면 가장 가까운 다른 사람 주변으로 이동
local FACE_TARGET = false        -- true: 항상 상대 쪽을 바라봄
local JUMP_DETECT = 6            -- 한 프레임에 이 거리(스터드) 넘게 갑자기 밀려나면 되돌림으로 표시

---------------------------------------------------------------
-- 상태
---------------------------------------------------------------
local windowOn = false
local selected = nil             -- 고른 대상 (Player)
local autoMode = false           -- true면 가장 가까운 사람을 중심으로 삼음

local offset = Vector3.zero      -- 상대 중심에서 내 위치까지의 거리/방향 (월드 좌표)
local lastSetPos, lastSetHrp, lastTargetHrp = nil, nil, nil
local lastStepAt = os.clock()
local rollbackCount, lastRollbackAt = 0, -math.huge
local lastStatusAt = 0

local function isActive()
    return windowOn and (selected ~= nil or autoMode)
end

---------------------------------------------------------------
-- UI
---------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_Orbit"
gui.ResetOnSpawn = false
gui.Parent = parent

local btn = Instance.new("TextButton", gui)
btn.Size = UDim2.new(0, 140, 0, 40)
btn.Position = BTN_POS
btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
btn.TextColor3 = Color3.fromRGB(255, 255, 255)
btn.Text = "궤도이동 : OFF"
btn.Font = Enum.Font.SourceSansBold
btn.TextSize = 13

local win = Instance.new("Frame", gui)
win.Size = UDim2.new(0, 200, 0, 316)
win.Position = WIN_POS
win.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
win.BorderSizePixel = 0
win.Visible = false
win.Active = true

-- 드래그용 제목 줄 (창 맨 위, 눌러서 끌면 창이 이동 / 창 빈 곳을 끌어도 이동)
local titleBar = Instance.new("Frame", win)
titleBar.Size = UDim2.new(1, 0, 0, 24)
titleBar.Position = UDim2.new(0, 0, 0, 0)
titleBar.BackgroundColor3 = Color3.fromRGB(22, 22, 22)
titleBar.BorderSizePixel = 0
titleBar.Active = true

local titleText = Instance.new("TextLabel", titleBar)
titleText.Size = UDim2.new(1, 0, 1, 0)
titleText.BackgroundTransparency = 1
titleText.Text = "≡ 궤도이동 (끌어서 이동)"
titleText.TextColor3 = Color3.fromRGB(180, 180, 180)
titleText.TextSize = 11
titleText.Font = Enum.Font.SourceSansBold

local dragging = false
local dragInput, dragStart, startPos
local dragMoved = false

local function beginDrag(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragMoved = false
        dragInput = input
        dragStart = input.Position
        startPos = win.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
            end
        end)
    end
end

table.insert(conns, titleBar.InputBegan:Connect(beginDrag))
table.insert(conns, win.InputBegan:Connect(beginDrag))

table.insert(conns, UIS.InputChanged:Connect(function(input)
    if not dragging then return end
    if input == dragInput or input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch then
        local delta = input.Position - dragStart
        if not dragMoved then
            if delta.Magnitude < 6 then return end
            dragMoved = true
        end
        local screen = gui.AbsoluteSize
        local ax = screen.X * startPos.X.Scale + startPos.X.Offset + delta.X
        local ay = screen.Y * startPos.Y.Scale + startPos.Y.Offset + delta.Y
        ax = math.clamp(ax, 0, math.max(0, screen.X - 60))
        ay = math.clamp(ay, 0, math.max(0, screen.Y - 30))
        win.Position = UDim2.new(0, ax, 0, ay)
    end
end))

table.insert(conns, UIS.InputEnded:Connect(function(input)
    if input == dragInput then dragging = false end
end))

local status = Instance.new("TextLabel", win)
status.Size = UDim2.new(1, -10, 0, 34)
status.Position = UDim2.new(0, 5, 0, 28)
status.BackgroundTransparency = 1
status.TextColor3 = Color3.fromRGB(200, 200, 200)
status.Text = "중심이 될 대상을 누르세요"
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
searchBox.Position = UDim2.new(0, 5, 0, 64)
searchBox.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
searchBox.TextColor3 = Color3.fromRGB(255, 255, 255)
searchBox.PlaceholderColor3 = Color3.fromRGB(150, 150, 150)
searchBox.PlaceholderText = "플레이어 검색..."
searchBox.Text = ""
searchBox.TextSize = 12
searchBox.Font = Enum.Font.SourceSans
searchBox.ClearTextOnFocus = false

local scroll = Instance.new("ScrollingFrame", win)
scroll.Size = UDim2.new(1, -10, 0, 116)
scroll.Position = UDim2.new(0, 5, 0, 94)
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

-- 줄 1: [■ 해제]
local releaseBtn = makeBtn("■ 해제 (궤도 멈추기)", Color3.fromRGB(90, 40, 40), UDim2.new(1, -10, 0, 26), UDim2.new(0, 5, 0, 214))

-- 줄 2: 반경 [-] [+]
local rMinus = makeBtn("−", Color3.fromRGB(60, 60, 60), UDim2.new(0, 40, 0, 28), UDim2.new(0, 5, 0, 246), 18)
local rPlus = makeBtn("+", Color3.fromRGB(60, 60, 60), UDim2.new(0, 40, 0, 28), UDim2.new(1, -45, 0, 246), 18)
local radiusLabel = makeLabel(UDim2.new(1, -100, 0, 28), UDim2.new(0, 50, 0, 246))

-- 줄 3: 자동 회전 [-] [+]
local sMinus = makeBtn("−", Color3.fromRGB(60, 60, 60), UDim2.new(0, 40, 0, 28), UDim2.new(0, 5, 0, 280), 18)
local sPlus = makeBtn("+", Color3.fromRGB(60, 60, 60), UDim2.new(0, 40, 0, 28), UDim2.new(1, -45, 0, 280), 18)
local speedLabel = makeLabel(UDim2.new(1, -100, 0, 28), UDim2.new(0, 50, 0, 280))

local function updateLabels()
    radiusLabel.Text = string.format("반경 %d 스터드", radius)
    local sp = SPEEDS[speedIdx]
    if sp == 0 then
        speedLabel.Text = "회전 없음 (직접 이동)"
    else
        speedLabel.Text = string.format("자동 회전 %s%d°/초", sp > 0 and "+" or "-", math.abs(sp))
    end
end
updateLabels()

table.insert(conns, rMinus.Activated:Connect(function()
    radius = math.max(R_MIN, radius - R_STEP)
    updateLabels()
end))
table.insert(conns, rPlus.Activated:Connect(function()
    radius = math.min(R_MAX, radius + R_STEP)
    updateLabels()
end))
table.insert(conns, sMinus.Activated:Connect(function()
    speedIdx = math.max(1, speedIdx - 1)
    updateLabels()
end))
table.insert(conns, sPlus.Activated:Connect(function()
    speedIdx = math.min(#SPEEDS, speedIdx + 1)
    updateLabels()
end))

local function updateMainBtn()
    if windowOn and isActive() then
        btn.Text = "궤도이동 : 진행중"
        btn.BackgroundColor3 = Color3.fromRGB(30, 120, 120)
    elseif windowOn then
        btn.Text = "궤도이동 : ON"
        btn.BackgroundColor3 = Color3.fromRGB(30, 100, 30)
    else
        btn.Text = "궤도이동 : OFF"
        btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
    end
end

---------------------------------------------------------------
-- 대상 찾기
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

---------------------------------------------------------------
-- 궤도 이동 본체
-- 상대 위치를 중심으로, 내가 움직인 만큼(offset)을 더해 가며 반경 안에 가둠.
-- 그래서 상대가 움직여도 같이 따라오고, 반경 안에서는 내가 자유롭게 움직일 수 있음.
---------------------------------------------------------------
local function orbitStep(a, b)
    if not isActive() then return end

    local now = os.clock()
    local dt = math.min(now - lastStepAt, 0.1)
    lastStepAt = now

    local c = p.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum or hum.Health <= 0 then
        lastSetPos = nil
        return
    end

    -- 중심이 될 대상 정하기
    local targetHrp, replacedFor
    if selected then
        targetHrp = aliveHrp(selected)
        if not targetHrp and FALLBACK_NEAREST then
            targetHrp = nearestHrp(hrp.Position)
            replacedFor = selected.Name
        end
    else
        targetHrp = nearestHrp(hrp.Position)
    end

    if not targetHrp then
        lastSetPos, lastTargetHrp = nil, nil
        if now - lastStatusAt > 0.3 then
            lastStatusAt = now
            setStatus("대기 중: 대상이 죽었거나 아직 로드되지 않았어요", true)
        end
        return
    end

    local tpos = targetHrp.Position

    if targetHrp ~= lastTargetHrp or lastSetHrp ~= hrp or not lastSetPos then
        -- 새 대상: 지금 내 위치를 기준으로 시작 (반경 밖이면 아래에서 안쪽으로 당겨짐)
        offset = hrp.Position - tpos
        lastTargetHrp = targetHrp
    else
        -- 지난번에 내가 맞춘 위치에서 그동안 움직인 만큼을 더함 (걷기, 점프, 낙하 등)
        local disp = hrp.Position - lastSetPos
        if disp.Magnitude > JUMP_DETECT then
            rollbackCount += 1
            lastRollbackAt = now
        end
        offset = offset + disp
    end

    -- 자동 회전 (행성처럼 상대 주위를 돎)
    local speed = SPEEDS[speedIdx]
    if speed ~= 0 then
        offset = CFrame.Angles(0, math.rad(speed) * dt, 0) * offset
    end

    -- 반경 제한
    if offset.Magnitude > radius then
        offset = offset.Unit * radius
    end

    local goalPos = tpos + offset
    if FACE_TARGET then
        hrp.CFrame = CFrame.lookAt(goalPos, Vector3.new(tpos.X, goalPos.Y, tpos.Z))
    else
        hrp.CFrame = CFrame.new(goalPos) * (hrp.CFrame - hrp.CFrame.Position)
    end
    lastSetPos, lastSetHrp = goalPos, hrp

    if now - lastStatusAt > 0.25 then
        lastStatusAt = now
        local owner = Players:GetPlayerFromCharacter(targetHrp.Parent)
        local name = owner and owner.Name or "?"
        if replacedFor then name = name .. " (" .. replacedFor .. " 대신)" end
        local recent = now - lastRollbackAt < 2
        setStatus(string.format("궤도: %s\n거리 %.1f / 반경 %d | 되돌림 %d회%s",
            name, offset.Magnitude, radius, rollbackCount, recent and " ⚠" or ""), recent)
    end
end

local preSim = rs.PreSimulation or rs.Stepped
table.insert(conns, preSim:Connect(orbitStep))

---------------------------------------------------------------
-- 대상 선택 / 해제
---------------------------------------------------------------
local refreshList

local function selectTarget(plr)  -- plr == nil 이면 가장 가까운 사람
    selected = plr
    autoMode = (plr == nil)
    lastSetPos, lastTargetHrp = nil, nil
    rollbackCount, lastRollbackAt = 0, -math.huge
    updateMainBtn()
    if refreshList then refreshList() end
end

local function release()
    selected, autoMode = nil, false
    lastSetPos, lastTargetHrp = nil, nil
    setStatus("궤도를 멈췄어요 (대상을 다시 누르면 시작)")
    updateMainBtn()
    if refreshList then refreshList() end
end

table.insert(conns, releaseBtn.Activated:Connect(release))

---------------------------------------------------------------
-- 대상 목록
---------------------------------------------------------------
local function addRow(order, text, isSelected, onClick)
    local b = Instance.new("TextButton", scroll)
    b.Size = UDim2.new(1, 0, 0, 28)
    b.BackgroundColor3 = isSelected and Color3.fromRGB(30, 100, 30) or Color3.fromRGB(50, 50, 50)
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

    addRow(0, "⚡ 가장 가까운 사람", autoMode, function()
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
    table.sort(others, function(x, y) return string.lower(x.Name) < string.lower(y.Name) end)

    for i, pl in ipairs(others) do
        addRow(i, pl.DisplayName .. " (@" .. pl.Name .. ")", (not autoMode) and selected == pl, function()
            selectTarget(pl)
        end)
    end
end

table.insert(conns, searchBox:GetPropertyChangedSignal("Text"):Connect(refreshList))
table.insert(conns, Players.PlayerAdded:Connect(function()
    if windowOn then refreshList() end
end))
table.insert(conns, Players.PlayerRemoving:Connect(function(leaving)
    -- 고른 대상이 게임을 나가면 가장 가까운 사람 주위로 이어서 이동
    if selected == leaving then
        selected = nil
        autoMode = true
        lastSetPos, lastTargetHrp = nil, nil
        updateMainBtn()
    end
    if windowOn then task.defer(refreshList) end
end))

---------------------------------------------------------------
-- 켜기 / 끄기 (OFF로 하면 궤도를 완전히 멈추고 창을 닫음)
---------------------------------------------------------------
table.insert(conns, btn.Activated:Connect(function()
    windowOn = not windowOn
    win.Visible = windowOn
    if windowOn then
        searchBox.Text = ""
        setStatus("중심이 될 대상을 누르세요")
        refreshList()
    else
        selected, autoMode = nil, false
        lastSetPos, lastTargetHrp = nil, nil
    end
    updateMainBtn()
end))

env.MC_Orbit_Cleanup = function()
    windowOn = false
    selected, autoMode = nil, false
    for _, c in ipairs(conns) do c:Disconnect() end
    gui:Destroy()
end
