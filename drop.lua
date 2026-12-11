local Players = game:GetService("Players")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

local env = (getgenv and getgenv()) or {}
if env.MC_Drop_Cleanup then pcall(env.MC_Drop_Cleanup) end
if env.MC_Backspace_Cleanup then pcall(env.MC_Backspace_Cleanup) end -- 이전 백스페이스 버튼 제거

local parent = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}

-- 설정
local BTN_X = 20        -- 버튼의 왼쪽 여백
local BTN_BOTTOM = 160   -- 화면 아래에서 버튼까지의 거리 (연속배트 버튼 한 칸 아래)

local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_Drop"
gui.ResetOnSpawn = false
gui.Parent = parent

local btn = Instance.new("TextButton", gui)
btn.Size = UDim2.new(0, 140, 0, 40)
btn.Position = UDim2.new(0, BTN_X, 1, -BTN_BOTTOM)
btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
btn.TextColor3 = Color3.fromRGB(255, 255, 255)
btn.Text = "🗑 아이템 드롭"
btn.Font = Enum.Font.SourceSansBold
btn.TextSize = 13

local busy = false

-- 들고 있는 도구를 한 번 내려놓기 (게임이 드롭을 허용한 도구만)
local function dropHeldTool()
    local char = p.Character
    if not char then return false end
    local tool = char:FindFirstChildOfClass("Tool")
    if not tool then return false end
    if not tool.CanBeDropped then return false end
    tool.Parent = workspace
    return true
end

local function flash(color)
    btn.BackgroundColor3 = color
    task.wait(0.15)
    btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
end

-- 터치가 닿는 순간 1회 실행 (꾹 눌러도 추가 드롭 없음)
table.insert(conns, btn.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch
        or input.UserInputType == Enum.UserInputType.MouseButton1 then
        if busy then return end
        busy = true
        task.spawn(function()
            local ok = dropHeldTool()
            flash(ok and Color3.fromRGB(30, 100, 30) or Color3.fromRGB(120, 40, 40))
            busy = false
        end)
    end
end))

env.MC_Drop_Cleanup = function()
    for _, c in ipairs(conns) do c:Disconnect() end
    gui:Destroy()
end
