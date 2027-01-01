--[[
========================================================
    Haikyuu-raid.lua — Raid ONLY (v11)
    - Tween: PlayMove nội bộ (Heartbeat + Lerp + PlatformStand + Velocity=0)
    - Bám quái: KHÔNG dính cứng; clamp Y theo ngưỡng an toàn; ngắt nếu quái văng xa
    - KillAura: chỉ bật ở Island 5 (đảo boss); 4 đảo trước đánh chay doM1
    - Destroy Lava: toggle destroy mọi object tên Lava mỗi 1s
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
	DestroyLava    = false,
	SelectChip     = "Flame",
	SelectWeapon   = "Auto: Melee",
	RaidMobRadius  = 350,
	FollowHeight   = 45,
	IslandHeight   = 120,
	SafeGroundGap  = 15,     -- Y tối thiểu so với HRP quái (tránh kéo xuống nước/lava)
	MaxFollowDist  = 120,    -- quá xa thì ngắt bám
	AttackRange    = 80,
	TweenSpeed     = 350,
	IslandIndex    = 1,      -- 1..5 (đảo hiện tại)
	KillAura       = false,  -- tự bật ở Island 5
}

local Window
local toggleAutoBuy, toggleAutoStart, toggleAutoRaid

-- ===== TWEEN ENGINE NỘI BỘ =====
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

-- ===== FOLLOW ENEMY (không dính cứng, clamp Y) =====
local FollowingEnemy = nil
local LastSafeCF = nil
local FollowHeight = State.FollowHeight

local function computeFollowCF(enemy, charHRP)
	local ehrp = enemy.HumanoidRootPart
	local desiredY = ehrp.Position.Y + FollowHeight
	-- Không cho Y tụt xuống dưới ngưỡng an toàn so với mặt đất/HRP quái
	local safeY = math.max(desiredY, ehrp.Position.Y + State.SafeGroundGap)
	-- Nếu quái đang rơi xuống (Y giảm nhanh) hoặc đang ở dưới sàn -> giữ vị trí an toàn cũ
	if LastSafeCF and (ehrp.Position - LastSafeCF.Position).Magnitude > State.MaxFollowDist then
		return nil
	end
	return CFrame.new(ehrp.Position.X, safeY, ehrp.Position.Z)
end

local function setFollowEnemy(enemy)
	FollowingEnemy = enemy
	if enemy and hasParts(enemy) then
		setPlatform(true)
		local char = LocalPlayer.Character
		if char then
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if hrp then
				local cf = computeFollowCF(enemy, hrp)
				if cf then
					hrp.CFrame = cf
					zeroVelocity(hrp)
					LastSafeCF = cf
				end
			end
		end
	end
end

local function stopFollow()
	FollowingEnemy = nil
	setPlatform(false)
	LastSafeCF = nil
end

-- Heartbeat giữ nhân vật trên đầu quái (có clamp Y, tự ngắt nếu quái văng xa)
RunService.Heartbeat:Connect(function()
	if not FollowingEnemy or not hasParts(FollowingEnemy) then return end
	local char = LocalPlayer.Character
	if not char then return end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local ehrp = FollowingEnemy.HumanoidRootPart

	-- Nếu quái văng quá xa so với vị trí an toàn cũ -> ngắt bám
	if LastSafeCF and (ehrp.Position - LastSafeCF.Position).Magnitude > State.MaxFollowDist then
		stopFollow()
		return
	end

	local cf = computeFollowCF(FollowingEnemy, hrp)
	if not cf then stopFollow(); return end

	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum and not hum.PlatformStand then hum.PlatformStand = true end
	hrp.CFrame = cf
	zeroVelocity(hrp)
	LastSafeCF = cf
end)

-- ===== WEAPON LIST =====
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

-- ===== DETECT CURRENT ISLAND =====
local function detectIsland()
	local locs = Workspace:FindFirstChild("_WorldOrigin")
		and Workspace._WorldOrigin:FindFirstChild("Locations")
	local char = LocalPlayer.Character
	if not locs or not char then return State.IslandIndex end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return State.IslandIndex end
	for i = 5, 1, -1 do
		local isl = locs:FindFirstChild("Island " .. i)
		if isl and isl:IsA("BasePart") then
			if (isl.Position - hrp.Position).Magnitude <= 300 then
				State.IslandIndex = i
				return i
			end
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
	for _, e in pairs(Workspace.Enemies:GetChildren()) do
		if hasParts(e) and e.Humanoid.Health > 0 then
			local dist = (e.HumanoidRootPart.Position - hrp.Position).Magnitude
			if dist <= 300 then
				pcall(function()
					e.Humanoid.Health = 0
					e.Humanoid:ChangeState(14)
					e.HumanoidRootPart.CanCollide = false
					e.Humanoid.JumpPower = 0
					e.Humanoid.WalkSpeed = 0
					e.HumanoidRootPart.Size = Vector3.new(50, 50, 50)
				end)
			end
		end
	end
end

-- ===== DESTROY LAVA =====
local function destroyLavaTick()
	if not State.DestroyLava then return end
	for _, descendant in pairs(Workspace:GetDescendants()) do
		if descendant.Name == "Lava" and descendant:IsA("BasePart") then
			pcall(function() descendant:Destroy() end)
		end
	end
	for _, descendant in pairs(ReplicatedStorage:GetDescendants()) do
		if descendant.Name == "Lava" then
			pcall(function() descendant:Destroy() end)
		end
	end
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

-- ===== BUY / START =====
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
		if cf then PlayMove(cf * CFrame.new(0, 3, 3)); task.wait(0.3) end
	end
	return tryBuyChipRemotes(State.SelectChip)
end

local function startRaidFlow()
	local summon = findRaidSummon()
	if not summon then return false end
	local bp = getSummonButtonPart(summon)
	local cf = getCFrameOf(bp or summon)
	if cf then PlayMove(cf * CFrame.new(0, 3, 0)); task.wait(0.3) end
	local cd = getSummonClickDetector(summon)
	if cd then
		fireclickdetector(cd)
		task.wait(1)
		return isRaidRunning()
	end
	return false
end

-- ===== AUTO UNSTORE =====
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

-- Kill aura tick
task.spawn(function()
	while task.wait(0.2) do
		pcall(killAuraTick)
	end
end)

-- Destroy lava tick
task.spawn(function()
	while task.wait(1) do
		pcall(destroyLavaTick)
	end
end)

-- Auto raid loop
task.spawn(function()
	while task.wait() do
		pcall(function()
			if State.AutoRaid then
				if isRaidRunning() then
					if Window then Window:SetStatus("Raiding", true) end
					local island = detectIsland()
					-- Kill Aura chỉ bật ở Island 5
					State.KillAura = (island == 5)

					local mob = checkMobInRaid(State.RaidMobRadius)
					if mob then
						if island ~= 5 then
							getgenv().equipWeapon(State.SelectWeapon)
							getgenv().autoHaki()
							setFollowEnemy(mob)
							while State.AutoRaid and isRaidRunning() and hasParts(mob) and mob.Humanoid.Health > 0 do
								task.wait(0.10)
								if not hasParts(mob) then break end
								local char = LocalPlayer.Character
								if char then
									local hrp = char:FindFirstChild("HumanoidRootPart")
									if hrp then
										local cf = computeFollowCF(mob, hrp)
										if cf then
											hrp.CFrame = cf
											zeroVelocity(hrp)
											LastSafeCF = cf
										end
									end
								end
								getgenv().doM1(State.AttackRange)
							end
							stopFollow()
						else
							-- Island 5: Kill Aura đã tự xử lý, chỉ cần bám quái (nếu có) hoặc đứng yên
							setFollowEnemy(mob)
							task.wait(1)
							stopFollow()
						end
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
				State.KillAura = false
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

LocalPlayer.CharacterAdded:Connect(function()
	task.wait(1)
	cleanup()
end)

-- ===== BUILD UI =====
Window = UI:CreateWindow({ Title = "Haikyuu Raid", Width = 540, Height = 450 })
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
raidSec:CreateToggle({
	Name = "Destroy Lava (miễn nhiễm)",
	Default = false,
	Callback = function(v) State.DestroyLava = v end,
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
	Text = "Bám quái có clamp Y (không bị kéo xuống nước/lava), tự ngắt nếu quái văng >120 studs. Kill Aura chỉ bật ở Island 5. Destroy Lava xoá mọi object 'Lava' mỗi 1s. 4 đảo đầu đánh chay doM1.",
})

print("[Haikyuu-raid] v11 loaded | PlaceId: " .. tostring(game.PlaceId))
