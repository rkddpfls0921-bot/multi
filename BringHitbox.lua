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

local whitelist = {}        -- 제외 대상 (화이트리스트)
local priorityList = {}      -- 우선 공격 대상 리스트
local savedCFrames = {}      -- [Player] = 최초 CFrame
local savedHrps = {}         -- [Player] = 최초 위치 저장 시점의 HRP (리스폰 감지용)
local originMarkers = {}     -- [Player] = 최초 위치 표시용 Part
local currentActiveTarget = nil
local selectedTarget = nil    -- 단일 고정 타겟 (nil이면 우선순위/최단거리)
local activeTab = "Target"   -- "Target" | "Priority" | "Whitelist"
local featureOn = false

-- 자동 공격 주기 설정 (초당 20번 = 0.05초 간격)
local ATTACK_INTERVAL = 1 / 20
local lastAttackTime = 0

-- 특정 좌표(pos)가 BasePart의 X/Z 범위 안에 있고 파트 위쪽(타워 내부 높이)에 있는지 확인
local function isInsideTowerPart(pos, part, marginXZ)
	if not part or not part:IsA("BasePart") then return false end
	local margin = marginXZ or 4
	local localPos = part.CFrame:PointToObjectSpace(pos)
	local halfSize = part.Size * 0.5
	return math.abs(localPos.X) <= (halfSize.X + margin)
		and math.abs(localPos.Z) <= (halfSize.Z + margin)
		and math.abs(localPos.Y) <= (halfSize.Y + 18)
end

-- TowerCase 파트 목록 캐시 (매 프레임 GetDescendants 호출 방지)
local towerParts = {}
local towerCaseRef = nil
local lastTowerScan = -math.huge
local TOWER_RESCAN = 3

local function getTowerParts()
	local towerCase = workspace:FindFirstChild("TowerCase")
	if not towerCase then
		towerCaseRef = nil
		table.clear(towerParts)
		return nil
	end
	local now = os.clock()
	if towerCase ~= towerCaseRef or now - lastTowerScan >= TOWER_RESCAN then
		towerCaseRef = towerCase
		lastTowerScan = now
		table.clear(towerParts)
		for _, desc in ipairs(towerCase:GetDescendants()) do
			if desc:IsA("BasePart") then
				table.insert(towerParts, desc)
			end
		end
	end
	return towerParts
end

-- 대상이 안전구역(로비 / 타워 밖 / ForceField 상태)에 있는지 판별
-- 이미 끌어온 대상은 "끌려오기 전 원래 위치" 기준으로 판정 (끌어오자마자 안전구역으로 판정되어 깜빡이는 문제 방지)
local function isInSafeZone(plr, hrp)
	if not plr or not hrp then return true end
	local char = plr.Character
	if not char then return true end

	-- 1) 무적 보호막(ForceField)이 있으면 안전구역(스폰 보호)으로 판정
	if char:FindFirstChildOfClass("ForceField") then
		return true
	end

	-- 2) Workspace.TowerCase 내부에 있으면 전투 구역(안전구역 아님)으로 판정
	local parts = getTowerParts()
	if parts then
		local saved = savedCFrames[plr]
		local pos = (saved and savedHrps[plr] == hrp) and saved.Position or hrp.Position
		for _, part in ipairs(parts) do
			if part.Parent and isInsideTowerPart(pos, part, 4) then
				return false
			end
		end
		return true
	end

	return false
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
	stScroll.CanvasSize = UDim2.new(0, 0, 0, stList.AbsoluteContentSize.Y + 10)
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
						refreshListUI()
					end)
				end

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
		lastAttackTime = 0
		searchBox.Text = ""
		refreshListUI()
	else
		restoreAllTargets()
	end
end))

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

-- 메인 루프: 최초 위치 저장 & 마커 표시 → 내 앞 2스터드 고정 + 자동 공격
table.insert(conns, rs.RenderStepped:Connect(function()
	if not featureOn then return end

	local myChar = p.Character
	local myHrp = myChar and myChar:FindFirstChild("HumanoidRootPart")
	local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
	if not myHrp or not myHum or myHum.Health <= 0 then return end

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

	-- 타겟이 변경되었을 때 이전 타겟 원위치 복원 및 마커 정리
	if currentActiveTarget and currentActiveTarget ~= targetPlr then
		restoreSingleTarget(currentActiveTarget)
	end
	currentActiveTarget = targetPlr

	-- 4순위: 끌기 전 최초 좌표 기록 및 마커 표시 후 내 앞 2스터드 고정 + 자동 공격
	if targetPlr and targetHrp then
		saveInitialCFrame(targetPlr, targetHrp)

		pcall(function()
			targetHrp.CanCollide = false
			targetHrp.AssemblyLinearVelocity = Vector3.zero
			targetHrp.AssemblyAngularVelocity = Vector3.zero
			targetHrp.CFrame = myHrp.CFrame * CFrame.new(0, 0, -2)

			local now = os.clock()
			if now - lastAttackTime >= ATTACK_INTERVAL then
				lastAttackTime = now
				local tool = myChar:FindFirstChildOfClass("Tool")
				if tool then
					tool:Activate()
				end
			end
		end)
	end
end))

table.insert(conns, Players.PlayerAdded:Connect(function()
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
	if featureOn then refreshListUI() end
end))

env.MC_Hitbox_Cleanup = function()
	featureOn = false
	restoreAllTargets()
	for _, c in ipairs(conns) do c:Disconnect() end
	gui:Destroy()
end
