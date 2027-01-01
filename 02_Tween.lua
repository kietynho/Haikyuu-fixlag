--[[
    TweenLib — dựa trên PlayMove của script gốc
    - Heartbeat lerp trực tiếp lên HRP
    - Có chống chồng chéo + tự dọn khi chết/Anchored
    - Có Pause/Cancel + TweenSpeed()
]]

local RunService = game:GetService("RunService")
local Players    = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer

-- Tốc độ tween (studs/giây) — thay đổi qua đây nếu muốn nhanh/chậm
local SPEED = 350

local Tween = {
    Target   = nil,
    Root     = nil,
    Alive    = false,
    LastStep = 0,
    Pause    = function(self) self.Alive = false end,
    Cancel   = function(self) self.Alive = false end,
}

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
                local dist = (tbl.Target.Position - hrp.Position).Magnitude
                local step = SPEED * dt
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

    -- Nếu tween cũ đang chạy trong 0.5s qua -> chỉ cập nhật Target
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

local function TweenSpeed()
    return SPEED
end

-- Đưa ra global để dùng từ các script khác
getgenv().PlayMove = PlayMove
getgenv().TweenSpeed = TweenSpeed
getgenv().Tween = Tween