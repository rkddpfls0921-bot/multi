-- 스크립트 파일들을 올려 둔 주소 (아이디/저장소 이름을 본인 것으로 바꾸세요)
local BASE = "https://raw.githubusercontent.com/rkddpfls0921-bot/multi/main/"

-- 모바일 UI 크기 (1 = 원래 크기, 0.75 = 75%) : 바꾸려면 이 숫자만 수정
local UI_SCALE = 0.75

-- 모든 MultiControl 화면에 같은 크기 배율을 적용 (버튼/슬라이더/창이 각자 붙어 있는 화면 가장자리 기준으로 같이 작아짐)
do
    local env = (getgenv and getgenv()) or {}
    if env.MC_UIScale_Conn then pcall(function() env.MC_UIScale_Conn:Disconnect() end) end
    local Players = game:GetService("Players")
    local p = Players.LocalPlayer
    while not p do task.wait() p = Players.LocalPlayer end
    local container = (gethui and gethui()) or p:WaitForChild("PlayerGui")

    local function applyScale(g)
        if g:IsA("ScreenGui") and string.sub(g.Name, 1, 13) == "MultiControl_" then
            local s = g:FindFirstChildOfClass("UIScale") or Instance.new("UIScale", g)
            s.Scale = UI_SCALE
        end
    end
    for _, g in ipairs(container:GetChildren()) do applyScale(g) end
    env.MC_UIScale_Conn = container.ChildAdded:Connect(applyScale)
end

local files = {
    "motion.lua",      -- 모션가속 + 모션고정
    "fly.lua",         -- 플라잉
    "speedjump.lua",   -- 스피드업 + 점프높이
    "bright.lua",      -- 필터제거
    "follow.lua",      -- 플레이어추적
    "noclip.lua",      -- 노클립
    "airwalk.lua",     -- 공중걷기
    "batcombo.lua",    -- 연속배트 + 핑
    "drop.lua",        -- 아이템 드롭
    "fling.lua",
    "BringHitbox.lua",
    "motionsearch.lua",
    "autochat.lua",    -- 자동채팅
    "antiafk.lua",     -- 잠수방지
    "respawn.lua",     -- 리스폰고정
    "antiknock.lua",   -- 넉백방지
    "hideui.lua",      -- 버튼 숨기기 (기능은 그대로 켜 둔 채 버튼만 숨김)
}

for _, name in ipairs(files) do
    task.spawn(function()
        local ok, err = pcall(function()
            loadstring(game:HttpGet(BASE .. name .. "?t=" .. os.time()))()
        end)
        if not ok then
            warn("[MultiControl] " .. name .. " 로드 실패: " .. tostring(err))
        end
    end)
end
