local Players = game:GetService("Players")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

local env = (getgenv and getgenv()) or {}
if env.MC_MotionSearch_Cleanup then pcall(env.MC_MotionSearch_Cleanup) end

local parent = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}

local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_MotionSearch"
gui.ResetOnSpawn = false
gui.Parent = parent

---------------------------------------------------------------
-- 왼쪽 버튼 + 검색 창
---------------------------------------------------------------
local btn = Instance.new("TextButton", gui)
btn.Size = UDim2.new(0, 140, 0, 40)
btn.Position = UDim2.new(0, 20, 0.5, -20)
btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
btn.TextColor3 = Color3.fromRGB(255, 255, 255)
btn.Text = "모션검색 : OFF"
btn.Font = Enum.Font.SourceSansBold
btn.TextSize = 13

local panel = Instance.new("Frame", gui)
panel.Size = UDim2.new(0, 260, 0, 330)
panel.Position = UDim2.new(0, 170, 0.5, -165)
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

local scroll = Instance.new("ScrollingFrame", panel)
scroll.Size = UDim2.new(1, -10, 1, -110)
scroll.Position = UDim2.new(0, 5, 0, 40)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
scroll.ScrollBarThickness = 5

local uiList = Instance.new("UIListLayout", scroll)
uiList.SortOrder = Enum.SortOrder.LayoutOrder
uiList.Padding = UDim.new(0, 4)

table.insert(conns, uiList:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
    scroll.CanvasSize = UDim2.new(0, 0, 0, uiList.AbsoluteContentSize.Y + 10)
end))

local stopBtn = Instance.new("TextButton", panel)
stopBtn.Size = UDim2.new(1, -10, 0, 28)
stopBtn.Position = UDim2.new(0, 5, 1, -65)
stopBtn.BackgroundColor3 = Color3.fromRGB(90, 40, 40)
stopBtn.BorderSizePixel = 0
stopBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
stopBtn.Text = "■ 모션 정지"
stopBtn.Font = Enum.Font.SourceSansBold
stopBtn.TextSize = 12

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
-- 모션 재생
---------------------------------------------------------------
local currentTrack = nil

local function stopMotion()
    if currentTrack then
        pcall(function() currentTrack:Stop(0.2) end)
        currentTrack = nil
    end
end

local function getAnimator()
    local c = p.Character
    local h = c and c:FindFirstChildOfClass("Humanoid")
    return h and h:FindFirstChildOfClass("Animator")
end

-- 마켓플레이스 에셋에서 실제 Animation ID 목록을 꺼냄
local function resolveAnimIds(assetId)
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
    -- 위 방법으로 못 찾으면 에셋 ID를 그대로 시도
    table.insert(ids, "rbxassetid://" .. assetId)
    return ids
end

local busy = false

local function playMotion(assetId, name)
    if busy then return end
    busy = true
    setStatus("불러오는 중: " .. name)

    local animator = getAnimator()
    if not animator then
        setStatus("캐릭터를 찾을 수 없어요")
        busy = false
        return
    end

    stopMotion()
    local ids = resolveAnimIds(assetId)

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
-- 마켓플레이스 검색
---------------------------------------------------------------
local function clearResults()
    for _, child in ipairs(scroll:GetChildren()) do
        if child:IsA("TextButton") then child:Destroy() end
    end
end

local function addResult(index, assetId, name)
    local b = Instance.new("TextButton", scroll)
    b.Size = UDim2.new(1, 0, 0, 30)
    b.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
    b.BorderSizePixel = 0
    b.TextColor3 = Color3.fromRGB(255, 255, 255)
    b.Text = "▶ " .. name
    b.Font = Enum.Font.SourceSans
    b.TextSize = 12
    b.TextXAlignment = Enum.TextXAlignment.Left
    b.TextTruncate = Enum.TextTruncate.AtEnd
    b.LayoutOrder = index
    b.Activated:Connect(function()
        task.spawn(playMotion, assetId, name)
    end)
end

local searching = false

local function doSearch()
    if searching then return end
    local keyword = searchBox.Text
    if keyword == "" then
        setStatus("검색어를 입력하세요")
        return
    end
    searching = true
    clearResults()

    -- 숫자만 입력하면 그 ID를 바로 목록에 추가
    if keyword:match("^%d+$") then
        addResult(1, keyword, "ID " .. keyword)
        setStatus("ID 모션: 눌러서 재생하세요")
        searching = false
        return
    end

    setStatus("검색 중...")
    local ok, items = pcall(function()
        local AES = game:GetService("AvatarEditorService")
        local params = CatalogSearchParams.new()
        params.SearchKeyword = keyword
        params.AssetTypes = {Enum.AvatarAssetType.EmoteAnimation}
        params.SortType = Enum.CatalogSortType.Relevance
        params.Limit = 30
        local pages = AES:SearchCatalog(params)
        return pages:GetCurrentPage()
    end)

    if not ok then
        setStatus("검색 실패: " .. tostring(items))
    elseif not items or #items == 0 then
        setStatus("검색 결과가 없어요")
    else
        for i, item in ipairs(items) do
            addResult(i, tostring(item.Id), tostring(item.Name or item.Id))
        end
        setStatus(#items .. "개 결과 - 눌러서 재생")
    end
    searching = false
end

table.insert(conns, searchBtn.Activated:Connect(function()
    task.spawn(doSearch)
end))

table.insert(conns, searchBox.FocusLost:Connect(function(enterPressed)
    if enterPressed then task.spawn(doSearch) end
end))

table.insert(conns, stopBtn.Activated:Connect(function()
    stopMotion()
    setStatus("정지됨")
end))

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
    stopMotion()
    for _, c in ipairs(conns) do c:Disconnect() end
    gui:Destroy()
end
