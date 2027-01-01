--[[
========================================================
    01_FastAttacks.lua — Raid-ready (v9)
    - Không tự chạy loop; Raid gọi getgenv().doM1(radius)
    - Export: doM1, getBladeTargets, equipWeapon, autoHaki, setAutoHaki
    - Ẩn animation M1 bằng Weight = 0 để treo lâu không lag
    - Cache weapon/anim theo tool name
========================================================
]]

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalPlayer       = Players.LocalPlayer

local Net            = require(ReplicatedStorage.Modules.Net)
local CombatUtil     = require(ReplicatedStorage.Modules.CombatUtil)
local RegisterAttack = ReplicatedStorage.Modules.Net:WaitForChild("RE/RegisterAttack")
local RegisterHit    = Net:RemoteEvent("RegisterHit", true)

-- ===== VALID HIT PART =====
local VALID_PART = {}
for _, n in ipairs({
	"RightUpperArm","RightLowerArm","RightHand","RightUpperLeg","RightLowerLeg","RightFoot",
	"LeftUpperArm","LeftLowerArm","LeftHand","LeftUpperLeg","LeftLowerLeg","LeftFoot",
	"UpperTorso","LowerTorso","Head",
}) do VALID_PART[n] = true end

-- ===== STATE =====
local AutoHakiOn = true
local MeleeCombo = 0

-- cache
local cache = {
	tool       = nil,
	weaponName = nil,
	weaponData = nil,
	animCache  = nil,
}

local function resetCache()
	cache.tool = nil
	cache.weaponName = nil
	cache.weaponData = nil
	cache.animCache = nil
end

local function refreshCache()
	local char = LocalPlayer.Character
	if not char then return end
	local tool = char:FindFirstChildOfClass("Tool")
	if not tool then resetCache(); return end
	if cache.tool == tool then return end

	cache.tool = tool
	cache.weaponName = CombatUtil:GetWeaponName(tool)
	cache.weaponData = CombatUtil:GetWeaponData(cache.weaponName)
	local hum = char:FindFirstChildOfClass("Humanoid")
	cache.animCache = hum and CombatUtil:GetMovesetAnimCache(hum) or nil
end

-- ===== WEAPON SELECTION =====
local function findToolBySelection(selection)
	local char = LocalPlayer.Character
	local bp   = LocalPlayer:FindFirstChild("Backpack")
	local containers = { bp, char }

	if string.sub(selection, 1, 6) == "Auto: " then
		local category = string.sub(selection, 7)
		for _, cont in ipairs(containers) do
			if cont then
				for _, c in pairs(cont:GetChildren()) do
					if c:IsA("Tool") then
						if c.ToolTip == category then return c end
						if category == "Blox Fruit"
							and (c.ToolTip == "Blox Fruit" or c.Name:lower():find("fruit")) then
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
	selection = selection or "Auto: Melee"
	local char = LocalPlayer.Character
	if not char then return end
	local tool = findToolBySelection(selection)
	if not tool then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	if tool.Parent == char then return end
	hum:UnequipTools()
	hum:EquipTool(tool)
	refreshCache()
end

-- ===== HAKI =====
local function autoHaki()
	if not AutoHakiOn then return end
	local char = LocalPlayer.Character
	if char and not char:FindFirstChild("HasBuso") then
		pcall(function()
			ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CommF_")
				:InvokeServer("Buso")
		end)
	end
end

local function setAutoHaki(v) AutoHakiOn = v and true or false end

-- ===== TARGETS =====
local function getBladeTargets(radius)
	local char = LocalPlayer.Character
	if not char then return nil end
	local root = char:FindFirstChild("HumanoidRootPart")
	if not root then return nil end

	local hits, seen = {}, {}
	for _, folderName in ipairs({ "Enemies", "Characters" }) do
		local folder = workspace:FindFirstChild(folderName)
		if folder then
			for _, model in ipairs(folder:GetChildren()) do
				if model ~= char and model:FindFirstChild("HumanoidRootPart") then
					local hrp = model.HumanoidRootPart
					if (hrp.Position - root.Position).Magnitude <= radius then
						local ok, vul = pcall(function()
							return CombatUtil:IsVulnerable(model)
						end)
						if ok and vul then
							for _, d in ipairs(model:GetDescendants()) do
								if d:IsA("BasePart") and VALID_PART[d.Name] then
									if not seen[model] then
										seen[model] = true
										table.insert(hits, { model, d })
									end
									break
								end
							end
						end
					end
				end
			end
		end
	end
	if #hits > 0 then return hits end
	return nil
end

-- ===== M1 =====
local function doM1(radius)
	radius = radius or 80

	local char = LocalPlayer.Character
	if not char then return false end

	refreshCache()
	if not cache.weaponData or not cache.animCache then return false end

	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then return false end

	-- Xoá stun / busy
	local stun = char:FindFirstChild("Stun")
	if stun and stun.Value ~= 0 then stun.Value = 0 end
	local busy = char:FindFirstChild("Busy")
	if busy and busy.Value then busy.Value = false end

	local targets = getBladeTargets(radius)
	if not targets then return false end

	local basicLen = #cache.weaponData.Moveset.Basic
	if basicLen == 0 then return false end

	local combo = (MeleeCombo % basicLen) + 1
	local animName = CombatUtil:GetPureWeaponName(cache.weaponName) .. "-basic" .. combo
	local anim = cache.animCache[animName]
	if not anim then return false end

	local speedMult  = anim:GetAttribute("SpeedMult") or 1
	local animLength = anim.Length / speedMult

	-- 1) RegisterAttack(animLength, combo)
	pcall(function()
		RegisterAttack:FireServer(animLength, combo)
	end)

	-- 2) RegisterHit(hitPart, tblTargets)
	local first = table.remove(targets, 1)
	pcall(function()
		RegisterHit:FireServer(first[2], targets)
	end)

	-- 3) Ẩn animation bằng weight=0
	pcall(function()
		anim.Priority = Enum.AnimationPriority.Idle
		anim:Play(0.1, 0, speedMult)
		task.wait(0.01)
		anim:AdjustWeight(0, 0)
	end)

	MeleeCombo = combo
	return true
end

-- ===== EXPORT =====
getgenv().doM1          = doM1
getgenv().getBladeTargets = getBladeTargets
getgenv().equipWeapon   = equipWeapon
getgenv().autoHaki      = autoHaki
getgenv().setAutoHaki   = setAutoHaki

print("[FastAttacks] Raid-ready v9 loaded. doM1/equipWeapon/autoHaki đã sẵn sàng.")
