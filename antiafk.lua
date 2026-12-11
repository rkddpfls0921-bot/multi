local Players = game:GetService("Players")
local VU = game:GetService("VirtualUser")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

local env = (getgenv and getgenv()) or {}
if env.MC_AntiAfk_Cleanup then pcall(env.MC_AntiAfk_Cleanup) end

local parent = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}

-- 위치: 왼쪽 줄 (아래에서 드롭 60 → 연속배트 110 → 핑 → (빈칸, 이동 조이스틱 자리) → 리스폰고정 440 → 자동채팅 490 → 잠수방지 540 → 모션검색 590)
local BTN_X = 20
local BTN_BOTTOM = 540

local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_AntiAfk"
gui.ResetOnSpawn = false
gui.Parent = parent

local btn = Instance.new("TextButton", gui)
btn.Size = UDim2.new(0, 140, 0, 40)
btn.Position = UDim2.new(0, BTN_X, 1, -BTN_BOTTOM)
btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
btn.TextColor3 = Color3.fromRGB(255, 255, 255)
btn.Font = Enum.Font.SourceSansBold
btn.TextSize = 13

local afkOn = false
local count = 0

local function refresh()
    local t = "잠수방지 : " .. (afkOn and "ON" or "OFF")
    if afkOn and count > 0 then t = t .. " " .. count .. "회" end
    btn.Text = t
    btn.BackgroundColor3 = afkOn and Color3.fromRGB(30, 100, 30) or Color3.fromRGB(45, 45, 45)
end
refresh()

table.insert(conns, btn.Activated:Connect(function()
    afkOn = not afkOn
    count = 0
    refresh()
end))

-- 로블록스가 자리비움을 감지하면(약 2분 무입력) 가짜 입력을 한 번 넣어
-- 20분 자리비움 강퇴 타이머를 초기화
table.insert(conns, p.Idled:Connect(function()
    if not afkOn then return end
    local ok = pcall(function()
        VU:CaptureController()
        VU:ClickButton2(Vector2.new())
    end)
    if ok then
        count += 1
        refresh()
    else
        warn("[AntiAfk] 잠수 방지 입력 실패 (이 실행기에서는 VirtualUser를 쓸 수 없을 수 있어요)")
    end
end))

env.MC_AntiAfk_Cleanup = function()
    afkOn = false
    for _, c in ipairs(conns) do c:Disconnect() end
    gui:Destroy()
end
