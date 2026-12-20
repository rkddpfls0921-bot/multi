local Players = game:GetService("Players")
local rs = game:GetService("RunService")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

local env = (getgenv and getgenv()) or {}
if env.MC_AntiKnock_Cleanup then pcall(env.MC_AntiKnock_Cleanup) end

local parent = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}

-- 설정
local SPEED_MARGIN = 1.5   -- 내 걷기 속도의 몇 배까지는 정상 이동으로 봄
local SPEED_EXTRA = 6      -- 여유 속도 (스터드/초)
local JUMP_MARGIN = 1.3    -- 내 점프 속도의 몇 배까지는 정상 점프로 봄
local SPIN_LIMIT = 6       -- 이보다 빨리 돌면(라디안/초) 회전을 멈춤
local MAX_REVERT = 30      -- 밀려난 거리가 이보다 작을 때만 원래 자리로 되돌림 (그 이상은 게임의 순간이동으로 봄)
local REMOVE_FORCES = true -- 게임이 내 몸에 붙인 "밀어내는 힘" 오브젝트를 바로 지움
local FIX_RAGDOLL = true   -- 넘어짐/래그돌/휘청거림을 막고 바로 세움
-- 타는 아이템: 이름에 이 글자가 들어간 도구를 손에 들고 있으면 넉백방지가 잠깐 쉼 (소문자로 적기)
local RIDE_ITEMS = { "carpet", "broom", "hoverboard", "skateboard", "surfboard" }

local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_AntiKnock"
gui.ResetOnSpawn = false
gui.Parent = parent

-- 위치: 오른쪽 줄 맨 아래, 리스폰고정 바로 밑 칸
local btn = Instance.new("TextButton", gui)
btn.Size = UDim2.new(0, 140, 0, 40)
btn.Position = UDim2.new(1, -160, 0, 570)
btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
btn.TextColor3 = Color3.fromRGB(255, 255, 255)
btn.Font = Enum.Font.SourceSansBold
btn.TextSize = 13

local on = false
local blocked = 0
local LABEL = "넉백방지"

local function refresh()
    local t = LABEL .. " : " .. (on and "ON" or "OFF")
    if on and blocked > 0 then t = t .. " " .. blocked .. "회" end
    btn.Text = t
    btn.BackgroundColor3 = on and Color3.fromRGB(30, 100, 30) or Color3.fromRGB(45, 45, 45)
end
refresh()

---------------------------------------------------------------
-- 캐릭터 정보 (모터 목록, 막을 상태)
---------------------------------------------------------------
local BAD_STATES = {
    Enum.HumanoidStateType.FallingDown,
    Enum.HumanoidStateType.Ragdoll,
    Enum.HumanoidStateType.Physics,
}
local BAD_SET = {}
for _, s in ipairs(BAD_STATES) do BAD_SET[s] = true end

local FORCE_CLASSES = {
    BodyVelocity = true, BodyForce = true, BodyThrust = true, BodyAngularVelocity = true,
    BodyPosition = true, LinearVelocity = true, VectorForce = true, AngularVelocity = true,
    LineForce = true, Torque = true,
}

local motors = {}
local charConns = {}

local function setStates(hum, enabled)
    if not hum then return end
    for _, s in ipairs(BAD_STATES) do
        pcall(function() hum:SetStateEnabled(s, enabled) end)
    end
end

local function getHum()
    local c = p.Character
    return c and c:FindFirstChildOfClass("Humanoid")
end

-- 타는 아이템을 들고 있는지
local function ridingItem(char)
    if not char then return false end
    for _, t in ipairs(char:GetChildren()) do
        if t:IsA("Tool") then
            local n = string.lower(t.Name)
            for _, key in ipairs(RIDE_ITEMS) do
                if string.find(n, key, 1, true) then return true end
            end
        end
    end
    return false
end

local function isForeignForce(o)
    -- 손에 든 아이템 안에 있는 힘은 그 아이템 것이므로 건드리지 않음
    if o:FindFirstAncestorOfClass("Tool") then return false end
    -- 이 스크립트 모음이 만든 것(MC_로 시작)은 건드리지 않음
    return FORCE_CLASSES[o.ClassName] and string.sub(o.Name, 1, 3) ~= "MC_"
end

local function trackCharacter(char)
    for _, c in ipairs(charConns) do c:Disconnect() end
    table.clear(charConns)
    table.clear(motors)
    if not char then return end

    for _, d in ipairs(char:GetDescendants()) do
        if d:IsA("Motor6D") then motors[d] = true end
    end
    table.insert(charConns, char.DescendantAdded:Connect(function(d)
        if d:IsA("Motor6D") then
            motors[d] = true
        elseif on and REMOVE_FORCES and isForeignForce(d)
            and not env.MC_FlyActive and not env.MC_FlingActive then
            task.defer(function()
                if ridingItem(p.Character) then return end -- 타는 아이템이 붙인 힘일 수 있음
                pcall(function() d:Destroy() end)
            end)
        end
    end))
    table.insert(charConns, char.DescendantRemoving:Connect(function(d)
        motors[d] = nil
    end))

    if on then
        local hum = char:WaitForChild("Humanoid", 10)
        if on and hum then setStates(hum, false) end
    end
end

task.spawn(trackCharacter, p.Character)
table.insert(conns, p.CharacterAdded:Connect(trackCharacter))

---------------------------------------------------------------
-- 켜기/끄기
---------------------------------------------------------------
local lastSafe = nil   -- 마지막으로 정상이던 위치
local lastBlock = 0

local function toggle()
    on = not on
    blocked = 0
    lastSafe = nil
    setStates(getHum(), not on)
    refresh()
end

table.insert(conns, btn.Activated:Connect(toggle))

---------------------------------------------------------------
-- 넉백 막기
--  * 걷기/점프로는 나올 수 없는 속도가 생기면 그 속도만 지우고, 한 프레임 밀린 만큼 제자리로
--  * 조이스틱/키보드로 움직이는 속도, 점프, 떨어지는 속도는 그대로 둠
---------------------------------------------------------------
local function jumpSpeed(hum)
    if hum.UseJumpPower then return hum.JumpPower end
    return math.sqrt(2 * workspace.Gravity * math.max(hum.JumpHeight, 0))
end

local function guard(afterPhysics)
    if not on then return end
    -- 플라잉/플링은 일부러 속도를 크게 쓰므로, 켜져 있는 동안은 쉼
    if env.MC_FlyActive or env.MC_FlingActive then lastSafe = nil return end
    local c = p.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum or hum.Health <= 0 then lastSafe = nil return end
    if hum.SeatPart then lastSafe = nil return end -- 의자/탈것에 탄 동안은 쉼
    if ridingItem(c) then lastSafe = nil return end -- 카펫 같은 타는 아이템을 든 동안은 쉼

    local hit = false
    pcall(function()
        local v = hrp.AssemblyLinearVelocity
        local newV = v
        local maxH = hum.WalkSpeed * SPEED_MARGIN + SPEED_EXTRA
        if Vector3.new(v.X, 0, v.Z).Magnitude > maxH then
            local want = hum.MoveDirection * hum.WalkSpeed -- 내가 움직이려는 만큼만 남김
            newV = Vector3.new(want.X, newV.Y, want.Z)
            hit = true
        end
        if v.Y > jumpSpeed(hum) * JUMP_MARGIN + SPEED_EXTRA then
            newV = Vector3.new(newV.X, 0, newV.Z)
            hit = true
        end
        if hit then
            hrp.AssemblyLinearVelocity = newV
            if lastSafe and (hrp.Position - lastSafe).Magnitude < MAX_REVERT then
                hrp.CFrame = CFrame.new(lastSafe) * hrp.CFrame.Rotation
            end
        end

        if hrp.AssemblyAngularVelocity.Magnitude > SPIN_LIMIT then
            hrp.AssemblyAngularVelocity = Vector3.zero
            hit = true
        end

        if FIX_RAGDOLL then
            if BAD_SET[hum:GetState()] then
                hum:ChangeState(Enum.HumanoidStateType.GettingUp)
                hit = true
            end
            if hum.PlatformStand then hum.PlatformStand = false hit = true end
            for m in pairs(motors) do
                if m.Parent and not m.Enabled then m.Enabled = true hit = true end
            end
            -- 옆으로 쓰러졌으면 바로 세움 (보는 방향은 유지)
            if hrp.CFrame.UpVector.Y < 0.7 then
                local look = hrp.CFrame.LookVector
                local flat = Vector3.new(look.X, 0, look.Z)
                if flat.Magnitude < 0.01 then flat = Vector3.new(0, 0, -1) end
                hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + flat.Unit)
                hit = true
            end
        end
    end)

    if hit then
        local now = os.clock()
        if now - lastBlock > 0.5 then -- 한 번 맞은 것을 여러 번 세지 않게
            blocked += 1
            refresh()
        end
        lastBlock = now
    elseif afterPhysics then
        lastSafe = hrp.Position
    end
end

table.insert(conns, rs.Stepped:Connect(function() guard(false) end))   -- 물리 계산 전
table.insert(conns, rs.Heartbeat:Connect(function() guard(true) end))  -- 물리 계산 후

env.MC_AntiKnock_Cleanup = function()
    if on then
        on = false
        setStates(getHum(), true)
    end
    for _, c in ipairs(conns) do c:Disconnect() end
    for _, c in ipairs(charConns) do c:Disconnect() end
    gui:Destroy()
end
