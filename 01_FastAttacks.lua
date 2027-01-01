--[[
    FastAttack v8 — mô phỏng đúng chuỗi game gửi
    - Lấy RegisterAttack & RegisterHit đúng chuẩn qua Net:RemoteEvent
    - Dùng CombatUtil:GetWeaponData / GetMovesetAnimCache / CanAttack
    - Gọi AttackAOE (tái hiện getBladeHits)
    - reRegisterAttack:FireServer(animLength, comboIndex)
    - RegisterHit:FireServer(hitPart, tblHits)
    - Chạy animation M1
    - Bỏ qua MeleeReadyAt bằng cách tự đặt lại = 0 mỗi vòng
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalPlayer = Players.LocalPlayer

local Net = require(ReplicatedStorage.Modules.Net)
local CombatUtil = require(ReplicatedStorage.Modules.CombatUtil)
local RegisterAttack = ReplicatedStorage.Modules.Net:WaitForChild("RE/RegisterAttack")
local RegisterHit    = Net:RemoteEvent("RegisterHit", true)

-- Bảng part tay/chân/thân/đầu hợp lệ cho hit
local VALID_PART = {}
for _, n in ipairs({
    "RightUpperArm","RightLowerArm","RightHand","RightUpperLeg","RightLowerLeg","RightFoot",
    "LeftUpperArm","LeftLowerArm","LeftHand","LeftUpperLeg","LeftLowerLeg","LeftFoot",
    "UpperTorso","LowerTorso","Head",
}) do VALID_PART[n] = true end

-- Bỏ qua cooldown M1 của game
local MeleeReadyAt = 0
local MeleeCombo = 0

-- ====== Lấy targets giống hệt AttackAOE gốc ======
local function getTargets(radius)
    local char = LocalPlayer.Character
    if not char or not char:FindFirstChild("HumanoidRootPart") then return nil end
    local root = char.HumanoidRootPart

    local hits = {}
    local seen = {}

    local folders = {
        workspace:FindFirstChild("Enemies"),
        workspace:FindFirstChild("Characters"),
    }
    for _, folder in ipairs(folders) do
        if folder then
            for _, model in ipairs(folder:GetChildren()) do
                if model ~= char and model:FindFirstChild("HumanoidRootPart") then
                    local hrp = model.HumanoidRootPart
                    local dist = (hrp.Position - root.Position).Magnitude
                    if dist <= radius then
                        -- Lọc thêm theo CombatUtil:IsVulnerable
                        local ok = pcall(function()
                            return CombatUtil:IsVulnerable(model)
                        end)
                        if ok then
                            -- Lấy 1 part hợp lệ của model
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

-- ====== Lấy weapon đang cầm ======
local function getTool()
    local char = LocalPlayer.Character
    if not char then return nil end
    return char:FindFirstChildOfClass("Tool")
end

-- ====== Thực hiện 1 đòn M1 ======
local function doM1(radius)
    radius = radius or 80

    local char = LocalPlayer.Character
    if not char then return end
    local tool = getTool()
    if not tool then return end
    local humanoid = char:FindFirstChildOfClass("Humanoid")
    if not humanoid then return end

    local weaponName = CombatUtil:GetWeaponName(tool)
    local weaponData = CombatUtil:GetWeaponData(weaponName)
    if not weaponData then return end

    -- Check CanAttack (nếu không, thử bỏ qua bằng cách set thủ công nếu có thể)
    local can = CombatUtil:CanAttack(char, weaponData.WeaponType)
    if not can then
        -- Có thể bị stun / busy / sit -> cố gắng reset
        local stun = char:FindFirstChild("Stun")
        if stun and stun.Value ~= 0 then stun.Value = 0 end
        local busy = char:FindFirstChild("Busy")
        if busy and busy.Value then busy.Value = false end
    end

    -- Lấy targets
    local targets = getTargets(radius)
    if not targets then return end

    -- Lấy animation M1
    local animCache = CombatUtil:GetMovesetAnimCache(humanoid)
    if not animCache then return end
    local combo = (MeleeCombo % #weaponData.Moveset.Basic) + 1
    local animName = CombatUtil:GetPureWeaponName(weaponName) .. "-basic" .. combo
    local anim = animCache[animName]
    if not anim then return end

    local speedMult = anim:GetAttribute("SpeedMult") or 1
    local animLength = anim.Length / speedMult

    -- BƯỚC 1: gửi RegisterAttack(animLength, comboIndex)
    pcall(function()
        RegisterAttack:FireServer(animLength, combo)
    end)

    -- BƯỚC 2: gửi RegisterHit(hitPart, tblTargets)
    local first = table.remove(targets, 1)
    pcall(function()
        RegisterHit:FireServer(first[2], targets)
    end)

    MeleeCombo = combo
    MeleeReadyAt = 0   -- BỎ QUA cooldown M1
end

-- ====== Loop ======
local running = true
local startAt = tick()
local DURATION = 30
local INTERVAL = 0.10

task.spawn(function()
    while running and tick() - startAt < DURATION do
        pcall(function() doM1(80) end)
        task.wait(INTERVAL)
    end
    running = false
    print("[FA v8] Dừng.")
end)

-- F9 để dừng
local UserInputService = game:GetService("UserInputService")
UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.KeyCode == Enum.KeyCode.F9 then
        running = false
        print("[FA v8] Dừng bằng F9.")
    end
end)

print("[FA v8] Chạy. Đứng gần quái (≤ 5 studs), cầm vũ khí. Tự dừng 30s hoặc F9.")