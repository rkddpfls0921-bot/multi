local Players = game:GetService("Players")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

local env = (getgenv and getgenv()) or {}
if env.MC_MotionSearch_Cleanup then pcall(env.MC_MotionSearch_Cleanup) end

local parent = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}

-- 로더가 UI 크기를 줄이면(UIScale) 목록 길이도 같이 줄어들어 아래가 잘림 → 배율로 나눠서 원래 길이로 맞춤
local function uiScaleOf(g)
    local sc = g and g:FindFirstChildOfClass("UIScale")
    return (sc and sc.Scale > 0) and sc.Scale or 1
end

local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_MotionSearch"
gui.ResetOnSpawn = false
gui.Parent = parent

---------------------------------------------------------------
-- 왼쪽 버튼 + 검색 창
---------------------------------------------------------------
local btn = Instance.new("TextButton", gui)
btn.Size = UDim2.new(0, 140, 0, 40)
btn.Position = UDim2.new(0, 20, 1, -590) -- 왼쪽 줄 맨 위 (잠수방지 위 칸)
btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
btn.TextColor3 = Color3.fromRGB(255, 255, 255)
btn.Text = "모션검색 : OFF"
btn.Font = Enum.Font.SourceSansBold
btn.TextSize = 13

local panel = Instance.new("Frame", gui)
panel.Size = UDim2.new(0, 280, 0, 360)
panel.Position = UDim2.new(0, 170, 0.5, -180)
panel.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
panel.BorderSizePixel = 0
panel.Visible = false

local searchBox = Instance.new("TextBox", panel)
searchBox.Size = UDim2.new(1, -75, 0, 30)
searchBox.Position = UDim2.new(0, 5, 0, 5)
searchBox.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
searchBox.TextColor3 = Color3.fromRGB(255, 255, 255)
searchBox.PlaceholderColor3 = Color3.fromRGB(150, 150, 150)
searchBox.PlaceholderText = "모션 검색 (이름 또는 ID)..."
searchBox.Text = ""
searchBox.TextSize = 12
searchBox.Font = Enum.Font.SourceSans
searchBox.ClearTextOnFocus = false

local searchBtn = Instance.new("TextButton", panel)
searchBtn.Size = UDim2.new(0, 60, 0, 30)
searchBtn.Position = UDim2.new(1, -65, 0, 5)
searchBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 70)
searchBtn.BorderSizePixel = 0
searchBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
searchBtn.Text = "🔍 검색"
searchBtn.Font = Enum.Font.SourceSansBold
searchBtn.TextSize = 12

-- 종류 탭: 이모트 / 모션팩 / 즐겨찾기 / 싱크
local tabBar = Instance.new("Frame", panel)
tabBar.Size = UDim2.new(1, -10, 0, 24)
tabBar.Position = UDim2.new(0, 5, 0, 40)
tabBar.BackgroundTransparency = 1

local tabLayout = Instance.new("UIListLayout", tabBar)
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
tabLayout.Padding = UDim.new(0, 4)

local function makeTab(text, order)
    local t = Instance.new("TextButton", tabBar)
    t.Size = UDim2.new(0.25, -3, 1, 0)
    t.BorderSizePixel = 0
    t.TextColor3 = Color3.fromRGB(255, 255, 255)
    t.RichText = true
    t.Text = text
    t.Font = Enum.Font.SourceSansBold
    t.TextSize = 12
    t.LayoutOrder = order
    return t
end

local emoteTab = makeTab("이모트", 1)
local packTab = makeTab("모션팩", 2)
local favTab = makeTab('<font color="#FFD200">★</font> 즐겨찾기', 3)
local syncTab = makeTab("🎵 싱크", 4)

local scroll = Instance.new("ScrollingFrame", panel)
scroll.Size = UDim2.new(1, -10, 1, -140)
scroll.Position = UDim2.new(0, 5, 0, 70)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
scroll.ScrollBarThickness = 5

local uiList = Instance.new("UIListLayout", scroll)
uiList.SortOrder = Enum.SortOrder.LayoutOrder
uiList.Padding = UDim.new(0, 4)

table.insert(conns, uiList:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
    scroll.CanvasSize = UDim2.new(0, 0, 0, uiList.AbsoluteContentSize.Y / uiScaleOf(gui) + 10)
end))

---------------------------------------------------------------
-- [싱크] 탭 화면 (결과 목록 자리에 표시)
---------------------------------------------------------------
local syncPage = Instance.new("Frame", panel)
syncPage.Size = scroll.Size
syncPage.Position = scroll.Position
syncPage.BackgroundTransparency = 1
syncPage.Visible = false

-- 지금 싱크 중인 대상 / 춤 이름
local nowLabel = Instance.new("TextLabel", syncPage)
nowLabel.Size = UDim2.new(1, 0, 0, 36)
nowLabel.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
nowLabel.BorderSizePixel = 0
nowLabel.TextColor3 = Color3.fromRGB(255, 230, 120)
nowLabel.Font = Enum.Font.SourceSansBold
nowLabel.TextSize = 12
nowLabel.TextWrapped = true
nowLabel.TextXAlignment = Enum.TextXAlignment.Left
nowLabel.Text = "싱크 대상: 없음 (아래에서 선택)\n춤: -"
Instance.new("UIPadding", nowLabel).PaddingLeft = UDim.new(0, 6)

-- 시간 보정 슬라이더
local offTrack = Instance.new("Frame", syncPage)
offTrack.Size = UDim2.new(1, 0, 0, 30)
offTrack.Position = UDim2.new(0, 0, 0, 40)
offTrack.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
offTrack.BorderSizePixel = 0
offTrack.Active = true

local offFill = Instance.new("Frame", offTrack)
offFill.BackgroundColor3 = Color3.fromRGB(70, 130, 70)
offFill.BorderSizePixel = 0

local offCenter = Instance.new("Frame", offTrack)
offCenter.Size = UDim2.new(0, 2, 1, 0)
offCenter.Position = UDim2.new(0.5, -1, 0, 0)
offCenter.BackgroundColor3 = Color3.fromRGB(160, 160, 160)
offCenter.BorderSizePixel = 0

local offLabel = Instance.new("TextLabel", offTrack)
offLabel.Size = UDim2.new(1, 0, 1, 0)
offLabel.BackgroundTransparency = 1
offLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
offLabel.Font = Enum.Font.SourceSansBold
offLabel.TextSize = 13

-- 싱크할 플레이어 목록
local syncList = Instance.new("ScrollingFrame", syncPage)
syncList.Size = UDim2.new(1, 0, 1, -110)
syncList.Position = UDim2.new(0, 0, 0, 76)
syncList.BackgroundTransparency = 1
syncList.BorderSizePixel = 0
syncList.CanvasSize = UDim2.new(0, 0, 0, 0)
syncList.ScrollBarThickness = 5

local syncListLayout = Instance.new("UIListLayout", syncList)
syncListLayout.SortOrder = Enum.SortOrder.LayoutOrder
syncListLayout.Padding = UDim.new(0, 4)

table.insert(conns, syncListLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
    syncList.CanvasSize = UDim2.new(0, 0, 0, syncListLayout.AbsoluteContentSize.Y / uiScaleOf(gui) + 10)
end))

local unsyncBtn = Instance.new("TextButton", syncPage)
unsyncBtn.Size = UDim2.new(1, 0, 0, 28)
unsyncBtn.Position = UDim2.new(0, 0, 1, -28)
unsyncBtn.BackgroundColor3 = Color3.fromRGB(90, 40, 40)
unsyncBtn.BorderSizePixel = 0
unsyncBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
unsyncBtn.Text = "✖ 싱크 해제"
unsyncBtn.Font = Enum.Font.SourceSansBold
unsyncBtn.TextSize = 12

local stopBtn = Instance.new("TextButton", panel)
stopBtn.Size = UDim2.new(0.5, -8, 0, 28)
stopBtn.Position = UDim2.new(0, 5, 1, -65)
stopBtn.BackgroundColor3 = Color3.fromRGB(90, 40, 40)
stopBtn.BorderSizePixel = 0
stopBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
stopBtn.Text = "■ 이모트 정지"
stopBtn.Font = Enum.Font.SourceSansBold
stopBtn.TextSize = 12

local restoreBtn = Instance.new("TextButton", panel)
restoreBtn.Size = UDim2.new(0.5, -8, 0, 28)
restoreBtn.Position = UDim2.new(0.5, 3, 1, -65)
restoreBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 90)
restoreBtn.BorderSizePixel = 0
restoreBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
restoreBtn.Text = "↺ 기본 모션"
restoreBtn.Font = Enum.Font.SourceSansBold
restoreBtn.TextSize = 12

local status = Instance.new("TextLabel", panel)
status.Size = UDim2.new(1, -10, 0, 28)
status.Position = UDim2.new(0, 5, 1, -33)
status.BackgroundTransparency = 1
status.TextColor3 = Color3.fromRGB(180, 180, 180)
status.Text = "검색어를 입력하세요"
status.TextSize = 11
status.Font = Enum.Font.SourceSans
status.TextWrapped = true
status.TextXAlignment = Enum.TextXAlignment.Left

local function setStatus(t)
    status.Text = t
end

---------------------------------------------------------------
-- 공용: 캐릭터 / 에셋에서 Animation ID 꺼내기
---------------------------------------------------------------
local function getAnimator()
    local c = p.Character
    local h = c and c:FindFirstChildOfClass("Humanoid")
    return h and h:FindFirstChildOfClass("Animator")
end

-- 마켓플레이스 에셋에서 실제 Animation ID 목록을 꺼냄 (includeRaw: 못 찾으면 에셋 ID를 그대로 후보에 추가)
local function resolveAnimIds(assetId, includeRaw)
    local ids = {}
    local ok, objs = pcall(function()
        return game:GetObjects("rbxassetid://" .. assetId)
    end)
    if ok and objs then
        for _, o in ipairs(objs) do
            if o:IsA("Animation") then
                table.insert(ids, o.AnimationId)
            end
            for _, d in ipairs(o:GetDescendants()) do
                if d:IsA("Animation") then
                    table.insert(ids, d.AnimationId)
                end
            end
        end
    end
    if includeRaw then
        table.insert(ids, "rbxassetid://" .. assetId)
    end
    return ids
end

---------------------------------------------------------------
-- 이모트 재생
---------------------------------------------------------------
local currentTrack = nil
local lastEmoteId, lastEmoteName = nil, nil -- 계속 유지할 이모트 (아래 유지 기능에서 사용)
local stopSync = function() end         -- 아래 싱크 기능에서 채워짐
local refreshSyncList = function() end  -- 아래 싱크 기능에서 채워짐

local function stopMotion()
    if currentTrack then
        pcall(function() currentTrack:Stop(0.2) end)
        currentTrack = nil
    end
end

local busy = false

local function playEmote(assetId, name)
    if busy then return end
    busy = true
    setStatus("불러오는 중: " .. name)

    local animator = getAnimator()
    if not animator then
        setStatus("캐릭터를 찾을 수 없어요")
        busy = false
        return
    end

    stopSync() -- 직접 이모트를 고르면 싱크는 해제
    lastEmoteId = nil
    stopMotion()
    local ids = resolveAnimIds(assetId, true)

    for _, animId in ipairs(ids) do
        local ok, track = pcall(function()
            local a = Instance.new("Animation")
            a.AnimationId = animId
            return animator:LoadAnimation(a)
        end)
        if ok and track then
            local waited = 0
            while track.Length == 0 and waited < 2 do
                task.wait(0.1)
                waited += 0.1
            end
            if track.Length > 0 then
                pcall(function()
                    track.Priority = Enum.AnimationPriority.Action4
                    track.Looped = true
                    track:Play(0.15)
                end)
                currentTrack = track
                lastEmoteId, lastEmoteName = animId, name
                setStatus("재생 중: " .. name)
                busy = false
                return
            else
                pcall(function() track:Destroy() end)
            end
        end
    end

    setStatus("재생 실패 - 이 모션은 사용할 수 없어요")
    busy = false
end

---------------------------------------------------------------
-- 모션팩 적용 (Animate 스크립트의 걷기/달리기/점프 등 교체)
---------------------------------------------------------------
local function findAnim(animate, folder, child)
    local f = animate and animate:FindFirstChild(folder)
    return f and f:FindFirstChild(child)
end

-- 현재 Animate 스크립트의 기본 모션 ID를 저장
local function snapshot(animate)
    local function g(f, c)
        local a = findAnim(animate, f, c)
        return a and a.AnimationId or nil
    end
    return {
        idle = { g("idle", "Animation1"), g("idle", "Animation2") },
        walk = { g("walk", "WalkAnim") },
        run = { g("run", "RunAnim") },
        jump = { g("jump", "JumpAnim") },
        fall = { g("fall", "FallAnim") },
        climb = { g("climb", "ClimbAnim") },
        swim = { g("swim", "Swim") },
        swimidle = { g("swimidle", "SwimIdle") },
    }
end

local SLOT_TARGETS = {
    { key = "idle", folder = "idle", child = "Animation1", idx = 1 },
    { key = "idle", folder = "idle", child = "Animation2", idx = 2 },
    { key = "walk", folder = "walk", child = "WalkAnim", idx = 1 },
    { key = "run", folder = "run", child = "RunAnim", idx = 1 },
    { key = "jump", folder = "jump", child = "JumpAnim", idx = 1 },
    { key = "fall", folder = "fall", child = "FallAnim", idx = 1 },
    { key = "climb", folder = "climb", child = "ClimbAnim", idx = 1 },
    { key = "swim", folder = "swim", child = "Swim", idx = 1 },
    { key = "swimidle", folder = "swimidle", child = "SwimIdle", idx = 1 },
}

local function applyIds(animate, ids)
    animate.Disabled = true
    local animator = getAnimator()
    if animator then
        for _, t in ipairs(animator:GetPlayingAnimationTracks()) do
            if t ~= currentTrack then
                pcall(function() t:Stop(0) end)
            end
        end
    end
    for _, s in ipairs(SLOT_TARGETS) do
        local list = ids[s.key]
        local id = list and (list[s.idx] or list[1])
        local inst = findAnim(animate, s.folder, s.child)
        if inst and id then
            inst.AnimationId = id
        end
    end
    animate.Disabled = false
end

-- 번들에 들어있는 에셋 이름으로 어떤 동작인지 판별
local function slotOf(name)
    local n = string.lower(name)
    if string.find(n, "swim", 1, true) then
        if string.find(n, "idle", 1, true) then return "swimidle" end
        return "swim"
    end
    for _, k in ipairs({ "idle", "walk", "run", "jump", "fall", "climb" }) do
        if string.find(n, k, 1, true) then return k end
    end
    return nil
end

local origSnap, origChar = nil, nil
local lastPack, lastPackName = nil, nil

local function applyPack(bundleId, name)
    if busy then return end
    busy = true
    setStatus("모션팩 불러오는 중: " .. name)

    local char = p.Character
    local animate = char and char:FindFirstChild("Animate")
    if not animate then
        setStatus("이 게임에서는 모션팩을 적용할 수 없어요 (Animate 없음)")
        busy = false
        return
    end

    local ok, details = pcall(function()
        return game:GetService("AvatarEditorService"):GetItemDetails(tonumber(bundleId), Enum.AvatarItemType.Bundle)
    end)
    local items = ok and details and details.BundledItems
    if not items or #items == 0 then
        setStatus("모션팩 구성을 불러오지 못했어요: " .. tostring(details))
        busy = false
        return
    end

    local newIds, count = {}, 0
    for _, item in ipairs(items) do
        local key = slotOf(tostring(item.Name or ""))
        if key and not newIds[key] then
            local ids = resolveAnimIds(tostring(item.Id), false)
            if #ids > 0 then
                newIds[key] = ids
                count += 1
            end
        end
    end

    if count == 0 then
        setStatus("모션을 불러오지 못했어요 (이 모션팩은 사용할 수 없음)")
        busy = false
        return
    end

    -- 처음 적용할 때 기본 모션 저장 (되돌리기용)
    if origChar ~= char then
        origSnap = snapshot(animate)
        origChar = char
    end

    applyIds(animate, newIds)
    lastPack, lastPackName = newIds, name
    setStatus("적용됨: " .. name .. " (" .. count .. "개 동작)")
    busy = false
end

local function restoreDefault()
    lastPack, lastPackName = nil, nil
    local char = p.Character
    local animate = char and char:FindFirstChild("Animate")
    if animate and origSnap and origChar == char then
        applyIds(animate, origSnap)
        setStatus("기본 모션으로 되돌렸어요")
    else
        setStatus("기본 모션 상태예요")
    end
end

-- 리스폰하면 적용했던 모션팩을 새 캐릭터에도 다시 적용
table.insert(conns, p.CharacterAdded:Connect(function(char)
    if not lastPack then return end
    task.spawn(function()
        local animate = char:WaitForChild("Animate", 10)
        if animate and lastPack then
            task.wait(0.5)
            origSnap = snapshot(animate)
            origChar = char
            applyIds(animate, lastPack)
        end
    end)
end))

---------------------------------------------------------------
-- 모션검색으로 재생한 이모트 계속 유지
--  * 리스폰하면 새 캐릭터에 다시 재생
--  * 게임이 중간에 멈춰도 다시 재생
-- "■ 이모트 정지"를 누르거나 싱크를 시작하면 유지도 끝남
---------------------------------------------------------------
local emoteAlive = true
local lastSpawn = 0 -- 리스폰 직후에는 되살리기를 잠깐 미룸 (고정 기능과 겹쳐 두 번 재생되는 것 방지)

local function findPlaying(animator, id)
    for _, t in ipairs(animator:GetPlayingAnimationTracks()) do
        if t.Animation and t.Animation.AnimationId == id then return t end
    end
    return nil
end

local function replayEmote(animator, id, name)
    -- 고정 기능이 이미 같은 모션을 되살렸으면 그걸 그대로 사용 (두 번 겹쳐 재생해서 뭉개지는 것 방지)
    local existing = findPlaying(animator, id)
    if existing then
        currentTrack = existing
        return true
    end
    local ok, track = pcall(function()
        local a = Instance.new("Animation")
        a.AnimationId = id
        return animator:LoadAnimation(a)
    end)
    if not ok or not track then return false end
    pcall(function()
        track.Priority = Enum.AnimationPriority.Action4
        track.Looped = true
        track:Play(0.15)
    end)
    currentTrack = track
    setStatus("재생 유지: " .. name)
    return true
end

table.insert(conns, p.CharacterAdded:Connect(function(char)
    lastSpawn = os.clock()
    if not lastEmoteId then return end
    local id, name = lastEmoteId, lastEmoteName
    task.spawn(function()
        local hum = char:WaitForChild("Humanoid", 10)
        local animator = hum and hum:WaitForChild("Animator", 10)
        if not animator then return end
        local t0 = os.clock()
        while not char:IsDescendantOf(workspace) and os.clock() - t0 < 10 do task.wait(0.1) end
        task.wait(0.8) -- 기본 동작이 먼저 자리 잡도록 잠깐 대기
        if lastEmoteId ~= id or p.Character ~= char then return end
        replayEmote(animator, id, name)
    end)
end))

-- 게임이 이모트를 멈춰 버린 경우 다시 재생 (0.5초마다 확인)
task.spawn(function()
    while emoteAlive do
        if lastEmoteId and not busy and os.clock() - lastSpawn > 1.5 then
            local animator = getAnimator()
            local hum = animator and animator.Parent
            if animator and hum and hum.Health > 0 and p.Character and p.Character:IsDescendantOf(workspace) then
                if not (currentTrack and currentTrack.IsPlaying) and not findPlaying(animator, lastEmoteId) then
                    replayEmote(animator, lastEmoteId, lastEmoteName)
                end
            end
        end
        task.wait(0.5)
    end
end)

---------------------------------------------------------------
-- 즐겨찾기 (검색 결과 옆 별 버튼)
--  * 실행기가 파일 저장을 지원하면 파일에 저장 (게임을 다시 켜도 유지)
--  * 지원하지 않으면 이번 실행 동안만 유지
---------------------------------------------------------------
local HttpService = game:GetService("HttpService")
local FAV_FILE = "MultiControl_MotionFavorites.json"
local STAR_ON, STAR_OFF = "★", "☆"
local STAR_COLOR = Color3.fromRGB(255, 210, 0) -- 노란색

local favorites = {} -- { {kind = "emote" | "pack", id = "123", name = "..."} }, 최근에 추가한 것이 앞

local function findFav(kind, id)
    id = tostring(id)
    for i, f in ipairs(favorites) do
        if f.kind == kind and f.id == id then return i end
    end
    return nil
end

local function saveFavs()
    env.MC_MotionFavorites = favorites
    if writefile then
        pcall(function() writefile(FAV_FILE, HttpService:JSONEncode(favorites)) end)
    end
end

do
    local loaded
    if readfile and isfile then
        pcall(function()
            if isfile(FAV_FILE) then loaded = HttpService:JSONDecode(readfile(FAV_FILE)) end
        end)
    end
    loaded = loaded or env.MC_MotionFavorites
    if type(loaded) == "table" then
        for _, f in ipairs(loaded) do
            if type(f) == "table" and (f.kind == "emote" or f.kind == "pack") and f.id then
                table.insert(favorites, { kind = f.kind, id = tostring(f.id), name = tostring(f.name or f.id) })
            end
        end
    end
end

---------------------------------------------------------------
-- 마켓플레이스 검색 + 인기 추천
---------------------------------------------------------------
local mode = "emote" -- "emote" | "pack" | "fav" | "sync"
local resultGen = 0  -- 목록을 새로 그릴 때마다 증가 (늦게 도착한 옛 결과가 섞이지 않게)
local refreshFavList  -- 아래에서 채워짐

local TAB_ON, TAB_OFF = Color3.fromRGB(30, 100, 30), Color3.fromRGB(50, 50, 50)

local function refreshTabs()
    emoteTab.BackgroundColor3 = mode == "emote" and TAB_ON or TAB_OFF
    packTab.BackgroundColor3 = mode == "pack" and TAB_ON or TAB_OFF
    favTab.BackgroundColor3 = mode == "fav" and TAB_ON or TAB_OFF
    syncTab.BackgroundColor3 = mode == "sync" and TAB_ON or TAB_OFF
    scroll.Visible = mode ~= "sync"
    syncPage.Visible = mode == "sync"
    if mode == "sync" then
        searchBox.PlaceholderText = "플레이어 검색 (이름 입력)..."
    elseif mode == "fav" then
        searchBox.PlaceholderText = "즐겨찾기에서 찾기 (이름)..."
    else
        searchBox.PlaceholderText = "모션 검색 (이름 또는 ID)..."
    end
end
refreshTabs()

local function clearResults()
    resultGen += 1
    for _, child in ipairs(scroll:GetChildren()) do
        if child:IsA("GuiObject") then child:Destroy() end
    end
end

-- 결과 한 줄: [▶ 이름 .......... ☆]
local function addResult(index, id, name, resultMode)
    id = tostring(id)
    local row = Instance.new("Frame", scroll)
    row.Size = UDim2.new(1, 0, 0, 30)
    row.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
    row.BorderSizePixel = 0
    row.LayoutOrder = index

    local b = Instance.new("TextButton", row)
    b.Size = UDim2.new(1, -34, 1, 0)
    b.BackgroundTransparency = 1
    b.TextColor3 = Color3.fromRGB(255, 255, 255)
    b.Text = (resultMode == "pack" and "📦 " or "▶ ") .. name
    b.Font = Enum.Font.SourceSans
    b.TextSize = 12
    b.TextXAlignment = Enum.TextXAlignment.Left
    b.TextTruncate = Enum.TextTruncate.AtEnd
    Instance.new("UIPadding", b).PaddingLeft = UDim.new(0, 4)
    b.Activated:Connect(function()
        if resultMode == "pack" then
            task.spawn(applyPack, id, name)
        else
            task.spawn(playEmote, id, name)
        end
    end)

    local star = Instance.new("TextButton", row)
    star.Size = UDim2.new(0, 30, 1, 0)
    star.Position = UDim2.new(1, -32, 0, 0)
    star.BackgroundTransparency = 1
    star.TextColor3 = STAR_COLOR
    star.Font = Enum.Font.SourceSansBold
    star.TextSize = 20
    star.Text = findFav(resultMode, id) and STAR_ON or STAR_OFF
    star.Activated:Connect(function()
        local i = findFav(resultMode, id)
        if i then
            table.remove(favorites, i)
        else
            table.insert(favorites, 1, { kind = resultMode, id = id, name = name })
        end
        saveFavs()
        if mode == "fav" then
            refreshFavList()
        else
            star.Text = i and STAR_OFF or STAR_ON
        end
        setStatus(i and ("즐겨찾기에서 뺐어요: " .. name) or ("★ 즐겨찾기에 추가했어요: " .. name))
    end)
end

-- 카탈로그 검색 (sortName: Enum.CatalogSortType 이름)
local function catalogSearch(searchMode, keyword, sortName)
    local AES = game:GetService("AvatarEditorService")
    local params = CatalogSearchParams.new()
    params.SearchKeyword = keyword
    if searchMode == "pack" then
        params.BundleTypes = { Enum.BundleType.Animations }
    else
        params.AssetTypes = { Enum.AvatarAssetType.EmoteAnimation }
    end
    params.SortType = Enum.CatalogSortType[sortName]
    params.Limit = 30
    return AES:SearchCatalog(params):GetCurrentPage()
end

local function showItems(items, searchMode)
    for i, item in ipairs(items) do
        addResult(i, tostring(item.Id), tostring(item.Name or item.Id), searchMode)
    end
end

-- 검색어가 없을 때 보여 줄 인기 추천 (한 번 불러오면 저장해 두고 다시 씀)
local recommendCache = {}

local function fetchRecommended(searchMode)
    if recommendCache[searchMode] then return recommendCache[searchMode] end
    local tries = {
        { "", "MostFavorited" },  -- 마켓플레이스 인기순 (즐겨찾기 많은 순)
        { "", "Relevance" },
        { searchMode == "pack" and "animation" or "dance", "Relevance" },
    }
    local lastErr = "결과 없음"
    for _, t in ipairs(tries) do
        local ok, items = pcall(catalogSearch, searchMode, t[1], t[2])
        if ok and items and #items > 0 then
            recommendCache[searchMode] = items
            return items
        end
        if not ok then lastErr = items end
    end
    return nil, lastErr
end

local function showRecommended()
    local searchMode = mode
    if searchMode ~= "emote" and searchMode ~= "pack" then return end
    local label = searchMode == "pack" and "모션팩" or "이모트"
    clearResults()
    local gen = resultGen
    setStatus("인기 " .. label .. " 불러오는 중...")
    local items, err = fetchRecommended(searchMode)
    if gen ~= resultGen then return end -- 그 사이 다른 탭/검색으로 바뀜
    if not items then
        setStatus("추천 목록을 불러오지 못했어요: " .. tostring(err))
        return
    end
    showItems(items, searchMode)
    setStatus("🔥 인기 " .. label .. " " .. #items .. "개 - 눌러서 " .. (searchMode == "pack" and "적용" or "재생") .. ", ☆로 즐겨찾기")
end

local function doSearch()
    if mode == "sync" then refreshSyncList() return end
    if mode == "fav" then refreshFavList() return end
    local keyword = searchBox.Text
    if keyword:match("^%s*$") then
        showRecommended()
        return
    end
    local searchMode = mode
    clearResults()
    local gen = resultGen

    -- 숫자만 입력하면 그 ID를 바로 목록에 추가
    if keyword:match("^%d+$") then
        addResult(1, keyword, "ID " .. keyword, searchMode)
        setStatus("ID 항목: 눌러서 적용하세요")
        return
    end

    setStatus("검색 중...")
    local ok, items = pcall(catalogSearch, searchMode, keyword, "Relevance")
    if gen ~= resultGen then return end

    if not ok then
        setStatus("검색 실패: " .. tostring(items))
    elseif not items or #items == 0 then
        setStatus("검색 결과가 없어요")
    else
        showItems(items, searchMode)
        setStatus(#items .. "개 결과 - 눌러서 " .. (searchMode == "pack" and "적용" or "재생") .. ", ☆로 즐겨찾기")
    end
end

-- [즐겨찾기] 탭 목록 (위 칸에 적으면 이름으로 걸러 줌)
refreshFavList = function()
    clearResults()
    local filter = string.lower(searchBox.Text)
    local n = 0
    for _, f in ipairs(favorites) do
        if filter == "" or string.find(string.lower(f.name), filter, 1, true) then
            n += 1
            addResult(n, f.id, f.name, f.kind)
        end
    end
    if #favorites == 0 then
        setStatus("즐겨찾기가 비어 있어요 - 이모트/모션팩 목록에서 ☆를 누르세요")
    elseif n == 0 then
        setStatus("찾는 즐겨찾기가 없어요")
    else
        setStatus("★ 즐겨찾기 " .. n .. "개 - 눌러서 재생/적용, ★를 누르면 빠짐")
    end
end

table.insert(conns, emoteTab.Activated:Connect(function()
    mode = "emote"
    refreshTabs()
    task.spawn(doSearch) -- 검색어가 있으면 그걸로 검색, 없으면 인기 추천
end))

table.insert(conns, packTab.Activated:Connect(function()
    mode = "pack"
    refreshTabs()
    task.spawn(doSearch)
end))

table.insert(conns, favTab.Activated:Connect(function()
    mode = "fav"
    refreshTabs()
    refreshFavList()
end))

table.insert(conns, searchBtn.Activated:Connect(function()
    task.spawn(doSearch)
end))

table.insert(conns, searchBox.FocusLost:Connect(function(enterPressed)
    if enterPressed then task.spawn(doSearch) end
end))

table.insert(conns, searchBox:GetPropertyChangedSignal("Text"):Connect(function()
    if mode == "fav" then
        refreshFavList()
    elseif (mode == "emote" or mode == "pack") and searchBox.Text == "" then
        task.spawn(showRecommended) -- 검색어를 지우면 다시 인기 추천
    end
end))

task.spawn(showRecommended) -- 처음 열었을 때 바로 인기 이모트가 보이게

table.insert(conns, stopBtn.Activated:Connect(function()
    lastEmoteId = nil
    stopSync()
    stopMotion()
    setStatus("이모트 정지됨")
end))

table.insert(conns, restoreBtn.Activated:Connect(restoreDefault))

---------------------------------------------------------------
-- 춤 싱크: 다른 플레이어가 추는 춤을 같은 지점부터 따라 추기
---------------------------------------------------------------
local SyncUIS = game:GetService("UserInputService")
local MPS = game:GetService("MarketplaceService")

local SYNC_INTERVAL = 0.5     -- 몇 초마다 상대와 비교해서 다시 맞출지
local SYNC_TOLERANCE = 0.05   -- 이 시간(초)보다 많이 어긋났을 때만 다시 맞춤
local OFFSET_MIN, OFFSET_MAX, OFFSET_STEP = -0.5, 0.5, 0.01

-- 걷기/달리기 같은 기본 동작은 따라 하지 않음 (Animate 스크립트의 폴더 이름)
local MOVE_FOLDERS = {
    idle = true, walk = true, run = true, jump = true, fall = true, climb = true,
    swim = true, swimidle = true, sit = true, toolnone = true, toolslash = true, toollunge = true,
}

local syncTarget = nil      -- 따라 출 플레이어
local syncOffset = 0        -- 시간 보정(초), +면 내 춤을 앞당김
local syncAnimId = nil      -- 지금 따라 추는 춤의 AnimationId
local syncAnimator = nil    -- 그 춤을 불러온 내 Animator (리스폰 감지용)
local syncFailId = nil      -- 이 게임에서 재생이 막힌 춤
local lastCompare = 0
local animNames = {}        -- [숫자 ID] = 춤 이름

local updateNowLabel

local function animName(animId)
    local id = tonumber(string.match(animId or "", "%d+"))
    if not id then return "알 수 없음" end
    if animNames[id] then return animNames[id] end
    animNames[id] = "ID " .. id
    task.spawn(function()
        local ok, info = pcall(function()
            return MPS:GetProductInfo(id, Enum.InfoType.Asset)
        end)
        if ok and info and info.Name and info.Name ~= "" then
            animNames[id] = info.Name
            updateNowLabel()
        end
    end)
    return animNames[id]
end

updateNowLabel = function()
    if not syncTarget then
        nowLabel.Text = "싱크 대상: 없음 (아래에서 선택)\n춤: -"
        return
    end
    local dance
    if syncFailId then
        dance = animName(syncFailId) .. " (이 게임에서 재생 불가)"
    elseif syncAnimId then
        dance = animName(syncAnimId)
    else
        dance = "대기 중 (상대가 춤을 추지 않음)"
    end
    nowLabel.Text = "싱크 대상: " .. syncTarget.DisplayName .. " (@" .. syncTarget.Name .. ")\n춤: " .. dance
end

-- 상대가 지금 추고 있는 춤 트랙 찾기
local function findDanceTrack(plr)
    local char = plr and plr.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local animator = hum and hum:FindFirstChildOfClass("Animator")
    if not animator then return nil end

    local skip = {}
    local animate = char:FindFirstChild("Animate")
    if animate then
        for _, f in ipairs(animate:GetChildren()) do
            if MOVE_FOLDERS[string.lower(f.Name)] then
                for _, a in ipairs(f:GetDescendants()) do
                    if a:IsA("Animation") then skip[a.AnimationId] = true end
                end
            end
        end
    end

    local best, bestPri, bestW = nil, -math.huge, -1
    for _, t in ipairs(animator:GetPlayingAnimationTracks()) do
        local a = t.Animation
        local id = a and a.AnimationId
        if id and id ~= "" and not skip[id] and t.IsPlaying and t.Length > 0 then
            -- Core(기본 동작용)는 가장 낮게 취급
            local pri = (t.Priority == Enum.AnimationPriority.Core) and -1 or t.Priority.Value
            local w = t.WeightCurrent
            if pri > bestPri or (pri == bestPri and w > bestW) then
                best, bestPri, bestW = t, pri, w
            end
        end
    end
    return best
end

-- 상대 재생 위치 + 보정값 = 내가 있어야 할 재생 위치
local function desiredTime(src)
    local len = src.Length
    local t = src.TimePosition + syncOffset * src.Speed
    if len <= 0 then return 0 end
    if src.Looped then return t % len end
    return math.clamp(t, 0, len - 0.01)
end

local function syncStep()
    local target = syncTarget
    local src = findDanceTrack(target)
    local animator = getAnimator()

    if not src or not animator then
        if syncAnimId or syncFailId then
            syncAnimId, syncAnimator, syncFailId = nil, nil, nil
            stopMotion()
            updateNowLabel()
        end
        return
    end

    local id = src.Animation.AnimationId
    if id == syncFailId then return end
    syncFailId = nil

    local mine = currentTrack
    if id ~= syncAnimId or syncAnimator ~= animator or not (mine and mine.IsPlaying) then
        -- 새 춤 불러오기
        stopMotion()
        local ok, track = pcall(function()
            local a = Instance.new("Animation")
            a.AnimationId = id
            return animator:LoadAnimation(a)
        end)
        if ok and track then
            local waited = 0
            while track.Length == 0 and waited < 2 do
                task.wait(0.1)
                waited += 0.1
            end
        end
        if syncTarget ~= target then
            if ok and track then pcall(function() track:Destroy() end) end
            return
        end
        if not ok or not track or track.Length == 0 then
            if ok and track then pcall(function() track:Destroy() end) end
            syncAnimId, syncFailId = nil, id
            updateNowLabel()
            return
        end
        pcall(function()
            track.Priority = Enum.AnimationPriority.Action4
            track.Looped = src.Looped
            track:Play(0.1)
            track:AdjustSpeed(src.Speed)
            track.TimePosition = desiredTime(src)
        end)
        currentTrack = track
        syncAnimId, syncAnimator = id, animator
        lastCompare = os.clock()
        updateNowLabel()
        return
    end

    -- 일정 간격으로 상대와 비교해서 다시 맞추기
    if os.clock() - lastCompare < SYNC_INTERVAL then return end
    lastCompare = os.clock()
    pcall(function()
        if math.abs(mine.Speed - src.Speed) > 0.01 then mine:AdjustSpeed(src.Speed) end
        local want = desiredTime(src)
        local d = want - mine.TimePosition
        if src.Looped and src.Length > 0 then
            d = (d + src.Length / 2) % src.Length - src.Length / 2
        end
        if math.abs(d) > SYNC_TOLERANCE * math.max(math.abs(src.Speed), 0.01) then
            mine.TimePosition = want
        end
    end)
end

-- 시간 보정 슬라이더
local function setOffset(v)
    v = math.floor(v / OFFSET_STEP + 0.5) * OFFSET_STEP
    v = math.clamp(math.floor(v * 100 + 0.5) / 100, OFFSET_MIN, OFFSET_MAX)
    syncOffset = v
    local half = (OFFSET_MAX - OFFSET_MIN)
    if v >= 0 then
        offFill.Position = UDim2.new(0.5, 0, 0, 0)
        offFill.Size = UDim2.new(v / half, 0, 1, 0)
    else
        offFill.Position = UDim2.new(0.5 + v / half, 0, 0, 0)
        offFill.Size = UDim2.new(-v / half, 0, 1, 0)
    end
    offLabel.Text = string.format("시간 보정 %+.2f초 (늦으면 +)", v)
    lastCompare = 0 -- 바로 다시 맞춤
end

local function offsetFromInput(input)
    local rel = math.clamp((input.Position.X - offTrack.AbsolutePosition.X) / offTrack.AbsoluteSize.X, 0, 1)
    setOffset(OFFSET_MIN + rel * (OFFSET_MAX - OFFSET_MIN))
end

local offDrag
table.insert(conns, offTrack.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch
        or input.UserInputType == Enum.UserInputType.MouseButton1 then
        offDrag = input
        offsetFromInput(input)
        local c
        c = input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                offDrag = nil
                c:Disconnect()
            end
        end)
    end
end))
table.insert(conns, SyncUIS.InputChanged:Connect(function(input)
    if not offDrag then return end
    if input == offDrag
        or (offDrag.UserInputType == Enum.UserInputType.MouseButton1
            and input.UserInputType == Enum.UserInputType.MouseMovement) then
        offsetFromInput(input)
    end
end))
setOffset(0)

-- 플레이어 목록
refreshSyncList = function()
    for _, child in ipairs(syncList:GetChildren()) do
        if child:IsA("TextButton") then child:Destroy() end
    end
    local searchText = string.lower(searchBox.Text)
    local index = 1
    for _, other in ipairs(Players:GetPlayers()) do
        if other ~= p and (searchText == ""
            or string.find(string.lower(other.Name), searchText, 1, true)
            or string.find(string.lower(other.DisplayName), searchText, 1, true)) then
            local b = Instance.new("TextButton", syncList)
            b.Size = UDim2.new(1, 0, 0, 30)
            b.BorderSizePixel = 0
            b.Font = Enum.Font.SourceSans
            b.TextSize = 12
            b.TextXAlignment = Enum.TextXAlignment.Left
            b.TextTruncate = Enum.TextTruncate.AtEnd
            b.LayoutOrder = index
            if syncTarget == other then
                b.Text = "🎵 [싱크 중] " .. other.DisplayName .. " (@" .. other.Name .. ")"
                b.BackgroundColor3 = Color3.fromRGB(35, 85, 35)
                b.TextColor3 = Color3.fromRGB(120, 255, 120)
            else
                b.Text = "👤 " .. other.DisplayName .. " (@" .. other.Name .. ")"
                b.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
                b.TextColor3 = Color3.fromRGB(255, 255, 255)
            end
            b.Activated:Connect(function()
                if syncTarget == other then
                    stopSync()
                    setStatus("싱크 해제됨")
                    return
                end
                stopSync()
                lastEmoteId = nil -- 싱크를 시작하면 이모트 유지는 끝냄
                syncTarget = other
                lastCompare = 0
                updateNowLabel()
                refreshSyncList()
                setStatus("싱크 시작: " .. other.DisplayName)
            end)
            index += 1
        end
    end
end

stopSync = function()
    if not syncTarget and not syncAnimId then return end
    syncTarget = nil
    syncAnimId, syncAnimator, syncFailId = nil, nil, nil
    stopMotion()
    updateNowLabel()
    refreshSyncList()
end

table.insert(conns, unsyncBtn.Activated:Connect(function()
    stopSync()
    setStatus("싱크 해제됨")
end))

table.insert(conns, syncTab.Activated:Connect(function()
    mode = "sync"
    refreshTabs()
    clearResults()
    refreshSyncList()
    setStatus("싱크: 따라 출 사람을 고르세요 (위 칸에 이름 검색)")
end))

table.insert(conns, searchBox:GetPropertyChangedSignal("Text"):Connect(function()
    if mode == "sync" then refreshSyncList() end
end))

table.insert(conns, Players.PlayerAdded:Connect(function()
    if mode == "sync" then refreshSyncList() end
end))

table.insert(conns, Players.PlayerRemoving:Connect(function(plr)
    if plr == syncTarget then
        stopSync()
        setStatus("싱크 대상이 나갔어요")
    end
    task.defer(function()
        if mode == "sync" then refreshSyncList() end
    end)
end))

local syncAlive = true
task.spawn(function()
    while syncAlive do
        if syncTarget then
            local ok, err = pcall(syncStep)
            if not ok then warn("[MotionSearch] 싱크 오류: " .. tostring(err)) end
        end
        task.wait(0.1)
    end
end)

---------------------------------------------------------------
-- 켜기/끄기
---------------------------------------------------------------
local panelOn = false
table.insert(conns, btn.Activated:Connect(function()
    panelOn = not panelOn
    btn.Text = panelOn and "모션검색 : ON" or "모션검색 : OFF"
    btn.BackgroundColor3 = panelOn and Color3.fromRGB(30, 100, 30) or Color3.fromRGB(45, 45, 45)
    panel.Visible = panelOn
end))

env.MC_MotionSearch_Cleanup = function()
    syncAlive = false
    emoteAlive = false
    lastEmoteId = nil
    stopSync()
    stopMotion()
    for _, c in ipairs(conns) do c:Disconnect() end
    gui:Destroy()
end
