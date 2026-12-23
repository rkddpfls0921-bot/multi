local Players = game:GetService("Players")
local rs = game:GetService("RunService")
local uis = game:GetService("UserInputService")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

-- 이전 실행된 잔여물 청소 (중복 실행 방지)
local env = (getgenv and getgenv()) or {}
if env.MC_Hitbox_Cleanup then pcall(env.MC_Hitbox_Cleanup) end

local parent = (gethui and gethui()) or p:WaitForChild("PlayerGui")
local conns = {}

local DEBUG = true              -- true: 안 끌려올 때 이유를 콘솔에 출력
local SAFE_ZONE_CHECK = true     -- false: 안전구역/보호막 판정을 끄고 모두 끌어옴 (테스트용)
local whitelist = {}        -- 제외 대상 (화이트리스트)
local priorityList = {}      -- 우선 공격 대상 리스트
local savedCFrames = {}      -- [Player] = 최초 CFrame
local savedHrps = {}         -- [Player] = 최초 위치 저장 시점의 HRP (리스폰 감지용)
local originMarkers = {}     -- [Player] = 최초 위치 표시용 Part
local currentActiveTarget = nil
local selectedTarget = nil    -- 단일 고정 타겟 (nil이면 우선순위/최단거리)
local activeTab = "Target"   -- "Target" | "Priority" | "Whitelist"
local featureOn = false

-- 제외(화이트리스트) / 우선 대상 목록 저장
--  * 실행기가 파일 저장을 지원하면 파일에 저장 → 다음에 접속해도 그대로 남음
--  * 지원하지 않으면 이번 실행 동안만 유지
--  * 이름은 바뀔 수 있어서 UserId로 기억함
local HttpService = game:GetService("HttpService")
local LIST_FILE = "MultiControl_HitboxLists.json"
local savedLists = { whitelist = {}, priority = {} } -- [UserId 문자열] = 마지막으로 본 이름

do
	local loaded
	if readfile and isfile then
		pcall(function()
			if isfile(LIST_FILE) then loaded = HttpService:JSONDecode(readfile(LIST_FILE)) end
		end)
	end
	loaded = loaded or env.MC_HitboxLists
	if type(loaded) == "table" then
		for _, key in ipairs({ "whitelist", "priority" }) do
			if type(loaded[key]) == "table" then
				for id, name in pairs(loaded[key]) do
					if tonumber(id) then savedLists[key][tostring(id)] = tostring(name) end
				end
			end
		end
	end
end

local function saveLists()
	env.MC_HitboxLists = savedLists
	if writefile then
		pcall(function() writefile(LIST_FILE, HttpService:JSONEncode(savedLists)) end)
	end
end

-- 지금 목록 상태를 저장 목록에 반영
local function syncSaved(plr)
	if not plr then return end
	local id = tostring(plr.UserId)
	savedLists.whitelist[id] = whitelist[plr] and plr.Name or nil
	savedLists.priority[id] = priorityList[plr] and plr.Name or nil
	saveLists()
end

-- 저장해 둔 사람이 서버에 있으면 목록에 다시 넣음
local function applySaved(plr)
	local id = tostring(plr.UserId)
	if savedLists.whitelist[id] then
		whitelist[plr] = true
		savedLists.whitelist[id] = plr.Name -- 이름이 바뀌었으면 새 이름으로
	elseif savedLists.priority[id] then
		priorityList[plr] = true
		savedLists.priority[id] = plr.Name
	end
end

for _, plr in ipairs(Players:GetPlayers()) do
	if plr ~= p then applySaved(plr) end
end

-- 자동 공격: "slap"이 이름에 들어간 도구만, 쿨타임이 돌 때마다 한 번씩만 공격
-- 쿨타임은 도구 안 Config 폴더의 값에서 읽음 (슬랩마다 다름): 도구.Config.<COOLDOWN_NAME>
local COOLDOWN_NAME = "Cooldown"     -- 일반 공격 쿨타임이 AbilityCooldown 쪽이면 이 값을 "AbilityCooldown"으로 바꾸세요
local COOLDOWN_SCALE = 1             -- 값이 초 단위가 아니면 환산 (예: 10분의 1초 단위면 0.1)
local COOLDOWN_MARGIN = 0.05         -- 쿨타임이 끝난 직후 한 박자 여유(초)
local DEFAULT_COOLDOWN = 3           -- Config 값을 못 읽을 때 쓸 쿨타임(초)

-- 대상을 내 앞 몇 스터드에 고정할지
local PULL_DISTANCE = 2

local lastHit = setmetatable({}, {__mode = "k"})  -- [Tool] = 마지막 공격 시각

local function isSlapTool(t)
	return t and t:IsA("Tool") and string.find(string.lower(t.Name), "slap", 1, true) ~= nil
end

local function getCooldown(tool)
	local cfg = tool:FindFirstChild("Config")
	local v = cfg and cfg:FindFirstChild(COOLDOWN_NAME)
	local n = v and tonumber(v.Value)
	if not n then
		n = tonumber(tool:GetAttribute(COOLDOWN_NAME))
	end
	if n then return n * COOLDOWN_SCALE end
	return DEFAULT_COOLDOWN
end

-- ===== 안전구역 판정 (이 게임 구조 기준) =====
-- 안전구역 = Workspace.SAFEZONES 폴더 안의 파트들 + "SAFE ZONE" 모델 안의 SafeZone 파트들
-- (SafeText 같은 글자 파트는 제외). 대상이 이 파트 영역 안에 있으면 안전구역으로 봄.
local zoneParts = {}
local lastZoneScan = -math.huge
local ZONE_RESCAN = 10      -- 몇 초마다 구역 목록을 다시 찾을지
local ZONE_MARGIN = 1       -- 가로/세로(X,Z) 경계 여유(스터드)
local ZONE_MARGIN_Y = 6     -- 높이(Y) 여유: 얇은 바닥 파트(두께 5) 위에 서 있는 사람도 구역 안으로 판정

local function isZoneName(name)
	local n = string.lower(name)
	return n == "safezones" or n == "safe zone" or n == "safezone"
end

local function addZoneParts(root)
	if root:IsA("BasePart") and not string.find(string.lower(root.Name), "text", 1, true) then
		table.insert(zoneParts, root)
	end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") and not string.find(string.lower(d.Name), "text", 1, true) then
			table.insert(zoneParts, d)
		end
	end
end

local function scanZones(parent, depth)
	for _, c in ipairs(parent:GetChildren()) do
		if isZoneName(c.Name) then
			addZoneParts(c)
		elseif depth < 3 and (c:IsA("Folder") or c:IsA("Model"))
			and c.Name ~= "TowerCase" and not c:FindFirstChildOfClass("Humanoid") then
			scanZones(c, depth + 1)
		end
	end
end

local function refreshZones(force)
	local now = os.clock()
	if not force and now - lastZoneScan < ZONE_RESCAN then return end
	lastZoneScan = now
	table.clear(zoneParts)
	scanZones(workspace, 1)
end

-- 좌표가 안전구역 파트 안에 있는지
local function posInSafeZone(pos)
	for _, part in ipairs(zoneParts) do
		if part.Parent then
			local lp = part.CFrame:PointToObjectSpace(pos)
			local h = part.Size * 0.5
			if math.abs(lp.X) <= h.X + ZONE_MARGIN
				and math.abs(lp.Y) <= h.Y + ZONE_MARGIN_Y
				and math.abs(lp.Z) <= h.Z + ZONE_MARGIN then
				return true
			end
		end
	end
	return false
end

-- 대상이 안전구역(보호막 / 안전구역 파트 안)에 있는지 판별
-- 이미 끌어온 대상은 "끌려오기 전 원래 위치" 기준으로 판정 (끌어오자마자 판정이 바뀌어 깜빡이는 문제 방지)
local function isInSafeZone(plr, hrp)
	if not SAFE_ZONE_CHECK then return false end
	if not plr or not hrp then return true end
	local char = plr.Character
	if not char then return true end

	if char:FindFirstChildOfClass("ForceField") then
		return true
	end

	refreshZones(false)
	local saved = savedCFrames[plr]
	local pos = (saved and savedHrps[plr] == hrp) and saved.Position or hrp.Position
	return posInSafeZone(pos)
end

-- 최초 위치 시각 표시 생성/제거 함수
local function showOriginMarker(plr, cf)
	if not plr or not cf then return end
	if originMarkers[plr] then
		originMarkers[plr].CFrame = cf
		return
	end

	local marker = Instance.new("Part")
	marker.Name = "MC_OriginMarker_" .. plr.Name
	marker.Size = Vector3.new(2.2, 4.5, 1.2)
	marker.CFrame = cf
	marker.Anchored = true
	marker.CanCollide = false
	marker.CanTouch = false
	marker.CanQuery = false
	marker.Material = Enum.Material.Neon
	marker.Color = Color3.fromRGB(0, 200, 255)
	marker.Transparency = 0.55
	marker.Parent = workspace

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.new(0, 120, 0, 28)
	billboard.StudsOffset = Vector3.new(0, 3.2, 0)
	billboard.AlwaysOnTop = true
	billboard.Parent = marker

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 0.35
	label.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
	label.TextColor3 = Color3.fromRGB(120, 230, 255)
	label.Text = "원래 위치: " .. plr.Name
	label.TextSize = 11
	label.Font = Enum.Font.SourceSansBold
	label.Parent = billboard

	originMarkers[plr] = marker
end

local function clearOriginMarker(plr)
	local marker = originMarkers[plr]
	if marker then
		pcall(function() marker:Destroy() end)
		originMarkers[plr] = nil
	end
end

-- 메인 GUI
-- 로더가 UI 크기를 줄이면(UIScale) 목록 길이도 같이 줄어들어 아래가 잘림 → 배율로 나눠서 원래 길이로 맞춤
local function uiScaleOf(g)
    local sc = g and g:FindFirstChildOfClass("UIScale")
    return (sc and sc.Scale > 0) and sc.Scale or 1
end

local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_BringHitbox"
gui.ResetOnSpawn = false
gui.Parent = parent

-- 8번째 탭 버튼 (Y=420)
local mainBtn = Instance.new("TextButton", gui)
mainBtn.Size = UDim2.new(0, 140, 0, 40)
mainBtn.Position = UDim2.new(1, -160, 0, 420)
mainBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
mainBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
mainBtn.Text = "타겟고정 : OFF"
mainBtn.Font = Enum.Font.SourceSansBold
mainBtn.TextSize = 13
mainBtn.BorderSizePixel = 0
mainBtn.ZIndex = 6

-- 통합 관리 창 (드래그 이동 + 크롬 스타일 3단 탭 + 검색 기능)
local settingFrame = Instance.new("Frame", gui)
settingFrame.Size = UDim2.new(0, 210, 0, 295)
settingFrame.Position = UDim2.new(1, -380, 0, 420)
settingFrame.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
settingFrame.BorderSizePixel = 0
settingFrame.Visible = false
settingFrame.ZIndex = 5

-- 최상단 드래그 핸들 바
local dragBar = Instance.new("TextLabel", settingFrame)
dragBar.Size = UDim2.new(1, 0, 0, 24)
dragBar.BackgroundColor3 = Color3.fromRGB(22, 22, 22)
dragBar.BorderSizePixel = 0
dragBar.Text = "≡ 타겟 / 우선 / 제외 (드래그)"
dragBar.TextColor3 = Color3.fromRGB(180, 180, 180)
dragBar.TextSize = 11
dragBar.Font = Enum.Font.SourceSansBold
dragBar.ZIndex = 6

-- 크롬 스타일 상단 전환 탭 컨테이너 (3개 탭)
local tabContainer = Instance.new("Frame", settingFrame)
tabContainer.Size = UDim2.new(1, 0, 0, 30)
tabContainer.Position = UDim2.new(0, 0, 0, 24)
tabContainer.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
tabContainer.BorderSizePixel = 0
tabContainer.ZIndex = 6

local function makeTabBtn(text, xScale, wScale)
	local b = Instance.new("TextButton", tabContainer)
	b.Size = UDim2.new(wScale, 0, 1, 0)
	b.Position = UDim2.new(xScale, 0, 0, 0)
	b.BorderSizePixel = 0
	b.Text = text
	b.Font = Enum.Font.SourceSansBold
	b.TextSize = 11
	b.ZIndex = 7
	return b
end

local targetTabBtn = makeTabBtn("🎯 타겟", 0, 0.34)
local priorityTabBtn = makeTabBtn("⚡ 우선", 0.34, 0.33)
local whitelistTabBtn = makeTabBtn("🛡️ 제외", 0.67, 0.33)

-- 유저 검색창 (TextBox)
local searchBox = Instance.new("TextBox", settingFrame)
searchBox.Size = UDim2.new(1, -10, 0, 28)
searchBox.Position = UDim2.new(0, 5, 0, 58)
searchBox.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
searchBox.TextColor3 = Color3.fromRGB(255, 255, 255)
searchBox.PlaceholderColor3 = Color3.fromRGB(150, 150, 150)
searchBox.PlaceholderText = "유저 검색 (이름 입력)..."
searchBox.Text = ""
searchBox.TextSize = 12
searchBox.Font = Enum.Font.SourceSans
searchBox.ClearTextOnFocus = false
searchBox.ZIndex = 6
Instance.new("UICorner", searchBox).CornerRadius = UDim.new(0, 5)

-- 유저 목록 스크롤 프레임
local stScroll = Instance.new("ScrollingFrame", settingFrame)
stScroll.Size = UDim2.new(1, -10, 1, -96)
stScroll.Position = UDim2.new(0, 5, 0, 91)
stScroll.BackgroundTransparency = 1
stScroll.BorderSizePixel = 0
stScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
stScroll.ScrollBarThickness = 5
stScroll.ZIndex = 6

local stList = Instance.new("UIListLayout", stScroll)
stList.SortOrder = Enum.SortOrder.LayoutOrder
stList.Padding = UDim.new(0, 4)

table.insert(conns, stList:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	stScroll.CanvasSize = UDim2.new(0, 0, 0, stList.AbsoluteContentSize.Y / uiScaleOf(gui) + 10)
end))

-- 창 드래그 이동 기능 (최상단 바를 잡고 이동)
local dragging, dragStart, startPos
table.insert(conns, dragBar.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		dragStart = input.Position
		startPos = settingFrame.Position

		input.Changed:Connect(function()
			if input.UserInputState == Enum.UserInputState.End then
				dragging = false
			end
		end)
	end
end))

table.insert(conns, uis.InputChanged:Connect(function(input)
	if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		local delta = input.Position - dragStart
		settingFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
	end
end))

-- 최초 위치 저장 및 원위치 복원 함수
local function saveInitialCFrame(plr, hrp)
	if not plr or not hrp then return end
	-- 저장된 HRP가 지금 HRP와 다르면(리스폰) 옛 위치는 버리고 새로 저장
	if savedCFrames[plr] and savedHrps[plr] ~= hrp then
		savedCFrames[plr] = nil
		savedHrps[plr] = nil
		clearOriginMarker(plr)
	end
	if not savedCFrames[plr] then
		local orig = hrp.CFrame
		savedCFrames[plr] = orig
		savedHrps[plr] = hrp
		showOriginMarker(plr, orig)
	end
end

local function restoreSingleTarget(plr)
	local origCFrame = savedCFrames[plr]
	if origCFrame then
		local char = plr and plr.Parent and plr.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		-- 같은 캐릭터일 때만 복원 (리스폰한 대상을 옛 위치로 보내지 않음)
		if hrp and hrp == savedHrps[plr] then
			pcall(function()
				hrp.AssemblyLinearVelocity = Vector3.zero
				hrp.AssemblyAngularVelocity = Vector3.zero
				hrp.CFrame = origCFrame
			end)
		end
		savedCFrames[plr] = nil
		savedHrps[plr] = nil
	end
	clearOriginMarker(plr)
end

local function restoreAllTargets()
	for plr in pairs(savedCFrames) do
		restoreSingleTarget(plr)
	end
	for plr in pairs(originMarkers) do
		clearOriginMarker(plr)
	end
	table.clear(savedCFrames)
	table.clear(savedHrps)
	currentActiveTarget = nil
end

local function styleTab(btn, isActive)
	btn.BackgroundColor3 = isActive and Color3.fromRGB(45, 45, 45) or Color3.fromRGB(22, 22, 22)
	btn.TextColor3 = isActive and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(140, 140, 140)
end

-- 탭 디자인 업데이트 및 목록 새로고침
local function refreshListUI()
	styleTab(targetTabBtn, activeTab == "Target")
	styleTab(priorityTabBtn, activeTab == "Priority")
	styleTab(whitelistTabBtn, activeTab == "Whitelist")

	for _, child in ipairs(stScroll:GetChildren()) do
		if child:IsA("TextButton") then child:Destroy() end
	end

	local searchText = string.lower(searchBox.Text)
	local index = 1

	if activeTab == "Target" then
		local autoBtn = Instance.new("TextButton", stScroll)
		autoBtn.Size = UDim2.new(1, 0, 0, 32)
		autoBtn.BorderSizePixel = 0
		autoBtn.TextSize = 12
		autoBtn.Font = Enum.Font.SourceSansBold
		autoBtn.LayoutOrder = 0
		autoBtn.ZIndex = 7

		if selectedTarget == nil then
			autoBtn.Text = "✔ [자동] 우선순위 → 최단거리"
			autoBtn.BackgroundColor3 = Color3.fromRGB(35, 85, 35)
			autoBtn.TextColor3 = Color3.fromRGB(120, 255, 120)
		else
			autoBtn.Text = "✖ [자동] 우선순위 → 최단거리"
			autoBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
			autoBtn.TextColor3 = Color3.fromRGB(200, 200, 200)
		end

		autoBtn.Activated:Connect(function()
			selectedTarget = nil
			refreshListUI()
		end)
	end

	for _, otherPlayer in ipairs(Players:GetPlayers()) do
		if otherPlayer ~= p then
			local playerName = otherPlayer.Name
			local displayName = otherPlayer.DisplayName

			if searchText == ""
				or string.find(string.lower(playerName), searchText, 1, true)
				or string.find(string.lower(displayName), searchText, 1, true) then

				local pBtn = Instance.new("TextButton", stScroll)
				pBtn.Size = UDim2.new(1, 0, 0, 32)
				pBtn.BorderSizePixel = 0
				pBtn.TextSize = 12
				pBtn.Font = Enum.Font.SourceSans
				pBtn.LayoutOrder = index
				pBtn.ZIndex = 7

				if activeTab == "Target" then
					if selectedTarget == otherPlayer then
						pBtn.Text = "🎯 [단일고정] " .. playerName
						pBtn.BackgroundColor3 = Color3.fromRGB(35, 85, 35)
						pBtn.TextColor3 = Color3.fromRGB(120, 255, 120)
					elseif whitelist[otherPlayer] then
						pBtn.Text = "🚫 (제외됨) " .. playerName
						pBtn.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
						pBtn.TextColor3 = Color3.fromRGB(130, 130, 130)
					elseif priorityList[otherPlayer] then
						pBtn.Text = "⚡ [우선] " .. playerName
						pBtn.BackgroundColor3 = Color3.fromRGB(75, 65, 25)
						pBtn.TextColor3 = Color3.fromRGB(255, 225, 100)
					else
						pBtn.Text = "👤 " .. playerName
						pBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
						pBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
					end

					pBtn.Activated:Connect(function()
						whitelist[otherPlayer] = nil
						selectedTarget = otherPlayer
						syncSaved(otherPlayer)
						refreshListUI()
					end)

				elseif activeTab == "Priority" then
					if priorityList[otherPlayer] then
						pBtn.Text = "⚡ [우선대상] " .. playerName
						pBtn.BackgroundColor3 = Color3.fromRGB(85, 70, 25)
						pBtn.TextColor3 = Color3.fromRGB(255, 230, 110)
					elseif whitelist[otherPlayer] then
						pBtn.Text = "🛡️ (제외됨) " .. playerName
						pBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
						pBtn.TextColor3 = Color3.fromRGB(140, 140, 140)
					else
						pBtn.Text = "👤 " .. playerName
						pBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
						pBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
					end

					pBtn.Activated:Connect(function()
						if priorityList[otherPlayer] then
							priorityList[otherPlayer] = nil
						else
							priorityList[otherPlayer] = true
							whitelist[otherPlayer] = nil
						end
						syncSaved(otherPlayer)
						refreshListUI()
					end)

				else -- Whitelist 탭
					if whitelist[otherPlayer] then
						pBtn.Text = "🛡️ [제외됨] " .. playerName
						pBtn.BackgroundColor3 = Color3.fromRGB(85, 40, 40)
						pBtn.TextColor3 = Color3.fromRGB(255, 120, 120)
					else
						pBtn.Text = "👤 " .. playerName
						pBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
						pBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
					end

					pBtn.Activated:Connect(function()
						if whitelist[otherPlayer] then
							whitelist[otherPlayer] = nil
						else
							whitelist[otherPlayer] = true
							priorityList[otherPlayer] = nil
							if selectedTarget == otherPlayer then
								selectedTarget = nil
							end
							restoreSingleTarget(otherPlayer)
						end
						syncSaved(otherPlayer)
						refreshListUI()
					end)
				end

				index = index + 1
			end
		end
	end

	-- 저장돼 있지만 지금 서버에 없는 사람 (누르면 저장 목록에서 뺌)
	if activeTab == "Whitelist" or activeTab == "Priority" then
		local key = activeTab == "Whitelist" and "whitelist" or "priority"
		local online = {}
		for _, pl in ipairs(Players:GetPlayers()) do online[tostring(pl.UserId)] = true end
		for id, name in pairs(savedLists[key]) do
			if not online[id] and (searchText == "" or string.find(string.lower(name), searchText, 1, true)) then
				local oBtn = Instance.new("TextButton", stScroll)
				oBtn.Size = UDim2.new(1, 0, 0, 32)
				oBtn.BorderSizePixel = 0
				oBtn.TextSize = 12
				oBtn.Font = Enum.Font.SourceSans
				oBtn.LayoutOrder = 10000 + index
				oBtn.ZIndex = 7
				oBtn.Text = "💤 [저장됨 · 접속 안 함] " .. name .. "  (누르면 빼기)"
				oBtn.BackgroundColor3 = Color3.fromRGB(40, 40, 55)
				oBtn.TextColor3 = Color3.fromRGB(170, 170, 200)
				oBtn.Activated:Connect(function()
					savedLists[key][id] = nil
					saveLists()
					refreshListUI()
				end)
				index = index + 1
			end
		end
	end
end

table.insert(conns, targetTabBtn.Activated:Connect(function()
	activeTab = "Target"
	refreshListUI()
end))

table.insert(conns, priorityTabBtn.Activated:Connect(function()
	activeTab = "Priority"
	refreshListUI()
end))

table.insert(conns, whitelistTabBtn.Activated:Connect(function()
	activeTab = "Whitelist"
	refreshListUI()
end))

table.insert(conns, searchBox:GetPropertyChangedSignal("Text"):Connect(refreshListUI))

table.insert(conns, mainBtn.Activated:Connect(function()
	featureOn = not featureOn
	mainBtn.Text = featureOn and "타겟고정 : ON" or "타겟고정 : OFF"
	mainBtn.BackgroundColor3 = featureOn and Color3.fromRGB(30, 100, 30) or Color3.fromRGB(45, 45, 45)
	settingFrame.Visible = featureOn

	if featureOn then
		refreshZones(true)
		searchBox.Text = ""
		refreshListUI()
	else
		restoreAllTargets()
	end
end))

-- 디버그: 대상이 건너뛰어지는 이유 출력
local lastDebug = 0
local function debugWhy(myHrp)
	if not DEBUG then return end
	local now = os.clock()
	if now - lastDebug < 2 then return end
	lastDebug = now
	local others = 0
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= p then
			others += 1
			local char = plr.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			local reason
			if whitelist[plr] then reason = "화이트리스트"
			elseif not char then reason = "캐릭터 없음"
			elseif not hum or hum.Health <= 0 then reason = "Humanoid 없음/사망"
			elseif not hrp then reason = "HumanoidRootPart 없음"
			elseif char:FindFirstChildOfClass("ForceField") then reason = "ForceField(보호막)"
			elseif isInSafeZone(plr, hrp) then
				reason = ("안전구역 안 (로드된 구역파트 %d개)"):format(#zoneParts)
			else reason = "유효" end
			print(("[BringHitbox] %s → %s"):format(plr.Name, reason))
		end
	end
	print(("[BringHitbox] 다른 플레이어 %d명 / 안전구역 파트 %d개 / 타겟=%s"):format(
		others, #zoneParts, tostring(selectedTarget)))
end

-- 유효한 캐릭터 HRP 반환 헬퍼 (안전구역에 있으면 nil 반환)
local function getValidHrp(plr)
	if not plr or plr == p or whitelist[plr] then return nil end
	local char = plr.Character
	if not char then return nil end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if hum and hum.Health > 0 and hrp and hrp.Parent then
		if isInSafeZone(plr, hrp) then
			return nil
		end
		return hrp
	end
	return nil
end

-- 메인 루프: 최초 위치 저장 & 마커 표시 → 내 앞 PULL_DISTANCE 스터드 고정 + 자동 공격
table.insert(conns, rs.RenderStepped:Connect(function()
	if not featureOn then return end

	local myChar = p.Character
	local myHrp = myChar and myChar:FindFirstChild("HumanoidRootPart")
	local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
	if not myHrp or not myHum or myHum.Health <= 0 then
		if DEBUG and os.clock() - lastDebug >= 2 then
			lastDebug = os.clock()
			print("[BringHitbox] 내 캐릭터 문제: HRP=", myHrp, " Humanoid=", myHum)
		end
		return
	end

	local targetPlr = nil
	local targetHrp = nil

	-- 1순위: 단일 지정 타겟 (딱 1명, 우선대상보다 더 중요)
	if selectedTarget then
		local sHrp = getValidHrp(selectedTarget)
		if sHrp then
			targetPlr = selectedTarget
			targetHrp = sHrp
		end
	end

	-- 2순위: 우선 대상 중 가장 가까운 유효 대상 (타겟이 없거나 유효하지 않을 때)
	if not targetHrp then
		local bestPriorityDist = math.huge
		for plr, isPriority in pairs(priorityList) do
			if isPriority then
				local pHrp = getValidHrp(plr)
				if pHrp then
					local dist = (myHrp.Position - pHrp.Position).Magnitude
					if dist < bestPriorityDist then
						bestPriorityDist = dist
						targetPlr = plr
						targetHrp = pHrp
					end
				end
			end
		end
	end

	-- 3순위: 우선 대상이 없으면 제외 목록을 뺀 가장 가까운 유저
	if not targetHrp then
		local shortestDist = math.huge
		for _, otherPlayer in ipairs(Players:GetPlayers()) do
			local oHrp = getValidHrp(otherPlayer)
			if oHrp then
				local dist = (myHrp.Position - oHrp.Position).Magnitude
				if dist < shortestDist then
					shortestDist = dist
					targetPlr = otherPlayer
					targetHrp = oHrp
				end
			end
		end
	end

	if not targetHrp then debugWhy(myHrp) end

	-- 타겟이 변경되었을 때 이전 타겟 원위치 복원 및 마커 정리
	if currentActiveTarget and currentActiveTarget ~= targetPlr then
		restoreSingleTarget(currentActiveTarget)
	end
	currentActiveTarget = targetPlr

	-- 4순위: 끌기 전 최초 좌표 기록 및 마커 표시 후 내 앞 PULL_DISTANCE 스터드 고정 + 자동 공격
	if targetPlr and targetHrp then
		saveInitialCFrame(targetPlr, targetHrp)

		pcall(function()
			targetHrp.CanCollide = false
			targetHrp.AssemblyLinearVelocity = Vector3.zero
			targetHrp.AssemblyAngularVelocity = Vector3.zero
			targetHrp.CFrame = myHrp.CFrame * CFrame.new(0, 0, -PULL_DISTANCE)

			-- 손에 든 도구 이름에 "slap"이 포함될 때, 그 도구의 쿨타임이 돌 때마다 한 번만 공격
			local tool = myChar:FindFirstChildOfClass("Tool")
			if isSlapTool(tool) then
				local now = os.clock()
				local last = lastHit[tool]
				if not last or now - last >= getCooldown(tool) + COOLDOWN_MARGIN then
					lastHit[tool] = now
					tool:Activate()
				end
			end
		end)
	end
end))

table.insert(conns, Players.PlayerAdded:Connect(function(plr)
	applySaved(plr)
	if featureOn then refreshListUI() end
end))

table.insert(conns, Players.PlayerRemoving:Connect(function(plr)
	if selectedTarget == plr then selectedTarget = nil end
	if currentActiveTarget == plr then currentActiveTarget = nil end
	whitelist[plr] = nil
	priorityList[plr] = nil
	savedCFrames[plr] = nil
	savedHrps[plr] = nil
	clearOriginMarker(plr)
	-- 나가는 중인 사람은 아직 플레이어 목록에 남아 있으므로, 완전히 나간 뒤에 목록을 새로 그림
	task.delay(0.1, function()
		if featureOn then refreshListUI() end
	end)
end))

env.MC_Hitbox_Cleanup = function()
	featureOn = false
	restoreAllTargets()
	for _, c in ipairs(conns) do c:Disconnect() end
	gui:Destroy()
end
