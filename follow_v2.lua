local Players = game:GetService("Players")
local rs = game:GetService("RunService")
local Stats = game:GetService("Stats")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

-- 이전에 실행된 추적 스크립트 정리 (중복 실행 방지)
local env = (getgenv and getgenv()) or {}
if env.MC_Follow_Cleanup then pcall(env.MC_Follow_Cleanup) end

local parent = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}

---------------------------------------------------------------
-- 설정
---------------------------------------------------------------
local distance = 0               -- 상대 뒤 몇 스터드에 붙을지 (창에서 조절)
local DIST_MIN, DIST_MAX, DIST_STEP = 0, 6, 0.5
local PREDICT_AUTO = true        -- true: 내 핑만큼 상대 이동을 예측해서 앞서 붙음
local PREDICT_MAX = 0.25         -- 예측 최대 시간(초)
local ROLLBACK_DIST = 3          -- 내가 맞춘 위치에서 이 거리(스터드) 넘게 벗어나면 롤백으로 표시
local FALLBACK_NEAREST = false   -- true: 고른 대상이 없을 때(죽음/로딩 중) 가장 가까운 사람으로 대신 따라감

---------------------------------------------------------------
-- 상태
---------------------------------------------------------------
local followOn = false
local selectedTarget = nil       -- nil이면 자동(가장 가까운 사람)
local rollbackCount, lastRollbackAt = 0, -math.huge
local lastSetPos, lastSetHrp = nil, nil
local lastStatusAt = 0

---------------------------------------------------------------
-- UI
---------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_Follow"
gui.ResetOnSpawn = false
gui.Parent = parent

local btn = Instance.new("TextButton", gui)
btn.Size = UDim2.new(0, 140, 0, 40)
btn.Position = UDim2.new(1, -160, 0, 270)
btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
btn.TextColor3 = Color3.fromRGB(255, 255, 255)
btn.Text = "플레이어추적 : OFF"
btn.Font = Enum.Font.SourceSansBold
btn.TextSize = 13

local win = Instance.new("Frame", gui)
win.Size = UDim2.new(0, 200, 0, 298)
win.Position = UDim2.new(1, -370, 0, 270)
win.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
win.BorderSizePixel = 0
win.Visible = false

local status = Instance.new("TextLabel", win)
status.Size = UDim2.new(1, -10, 0, 34)
status.Position = UDim2.new(0, 5, 0, 4)
status.BackgroundTransparency = 1
status.TextColor3 = Color3.fromRGB(200, 200, 200)
status.Text = "추적 대기 중"
status.TextSize = 10
status.Font = Enum.Font.SourceSans
status.TextWrapped = true
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextYAlignment = Enum.TextYAlignment.Top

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
scroll.Size = UDim2.new(1, -10, 0, 186)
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

-- 거리 조절: [-]  거리 0.0  [+]
local minusBtn = Instance.new("TextButton", win)
minusBtn.Size = UDim2.new(0, 40, 0, 30)
minusBtn.Position = UDim2.new(0, 5, 1, -35)
minusBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
minusBtn.BorderSizePixel = 0
minusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
minusBtn.Text = "−"
minusBtn.Font = Enum.Font.SourceSansBold
minusBtn.TextSize = 18

local plusBtn = Instance.new("TextButton", win)
plusBtn.Size = UDim2.new(0, 40, 0, 30)
plusBtn.Position = UDim2.new(1, -45, 1, -35)
plusBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
plusBtn.BorderSizePixel = 0
plusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
plusBtn.Text = "+"
plusBtn.Font = Enum.Font.SourceSansBold
plusBtn.TextSize = 18

local distLabel = Instance.new("TextLabel", win)
distLabel.Size = UDim2.new(1, -100, 0, 30)
distLabel.Position = UDim2.new(0, 50, 1, -35)
distLabel.BackgroundTransparency = 1
distLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
distLabel.Font = Enum.Font.SourceSansBold
distLabel.TextSize = 13

local function updateDistLabel()
    distLabel.Text = string.format("거리 %.1f", distance)
end
updateDistLabel()

table.insert(conns, minusBtn.Activated:Connect(function()
    distance = math.max(DIST_MIN, distance - DIST_STEP)
    updateDistLabel()
end))
table.insert(conns, plusBtn.Activated:Connect(function()
    distance = math.min(DIST_MAX, distance + DIST_STEP)
    updateDistLabel()
end))

---------------------------------------------------------------
-- 대상 목록
---------------------------------------------------------------
local function aliveHrp(plr)
    local c = plr and plr.Character
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    local root = c and c:FindFirstChild("HumanoidRootPart")
    if hum and root and hum.Health > 0 then return root end
    return nil
end

local refreshList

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

    addRow(0, "● 자동 (가장 가까운 사람)", selectedTarget == nil, function()
        selectedTarget = nil
        refreshList()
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
        addRow(i, pl.DisplayName .. " (@" .. pl.Name .. ")", selectedTarget == pl, function()
            selectedTarget = (selectedTarget == pl) and nil or pl
            refreshList()
        end)
    end
end

table.insert(conns, searchBox:GetPropertyChangedSignal("Text"):Connect(refreshList))
table.insert(conns, Players.PlayerAdded:Connect(function()
    if followOn then refreshList() end
end))
table.insert(conns, Players.PlayerRemoving:Connect(function(leaving)
    if selectedTarget == leaving then selectedTarget = nil end
    if followOn then task.defer(refreshList) end
end))

---------------------------------------------------------------
-- 켜기 / 끄기
---------------------------------------------------------------
table.insert(conns, btn.Activated:Connect(function()
    followOn = not followOn
    btn.Text = followOn and "플레이어추적 : ON" or "플레이어추적 : OFF"
    btn.BackgroundColor3 = followOn and Color3.fromRGB(30, 100, 30) or Color3.fromRGB(45, 45, 45)
    win.Visible = followOn
    if followOn then
        rollbackCount, lastRollbackAt = 0, -math.huge
        lastSetPos, lastSetHrp = nil, nil
        searchBox.Text = ""
        refreshList()
    end
end))

---------------------------------------------------------------
-- 추적 본체
---------------------------------------------------------------
local pingSec, lastPingAt = 0, 0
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

local function setStatus(text, warn)
    local now = os.clock()
    if now - lastStatusAt < 0.25 then return end
    lastStatusAt = now
    status.Text = text
    status.TextColor3 = warn and Color3.fromRGB(255, 120, 120) or Color3.fromRGB(200, 200, 200)
end

local function followStep()
    if not followOn then return end

    local c = p.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum or hum.Health <= 0 then
        lastSetPos = nil
        return
    end

    -- 따라갈 대상 정하기
    local targetHrp
    if selectedTarget then
        targetHrp = aliveHrp(selectedTarget)
        if not targetHrp and FALLBACK_NEAREST then
            targetHrp = nearestHrp(hrp.Position)
        end
    else
        targetHrp = nearestHrp(hrp.Position)
    end

    if not targetHrp then
        lastSetPos = nil
        local who = selectedTarget and selectedTarget.Name or "자동"
        setStatus("대상 대기 중 (" .. who .. ": 죽었거나 아직 로드되지 않음)")
        return
    end

    -- 롤백 감지: 지난번에 내가 맞춘 위치에서 크게 벗어나 있으면 서버가 되돌린 것으로 센다
    if lastSetPos and lastSetHrp == hrp then
        if (hrp.Position - lastSetPos).Magnitude > ROLLBACK_DIST then
            rollbackCount += 1
            lastRollbackAt = os.clock()
        end
    end
    lastSetHrp = hrp

    -- 상대 뒤쪽 위치 + 핑만큼 앞선 예측
    local goal = targetHrp.CFrame * CFrame.new(0, 0, distance)
    local lead = 0
    if PREDICT_AUTO then
        lead = math.min(getPing(), PREDICT_MAX)
        goal = goal + targetHrp.AssemblyLinearVelocity * lead
    end

    hrp.CFrame = goal
    hrp.AssemblyLinearVelocity = Vector3.zero
    hrp.AssemblyAngularVelocity = Vector3.zero
    lastSetPos = goal.Position

    local recent = os.clock() - lastRollbackAt < 2
    local owner = Players:GetPlayerFromCharacter(targetHrp.Parent)
    setStatus(string.format("추적: %s\n롤백 %d회%s | 상대속도 %d | 핑 %dms | 예측 %.2fs",
        owner and owner.Name or "?",
        rollbackCount, recent and " ⚠" or "",
        math.floor(targetHrp.AssemblyLinearVelocity.Magnitude),
        math.floor(getPing() * 1000), lead), recent)
end

-- 화면 갱신 직전(보이는 위치)과 물리 계산 직전(실제 위치) 두 번 맞춤
table.insert(conns, rs.RenderStepped:Connect(followStep))
local preSim = rs.PreSimulation or rs.Stepped
table.insert(conns, preSim:Connect(followStep))

env.MC_Follow_Cleanup = function()
    followOn = false
    for _, c in ipairs(conns) do c:Disconnect() end
    gui:Destroy()
end
