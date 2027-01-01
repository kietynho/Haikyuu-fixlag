--[[
========================================================
    02_Tween.lua — PlayMove + Orbit (Heartbeat + Lerp)
    Export:
      getgenv().PlayMove(cf)           -- bay tới CFrame
      getgenv().OrbitEnemy(enemy, y, r) -- bay quanh quái, giữ Y
      getgenv().StopOrbit()            -- dừng orbit
      getgenv().TweenSpeed()           -- tốc độ hiện tại
      getgenv().Tween                  -- bảng state
========================================================
]]

local RunService = game:GetService("RunService")
local Players    = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer

local SPEED = 350          -- studs/s cho PlayMove
local ORBIT_SPEED = 6      -- rad/s cho OrbitEnemy

local Tween = {
	Target   = nil,
	Root     = nil,
	Alive    = false,
	LastStep = 0,
	Pause    = function(self) self.Alive = false end,
	Cancel   = function(self) self.Alive = false end,
}

-- state orbit
local Orbit = {
	enemy   = nil,
	center  = nil,
	radius  = 20,
	y       = nil,
	angle   = 0,
	active  = false,
	Pause   = function(self) self.active = false end,
	Cancel  = function(self) self.active = false end,
}

local function setPlatform(hum, v)
	if hum and hum.PlatformStand ~= v then hum.PlatformStand = v end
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
				hrp.Velocity = Vector3.zero
				hrp.AssemblyLinearVelocity = Vector3.zero
				setPlatform(hum, true)

				local dist = (tbl.Target.Position - hrp.Position).Magnitude
				local step = SPEED * dt
				if dist <= step then
					hrp.CFrame = tbl.Target
					break
				end
				hrp.CFrame = hrp.CFrame:Lerp(tbl.Target, step / dist)
			end
			local h2 = char and char:FindFirstChildOfClass("Humanoid")
			setPlatform(h2, false)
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

-- ===== ORBIT =====
local function OrbitLoop()
	task.spawn(function()
		pcall(function()
			local char = LocalPlayer.Character
			if not char then return end
			local hrp = char:FindFirstChild("HumanoidRootPart")
			local hum = char:FindFirstChildOfClass("Humanoid")
			if not hrp or not hum then return end

			while Orbit.active do
				local dt = RunService.Heartbeat:Wait()
				if not Orbit.enemy or not Orbit.enemy.Parent
					or not Orbit.enemy:FindFirstChild("HumanoidRootPart")
					or Orbit.enemy.Humanoid.Health <= 0 then
					break
				end
				local epos = Orbit.enemy.HumanoidRootPart.Position
				Orbit.angle = Orbit.angle + ORBIT_SPEED * dt
				local x = epos.X + math.cos(Orbit.angle) * Orbit.radius
				local z = epos.Z + math.sin(Orbit.angle) * Orbit.radius
				local y = Orbit.y or (epos.Y + 45)
				hrp.CFrame = CFrame.new(x, y, z)
				hrp.Velocity = Vector3.zero
				hrp.AssemblyLinearVelocity = Vector3.zero
				setPlatform(hum, true)
			end
			local h2 = char and char:FindFirstChildOfClass("Humanoid")
			setPlatform(h2, false)
		end)
		Orbit.active = false
		Orbit.enemy = nil
		Orbit.center = nil
	end)
end

local function OrbitEnemy(enemy, yOffset, radius)
	if not enemy or not enemy:FindFirstChild("HumanoidRootPart") then return end
	local char = LocalPlayer.Character
	if not char then return end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end

	-- Nếu đang orbit enemy khác -> dừng cái cũ
	if Orbit.active then Orbit.active = false; task.wait(0.05) end

	local epos = enemy.HumanoidRootPart.Position
	Orbit.enemy = enemy
	Orbit.center = epos
	Orbit.radius = radius or 20
	Orbit.y = epos.Y + (yOffset or 45)
	Orbit.angle = 0
	Orbit.active = true

	-- Đặt nhân vật lên vị trí đầu tiên
	hrp.CFrame = CFrame.new(epos.X + Orbit.radius, Orbit.y, epos.Z)
	hrp.Velocity = Vector3.zero
	hrp.AssemblyLinearVelocity = Vector3.zero
	setPlatform(char:FindFirstChildOfClass("Humanoid"), true)

	OrbitLoop()
end

local function StopOrbit()
	Orbit.active = false
	Orbit.enemy = nil
	Orbit.center = nil
end

local function TweenSpeed()
	return SPEED
end

getgenv().PlayMove    = PlayMove
getgenv().OrbitEnemy  = OrbitEnemy
getgenv().StopOrbit   = StopOrbit
getgenv().TweenSpeed  = TweenSpeed
getgenv().Tween       = Tween
getgenv().Orbit       = Orbit
