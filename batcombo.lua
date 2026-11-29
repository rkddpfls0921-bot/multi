local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local rs = game:GetService("RunService")
local Stats = game:GetService("Stats")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

local env = (getgenv and getgenv()) or {}
if env.MC_BatCombo_Cleanup then pcall(env.MC_BatCombo_Cleanup) end

local parent = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}

-- 설정
local BTN_X = 20              -- 버튼의 왼쪽 여백
local BTN_BOTTOM = 110        -- 화면 아래에서 버튼까지의 거리 (기존 버튼 한 칸 위)
local HOLD_DELAY = 0.2        -- 이 시간(초) 이상 누르고 있어야 시작
local SAME_FRAME = true       -- true: 들기+치기를 한 프레임에, false: 한 프레임씩 나눠서
local RATE_MIN, RATE_MAX = 1, 40
local PING_INTERVAL = 0.2     -- 핑 갱신 주기(초)

local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_BatCombo"
gui.ResetOnSpawn = false
gui.Parent = parent

local btn = Instance.new("TextButton", gui)
btn.Size = UDim2.new(0, 140, 0, 40)
btn.Position = UDim2.new(0, BTN_X, 1, -BTN_BOTTOM)
btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
btn.TextColor3 = Color3.fromRGB(255, 255, 255)
btn.Text = "연속배트 : OFF"
btn.Font = Enum.Font.SourceSansBold
btn.TextSize = 13

-- 핑 표시 (버튼 바로 위)
local pingLabel = Instance.new("TextLabel", gui)
pingLabel.Size = UDim2.new(0, 140, 0, 24)
pingLabel.Position = UDim2.new(0, BTN_X, 1, -BTN_BOTTOM - 28)
pingLabel.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
pingLabel.BackgroundTransparency = 0.2
pingLabel.BorderSizePixel = 0
pingLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
pingLabel.Font = Enum.Font.SourceSansBold
pingLabel.TextSize = 13
pingLabel.Text = "핑 : -"

-- 반올림하지 않은 핑 값(ms)
local function getPing()
    local ok, v = pcall(function()
        return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
    end)
    if ok and v then return v end
    local ok2, n = pcall(function() return p:GetNetworkPing() * 2000 end)
    if ok2 and n then return n end
    return nil
end

local function updatePing()
    local ms = getPing()
    if not ms then
        pingLabel.Text = "핑 : -"
        pingLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
        return
    end
    pingLabel.Text = string.format("핑 : %.1f ms", ms)
    if ms < 80 then
        pingLabel.TextColor3 = Color3.fromRGB(120, 255, 120)
    elseif ms < 150 then
        pingLabel.TextColor3 = Color3.fromRGB(255, 220, 100)
    else
        pingLabel.TextColor3 = Color3.fromRGB(255, 120, 120)
    end
end
updatePing()

local pingAcc = 0
table.insert(conns, rs.Heartbeat:Connect(function(dt)
    pingAcc += dt
    if pingAcc >= PING_INTERVAL then
        pingAcc = 0
        updatePing()
    end
end))

-- 속도 슬라이더 (버튼을 켜면 나타남)
local rate = 10

local track = Instance.new("Frame", gui)
track.Size = UDim2.new(0, 170, 0, 40)
track.Position = UDim2.new(0, BTN_X + 150, 1, -BTN_BOTTOM)
track.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
track.BorderSizePixel = 0
track.Active = true
track.Visible = false

local fill = Instance.new("Frame", track)
fill.BackgroundColor3 = Color3.fromRGB(70, 130, 70)
fill.BorderSizePixel = 0

local label = Instance.new("TextLabel", track)
label.Size = UDim2.new(1, 0, 1, 0)
label.BackgroundTransparency = 1
label.TextColor3 = Color3.fromRGB(255, 255, 255)
label.Font = Enum.Font.SourceSansBold
label.TextSize = 14

local function setRate(v)
    rate = math.clamp(math.floor(v + 0.5), RATE_MIN, RATE_MAX)
    fill.Size = UDim2.new((rate - RATE_MIN) / (RATE_MAX - RATE_MIN), 0, 1, 0)
    label.Text = "초당 " .. rate .. "회"
end

local function rateFromInput(input)
    local rel = math.clamp((input.Position.X - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
    setRate(RATE_MIN + rel * (RATE_MAX - RATE_MIN))
end

local dragInput
table.insert(conns, track.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch
        or input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragInput = input
        rateFromInput(input)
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
        rateFromInput(input)
    end
end))
setRate(rate)

---------------------------------------------------------------
-- 켜기/끄기
---------------------------------------------------------------
local enabled = false

table.insert(conns, btn.Activated:Connect(function()
    enabled = not enabled
    btn.Text = enabled and "연속배트 : ON" or "연속배트 : OFF"
    btn.BackgroundColor3 = enabled and Color3.fromRGB(30, 100, 30) or Color3.fromRGB(45, 45, 45)
    track.Visible = enabled
end))

---------------------------------------------------------------
-- 화면 꾹 누르기 감지 (버튼/슬라이더/조이스틱 위의 터치는 제외)
---------------------------------------------------------------
local holdInput, holdStart

table.insert(conns, UIS.InputBegan:Connect(function(input, gpe)
    if gpe or not enabled then return end
    if input.UserInputType ~= Enum.UserInputType.Touch then return end
    if holdInput then return end
    holdInput = input
    holdStart = os.clock()
end))

table.insert(conns, UIS.InputEnded:Connect(function(input)
    if input == holdInput then holdInput = nil end
end))

---------------------------------------------------------------
-- 연속 동작: 들기 → 치기 → 내리기 반복
---------------------------------------------------------------
local function findBat(char)
    local containers = {char, p:FindFirstChildOfClass("Backpack")}
    for _, container in ipairs(containers) do
        if container then
            for _, ch in ipairs(container:GetChildren()) do
                if ch:IsA("Tool") and string.find(string.lower(ch.Name), "%f[%a]bat%f[%A]") then
                    return ch
                end
            end
        end
    end
    return nil
end

local phase = 0       -- 0: 들기(+치기), 1: 치기, 2: 내리기
local acc = 0
local wasActive = false

table.insert(conns, rs.Heartbeat:Connect(function(dt)
    local active = enabled and holdInput ~= nil and (os.clock() - holdStart) >= HOLD_DELAY

    local char = p.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")

    if not active then
        if wasActive then
            -- 손을 떼면 bat을 내려놓고 종료
            wasActive = false
            if hum then pcall(function() hum:UnequipTools() end) end
            phase = 0
            acc = 0
        end
        return
    end
    wasActive = true
    if not hum or hum.Health <= 0 then return end

    if phase == 0 then
        acc += dt
        local interval = 1 / rate
        if acc < interval then return end
        acc = math.min(acc - interval, interval)

        local tool = findBat(char)
        if not tool then return end
        pcall(function()
            if tool.Parent ~= char then hum:EquipTool(tool) end
            if SAME_FRAME then tool:Activate() end
        end)
        phase = SAME_FRAME and 2 or 1
    elseif phase == 1 then
        local tool = findBat(char)
        if tool then pcall(function() tool:Activate() end) end
        phase = 2
    else
        pcall(function() hum:UnequipTools() end)
        phase = 0
    end
end))

env.MC_BatCombo_Cleanup = function()
    enabled = false
    local char = p.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if hum then pcall(function() hum:UnequipTools() end) end
    for _, c in ipairs(conns) do c:Disconnect() end
    gui:Destroy()
end
