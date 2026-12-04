local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local rs = game:GetService("RunService")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

local env = (getgenv and getgenv()) or {}
if env.MC_Follow_Cleanup then pcall(env.MC_Follow_Cleanup) end

local parent = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}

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

---------------------------------------------------------------
-- 선택 창 (드래그 이동 + 크롬 스타일 상단 탭)
---------------------------------------------------------------
local followWf = Instance.new("Frame", gui)
followWf.Size = UDim2.new(0, 200, 0, 295)
followWf.Position = UDim2.new(1, -370, 0, 270)
followWf.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
followWf.BorderSizePixel = 0
followWf.Visible = false

-- 드래그용 제목 줄
local titleBar = Instance.new("Frame", followWf)
titleBar.Size = UDim2.new(1, 0, 0, 24)
titleBar.BackgroundColor3 = Color3.fromRGB(22, 22, 22)
titleBar.BorderSizePixel = 0
titleBar.Active = true

local wfTitle = Instance.new("TextLabel", titleBar)
wfTitle.Size = UDim2.new(1, 0, 1, 0)
wfTitle.BackgroundTransparency = 1
wfTitle.Text = "≡ 플레이어추적 (드래그 이동)"
wfTitle.TextColor3 = Color3.fromRGB(180, 180, 180)
wfTitle.TextSize = 11
wfTitle.Font = Enum.Font.SourceSansBold

local dragging = false
local dragInput, dragStart, startPos

table.insert(conns, titleBar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch
        or input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = true
        dragInput = input
        dragStart = input.Position
        startPos = followWf.Position
        local c
        c = input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
                dragInput = nil
                c:Disconnect()
            end
        end)
    end
end))

table.insert(conns, UIS.InputChanged:Connect(function(input)
    if not dragging then return end
    if input == dragInput
        or (dragInput and dragInput.UserInputType == Enum.UserInputType.MouseButton1
            and input.UserInputType == Enum.UserInputType.MouseMovement) then
        local delta = input.Position - dragStart
        followWf.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + delta.X,
            startPos.Y.Scale, startPos.Y.Offset + delta.Y
        )
    end
end))

-- 크롬 스타일 상단 탭
local tabContainer = Instance.new("Frame", followWf)
tabContainer.Size = UDim2.new(1, 0, 0, 30)
tabContainer.Position = UDim2.new(0, 0, 0, 24)
tabContainer.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
tabContainer.BorderSizePixel = 0

local targetTabBtn = Instance.new("TextButton", tabContainer)
targetTabBtn.Size = UDim2.new(0.5, 0, 1, 0)
targetTabBtn.BorderSizePixel = 0
targetTabBtn.Text = "🎯 대상"
targetTabBtn.Font = Enum.Font.SourceSansBold
targetTabBtn.TextSize = 12

local distTabBtn = Instance.new("TextButton", tabContainer)
distTabBtn.Size = UDim2.new(0.5, 0, 1, 0)
distTabBtn.Position = UDim2.new(0.5, 0, 0, 0)
distTabBtn.BorderSizePixel = 0
distTabBtn.Text = "📏 거리"
distTabBtn.Font = Enum.Font.SourceSansBold
distTabBtn.TextSize = 12

-- 탭 내용 영역
local targetPage = Instance.new("Frame", followWf)
targetPage.Size = UDim2.new(1, 0, 1, -54)
targetPage.Position = UDim2.new(0, 0, 0, 54)
targetPage.BackgroundTransparency = 1

local distPage = Instance.new("Frame", followWf)
distPage.Size = UDim2.new(1, 0, 1, -54)
distPage.Position = UDim2.new(0, 0, 0, 54)
distPage.BackgroundTransparency = 1
distPage.Visible = false

---------------------------------------------------------------
-- [대상 탭] 검색창 + 목록
---------------------------------------------------------------
local searchBox = Instance.new("TextBox", targetPage)
searchBox.Size = UDim2.new(1, -10, 0, 28)
searchBox.Position = UDim2.new(0, 5, 0, 5)
searchBox.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
searchBox.TextColor3 = Color3.fromRGB(255, 255, 255)
searchBox.PlaceholderColor3 = Color3.fromRGB(150, 150, 150)
searchBox.PlaceholderText = "유저 검색 (이름 입력)..."
searchBox.Text = ""
searchBox.TextSize = 12
searchBox.Font = Enum.Font.SourceSans
searchBox.ClearTextOnFocus = false

local scroll = Instance.new("ScrollingFrame", targetPage)
scroll.Size = UDim2.new(1, -10, 1, -43)
scroll.Position = UDim2.new(0, 5, 0, 38)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
scroll.ScrollBarThickness = 5

local uiList = Instance.new("UIListLayout", scroll)
uiList.SortOrder = Enum.SortOrder.LayoutOrder
uiList.Padding = UDim.new(0, 4)

table.insert(conns, uiList:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
    scroll.CanvasSize = UDim2.new(0, 0, 0, uiList.AbsoluteContentSize.Y + 10)
end))

local followOn = false
local selectedTarget = nil
local followDistance = 0

-- 추적 설정
local FOLLOW_SMOOTH = 0.35 -- 붙는 부드러움 (0~1). 낮을수록 부드럽게 천천히, 1이면 즉시 붙음
local SNAP_DIST = 15      -- 상대와 이 거리(스터드)보다 멀어지면 부드럽게 말고 바로 따라잡음
local FACE_TARGET = true  -- true: 항상 상대를 바라봄
local CHASE_UNLOADED = true   -- true: 고른 대상이 멀어서 로드되지 않으면, 마지막으로 본 위치 근처로 가서 다시 로드되게 함
local CHASE_TIMEOUT = 8       -- 대상을 놓친 뒤 이 시간(초) 안에 못 찾으면 포기하고 가장 가까운 사람을 따라감
local lastKnown = setmetatable({}, { __mode = "k" })  -- [Player] = {pos, vel, at} 마지막으로 본 위치
local lastStreamReq = 0
local lastFollowAt = os.clock()
local ROLLBACK_DIST = 3   -- 내가 맞춘 위치에서 이 거리(스터드) 넘게 튕겨 나가 있으면 롤백으로 판단

local Stats = game:GetService("Stats")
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

-- 롤백 감지 상태
local rollbackCount, lastRollbackAt = 0, -math.huge
local lastSetPos, lastSetHrp = nil, nil
local lastLabelAt = 0

-- 추적 상태 표시 (추적 창 바로 아래, 창을 드래그하면 같이 움직임)
local infoLabel = Instance.new("TextLabel", followWf)
infoLabel.Size = UDim2.new(1, 0, 0, 30)
infoLabel.Position = UDim2.new(0, 0, 1, 4)
infoLabel.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
infoLabel.BackgroundTransparency = 0.3
infoLabel.BorderSizePixel = 0
infoLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
infoLabel.Text = ""
infoLabel.TextSize = 10
infoLabel.Font = Enum.Font.SourceSans
infoLabel.TextWrapped = true
infoLabel.Visible = false

local refreshFollowList
refreshFollowList = function()
    for _, child in ipairs(scroll:GetChildren()) do
        if child:IsA("TextButton") then child:Destroy() end
    end

    local autoBtn = Instance.new("TextButton", scroll)
    autoBtn.Size = UDim2.new(1, 0, 0, 32)
    autoBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 70)
    autoBtn.BorderSizePixel = 0
    autoBtn.TextSize = 12
    autoBtn.Font = Enum.Font.SourceSansBold
    autoBtn.LayoutOrder = 0
    if selectedTarget == nil then
        autoBtn.Text = "✔ [자동] 가장 가까운 유저"
        autoBtn.TextColor3 = Color3.fromRGB(0, 255, 0)
    else
        autoBtn.Text = "✖ [자동] 가장 가까운 유저"
        autoBtn.TextColor3 = Color3.fromRGB(200, 200, 200)
    end
    autoBtn.Activated:Connect(function()
        selectedTarget = nil
        refreshFollowList()
    end)

    local searchText = string.lower(searchBox.Text)
    local index = 1
    for _, other in ipairs(Players:GetPlayers()) do
        if other ~= p and other.Parent then
            local playerName = other.Name
            local displayName = other.DisplayName

            if searchText == ""
                or string.find(string.lower(playerName), searchText, 1, true)
                or string.find(string.lower(displayName), searchText, 1, true) then

                local pBtn = Instance.new("TextButton", scroll)
                pBtn.Size = UDim2.new(1, 0, 0, 32)
                pBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
                pBtn.BorderSizePixel = 0
                pBtn.TextSize = 12
                pBtn.Font = Enum.Font.SourceSans
                pBtn.LayoutOrder = index

                if selectedTarget == other then
                    pBtn.Text = "✔ " .. playerName
                    pBtn.TextColor3 = Color3.fromRGB(0, 255, 0)
                else
                    pBtn.Text = "👤 " .. playerName
                    pBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
                end

                pBtn.Activated:Connect(function()
                    selectedTarget = other
                    refreshFollowList()
                end)
                index += 1
            end
        end
    end
end

table.insert(conns, searchBox:GetPropertyChangedSignal("Text"):Connect(refreshFollowList))

---------------------------------------------------------------
-- [거리 탭] -4~4스터드 슬라이더 (음수 = 대상 앞쪽)
---------------------------------------------------------------
local DIST_MIN, DIST_MAX, DIST_STEP = -4, 4, 0.1

local distTitle = Instance.new("TextLabel", distPage)
distTitle.Size = UDim2.new(1, -10, 0, 20)
distTitle.Position = UDim2.new(0, 5, 0, 10)
distTitle.BackgroundTransparency = 1
distTitle.Text = "대상 기준 추적 거리"
distTitle.TextColor3 = Color3.fromRGB(220, 220, 220)
distTitle.TextSize = 12
distTitle.Font = Enum.Font.SourceSansBold

local distTrack = Instance.new("Frame", distPage)
distTrack.Size = UDim2.new(1, -10, 0, 40)
distTrack.Position = UDim2.new(0, 5, 0, 36)
distTrack.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
distTrack.BorderSizePixel = 0
distTrack.Active = true

local distFill = Instance.new("Frame", distTrack)
distFill.BackgroundColor3 = Color3.fromRGB(70, 130, 70)
distFill.BorderSizePixel = 0

local distLabel = Instance.new("TextLabel", distTrack)
distLabel.Size = UDim2.new(1, 0, 1, 0)
distLabel.BackgroundTransparency = 1
distLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
distLabel.Font = Enum.Font.SourceSansBold
distLabel.TextSize = 14

local distHint = Instance.new("TextLabel", distPage)
distHint.Size = UDim2.new(1, -10, 0, 48)
distHint.Position = UDim2.new(0, 5, 0, 84)
distHint.BackgroundTransparency = 1
distHint.Text = "-4 = 대상 4스터드 앞\n0 = 대상과 겹침\n4 = 대상 4스터드 뒤"
distHint.TextColor3 = Color3.fromRGB(150, 150, 150)
distHint.TextSize = 11
distHint.Font = Enum.Font.SourceSans

local function setDistance(v)
    v = math.clamp(math.floor(v / DIST_STEP + 0.5) * DIST_STEP, DIST_MIN, DIST_MAX)
    v = math.floor(v * 10 + 0.5) / 10
    followDistance = v
    distFill.Size = UDim2.new((v - DIST_MIN) / (DIST_MAX - DIST_MIN), 0, 1, 0)
    distLabel.Text = string.format("%.1f 스터드", v)
end

local function distFromInput(input)
    local rel = math.clamp((input.Position.X - distTrack.AbsolutePosition.X) / distTrack.AbsoluteSize.X, 0, 1)
    setDistance(DIST_MIN + rel * (DIST_MAX - DIST_MIN))
end

local sliderInput
table.insert(conns, distTrack.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch
        or input.UserInputType == Enum.UserInputType.MouseButton1 then
        sliderInput = input
        distFromInput(input)
        local c
        c = input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                sliderInput = nil
                c:Disconnect()
            end
        end)
    end
end))

table.insert(conns, UIS.InputChanged:Connect(function(input)
    if not sliderInput then return end
    if input == sliderInput
        or (sliderInput.UserInputType == Enum.UserInputType.MouseButton1
            and input.UserInputType == Enum.UserInputType.MouseMovement) then
        distFromInput(input)
    end
end))

setDistance(followDistance)

---------------------------------------------------------------
-- 탭 전환
---------------------------------------------------------------
local activeTab = "Target"

local function setTab(name)
    activeTab = name
    local isTarget = (name == "Target")

    targetTabBtn.BackgroundColor3 = isTarget and Color3.fromRGB(45, 45, 45) or Color3.fromRGB(22, 22, 22)
    targetTabBtn.TextColor3 = isTarget and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(140, 140, 140)
    distTabBtn.BackgroundColor3 = isTarget and Color3.fromRGB(22, 22, 22) or Color3.fromRGB(45, 45, 45)
    distTabBtn.TextColor3 = isTarget and Color3.fromRGB(140, 140, 140) or Color3.fromRGB(255, 255, 255)

    targetPage.Visible = isTarget
    distPage.Visible = not isTarget
    if isTarget then refreshFollowList() end
end

table.insert(conns, targetTabBtn.Activated:Connect(function() setTab("Target") end))
table.insert(conns, distTabBtn.Activated:Connect(function() setTab("Dist") end))
setTab("Target")

---------------------------------------------------------------
-- 켜기/끄기 및 플레이어 목록 갱신
---------------------------------------------------------------
table.insert(conns, btn.Activated:Connect(function()
    followOn = not followOn
    btn.Text = followOn and "플레이어추적 : ON" or "플레이어추적 : OFF"
    btn.BackgroundColor3 = followOn and Color3.fromRGB(30, 100, 30) or Color3.fromRGB(45, 45, 45)
    followWf.Visible = followOn
    infoLabel.Visible = followOn
    if followOn then
        rollbackCount, lastRollbackAt = 0, -math.huge
        lastSetPos, lastSetHrp = nil, nil
        searchBox.Text = ""
        setTab(activeTab)
    end
end))

table.insert(conns, Players.PlayerAdded:Connect(function()
    if followOn and activeTab == "Target" then refreshFollowList() end
end))

table.insert(conns, Players.PlayerRemoving:Connect(function(leaving)
    if leaving == selectedTarget then selectedTarget = nil end
    task.delay(0.1, function()
        if followOn and activeTab == "Target" then refreshFollowList() end
    end)
end))

---------------------------------------------------------------
-- 추적 동작
---------------------------------------------------------------
local function aliveHrp(plr)
    local ch = plr and plr.Character
    if not ch then return nil end
    local tHum = ch:FindFirstChildOfClass("Humanoid")
    if tHum and tHum.Health <= 0 then return nil end
    -- HumanoidRootPart가 없어도 다른 몸 부위가 로드돼 있으면 그 위치를 사용
    return ch:FindFirstChild("HumanoidRootPart")
        or ch:FindFirstChild("UpperTorso")
        or ch:FindFirstChild("Torso")
        or ch:FindFirstChild("Head")
end

local function followStep(dt)
    if not followOn then return end
    local c = p.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum or hum.Health <= 0 then return end

    -- 선택한 대상이 살아있으면 그 대상, 아니면 가장 가까운 유저
    local targetHrp = selectedTarget and aliveHrp(selectedTarget) or nil

    if selectedTarget then
        if targetHrp then
            -- 보이는 동안 마지막 위치와 속도를 계속 기억
            lastKnown[selectedTarget] = {
                pos = targetHrp.Position,
                vel = targetHrp.AssemblyLinearVelocity,
                at = os.clock(),
            }
        elseif CHASE_UNLOADED then
            local lk = lastKnown[selectedTarget]
            local ch = selectedTarget.Character
            local hum = ch and ch:FindFirstChildOfClass("Humanoid")
            local dead = hum and hum.Health <= 0
            local nowC = os.clock()
            if lk and not dead and selectedTarget.Parent == Players and nowC - lk.at < CHASE_TIMEOUT then
                -- 멀어서 로드되지 않음: 마지막으로 본 위치(+이동 방향 짐작)로 가서 주변을 다시 불러옴
                local est = lk.pos + lk.vel * math.min(nowC - lk.at, 2)
                hrp.CFrame = CFrame.new(est)
                hrp.AssemblyLinearVelocity = Vector3.zero
                hrp.AssemblyAngularVelocity = Vector3.zero
                lastSetPos = nil

                if nowC - lastStreamReq > 1.5 then
                    lastStreamReq = nowC
                    task.spawn(function()
                        pcall(function() workspace:RequestStreamAroundAsync(est, 2) end)
                    end)
                end
                if nowC - lastLabelAt > 0.25 then
                    lastLabelAt = nowC
                    infoLabel.TextColor3 = Color3.fromRGB(255, 200, 100)
                    infoLabel.Text = "대상이 멀어서 로드 안 됨\n마지막 위치로 이동 중..."
                end
                return
            end
        end
    end

    if not targetHrp then
        local shortest = math.huge
        for _, other in ipairs(Players:GetPlayers()) do
            if other ~= p then
                local oHrp = aliveHrp(other)
                if oHrp then
                    local d = (hrp.Position - oHrp.Position).Magnitude
                    if d < shortest then
                        shortest = d
                        targetHrp = oHrp
                    end
                end
            end
        end
    end

    if targetHrp then
        -- 롤백 감지: 지난번에 내가 맞춘 위치에서 크게 벗어나 있으면 서버가 되돌린 것
        if lastSetPos and lastSetHrp == hrp then
            if (hrp.Position - lastSetPos).Magnitude > ROLLBACK_DIST then
                rollbackCount += 1
                lastRollbackAt = os.clock()
            end
        end
        lastSetHrp = hrp

        local goalCF = targetHrp.CFrame * CFrame.new(0, 0, followDistance)
        local goalPos = goalCF.Position
        local cur = hrp.Position

        -- 부드럽게 붙기: 매 프레임 남은 거리의 일부만큼 다가감 (프레임 속도와 무관하게 같은 느낌)
        local nowT = os.clock()
        local dtReal = math.min(nowT - lastFollowAt, 0.1)
        lastFollowAt = nowT

        local newPos
        if FOLLOW_SMOOTH >= 1 or (goalPos - cur).Magnitude > SNAP_DIST then
            newPos = goalPos
        else
            local alpha = 1 - (1 - FOLLOW_SMOOTH) ^ (dtReal * 60)
            newPos = cur:Lerp(goalPos, alpha)
        end

        -- 항상 상대를 바라봄 (위아래로 기울지 않게 수평 방향만)
        local tpos = targetHrp.Position
        local look = Vector3.new(tpos.X, newPos.Y, tpos.Z)
        if FACE_TARGET and (look - newPos).Magnitude > 0.05 then
            hrp.CFrame = CFrame.lookAt(newPos, look)
        else
            hrp.CFrame = CFrame.new(newPos) * (goalCF - goalCF.Position)
        end
        hrp.AssemblyLinearVelocity = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero
        lastSetPos = newPos

        -- 상태 표시 (0.25초마다 갱신)
        local now = os.clock()
        if now - lastLabelAt > 0.25 then
            lastLabelAt = now
            local recent = now - lastRollbackAt < 2
            infoLabel.TextColor3 = recent and Color3.fromRGB(255, 120, 120) or Color3.fromRGB(200, 200, 200)
            infoLabel.Text = string.format("롤백 %d회%s\n상대속도 %d | 핑 %dms",
                rollbackCount, recent and " ⚠" or "",
                math.floor(targetHrp.AssemblyLinearVelocity.Magnitude), math.floor(getPing() * 1000))
        end
    else
        lastSetPos = nil
    end
end

-- 화면 갱신 직전(보이는 위치)과 물리 계산 직전(실제 위치) 두 번 맞춰서 중간에 끊기지 않게 함
table.insert(conns, rs.RenderStepped:Connect(function(dt)
    followStep(dt)
end))

local preSim = rs.PreSimulation or rs.Stepped
table.insert(conns, preSim:Connect(function(a, b)
    followStep(b or a)
end))

env.MC_Follow_Cleanup = function()
    followOn = false
    for _, c in ipairs(conns) do c:Disconnect() end
    gui:Destroy()
end
