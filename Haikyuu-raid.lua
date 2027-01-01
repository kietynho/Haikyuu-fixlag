--[[
========================================================
    Haikyuu-raid.lua — Raid ONLY (v13 — optimized)
    Tối ưu:
      - 1 Heartbeat duy nhất (gộp follow + playmove)
      - Không GetDescendants() toàn Workspace mỗi vòng
      - Destroy Lava dùng DescendantAdded + poll 3s
      - Cache Island 1..5, RaidSummon, RaidNpc
      - KillAura chỉ set size 1 lần / quái (_KA)
      - doM1 gọi trực tiếp, không lồng task.wait
========================================================
]]

-- ===== LOAD UI / FA =====
local UI_URL = "https://raw.githubusercontent.com/kietynho/Haikyuu-fixlag/refs/heads/main/Raid-UI.lua"
local FA_URL = "https://raw.githubusercontent.com/kietynho/Haikyuu-fixlag/refs/heads/main/01_FastAttacks.lua"

local UI = getgenv().HaikyuuRaidUI
if not UI then
	local ok, res = pcall(function() return loadstring(game:HttpGet(UI_URL))() end)
	if ok and res then UI = res else warn("[Raid] UI fail: "..tostring(res)); return end
end
if not getgenv().doM1 then
	local ok, err = pcall(function() loadstring(game:HttpGet(FA_URL))() end)
	if not ok or not getgenv().doM1 then warn("[Raid] FA fail: "..tostring(err)); return end
end
if _G.HaikyuuRaidCleanup then pcall(_G.HaikyuuRaidCleanup) end

-- ===== SERVICES =====
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace         = game:GetService("Workspace")
local RunService        = game:GetService("RunService")
local VirtualUser       = game:GetService("VirtualUser")
local LocalPlayer       = Players.LocalPlayer
local CommF = ReplicatedStorage:WaitForChild("Remotes", 9e9):WaitForChild("CommF_", 9e9)
local function invoke(...) return CommF:InvokeServer(...) end
local function hasParts(m) return m and m:FindFirstChild("HumanoidRootPart") and m:FindFirstChild("Humanoid") end

-- ===== STATE =====
local State = {
	AutoRaid=false, AutoBuyChip=false, AutoStartRaid=false, AutoAwakening=false,
	AutoUnstore=false, AutoHaki=true, DestroyLava=false,
	SelectChip="Flame", SelectWeapon="Auto: Melee",
	RaidMobRadius=350, FollowHeight=45, IslandHeight=120,
	SafeGroundGap=15, MaxFollowDist=120, AttackRange=80,
	TweenSpeed=350, IslandIndex=1, KillAura=false,
}
local Window
local toggleAutoBuy, toggleAutoStart, toggleAutoRaid

-- ===== CACHE =====
local Cache = {
	islands   = {},        -- [1..5] = BasePart
	islandsRefreshed = 0,
	summon    = nil,
	npc       = nil,
	npcName   = nil,
	enemies   = nil,       -- Workspace.Enemies ref
}

local function refreshIslands()
	local now = os.clock()
	if now - Cache.islandsRefreshed < 5 then return end
	Cache.islandsRefreshed = now
	local wo = Workspace:FindFirstChild("_WorldOrigin")
	local locs = wo and wo:FindFirstChild("Locations")
	if locs then
		for i = 1, 5 do
			Cache.islands[i] = locs:FindFirstChild("Island "..i)
		end
	end
	if not Cache.enemies then
		Cache.enemies = Workspace:FindFirstChild("Enemies")
	end
end

-- ===== 1 HEARTBEAT DUY NHẤT =====
local Follow = { enemy = nil, lastSafe = nil, active = false }
local Tween = {
	target=nil, root=nil, alive=false, lastStep=0, lastCframe=nil,
	Pause=function(self) self.alive=false end,
	Cancel=function(self) self.alive=false end,
}

local function setPlatform(v)
	local c = LocalPlayer.Character
	if not c then return end
	local h = c:FindFirstChildOfClass("Humanoid")
	if h and h.PlatformStand ~= v then h.PlatformStand = v end
end

local function zeroVel(hrp)
	hrp.Velocity = Vector3.zero
	hrp.AssemblyLinearVelocity = Vector3.zero
end

RunService.Heartbeat:Connect(function(dt)
	-- 1) FOLLOW QUÁI
	if Follow.enemy and hasParts(Follow.enemy) then
		local char = LocalPlayer.Character
		if char then
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if hrp then
				local ehrp = Follow.enemy.HumanoidRootPart
				local ep = ehrp.Position
				if Follow.lastSafe and (ep - Follow.lastSafe.Position).Magnitude > State.MaxFollowDist then
					Follow.enemy = nil; Follow.active = false
				else
					local safeY = math.max(ep.Y + State.FollowHeight, ep.Y + State.SafeGroundGap)
					local cf = CFrame.new(ep.X, safeY, ep.Z)
					hrp.CFrame = cf
					zeroVel(hrp)
					local h = char:FindFirstChildOfClass("Humanoid")
					if h and not h.PlatformStand then h.PlatformStand = true end
					Follow.lastSafe = cf
				end
			end
		end
	elseif Follow.active then
		Follow.enemy = nil; Follow.active = false
		setPlatform(false)
	end

	-- 2) TWEEN (PlayMove nội bộ)
	if Tween.alive and Tween.root and Tween.target then
		local hrp = Tween.root
		if not hrp.Parent or hrp.Anchored then
			Tween.alive = false
		else
			Tween.lastStep = os.clock()
			zeroVel(hrp)
			local dist = (Tween.target.Position - hrp.Position).Magnitude
			local step = State.TweenSpeed * dt
			if dist <= step then
				hrp.CFrame = Tween.target
				Tween.alive = false
			else
				hrp.CFrame = hrp.CFrame:Lerp(Tween.target, step / dist)
			end
		end
	end
end)

local function PlayMove(cf)
	local char = LocalPlayer.Character
	if not char then return end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	setPlatform(true)
	if Tween.alive then
		if Tween.root ~= hrp then Tween.alive = false
		elseif os.clock() - Tween.lastStep < 0.5 then Tween.target = cf; return end
		else Tween.alive = false end
	end
	Tween.target = cf; Tween.root = hrp; Tween.alive = true; Tween.lastStep = os.clock()
end

-- ===== FOLLOW =====
local function setFollowEnemy(enemy)
	Follow.enemy = enemy
	Follow.active = true
	if enemy and hasParts(enemy) then
		local char = LocalPlayer.Character
		if char then
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if hrp then
				local ep = enemy.HumanoidRootPart.Position
				local cf = CFrame.new(ep.X, math.max(ep.Y + State.FollowHeight, ep.Y + State.SafeGroundGap), ep.Z)
				hrp.CFrame = cf
				zeroVel(hrp)
				Follow.lastSafe = cf
			end
		end
		setPlatform(true)
	end
end
local function stopFollow()
	Follow.enemy = nil; Follow.active = false; Follow.lastSafe = nil
	setPlatform(false)
end

-- ===== WEAPON LIST =====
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

-- ===== HELPERS =====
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

local function checkMobInRaid(radius)
	local char = LocalPlayer.Character
	if not char then return nil end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return nil end
	refreshIslands()
	local enemies = Cache.enemies or Workspace:FindFirstChild("Enemies")
	if not enemies then return nil end
	radius = radius or State.RaidMobRadius
	local best, bestD = nil, radius
	local hp = hrp.Position
	for _, e in ipairs(enemies:GetChildren()) do
		if hasParts(e) and e.Humanoid.Health > 0 then
			local ep = e.HumanoidRootPart.Position
			local d = (ep.X-hp.X)^2 + (ep.Y-hp.Y)^2 + (ep.Z-hp.Z)^2
			if d <= bestD*bestD then bestD = math.sqrt(d); best = e end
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

-- ===== DETECT ISLAND (cache) =====
local function detectIsland()
	refreshIslands()
	local char = LocalPlayer.Character
	if not char then return State.IslandIndex end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return State.IslandIndex end
	local hp = hrp.Position
	for i = 5, 1, -1 do
		local isl = Cache.islands[i]
		if isl and isl:IsA("BasePart") then
			local d = (isl.Position - hp).Magnitude
			if d <= 300 then State.IslandIndex = i; return i end
		end
	end
	return State.IslandIndex
end

-- ===== KILL AURA =====
local function killAuraTick()
	if not State.KillAura then return end
	local char = LocalPlayer.Character
	if not char then return end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local enemies = Cache.enemies or Workspace:FindFirstChild("Enemies")
	if not enemies then return end
	local hp = hrp.Position
	for _, e in ipairs(enemies:GetChildren()) do
		if hasParts(e) and e.Humanoid.Health > 0 then
			local ehrp = e.HumanoidRootPart
			if (ehrp.Position - hp).Magnitude <= 300 then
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

-- ===== DESTROY LAVA (tối ưu) =====
local function destroyLavaPass()
	local toDestroy = {}
	local function scan(parent, depth)
		if depth > 3 or not parent then return end
		for _, ch in ipairs(parent:GetChildren()) do
			if ch.Name == "Lava" and ch:IsA("BasePart") then
				toDestroy[#toDestroy+1] = ch
			elseif ch:IsA("Folder") or ch:IsA("Model") then
				scan(ch, depth+1)
			end
		end
	end
	scan(Workspace, 0)
	for i = 1, #toDestroy do pcall(function() toDestroy[i]:Destroy() end) end
end

-- ===== SUMMON / NPC (cache) =====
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
	-- tìm theo tên (chỉ quét Map nếu có)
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

-- ===== BUY / START =====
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
		if cf then PlayMove(cf * CFrame.new(0,3,3)); task.wait(0.3) end
	end
	return tryBuyChipRemotes(State.SelectChip)
end

local function startRaidFlow()
	local s = findRaidSummon()
	if not s then return false end
	local bp = getSummonButtonPart(s)
	local cf = getCFrameOf(bp or s)
	if cf then PlayMove(cf * CFrame.new(0,3,0)); task.wait(0.3) end
	local cd = getSummonClickDetector(s)
	if cd then fireclickdetector(cd); task.wait(1); return isRaidRunning() end
	return false
end

-- ===== AUTO UNSTORE =====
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

-- ===== CLEANUP =====
local function cleanup()
	pcall(function()
		Follow.enemy = nil; Follow.active = false; Follow.lastSafe = nil
		Tween.alive = false
		setPlatform(false)
		local c = LocalPlayer.Character
		if c then
			local hrp = c:FindFirstChild("HumanoidRootPart")
			if hrp then zeroVel(hrp) end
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

-- KillAura + Destroy Lava: 1 loop, 0.3s
task.spawn(function()
	while task.wait(0.3) do
		pcall(function()
			if State.KillAura then killAuraTick() end
		end)
	end
end)

task.spawn(function()
	while task.wait(3) do
		if State.DestroyLava then pcall(destroyLavaPass) end
	end
end)

-- AUTO RAID LOOP
task.spawn(function()
	while task.wait(0.15) do
		pcall(function()
			if not State.AutoRaid then
				State.KillAura = false
				stopFollow()
				if Window then Window:SetStatus("Idle", false) end
				return
			end
			if not isRaidRunning() then
				State.KillAura = false
				stopFollow()
				if Window then Window:SetStatus("Auto Raid", true) end
				return
			end

			if Window then Window:SetStatus("Raiding", true) end
			local island = detectIsland()
			State.KillAura = (island == 5)

			local mob = checkMobInRaid(State.RaidMobRadius)
			if mob then
				if island == 5 then
					setFollowEnemy(mob)
					return -- killauraTick lo phần damage
				end
				getgenv().equipWeapon(State.SelectWeapon)
				getgenv().autoHaki()
				setFollowEnemy(mob)
				getgenv().doM1(State.AttackRange)
			else
				-- không có mob -> bay sang đảo (ưu tiên đảo 5 -> 1)
				refreshIslands()
				for i = 5, 1, -1 do
					local isl = Cache.islands[i]
					if isl and isl:IsA("BasePart") then
						PlayMove(isl.CFrame * CFrame.new(0, State.IslandHeight, 100))
						break
					end
				end
			end
		end)
	end
end)

-- ===== ANTI AFK =====
LocalPlayer.Idled:Connect(function()
	VirtualUser:Button2Down(Vector2.new(0,0), workspace.CurrentCamera.CFrame)
	task.wait(300)
	VirtualUser:Button2Up(Vector2.new(0,0), workspace.CurrentCamera.CFrame)
end)

LocalPlayer.CharacterAdded:Connect(function()
	task.wait(1); cleanup()
end)

-- ===== UI =====
Window = UI:CreateWindow({ Title = "Haikyuu Raid", Width = 540, Height = 450 })
Window:SetStatus("Idle", false)
Window.ScreenGui.Destroying:Connect(cleanup)

local RaidTab = Window:CreateTab("Raid")
local ConfigTab = Window:CreateTab("Settings")

local raidSec = RaidTab:CreateSection("Auto Raid")
raidSec:CreateDropdown({ Name="Chip", Options={"Flame","Ice","Quake","Light","Dark","Magma","Bird"}, Default=State.SelectChip, Callback=function(v) State.SelectChip=v end })
toggleAutoBuy = raidSec:CreateToggle({ Name="Auto Buy Chip", Default=false, Callback=function(v) State.AutoBuyChip=v end })
toggleAutoStart = raidSec:CreateToggle({ Name="Auto Start Raid", Default=false, Callback=function(v) State.AutoStartRaid=v end })
toggleAutoRaid = raidSec:CreateToggle({ Name="Auto Raid (Island 1 -> 5)", Default=false, Callback=function(v)
	State.AutoRaid=v
	if not v then cleanup() end
end })
raidSec:CreateToggle({ Name="Auto Awakening Fruit", Default=false, Callback=function(v) State.AutoAwakening=v end })
raidSec:CreateToggle({ Name="Auto Unstore Fruit <= 1M", Default=false, Callback=function(v) State.AutoUnstore=v end })
raidSec:CreateToggle({ Name="Destroy Lava", Default=false, Callback=function(v) State.DestroyLava=v end })

local combatSec = RaidTab:CreateSection("Weapon & Combat")
local weaponDropdown = combatSec:CreateDropdown({
	Name="Weapon", Options={"Auto: Melee","Auto: Sword","Auto: Gun","Auto: Blox Fruit"},
	Default=State.SelectWeapon, Callback=function(v) State.SelectWeapon=v end,
	OnOpen=function() return getBackpackTools(), State.SelectWeapon end,
})
combatSec:CreateButton({ Name="Refresh Backpack Weapons", Callback=function() weaponDropdown:Refresh(getBackpackTools(), State.SelectWeapon) end })
combatSec:CreateToggle({ Name="Auto Haki (Buso)", Default=true, Callback=function(v)
	State.AutoHaki=v
	if getgenv().setAutoHaki then getgenv().setAutoHaki(v) end
end })

local manualSec = RaidTab:CreateSection("Manual & Debug")
manualSec:CreateButton({ Name="Force Start Raid", Callback=function()
	local s = findRaidSummon(); if not s then return end
	local bp = getSummonButtonPart(s)
	local cf = getCFrameOf(bp or s)
	if cf then PlayMove(cf * CFrame.new(0,3,0)); task.wait(0.3) end
	local cd = getSummonClickDetector(s)
	if cd then fireclickdetector(cd) end
end })
manualSec:CreateButton({ Name="Test Find NPC", Callback=function()
	local npc = findRaidNpc()
	print("[Raid] NPC:", npc and npc:GetFullName() or "nil")
	if npc then local cf = getCFrameOf(npc); print("[Raid] pos:", cf and tostring(cf.Position) or "nil") end
end })
for i = 1, 5 do
	manualSec:CreateButton({ Name="Teleport Island "..i, Callback=function()
		refreshIslands()
		local isl = Cache.islands[i]
		if isl then PlayMove(isl.CFrame * CFrame.new(0, State.IslandHeight, 100)) end
	end })
end

local cfgSec = ConfigTab:CreateSection("Tween & Safety")
cfgSec:CreateButton({ Name="Force Stop (Reset Character)", Callback=function()
	if toggleAutoBuy then toggleAutoBuy:Set(false) end
	if toggleAutoStart then toggleAutoStart:Set(false) end
	if toggleAutoRaid then toggleAutoRaid:Set(false) end
	cleanup()
	print("[Raid] Forced stop.")
end })
cfgSec:CreateLabel({ Text = "v13: 1 Heartbeat duy nhất. KillAura check ngay trong vòng, tự bật khi sang Island 5. Destroy Lava dùng scan nông + poll 3s. doM1 gọi trực tiếp không lồng task.wait. Cache island/summon/npc." })

print("[Haikyuu-raid] v13 loaded | PlaceId: "..tostring(game.PlaceId))
