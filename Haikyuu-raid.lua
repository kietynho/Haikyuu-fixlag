--[[
========================================================
    Haikyuu-raid.lua — Raid ONLY (No Farm)
    - Combat logic đánh quái trong Raid (AutoHaki + Equip + Tween)
    - Tween logic bằng part 'adz' để bay sang Island 1 -> 5
    - Weapon dropdown tự quét Backpack/Character
    - Minimize thành Dynamic Island ở giữa mép trên
    - Dùng Raid-UI.lua (Galaxy Theme)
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
		-- Thay URL này bằng link raw GitHub của bạn nếu cần
		UI = loadstring(game:HttpGet("https://raw.githubusercontent.com/kietynho/Haikyuu-fixlag/refs/heads/main/Raid-UI.lua"))()
	end
end

-- ===== SERVICES =====
local Players             = game:GetService("Players")
local ReplicatedStorage   = game:GetService("ReplicatedStorage")
local Workspace           = game:GetService("Workspace")
local TweenService        = game:GetService("TweenService")
local VirtualUser         = game:GetService("VirtualUser")

local LocalPlayer = Players.LocalPlayer
local CommF = ReplicatedStorage:WaitForChild("Remotes", 9e9):WaitForChild("CommF_", 9e9)

local function invoke(...)
	return CommF:InvokeServer(...)
end

-- ===== STATE =====
local State = {
	AutoRaid       = false,
	AutoBuyChip    = false,
	AutoStartRaid  = false,
	AutoAwakening  = false,
	AutoUnstore    = false,
	TweenFast      = false,
	AutoHaki       = true,
	SelectChip     = "Flame",
	SelectWeapon   = "Auto: Melee",
	RaidMobRadius  = 350,
}

-- ===== SAFE POSITIONS (Tween pathing) =====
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

-- ===== ADZ TWEEN PART =====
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

	local safe = getTPPos(cframe.Position)
	if (cframe.Position - safe).Magnitude + 250 < dist then
		hrp.CFrame = CFrame.new(safe)
		adzPart.CFrame = CFrame.new(safe)
		task.wait(0.3)
	end

	if adzTween then adzTween:Pause() end
	local dur = dist / 350
	adzTween = TweenService:Create(adzPart, TweenInfo.new(dur, Enum.EasingStyle.Linear), { CFrame = cframe })
	adzTween:Play()
end

-- ===== CHARACTER ANCHOR LOOP (Tween sync) =====
task.spawn(function()
	while task.wait() do
		pcall(function()
			local char = LocalPlayer.Character
			if not char or not char.PrimaryPart then return end
			local active = State.AutoRaid
			if active then
				local d = (char.PrimaryPart.Position - adzPart.Position).Magnitude
				if d <= 200 then
					char.PrimaryPart.CFrame = adzPart.CFrame
				else
					adzPart.CFrame = char.PrimaryPart.CFrame
				end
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

-- ===== WEAPON / BACKPACK =====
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

	-- Auto: Category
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

	-- Exact tool (có thể kèm [Type])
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
	if tool.Parent == char then return end -- đã cầm sẵn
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

-- ===== RAID MOB / LOGIC =====
local function hasParts(m)
	return m and m:FindFirstChild("HumanoidRootPart") and m:FindFirstChild("Humanoid")
end

local function checkMobInRaid(radius)
	local char = LocalPlayer.Character
	if not char or not char.PrimaryPart then return nil end
	radius = radius or State.RaidMobRadius
	local best, bestD = nil, radius
	for _, e in pairs(Workspace.Enemies:GetChildren()) do
		if hasParts(e) and e.Humanoid.Health > 0 then
			local d = (e.HumanoidRootPart.Position - char.PrimaryPart.Position).Magnitude
			if d <= bestD then
				bestD = d
				best = e
			end
		end
	end
	return best
end

local function attackMobInRaid(enemy)
	if not enemy or not hasParts(enemy) or enemy.Humanoid.Health <= 0 then return end
	equipWeapon(State.SelectWeapon)
	tweenTo(enemy.HumanoidRootPart.CFrame * CFrame.new(0, 35, 5))
	autoHaki()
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

-- ===== RAID CHIPS LIST =====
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

-- ===== RAID SUMMON =====
local function getSummonClickDetector()
	local map = Workspace:FindFirstChild("Map")
	if not map then return nil end
	local pid = game.PlaceId
	if pid == 4442272183 then
		local ci = map:FindFirstChild("CircleIsland")
		local b = ci and ci:FindFirstChild("RaidSummon2")
		return b and b.Button and b.Button.Main and b.Button.Main:FindFirstChild("ClickDetector")
	elseif pid == 7449423635 then
		local bc = map:FindFirstChild("Boat Castle")
		local b = bc and bc:FindFirstChild("RaidSummon2")
		return b and b.Button and b.Button.Main and b.Button.Main:FindFirstChild("ClickDetector")
	else
		-- Sea 1 fallback
		local rd = map:FindFirstChild("Raids") or map:FindFirstChild("RaidIsland")
		local b = rd and rd:FindFirstChild("RaidSummon2")
		return b and b.Button and b.Button.Main and b.Button.Main:FindFirstChild("ClickDetector")
	end
end

-- ===== RAID LOOPS =====
local Window -- khai báo trước để loop cập nhật Dynamic Island

task.spawn(function()
	while task.wait() do
		pcall(function()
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
			if State.AutoStartRaid and not isRaidRunning() and checkBalo("Special Microchip") then
				local islands = Workspace:FindFirstChild("_WorldOrigin")
					and Workspace._WorldOrigin:FindFirstChild("Locations")
				if not islands or not islands:FindFirstChild("Island 1") then
					local cd = getSummonClickDetector()
					if cd then fireclickdetector(cd) end
				end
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
						repeat
							task.wait()
							attackMobInRaid(mob)
						until not State.AutoRaid
							or not mob.Parent
							or not mob:FindFirstChild("Humanoid")
							or mob.Humanoid.Health <= 0
							or not isRaidRunning()
					else
						local locs = Workspace:FindFirstChild("_WorldOrigin")
							and Workspace._WorldOrigin:FindFirstChild("Locations")
						if locs then
							for i = 5, 1, -1 do
								local isl = locs:FindFirstChild("Island " .. i)
								if isl then
									tweenTo(isl.CFrame * CFrame.new(0, 70, 100))
									break
								end
							end
						end
					end
				else
					if Window and State.AutoRaid then Window:SetStatus("Auto Raid", true) end
				end
			else
				if Window then Window:SetStatus("Idle", false) end
			end
		end)
	end
end)

task.spawn(function()
	while task.wait() do
		pcall(function()
			if State.AutoUnstore and not checkFruitInventory() then
				local inv = invoke("getInventory")
				if type(inv) == "table" then
					for _, item in pairs(inv) do
						if item.Type == "Blox Fruit"
							and item.Rarity and item.Rarity <= 2
							and not checkFruitInventory() then
							invoke("LoadFruit", item.Name)
							task.wait(2)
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

-- ===== BUILD UI (RAID ONLY) =====
Window = UI:CreateWindow({
	Title = "Haikyuu Raid",
	Width = 540,
	Height = 400,
})
Window:SetStatus("Idle", false)

local RaidTab = Window:CreateTab("Raid")
local ConfigTab = Window:CreateTab("Settings")

-- ==== RAID AUTO ====
local raidSec = RaidTab:CreateSection("Auto Raid")

local chipDropdown
chipDropdown = raidSec:CreateDropdown({
	Name = "Chip",
	Options = raidList,
	Default = State.SelectChip,
	Callback = function(v)
		State.SelectChip = v
	end,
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
		if v and adzPart and LocalPlayer.Character and LocalPlayer.Character.PrimaryPart then
			adzPart.CFrame = LocalPlayer.Character.PrimaryPart.CFrame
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

-- ==== COMBAT / WEAPON ====
local combatSec = RaidTab:CreateSection("Weapon & Combat")

local weaponDropdown
weaponDropdown = combatSec:CreateDropdown({
	Name = "Weapon",
	Options = { "Auto: Melee", "Auto: Sword", "Auto: Gun", "Auto: Blox Fruit" },
	Default = State.SelectWeapon,
	Callback = function(v)
		State.SelectWeapon = v
	end,
	OnOpen = function()
		-- Tự quét Backpack + Character mỗi lần mở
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

-- ==== MANUAL / TWEEN ====
local manualSec = RaidTab:CreateSection("Manual & Tween")

manualSec:CreateButton({
	Name = "Force Start Raid (Click Summon)",
	Callback = function()
		local cd = getSummonClickDetector()
		if cd then fireclickdetector(cd) end
	end,
})
manualSec:CreateButton({
	Name = "Teleport Island 1",
	Callback = function()
		local locs = Workspace._WorldOrigin.Locations
		local isl = locs:FindFirstChild("Island 1")
		if isl then tweenTo(isl.CFrame * CFrame.new(0, 70, 100)) end
	end,
})
manualSec:CreateButton({
	Name = "Teleport Island 2",
	Callback = function()
		local locs = Workspace._WorldOrigin.Locations
		local isl = locs:FindFirstChild("Island 2")
		if isl then tweenTo(isl.CFrame * CFrame.new(0, 70, 100)) end
	end,
})
manualSec:CreateButton({
	Name = "Teleport Island 3",
	Callback = function()
		local locs = Workspace._WorldOrigin.Locations
		local isl = locs:FindFirstChild("Island 3")
		if isl then tweenTo(isl.CFrame * CFrame.new(0, 70, 100)) end
	end,
})
manualSec:CreateButton({
	Name = "Teleport Island 4",
	Callback = function()
		local locs = Workspace._WorldOrigin.Locations
		local isl = locs:FindFirstChild("Island 4")
		if isl then tweenTo(isl.CFrame * CFrame.new(0, 70, 100)) end
	end,
})
manualSec:CreateButton({
	Name = "Teleport Island 5",
	Callback = function()
		local locs = Workspace._WorldOrigin.Locations
		local isl = locs:FindFirstChild("Island 5")
		if isl then tweenTo(isl.CFrame * CFrame.new(0, 70, 100)) end
	end,
})

-- ==== SETTINGS ====
local cfgSec = ConfigTab:CreateSection("Tween & Raid Config")

cfgSec:CreateToggle({
	Name = "Tween Fast (Instant TP)",
	Default = false,
	Callback = function(v) State.TweenFast = v end,
})

cfgSec:CreateButton({
	Name = "Snap adz -> Character",
	Callback = function()
		local char = LocalPlayer.Character
		if char and char.PrimaryPart then
			adzPart.CFrame = char.PrimaryPart.CFrame
		end
	end,
})
cfgSec:CreateButton({
	Name = "Snap Character -> adz",
	Callback = function()
		local char = LocalPlayer.Character
		if char and char.PrimaryPart then
			char.PrimaryPart.CFrame = adzPart.CFrame
		end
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
		local char = LocalPlayer.Character
		if char and char.PrimaryPart then
			adzPart.CFrame = char.PrimaryPart.CFrame
		end
	end,
})
cfgSec:CreateLabel({
	Text = "Raid Only build. Tween engine dùng part 'adz'. Minimize '-' se thu thành Dynamic Island ở giữa mép trên màn hình.",
})

print("[Haikyuu-raid] Raid-only script loaded | Sea PlaceId: " .. tostring(game.PlaceId))
