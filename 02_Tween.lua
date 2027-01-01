--[[
    02_Tween.lua — PlayMove (Heartbeat + Lerp + PlatformStand + Velocity=0)
    Export: getgenv().PlayMove, getgenv().TweenSpeed, getgenv().Tween
]]

local RunService = game:GetService("RunService")
local Players    = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer

local SPEED = 350

local Tween = {
	Target   = nil,
	Root     = nil,
	Alive    = false,
	LastStep = 0,
	Pause    = function(self) self.Alive = false end,
	Cancel   = function(self) self.Alive = false end,
}

local function setPlatform(v)
	local c = LocalPlayer.Character
	if not c then return end
	local h = c:FindFirstChildOfClass("Humanoid")
	if h and h.PlatformStand ~= v then h.PlatformStand = v end
end

local function startLoop(tbl, hrp)
	task.spawn(function()
		pcall(function()
			local char = hrp.Parent
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			while tbl.Alive do
				local dt = RunService.Heartbeat:Wait()
				tbl.LastStep = os.clock()
				if not hrp.Parent or hrp.Parent ~= char
					or not hum or hum.Health <= 0
					or hrp.Anchored then
					break
				end
				-- CHỐNG RƠI + GIẬT
				hrp.Velocity = Vector3.zero
				hrp.AssemblyLinearVelocity = Vector3.zero
				if not hum.PlatformStand then hum.PlatformStand = true end

				local dist = (tbl.Target.Position - hrp.Position).Magnitude
				local step = SPEED * dt
				if dist <= step then
					hrp.CFrame = tbl.Target
					break
				end
				hrp.CFrame = hrp.CFrame:Lerp(tbl.Target, step / dist)
			end
			-- khi xong loop, mở PlatformStand lại
			local h2 = char and char:FindFirstChildOfClass("Humanoid")
			if h2 and h2.PlatformStand then h2.PlatformStand = false end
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

getgenv().PlayMove = PlayMove
getgenv().TweenSpeed = TweenSpeed
getgenv().Tween = Tween
