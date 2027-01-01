--[[
========================================================
    02_Tween.lua — PlayMove + Orbit (1 Heartbeat duy nhất)
    - SPEED = 300 (PlayMove)
    - ORBIT_SPEED = 2.5 rad/s
    - Orbit dùng Lerp → mượt, không giật
========================================================
]]

local RunService  = game:GetService("RunService")
local Players     = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer

local SPEED       = 300
local ORBIT_SPEED = 2.5

local Tween = {
	target=nil, root=nil, alive=false, lastStep=0,
	Pause=function(self) self.alive=false end,
	Cancel=function(self) self.alive=false end,
}

local Orbit = {
	enemy=nil, center=nil, radius=20, y=nil, angle=0, active=false,
	Pause=function(self) self.active=false end,
	Cancel=function(self) self.active=false end,
}

local function setPlatform(hum, v)
	if hum and hum.PlatformStand ~= v then hum.PlatformStand = v end
end

local hb = nil
local function ensureHeartbeat()
	if hb then return end
	hb = RunService.Heartbeat:Connect(function(dt)
		local char = LocalPlayer.Character
		if not char then Orbit.active=false; Tween.alive=false; return end
		local hrp = char:FindFirstChild("HumanoidRootPart")
		local hum = char:FindFirstChildOfClass("Humanoid")
		if not hrp or not hum then Orbit.active=false; Tween.alive=false; return end

		-- 1) Orbit (ưu tiên)
		if Orbit.active then
			if not Orbit.enemy or not Orbit.enemy.Parent
				or not Orbit.enemy:FindFirstChild("HumanoidRootPart")
				or Orbit.enemy.Humanoid.Health <= 0 then
				Orbit.active = false
				setPlatform(hum, false)
			else
				local epos = Orbit.enemy.HumanoidRootPart.Position
				Orbit.angle = Orbit.angle + ORBIT_SPEED * dt
				local targetPos = Vector3.new(
					epos.X + math.cos(Orbit.angle) * Orbit.radius,
					Orbit.y or (epos.Y + 45),
					epos.Z + math.sin(Orbit.angle) * Orbit.radius
				)
				local alpha = math.clamp(dt * 10, 0, 1)   -- mượt
				local newPos = hrp.Position:Lerp(targetPos, alpha)
				hrp.CFrame = CFrame.new(newPos, epos)     -- quay đầu về phía quái
				hrp.Velocity = Vector3.zero
				hrp.AssemblyLinearVelocity = Vector3.zero
				setPlatform(hum, true)
				return
			end
		end

		-- 2) PlayMove
		if Tween.alive and Tween.root and Tween.target then
			local root = Tween.root
			if not root.Parent or root.Anchored then
				Tween.alive = false
				setPlatform(hum, false)
			else
				Tween.lastStep = os.clock()
				root.Velocity = Vector3.zero
				root.AssemblyLinearVelocity = Vector3.zero
				setPlatform(hum, true)
				local dist = (Tween.target.Position - root.Position).Magnitude
				local step = SPEED * dt
				if dist <= step then
					root.CFrame = Tween.target
					Tween.alive = false
					setPlatform(hum, false)
				else
					root.CFrame = root.CFrame:Lerp(Tween.target, step / dist)
				end
			end
		elseif hum.PlatformStand then
			setPlatform(hum, false)
		end
	end)
end

local function PlayMove(cf)
	ensureHeartbeat()
	local char = LocalPlayer.Character; if not char then return end
	local hrp = char:FindFirstChild("HumanoidRootPart"); if not hrp then return end
	if Orbit.active then Orbit.active = false end
	if Tween.alive then
		if Tween.root ~= hrp then Tween.alive = false
		elseif os.clock() - Tween.lastStep < 0.5 then Tween.target = cf; return Tween
		else Tween.alive = false end
	end
	Tween.target = cf; Tween.root = hrp; Tween.alive = true; Tween.lastStep = os.clock()
	return Tween
end

local function OrbitEnemy(enemy, yOffset, radius)
	ensureHeartbeat()
	if not enemy or not enemy:FindFirstChild("HumanoidRootPart") then
		Orbit.active = false; return
	end
	if Orbit.active and Orbit.enemy == enemy then
		Orbit.radius = radius or Orbit.radius
		if yOffset then
			Orbit.y = enemy.HumanoidRootPart.Position.Y + yOffset
		end
		return
	end
	local epos = enemy.HumanoidRootPart.Position
	Orbit.enemy = enemy
	Orbit.center = epos
	Orbit.radius = radius or 20
	Orbit.y = epos.Y + (yOffset or 45)
	Orbit.angle = 0
	Orbit.active = true
	Tween.alive = false
end

local function StopOrbit()
	Orbit.active = false
	Orbit.enemy = nil
	Orbit.center = nil
	local char = LocalPlayer.Character
	if char then setPlatform(char:FindFirstChildOfClass("Humanoid"), false) end
end

local function TweenSpeed() return SPEED end

getgenv().PlayMove   = PlayMove
getgenv().OrbitEnemy = OrbitEnemy
getgenv().StopOrbit  = StopOrbit
getgenv().TweenSpeed = TweenSpeed
getgenv().Tween      = Tween
getgenv().Orbit      = Orbit
