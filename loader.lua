-- 스크립트 파일들을 올려 둔 주소 (아이디/저장소 이름을 본인 것으로 바꾸세요)
local BASE = "https://raw.githubusercontent.com/rkddpfls0921-bot/multi/main/"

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
