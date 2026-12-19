local Players = game:GetService("Players")
local rs = game:GetService("RunService")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

-- 이전 실행된 잔여물 청소 (중복 실행 방지)
local env = (getgenv and getgenv()) or {}
if env.MC_Fling_Cleanup then pcall(env.MC_Fling_Cleanup) end

local parent = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}
local charConns = {}

local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_Fling"
gui.ResetOnSpawn = false
gui.Parent = parent

-- 기존 UI 디자인 및 위치(Y=370) 그대로 유지
local btn = Instance.new("TextButton", gui)
btn.Size = UDim2.new(0, 140, 0, 40)
btn.Position = UDim2.new(1, -160, 0, 370)
btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
btn.TextColor3 = Color3.fromRGB(255, 255, 255)
btn.Text = "플링 : OFF"
btn.Font = Enum.Font.SourceSansBold
btn.TextSize = 13
btn.BorderSizePixel = 0
btn.ZIndex = 6

local flingOn = false
local currentHrp = nil
local currentHum = nil
local thrust = nil
local originalProps = setmetatable({}, {__mode = "k"})

-- 물리 객체 제거 및 원래 물리 속성 복구
local function stopPhysics()
    if thrust then
        thrust:Destroy()
        thrust = nil
    end
    for part, prop in pairs(originalProps) do
        if part and part.Parent then
            part.CustomPhysicalProperties = prop or nil
        end
    end
    table.clear(originalProps)

    if currentHrp and currentHrp.Parent then
        currentHrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
        currentHrp.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
    end
end

-- Ultimate Fling 방식 물리 적용 (이동 가능 + 접촉 시 상대방만 초고속 튕김)
local function startPhysics()
    if not currentHrp or not currentHrp.Parent or not currentHum or currentHum.Health <= 0 then return end
    stopPhysics()

    -- 캐릭터 모든 파츠의 질량(밀도)을 극대화하여 충돌 우위 확보
    for _, part in ipairs(currentHrp.Parent:GetDescendants()) do
        if part:IsA("BasePart") then
            -- 원래 값이 없던(nil) 파츠도 기억해야 끌 때 되돌릴 수 있음 (nil은 테이블에 저장이 안 돼서 false로 표시)
            originalProps[part] = part.CustomPhysicalProperties or false
            part.CustomPhysicalProperties = PhysicalProperties.new(100, 0.3, 0.5)
        end
    end

    -- 강력한 회전 추력(BodyThrust) 생성
    thrust = Instance.new("BodyThrust")
    thrust.Name = "MC_FlingThrust"
    thrust.Force = Vector3.new(9999999, 9999999, 9999999)
    thrust.Location = currentHrp.Position
    thrust.Parent = currentHrp
end

local function trackCharacter(char)
    for _, c in ipairs(charConns) do c:Disconnect() end
    table.clear(charConns)
    
    stopPhysics()
    currentHrp = nil
    currentHum = nil

    if not char then return end

    local hrp = char:WaitForChild("HumanoidRootPart", 10)
    local hum = char:WaitForChild("Humanoid", 10)

    if hrp and hum then
        currentHrp = hrp
        currentHum = hum
        
        table.insert(charConns, hum.Died:Connect(function()
            stopPhysics()
        end))

        if flingOn then
            startPhysics()
        end
    end
end

trackCharacter(p.Character)
table.insert(conns, p.CharacterAdded:Connect(trackCharacter))

table.insert(conns, btn.Activated:Connect(function()
    flingOn = not flingOn
    env.MC_FlingActive = flingOn -- 넉백방지가 플링 중에는 쉬도록 알림
    btn.Text = flingOn and "플링 : ON" or "플링 : OFF"
    btn.BackgroundColor3 = flingOn and Color3.fromRGB(30, 100, 30) or Color3.fromRGB(45, 45, 45)

    if flingOn then
        startPhysics()
    else
        stopPhysics()
    end
end))

-- 핵심 연산 루프: 내 위치를 보존하면서 충돌 에너지만 전달
local movel = 0.1
table.insert(conns, rs.Heartbeat:Connect(function()
    if not flingOn then return end
    if not currentHrp or not currentHrp.Parent or not currentHum or currentHum.Health <= 0 then return end

    pcall(function()
        local vel = currentHrp.Velocity
        -- 순간적으로 극한의 속도를 줬다가 다음 프레임에 원상복구하여 본인은 날아가지 않게 고정
        currentHrp.Velocity = vel * 10000 + Vector3.new(0, 10000, 0)
        
        if thrust and thrust.Parent then
            thrust.Location = currentHrp.Position
        end

        rs.RenderStepped:Wait()
        if currentHrp and currentHrp.Parent then
            currentHrp.Velocity = vel
        end

        rs.Stepped:Wait()
        if currentHrp and currentHrp.Parent then
            currentHrp.Velocity = vel + Vector3.new(0, movel, 0)
            movel = movel * -1
        end
    end)
end))

-- 전체 정리(Cleanup) 함수
env.MC_Fling_Cleanup = function()
    flingOn = false
    env.MC_FlingActive = false
    stopPhysics()
    for _, c in ipairs(conns) do c:Disconnect() end
    for _, c in ipairs(charConns) do c:Disconnect() end
    gui:Destroy()
end
