-- 버튼 숨기기: 다른 MultiControl 버튼/창을 전부 숨기거나 다시 보이게 함
-- 화면(ScreenGui)만 끄는 것이라 켜 둔 기능은 그대로 계속 작동함
local Players = game:GetService("Players")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

local env = (getgenv and getgenv()) or {}
if env.MC_HideUI_Cleanup then pcall(env.MC_HideUI_Cleanup) end

local container = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}

local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_HideUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 50 -- 다른 버튼들보다 위에
gui.Parent = container

-- 위치: 화면 맨 위 가운데, 작은 네모 (- = 숨기기, + = 다시 보이기)
local btn = Instance.new("TextButton", gui)
btn.Size = UDim2.new(0, 28, 0, 28)
btn.Position = UDim2.new(0.5, -14, 0, 2)
btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
btn.BackgroundTransparency = 0.25
btn.BorderSizePixel = 0
btn.TextColor3 = Color3.fromRGB(255, 255, 255)
btn.Font = Enum.Font.SourceSansBold
btn.TextSize = 22

local hidden = env.MC_UIHidden == true -- 로더를 다시 실행해도 숨김 상태 유지
local hiddenSet = {}                    -- 이 스크립트가 숨긴 화면들 (다시 보이게 할 때 이것만 켬)

local function isOurs(g)
    return g:IsA("ScreenGui") and g ~= gui and string.sub(g.Name, 1, 13) == "MultiControl_"
end

local function hideOne(g)
    if hidden and isOurs(g) and g.Enabled then
        hiddenSet[g] = true
        g.Enabled = false
    end
end

local roots = { container }
local pg = p:FindFirstChildOfClass("PlayerGui")
if pg and pg ~= container then table.insert(roots, pg) end

local LABEL_HIDE, LABEL_SHOW = "-", "+"

local function apply()
    env.MC_UIHidden = hidden
    if hidden then
        for _, root in ipairs(roots) do
            for _, g in ipairs(root:GetChildren()) do hideOne(g) end
        end
    else
        for g in pairs(hiddenSet) do
            if g.Parent then g.Enabled = true end
        end
        table.clear(hiddenSet)
    end
    btn.Text = hidden and LABEL_SHOW or LABEL_HIDE
end

local function toggle()
    hidden = not hidden
    apply()
end

table.insert(conns, btn.Activated:Connect(toggle))

-- 숨긴 동안 새로 생기는 버튼/창(다른 스크립트를 다시 실행한 경우 등)도 바로 숨김
for _, root in ipairs(roots) do
    table.insert(conns, root.ChildAdded:Connect(function(g)
        task.defer(hideOne, g)
    end))
end

apply()

env.MC_HideUI_Cleanup = function()
    hidden = false
    apply()
    env.MC_UIHidden = nil
    for _, c in ipairs(conns) do c:Disconnect() end
    gui:Destroy()
end
