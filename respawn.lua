local Players = game:GetService("Players")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

local env = (getgenv and getgenv()) or {}
if env.MC_Respawn_Cleanup then pcall(env.MC_Respawn_Cleanup) end

local parent = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}

-- 설정
local HOLD_TIME = 1.5   -- 리스폰 후 이 시간(초) 동안 게임이 다른 곳으로 옮겨도 다시 저장 위치로 되돌림
local SHOW_MARKER = true -- 저장한 위치에 표시 보이기 (나한테만 보임)

local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_Respawn"
gui.ResetOnSpawn = false
gui.Parent = parent

-- 위치: 왼쪽 줄 (아래에서 드롭 60 → 연속배트 110 → 핑 → (빈칸, 이동 조이스틱 자리) → 리스폰고정 440 → 자동채팅 490 → 잠수방지 540 → 모션검색 590)
local BTN_X = 20
local BTN_BOTTOM = 440
local btn = Instance.new("TextButton", gui)
btn.Size = UDim2.new(0, 140, 0, 40)
btn.Position = UDim2.new(0, BTN_X, 1, -BTN_BOTTOM)
btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
btn.TextColor3 = Color3.fromRGB(255, 255, 255)
btn.Text = "리스폰고정 : OFF"
btn.Font = Enum.Font.SourceSansBold
btn.TextSize = 13

local savedCF = nil
local marker = nil

local function removeMarker()
    if marker then marker:Destroy() marker = nil end
end

local function showMarker(cf)
    removeMarker()
    if not SHOW_MARKER then return end
    marker = Instance.new("Part")
    marker.Name = "MC_RespawnMarker"
    marker.Size = Vector3.new(4, 0.2, 4)
    marker.CFrame = CFrame.new(cf.Position - Vector3.new(0, 2.9, 0))
    marker.Anchored = true
    marker.CanCollide = false
    marker.CanTouch = false
    marker.CanQuery = false
    marker.Material = Enum.Material.Neon
    marker.Color = Color3.fromRGB(0, 200, 255)
    marker.Transparency = 0.5
    marker.Parent = workspace
end

local function setOn(on)
    if on then
        local c = p.Character
        local hrp = c and c:FindFirstChild("HumanoidRootPart")
        if not hrp then return end -- 캐릭터가 없으면 저장할 위치도 없음
        savedCF = hrp.CFrame
        showMarker(savedCF)
    else
        savedCF = nil
        removeMarker()
    end
    btn.Text = "리스폰고정 : " .. (savedCF and "ON" or "OFF")
    btn.BackgroundColor3 = savedCF and Color3.fromRGB(30, 100, 30) or Color3.fromRGB(45, 45, 45)
end

local function toggle()
    setOn(savedCF == nil)
end

table.insert(conns, btn.Activated:Connect(toggle))

-- 리스폰하면 저장한 위치로 이동
table.insert(conns, p.CharacterAdded:Connect(function(char)
    if not savedCF then return end
    local hrp = char:WaitForChild("HumanoidRootPart", 10)
    if not hrp then return end
    local target = savedCF
    local start = os.clock()
    -- 게임이 스폰 직후 위치를 다시 잡는 경우가 있어서 잠깐 동안 여러 번 맞춰 줌
    while os.clock() - start < HOLD_TIME and hrp.Parent and savedCF == target do
        if (hrp.Position - target.Position).Magnitude > 3 then
            pcall(function()
                hrp.AssemblyLinearVelocity = Vector3.zero
                hrp.CFrame = target
            end)
        end
        task.wait(0.1)
    end
end))

env.MC_Respawn_Cleanup = function()
    savedCF = nil
    removeMarker()
    for _, c in ipairs(conns) do c:Disconnect() end
    gui:Destroy()
end
