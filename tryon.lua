local Players = game:GetService("Players")
local AES = game:GetService("AvatarEditorService")
local MPS = game:GetService("MarketplaceService")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

local env = (getgenv and getgenv()) or {}
if env.MC_TryOn_Cleanup then pcall(env.MC_TryOn_Cleanup) end

local parent = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}

local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_TryOn"
gui.ResetOnSpawn = false
gui.Parent = parent

-- 위치: 왼쪽 줄 (아래에서 드롭 60 → 연속배트 110 → 핑 → (이동 조이스틱 자리) → 입어보기 440 → 자동채팅 490 → 잠수방지 540 → 모션검색 590)
local btn = Instance.new("TextButton", gui)
btn.Size = UDim2.new(0, 140, 0, 40)
btn.Position = UDim2.new(0, 20, 1, -440)
btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
btn.TextColor3 = Color3.fromRGB(255, 255, 255)
btn.Font = Enum.Font.SourceSansBold
btn.TextSize = 13

local NAME = "입어보기"

-- 입어보기 창 (버튼 오른쪽, 화면 세로 가운데)
local panel = Instance.new("Frame", gui)
panel.Size = UDim2.new(0, 260, 0, 380)
panel.Position = UDim2.new(0, 170, 0.5, -190)
panel.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
panel.BorderSizePixel = 0
panel.Visible = false

local searchBox = Instance.new("TextBox", panel)
searchBox.Size = UDim2.new(1, -75, 0, 30)
searchBox.Position = UDim2.new(0, 5, 0, 5)
searchBox.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
searchBox.BorderSizePixel = 0
searchBox.TextColor3 = Color3.fromRGB(255, 255, 255)
searchBox.PlaceholderColor3 = Color3.fromRGB(150, 150, 150)
searchBox.PlaceholderText = "아이템 검색 (이름 또는 ID)..."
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

-- 종류 탭
local accTab = Instance.new("TextButton", panel)
accTab.Size = UDim2.new(0.5, -7, 0, 24)
accTab.Position = UDim2.new(0, 5, 0, 40)
accTab.BorderSizePixel = 0
accTab.TextColor3 = Color3.fromRGB(255, 255, 255)
accTab.Text = "🎩 액세서리"
accTab.Font = Enum.Font.SourceSansBold
accTab.TextSize = 12

local clothTab = Instance.new("TextButton", panel)
clothTab.Size = UDim2.new(0.5, -7, 0, 24)
clothTab.Position = UDim2.new(0.5, 2, 0, 40)
clothTab.BorderSizePixel = 0
clothTab.TextColor3 = Color3.fromRGB(255, 255, 255)
clothTab.Text = "👕 옷"
clothTab.Font = Enum.Font.SourceSansBold
clothTab.TextSize = 12

-- 미리보기 (선택한 아이템)
local preview = Instance.new("Frame", panel)
preview.Size = UDim2.new(1, -10, 0, 84)
preview.Position = UDim2.new(0, 5, 0, 70)
preview.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
preview.BorderSizePixel = 0

local previewImg = Instance.new("ImageLabel", preview)
previewImg.Size = UDim2.new(0, 80, 0, 80)
previewImg.Position = UDim2.new(0, 2, 0, 2)
previewImg.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
previewImg.BorderSizePixel = 0
previewImg.ScaleType = Enum.ScaleType.Fit
previewImg.Image = ""

local previewName = Instance.new("TextLabel", preview)
previewName.Size = UDim2.new(1, -92, 0, 44)
previewName.Position = UDim2.new(0, 88, 0, 2)
previewName.BackgroundTransparency = 1
previewName.TextColor3 = Color3.fromRGB(255, 255, 255)
previewName.Font = Enum.Font.SourceSansBold
previewName.TextSize = 12
previewName.TextWrapped = true
previewName.TextXAlignment = Enum.TextXAlignment.Left
previewName.TextYAlignment = Enum.TextYAlignment.Top
previewName.Text = "아이템을 검색하고 눌러 보세요"

local wearBtn = Instance.new("TextButton", preview)
wearBtn.Size = UDim2.new(1, -92, 0, 30)
wearBtn.Position = UDim2.new(0, 88, 1, -34)
wearBtn.BackgroundColor3 = Color3.fromRGB(30, 100, 30)
wearBtn.BorderSizePixel = 0
wearBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
wearBtn.Text = "👕 입어보기"
wearBtn.Font = Enum.Font.SourceSansBold
wearBtn.TextSize = 12
wearBtn.Visible = false

-- 검색 결과 (썸네일 격자)
local scroll = Instance.new("ScrollingFrame", panel)
scroll.Size = UDim2.new(1, -10, 1, -225)
scroll.Position = UDim2.new(0, 5, 0, 160)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
scroll.ScrollBarThickness = 5

local grid = Instance.new("UIGridLayout", scroll)
grid.CellSize = UDim2.new(0, 76, 0, 92)
grid.CellPadding = UDim2.new(0, 4, 0, 4)
grid.SortOrder = Enum.SortOrder.LayoutOrder

table.insert(conns, grid:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
    scroll.CanvasSize = UDim2.new(0, 0, 0, grid.AbsoluteContentSize.Y + 6)
end))

local undressBtn = Instance.new("TextButton", panel)
undressBtn.Size = UDim2.new(1, -10, 0, 28)
undressBtn.Position = UDim2.new(0, 5, 1, -60)
undressBtn.BackgroundColor3 = Color3.fromRGB(90, 40, 40)
undressBtn.BorderSizePixel = 0
undressBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
undressBtn.Text = "↺ 입어본 것 모두 벗기"
undressBtn.Font = Enum.Font.SourceSansBold
undressBtn.TextSize = 12

local status = Instance.new("TextLabel", panel)
status.Size = UDim2.new(1, -10, 0, 26)
status.Position = UDim2.new(0, 5, 1, -29)
status.BackgroundTransparency = 1
status.TextColor3 = Color3.fromRGB(180, 180, 180)
status.Font = Enum.Font.SourceSans
status.TextSize = 11
status.TextWrapped = true
status.TextXAlignment = Enum.TextXAlignment.Left
status.Text = "입어본 모습은 내 화면에만 보여요"

local function setStatus(t) status.Text = t end

local function thumb(id)
    return "rbxthumb://type=Asset&id=" .. tostring(id) .. "&w=150&h=150"
end

---------------------------------------------------------------
-- 입어보기 / 벗기 (내 화면에서만)
---------------------------------------------------------------
local tried = {}          -- [아이템 ID] = {추가한 오브젝트들}
local replaced = {}       -- 입어보느라 잠깐 빼 둔 원래 옷 {obj, parent}

local CLOTHING_CLASSES = { Shirt = true, Pants = true, ShirtGraphic = true }

-- AddAccessory가 안 붙였을 때 직접 붙이기 (같은 이름의 Attachment끼리 연결)
local function weldAccessory(char, acc)
    local handle = acc:FindFirstChild("Handle")
    if not handle then return end
    if handle:FindFirstChildWhichIsA("JointInstance") or handle:FindFirstChildWhichIsA("WeldConstraint") then return end
    local att = handle:FindFirstChildOfClass("Attachment")
    if not att then return end
    local target
    for _, d in ipairs(char:GetDescendants()) do
        if d:IsA("Attachment") and d.Name == att.Name and not d:IsDescendantOf(acc) then
            target = d
            break
        end
    end
    if not target then return end
    handle.CFrame = target.WorldCFrame * att.CFrame:Inverse()
    local w = Instance.new("Weld")
    w.Part0 = target.Parent
    w.Part1 = handle
    w.C0 = target.CFrame
    w.C1 = att.CFrame
    w.Parent = handle
end

local function isTried(id) return tried[tostring(id)] ~= nil end

local function takeOff(id)
    id = tostring(id)
    local list = tried[id]
    if not list then return end
    for _, o in ipairs(list) do pcall(function() o:Destroy() end) end
    tried[id] = nil
    -- 옷을 벗으면, 남아 있는 같은 종류 옷이 없을 때 원래 옷 되돌리기
    local char = p.Character
    for i = #replaced, 1, -1 do
        local r = replaced[i]
        if char and r.parent == char and not char:FindFirstChildOfClass(r.obj.ClassName) then
            pcall(function() r.obj.Parent = char end)
            table.remove(replaced, i)
        end
    end
end

local function takeOffAll()
    for id in pairs(tried) do takeOff(id) end
    local char = p.Character
    for _, r in ipairs(replaced) do
        if char and r.parent == char then pcall(function() r.obj.Parent = char end) end
    end
    table.clear(replaced)
end

local function tryOn(id, name)
    id = tostring(id)
    local char = p.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then setStatus("캐릭터를 찾을 수 없어요") return false end
    if isTried(id) then takeOff(id) end

    setStatus("불러오는 중: " .. name)
    local ok, objs = pcall(function() return game:GetObjects("rbxassetid://" .. id) end)
    if not ok or not objs or #objs == 0 then
        setStatus("불러오지 못했어요: " .. name)
        return false
    end

    local added = {}
    for _, o in ipairs(objs) do
        if o:IsA("Accessory") then
            local okAdd = pcall(function() hum:AddAccessory(o) end)
            if not okAdd or o.Parent ~= char then o.Parent = char end
            pcall(weldAccessory, char, o)
            table.insert(added, o)
        elseif CLOTHING_CLASSES[o.ClassName] then
            -- 같은 종류의 원래 옷은 잠깐 빼 두고 새 옷 입히기
            for _, cur in ipairs(char:GetChildren()) do
                if cur.ClassName == o.ClassName then
                    local mine = false
                    for _, list in pairs(tried) do
                        for _, t in ipairs(list) do if t == cur then mine = true end end
                    end
                    if mine then
                        cur:Destroy()
                    else
                        table.insert(replaced, { obj = cur, parent = char })
                        cur.Parent = nil
                    end
                end
            end
            o.Parent = char
            table.insert(added, o)
        else
            pcall(function() o:Destroy() end)
        end
    end

    if #added == 0 then
        setStatus("이 아이템은 입어볼 수 없는 종류예요")
        return false
    end
    -- 다른 아이템에서 같은 종류 옷을 입었던 기록 정리
    for otherId, list in pairs(tried) do
        for i = #list, 1, -1 do
            if not list[i].Parent then table.remove(list, i) end
        end
        if #list == 0 then tried[otherId] = nil end
    end
    tried[id] = added
    setStatus("입어봄: " .. name .. " (내 화면에서만 보여요)")
    return true
end

-- 리스폰하면 새 캐릭터라 입어본 기록은 초기화
table.insert(conns, p.CharacterAdded:Connect(function()
    table.clear(tried)
    table.clear(replaced)
end))

---------------------------------------------------------------
-- 미리보기 선택
---------------------------------------------------------------
local selectedId, selectedName = nil, nil

local function refreshWearBtn()
    if not selectedId then
        wearBtn.Visible = false
        return
    end
    wearBtn.Visible = true
    if isTried(selectedId) then
        wearBtn.Text = "✖ 벗기"
        wearBtn.BackgroundColor3 = Color3.fromRGB(90, 40, 40)
    else
        wearBtn.Text = "👕 입어보기"
        wearBtn.BackgroundColor3 = Color3.fromRGB(30, 100, 30)
    end
end

local function selectItem(id, name)
    selectedId, selectedName = tostring(id), name
    previewImg.Image = thumb(id)
    previewName.Text = name
    refreshWearBtn()
end

local wearing = false
table.insert(conns, wearBtn.Activated:Connect(function()
    if not selectedId or wearing then return end
    wearing = true
    task.spawn(function()
        if isTried(selectedId) then
            takeOff(selectedId)
            setStatus("벗음: " .. selectedName)
        else
            tryOn(selectedId, selectedName)
        end
        refreshWearBtn()
        wearing = false
    end)
end))

table.insert(conns, undressBtn.Activated:Connect(function()
    takeOffAll()
    refreshWearBtn()
    setStatus("입어본 것을 모두 벗었어요")
end))

---------------------------------------------------------------
-- 카탈로그 검색
---------------------------------------------------------------
local ACC_TYPES = {
    Enum.AvatarAssetType.Hat, Enum.AvatarAssetType.HairAccessory, Enum.AvatarAssetType.FaceAccessory,
    Enum.AvatarAssetType.NeckAccessory, Enum.AvatarAssetType.ShoulderAccessory, Enum.AvatarAssetType.FrontAccessory,
    Enum.AvatarAssetType.BackAccessory, Enum.AvatarAssetType.WaistAccessory,
}
local CLOTH_TYPES = {
    Enum.AvatarAssetType.Shirt, Enum.AvatarAssetType.Pants, Enum.AvatarAssetType.TShirt,
}

local mode = "acc" -- "acc" | "cloth"
local function refreshTabs()
    accTab.BackgroundColor3 = mode == "acc" and Color3.fromRGB(30, 100, 30) or Color3.fromRGB(50, 50, 50)
    clothTab.BackgroundColor3 = mode == "cloth" and Color3.fromRGB(30, 100, 30) or Color3.fromRGB(50, 50, 50)
end
refreshTabs()

local function clearResults()
    for _, c in ipairs(scroll:GetChildren()) do
        if c:IsA("GuiButton") then c:Destroy() end
    end
end

local function addResult(i, id, name)
    local cell = Instance.new("ImageButton", scroll)
    cell.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
    cell.BorderSizePixel = 0
    cell.LayoutOrder = i
    cell.Image = ""

    local img = Instance.new("ImageLabel", cell)
    img.Size = UDim2.new(1, -6, 0, 66)
    img.Position = UDim2.new(0, 3, 0, 3)
    img.BackgroundTransparency = 1
    img.ScaleType = Enum.ScaleType.Fit
    img.Image = thumb(id)

    local lbl = Instance.new("TextLabel", cell)
    lbl.Size = UDim2.new(1, -4, 0, 20)
    lbl.Position = UDim2.new(0, 2, 1, -21)
    lbl.BackgroundTransparency = 1
    lbl.TextColor3 = Color3.fromRGB(230, 230, 230)
    lbl.Font = Enum.Font.SourceSans
    lbl.TextSize = 10
    lbl.TextTruncate = Enum.TextTruncate.AtEnd
    lbl.Text = name

    cell.Activated:Connect(function() selectItem(id, name) end)
end

local searching = false
local function doSearch()
    if searching then return end
    local keyword = searchBox.Text
    if keyword == "" then setStatus("검색어를 입력하세요") return end
    searching = true
    clearResults()

    -- 숫자만 입력하면 그 ID를 바로 미리보기
    if keyword:match("^%d+$") then
        local ok, info = pcall(function() return MPS:GetProductInfo(tonumber(keyword), Enum.InfoType.Asset) end)
        local name = (ok and info and info.Name) or ("ID " .. keyword)
        addResult(1, keyword, name)
        selectItem(keyword, name)
        setStatus("ID 항목: 입어보기를 눌러 보세요")
        searching = false
        return
    end

    setStatus("검색 중...")
    local searchMode = mode
    local ok, items = pcall(function()
        local params = CatalogSearchParams.new()
        params.SearchKeyword = keyword
        params.AssetTypes = (searchMode == "acc") and ACC_TYPES or CLOTH_TYPES
        params.SortType = Enum.CatalogSortType.Relevance
        params.Limit = 30
        return AES:SearchCatalog(params):GetCurrentPage()
    end)
    if not ok then
        setStatus("검색 실패: " .. tostring(items))
    elseif not items or #items == 0 then
        setStatus("검색 결과가 없어요")
    else
        local n = 0
        for _, item in ipairs(items) do
            if item.ItemType == nil or tostring(item.ItemType) == "Asset" then
                n += 1
                addResult(n, tostring(item.Id), tostring(item.Name or item.Id))
            end
        end
        setStatus(n .. "개 결과 - 눌러서 미리보기")
    end
    searching = false
end

table.insert(conns, accTab.Activated:Connect(function()
    mode = "acc"
    refreshTabs()
    clearResults()
    setStatus("액세서리 검색: 이름을 입력하세요")
end))
table.insert(conns, clothTab.Activated:Connect(function()
    mode = "cloth"
    refreshTabs()
    clearResults()
    setStatus("옷 검색: 이름을 입력하세요 (셔츠/바지/티셔츠)")
end))
table.insert(conns, searchBtn.Activated:Connect(function() task.spawn(doSearch) end))
table.insert(conns, searchBox.FocusLost:Connect(function(enter)
    if enter then task.spawn(doSearch) end
end))

---------------------------------------------------------------
-- 켜기/끄기 (창 열기/닫기)
---------------------------------------------------------------
local panelOn = false
local function refreshBtn()
    btn.Text = NAME .. " : " .. (panelOn and "ON" or "OFF")
    btn.BackgroundColor3 = panelOn and Color3.fromRGB(30, 100, 30) or Color3.fromRGB(45, 45, 45)
end
refreshBtn()

local function toggle()
    panelOn = not panelOn
    panel.Visible = panelOn
    refreshBtn()
end

table.insert(conns, btn.Activated:Connect(toggle))

env.MC_TryOn_Cleanup = function()
    takeOffAll()
    for _, c in ipairs(conns) do c:Disconnect() end
    gui:Destroy()
end
