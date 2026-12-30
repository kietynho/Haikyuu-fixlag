--[[
========================================================
    Haikyuu-raid.lua — Raid ONLY (No Farm)
    - Tween bay thật sự bằng part adz + Heartbeat follow
    - Auto Raid: follow quái + click + skill Z/X/C/F/V
    - Auto Buy Chip: bay tới RaidsNpc rồi Select + Buy
    - Auto Start Raid: bay tới nút RaidSummon2 rồi click
    - Auto Unstore Fruit <= 1M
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
	if ok and res then
		UI = res
	else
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

local function invoke(...)
	return CommF:InvokeServer(...)
end

local function hasParts(m)
	return m and m:FindFirstChild("HumanoidRootPart") and m:FindFirstChild("Humanoid")
end

-- ===== STATE =====
local State = {
	AutoRaid       = false,
	AutoBuyChip    = false,
	AutoStartRaid  = false,
	AutoAwakening  = false,
	AutoUnstore    = false,
	AutoHaki       = true,
	SelectChip     = "Flame",
	SelectWeapon   = "Auto: Melee",
	RaidMobRadius  = 350,
	MoveMode       = "none",   -- none | tween | follow
	FollowEnemy    = nil,
}

local Window -- gán sau khi tạo UI

-- ===== SAFE POSITIONS =====
local SafePositions = {}
do
	local pid = game.PlaceId
	if pid == 2753915549 then
		SafePositions = {
			Vector3.new(-4652, 873, -1754),
			Vector3.new(-7895, 5547, -380),
			Vector3.new(61164, 5, 1820),
			Vector3.new(3865, 5, -1926),
		}
	elseif pid == 4442272183 then
		SafePositions = {
			Vector3.new(-317, 331, 597),
			Vector3.new(2283, 15, 867),
			Vector3.new(923, 125, 32853),
			Vector3.new(-6509, 83, -133),
		}
	elseif pid == 7449423635 then
		SafePositions = {
			Vector3.new(-12471, 374, -7551),
			Vector3.new(5756, 610, -282),
			Vector3.new(-5058.77, 314.5, -3155.88),
			Vector3.new(-12001, 332, -8861),
			Vector3.new(5319, 23, -93),
			Vector3.new(28286, 14897, 103),
		}
	end
end

-- ===== ADZ PART =====
local adzPart = Workspace:FindFirstChild("adz")
if adzPart then adzPart:Destroy() end
adzPart = Instance.new("Part")
adzPart.Name = "adz"
adzPart.Size = Vector3.new(1, 1, 1)
adzPart.Anchored = true
adzPart.CanCollide = false
adzPart.CanTouch = false
adzPart.Transparency = 1
adzPart.Parent = Workspace

local adzTween = nil

local function getTPPos(pos)
	local best, bestDist = pos, math.huge
	for _, sp in ipairs(SafePositions) do
		local d = (sp - pos).Magnitude
		if d < bestDist then
			bestDist = d
			best = sp
		end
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

-- ===== HEARTBEAT FOLLOW =====
RunService.Heartbeat:Connect(function(dt)
	if not adzPart or not adzPart.Parent then return end
	local char, hrp, hum = getCharHRP()
	if not char or not hrp then return end

	if State.MoveMode == "follow" and State.FollowEnemy and hasParts(State.FollowEnemy) and State.FollowEnemy.Humanoid.Health > 0 then
		local target = State.FollowEnemy.HumanoidRootPart.CFrame * CFrame.new(0, 4, 4)
		local alpha = math.clamp(dt * 12, 0, 1)
		adzPart.CFrame = adzPart.CFrame:Lerp(target, alpha)
	end

	if State.MoveMode ~= "none" then
		hrp.CFrame = adzPart.CFrame
		hrp.Velocity = Vector3.zero
		hrp.AssemblyLinearVelocity = Vector3.zero
	end
end)

-- ===== TWEEN (bay mượt) =====
local function tweenTo(cframe, speed)
	local char, hrp, hum = getCharHRP()
	if not hrp then return end
	speed = speed or 300

	local dist = (hrp.Position - cframe.Position).Magnitude
	if dist < 1 then
		hrp.CFrame = cframe
		adzPart.CFrame = cframe
		return
	end

	local safe = getTPPos(cframe.Position)
	if dist > 1500 and (cframe.Position - safe).Magnitude + 300 < dist then
		tweenTo(CFrame.new(safe), speed)
		char, hrp, hum = getCharHRP()
		if not hrp then return end
		dist = (hrp.Position - cframe.Position).Magnitude
	end

	setMoveMode("tween")
	adzPart.CFrame = hrp.CFrame

	local dur = math.max(dist / speed, 0.1)
	if adzTween then adzTween:Cancel() end
	adzTween = TweenService:Create(adzPart, TweenInfo.new(dur, Enum.EasingStyle.Linear), { CFrame = cframe })
	adzTween:Play()

	local done = false
	local conn
	conn = adzTween.Completed:Connect(function() done = true end)
	local t0 = tick()
	while not done and tick() - t0 < dur + 3 do
		task.wait()
	end
	if conn then conn:Disconnect() end

	char, hrp = getCharHRP()
	if hrp then hrp.CFrame = cframe end
	setMoveMode("none")
	task.wait(0.05)
end

local function followEnemy(enemy)
	if not enemy or not hasParts(enemy) then return end
	local char, hrp = getCharHRP()
	if not hrp then return end
	State.FollowEnemy = enemy
	setMoveMode("follow")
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
				local tip = c.ToolTip ~= "" and (" [" .. c.ToolTip .. "]") or ""
				local label = c.Name .. tip
				if not seen[label] then
					seen[label] = true
					table.insert(list, label)
				end
			end
		end
	end
	collect(LocalPlayer:FindFirstChild("Backpack"))
	collect(LocalPlayer.Character)
	return list
end

local function findToolBySelection(selection)
	local char = LocalPlayer.Character
	local backpack = LocalPlayer:FindFirstChild("Backpack")
	local containers = { backpack, char }

	if string.sub(selection, 1, 6) == "Auto: " then
		local category = string.sub(selection, 7)
		for _, cont in ipairs(containers) do
			if cont then
				for _, c in pairs(cont:GetChildren()) do
					if c:IsA("Tool") then
						if c.ToolTip == category then return c end
						if category == "Blox Fruit" and (c.ToolTip == "Blox Fruit" or c.Name:lower():find("fruit")) then
							return c
						end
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
					local tip = c.ToolTip ~= "" and (" [" .. c.ToolTip .. "]") or ""
					if c.Name == selection or (c.Name .. tip) == selection then
						return c
					end
				end
			end
		end
	end
	return nil
end

local function equipWeapon(selection)
	selection = selection or State.SelectWeapon
	local char = LocalPlayer.Character
	if not char then return end
	local tool = findToolBySelection(selection)
	if not tool then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	if tool.Parent == char then return end
	hum:UnequipTools()
	hum:EquipTool(tool)
end

local function autoHaki()
	if not State.AutoHaki then return end
	local char = LocalPlayer.Character
	if char and not char:FindFirstChild("HasBuso") then
		invoke("Buso")
	end
end

-- ===== ATTACK =====
local clickCooldown = 0
local skillCooldown = 0

local function doAttack()
	local now = tick()

	if now - clickCooldown > 0.08 then
		clickCooldown = now
		pcall(function()
			VirtualUser:ClickButton1(Vector2.new(0, 0))
		end)
	end

	if now - skillCooldown > 0.35 then
		skillCooldown = now
		for _, key in ipairs({ "Z", "X", "C", "F", "V" }) do
			pcall(function()
				VirtualInputManager:SendKeyEvent(true, key, false, game)
				task.wait(0.02)
				VirtualInputManager:SendKeyEvent(false, key, false, game)
			end)
			task.wait(0.03)
		end
	end
end

-- ===== RAID HELPERS =====
local function checkMobInRaid(radius)
	local char, hrp = getCharHRP()
	if not hrp then return nil end
	radius = radius or State.RaidMobRadius
	local best, bestD = nil, radius
	for _, e in pairs(Workspace.Enemies:GetChildren()) do
		if hasParts(e) and e.Humanoid.Health > 0 then
			local d = (e.HumanoidRootPart.Position - hrp.Position).Magnitude
			if d <= bestD then
				bestD = d
				best = e
			end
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
		for _, c in pairs(bp:GetChildren()) do
			if c.Name:lower():find("fruit") then return true end
		end
	end
	local char = LocalPlayer.Character
	if char then
		for _, c in pairs(char:GetChildren()) do
			if c:IsA("Tool") and c.Name:lower():find("fruit") then return true end
		end
	end
	return false
end

-- ===== RAID CHIPS =====
local raidList = {}
do
	local ok, mod = pcall(function() return require(ReplicatedStorage.Raids) end)
	if ok and mod then
		for _, r in pairs(mod.raids or {}) do table.insert(raidList, r) end
		for _, r in pairs(mod.advancedRaids or {}) do table.insert(raidList, r) end
	end
	if #raidList == 0 then
		raidList = { "Flame", "Ice", "Quake", "Light", "Dark", "Magma", "Bird" }
	end
	State.SelectChip = raidList[1]
end

-- ===== SUMMON BUTTON =====
local function getSummonPart()
	local map = Workspace:FindFirstChild("Map")
	if not map then return nil end
	local pid = game.PlaceId
	local base
	if pid == 4442272183 then
		local ci = map:FindFirstChild("CircleIsland")
		base = ci and ci:FindFirstChild("RaidSummon2")
	elseif pid == 7449423635 then
		local bc = map:FindFirstChild("Boat Castle")
		base = bc and bc:FindFirstChild("RaidSummon2")
	else
		local rd = map:FindFirstChild("Raids") or map:FindFirstChild("RaidIsland")
		base = rd and rd:FindFirstChild("RaidSummon2")
	end
	if not base then return nil end
	local button = base:FindFirstChild("Button")
	local main = button and button:FindFirstChild("Main")
	return main
end

local function getSummonClickDetector()
	local part = getSummonPart()
	return part and part:FindFirstChild("ClickDetector")
end

-- ===== RAID NPC =====
local function getCFrameOf(obj)
	if not obj then return nil end
	if obj:IsA("BasePart") then return obj.CFrame end
	if obj:IsA("Model") then
		local root = obj:FindFirstChild("HumanoidRootPart") or obj:FindFirstChild("Head") or obj.PrimaryPart
		if root then return root.CFrame end
		local ok, pivot = pcall(function() return obj:GetPivot() end)
		if ok then return pivot end
	end
	return nil
end

local function findRaidNpc()
	for _, d in pairs(Workspace:GetDescendants()) do
		if d.Name == "RaidsNpc" or d.Name == "RaidNpc" or d.Name == "Raid NPC" then
			if d:IsA("Model") or d:IsA("BasePart") then
				return d
			end
		end
	end
	return nil
end

-- ===== LOOPS =====
task.spawn(function()
	while task.wait() do
		pcall(function()
			if State.AutoAwakening then
				invoke("Awakener", "Awaken")
			end
		end)
	end
end)

-- Auto Buy Chip: bay tới NPC rồi Select + Buy
local buyingChip = false
task.spawn(function()
	while task.wait(1) do
		pcall(function()
			if State.AutoBuyChip and not checkBalo("Special Microchip") and not isRaidRunning() and not buyingChip then
				buyingChip = true
				local npc = findRaidNpc()
				local cf = getCFrameOf(npc)
				if cf then
					tweenTo(cf * CFrame.new(0, 3, 3), 300)
					task.wait(0.3)
				end
				pcall(function() invoke("RaidsNpc", "Select", State.SelectChip) end)
				task.wait(0.2)
				pcall(function() invoke("RaidsNpc", "Buy") end)
				task.wait(0.2)
				pcall(function() invoke("RaidsNpc", "Buy", State.SelectChip) end)
				task.wait(0.5)
				buyingChip = false
			end
		end)
	end
end)

-- Auto Start Raid: bay tới nút rồi click
local startingRaid = false
task.spawn(function()
	while task.wait(1) do
		pcall(function()
			if State.AutoStartRaid and not isRaidRunning() and checkBalo("Special Microchip") and not startingRaid then
				startingRaid = true
				local part = getSummonPart()
				local cf = getCFrameOf(part)
				if cf then
					tweenTo(cf * CFrame.new(0, 3, 0), 300)
					task.wait(0.3)
				end
				local cd = part and part:FindFirstChild("ClickDetector") or getSummonClickDetector()
				if cd then fireclickdetector(cd) end
				task.wait(1)
				startingRaid = false
			end
		end)
	end
end)

-- Auto Raid: follow quái + đánh, không có quái thì bay đảo
task.spawn(function()
	while task.wait() do
		pcall(function()
			if State.AutoRaid then
				if isRaidRunning() then
					if Window then Window:SetStatus("Raiding", true) end
					local mob = checkMobInRaid(State.RaidMobRadius)
					if mob then
						followEnemy(mob)
						equipWeapon(State.SelectWeapon)
						autoHaki()
						while State.AutoRaid and isRaidRunning() and hasParts(mob) and mob.Humanoid.Health > 0 do
							task.wait()
							equipWeapon(State.SelectWeapon)
							autoHaki()
							doAttack()
						end
						stopFollow()
					else
						local locs = Workspace:FindFirstChild("_WorldOrigin")
							and Workspace._WorldOrigin:FindFirstChild("Locations")
						if locs then
							local moved = false
							for i = 5, 1, -1 do
								local isl = locs:FindFirstChild("Island " .. i)
								if isl then
									tweenTo(isl.CFrame * CFrame.new(0, 70, 100), 300)
									moved = true
									break
								end
							end
							if not moved then task.wait(0.5) end
						else
							task.wait(0.5)
						end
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

-- Auto Unstore Fruit <= 1M
task.spawn(function()
	while task.wait(2) do
		pcall(function()
			if State.AutoUnstore and not checkFruitInventory() then
				local inv = invoke("getInventory")
				if type(inv) == "table" then
					for _, item in pairs(inv) do
						if item.Type == "Blox Fruit" and not checkFruitInventory() then
							local price = item.Price or 0
							local rarity = item.Rarity or 99
							if price <= 1000000 or (price == 0 and rarity <= 2) then
								invoke("LoadFruit", item.Name)
								task.wait(1.5)
								break
							end
						end
					end
				end
			end
		end)
	end
end)

-- Anti AFK
LocalPlayer.Idled:Connect(function()
	VirtualUser:Button2Down(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
	task.wait(300)
	VirtualUser:Button2Up(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
end)

-- ===== BUILD UI =====
Window = UI:CreateWindow({
	Title = "Haikyuu Raid",
	Width = 540,
	Height = 400,
})
Window:SetStatus("Idle", false)

local RaidTab = Window:CreateTab("Raid")
local ConfigTab = Window:CreateTab("Settings")

local raidSec = RaidTab:CreateSection("Auto Raid")

local chipDropdown = raidSec:CreateDropdown({
	Name = "Chip",
	Options = raidList,
	Default = State.SelectChip,
	Callback = function(v) State.SelectChip = v end,
})

raidSec:CreateToggle({
	Name = "Auto Buy Chip",
	Default = false,
	Callback = function(v) State.AutoBuyChip = v end,
})
raidSec:CreateToggle({
	Name = "Auto Start Raid",
	Default = false,
	Callback = function(v) State.AutoStartRaid = v end,
})
raidSec:CreateToggle({
	Name = "Auto Raid (Island 1 -> 5)",
	Default = false,
	Callback = function(v)
		State.AutoRaid = v
		if v then
			local char, hrp = getCharHRP()
			if hrp then adzPart.CFrame = hrp.CFrame end
		else
			stopFollow()
		end
	end,
})
raidSec:CreateToggle({
	Name = "Auto Awakening Fruit",
	Default = false,
	Callback = function(v) State.AutoAwakening = v end,
})
raidSec:CreateToggle({
	Name = "Auto Unstore Fruit <= 1M",
	Default = false,
	Callback = function(v) State.AutoUnstore = v end,
})

local combatSec = RaidTab:CreateSection("Weapon & Combat")

local weaponDropdown = combatSec:CreateDropdown({
	Name = "Weapon",
	Options = { "Auto: Melee", "Auto: Sword", "Auto: Gun", "Auto: Blox Fruit" },
	Default = State.SelectWeapon,
	Callback = function(v) State.SelectWeapon = v end,
	OnOpen = function()
		return getBackpackTools(), State.SelectWeapon
	end,
})

combatSec:CreateButton({
	Name = "Refresh Backpack Weapons",
	Callback = function()
		weaponDropdown:Refresh(getBackpackTools(), State.SelectWeapon)
	end,
})
combatSec:CreateToggle({
	Name = "Auto Haki (Buso)",
	Default = true,
	Callback = function(v) State.AutoHaki = v end,
})

local manualSec = RaidTab:CreateSection("Manual & Tween")

manualSec:CreateButton({
	Name = "Force Start Raid (bay toi nut + click)",
	Callback = function()
		local part = getSummonPart()
		local cf = getCFrameOf(part)
		if cf then
			tweenTo(cf * CFrame.new(0, 3, 0), 300)
			task.wait(0.3)
		end
		local cd = part and part:FindFirstChild("ClickDetector") or getSummonClickDetector()
		if cd then fireclickdetector(cd) end
	end,
})
for i = 1, 5 do
	manualSec:CreateButton({
		Name = "Teleport Island " .. i,
		Callback = function()
			local locs = Workspace:FindFirstChild("_WorldOrigin")
				and Workspace._WorldOrigin:FindFirstChild("Locations")
			local isl = locs and locs:FindFirstChild("Island " .. i)
			if isl then tweenTo(isl.CFrame * CFrame.new(0, 70, 100), 300) end
		end,
	})
end

local cfgSec = ConfigTab:CreateSection("Tween Config")

cfgSec:CreateButton({
	Name = "Snap adz -> Character",
	Callback = function()
		local char, hrp = getCharHRP()
		if hrp then adzPart.CFrame = hrp.CFrame end
	end,
})
cfgSec:CreateButton({
	Name = "Snap Character -> adz",
	Callback = function()
		local char, hrp = getCharHRP()
		if hrp then hrp.CFrame = adzPart.CFrame end
	end,
})
cfgSec:CreateButton({
	Name = "Reset adz Part",
	Callback = function()
		if adzPart then adzPart:Destroy() end
		adzPart = Instance.new("Part")
		adzPart.Name = "adz"
		adzPart.Size = Vector3.new(1, 1, 1)
		adzPart.Anchored = true
		adzPart.CanCollide = false
		adzPart.CanTouch = false
		adzPart.Transparency = 1
		adzPart.Parent = Workspace
		local char, hrp = getCharHRP()
		if hrp then adzPart.CFrame = hrp.CFrame end
	end,
})
cfgSec:CreateLabel({
	Text = "Tween bay dung part 'adz' + Heartbeat follow. Auto Raid se follow quai va click + skill Z/X/C/F/V de gay damage. Minimize '-' se thu thanh Dynamic Island o giua mep tren.",
})

print("[Haikyuu-raid] Raid-only loaded | Sea PlaceId: " .. tostring(game.PlaceId))
