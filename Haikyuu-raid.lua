--[[
========================================================
    Haikyuu-raid.lua — Raid ONLY (v6)
    - Load UI trực tiếp từ raw GitHub
    - Sea detection theo Map (không phụ thuộc PlaceId)
    - Auto Buy Chip: tìm NPC thật (theo tên + quanh RaidSummon2), không bay ra chỗ start
    - Combat: bay +20 studs trên đầu quái, damage "bluetooth" bằng:
        * Hook __namecall FireServer -> thay toạ độ skill về hitbox quái
        * Boost HitboxMagnitude WeaponData = 200
        * tool:Activate() từ trên cao (không hạ HRP, không giật lên xuống)
        * Gun: aim camera + reset cooldown + bắn chuột
========================================================
]]

-- ===== LOAD UI =====
local UI_URL = "https://raw.githubusercontent.com/kietynho/Haikyuu-fixlag/refs/heads/main/Raid-UI.lua"

local UI = getgenv().HaikyuuRaidUI
if not UI then
	local ok, res = pcall(function()
		return loadstring(game:HttpGet(UI_URL))()
	end)
	if ok and res then
		UI = res
	else
		warn("[Haikyuu-raid] Không load được UI từ URL: " .. tostring(res))
		return
	end
end

if _G.HaikyuuRaidCleanup then pcall(_G.HaikyuuRaidCleanup) end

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
	FollowHeight   = 20,
	MoveMode       = "none", -- none | tween | follow
	Tweening       = false,
	Attacking      = false,
	FollowEnemy    = nil,
	HitboxPosition = nil,    -- Vector3 hitbox quái cho namecall hook
}

local Window
local toggleAutoBuy, toggleAutoStart, toggleAutoRaid

-- ===== SEA DETECTION =====
local function detectSea()
	local map = Workspace:FindFirstChild("Map")
	if not map then return 1 end
	if map:FindFirstChild("Boat Castle") or map:FindFirstChild("Haunted Castle") or map:FindFirstChild("Sea 3") then
		return 3
	end
	if map:FindFirstChild("CircleIsland") or map:FindFirstChild("Kingdom of Rose") then
		return 2
	end
	return 1
end

local SafePositions = {}
do
	local sea = detectSea()
	if sea == 1 then
		SafePositions = {
			Vector3.new(-4652, 873, -1754),
			Vector3.new(-7895, 5547, -380),
			Vector3.new(61164, 5, 1820),
			Vector3.new(3865, 5, -1926),
		}
	elseif sea == 2 then
		SafePositions = {
			Vector3.new(-317, 331, 597),
			Vector3.new(2283, 15, 867),
			Vector3.new(923, 125, 32853),
			Vector3.new(-6509, 83, -133),
		}
	elseif sea == 3 then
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

-- ===== PARTS =====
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

local attackHitbox = Workspace:FindFirstChild("HaikyuuHitbox")
if attackHitbox then attackHitbox:Destroy() end
attackHitbox = Instance.new("Part")
attackHitbox.Name = "HaikyuuHitbox"
attackHitbox.Size = Vector3.new(1, 1, 1)
attackHitbox.Anchored = true
attackHitbox.CanCollide = false
attackHitbox.CanTouch = false
attackHitbox.Transparency = 1
attackHitbox.Parent = Workspace

local adzTween = nil

-- ===== HELPERS =====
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

local function setMoveMode(mode)
	State.MoveMode = mode
end

local function stopFollow()
	State.FollowEnemy = nil
	State.Attacking = false
	State.HitboxPosition = nil
	if State.MoveMode == "follow" then setMoveMode("none") end
end

-- ===== CLEANUP =====
local function cleanupCharacterState()
	pcall(function()
		State.MoveMode = "none"
		State.Tweening = false
		State.Attacking = false
		State.FollowEnemy = nil
		State.HitboxPosition = nil
		if adzTween then
			pcall(function() adzTween:Cancel() end)
			adzTween = nil
		end
		local char = LocalPlayer.Character
		if char then
			local hum = char:FindFirstChildOfClass("Humanoid")
			if hum then pcall(function() hum.PlatformStand = false end) end
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if hrp then
				pcall(function()
					hrp.Velocity = Vector3.zero
					hrp.AssemblyLinearVelocity = Vector3.zero
				end)
			end
		end
	end)
end
_G.HaikyuuRaidCleanup = cleanupCharacterState

-- ===== NAMECALL HOOK (BLUETOOTH DAMAGE) =====
pcall(function()
	local mt = getrawmetatable(game)
	local oldNamecall = mt.__namecall
	setreadonly(mt, false)
	mt.__namecall = newcclosure(function(self, ...)
		local method = getnamecallmethod()
		if State.Attacking and State.HitboxPosition and method == "FireServer"
			and typeof(self) == "Instance" and self.ClassName == "RemoteEvent" then
			local args = { ... }
			for i = 1, #args do
				local t = typeof(args[i])
				if t == "Vector3" then
					args[i] = State.HitboxPosition
					break
				elseif t == "CFrame" then
					args[i] = CFrame.new(State.HitboxPosition)
					break
				end
			end
			return oldNamecall(self, unpack(args))
		end
		return oldNamecall(self, ...)
	end)
	setreadonly(mt, true)
end)

-- ===== HEARTBEAT / STEPPED: LOCK HRP TO ADZ (NO PLATFORMSTAND) =====
local function lockHRPToAdz()
	if State.MoveMode == "none" then return end
	local char = LocalPlayer.Character
	if not char then return end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	hrp.CFrame = adzPart.CFrame
	hrp.Velocity = Vector3.zero
	hrp.AssemblyLinearVelocity = Vector3.zero
end

RunService.Stepped:Connect(lockHRPToAdz)

RunService.Heartbeat:Connect(function(dt)
	if not adzPart or not adzPart.Parent then return end
	local char, hrp = getCharHRP()
	if not char or not hrp then return end

	if State.MoveMode ~= "none" and not State.Tweening then
		if State.FollowEnemy and hasParts(State.FollowEnemy) and State.FollowEnemy.Humanoid.Health > 0 then
			local target = State.FollowEnemy.HumanoidRootPart.CFrame * CFrame.new(0, State.FollowHeight, 0)
			adzPart.CFrame = adzPart.CFrame:Lerp(target, math.clamp(dt * 12, 0, 1))
		end
	end

	if State.MoveMode ~= "none" then
		hrp.CFrame = adzPart.CFrame
		hrp.Velocity = Vector3.zero
		hrp.AssemblyLinearVelocity = Vector3.zero
	end
end)

-- ===== TWEEN =====
local function isPurposeOff(purpose)
	if purpose == "buyChip"   then return not State.AutoBuyChip end
	if purpose == "startRaid" then return not State.AutoStartRaid end
	if purpose == "autoRaid"  then return not State.AutoRaid end
	return false
end

local function tweenTo(cframe, speed, purpose)
	local char, hrp = getCharHRP()
	if not hrp then return end
	speed = speed or 250

	local dist = (hrp.Position - cframe.Position).Magnitude
	if dist < 1 then
		hrp.CFrame = cframe
		adzPart.CFrame = cframe
		return
	end

	local safe = getTPPos(cframe.Position)
	if dist > 1500 and (cframe.Position - safe).Magnitude + 300 < dist then
		tweenTo(CFrame.new(safe), speed, purpose)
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
	while not done and tick() - t0 < dur + 3 do
		if purpose and isPurposeOff(purpose) then
			if adzTween then pcall(function() adzTween:Cancel() end) end
			if conn then pcall(function() conn:Disconnect() end) end
			State.Tweening = false
			setMoveMode("none")
			return
		end
		task.wait()
	end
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
	setMoveMode("follow")
	adzPart.CFrame = hrp.CFrame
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
	local bp = LocalPlayer:FindFirstChild("Backpack")
	local containers = { bp, char }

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
					local tip = (c.ToolTip ~= "") and (" [" .. c.ToolTip .. "]") or ""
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

-- ===== BOOST HITBOX & GUN COOLDOWN =====
local function boostWeaponHitbox(tool)
	pcall(function()
		local modules = ReplicatedStorage:FindFirstChild("Modules")
		local wd = modules and modules:FindFirstChild("WeaponData")
		if not wd then return end
		local req = require(wd)
		local keys = {
			tool.Name,
			tool.ToolTip,
			string.lower(tool.Name),
			"electricclaw", "godhuman", "sanguine", "sharkman", "dragon_talisman",
		}
		for _, k in ipairs(keys) do
			local data = req[k]
			if type(data) == "table" then
				data.HitboxMagnitude = 200
				data.HitboxSize = 200
				data.Range = 200
				data.MaxDistance = 200
				data.AttackRange = 200
			end
		end
	end)
end

local function resetGunCooldown(tool)
	pcall(function()
		local modules = ReplicatedStorage:FindFirstChild("Modules")
		local wd = modules and modules:FindFirstChild("WeaponData")
		if not wd then return end
		local req = require(wd)
		local data = req[tool.Name] or req[tool.ToolTip] or req[string.lower(tool.Name)]
		if type(data) == "table" then
			for _, k in ipairs({ "Cooldown", "Reload", "ReloadTime", "FireRate", "Delay", "AttackDelay", "RPM", "Speed" }) do
				if data[k] then pcall(function() data[k] = 0 end) end
			end
		end
	end)
end

local function fireGunAt(enemy, tool)
	if not hasParts(enemy) then return end
	local cam = workspace.CurrentCamera
	if not cam then return end
	local targetPos = enemy.HumanoidRootPart.Position + Vector3.new(0, 1, 0)
	local camPos = cam.CFrame.Position
	local dir = (targetPos - camPos).Unit
	cam.CFrame = CFrame.new(camPos, camPos + dir)

	resetGunCooldown(tool)
	pcall(function()
		for _, conn in pairs(getconnections(tool.Activated)) do
			if conn.Function then pcall(conn.Function) end
		end
	end)
	pcall(function() tool:Activate() end)
	local screenPos, onScreen = cam:WorldToScreenPoint(targetPos)
	if onScreen then
		pcall(function()
			VirtualInputManager:SendMouseButtonEvent(math.floor(screenPos.X), math.floor(screenPos.Y), 0, true, game, 0)
			VirtualInputManager:SendMouseButtonEvent(math.floor(screenPos.X), math.floor(screenPos.Y), 0, false, game, 0)
		end)
	end
end

-- ===== ATTACK FROM ABOVE (BLUETOOTH, NO JERK) =====
local function attackMobFromAbove(enemy)
	if not hasParts(enemy) or enemy.Humanoid.Health <= 0 then return end
	local char, hrp = getCharHRP()
	if not hrp then return end

	if State.MoveMode == "none" then setMoveMode("follow") end
	State.FollowEnemy = enemy

	equipWeapon(State.SelectWeapon)
	autoHaki()

	local tool = char:FindFirstChildOfClass("Tool")
	if not tool then return end

	boostWeaponHitbox(tool)

	-- Part hitbox đặt sát quái (không di chuyển nhân vật xuống)
	attackHitbox.CFrame = enemy.HumanoidRootPart.CFrame * CFrame.new(0, 0, 2)
	State.HitboxPosition = attackHitbox.Position

	State.Attacking = true

	if tool.ToolTip == "Gun" then
		fireGunAt(enemy, tool)
		return
	end

	-- Đánh từ trên cao: chỉ gọi Activate(), HRP vẫn ghim ở adz (+20Y)
	pcall(function() tool:Activate() end)
	pcall(function()
		VirtualUser:ClickButton1(Vector2.new(0, 0))
	end)
end

-- ===== RAID HELPERS =====
local function checkMobInRaid(radius)
	local _, hrp = getCharHRP()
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

-- ===== CHIP LIST =====
local raidList = {}
do
	local ok, mod = pcall(function() return require(ReplicatedStorage.Raids) end)
	if ok and mod then
		for _, r in pairs(mod.raids or {}) do
			if type(r) == "string" then table.insert(raidList, r) end
		end
		for _, r in pairs(mod.advancedRaids or {}) do
			if type(r) == "string" then table.insert(raidList, r) end
		end
	end
	if #raidList == 0 then
		raidList = { "Flame", "Ice", "Quake", "Light", "Dark", "Magma", "Bird" }
	end
	State.SelectChip = raidList[1]
end

-- ===== CFrame helper (hỗ trợ Model/BasePart/Folder) =====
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

-- ===== FIND RAID SUMMON =====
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

-- ===== FIND RAID NPC (ROBUST) =====
local function findRaidNpc()
	local summon = findRaidSummon()
	local summonCF = getCFrameOf(summon)
	local summonPos = summonCF and summonCF.Position or nil

	local candidates = {}
	local seen = {}

	local function addCandidate(obj)
		if obj and not seen[obj] and (obj:IsA("Model") or obj:IsA("BasePart") or obj:IsA("Folder")) then
			local cf = getCFrameOf(obj)
			if cf and cf.Position.Magnitude > 5 then
				seen[obj] = true
				table.insert(candidates, obj)
			end
		end
	end

	-- 1) Quét toàn bộ Workspace theo tên (không phân biệt hoa/thường)
	for _, d in ipairs(Workspace:GetDescendants()) do
		if d:IsA("Model") or d:IsA("BasePart") or d:IsA("Folder") then
			local lower = d.Name:lower()
			if lower:find("chip")
				or (lower:find("raid") and (lower:find("npc") or lower:find("dealer") or lower:find("master") or lower:find("merchant") or lower:find("shop") or lower:find("guy")))
				or lower == "raidsnpc" or lower == "raidnpc" then
				-- tránh nhầm với nút RaidSummon
				if lower ~= "raidsummon" and lower ~= "raidsummon2" and lower ~= "button" then
					addCandidate(d)
				end
			end
		end
	end

	-- 2) Quét quanh RaidSummon2: Model có Humanoid / ClickDetector / ProximityPrompt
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

	-- Chọn candidate gần summon nhất (hoặc có tên chip/raid ưu tiên)
	local best, bestScore = nil, -math.huge
	for _, cand in ipairs(candidates) do
		local cf = getCFrameOf(cand)
		local lower = cand.Name:lower()
		local score = 0
		if lower:find("chip") or lower:find("raid") then score += 1000 end
		if summonPos and cf then
			score -= (cf.Position - summonPos).Magnitude * 0.1
		end
		if score > bestScore then
			bestScore = score
			best = cand
		end
	end
	return best or candidates[1]
end

-- ===== BUY CHIP =====
local function tryBuyChipRemotes(chipName)
	-- Thử pattern gốc của Blox Fruits trước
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
	local chipName = State.SelectChip

	local npc = findRaidNpc()
	print("[Haikyuu-raid] buyChipFlow NPC:", npc and npc:GetFullName() or "nil")

	if npc then
		local cf = getCFrameOf(npc)
		if cf then
			print("[Haikyuu-raid] Flying to NPC at", tostring(cf.Position))
			tweenTo(cf * CFrame.new(0, 3, 3), 250, "buyChip")
			task.wait(0.3)
		end
	end

	-- Gọi remote (dù không tìm thấy NPC cũng KHÔNG bay ra chỗ start)
	return tryBuyChipRemotes(chipName)
end

-- ===== START RAID =====
local function startRaidFlow()
	local summon = findRaidSummon()
	if not summon then return false end
	local buttonPart = getSummonButtonPart(summon)
	local cf = getCFrameOf(buttonPart or summon)
	if cf then
		tweenTo(cf * CFrame.new(0, 3, 0), 250, "startRaid")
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
						followEnemy(mob)
						while State.AutoRaid and isRaidRunning() and hasParts(mob) and mob.Humanoid.Health > 0 do
							task.wait(0.12)
							attackMobFromAbove(mob)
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
									tweenTo(isl.CFrame * CFrame.new(0, 70, 100), 250, "autoRaid")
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

-- ===== AUTO UNSTORE <= 1M =====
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

-- ===== CHARACTER RESET =====
LocalPlayer.CharacterAdded:Connect(function()
	task.wait(1)
	cleanupCharacterState()
end)

-- ===== BUILD UI =====
Window = UI:CreateWindow({ Title = "Haikyuu Raid", Width = 540, Height = 400 })
Window:SetStatus("Idle", false)

Window.ScreenGui.Destroying:Connect(function()
	cleanupCharacterState()
end)

local RaidTab   = Window:CreateTab("Raid")
local ConfigTab = Window:CreateTab("Settings")

local raidSec = RaidTab:CreateSection("Auto Raid")

raidSec:CreateDropdown({
	Name = "Chip",
	Options = raidList,
	Default = State.SelectChip,
	Callback = function(v) State.SelectChip = v end,
})

toggleAutoBuy = raidSec:CreateToggle({
	Name = "Auto Buy Chip",
	Default = false,
	Callback = function(v)
		State.AutoBuyChip = v
		if v then
			local _, hrp = getCharHRP()
			if hrp then adzPart.CFrame = hrp.CFrame end
		else
			cleanupCharacterState()
		end
	end,
})
toggleAutoStart = raidSec:CreateToggle({
	Name = "Auto Start Raid",
	Default = false,
	Callback = function(v)
		State.AutoStartRaid = v
		if v then
			local _, hrp = getCharHRP()
			if hrp then adzPart.CFrame = hrp.CFrame end
		else
			cleanupCharacterState()
		end
	end,
})
toggleAutoRaid = raidSec:CreateToggle({
	Name = "Auto Raid (Island 1 -> 5)",
	Default = false,
	Callback = function(v)
		State.AutoRaid = v
		if v then
			local _, hrp = getCharHRP()
			if hrp then adzPart.CFrame = hrp.CFrame end
		else
			stopFollow()
			cleanupCharacterState()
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
	OnOpen = function() return getBackpackTools(), State.SelectWeapon end,
})
combatSec:CreateButton({
	Name = "Refresh Backpack Weapons",
	Callback = function() weaponDropdown:Refresh(getBackpackTools(), State.SelectWeapon) end,
})
combatSec:CreateToggle({
	Name = "Auto Haki (Buso)",
	Default = true,
	Callback = function(v) State.AutoHaki = v end,
})

local manualSec = RaidTab:CreateSection("Manual & Debug")

manualSec:CreateButton({
	Name = "Force Start Raid (bay toi nut + click)",
	Callback = function()
		local summon = findRaidSummon()
		if not summon then return end
		local buttonPart = getSummonButtonPart(summon)
		local cf = getCFrameOf(buttonPart or summon)
		if cf then
			tweenTo(cf * CFrame.new(0, 3, 0), 250)
			task.wait(0.3)
		end
		local cd = getSummonClickDetector(summon)
		if cd then fireclickdetector(cd) end
	end,
})

manualSec:CreateButton({
	Name = "Test Find NPC (print only)",
	Callback = function()
		local npc = findRaidNpc()
		print("[Haikyuu-raid] === NPC TEST ===")
		print("[Haikyuu-raid] NPC:", npc and npc:GetFullName() or "nil")
		if npc then
			local cf = getCFrameOf(npc)
			print("[Haikyuu-raid] CFrame:", cf and tostring(cf.Position) or "nil")
			if npc:IsA("Model") or npc:IsA("Folder") then
				for _, d in ipairs(npc:GetDescendants()) do
					if d:IsA("BasePart") then
						print("   part:", d.Name, tostring(d.Position))
					end
				end
			end
		end
		local summon = findRaidSummon()
		print("[Haikyuu-raid] Summon:", summon and summon:GetFullName() or "nil")
		local scf = getCFrameOf(summon)
		print("[Haikyuu-raid] Summon CFrame:", scf and tostring(scf.Position) or "nil")
		if scf then
			print("[Haikyuu-raid] Humanoid models within 250 studs of summon:")
			for _, d in ipairs(Workspace:GetDescendants()) do
				if d:IsA("Model") and d:FindFirstChildOfClass("Humanoid") then
					local cf = getCFrameOf(d)
					if cf and (cf.Position - scf.Position).Magnitude <= 250 then
						print("   npc-like:", d:GetFullName(), tostring(cf.Position))
					end
				end
			end
		end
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

local cfgSec = ConfigTab:CreateSection("Tween & Safety")

cfgSec:CreateButton({
	Name = "Force Stop (Reset Character)",
	Callback = function()
		if toggleAutoBuy then toggleAutoBuy:Set(false) end
		if toggleAutoStart then toggleAutoStart:Set(false) end
		if toggleAutoRaid then toggleAutoRaid:Set(false) end
		cleanupCharacterState()
		print("[Haikyuu-raid] Forced stop.")
	end,
})
cfgSec:CreateButton({
	Name = "Snap adz -> Character",
	Callback = function()
		local _, hrp = getCharHRP()
		if hrp then adzPart.CFrame = hrp.CFrame end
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
		local _, hrp = getCharHRP()
		if hrp then adzPart.CFrame = hrp.CFrame end
	end,
})
cfgSec:CreateLabel({
	Text = "Load UI truc tiep tu raw GitHub. Sea detection theo Map (Boat Castle = Sea 3). Combat bay +20 studs tren dau quai, damage bluetooth bang hook FireServer + boost HitboxMagnitude, khong giat HRP. Auto Buy bay toi NPC tim thay, khong bay ra nut start.",
})

print("[Haikyuu-raid] v6 loaded | Sea: " .. tostring(detectSea()) .. " | PlaceId: " .. tostring(game.PlaceId))
