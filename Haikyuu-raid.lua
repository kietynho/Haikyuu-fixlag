--[[
========================================================
    Haikyuu-raid.lua
    Logic: Mob Farming / Raid / Tween
    Uses Raid-UI.lua (galaxy UI)
========================================================
]]

-- ============ LOAD UI ============
local UI
do
	local UI_PATH = "Raid-UI.lua"
	local UI_URL  = "https://raw.githubusercontent.com/kietynho/Haikyuu-fixlag/refs/heads/main/Raid-UI.lua"
	if readfile and isfile and isfile(UI_PATH) then
		local ok, res = pcall(function() return loadstring(readfile(UI_PATH))() end)
		if ok then UI = res end
	end
	if not UI then
		UI = loadstring(game:HttpGet(UI_URL))()
	end
end

-- ============ SERVICES ============
local Players            = game:GetService("Players")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local Workspace          = game:GetService("Workspace")
local TweenService       = game:GetService("TweenService")
local VirtualInputManager= game:GetService("VirtualInputManager")
local RunService         = game:GetService("RunService")

local LocalPlayer = Players.LocalPlayer
local CommF = ReplicatedStorage:WaitForChild("Remotes", 9e9):WaitForChild("CommF_", 9e9)

local function invoke(...) return CommF:InvokeServer(...) end

-- ============ STATE ============
local State = {
	TweenFast       = false,
	SelectWeapon    = "Melee",
	BringMobDist    = 150,
	StartMagnet     = true,
	OnFarm          = false,
	AutoHaki        = true,
	-- Raid
	AutoRaid        = false,
	AutoStartRaid   = false,
	AutoBuyChip     = false,
	AutoAwakening   = false,
	AutoUnstore     = false,
	SelectChip      = "Flame",
}

-- Safe positions per sea (used for tween pathing)
local function getSafePositions()
	local pid = game.PlaceId
	if pid == 2753915549 then  -- Sea 1
		return {
			Vector3.new(-4652, 873, -1754),
			Vector3.new(-7895, 5547, -380),
			Vector3.new(61164, 5, 1820),
			Vector3.new(3865, 5, -1926),
		}
	elseif pid == 4442272183 then -- Sea 2
		return {
			Vector3.new(-317, 331, 597),
			Vector3.new(2283, 15, 867),
			Vector3.new(923, 125, 32853),
			Vector3.new(-6509, 83, -133),
		}
	elseif pid == 7449423635 then -- Sea 3
		return {
			Vector3.new(-12471, 374, -7551),
			Vector3.new(5756, 610, -282),
			Vector3.new(-5058.77, 314.5, -3155.88),
			Vector3.new(-12001, 332, -8861),
			Vector3.new(5319, 23, -93),
			Vector3.new(28286, 14897, 103),
		}
	end
	return {}
end

local SafePositions = getSafePositions()

-- ============ THE ADZ ANCHOR PART (tween engine) ============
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

-- ============ TWEEN / TELEPORT ============
local function getTPPos(pos)
	local best = pos
	local bestDist = math.huge
	for _, sp in ipairs(SafePositions) do
		local d = (sp - pos).Magnitude
		if d < bestDist then bestDist = d; best = sp end
	end
	return best
end

local function tweenTo(cframe)
	local char = LocalPlayer.Character
	if not char or not char.PrimaryPart then return end
	local hrp = char.PrimaryPart
	local dist = (hrp.Position - cframe.Position).Magnitude

	if State.TweenFast then
		hrp.CFrame = cframe
		adzPart.CFrame = cframe
		return
	end

	if dist <= 150 then
		hrp.CFrame = cframe
		return
	end

	local safePos = getTPPos(cframe.Position)
	if (cframe.Position - safePos).Magnitude + 250 < dist then
		hrp.CFrame = CFrame.new(safePos)
		adzPart.CFrame = CFrame.new(safePos)
		task.wait(0.5)
	end

	if adzTween then adzTween:Pause() end
	local time = dist / 350
	adzTween = TweenService:Create(adzPart, TweenInfo.new(time, Enum.EasingStyle.Linear), {CFrame = cframe})
	adzTween:Play()
end

-- ============ PART ANCHOR (character welded to adz while OnFarm) ============
task.spawn(function()
	while task.wait() do
		pcall(function()
			local char = LocalPlayer.Character
			if not char then return end
			if State.OnFarm then
				-- anchor to adz if close, else snap adz to char
				if char.PrimaryPart then
					local d = (char.PrimaryPart.Position - adzPart.Position).Magnitude
					if d <= 200 then
						char.PrimaryPart.CFrame = adzPart.CFrame
					else
						adzPart.CFrame = char.PrimaryPart.CFrame
					end
				end
				-- disable collision + reset statuses
				for _, c in pairs(char:GetChildren()) do
					if c:IsA("BasePart") then c.CanCollide = false end
				end
				if char:FindFirstChild("Stun") and char.Stun.Value ~= 0 then char.Stun.Value = 0 end
				if char:FindFirstChild("Busy") and char.Busy.Value then char.Busy.Value = false end
			else
				for _, c in pairs(char:GetChildren()) do
					if c:IsA("BasePart") then c.CanCollide = true end
				end
			end
		end)
	end
end)

-- ============ MOB DETECTION ============
local function hasParts(m)
	return m and m:FindFirstChild("HumanoidRootPart") and m:FindFirstChild("Humanoid")
end

local function checkMob(name)
	for _, e in pairs(Workspace.Enemies:GetChildren()) do
		if e.Name == name and hasParts(e) and e.Humanoid.Health > 0 then
			return e
		end
	end
end

local function checkMobList(list)
	for _, e in pairs(Workspace.Enemies:GetChildren()) do
		if table.find(list, e.Name) and hasParts(e) and e.Humanoid.Health > 0 then
			return e
		end
	end
end

local function getMobPosition(name)
	local sum, count = Vector3.new(), 0
	for _, e in pairs(Workspace.Enemies:GetChildren()) do
		if e.Name == name and e:FindFirstChild("HumanoidRootPart") then
			sum = sum + e.HumanoidRootPart.Position
			count = count + 1
		end
	end
	if count == 0 then return nil end
	return sum / count
end

-- ============ BRING MOB ============
local function bringMob(center)
	if not center then return end
	local char = LocalPlayer.Character
	if not char or not char.PrimaryPart then return end
	for _, e in pairs(Workspace.Enemies:GetChildren()) do
		if hasParts(e) and e.Humanoid.Health > 0 then
			local d = (e.HumanoidRootPart.Position - char.PrimaryPart.Position).Magnitude
			if d <= State.BringMobDist then
				local target = getMobPosition(e.Name) or center
				e:SetPrimaryPartCFrame(CFrame.new(target))
				e.HumanoidRootPart.CanCollide = false
				e.Head.CanCollide = false
				e.Humanoid.WalkSpeed = 0
				e.Humanoid.JumpPower = 0
				e.Humanoid:ChangeState(14)
				sethiddenproperty(LocalPlayer, "SimulationRadius", math.huge)
			end
		end
	end
end

-- ============ EQUIP / HAKI ============
local function equipWeapon(name)
	name = name or State.SelectWeapon
	local char = LocalPlayer.Character
	if not char then return end
	local bp = LocalPlayer.Backpack
	for _, c in pairs(bp:GetChildren()) do
		if c:IsA("Tool") and c.ToolTip == name then
			local hum = char:FindFirstChildOfClass("Humanoid")
			if hum then
				hum:UnequipTools()
				hum:EquipTool(c)
				return true
			end
		end
	end
	return false
end

local function equipByName(itemName)
	local char = LocalPlayer.Character
	if not char then return end
	local t = LocalPlayer.Backpack:FindFirstChild(itemName)
	if t then
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then hum:EquipTool(t) end
	end
end

local function autoHaki()
	if not State.AutoHaki then return end
	local char = LocalPlayer.Character
	if char and not char:FindFirstChild("HasBuso") then
		invoke("Buso")
	end
end

-- ============ ATTACK ============
local function attackMob(enemy)
	if not enemy or not hasParts(enemy) or enemy.Humanoid.Health <= 0 then return end
	tweenTo(enemy.HumanoidRootPart.CFrame * CFrame.new(0, 35, 5))
	equipWeapon()
	bringMob(enemy.HumanoidRootPart.Position)
	autoHaki()
end

local function attackMobSafe(enemy)  -- no bring-mob
	if not enemy or not hasParts(enemy) or enemy.Humanoid.Health <= 0 then return end
	equipWeapon()
	tweenTo(enemy.HumanoidRootPart.CFrame * CFrame.new(0, 35, 5))
	autoHaki()
end

-- ============ RAID MODULE ============
local raidList = {}
do
	local ok, mod = pcall(function() return require(ReplicatedStorage.Raids) end)
	if ok and mod then
		for _, r in pairs(mod.raids) do table.insert(raidList, r) end
		for _, r in pairs(mod.advancedRaids) do table.insert(raidList, r) end
	end
end

local function checkBalo(itemName)
	return (LocalPlayer.Backpack:FindFirstChild(itemName) ~= nil)
		or (LocalPlayer.Character and LocalPlayer.Character:FindFirstChild(itemName) ~= nil)
end

local function checkFruitInventory()
	for _, c in pairs(LocalPlayer.Backpack:GetChildren()) do
		if c.Name:lower():find("fruit") then return true end
	end
	if LocalPlayer.Character then
		for _, c in pairs(LocalPlayer.Character:GetChildren()) do
			if c:IsA("Tool") and c.Name:lower():find("fruit") then return true end
		end
	end
	return false
end

local function checkMobInRaid()
	local char = LocalPlayer.Character
	if not char or not char.PrimaryPart then return false end
	for _, e in pairs(Workspace.Enemies:GetChildren()) do
		if e:FindFirstChild("HumanoidRootPart") and e.Humanoid.Health > 0 then
			if (e.HumanoidRootPart.Position - char.PrimaryPart.Position).Magnitude <= 280 then
				return e
			end
		end
	end
	return false
end

-- ============ RAID LOOPS ============
task.spawn(function()
	while task.wait() do
		pcall(function()
			-- Auto Awakening
			if State.AutoAwakening then
				invoke("Awakener", "Awaken")
			end
		end)
	end
end)

task.spawn(function()
	while task.wait() do
		pcall(function()
			if State.AutoBuyChip and not checkBalo("Special Microchip") then
				invoke("RaidsNpc", "Select", State.SelectChip)
			end
		end)
	end
end)

task.spawn(function()
	while task.wait() do
		pcall(function()
			if State.AutoStartRaid then
				local hud = LocalPlayer.PlayerGui:FindFirstChild("Main")
				local raidTimerVisible = false
				if hud and hud:FindFirstChild("TopHUDList") and hud.TopHUDList:FindFirstChild("RaidTimer") then
					raidTimerVisible = hud.TopHUDList.RaidTimer.Visible
				end
				local islands = Workspace._WorldOrigin.Locations
				if not raidTimerVisible
				   and (not islands:FindFirstChild("Island 1") or checkBalo("Special Microchip"))
				   and checkBalo("Special Microchip") then
					local pid = game.PlaceId
					if pid == 4442272183 then
						local b = Workspace.Map.CircleIsland.RaidSummon2.Button.Main
						if b and b:FindFirstChild("ClickDetector") then fireclickdetector(b.ClickDetector) end
					elseif pid == 7449423635 then
						local b = Workspace.Map["Boat Castle"].RaidSummon2.Button.Main
						if b and b:FindFirstChild("ClickDetector") then fireclickdetector(b.ClickDetector) end
					end
				end
			end
		end)
	end
end)

task.spawn(function()
	while task.wait() do
		pcall(function()
			if State.AutoRaid then
				local hud = LocalPlayer.PlayerGui:FindFirstChild("Main")
				local raidRunning = hud and hud.TopHUDList and hud.TopHUDList.RaidTimer.Visible
				if raidRunning then
					local islands = Workspace._WorldOrigin.Locations
					local mob = checkMobInRaid()
					if mob then
						repeat
							task.wait()
							attackMobSafe(mob)
						until not State.AutoRaid or not mob or mob.Humanoid.Health <= 0 or not mob.Parent
					else
						for i = 5, 1, -1 do
							local isl = islands:FindFirstChild("Island " .. i)
							if isl then
								tweenTo(isl.CFrame * CFrame.new(0, 70, 100))
								break
							end
						end
					end
				end
			end
		end)
	end
end)

task.spawn(function()
	while task.wait() do
		pcall(function()
			if State.AutoUnstore and not checkFruitInventory() then
				for _, item in pairs(invoke("getInventory")) do
					if item.Type == "Blox Fruit" and item.Rarity and item.Rarity <= 2 and not checkFruitInventory() then
						invoke("LoadFruit", item.Name)
						task.wait(2)
					end
				end
			end
		end)
	end
end)

-- ============ ANTI AFK ============
LocalPlayer.Idled:Connect(function()
	local vu = game:GetService("VirtualUser")
	vu:Button2Down(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
	task.wait(300)
	vu:Button2Up(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
end)

-- ============ UI BUILD ============
local Window = UI:CreateWindow({ Title = "Haikyuu Hub", Size = UDim2.fromOffset(620, 460) })

local CombatTab   = Window:CreateTab("Combat")
local RaidTab     = Window:CreateTab("Raid")
local TweenTab    = Window:CreateTab("Tween")
local SettingsTab = Window:CreateTab("Settings")

-- ---------- COMBAT ----------
local combatSec = CombatTab:CreateSection("Mob Farming")
combatSec:CreateToggle({
	Name = "Bring Mob (Magnet)",
	Default = true,
	Callback = function(v) State.StartMagnet = v end,
})
combatSec:CreateDropdown({
	Name = "Bring Distance",
	Options = { "100", "150", "200", "300" },
	Default = "150",
	Callback = function(v) State.BringMobDist = tonumber(v) or 150 end,
})
combatSec:CreateDropdown({
	Name = "Weapon",
	Options = { "Melee", "Sword", "Gun", "Blox Fruit" },
	Default = "Melee",
	Callback = function(v) State.SelectWeapon = v end,
})
combatSec:CreateToggle({
	Name = "Auto Haki (Buso)",
	Default = true,
	Callback = function(v) State.AutoHaki = v end,
})

combatSec:CreateButton({
	Name = "Attack Nearest Enemy",
	Callback = function()
		local char = LocalPlayer.Character
		if not char or not char.PrimaryPart then return end
		local nearest, nearestDist = nil, math.huge
		for _, e in pairs(Workspace.Enemies:GetChildren()) do
			if hasParts(e) and e.Humanoid.Health > 0 then
				local d = (e.HumanoidRootPart.Position - char.PrimaryPart.Position).Magnitude
				if d < nearestDist then nearestDist = d; nearest = e end
			end
		end
		if nearest then
			task.spawn(function()
				repeat
					task.wait()
					attackMob(nearest)
				until nearest.Humanoid.Health <= 0 or not nearest.Parent
			end)
		end
	end,
})

combatSec:CreateButton({
	Name = "Attack All Enemies (5s)",
	Callback = function()
		task.spawn(function()
			local t0 = tick()
			while tick() - t0 < 5 do
				task.wait()
				local mob = checkMobInRaid() or nil
				if mob then attackMobSafe(mob) end
			end
		end)
	end,
})

local mobListSec = CombatTab:CreateSection("Named Mobs")
mobListSec:CreateButton({
	Name = "Farm Living Zombie",
	Callback = function()
		task.spawn(function()
			State.OnFarm = true
			while State.OnFarm do
				task.wait()
				local m = checkMob("Living Zombie")
				if m then
					repeat task.wait() attackMob(m) until not m.Parent or m.Humanoid.Health <= 0
				end
			end
		end)
	end,
})
mobListSec:CreateButton({
	Name = "Farm Cake Prince",
	Callback = function()
		task.spawn(function()
			State.OnFarm = true
			while State.OnFarm do
				task.wait()
				local m = checkMob("Cake Prince") or checkMob("Dough King")
				if m then
					repeat
						task.wait()
						autoHaki()
						equipWeapon()
						tweenTo(m.HumanoidRootPart.CFrame * CFrame.new(0, 35, 3))
					until not m.Parent or m.Humanoid.Health <= 0
				end
			end
		end)
	end,
})
mobListSec:CreateToggle({
	Name = "Stop All Farming",
	Default = false,
	Callback = function(v) State.OnFarm = not v end,
})

-- ---------- RAID ----------
local raidSec = RaidTab:CreateSection("Raid Control")
raidSec:CreateDropdown({
	Name = "Select Chip",
	Options = raidList,
	Default = raidList[1] or "Flame",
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
	Name = "Auto Raid (Island 1→5)",
	Default = false,
	Callback = function(v) State.AutoRaid = v end,
})
raidSec:CreateToggle({
	Name = "Auto Awakening Fruit",
	Default = false,
	Callback = function(v) State.AutoAwakening = v end,
})
raidSec:CreateToggle({
	Name = "Auto Unstore Fruit ≤ 1M",
	Default = false,
	Callback = function(v) State.AutoUnstore = v end,
})

local raidManual = RaidTab:CreateSection("Manual")
raidManual:CreateButton({
	Name = "Force Start Raid",
	Callback = function()
		local pid = game.PlaceId
		if pid == 4442272183 then
			local b = Workspace.Map.CircleIsland.RaidSummon2.Button.Main
			if b and b:FindFirstChild("ClickDetector") then fireclickdetector(b.ClickDetector) end
		elseif pid == 7449423635 then
			local b = Workspace.Map["Boat Castle"].RaidSummon2.Button.Main
			if b and b:FindFirstChild("ClickDetector") then fireclickdetector(b.ClickDetector) end
		end
	end,
})
raidManual:CreateButton({
	Name = "Teleport To Raid Island 1",
	Callback = function()
		local isl = Workspace._WorldOrigin.Locations:FindFirstChild("Island 1")
		if isl then tweenTo(isl.CFrame * CFrame.new(0, 70, 100)) end
	end,
})
raidManual:CreateButton({
	Name = "Teleport To Raid Island 5",
	Callback = function()
		local isl = Workspace._WorldOrigin.Locations:FindFirstChild("Island 5")
		if isl then tweenTo(isl.CFrame * CFrame.new(0, 70, 100)) end
	end,
})

-- ---------- TWEEN ----------
local tweenSec = TweenTab:CreateSection("Tween Engine")
tweenSec:CreateToggle({
	Name = "Tween Fast (instant teleport)",
	Default = false,
	Callback = function(v) State.TweenFast = v end,
})
tweenSec:CreateButton({
	Name = "Snap adz to Character",
	Callback = function()
		local char = LocalPlayer.Character
		if char and char.PrimaryPart then
			adzPart.CFrame = char.PrimaryPart.CFrame
		end
	end,
})
tweenSec:CreateButton({
	Name = "Snap Character to adz",
	Callback = function()
		local char = LocalPlayer.Character
		if char and char.PrimaryPart then
			char.PrimaryPart.CFrame = adzPart.CFrame
		end
	end,
})
tweenSec:CreateToggle({
	Name = "Anchor Character to adz",
	Default = false,
	Callback = function(v) State.OnFarm = v end,
})
tweenSec:CreateLabel({
	Text = "Khi bật Anchor, nhân vật bị ghim vào part 'adz'. TweenFast sẽ bỏ qua thời gian tween để teleport tức thời.",
})

-- ---------- SETTINGS ----------
local settingsSec = SettingsTab:CreateSection("Info")
settingsSec:CreateLabel({
	Text = "Haikyuu Hub — Combat / Raid / Tween module\nUI: Galaxy theme (Raid-UI.lua)\nSea hiện tại: " .. tostring(game.PlaceId),
})
settingsSec:CreateButton({
	Name = "Destroy adz part",
	Callback = function()
		if adzPart then adzPart:Destroy() end
	end,
})
settingsSec:CreateButton({
	Name = "Recreate adz part",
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
		local char = LocalPlayer.Character
		if char and char.PrimaryPart then
			adzPart.CFrame = char.PrimaryPart.CFrame
		end
	end,
})

print("[Haikyuu-raid] Loaded successfully. Sea: " .. tostring(game.PlaceId))
