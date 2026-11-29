local Players = game:GetService("Players")
local rs = game:GetService("RunService")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

local env = (getgenv and getgenv()) or {}
if env.MC_Noclip_Cleanup then pcall(env.MC_Noclip_Cleanup) end

local parent = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}

local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_Noclip"
gui.ResetOnSpawn = false
gui.Parent = parent

local btn = Instance.new("TextButton", gui)
btn.Size = UDim2.new(0, 140, 0, 40)
btn.Position = UDim2.new(1, -160, 0, 320)
btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
btn.TextColor3 = Color3.fromRGB(255, 255, 255)
btn.Text = "노클립 : OFF"
btn.Font = Enum.Font.SourceSansBold
btn.TextSize = 13

local noclipOn = false
local parts = {}                                  -- 현재 캐릭터의 파츠 목록
local backup = setmetatable({}, {__mode = "k"})   -- 충돌을 껐던 파츠
local charConns = {}

local function restoreCollision()
    for part in pairs(backup) do
        if part.Parent then part.CanCollide = true end
    end
    table.clear(backup)
end

local function trackCharacter(char)
    for _, c in ipairs(charConns) do c:Disconnect() end
    table.clear(charConns)
    table.clear(parts)
    table.clear(backup)
    if not char then return end

    for _, d in ipairs(char:GetDescendants()) do
        if d:IsA("BasePart") then parts[d] = true end
    end
    table.insert(charConns, char.DescendantAdded:Connect(function(d)
        if d:IsA("BasePart") then parts[d] = true end
    end))
    table.insert(charConns, char.DescendantRemoving:Connect(function(d)
        parts[d] = nil
        backup[d] = nil
    end))
end

trackCharacter(p.Character)
table.insert(conns, p.CharacterAdded:Connect(trackCharacter))

table.insert(conns, btn.Activated:Connect(function()
    noclipOn = not noclipOn
    btn.Text = noclipOn and "노클립 : ON" or "노클립 : OFF"
    btn.BackgroundColor3 = noclipOn and Color3.fromRGB(30, 100, 30) or Color3.fromRGB(45, 45, 45)
    if not noclipOn then restoreCollision() end
end))

table.insert(conns, rs.Stepped:Connect(function()
    if not noclipOn then return end
    for part in pairs(parts) do
        if part.CanCollide then
            backup[part] = true
            part.CanCollide = false
        end
    end
end))

env.MC_Noclip_Cleanup = function()
    noclipOn = false
    restoreCollision()
    for _, c in ipairs(conns) do c:Disconnect() end
    for _, c in ipairs(charConns) do c:Disconnect() end
    gui:Destroy()
end
