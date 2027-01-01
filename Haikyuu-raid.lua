--[[
========================================================
    Haikyuu-raid.lua — Raid ONLY (v18)
    Sửa:
      - PlayMove speed 600 khi bay qua đảo (nhanh)
      - Bay sang đảo ngay khi không có mob (không chờ 1s)
      - KillAura range 2000, quét thẳng Workspace.Enemies (không phụ thuộc vị trí char)
      - Destroy Lava: bật sẵn khi load, quét toàn Workspace mỗi 5s, xoá cả Lava/InteriorLava/part đỏ cam
========================================================
]]

local UI_URL = "https://raw.githubusercontent.com/kietynho/Haikyuu-fixlag/refs/heads/main/Raid-UI.lua"
local TW_URL = "https://raw.githubusercontent.com/kietynho/Haikyuu-fixlag/refs/heads/main/02_Tween.lua"
local FA_URL = "https://raw.githubusercontent.com/kietynho/Haikyuu-fixlag/refs/heads/main/01_FastAttacks.lua"

local UI = getgenv().HaikyuuRaidUI
if not UI then
	local ok, res = pcall(function() return loadstring(game:HttpGet(UI_URL))() end)
	if ok and res then UI = res else warn("[Raid] UI fail: "..tostring(res)); return end
end
if not getgenv().PlayMove then
	local ok, err = pcall(function() loadstring(game:HttpGet(TW_URL))() end)
	if not ok or not getgenv().PlayMove then warn("[Raid] Tween fail: "..tostring(err)); return end
end
if not getgenv().doM1 then
	local ok, err = pcall(function() loadstring(game:HttpGet(FA_URL))() end)
	if not ok or not getgenv().doM1 then warn("[Raid] FA fail: "..tostring(err)); return end
end
if _G.HaikyuuRaidCleanup then pcall(_G.HaikyuuRaidCleanup) end

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace         = game:GetService("Workspace")
local VirtualUser       = game:GetService("VirtualUser")
local LocalPlayer       = Players.LocalPlayer

local CommF = ReplicatedStorage:WaitForChild("Remotes", 9e9):WaitForChild("CommF_", 9e9)
local function invoke(...) return CommF:InvokeServer(...) end
local function hasParts(m) return m and m:FindFirstChild("HumanoidRootPart") and m:FindFirstChild("Humanoid") end

local State = {
	AutoRaid=false, AutoBuyChip=false, AutoStartRaid=false, AutoAwakening=false,
	AutoUnstore=false, AutoHaki=true,
	DestroyLava=true,   -- BẬT SẴN KHI LOAD
	SelectChip="Flame", SelectWeapon="Auto: Melee",
	RaidMobRadius=350, FollowHeight=45, OrbitRadius=20,
	IslandHeight=120, AttackRange=80, IslandIndex=1, KillAura=false,
	OrbitOn=true, KillAuraRange=2000,
	IslandTweenSpeed=600,   -- bay qua đảo nhanh
}
local Window
local toggleAutoBuy, toggleAutoStart, toggleAutoRaid, toggleLava

-- ===== CACHE =====
local Cache = {
	islands = {}, islandsRefreshed = 0,
	summon = nil, npc = nil, enemies = nil,
	mob = nil, mobCheckAt = 0,
	island = 1, lastOrbitEnemy = nil,
	lastLavaScan = 0,
}

local function refreshIslands()
	local now = os.clock()
	if now - Cache.islandsRefreshed < 5 then return end
	Cache.islandsRefreshed = now
	local wo = Workspace:FindFirstChild("_WorldOrigin")
	local locs = wo and wo:FindFirstChild("Locations")
	if locs then
		for i = 1, 5 do Cache.islands[i] = locs:FindFirstChild("Island "..i) end
	end
	if not Cache.enemies then Cache.enemies = Workspace:FindFirstChild("Enemies") end
end

local function getBackpackTools()
	local list = { "Auto: Melee", "Auto: Sword", "Auto: Gun", "Auto: Blox Fruit" }
	local seen = {}
	local function collect(container)
		if not container then return end
		for _, c in ipairs(container:GetChildren()) do
			if c:IsA("Tool") then
				local tip = (c.ToolTip ~= "") and (" ["..c.ToolTip.."]") or ""
				local label = c.Name..tip
				if not seen[label] then seen[label] = true; list[#list+1] = label end
			end
		end
	end
	collect(LocalPlayer:FindFirstChild("Backpack"))
	collect(LocalPlayer.Character)
	return list
end

local function getCFrameOf(obj)
	if not obj then return nil end
	if obj:IsA("BasePart") then return obj.CFrame end
	if obj:IsA("Model") then
		for _, n in ipairs({"HumanoidRootPart","Head","UpperTorso","Torso","Main","Root","Center"}) do
			local p = obj:FindFirstChild(n, true)
			if p and p:IsA("BasePart") then return p.CFrame end
		end
		if obj.PrimaryPart then return obj.PrimaryPart.CFrame end
		for _, ch in ipairs(obj:GetDescendants()) do
			if ch:IsA("BasePart") then return ch.CFrame end
		end
		return nil
	end
	if obj:IsA("Folder") then
		for _, ch in ipairs(obj:GetDescendants()) do
			if ch:IsA("BasePart") then return ch.CFrame end
		end
	end
	return nil
end

local function checkMobInRaid()
	local now = os.clock()
	if now - Cache.mobCheckAt < 0.3 then return Cache.mob end
	Cache.mobCheckAt = now
	local char = LocalPlayer.Character
	if not char then Cache.mob = nil; return nil end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then Cache.mob = nil; return nil end
	refreshIslands()
	local enemies = Cache.enemies or Workspace:FindFirstChild("Enemies")
	if not enemies then Cache.mob = nil; return nil end
	local radius = State.RaidMobRadius
	local best, bestD2 = nil, radius*radius
	local hp = hrp.Position
	for _, e in ipairs(enemies:GetChildren()) do
		if hasParts(e) and e.Humanoid.Health > 0 then
			local ep = e.HumanoidRootPart.Position
			local dx, dy, dz = ep.X-hp.X, ep.Y-hp.Y, ep.Z-hp.Z
			local d2 = dx*dx + dy*dy + dz*dz
			if d2 <= bestD2 then bestD2 = d2; best = e end
		end
	end
	Cache.mob = best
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
	return (LocalPlayer.Backpack and LocalPlayer.Backpack:FindFirstChild(name) ~= nil)
		or (LocalPlayer.Character and LocalPlayer.Character:FindFirstChild(name) ~= nil)
end

local function checkFruitInventory()
	local bp = LocalPlayer:FindFirstChild("Backpack")
	if bp then for _, c in ipairs(bp:GetChildren()) do if c.Name:lower():find("fruit") then return true end end end
	local ch = LocalPlayer.Character
	if ch then for _, c in ipairs(ch:GetChildren()) do if c:IsA("Tool") and c.Name:lower():find("fruit") then return true end end end
	return false
end

local function detectIsland()
	refreshIslands()
	local char = LocalPlayer.Character
	if not char then return Cache.island end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return Cache.island end
	local hp = hrp.Position
	for i = 5, 1, -1 do
		local isl = Cache.islands[i]
		if isl and isl:IsA("BasePart") then
			if (isl.Position - hp).Magnitude <= 300 then Cache.island = i; return i end
		end
	end
	return Cache.island
end

-- KILL AURA (range 2000, không phụ thuộc vị trí char)
local function killAuraTick()
	if not State.KillAura then return end
	local enemies = Cache.enemies or Workspace:FindFirstChild("Enemies")
	if not enemies then return end
	local char = LocalPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hp = hrp and hrp.Position or Vector3.zero
	local range2 = State.KillAuraRange * State.KillAuraRange

	for _, e in ipairs(enemies:GetChildren()) do
		if hasParts(e) and e.Humanoid.Health > 0 then
			local ehrp = e.HumanoidRootPart
			local ep = ehrp.Position
			-- nếu không có hrp (nhân vật chết) thì vẫn đánh
			local inRange = true
			if hrp then
				local dx, dy, dz = ep.X-hp.X, ep.Y-hp.Y, ep.Z-hp.Z
				inRange = (dx*dx + dy*dy + dz*dz) <= range2
			end
			if inRange then
				pcall(function()
					e.Humanoid.Health = 0
					e.Humanoid:ChangeState(14)
					if not e:GetAttribute("_KA_SET") then
						e:SetAttribute("_KA_SET", true)
						ehrp.CanCollide = false
						e.Humanoid.JumpPower = 0
						e.Humanoid.WalkSpeed = 0
						ehrp.Size = Vector3.new(50, 50, 50)
					end
				end)
			end
		end
	end
end

-- DESTROY LAVA (quét rộng, xoá cả Lava / InteriorLava / part đỏ-cam)
local function destroyLavaPass()
	local now = os.clock()
	if now - Cache.lastLavaScan < 5 then return end
	Cache.lastLavaScan = now

	local toDestroy = {}
	local function scanRoot(root)
		for _, d in ipairs(root:GetDescendants()) do
			if d:IsA("BasePart") then
				local n = d.Name:lower()
				if n:find("lava") then
					toDestroy[#toDestroy+1] = d
				elseif d.BrickColor and (d.BrickColor == BrickColor.new("Bright red") or d.BrickColor == BrickColor.new("Neon orange")) then
					toDestroy[#toDestroy+1] = d
				end
			end
		end
	end
	scanRoot(Workspace)
	scanRoot(ReplicatedStorage)

	for i = 1, #toDestroy do
		local p = toDestroy[i]
		pcall(function()
			p.CanTouch = false
			p.CanCollide = false
			p:Destroy()
		end)
	end
end

-- SUMMON / NPC
local function findRaidSummon()
	if Cache.summon and Cache.summon.Parent then return Cache.summon end
	local map = Workspace:FindFirstChild("Map")
	if map then
		for _, path in ipairs({
			{"CircleIsland","RaidSummon2"},{"CircleIsland","RaidSummon"},
			{"Boat Castle","RaidSummon2"},{"Boat Castle","RaidSummon"},
			{"BoatCastle","RaidSummon2"},{"BoatCastle","RaidSummon"},
			{"Raids","RaidSummon2"},{"RaidIsland","RaidSummon2"},
			{"Jungle","RaidSummon2"},{"Jungle","RaidSummon"},
		}) do
			local a = map:FindFirstChild(path[1])
			local b = a and a:FindFirstChild(path[2])
			if b then Cache.summon = b; return b end
		end
	end
	for _, name in ipairs({"RaidSummon2","RaidSummon"}) do
		local f = Workspace:FindFirstChild(name, true)
		if f then Cache.summon = f; return f end
	end
	return nil
end

local function getSummonButtonPart(s)
	if not s then return nil end
	local b = s:FindFirstChild("Button")
	if b then
		local m = b:FindFirstChild("Main")
		if m then return m end
		if b:IsA("BasePart") then return b end
	end
	return nil
end

local function getSummonClickDetector(s)
	if not s then return nil end
	local b = s:FindFirstChild("Button")
	if b then
		local m = b:FindFirstChild("Main")
		if m then local cd = m:FindFirstChild("ClickDetector"); if cd then return cd end end
	end
	for _, d in ipairs(s:GetDescendants()) do
		if d:IsA("ClickDetector") then return d end
	end
	return nil
end

local function findRaidNpc()
	if Cache.npc and Cache.npc.Parent then return Cache.npc end
	local summon = findRaidSummon()
	local scf = getCFrameOf(summon)
	local spos = scf and scf.Position or nil
	local candidates, seen = {}, {}
	local function add(o)
		if o and not seen[o] and (o:IsA("Model") or o:IsA("BasePart") or o:IsA("Folder")) then
			local cf = getCFrameOf(o)
			if cf and cf.Position.Magnitude > 5 then seen[o]=true; candidates[#candidates+1]=o end
		end
	end
	local map = Workspace:FindFirstChild("Map")
	if map then
		for _, d in ipairs(map:GetDescendants()) do
			if d:IsA("Model") or d:IsA("BasePart") then
				local l = d.Name:lower()
				if l:find("chip") or (l:find("raid") and (l:find("npc") or l:find("dealer") or l:find("master") or l:find("merchant") or l:find("shop") or l:find("guy"))) then
					if l ~= "raidsummon" and l ~= "raidsummon2" and l ~= "button" then add(d) end
				end
			end
		end
	end
	if spos then
		for _, d in ipairs(Workspace:GetDescendants()) do
			if d:IsA("Model") then
				local cf = getCFrameOf(d)
				if cf and (cf.Position - spos).Magnitude <= 250 then
					if d:FindFirstChildOfClass("Humanoid") or d:FindFirstChildWhichIsA("ClickDetector", true) or d:FindFirstChildWhichIsA("ProximityPrompt", true) then
						if d ~= summon and not d.Name:lower():find("dummy") and not d.Name:lower():find("player") then add(d) end
					end
				end
			end
		end
	end
	if #candidates == 0 then return nil end
	local best, bestScore = nil, -math.huge
	for _, c in ipairs(candidates) do
		local cf = getCFrameOf(c)
		local l = c.Name:lower()
		local sc = 0
		if l:find("chip") or l:find("raid") then sc = sc + 1000 end
		if spos and cf then sc = sc - (cf.Position - spos).Magnitude * 0.1 end
		if sc > bestScore then bestScore = sc; best = c end
	end
	Cache.npc = best or candidates[1]
	return Cache.npc
end

local function tryBuyChipRemotes(chipName)
	pcall(function() invoke("RaidsNpc","Select",chipName) end); task.wait(0.5)
	if checkBalo("Special Microchip") then return true end
	pcall(function() invoke("RaidsNpc","Buy",chipName) end); task.wait(0.5)
	if checkBalo("Special Microchip") then return true end
	pcall(function() invoke("RaidsNpc","Select",chipName); task.wait(0.1); invoke("RaidsNpc","Buy") end); task.wait(0.5)
	if checkBalo("Special Microchip") then return true end
	pcall(function() invoke("RaidsNpc","BuyChip",chipName) end); task.wait(0.5)
	return checkBalo("Special Microchip")
end

local function buyChipFlow()
	if checkBalo("Special Microchip") then return true end
	local npc = findRaidNpc()
	if npc then
		local cf = getCFrameOf(npc)
		if cf then getgenv().PlayMove(cf * CFrame.new(0,3,3)); task.wait(0.3) end
	end
	return tryBuyChipRemotes(State.SelectChip)
end

local function startRaidFlow()
	local s = findRaidSummon()
	if not s then return false end
	local bp = getSummonButtonPart(s)
	local cf = getCFrameOf(bp or s)
	if cf then getgenv().PlayMove(cf * CFrame.new(0,3,0)); task.wait(0.3) end
	local cd = getSummonClickDetector(s)
	if cd then fireclickdetector(cd); task.wait(1); return isRaidRunning() end
	return false
end

local FRUIT_PRICES = {
	Rocket=5000, Spin=3000, Chop=30000, Spring=60000, Bomb=80000,
	Smoke=100000, Spike=180000, Flame=250000, Ice=350000, Sand=420000,
	Dark=500000, Diamond=600000, Light=650000, Rubber=750000, Barrier=800000,
	Magma=850000, Door=950000, Quake=1000000,
}
local function isFruitUnder1M(item)
	if item.Price and tonumber(item.Price) then return tonumber(item.Price) <= 1000000 end
	local p = FRUIT_PRICES[item.Name]; if p then return p <= 1000000 end
	local r = item.Rarity
	if type(r) == "number" then return r <= 2 end
	if type(r) == "string" then local l = r:lower(); return l:find("common") ~= nil or l:find("uncommon") ~= nil end
	return false
end

local function cleanup()
	pcall(function()
		Cache.lastOrbitEnemy = nil
		if getgenv().StopOrbit then getgenv().StopOrbit() end
		if getgenv().Tween then getgenv().Tween.alive = false end
		local c = LocalPlayer.Character
		if c then
			local h = c:FindFirstChildOfClass("Humanoid")
			if h then h.PlatformStand = false end
			local hrp = c:FindFirstChild("HumanoidRootPart")
			if hrp then hrp.Velocity = Vector3.zero; hrp.AssemblyLinearVelocity = Vector3.zero end
		end
	end)
end
_G.HaikyuuRaidCleanup = cleanup

-- ===== LOOPS =====
task.spawn(function()
	while task.wait(1) do
		pcall(function()
			if State.AutoAwakening then invoke("Awakener","Awaken") end
			if State.AutoUnstore and not checkFruitInventory() then
				local inv = invoke("getInventory")
				if type(inv) == "table" then
					for _, item in ipairs(inv) do
						if item.Type == "Blox Fruit" and not checkFruitInventory() and isFruitUnder1M(item) then
							invoke("LoadFruit", item.Name); task.wait(1.5); break
						end
					end
				end
			end
		end)
	end
end)

task.spawn(function()
	local busy = false
	while task.wait(1) do
		pcall(function()
			if State.AutoBuyChip and not checkBalo("Special Microchip") and not isRaidRunning() and not busy then
				busy = true; buyChipFlow(); busy = false
			end
		end)
	end
end)

task.spawn(function()
	local busy = false
	while task.wait(1) do
		pcall(function()
			if State.AutoStartRaid and not isRaidRunning() and checkBalo("Special Microchip") and not busy then
				busy = true; startRaidFlow(); busy = false
			end
		end)
	end
end)

-- KillAura + detect Island 5
task.spawn(function()
	while task.wait(0.2) do
		pcall(function()
			if State.AutoRaid and isRaidRunning() then
				local isl = detectIsland()
				State.KillAura = (isl == 5)
			else
				State.KillAura = false
			end
			if State.KillAura then killAuraTick() end
		end)
	end
end)

-- Destroy Lava (bật sẵn khi load; loop 1s, bên trong tự cache 5s)
task.spawn(function()
	while task.wait(1) do
		if State.DestroyLava then pcall(destroyLavaPass) end
	end
end)

-- doM1 loop (chỉ đảo != 5)
task.spawn(function()
	while task.wait(0.10) do
		pcall(function()
			if not State.AutoRaid then return end
			if not isRaidRunning() then return end
			if detectIsland() == 5 then return end
			local mob = Cache.mob
			if mob and hasParts(mob) and mob.Humanoid.Health > 0 then
				getgenv().doM1(State.AttackRange)
			end
		end)
	end
end)

-- AUTO RAID LOOP 0.25s
task.spawn(function()
	while task.wait(0.25) do
		pcall(function()
			if not State.AutoRaid then
				if getgenv().StopOrbit then getgenv().StopOrbit() end
				Cache.lastOrbitEnemy = nil
				if Window then Window:SetStatus("Idle", false) end
				return
			end
			if not isRaidRunning() then
				if getgenv().StopOrbit then getgenv().StopOrbit() end
				Cache.lastOrbitEnemy = nil
				if Window then Window:SetStatus("Auto Raid", true) end
				return
			end
			if Window then Window:SetStatus("Raiding", true) end

			local island = detectIsland()
			if island == 5 then
				if getgenv().StopOrbit then getgenv().StopOrbit() end
				Cache.lastOrbitEnemy = nil
				return
			end

			local mob = checkMobInRaid()
			if mob then
				getgenv().equipWeapon(State.SelectWeapon)
				getgenv().autoHaki()
				if State.OrbitOn then
					if Cache.lastOrbitEnemy ~= mob then
						getgenv().OrbitEnemy(mob, State.FollowHeight, State.OrbitRadius)
						Cache.lastOrbitEnemy = mob
					end
				else
					getgenv().PlayMove(mob.HumanoidRootPart.CFrame * CFrame.new(0, State.FollowHeight, 0), 180)
					Cache.lastOrbitEnemy = nil
				end
			else
				-- Không có mob -> bay sang đảo NGAY (không chờ)
				Cache.lastOrbitEnemy = nil
				refreshIslands()
				for i = 5, 1, -1 do
					local isl = Cache.islands[i]
					if isl and isl:IsA("BasePart") then
						getgenv().PlayMove(isl.CFrame * CFrame.new(0, State.IslandHeight, 100), State.IslandTweenSpeed)
						break
					end
				end
			end
		end)
	end
end)

LocalPlayer.Idled:Connect(function()
	VirtualUser:Button2Down(Vector2.new(0,0), workspace.CurrentCamera.CFrame)
	task.wait(300)
	VirtualUser:Button2Up(Vector2.new(0,0), workspace.CurrentCamera.CFrame)
end)

LocalPlayer.CharacterAdded:Connect(function()
	task.wait(1); cleanup()
end)

-- ===== UI =====
Window = UI:CreateWindow({ Title = "Haikyuu Raid", Width = 660, Height = 440 })
Window:SetStatus("Idle", false)
Window.ScreenGui.Destroying:Connect(cleanup)

-- Tab Raid chính (UI tự vẽ 2 cột: Fragments + Modes bên trái, Fruits > 1M bên phải)
local RaidTab = Window:CreateTab("Raid")

-- Gắn các mode vào cột trái
Window.AddModeToggle("Auto Raid", false, function(v)
	State.AutoRaid = v
	if not v then cleanup() end
end)
Window.AddModeToggle("Auto Buy Chip", false, function(v)
	State.AutoBuyChip = v
end)
Window.AddModeToggle("Auto Start Raid", false, function(v)
	State.AutoStartRaid = v
end)
Window.AddModeToggle("Destroy Lava", true, function(v)
	State.DestroyLava = v
end)
Window.AddModeToggle("Orbit quanh quái", true, function(v)
	State.OrbitOn = v
end)
Window.AddModeToggle("Auto Awakening", false, function(v)
	State.AutoAwakening = v
end)
Window.AddModeToggle("Auto Unstore <=1M", false, function(v)
	State.AutoUnstore = v
end)

-- Các toggle cũ gán thành object có hàm :Set để nút Force Stop vẫn tắt được
toggleAutoRaid  = { Set = function(self, v) State.AutoRaid = v; if not v then cleanup() end end }
toggleAutoBuy   = { Set = function(self, v) State.AutoBuyChip = v end }
toggleAutoStart = { Set = function(self, v) State.AutoStartRaid = v end }

-- Tab Settings (chứa Weapon / Manual & Debug / Tween & Safety)
local ConfigTab = Window:CreateTab("Settings")

-- ===== WEAPON & COMBAT =====
local combatSec = ConfigTab:CreateSection("Weapon & Combat")

local weaponDropdown = combatSec:CreateDropdown({
	Name = "Weapon",
	Options = { "Auto: Melee", "Auto: Sword", "Auto: Gun", "Auto: Blox Fruit" },
	Default = State.SelectWeapon,
	Callback = function(v) State.SelectWeapon = v end,
	OnOpen = function() return getBackpackTools(), State.SelectWeapon end,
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
	Callback = function(v)
		State.AutoHaki = v
		if getgenv().setAutoHaki then getgenv().setAutoHaki(v) end
	end,
})

-- ===== MANUAL & DEBUG =====
local manualSec = ConfigTab:CreateSection("Manual & Debug")

manualSec:CreateButton({
	Name = "Force Start Raid",
	Callback = function()
		local s = findRaidSummon()
		if not s then return end
		local bp = getSummonButtonPart(s)
		local cf = getCFrameOf(bp or s)
		if cf then
			getgenv().PlayMove(cf * CFrame.new(0, 3, 0))
			task.wait(0.3)
		end
		local cd = getSummonClickDetector(s)
		if cd then fireclickdetector(cd) end
	end,
})

manualSec:CreateButton({
	Name = "Test Find NPC",
	Callback = function()
		local npc = findRaidNpc()
		print("[Raid] NPC:", npc and npc:GetFullName() or "nil")
		if npc then
			local cf = getCFrameOf(npc)
			print("[Raid] pos:", cf and tostring(cf.Position) or "nil")
		end
	end,
})

manualSec:CreateButton({
	Name = "Destroy Lava Now",
	Callback = function()
		Cache.lastLavaScan = 0
		destroyLavaPass()
		print("[Raid] Lava destroyed")
	end,
})

for i = 1, 5 do
	manualSec:CreateButton({
		Name = "Teleport Island " .. i,
		Callback = function()
			refreshIslands()
			local isl = Cache.islands[i]
			if isl then
				getgenv().PlayMove(isl.CFrame * CFrame.new(0, State.IslandHeight, 100), State.IslandTweenSpeed)
			end
		end,
	})
end

-- ===== TWEEN & SAFETY =====
local cfgSec = ConfigTab:CreateSection("Tween & Safety")

cfgSec:CreateButton({
	Name = "Force Stop (Reset Character)",
	Callback = function()
		if toggleAutoBuy then toggleAutoBuy:Set(false) end
		if toggleAutoStart then toggleAutoStart:Set(false) end
		if toggleAutoRaid then toggleAutoRaid:Set(false) end
		cleanup()
		print("[Raid] Forced stop.")
	end,
})

cfgSec:CreateLabel({
	Text = "v18: Bay đảo speed 600 (nhanh), bay gần quái speed 180/Orbit (không giật). KillAura range 2000. Destroy Lava bật mặc định, quét toàn Workspace mỗi 5s (xoá Lava + InteriorLava + part đỏ-cam).",
})

print("[Haikyuu-raid] v18 loaded | PlaceId: " .. tostring(game.PlaceId))
