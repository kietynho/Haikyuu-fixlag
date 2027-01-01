--[[
========================================================
    Haikyuu-raid.lua — Raid ONLY (v10)
    - Sửa triệt để giật/rơi: PlatformStand + Velocity=0 + ép HRP mỗi Heartbeat
    - FollowHeight = 45 khi bám quái, bay đảo offset Y = 120
    - Gọi 01_FastAttacks.lua: getgenv().doM1 / equipWeapon / autoHaki / setAutoHaki
    - Tích hợp PlayMove nội bộ (không cần load 02_Tween.lua nữa)
    - Auto Buy Chip (dialog NPC) / Auto Start Raid / Auto Raid / Awakening / Unstore
========================================================
]]

-- ===== RAW URLS =====
local UI_URL = "https://raw.githubusercontent.com/kietynho/Haikyuu-fixlag/refs/heads/main/Raid-UI.lua"
local FA_URL = "https://raw.githubusercontent.com/kietynho/Haikyuu-fixlag/refs/heads/main/01_FastAttacks.lua"

-- ===== LOAD UI =====
local UI = getgenv().HaikyuuRaidUI
if not UI then
	local ok, res = pcall(function() return loadstring(game:HttpGet(UI_URL))() end)
	if ok and res then UI = res else
		warn("[Haikyuu-raid] Không load được UI: " .. tostring(res))
		return
	end
end

-- ===== LOAD FAST ATTACKS =====
if not getgenv().doM1 then
	local ok, err = pcall(function() loadstring(game:HttpGet(FA_URL))() end)
	if not ok or not getgenv().doM1 then
		warn("[Haikyuu-raid] Không load được 01_FastAttacks: " .. tostring(err))
		return
	end
end

if _G.HaikyuuRaidCleanup then pcall(_G.HaikyuuRaidCleanup) end

-- ===== SERVICES =====
local Players             = game:GetService("Players")
local ReplicatedStorage   = game:GetService("ReplicatedStorage")
local Workspace           = game:GetService("Workspace")
local RunService          = game:GetService("RunService")
local VirtualUser         = game:GetService("VirtualUser")
local LocalPlayer         = Players.LocalPlayer

local CommF = ReplicatedStorage:WaitForChild("Remotes", 9e9):WaitForChild("CommF_", 9e9)
local function invoke(...) return CommF:InvokeServer(...) end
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
	FollowHeight   = 45,     -- bám quái trên cao 45 studs
	IslandHeight   = 120,    -- bay qua đảo cao 120 studs
	AttackRange    = 80,
	TweenSpeed     = 350,
}

local Window
local toggleAutoBuy, toggleAutoStart, toggleAutoRaid

-- ===== TWEEN ENGINE NỘI BỘ (có PlatformStand + Velocity=0) =====
local Tween = {
	Target   = nil,
	Root     = nil,
	Alive    = false,
	LastStep = 0,
	Pause    = function(self) self.Alive = false end,
	Cancel   = function(self) self.Alive = false end,
}

local savedPlatform = false

local function setPlatform(v)
	local char = LocalPlayer.Character
	if not char then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	if hum.PlatformStand ~= v then
		hum.PlatformStand = v
		savedPlatform = v
	end
end

local function zeroVelocity(hrp)
	if not hrp then return end
	hrp.Velocity = Vector3.zero
	hrp.AssemblyLinearVelocity = Vector3.zero
end

local function startLoop(tbl, hrp)
	task.spawn(function()
		pcall(function()
			local char = hrp.Parent
			local humanoid = char and char:FindFirstChildOfClass("Humanoid")
			while tbl.Alive do
				local dt = RunService.Heartbeat:Wait()
				tbl.LastStep = os.clock()
				if not hrp.Parent or hrp.Parent ~= char
					or not humanoid or humanoid.Health <= 0
					or hrp.Anchored then
					break
				end
				zeroVelocity(hrp)
				local dist = (tbl.Target.Position - hrp.Position).Magnitude
				local step = State.TweenSpeed * dt
				if dist <= step then
					hrp.CFrame = tbl.Target
					break
				end
				hrp.CFrame = hrp.CFrame:Lerp(tbl.Target, step / dist)
			end
		end)
		tbl.Alive = false
		if Tween == tbl then Tween.Alive = false end
	end)
end

local function PlayMove(cf)
	local char = LocalPlayer.Character
	if not char then return end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end

	setPlatform(true)

	if Tween.Alive then
		if Tween.Root ~= hrp then
			Tween.Alive = false
		elseif os.clock() - Tween.LastStep < 0.5 then
			Tween.Target = cf
			return Tween
		else
			Tween.Alive = false
		end
	end

	Tween.Target = cf
	Tween.Root = hrp
	Tween.Alive = true
	Tween.LastStep = os.clock()
	startLoop(Tween, hrp)
	return Tween
end

-- ===== FOLLOW ENEMY (giữ vị trí tuyệt đối trên đầu quái) =====
local FollowingEnemy = nil
local FollowHeight = State.FollowHeight

local function setFollowEnemy(enemy)
	FollowingEnemy = enemy
	if enemy and hasParts(enemy) then
		setPlatform(true)
		local char = LocalPlayer.Character
		if char then
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if hrp then
				hrp.CFrame = enemy.HumanoidRootPart.CFrame * CFrame.new(0, FollowHeight, 0)
				zeroVelocity(hrp)
			end
		end
	end
end

local function stopFollow()
	FollowingEnemy = nil
	setPlatform(false)
end

-- Vòng Heartbeat giữ nhân vật trên đầu quái mỗi frame
RunService.Heartbeat:Connect(function()
	if not FollowingEnemy or not hasParts(FollowingEnemy) then return end
	local char = LocalPlayer.Character
	if not char then return end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum and not hum.PlatformStand then hum.PlatformStand = true end
	hrp.CFrame = FollowingEnemy.HumanoidRootPart.CFrame * CFrame.new(0, FollowHeight, 0)
	zeroVelocity(hrp)
end)

-- ===== WEAPON LIST (cho dropdown UI) =====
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

-- ===== RAID HELPERS =====
local function getCFrameOf(obj)
	if not obj then return nil end
	if obj:IsA("BasePart") then return obj.CFrame end
	if obj:IsA("Model") then
		for _, name in ipairs({ "HumanoidRootPart", "Head", "UpperTorso", "Torso", "Main", "Root", "Center" }) do
			local part = obj:FindFirstChild(name, true)
			if part and part:IsA("BasePart") then return part.CFrame end
		end
		if obj.PrimaryPart then return obj.PrimaryPart.CFrame end
		for _, child in ipairs(obj:GetDescendants()) do
			if child:IsA("BasePart") then return child.CFrame end
		end
		return nil
	end
	if obj:IsA("Folder") then
		for _, child in ipairs(obj:GetDescendants()) do
			if child:IsA("BasePart") then return child.CFrame end
		end
	end
	return nil
end

local function checkMobInRaid(radius)
	local char = LocalPlayer.Character
	if not char then return nil end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return nil end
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

-- ===== RAID SUMMON =====
local function findRaidSummon()
	local map = Workspace:FindFirstChild("Map")
	if map then
		for _, path in ipairs({
			{ "CircleIsland", "RaidSummon2" }, { "CircleIsland", "RaidSummon" },
			{ "Boat Castle", "RaidSummon2" }, { "Boat Castle", "RaidSummon" },
			{ "BoatCastle", "RaidSummon2" }, { "BoatCastle", "RaidSummon" },
			{ "Raids", "RaidSummon2" }, { "RaidIsland", "RaidSummon2" },
			{ "Jungle", "RaidSummon2" }, { "Jungle", "RaidSummon" },
		}) do
			local a = map:FindFirstChild(path[1])
			local b = a and a:FindFirstChild(path[2])
			if b then return b end
		end
	end
	for _, name in ipairs({ "RaidSummon2", "RaidSummon" }) do
		local found = Workspace:FindFirstChild(name, true)
		if found then return found end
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

-- ===== RAID NPC =====
local function findRaidNpc()
	local summon = findRaidSummon()
	local summonCF = getCFrameOf(summon)
	local summonPos = summonCF and summonCF.Position or nil

	local candidates, seen = {}, {}
	local function addCandidate(obj)
		if obj and not seen[obj] and (obj:IsA("Model") or obj:IsA("BasePart") or obj:IsA("Folder")) then
			local cf = getCFrameOf(obj)
			if cf and cf.Position.Magnitude > 5 then
				seen[obj] = true
				table.insert(candidates, obj)
			end
		end
	end

	for _, d in ipairs(Workspace:GetDescendants()) do
		if d:IsA("Model") or d:IsA("BasePart") or d:IsA("Folder") then
			local lower = d.Name:lower()
			if lower:find("chip")
				or (lower:find("raid") and (lower:find("npc") or lower:find("dealer") or lower:find("master") or lower:find("merchant") or lower:find("shop") or lower:find("guy")))
				or lower == "raidsnpc" or lower == "raidnpc" then
				if lower ~= "raidsummon" and lower ~= "raidsummon2" and lower ~= "button" then
					addCandidate(d)
				end
			end
		end
	end

	if summonPos then
		for _, d in ipairs(Workspace:GetDescendants()) do
			if d:IsA("Model") then
				local cf = getCFrameOf(d)
				if cf and (cf.Position - summonPos).Magnitude <= 250 then
					local hasHumanoid = d:FindFirstChildOfClass("Humanoid") ~= nil
					local hasClick = d:FindFirstChildWhichIsA("ClickDetector", true) ~= nil
					local hasPrompt = d:FindFirstChildWhichIsA("ProximityPrompt", true) ~= nil
					if (hasHumanoid or hasClick or hasPrompt) and d ~= summon then
						local lower = d.Name:lower()
						if not lower:find("dummy") and not lower:find("player") then
							addCandidate(d)
						end
					end
				end
			end
		end
	end

	if #candidates == 0 then return nil end
	local best, bestScore = nil, -math.huge
	for _, cand in ipairs(candidates) do
		local cf = getCFrameOf(cand)
		local lower = cand.Name:lower()
		local score = 0
		if lower:find("chip") or lower:find("raid") then score += 1000 end
		if summonPos and cf then score -= (cf.Position - summonPos).Magnitude * 0.1 end
		if score > bestScore then bestScore = score; best = cand end
	end
	return best or candidates[1]
end

-- ===== BUY / START FLOWS =====
local function tryBuyChipRemotes(chipName)
	pcall(function() invoke("RaidsNpc", "Select", chipName) end)
	task.wait(0.5)
	if checkBalo("Special Microchip") then return true end

	pcall(function() invoke("RaidsNpc", "Buy", chipName) end)
	task.wait(0.5)
	if checkBalo("Special Microchip") then return true end

	pcall(function()
		invoke("RaidsNpc", "Select", chipName)
		task.wait(0.1)
		invoke("RaidsNpc", "Buy")
	end)
	task.wait(0.5)
	if checkBalo("Special Microchip") then return true end

	pcall(function() invoke("RaidsNpc", "BuyChip", chipName) end)
	task.wait(0.5)
	return checkBalo("Special Microchip")
end

local function buyChipFlow()
	if checkBalo("Special Microchip") then return true end
	local npc = findRaidNpc()
	if npc then
		local cf = getCFrameOf(npc)
		if cf then
			PlayMove(cf * CFrame.new(0, 3, 3))
			task.wait(0.3)
		end
	end
	return tryBuyChipRemotes(State.SelectChip)
end

local function startRaidFlow()
	local summon = findRaidSummon()
	if not summon then return false end
	local bp = getSummonButtonPart(summon)
	local cf = getCFrameOf(bp or summon)
	if cf then
		PlayMove(cf * CFrame.new(0, 3, 0))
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

-- ===== AUTO UNSTORE <= 1M =====
local FRUIT_PRICES = {
	Rocket = 5000, Spin = 3000, Chop = 30000, Spring = 60000, Bomb = 80000,
	Smoke = 100000, Spike = 180000, Flame = 250000, Ice = 350000, Sand = 420000,
	Dark = 500000, Diamond = 600000, Light = 650000, Rubber = 750000, Barrier = 800000,
	Magma = 850000, Door = 950000, Quake = 1000000,
}
local function isFruitUnder1M(item)
	if item.Price and tonumber(item.Price) then return tonumber(item.Price) <= 1000000 end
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

-- ===== CLEANUP =====
local function cleanup()
	pcall(function()
		FollowingEnemy = nil
		if Tween then Tween.Alive = false end
		setPlatform(false)
		local char = LocalPlayer.Character
		if char then
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if hrp then zeroVelocity(hrp) end
		end
	end)
end
_G.HaikyuuRaidCleanup = cleanup

-- ===== LOOPS =====
task.spawn(function()
	while task.wait() do
		pcall(function()
			if State.AutoAwakening then invoke("Awakener", "Awaken") end
		end)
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
						getgenv().equipWeapon(State.SelectWeapon)
						getgenv().autoHaki()
						setFollowEnemy(mob)
						while State.AutoRaid and isRaidRunning() and hasParts(mob) and mob.Humanoid.Health > 0 do
							task.wait(0.10)
							if not hasParts(mob) then break end
							-- Đảm bảo vẫn ép vị trí nếu Heartbeat chưa kịp
							local char = LocalPlayer.Character
							if char then
								local hrp = char:FindFirstChild("HumanoidRootPart")
								if hrp then
									hrp.CFrame = mob.HumanoidRootPart.CFrame * CFrame.new(0, FollowHeight, 0)
									zeroVelocity(hrp)
								end
							end
							getgenv().doM1(State.AttackRange)
						end
						stopFollow()
					else
						local locs = Workspace:FindFirstChild("_WorldOrigin")
							and Workspace._WorldOrigin:FindFirstChild("Locations")
						local moved = false
						if locs then
							for i = 5, 1, -1 do
								local isl = locs:FindFirstChild("Island " .. i)
								if isl then
									PlayMove(isl.CFrame * CFrame.new(0, State.IslandHeight, 100))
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
				stopFollow()
				if Window then Window:SetStatus("Idle", false) end
				task.wait(0.3)
			end
		end)
	end
end)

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

-- ===== CHARACTER RESET =====
LocalPlayer.CharacterAdded:Connect(function()
	task.wait(1)
	cleanup()
end)

-- ===== BUILD UI =====
Window = UI:CreateWindow({ Title = "Haikyuu Raid", Width = 540, Height = 420 })
Window:SetStatus("Idle", false)
Window.ScreenGui.Destroying:Connect(cleanup)

local RaidTab   = Window:CreateTab("Raid")
local ConfigTab = Window:CreateTab("Settings")

local raidSec = RaidTab:CreateSection("Auto Raid")

raidSec:CreateDropdown({
	Name = "Chip",
	Options = { "Flame", "Ice", "Quake", "Light", "Dark", "Magma", "Bird" },
	Default = State.SelectChip,
	Callback = function(v) State.SelectChip = v end,
})

toggleAutoBuy = raidSec:CreateToggle({
	Name = "Auto Buy Chip",
	Default = false,
	Callback = function(v) State.AutoBuyChip = v end,
})
toggleAutoStart = raidSec:CreateToggle({
	Name = "Auto Start Raid",
	Default = false,
	Callback = function(v) State.AutoStartRaid = v end,
})
toggleAutoRaid = raidSec:CreateToggle({
	Name = "Auto Raid (Island 1 -> 5)",
	Default = false,
	Callback = function(v)
		State.AutoRaid = v
		if not v then cleanup() end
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
	OnOpen = function() return getBackpackTools(), State.SelectWeapon end,
})
combatSec:CreateButton({
	Name = "Refresh Backpack Weapons",
	Callback = function() weaponDropdown:Refresh(getBackpackTools(), State.SelectWeapon) end,
})
combatSec:CreateToggle({
	Name = "Auto Haki (Buso)",
	Default = true,
	Callback = function(v)
		State.AutoHaki = v
		if getgenv().setAutoHaki then getgenv().setAutoHaki(v) end
	end,
})

local manualSec = RaidTab:CreateSection("Manual & Debug")
manualSec:CreateButton({
	Name = "Force Start Raid",
	Callback = function()
		local summon = findRaidSummon()
		if not summon then return end
		local bp = getSummonButtonPart(summon)
		local cf = getCFrameOf(bp or summon)
		if cf then PlayMove(cf * CFrame.new(0, 3, 0)); task.wait(0.3) end
		local cd = getSummonClickDetector(summon)
		if cd then fireclickdetector(cd) end
	end,
})
manualSec:CreateButton({
	Name = "Test Find NPC",
	Callback = function()
		local npc = findRaidNpc()
		print("[Haikyuu-raid] NPC:", npc and npc:GetFullName() or "nil")
		if npc then
			local cf = getCFrameOf(npc)
			print("[Haikyuu-raid] NPC pos:", cf and tostring(cf.Position) or "nil")
		end
	end,
})
for i = 1, 5 do
	manualSec:CreateButton({
		Name = "Teleport Island " .. i,
		Callback = function()
			local locs = Workspace:FindFirstChild("_WorldOrigin") and Workspace._WorldOrigin:FindFirstChild("Locations")
			local isl = locs and locs:FindFirstChild("Island " .. i)
			if isl then PlayMove(isl.CFrame * CFrame.new(0, State.IslandHeight, 100)) end
		end,
	})
end

local cfgSec = ConfigTab:CreateSection("Tween & Safety")
cfgSec:CreateButton({
	Name = "Force Stop (Reset Character)",
	Callback = function()
		if toggleAutoBuy then toggleAutoBuy:Set(false) end
		if toggleAutoStart then toggleAutoStart:Set(false) end
		if toggleAutoRaid then toggleAutoRaid:Set(false) end
		cleanup()
		print("[Haikyuu-raid] Forced stop.")
	end,
})
cfgSec:CreateLabel({
	Text = "PlayMove tích hợp: PlatformStand + Velocity=0 mỗi frame để không bị rơi/giật. Bám quái +45 studs, bay đảo +120 studs. Combat dùng doM1 từ 01_FastAttacks.lua.",
})

print("[Haikyuu-raid] v10 loaded | PlaceId: " .. tostring(game.PlaceId))
