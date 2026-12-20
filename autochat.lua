local Players = game:GetService("Players")
local TCS = game:GetService("TextChatService")
local RS = game:GetService("ReplicatedStorage")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

local env = (getgenv and getgenv()) or {}
if env.MC_AutoChat_Cleanup then pcall(env.MC_AutoChat_Cleanup) end

local parent = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}

-- 설정
local INTERVAL = 60                          -- 몇 초마다 한 줄씩 보낼지
local SAVE_FILE = "MultiControl_AutoChat.txt" -- 적어둔 채팅을 저장할 파일 (실행기가 지원할 때만)

-- 위치: 왼쪽 줄 (아래에서 드롭 60 → 연속배트 110 → 핑 → (빈칸, 이동 조이스틱 자리) → 자동채팅 490 → 잠수방지 540 → 모션검색 590)
local BTN_X = 20
local BTN_BOTTOM = 490
local PANEL_BOTTOM = 366                     -- 채팅 창 아래쪽 (연속배트 속도 슬라이더보다 위)
local PANEL_HEIGHT = 170

-- 로더가 UI 크기를 줄이면(UIScale) 목록 길이도 같이 줄어들어 아래가 잘림 → 배율로 나눠서 원래 길이로 맞춤
local function uiScaleOf(g)
    local sc = g and g:FindFirstChildOfClass("UIScale")
    return (sc and sc.Scale > 0) and sc.Scale or 1
end

local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_AutoChat"
gui.ResetOnSpawn = false
gui.Parent = parent

local btn = Instance.new("TextButton", gui)
btn.Size = UDim2.new(0, 140, 0, 40)
btn.Position = UDim2.new(0, BTN_X, 1, -BTN_BOTTOM)
btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
btn.TextColor3 = Color3.fromRGB(255, 255, 255)
btn.Text = "자동채팅 : OFF"
btn.Font = Enum.Font.SourceSansBold
btn.TextSize = 13

-- 채팅 적는 창 (기능을 켜면 버튼 오른쪽에 나타남)
local panel = Instance.new("Frame", gui)
panel.Size = UDim2.new(0, 260, 0, PANEL_HEIGHT)
panel.Position = UDim2.new(0, BTN_X + 150, 1, -PANEL_BOTTOM - PANEL_HEIGHT)
panel.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
panel.BorderSizePixel = 0
panel.Visible = false

-- 입력칸 + 추가 버튼
local box = Instance.new("TextBox", panel)
box.Size = UDim2.new(1, -70, 0, 30)
box.Position = UDim2.new(0, 5, 0, 5)
box.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
box.BorderSizePixel = 0
box.TextColor3 = Color3.fromRGB(255, 255, 255)
box.PlaceholderColor3 = Color3.fromRGB(150, 150, 150)
box.PlaceholderText = "보낼 채팅 입력..."
box.Text = ""
box.Font = Enum.Font.SourceSans
box.TextSize = 13
box.ClearTextOnFocus = false
box.TextXAlignment = Enum.TextXAlignment.Left

local addBtn = Instance.new("TextButton", panel)
addBtn.Size = UDim2.new(0, 55, 0, 30)
addBtn.Position = UDim2.new(1, -60, 0, 5)
addBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 70)
addBtn.BorderSizePixel = 0
addBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
addBtn.Text = "+ 추가"
addBtn.Font = Enum.Font.SourceSansBold
addBtn.TextSize = 12

-- 적어둔 채팅 목록
local list = Instance.new("ScrollingFrame", panel)
list.Size = UDim2.new(1, -10, 1, -70)
list.Position = UDim2.new(0, 5, 0, 40)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.CanvasSize = UDim2.new(0, 0, 0, 0)
list.ScrollBarThickness = 5

local layout = Instance.new("UIListLayout", list)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, 3)

table.insert(conns, layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
    list.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y / uiScaleOf(gui) + 6)
end))

local status = Instance.new("TextLabel", panel)
status.Size = UDim2.new(1, -10, 0, 22)
status.Position = UDim2.new(0, 5, 1, -25)
status.BackgroundTransparency = 1
status.TextColor3 = Color3.fromRGB(180, 180, 180)
status.Font = Enum.Font.SourceSans
status.TextSize = 12
status.TextXAlignment = Enum.TextXAlignment.Left
status.Text = ""

---------------------------------------------------------------
-- 목록 / 저장
---------------------------------------------------------------
local lines = {}
local index = 1

local function save()
    pcall(function()
        if writefile then writefile(SAVE_FILE, table.concat(lines, "\n")) end
    end)
end

pcall(function()
    if isfile and readfile and isfile(SAVE_FILE) then
        for line in string.gmatch(readfile(SAVE_FILE) .. "\n", "([^\n]*)\n") do
            line = string.gsub(string.gsub(line, "^%s+", ""), "%s+$", "")
            if line ~= "" then table.insert(lines, line) end
        end
    end
end)

local refreshList
refreshList = function()
    for _, child in ipairs(list:GetChildren()) do
        if child:IsA("Frame") then child:Destroy() end
    end
    for i, msg in ipairs(lines) do
        local row = Instance.new("Frame", list)
        row.Size = UDim2.new(1, -6, 0, 28)
        row.BackgroundColor3 = (i == index) and Color3.fromRGB(35, 70, 35) or Color3.fromRGB(50, 50, 50)
        row.BorderSizePixel = 0
        row.LayoutOrder = i

        local text = Instance.new("TextLabel", row)
        text.Size = UDim2.new(1, -36, 1, 0)
        text.Position = UDim2.new(0, 6, 0, 0)
        text.BackgroundTransparency = 1
        text.TextColor3 = Color3.fromRGB(255, 255, 255)
        text.Font = Enum.Font.SourceSans
        text.TextSize = 12
        text.TextXAlignment = Enum.TextXAlignment.Left
        text.TextTruncate = Enum.TextTruncate.AtEnd
        text.Text = i .. ". " .. msg

        local del = Instance.new("TextButton", row)
        del.Size = UDim2.new(0, 28, 1, 0)
        del.Position = UDim2.new(1, -28, 0, 0)
        del.BackgroundColor3 = Color3.fromRGB(90, 40, 40)
        del.BorderSizePixel = 0
        del.TextColor3 = Color3.fromRGB(255, 255, 255)
        del.Text = "✖"
        del.Font = Enum.Font.SourceSansBold
        del.TextSize = 12
        del.Activated:Connect(function()
            table.remove(lines, i)
            if index > i then index -= 1 end
            if index > #lines then index = 1 end
            save()
            refreshList()
        end)
    end
end

local function addLine()
    local msg = string.gsub(string.gsub(box.Text, "^%s+", ""), "%s+$", "")
    if msg == "" then return end
    table.insert(lines, msg)
    box.Text = ""
    save()
    refreshList()
end

table.insert(conns, addBtn.Activated:Connect(addLine))
table.insert(conns, box.FocusLost:Connect(function(enterPressed)
    if enterPressed then addLine() end
end))
refreshList()

---------------------------------------------------------------
-- 채팅 보내기 (새 채팅 / 옛날 채팅 둘 다 지원)
---------------------------------------------------------------
local function sendChat(msg)
    local ok = pcall(function()
        if TCS.ChatVersion == Enum.ChatVersion.TextChatService then
            local channels = TCS:FindFirstChild("TextChannels")
            local general = channels and channels:FindFirstChild("RBXGeneral")
            if not general then error("RBXGeneral 채널 없음") end
            general:SendAsync(msg)
        else
            local events = RS:FindFirstChild("DefaultChatSystemChatEvents")
            local say = events and events:FindFirstChild("SayMessageRequest")
            if not say then error("채팅 이벤트 없음") end
            say:FireServer(msg, "All")
        end
    end)
    return ok
end

---------------------------------------------------------------
-- 켜기/끄기
---------------------------------------------------------------
local chatOn = false
local nextAt = 0
local lastResult = ""

table.insert(conns, btn.Activated:Connect(function()
    chatOn = not chatOn
    btn.Text = "자동채팅 : " .. (chatOn and "ON" or "OFF")
    btn.BackgroundColor3 = chatOn and Color3.fromRGB(30, 100, 30) or Color3.fromRGB(45, 45, 45)
    panel.Visible = chatOn
    if chatOn then
        index = 1
        nextAt = os.clock() -- 켜자마자 첫 줄 전송
        lastResult = ""
        refreshList()
    end
end))

local alive = true
task.spawn(function()
    while alive do
        if chatOn then
            if #lines == 0 then
                status.Text = "보낼 채팅이 없어요. 위에 적고 + 추가를 누르세요."
            else
                if index > #lines then index = 1 end
                -- 입력칸에 적는 중에는 보내지 않고 기다림
                if os.clock() >= nextAt and not box:IsFocused() then
                    local ok = sendChat(lines[index])
                    lastResult = ok and ("보냄 " .. index .. "/" .. #lines) or "전송 실패"
                    index = index % #lines + 1
                    nextAt = os.clock() + INTERVAL
                    refreshList()
                end
                local left = math.max(0, math.ceil(nextAt - os.clock()))
                status.Text = (lastResult ~= "" and (lastResult .. " · ") or "")
                    .. "다음: " .. index .. "번째, " .. left .. "초 후"
            end
        end
        task.wait(0.5)
    end
end)

env.MC_AutoChat_Cleanup = function()
    alive = false
    chatOn = false
    save()
    for _, c in ipairs(conns) do c:Disconnect() end
    gui:Destroy()
end
