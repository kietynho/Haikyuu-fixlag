--[[
========================================================
    Haikyuu-raid.lua — Raid ONLY (v3)
    - Tween bay thật (adz part + Heartbeat)
    - Đánh từ trên cao 20 studs bằng HRP swap 1-2 frame
    - Súng: aim camera + reset cooldown WeaponData + invoke Activated
    - Auto Buy Chip / Auto Start Raid: bay tới đích rồi gọi remote
========================================================
]]

-- ===== LOAD UI =====
local UI = getgenv().HaikyuuRaidUI
if not UI then
	local ok, res = pcall(function()
		if readfile and isfile and isfile("Raid-UI.lua") then
			return loadstring(readfile("Raid-UI.lua"))()
		elseif readfile then
			return loadstring(readfile("Raid-UI"))()
		end
	end)
	if ok and res then UI = res else
		UI = loadstring(game:HttpGet("https://raw.githubusercontent.com/kietynho/Haikyuu-fixlag/refs/heads/main/Raid-UI.lua"))()
	end
end

-- ===== SERVICES =====
local Players             = game:GetService("Players")
local ReplicatedStorage   = game:GetService("ReplicatedStorage")
local Workspace           = game:GetService("Workspace")
local TweenService        = game:GetService("TweenService")
local RunService          = game:GetService("RunService")
local VirtualUser         = game:GetService("VirtualUser")
local VirtualInputManager = game:GetService("VirtualInputManager")

local LocalPlayer = Players.LocalPlayer
local CommF = ReplicatedStorage:WaitForChild("Remotes", 9e9):WaitForChild("CommF_", 9e9)

local function invoke(...) return CommF:InvokeServer(...) end
local function hasParts(m) return m and m:FindFirstChild("HumanoidRootPart") and m:FindFirstChild("Humanoid") end

-- ===== STATE =====
local State = {
	AutoRaid      = false,
	AutoBuyChip   = false,
	AutoStartRaid = false,
	AutoAwakening = false,
	AutoUnstore   = false,
	AutoHaki      = true,
	SelectChip    = "Flame",
	SelectWeapon  = "Auto: Melee",
	RaidMobRadius = 350,
	FollowHeight  = 20,   -- studs above enemy
	MoveMode      = "none", -- none | tween | follow
	Tweening      = false,
	Attacking     = false,
	FollowEnemy   = nil,
}

local Window

-- ===== SAFE POSITIONS =====
local SafePositions = {}
do
	local pid = game.PlaceId
	if pid == 2753915549 then
		SafePositions = { Vector3.new(-4652, 873, -1754), Vector3.new(-7895, 5547, -380), Vector3.new(61164, 5, 1820), Vector3.new(3865, 5, -1926) }
	elseif pid == 4442272183 then
		SafePositions = { Vector3.new(-317, 331, 597), Vector3.new(2283, 15, 867), Vector3.new(923, 125, 32853), Vector3.new(-6509, 83, -133) }
	elseif pid == 7449423635 then
		SafePositions = { Vector3.new(-12471, 374, -7551), Vector3.new(5756, 610, -282), Vector3.new(-5058.77, 314.5, -3155.88), Vector3.new(-12001, 332, -8861), Vector3.new(5319, 23, -93), Vector3.new(28286, 14897, 103) }
	end
end

-- ===== ADZ + HITBOX PARTS =====
local adzPart = Workspace:FindFirstChild("adz")
if adzPart then adzPart:Destroy() end
adzPart = Instance.new("Part")
adzPart.Name = "adz"; adzPart.Size = Vector3.new(1, 1, 1); adzPart.Anchored = true
adzPart.CanCollide = false; adzPart.CanTouch = false; adzPart.Transparency = 1
adzPart.Parent = Workspace

local attackHitbox = Workspace:FindFirstChild("HaikyuuHitbox")
if attackHitbox then attackHitbox:Destroy() end
attackHitbox = Instance.new("Part")
attackHitbox.Name = "HaikyuuHitbox"; attackHitbox.Size = Vector3.new(1, 1, 1); attackHitbox.Anchored = true
attackHitbox.CanCollide = false; attackHitbox.CanTouch = false; attackHitbox.Transparency = 1
attackHitbox.Parent = Workspace

local adzTween = nil

local function getTPPos(pos)
	local best, bestDist = pos, math.huge
	for _, sp in ipairs(SafePositions) do
		local d = (sp - pos).Magnitude
		if d < bestDist then bestDist = d; best = sp end
	end
	return best
end

local function getCharHRP()
	local char = LocalPlayer.Character
	if not char then return nil end
	return char, char:FindFirstChild("HumanoidRootPart"), char:FindFirstChildOfClass("Humanoid")
end

-- ===== MOVE MODE =====
local function setMoveMode(mode)
	if State.MoveMode == "none" and mode ~= "none" then
		local char, hrp, hum = getCharHRP()
		if hum then hum.PlatformStand = true end
		if char then
			for _, c in pairs(char:GetChildren()) do
				if c:IsA("BasePart") then c.CanCollide = false end
			end
		end
		if hrp then adzPart.CFrame = hrp.CFrame end
	elseif State.MoveMode ~= "none" and mode == "none" then
		local char, hrp, hum = getCharHRP()
		if hum then hum.PlatformStand = false end
		if char then
			for _, c in pairs(char:GetChildren()) do
				if c:IsA("BasePart") then c.CanCollide = true end
			end
		end
	end
	State.MoveMode = mode
end

-- ===== HEARTBEAT: đồng bộ HRP theo adz + follow enemy =====
RunService.Heartbeat:Connect(function(dt)
	if not adzPart or not adzPart.Parent then return end
	local char, hrp, hum = getCharHRP()
	if not char or not hrp then return end

	if State.MoveMode ~= "none" then
		if not State.Tweening then
			if State.FollowEnemy and hasParts(State.FollowEnemy) and State.FollowEnemy.Humanoid.Health > 0 then
				local target = State.FollowEnemy.HumanoidRootPart.CFrame * CFrame.new(0, State.FollowHeight, 0)
				adzPart.CFrame = adzPart.CFrame:Lerp(target, math.clamp(dt * 10, 0, 1))
			end
		end
		if not State.Attacking then
			hrp.CFrame = adzPart.CFrame
			hrp.Velocity = Vector3.zero
		end
	end
end)

-- ===== TWEEN BAY (thật sự) =====
local function tweenTo(cframe, speed)
	local char, hrp = getCharHRP()
	if not hrp then return end
	speed = speed or 250

	local dist = (hrp.Position - cframe.Position).Magnitude
	if dist < 1 then hrp.CFrame = cframe; adzPart.CFrame = cframe; return end

	local safe = getTPPos(cframe.Position)
	if dist > 1500 and (cframe.Position - safe).Magnitude + 300 < dist then
		tweenTo(CFrame.new(safe), speed)
		char, hrp = getCharHRP()
		if not hrp then return end
		dist = (hrp.Position - cframe.Position).Magnitude
	end

	setMoveMode("tween")
	State.Tweening = true
	adzPart.CFrame = hrp.CFrame

	local dur = math.max(dist / speed, 0.15)
	if adzTween then pcall(function() adzTween:Cancel() end) end
	adzTween = TweenService:Create(adzPart, TweenInfo.new(dur, Enum.EasingStyle.Linear), { CFrame = cframe })
	adzTween:Play()

	local done = false
	local conn = adzTween.Completed:Connect(function() done = true end)
	local t0 = tick()
	while not done and tick() - t0 < dur + 3 do task.wait() end
	if conn then pcall(function() conn:Disconnect() end) end

	char, hrp = getCharHRP()
	if hrp then hrp.CFrame = cframe end
	adzPart.CFrame = cframe
	State.Tweening = false
	task.wait(0.05)
end

local function followEnemy(enemy)
	if not enemy or not hasParts(enemy) then return end
	local _, hrp = getCharHRP()
	if not hrp then return end
	State.FollowEnemy = enemy
	if State.MoveMode == "none" then setMoveMode("follow") else State.MoveMode = "follow" end
	adzPart.CFrame = hrp.CFrame
end

local function stopFollow()
	State.FollowEnemy = nil
	if State.MoveMode == "follow" then setMoveMode("none") end
end

-- ===== WEAPON =====
local function getBackpackTools()
	local list = { "Auto: Melee", "Auto: Sword", "Auto: Gun", "Auto: Blox Fruit" }
	local seen = {}
	local function collect(container)
		if not container then return end
		for _, c in pairs(container:GetChildren()) do
			if c:IsA("Tool") then
				local tip = (c.ToolTip ~= "") and (" [" .. c.ToolTip .. "]") or ""
				local label = c.Name .. tip
				if not seen[label] then seen[label] = true; table.insert(list, label) end
			end
		end
	end
	collect(LocalPlayer:FindFirstChild("Backpack"))
	collect(LocalPlayer.Character)
	return list
end

local function findToolBySelection(selection)
	local char = LocalPlayer.Character
	local bp = LocalPlayer:FindFirstChild("Backpack")
	local containers = { bp, char }
	if string.sub(selection, 1, 6) == "Auto: " then
		local category = string.sub(selection, 7)
		for _, cont in ipairs(containers) do
			if cont then
				for _, c in pairs(cont:GetChildren()) do
					if c:IsA("Tool") then
						if c.ToolTip == category then return c end
						if category == "Blox Fruit" and (c.ToolTip == "Blox Fruit" or c.Name:lower():find("fruit")) then return c end
					end
				end
			end
		end
		return nil
	end
	for _, cont in ipairs(containers) do
		if cont then
			for _, c in pairs(cont:GetChildren()) do
				if c:IsA("Tool") then
					local tip = (c.ToolTip ~= "") and (" [" .. c.ToolTip .. "]") or ""
					if c.Name == selection or (c.Name .. tip) == selection then return c end
				end
			end
		end
	end
	return nil
end

local function equipWeapon(selection)
	selection = selection or State.SelectWeapon
	local char = LocalPlayer.Character; if not char then return end
	local tool = findToolBySelection(selection); if not tool then return end
	local hum = char:FindFirstChildOfClass("Humanoid"); if not hum then return end
	if tool.Parent == char then return end
	hum:UnequipTools()
	hum:EquipTool(tool)
end

local function autoHaki()
	if not State.AutoHaki then return end
	local char = LocalPlayer.Character
	if char and not char:FindFirstChild("HasBuso") then invoke("Buso") end
end

-- ===== GUN DEEP FIRE =====
local function resetGunCooldown(tool)
	pcall(function()
		local modules = ReplicatedStorage:FindFirstChild("Modules")
		local wd = modules and modules:FindFirstChild("WeaponData")
		if wd then
			local req = require(wd)
			local data = req[tool.Name] or req[tool.ToolTip] or req[string.lower(tool.Name)]
			if data then
				for _, k in ipairs({ "Cooldown", "Reload", "ReloadTime", "FireRate", "Delay", "AttackDelay", "RPM", "Speed" }) do
					if data[k] then pcall(function() data[k] = 0 end) end
				end
			end
		end
	end)
end

local function fireGunAt(enemy, tool)
	if not hasParts(enemy) then return end
	local cam = workspace.CurrentCamera; if not cam then return end
	local targetPos = enemy.HumanoidRootPart.Position + Vector3.new(0, 1, 0)
	local camPos = cam.CFrame.Position
	local dir = (targetPos - camPos).Unit
	cam.CFrame = CFrame.new(camPos, camPos + dir)

	resetGunCooldown(tool)

	-- 1) Invoke Activated connections trực tiếp (bỏ qua debounce client-side)
	pcall(function()
		for _, conn in pairs(getconnections(tool.Activated)) do
			if conn.Function then pcall(conn.Function) end
		end
	end)
	-- 2) Activate
	pcall(function() tool:Activate() end)
	-- 3) Bắn chuột tại screen pos của quái
	local screenPos, onScreen = cam:WorldToScreenPoint(targetPos)
	if onScreen then
		pcall(function()
			VirtualInputManager:SendMouseButtonEvent(math.floor(screenPos.X), math.floor(screenPos.Y), 0, true, game, 0)
			VirtualInputManager:SendMouseButtonEvent(math.floor(screenPos.X), math.floor(screenPos.Y), 0, false, game, 0)
		end)
	end
end

-- ===== ATTACK FROM ABOVE =====
local function attackMobFromAbove(enemy)
	if not hasParts(enemy) or enemy.Humanoid.Health <= 0 then return end
	local char, hrp = getCharHRP()
	if not hrp then return end

	-- Đảm bảo adz đang ở trên đầu quái
	if State.MoveMode == "none" then setMoveMode("follow") end
	State.FollowEnemy = enemy

	equipWeapon(State.SelectWeapon)
	autoHaki()

	local tool = char:FindFirstChildOfClass("Tool")
	if not tool then return end

	if tool.ToolTip == "Gun" then
		fireGunAt(enemy, tool)
		return
	end

	-- HRP swap: tạo part sát hitbox, nhảy xuống 1-2 frame, M1, quay về +20Y
	State.Attacking = true
	local safeCF = adzPart.CFrame
	attackHitbox.CFrame = enemy.HumanoidRootPart.CFrame * CFrame.new(0, 0, 2)
	hrp.CFrame = attackHitbox.CFrame
	task.wait(0.03)
	pcall(function() tool:Activate() end)
	task.wait(0.03)
	hrp.CFrame = safeCF
	State.Attacking = false
end

-- ===== RAID HELPERS =====
local function checkMobInRaid(radius)
	local _, hrp = getCharHRP(); if not hrp then return nil end
	radius = radius or State.RaidMobRadius
	local best, bestD = nil, radius
	for _, e in pairs(Workspace.Enemies:GetChildren()) do
		if hasParts(e) and e.Humanoid.Health > 0 then
			local d = (e.HumanoidRootPart.Position - hrp.Position).Magnitude
			if d <= bestD then bestD = d; best = e end
		end
	end
	return best
end

local function isRaidRunning()
	local pg = LocalPlayer:FindFirstChild("PlayerGui")
	local main = pg and pg:FindFirstChild("Main")
	local hud = main and main:FindFirstChild("TopHUDList")
	local timer = hud and hud:FindFirstChild("RaidTimer")
	return timer and timer.Visible == true
end

local function checkBalo(name)
	return (LocalPlayer:FindFirstChild("Backpack") and LocalPlayer.Backpack:FindFirstChild(name) ~= nil)
		or (LocalPlayer.Character and LocalPlayer.Character:FindFirstChild(name) ~= nil)
end

local function checkFruitInventory()
	local bp = LocalPlayer:FindFirstChild("Backpack")
	if bp then
		for _, c in pairs(bp:GetChildren()) do if c.Name:lower():find("fruit") then return true end end
	end
	local char = LocalPlayer.Character
	if char then
		for _, c in pairs(char:GetChildren()) do
			if c:IsA("Tool") and c.Name:lower():find("fruit") then return true end
		end
	end
	return false
end

-- ===== CHIP LIST =====
local raidList = {}
do
	local ok, mod = pcall(function() return require(ReplicatedStorage.Raids) end)
	if ok and mod then
		for _, r in pairs(mod.raids or {}) do table.insert(raidList, r) end
		for _, r in pairs(mod.advancedRaids or {}) do table.insert(raidList, r) end
	end
	if #raidList == 0 then raidList = { "Flame", "Ice", "Quake", "Light", "Dark", "Magma", "Bird" } end
	State.SelectChip = raidList[1]
end

-- ===== CFrame helper =====
local function getCFrameOf(obj)
	if not obj then return nil end
	if obj:IsA("BasePart") then return obj.CFrame end
	if obj:IsA("Model") then
		local ok, pivot = pcall(function() return obj:GetPivot() end)
		if ok and pivot then return pivot end
		local root = obj:FindFirstChild("HumanoidRootPart") or obj:FindFirstChild("Head") or obj.PrimaryPart
		if root then return root.CFrame end
	end
	return nil
end

-- ===== FIND RAID SUMMON =====
local function findRaidSummon()
	local map = Workspace:FindFirstChild("Map")
	if map then
		local ci = map:FindFirstChild("CircleIsland")
		if ci then
			local s = ci:FindFirstChild("RaidSummon2") or ci:FindFirstChild("RaidSummon")
			if s then return s end
		end
		local bc = map:FindFirstChild("Boat Castle") or map:FindFirstChild("BoatCastle")
		if bc then
			local s = bc:FindFirstChild("RaidSummon2") or bc:FindFirstChild("RaidSummon")
			if s then return s end
		end
		local rd = map:FindFirstChild("Raids") or map:FindFirstChild("RaidIsland")
		if rd then
			local s = rd:FindFirstChild("RaidSummon2") or rd:FindFirstChild("RaidSummon")
			if s then return s end
		end
	end
	for _, d in pairs(Workspace:GetDescendants()) do
		if d.Name == "RaidSummon2" or d.Name == "RaidSummon" then return d end
	end
	return nil
end

local function getSummonButtonPart(summonModel)
	if not summonModel then return nil end
	local button = summonModel:FindFirstChild("Button")
	if button then
		local main = button:FindFirstChild("Main")
		if main then return main end
		if button:IsA("BasePart") then return button end
	end
	return nil
end

local function getSummonClickDetector(summonModel)
	if not summonModel then return nil end
	local button = summonModel:FindFirstChild("Button")
	if button then
		local main = button:FindFirstChild("Main")
		if main then
			local cd = main:FindFirstChild("ClickDetector")
			if cd then return cd end
		end
	end
	for _, d in pairs(summonModel:GetDescendants()) do
		if d:IsA("ClickDetector") then return d end
	end
	return nil
end

local function findRaidNpc()
	for _, d in pairs(Workspace:GetDescendants()) do
		if (d.Name == "RaidsNpc" or d.Name == "RaidNpc" or d.Name == "Raid NPC") and (d:IsA("Model") or d:IsA("BasePart")) then
			return d
		end
	end
	return nil
end

-- ===== FLOW: BUY CHIP =====
local function buyChipFlow()
	local chipName = State.SelectChip
	-- Bay tới NPC hoặc button (nếu NPC không có)
	local target = findRaidNpc() or findRaidSummon()
	local cf = getCFrameOf(target)
	if cf then
		tweenTo(cf * CFrame.new(0, 3, 0), 250)
		task.wait(0.3)
	end

	-- Thử nhiều tổ hợp remote
	pcall(function() invoke("RaidsNpc", "Select", chipName) end)
	task.wait(0.2)
	pcall(function() invoke("RaidsNpc", "Buy") end)
	task.wait(0.5)
	if checkBalo("Special Microchip") then return true end

	pcall(function() invoke("RaidsNpc", "Buy", chipName) end)
	task.wait(0.5)
	if checkBalo("Special Microchip") then return true end

	pcall(function() invoke("RaidsNpc", "Select", chipName) end)
	pcall(function() invoke("RaidsNpc", "Buy", chipName) end)
	task.wait(0.5)
	return checkBalo("Special Microchip")
end

-- ===== FLOW: START RAID =====
local function startRaidFlow()
	local summon = findRaidSummon()
	if not summon then return false end
	local buttonPart = getSummonButtonPart(summon)
	local cf = getCFrameOf(buttonPart or summon)
	if cf then
		tweenTo(cf * CFrame.new(0, 3, 0), 250)
		task.wait(0.3)
	end
	local cd = getSummonClickDetector(summon)
	if cd then
		fireclickdetector(cd)
		task.wait(1)
		return isRaidRunning()
	end
	return false
end

-- ===== LOOPS =====
task.spawn(function()
	while task.wait() do
		pcall(function() if State.AutoAwakening then invoke("Awakener", "Awaken") end end)
	end
end)

task.spawn(function()
	local busy = false
	while task.wait(1) do
		pcall(function()
			if State.AutoBuyChip and not checkBalo("Special Microchip") and not isRaidRunning() and not busy then
				busy = true
				buyChipFlow()
				busy = false
			end
		end)
	end
end)

task.spawn(function()
	local busy = false
	while task.wait(1) do
		pcall(function()
			if State.AutoStartRaid and not isRaidRunning() and checkBalo("Special Microchip") and not busy then
				busy = true
				startRaidFlow()
				busy = false
			end
		end)
	end
end)

task.spawn(function()
	while task.wait() do
		pcall(function()
			if State.AutoRaid then
				if isRaidRunning() then
					if Window then Window:SetStatus("Raiding", true) end
					local mob = checkMobInRaid(State.RaidMobRadius)
					if mob then
						followEnemy(mob)
						-- Đánh liên tục cho tới khi quái chết
						while State.AutoRaid and isRaidRunning() and hasParts(mob) and mob.Humanoid.Health > 0 do
							task.wait(0.1)
							attackMobFromAbove(mob)
						end
						stopFollow()
					else
						-- Không có quái: bay sang đảo
						local locs = Workspace:FindFirstChild("_WorldOrigin")
							and Workspace._WorldOrigin:FindFirstChild("Locations")
						local moved = false
						if locs then
							for i = 5, 1, -1 do
								local isl = locs:FindFirstChild("Island " .. i)
								if isl then
									tweenTo(isl.CFrame * CFrame.new(0, 70, 100), 250)
									moved = true
									break
								end
							end
						end
						if not moved then task.wait(0.5) end
					end
				else
					stopFollow()
					if Window then Window:SetStatus("Auto Raid", true) end
					task.wait(0.5)
				end
			else
				if State.MoveMode == "follow" then stopFollow() end
				if Window then Window:SetStatus("Idle", false) end
				task.wait(0.3)
			end
		end)
	end
end)

-- ===== AUTO UNSTORE FRUIT ≤ 1M =====
local FRUIT_PRICES = {
	Rocket = 5000, Spin = 3000, Chop = 30000, Spring = 60000, Bomb = 80000,
	Smoke = 100000, Spike = 180000, Flame = 250000, Ice = 350000, Sand = 420000,
	Dark = 500000, Diamond = 600000, Light = 650000, Rubber = 750000, Barrier = 800000,
	Magma = 850000, Door = 950000, Quake = 1000000,
}

local function isFruitUnder1M(item)
	if item.Price and tonumber(item.Price) then
		return tonumber(item.Price) <= 1000000
	end
	local price = FRUIT_PRICES[item.Name]
	if price then return price <= 1000000 end
	local r = item.Rarity
	if type(r) == "number" then return r <= 2 end
	if type(r) == "string" then
		local lower = r:lower()
		return lower:find("common") ~= nil or lower:find("uncommon") ~= nil
	end
	return false
end

task.spawn(function()
	while task.wait(2) do
		pcall(function()
			if State.AutoUnstore and not checkFruitInventory() then
				local inv = invoke("getInventory")
				if type(inv) == "table" then
					for _, item in ipairs(inv) do
						if item.Type == "Blox Fruit" and not checkFruitInventory() and isFruitUnder1M(item) then
							invoke("LoadFruit", item.Name)
							task.wait(1.5)
							break
						end
					end
				end
			end
		end)
	end
end)

-- ===== ANTI AFK =====
LocalPlayer.Idled:Connect(function()
	VirtualUser:Button2Down(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
	task.wait(300)
	VirtualUser:Button2Up(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
end)

-- ===== BUILD UI =====
Window = UI:CreateWindow({ Title = "Haikyuu Raid", Width = 540, Height = 400 })
Window:SetStatus("Idle", false)

local RaidTab   = Window:CreateTab("Raid")
local ConfigTab = Window:CreateTab("Settings")

local raidSec = RaidTab:CreateSection("Auto Raid")

raidSec:CreateDropdown({
	Name = "Chip",
	Options = raidList,
	Default = State.SelectChip,
	Callback = function(v) State.SelectChip = v end,
})
raidSec:CreateToggle({ Name = "Auto Buy Chip", Default = false, Callback = function(v) State.AutoBuyChip = v end })
raidSec:CreateToggle({ Name = "Auto Start Raid", Default = false, Callback = function(v) State.AutoStartRaid = v end })
raidSec:CreateToggle({
	Name = "Auto Raid (Island 1 -> 5)",
	Default = false,
	Callback = function(v)
		State.AutoRaid = v
		if v then
			local _, hrp = getCharHRP()
			if hrp then adzPart.CFrame = hrp.CFrame end
		else stopFollow() end
	end,
})
raidSec:CreateToggle({ Name = "Auto Awakening Fruit", Default = false, Callback = function(v) State.AutoAwakening = v end })
raidSec:CreateToggle({ Name = "Auto Unstore Fruit <= 1M", Default = false, Callback = function(v) State.AutoUnstore = v end })

local combatSec = RaidTab:CreateSection("Weapon & Combat")

local weaponDropdown = combatSec:CreateDropdown({
	Name = "Weapon",
	Options = { "Auto: Melee", "Auto: Sword", "Auto: Gun", "Auto: Blox Fruit" },
	Default = State.SelectWeapon,
	Callback = function(v) State.SelectWeapon = v end,
	OnOpen = function() return getBackpackTools(), State.SelectWeapon end,
})
combatSec:CreateButton({
	Name = "Refresh Backpack Weapons",
	Callback = function() weaponDropdown:Refresh(getBackpackTools(), State.SelectWeapon) end,
})
combatSec:CreateToggle({ Name = "Auto Haki (Buso)", Default = true, Callback = function(v) State.AutoHaki = v end })

local manualSec = RaidTab:CreateSection("Manual & Tween")

manualSec:CreateButton({
	Name = "Force Start Raid (bay toi nut + click)",
	Callback = function()
		local summon = findRaidSummon()
		if not summon then return end
		local buttonPart = getSummonButtonPart(summon)
		local cf = getCFrameOf(buttonPart or summon)
		if cf then tweenTo(cf * CFrame.new(0, 3, 0), 250); task.wait(0.3) end
		local cd = getSummonClickDetector(summon)
		if cd then fireclickdetector(cd) end
	end,
})
for i = 1, 5 do
	manualSec:CreateButton({
		Name = "Teleport Island " .. i,
		Callback = function()
			local locs = Workspace:FindFirstChild("_WorldOrigin") and Workspace._WorldOrigin:FindFirstChild("Locations")
			local isl = locs and locs:FindFirstChild("Island " .. i)
			if isl then tweenTo(isl.CFrame * CFrame.new(0, 70, 100), 250) end
		end,
	})
end

local cfgSec = ConfigTab:CreateSection("Tween Config")

cfgSec:CreateButton({
	Name = "Snap adz -> Character",
	Callback = function()
		local _, hrp = getCharHRP(); if hrp then adzPart.CFrame = hrp.CFrame end
	end,
})
cfgSec:CreateButton({
	Name = "Snap Character -> adz",
	Callback = function()
		local _, hrp = getCharHRP(); if hrp then hrp.CFrame = adzPart.CFrame end
	end,
})
cfgSec:CreateButton({
	Name = "Reset adz Part",
	Callback = function()
		if adzPart then adzPart:Destroy() end
		adzPart = Instance.new("Part")
		adzPart.Name = "adz"; adzPart.Size = Vector3.new(1, 1, 1); adzPart.Anchored = true
		adzPart.CanCollide = false; adzPart.CanTouch = false; adzPart.Transparency = 1
		adzPart.Parent = Workspace
		local _, hrp = getCharHRP(); if hrp then adzPart.CFrame = hrp.CFrame end
	end,
})
cfgSec:CreateLabel({
	Text = "Auto Raid: bay len +20 studs tren dau quai, moi nhip M1 swap HRP xuong hitbox 0.06s (khong bi quai danh). Sung: aim camera + reset cooldown WeaponData + invoke Activated connections. Minimize '-' -> Dynamic Island o giua mep tren.",
})

print("[Haikyuu-raid] v3 loaded | Sea PlaceId: " .. tostring(game.PlaceId))
