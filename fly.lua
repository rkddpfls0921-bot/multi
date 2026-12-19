local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local rs = game:GetService("RunService")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end
local cam = workspace.CurrentCamera

local env = (getgenv and getgenv()) or {}
if env.MC_Fly_Cleanup then pcall(env.MC_Fly_Cleanup) end

local parent = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}

local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_Fly"
gui.ResetOnSpawn = false
gui.Parent = parent

local function makeSlider(y, min, max, step, default, fmt, onChange)
    local track = Instance.new("Frame", gui)
    track.Size = UDim2.new(0, 110, 0, 40)
    track.Position = UDim2.new(1, -280, 0, y)
    track.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
    track.BorderSizePixel = 0
    track.Active = true

    local fill = Instance.new("Frame", track)
    fill.BackgroundColor3 = Color3.fromRGB(70, 130, 70)
    fill.BorderSizePixel = 0

    local label = Instance.new("TextLabel", track)
    label.Size = UDim2.new(1, 0, 1, 0)
    label.BackgroundTransparency = 1
    label.TextColor3 = Color3.fromRGB(255, 255, 255)
    label.Font = Enum.Font.SourceSansBold
    label.TextSize = 14

    local function set(v)
        v = min + math.floor((v - min) / step + 0.5) * step
        v = math.clamp(math.floor(v * 1000 + 0.5) / 1000, min, max)
        fill.Size = UDim2.new((v - min) / (max - min), 0, 1, 0)
        label.Text = string.format(fmt, v)
        onChange(v)
    end

    local function fromInput(input)
        local rel = math.clamp((input.Position.X - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
        set(min + rel * (max - min))
    end

    local dragInput
    table.insert(conns, track.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.Touch
            or input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragInput = input
            fromInput(input)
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
            fromInput(input)
        end
    end))

    set(default)
end

local btn = Instance.new("TextButton", gui)
btn.Size = UDim2.new(0, 140, 0, 40)
btn.Position = UDim2.new(1, -160, 0, 70)
btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
btn.TextColor3 = Color3.fromRGB(255, 255, 255)
btn.Text = "플라잉 : OFF"
btn.Font = Enum.Font.SourceSansBold
btn.TextSize = 13

local flySpeed = 50
makeSlider(70, 10, 50, 10, flySpeed, "%.0f", function(v) flySpeed = v end)

local flyOn = false
local bv, bg

local function clearBody()
    if bv then bv:Destroy() bv = nil end
    if bg then bg:Destroy() bg = nil end
end

local function applyFlyState()
    env.MC_FlyActive = flyOn -- 넉백방지가 플라잉 중에는 쉬도록 알림
    local c = p.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    local hum = c and c:FindFirstChildOfClass("Humanoid")

    clearBody()
    if flyOn then
        if hrp and hum then
            bv = Instance.new("BodyVelocity", hrp)
            bv.Name = "MC_FlyVelocity"
            bv.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
            bv.Velocity = Vector3.zero
            bg = Instance.new("BodyGyro", hrp)
            bg.Name = "MC_FlyGyro"
            bg.MaxTorque = Vector3.new(math.huge, math.huge, math.huge)
            bg.CFrame = hrp.CFrame
            hum.PlatformStand = true
        end
    else
        if hum then hum.PlatformStand = false end
    end
end

table.insert(conns, btn.Activated:Connect(function()
    flyOn = not flyOn
    btn.Text = flyOn and "플라잉 : ON" or "플라잉 : OFF"
    btn.BackgroundColor3 = flyOn and Color3.fromRGB(30, 100, 30) or Color3.fromRGB(45, 45, 45)
    applyFlyState()
end))

table.insert(conns, p.CharacterAdded:Connect(function(char)
    char:WaitForChild("HumanoidRootPart", 10)
    char:WaitForChild("Humanoid", 10)
    task.wait(0.2)
    if flyOn then
        bv, bg = nil, nil
        applyFlyState()
    end
end))

table.insert(conns, rs.RenderStepped:Connect(function()
    if not flyOn then return end
    cam = workspace.CurrentCamera or cam
    local c = p.Character
    local h = c and c:FindFirstChildOfClass("Humanoid")
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    if hrp and h and h.Health > 0 and bv and bg then
        local cf = cam.CFrame
        bg.CFrame = cf

        local md = h.MoveDirection
        local flatLook = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
        local flatRight = Vector3.new(cf.RightVector.X, 0, cf.RightVector.Z)
        flatLook = flatLook.Magnitude > 0.001 and flatLook.Unit or Vector3.zero
        flatRight = flatRight.Magnitude > 0.001 and flatRight.Unit or Vector3.zero

        local moveDir = cf.LookVector * md:Dot(flatLook) + cf.RightVector * md:Dot(flatRight)
        if moveDir.Magnitude > 1 then moveDir = moveDir.Unit end
        bv.Velocity = moveDir * flySpeed
    end
end))

env.MC_Fly_Cleanup = function()
    flyOn = false
    applyFlyState()
    for _, c in ipairs(conns) do c:Disconnect() end
    gui:Destroy()
end
