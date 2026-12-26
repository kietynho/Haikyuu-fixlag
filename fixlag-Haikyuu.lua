--[[
    fixlag-Haikyuu.lua
    LocalScript → StarterPlayer > StarterPlayerScripts

    - Ẩn visual thế giới để tăng FPS
    - Không đụng NPC / ProximityPrompt / ClickDetector
    - Script giao quà sự kiện Blox Fruits vẫn chạy bình thường
    - Không Destroy, không quét nặng định kỳ
]]

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local CONFIG = {
    StartEnabled = true,
    AfkAfterSeconds = 60,

    HideWorldParts = true,          -- ẩn part trang trí (giữ collision)
    HideTextures = true,
    HideWorldBoards = false,        -- tắt mặc định để khỏi phá NPC/event UI
    DisableVisualEffects = true,
    MuteWorldSounds = true,
    HideSkyAndClouds = true,
    DisablePostEffects = true,
}

local enabled = false
local lastInputAt = os.clock()
local saved = {}
local connections = {}
local currentCharacter = player.Character

local function isCharacterObject(inst)
    return currentCharacter and inst:IsDescendantOf(currentCharacter)
end

-- bảo vệ NPC + object tương tác
local function isInteractiveOrNPC(inst)
    if not inst then return true end

    -- ProximityPrompt / ClickDetector
    if inst:IsA("ProximityPrompt") or inst:IsA("ClickDetector") then
        return true
    end

    -- part đang chứa prompt
    if inst:IsA("BasePart") or inst:IsA("MeshPart") then
        if inst:FindFirstChildOfClass("ProximityPrompt")
            or inst:FindFirstChildOfClass("ClickDetector") then
            return true
        end
    end

    -- Model có Humanoid = NPC
    local model = inst:FindFirstAncestorOfClass("Model")
    if model and model:FindFirstChildOfClass("Humanoid") then
        return true
    end

    -- chính nó là Humanoid
    if inst:IsA("Humanoid") then
        return true
    end

    return false
end

local function isProtected(inst)
    if not inst or not inst.Parent then return true end
    if isCharacterObject(inst) then return true end
    if isInteractiveOrNPC(inst) then return true end
    if inst == workspace.CurrentCamera then return true end
    if inst:IsA("Terrain") then return true end
    if inst:IsA("LuaSourceContainer") then return true end
    if inst:IsA("Script") or inst:IsA("LocalScript") or inst:IsA("ModuleScript") then return true end

    local ps = player:FindFirstChild("PlayerScripts")
    if ps and inst:IsDescendantOf(ps) then return true end
    if inst:IsDescendantOf(playerGui) then return true end

    return false
end

local function saveAndSet(inst, prop, val)
    local ok, original = pcall(function()
        return inst[prop]
    end)
    if not ok then return end

    saved[inst] = saved[inst] or {}
    if saved[inst][prop] == nil then
        saved[inst][prop] = original
    end

    pcall(function()
        inst[prop] = val
    end)
end

local function applyToInstance(inst)
    if not enabled or isProtected(inst) then return end

    if CONFIG.HideWorldParts and (inst:IsA("BasePart") or inst:IsA("MeshPart")) then
        saveAndSet(inst, "LocalTransparencyModifier", 1)
    end

    if CONFIG.HideTextures and (inst:IsA("Decal") or inst:IsA("Texture")) then
        saveAndSet(inst, "Transparency", 1)
    end

    if CONFIG.HideWorldBoards and (inst:IsA("BillboardGui") or inst:IsA("SurfaceGui")) then
        saveAndSet(inst, "Enabled", false)
    end

    if CONFIG.DisableVisualEffects and (
        inst:IsA("ParticleEmitter")
        or inst:IsA("Beam")
        or inst:IsA("Trail")
        or inst:IsA("Fire")
        or inst:IsA("Smoke")
        or inst:IsA("Sparkles")
        or inst:IsA("Explosion")
        or inst:IsA("ForceField")
    ) then
        saveAndSet(inst, "Enabled", false)
    end

    if CONFIG.MuteWorldSounds and inst:IsA("Sound") then
        saveAndSet(inst, "Volume", 0)
    end

    if CONFIG.HideSkyAndClouds and inst:IsA("Clouds") then
        saveAndSet(inst, "Enabled", false)
    end

    if CONFIG.DisablePostEffects and (
        inst:IsA("BloomEffect")
        or inst:IsA("BlurEffect")
        or inst:IsA("ColorCorrectionEffect")
        or inst:IsA("DepthOfFieldEffect")
        or inst:IsA("SunRaysEffect")
        or inst:IsA("Atmosphere")
    ) then
        saveAndSet(inst, "Enabled", false)
    end
end

local function hideSky()
    if not CONFIG.HideSkyAndClouds then return end
    for _, child in ipairs(Lighting:GetChildren()) do
        if child:IsA("Sky") then
            saved[child] = saved[child] or {}
            if saved[child].__Parent == nil then
                saved[child].__Parent = child.Parent
            end
            pcall(function()
                child.Parent = nil
            end)
        end
    end
end

local function restoreAll()
    for inst, props in pairs(saved) do
        if inst then
            if props.__Parent then
                pcall(function()
                    inst.Parent = props.__Parent
                end)
            end
            for prop, val in pairs(props) do
                if prop ~= "__Parent" then
                    pcall(function()
                        inst[prop] = val
                    end)
                end
            end
        end
    end
    table.clear(saved)
end

local function setEnabled(val)
    enabled = val

    if not enabled then
        restoreAll()
        return
    end

    for _, inst in ipairs(workspace:GetDescendants()) do
        applyToInstance(inst)
    end
    for _, inst in ipairs(Lighting:GetDescendants()) do
        applyToInstance(inst)
    end
    hideSky()
end

connections.descendantAdded = workspace.DescendantAdded:Connect(function(inst)
    if enabled then
        task.defer(applyToInstance, inst)
    end
end)

connections.lightingAdded = Lighting.DescendantAdded:Connect(function(inst)
    if not enabled then return end
    task.defer(function()
        if inst:IsA("Sky") and CONFIG.HideSkyAndClouds then
            saved[inst] = saved[inst] or {}
            if saved[inst].__Parent == nil then
                saved[inst].__Parent = inst.Parent
            end
            pcall(function()
                inst.Parent = nil
            end)
        else
            applyToInstance(inst)
        end
    end)
end)

connections.characterAdded = player.CharacterAdded:Connect(function(char)
    currentCharacter = char
    if enabled then
        task.defer(function()
            for _, inst in ipairs(workspace:GetDescendants()) do
                applyToInstance(inst)
            end
        end)
    end
end)

local function registerActivity()
    lastInputAt = os.clock()
end

connections.inputBegan = UserInputService.InputBegan:Connect(registerActivity)
connections.inputChanged = UserInputService.InputChanged:Connect(registerActivity)
connections.inputEnded = UserInputService.InputEnded:Connect(registerActivity)

-- GUI
local gui = Instance.new("ScreenGui")
gui.Name = "HaikyuuFixLag"
gui.ResetOnSpawn = false
gui.Parent = playerGui

local panel = Instance.new("Frame")
panel.Size = UDim2.fromOffset(248, 132)
panel.Position = UDim2.new(0, 16, 0, 16)
panel.BackgroundColor3 = Color3.fromRGB(24, 27, 35)
panel.BackgroundTransparency = 0.08
panel.BorderSizePixel = 0
panel.Parent = gui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 10)

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -16, 0, 24)
title.Position = UDim2.fromOffset(8, 5)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.Text = "HAIKYUU | SUPER FIXLAG"
title.TextColor3 = Color3.fromRGB(245, 245, 255)
title.TextSize = 12
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = panel

local toggle = Instance.new("TextButton")
toggle.Size = UDim2.new(1, -16, 0, 29)
toggle.Position = UDim2.fromOffset(8, 32)
toggle.BorderSizePixel = 0
toggle.Font = Enum.Font.GothamSemibold
toggle.TextColor3 = Color3.new(1, 1, 1)
toggle.TextSize = 11
toggle.Parent = panel
Instance.new("UICorner", toggle).CornerRadius = UDim.new(0, 6)

local fpsLabel = Instance.new("TextLabel")
fpsLabel.Size = UDim2.new(1, -16, 0, 18)
fpsLabel.Position = UDim2.fromOffset(8, 66)
fpsLabel.BackgroundTransparency = 1
fpsLabel.Font = Enum.Font.GothamSemibold
fpsLabel.TextColor3 = Color3.fromRGB(160, 220, 185)
fpsLabel.TextSize = 11
fpsLabel.TextXAlignment = Enum.TextXAlignment.Left
fpsLabel.Parent = panel

local memoryLabel = Instance.new("TextLabel")
memoryLabel.Size = UDim2.new(1, -16, 0, 18)
memoryLabel.Position = UDim2.fromOffset(8, 84)
memoryLabel.BackgroundTransparency = 1
memoryLabel.Font = Enum.Font.Gotham
memoryLabel.TextColor3 = Color3.fromRGB(190, 195, 210)
memoryLabel.TextSize = 11
memoryLabel.TextXAlignment = Enum.TextXAlignment.Left
memoryLabel.Parent = panel

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, -16, 0, 18)
status.Position = UDim2.fromOffset(8, 104)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.TextColor3 = Color3.fromRGB(190, 195, 210)
status.TextSize = 10
status.TextXAlignment = Enum.TextXAlignment.Left
status.Parent = panel

local function refresh()
    toggle.Text = enabled and "WORLD HIDDEN | CLICK TO RESTORE"
        or "CHARACTER ONLY | CLICK TO ENABLE"
    toggle.BackgroundColor3 = enabled
        and Color3.fromRGB(40, 145, 105)
        or Color3.fromRGB(75, 85, 105)
end

toggle.Activated:Connect(function()
    setEnabled(not enabled)
    refresh()
end)

local frameCount, fpsElapsed = 0, 0
connections.renderStats = RunService.RenderStepped:Connect(function(dt)
    frameCount += 1
    fpsElapsed += dt
    if fpsElapsed >= 0.5 then
        local fps = math.floor(frameCount / fpsElapsed + 0.5)
        fpsLabel.Text = ("FPS: %d"):format(fps)
        fpsLabel.TextColor3 = fps >= 50 and Color3.fromRGB(130, 225, 165)
            or (fps >= 30 and Color3.fromRGB(245, 205, 110) or Color3.fromRGB(255, 135, 125))

        local memText = "Memory: unavailable"
        local ok, mb = pcall(function()
            return Stats:GetTotalMemoryUsageMb()
        end)
        if ok and type(mb) == "number" then
            memText = ("Roblox memory: %.0f MB"):format(mb)
        end
        memoryLabel.Text = memText

        frameCount, fpsElapsed = 0, 0
    end
end)

local statusElapsed = 0
connections.statusUpdate = RunService.Heartbeat:Connect(function(dt)
    statusElapsed += dt
    if statusElapsed < 1 then return end
    statusElapsed = 0

    local idle = math.floor(os.clock() - lastInputAt)
    status.Text = idle >= CONFIG.AfkAfterSeconds
        and ("AFK: idle (" .. idle .. "s)")
        or "AFK: active"
end)

script.Destroying:Connect(function()
    setEnabled(false)
    for _, c in pairs(connections) do
        c:Disconnect()
    end
    gui:Destroy()
end)

setEnabled(CONFIG.StartEnabled)
refresh()