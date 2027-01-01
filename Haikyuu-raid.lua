--[[
    Haikyuu-raid.lua — v20 (UI gộp sẵn, chỉ cần 1 file)
    - macOS style UI + Fragments live + Fruits > 1M + Liquid Glass toggle
    - Load Tween (02) + FastAttack (01) từ raw GitHub
    - Auto Raid / Buy Chip / Start Raid / Awakening / Unstore <=1M
    - KillAura Island 5 range 2000, Orbit, PlayMove 600, Destroy Lava bật sẵn
--]]

local TW_URL = "https://raw.githubusercontent.com/kietynho/Haikyuu-fixlag/refs/heads/main/02_Tween.lua"
local FA_URL = "https://raw.githubusercontent.com/kietynho/Haikyuu-fixlag/refs/heads/main/01_FastAttacks.lua"

if not getgenv().PlayMove then
	local ok, err = pcall(function() loadstring(game:HttpGet(TW_URL))() end)
	if not ok or not getgenv().PlayMove then warn("[Raid] Tween fail: " .. tostring(err)); return end
end
if not getgenv().doM1 then
	local ok, err = pcall(function() loadstring(game:HttpGet(FA_URL))() end)
	if not ok or not getgenv().doM1 then warn("[Raid] FA fail: " .. tostring(err)); return end
end
if _G.HaikyuuRaidCleanup then pcall(_G.HaikyuuRaidCleanup) end

local TweenService      = game:GetService("TweenService")
local UserInputService  = game:GetService("UserInputService")
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace         = game:GetService("Workspace")
local VirtualUser       = game:GetService("VirtualUser")
local LocalPlayer       = Players.LocalPlayer

local CommF = ReplicatedStorage:WaitForChild("Remotes", 9e9):WaitForChild("CommF_", 9e9)
local function invoke(...) return CommF:InvokeServer(...) end
local function hasParts(m) return m and m:FindFirstChild("HumanoidRootPart") and m:FindFirstChild("Humanoid") end

-- ================= UI THEME =================
local Theme = {
	WindowBg = Color3.fromRGB(18, 18, 20),
	WindowStroke = Color3.fromRGB(52, 52, 56),
	HeaderBg = Color3.fromRGB(24, 24, 27),
	TabInactive = Color3.fromRGB(30, 30, 34),
	TabActive = Color3.fromRGB(58, 58, 64),
	TabTextDim = Color3.fromRGB(160, 160, 168),
	TabTextOn = Color3.fromRGB(255, 255, 255),
	CardBg = Color3.fromRGB(28, 28, 32),
	CardHover = Color3.fromRGB(38, 38, 44),
	CardStroke = Color3.fromRGB(48, 48, 54),
	SectionBg = Color3.fromRGB(22, 22, 25),
	Text = Color3.fromRGB(242, 242, 245),
	TextDim = Color3.fromRGB(150, 150, 158),
	AccentGreen = Color3.fromRGB(48, 209, 88),
	AccentRed = Color3.fromRGB(255, 69, 58),
	AccentYellow = Color3.fromRGB(255, 214, 10),
	AccentBlue = Color3.fromRGB(90, 200, 255),
	RarityMythic = Color3.fromRGB(255, 90, 90),
	RarityLegend = Color3.fromRGB(210, 120, 255),
	RarityRare = Color3.fromRGB(120, 170, 255),
	RarityUncommon = Color3.fromRGB(140, 220, 140),
}

local FRUIT_PRICES = {
	Rocket=5000, Spin=3000, Chop=30000, Spring=60000, Bomb=80000,
	Smoke=100000, Spike=180000, Flame=250000, Ice=350000, Sand=420000,
	Dark=500000, Diamond=600000, Light=650000, Rubber=750000, Barrier=800000,
	Magma=850000, Door=950000, Quake=1000000, Buddha=1200000, Love=1300000,
	Spider=1500000, Sound=1700000, Phoenix=1800000, Portal=1900000, Rumble=2100000,
	Paw=2300000, Gravity=2500000, Mammoth=2700000, ["T-Rex"]=2700000, Dough=2800000,
	Shadow=2900000, Venom=3000000, Control=3200000, Spirit=3400000, Dragon=3500000,
	Leopard=5000000, Kitsune=8000000,
}

local function getFruitPrice(item)
	if item.Price and tonumber(item.Price) then return tonumber(item.Price) end
	return FRUIT_PRICES[item.Name] or 0
end

local function getRarityColor(rarity)
	if type(rarity) == "number" then
		if rarity >= 4 then return Theme.RarityMythic end
		if rarity == 3 then return Theme.RarityLegend end
		if rarity == 2 then return Theme.RarityRare end
		return Theme.RarityUncommon
	end
	if type(rarity) == "string" then
		local l = rarity:lower()
		if l:find("myth") then return Theme.RarityMythic end
		if l:find("legend") then return Theme.RarityLegend end
		if l:find("rare") then return Theme.RarityRare end
	end
	return Theme.RarityUncommon
end

local function getRarityLabel(rarity)
	if type(rarity) == "number" then
		if rarity >= 4 then return "Mythical" end
		if rarity == 3 then return "Legendary" end
		if rarity == 2 then return "Rare" end
		return "Uncommon"
	end
	if type(rarity) == "string" then return rarity end
	return "Rare"
end

local function inst(class, props)
	local o = Instance.new(class)
	for k, v in pairs(props or {}) do pcall(function() o[k] = v end) end
	return o
end
local function addCorner(obj, r) return inst("UICorner", { Parent = obj, CornerRadius = UDim.new(0, r or 10) }) end
local function addStroke(obj, color, thickness, trans)
	return inst("UIStroke", {
		Parent = obj,
		Color = color or Theme.WindowStroke,
		Thickness = thickness or 1,
		Transparency = trans or 0.2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end
local function addGradientStroke(obj, c1, c2, thickness, rotation)
	local s = addStroke(obj, Color3.fromRGB(255,255,255), thickness or 1, 0.1)
	return s, inst("UIGradient", { Parent = s, Color = ColorSequence.new(c1, c2), Rotation = rotation or 45 })
end
local function tween(obj, info, goal)
	local t = TweenService:Create(obj, info, goal); t:Play(); return t
end

local function getScreenGui()
	local sg = game:GetService("CoreGui"):FindFirstChild("HaikyuuGalaxyUI")
	if sg then return sg end
	local parent
	if type(gethui) == "function" then
		local ok, h = pcall(gethui)
		if ok and h then parent = h end
	end
	if not parent then
		local ok, cg = pcall(function() return game:GetService("CoreGui") end)
		if ok and cg then parent = cg else parent = LocalPlayer:WaitForChild("PlayerGui") end
	end
	return inst("ScreenGui", {
		Name = "HaikyuuGalaxyUI", ResetOnSpawn = false, IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = parent,
	})
end

local function formatNumber(n)
	n = tonumber(n) or 0
	local s = tostring(math.floor(n))
	local result = ""
	while #s > 3 do
		result = "," .. s:sub(-3) .. result
		s = s:sub(1, -4)
	end
	return s .. result
end

local function buildLiquidGlassSwitch(parent, size, onChanged, initialState)
	local state = initialState or false
	local track = inst("Frame", {
		Parent = parent, Size = size or UDim2.fromOffset(46, 24),
		BackgroundColor3 = Color3.fromRGB(60, 60, 68), BackgroundTransparency = 0.35,
		BorderSizePixel = 0, ClipsDescendants = true,
	})
	addCorner(track, 999)

	local glass = inst("Frame", {
		Parent = track, Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255), BackgroundTransparency = 0.85,
		BorderSizePixel = 0,
	})
	addCorner(glass, 999)
	inst("UIGradient", {
		Parent = glass,
		Color = ColorSequence.new(Color3.fromRGB(255,255,255), Color3.fromRGB(200,200,255)),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.55),
			NumberSequenceKeypoint.new(0.5, 0.85),
			NumberSequenceKeypoint.new(1, 0.55),
		}),
		Rotation = 90,
	})

	local stroke = addGradientStroke(track, Color3.fromRGB(255,255,255), Color3.fromRGB(180,200,255), 1.2, 0)
	stroke.Transparency = 0.25

	local highlight = inst("Frame", {
		Parent = track, Size = UDim2.new(1, -8, 0.45, 0), Position = UDim2.new(0, 4, 0, 2),
		BackgroundColor3 = Color3.fromRGB(255,255,255), BackgroundTransparency = 0.7, BorderSizePixel = 0,
	})
	addCorner(highlight, 999)

	local knob = inst("Frame", {
		Parent = track, Size = UDim2.fromOffset(20, 20),
		Position = state and UDim2.new(1, -22, 0.5, -10) or UDim2.new(0, 2, 0.5, -10),
		BackgroundColor3 = Color3.fromRGB(255,255,255), BorderSizePixel = 0,
	})
	addCorner(knob, 999)
	addStroke(knob, Color3.fromRGB(220,220,230), 1, 0.3)
	inst("UIGradient", {
		Parent = knob,
		Color = ColorSequence.new(Color3.fromRGB(255,255,255), Color3.fromRGB(210,210,220)),
		Rotation = 90,
	})

	local function apply(v, silent)
		state = v
		local goalPos = v and UDim2.new(1, -22, 0.5, -10) or UDim2.new(0, 2, 0.5, -10)
		tween(track, TweenInfo.new(0.22), {
			BackgroundColor3 = v and Color3.fromRGB(48,209,88) or Color3.fromRGB(60,60,68),
			BackgroundTransparency = v and 0.25 or 0.35,
		})
		tween(knob, TweenInfo.new(0.22), { Position = goalPos })
		if not silent and onChanged then pcall(onChanged, v) end
	end

	local click = inst("TextButton", {
		Parent = track, Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Text = "", ZIndex = 20,
	})
	click.MouseButton1Click:Connect(function() apply(not state) end)
	if state then apply(true, true) end
	return { Frame = track, Set = apply, Get = function() return state end }
end

-- ================= WINDOW BUILDER =================
local function createWindow(title, width, height)
	local sg = getScreenGui()
	for _, n in ipairs({"MainWindow", "DynamicIsland"}) do
		local o = sg:FindFirstChild(n); if o then o:Destroy() end
	end

	local overlay = sg:FindFirstChild("Overlay")
	if not overlay then
		overlay = inst("Frame", {
			Name = "Overlay", Parent = sg, Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1, ZIndex = 500, Visible = true,
		})
		local backdrop = inst("TextButton", {
			Name = "Backdrop", Parent = overlay, Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1, Text = "", ZIndex = 501, Visible = false, AutoButtonColor = false,
		})
		backdrop.MouseButton1Click:Connect(function()
			backdrop.Visible = false
			local l = overlay:FindFirstChild("DropdownList"); if l then l:Destroy() end
		end)
	end

	local island = inst("Frame", {
		Name = "DynamicIsland", Parent = sg, Size = UDim2.fromOffset(240, 34),
		Position = UDim2.new(0.5, 0, 0, 12), AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = Color3.fromRGB(14, 14, 16), BackgroundTransparency = 0.05,
		BorderSizePixel = 0, Visible = false, ZIndex = 600, ClipsDescendants = true,
	})
	addCorner(island, 999)
	addStroke(island, Theme.WindowStroke, 1, 0.3)
	local islandDot = inst("Frame", {
		Parent = island, Size = UDim2.fromOffset(8, 8), Position = UDim2.new(0, 14, 0.5, -4),
		BackgroundColor3 = Theme.AccentGreen, BorderSizePixel = 0, ZIndex = 602,
	})
	addCorner(islandDot, 999)
	inst("TextLabel", {
		Parent = island, Text = title, Font = Enum.Font.GothamBold, TextSize = 12,
		TextColor3 = Theme.Text, BackgroundTransparency = 1,
		Size = UDim2.new(0, 110, 1, 0), Position = UDim2.new(0, 28, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 602,
	})
	local islandStatus = inst("TextLabel", {
		Parent = island, Text = "Idle", Font = Enum.Font.GothamMedium, TextSize = 11,
		TextColor3 = Theme.TextDim, BackgroundTransparency = 1,
		Size = UDim2.new(0, 78, 1, 0), Position = UDim2.new(1, -82, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 602,
	})
	local expandBtn = inst("TextButton", {
		Parent = island, Text = "+", Font = Enum.Font.GothamBold, TextSize = 15,
		TextColor3 = Theme.AccentBlue, BackgroundTransparency = 1,
		Size = UDim2.fromOffset(20, 20), Position = UDim2.new(1, -48, 0.5, -10),
		ZIndex = 603, AutoButtonColor = false,
	})

	local main = inst("Frame", {
		Name = "MainWindow", Parent = sg, Size = UDim2.fromOffset(width, height),
		Position = UDim2.new(0.5, -width/2, 0.5, -height/2),
		BackgroundColor3 = Theme.WindowBg, BorderSizePixel = 0, Active = true,
		ClipsDescendants = true, ZIndex = 10,
	})
	addCorner(main, 16)
	addStroke(main, Theme.WindowStroke, 1, 0.15)

	local header = inst("Frame", {
		Parent = main, Size = UDim2.new(1, 0, 0, 44),
		BackgroundColor3 = Theme.HeaderBg, BorderSizePixel = 0, ZIndex = 11,
	})
	addCorner(header, 16)
	inst("Frame", {
		Parent = header, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.new(0, 0, 1, -16),
		BackgroundColor3 = Theme.HeaderBg, BorderSizePixel = 0, ZIndex = 11,
	})

	local window
	local function dotBtn(x, color, fn)
		local b = inst("TextButton", {
			Parent = header, Text = "", BackgroundColor3 = color,
			Size = UDim2.fromOffset(12, 12), Position = UDim2.new(0, x, 0.5, -6),
			AutoButtonColor = false, BorderSizePixel = 0, ZIndex = 13,
		})
		addCorner(b, 999)
		b.MouseButton1Click:Connect(fn)
		return b
	end
	dotBtn(14, Theme.AccentRed, function() sg:Destroy() end)
	dotBtn(32, Theme.AccentYellow, function() if window then window:SetMinimized(true) end end)
	dotBtn(50, Theme.AccentGreen, function()
		main.Size = UDim2.fromOffset(math.floor(width * 1.25), math.floor(height * 1.25))
	end)

	inst("TextLabel", {
		Parent = header, Text = title, Font = Enum.Font.GothamBold, TextSize = 14,
		TextColor3 = Theme.Text, BackgroundTransparency = 1,
		Size = UDim2.new(1, -80, 1, 0), Position = UDim2.new(0, 74, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 13,
	})
	local rightHint = inst("TextLabel", {
		Parent = header, Text = "", Font = Enum.Font.GothamMedium, TextSize = 12,
		TextColor3 = Theme.TextDim, BackgroundTransparency = 1,
		Size = UDim2.new(0, 160, 1, 0), Position = UDim2.new(1, -170, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 13,
	})

	local tabBar = inst("Frame", {
		Parent = main, Size = UDim2.new(1, -24, 0, 30), Position = UDim2.new(0, 12, 0, 50),
		BackgroundColor3 = Theme.TabInactive, BorderSizePixel = 0, ZIndex = 11,
	})
	addCorner(tabBar, 8)
	inst("UIListLayout", {
		Parent = tabBar, FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 4), VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	inst("UIPadding", {
		Parent = tabBar, PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4),
		PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4),
	})

	local body = inst("Frame", {
		Parent = main, Size = UDim2.new(1, -24, 1, -92), Position = UDim2.new(0, 12, 0, 88),
		BackgroundTransparency = 1, ZIndex = 11,
	})
	local leftCol = inst("Frame", {
		Parent = body, Size = UDim2.new(0, 230, 1, 0), BackgroundTransparency = 1, ZIndex = 12,
	})
	local fragCard = inst("Frame", {
		Parent = leftCol, Size = UDim2.new(1, 0, 0, 96),
		BackgroundColor3 = Theme.CardBg, BorderSizePixel = 0, ZIndex = 13,
	})
	addCorner(fragCard, 12); addStroke(fragCard, Theme.CardStroke, 1, 0.4)
	local fragValue = inst("TextLabel", {
		Parent = fragCard, Text = "0", Font = Enum.Font.GothamBold, TextSize = 32,
		TextColor3 = Theme.Text, BackgroundTransparency = 1,
		Size = UDim2.new(1, -24, 0, 44), Position = UDim2.new(0, 14, 0, 14),
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 14,
	})
	inst("TextLabel", {
		Parent = fragCard, Text = "Fragments", Font = Enum.Font.Gotham, TextSize = 12,
		TextColor3 = Theme.TextDim, BackgroundTransparency = 1,
		Size = UDim2.new(1, -24, 0, 20), Position = UDim2.new(0, 14, 0, 62),
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 14,
	})
	task.spawn(function()
		while task.wait(0.5) do
			pcall(function()
				local data = LocalPlayer:FindFirstChild("Data")
				local frag = data and data:FindFirstChild("Fragments")
				if frag and frag.Value then fragValue.Text = formatNumber(frag.Value) end
			end)
		end
	end)

	inst("TextLabel", {
		Parent = leftCol, Text = "Modes", Font = Enum.Font.GothamBold, TextSize = 12,
		TextColor3 = Theme.Text, BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 18), Position = UDim2.new(0, 0, 0, 110),
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 13,
	})
	local modesScroll = inst("ScrollingFrame", {
		Parent = leftCol, Size = UDim2.new(1, 0, 1, -140), Position = UDim2.new(0, 0, 0, 132),
		BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3,
		ScrollBarImageColor3 = Theme.TabActive, ZIndex = 13,
	})
	inst("UIListLayout", {
		Parent = modesScroll, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder,
	})

	local rightCol = inst("Frame", {
		Parent = body, Size = UDim2.new(1, -240, 1, 0), Position = UDim2.new(0, 240, 0, 0),
		BackgroundTransparency = 1, ZIndex = 12,
	})
	inst("TextLabel", {
		Parent = rightCol, Text = "Fruits > 1,000,000", Font = Enum.Font.GothamBold, TextSize = 12,
		TextColor3 = Theme.Text, BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 18), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 13,
	})
	local fruitsScroll = inst("ScrollingFrame", {
		Parent = rightCol, Size = UDim2.new(1, 0, 1, -24), Position = UDim2.new(0, 0, 0, 22),
		BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3,
		ScrollBarImageColor3 = Theme.TabActive, ZIndex = 13,
	})
	inst("UIListLayout", {
		Parent = fruitsScroll, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder,
	})

	local function refreshFruits()
		pcall(function()
			for _, ch in ipairs(fruitsScroll:GetChildren()) do if ch:IsA("Frame") then ch:Destroy() end end
			local inv = invoke("getInventory")
			if type(inv) ~= "table" then return end
			local items = {}
			for _, item in ipairs(inv) do
				if item.Type == "Blox Fruit" then
					local price = getFruitPrice(item)
					if price > 1000000 then
						items[#items+1] = { name = item.Name, price = price, rarity = item.Rarity }
					end
				end
			end
			table.sort(items, function(a, b) return a.price > b.price end)
			for i, item in ipairs(items) do
				local card = inst("Frame", {
					Parent = fruitsScroll, Size = UDim2.new(1, -6, 0, 40),
					BackgroundColor3 = Theme.CardBg, BorderSizePixel = 0, LayoutOrder = i, ZIndex = 14,
				})
				addCorner(card, 8)
				local icon = inst("Frame", {
					Parent = card, Size = UDim2.fromOffset(30, 30),
					Position = UDim2.new(0, 6, 0.5, -15),
					BackgroundColor3 = getRarityColor(item.rarity), BorderSizePixel = 0, ZIndex = 15,
				})
				addCorner(icon, 6)
				inst("TextLabel", {
					Parent = card, Text = item.name, Font = Enum.Font.GothamMedium, TextSize = 12,
					TextColor3 = Theme.Text, BackgroundTransparency = 1,
					Size = UDim2.new(0, 120, 1, 0), Position = UDim2.new(0, 44, 0, 0),
					TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 15,
				})
				inst("TextLabel", {
					Parent = card, Text = formatNumber(item.price), Font = Enum.Font.Gotham, TextSize = 11,
					TextColor3 = Theme.TextDim, BackgroundTransparency = 1,
					Size = UDim2.new(0, 100, 1, 0), Position = UDim2.new(0, 170, 0, 0),
					TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 15,
				})
				inst("TextLabel", {
					Parent = card, Text = getRarityLabel(item.rarity), Font = Enum.Font.GothamMedium, TextSize = 11,
					TextColor3 = getRarityColor(item.rarity), BackgroundTransparency = 1,
					Size = UDim2.new(0, 90, 1, 0), Position = UDim2.new(1, -96, 0, 0),
					TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 15,
				})
			end
		end)
	end
	task.spawn(function()
		refreshFruits()
		while task.wait(5) do refreshFruits() end
	end)

	-- DRAG
	local dragging, dragStart, startPos
	header.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true; dragStart = input.Position; startPos = main.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then dragging = false end
			end)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
		end
	end)

	window = { Frame = main, ScreenGui = sg, ModeToggles = {} }
	function window:SetMinimized(minimized)
		main.Visible = not minimized; island.Visible = minimized
		if minimized then
			local l = overlay:FindFirstChild("DropdownList"); if l then l:Destroy() end
			local b = overlay:FindFirstChild("Backdrop"); if b then b.Visible = false end
		end
	end
	function window:SetStatus(text, active)
		islandStatus.Text = tostring(text or "Idle")
		islandStatus.TextColor3 = active and Theme.AccentGreen or Theme.TextDim
		islandDot.BackgroundColor3 = active and Theme.AccentGreen or Theme.TextDim
		rightHint.Text = tostring(text or "")
	end
	expandBtn.MouseButton1Click:Connect(function() window:SetMinimized(false) end)
	island.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			window:SetMinimized(false)
		end
	end)

	local tabs = {}
	local openDropdowns = {}
	local function closeAllDropdowns()
		for _, closeFn in ipairs(openDropdowns) do pcall(closeFn) end
	end

	function window:CreateTab(tabName)
		local tabPage = inst("ScrollingFrame", {
			Parent = main, Size = UDim2.new(1, -24, 1, -92), Position = UDim2.new(0, 12, 0, 88),
			BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(0, 0, 0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3,
			ScrollBarImageColor3 = Theme.TabActive, Visible = false, ZIndex = 12,
		})
		inst("UIListLayout", { Parent = tabPage, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder })
		inst("UIPadding", { Parent = tabPage, PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 10) })

		local btn = inst("TextButton", {
			Parent = tabBar, Text = tabName, Font = Enum.Font.GothamMedium, TextSize = 12,
			TextColor3 = Theme.TabTextDim, BackgroundColor3 = Theme.TabInactive,
			Size = UDim2.new(0, 92, 1, 0), AutoButtonColor = false, LayoutOrder = #tabs + 1, ZIndex = 13,
		})
		addCorner(btn, 6)
		local tab = { Button = btn, Page = tabPage }

		local function selectTab()
			for _, t in ipairs(tabs) do
				t.Page.Visible = false
				t.Button.BackgroundColor3 = Theme.TabInactive
				t.Button.TextColor3 = Theme.TabTextDim
			end
			body.Visible = (tabName:lower() == "raid")
			tabPage.Visible = true
			btn.BackgroundColor3 = Theme.TabActive
			btn.TextColor3 = Theme.TabTextOn
			closeAllDropdowns()
		end
		btn.MouseButton1Click:Connect(selectTab)
		btn.MouseEnter:Connect(function()
			if not tabPage.Visible then tween(btn, TweenInfo.new(0.12), { BackgroundColor3 = Color3.fromRGB(42, 42, 48) }) end
		end)
		btn.MouseLeave:Connect(function()
			if not tabPage.Visible then tween(btn, TweenInfo.new(0.12), { BackgroundColor3 = Theme.TabInactive }) end
		end)

		table.insert(tabs, tab)
		if #tabs == 1 then selectTab() end

		function tab:CreateSection(sectionName)
			local sec = inst("Frame", {
				Parent = tabPage, Size = UDim2.new(1, 0, 0, 0), BackgroundColor3 = Theme.SectionBg,
				AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = #tabs, ZIndex = 13,
			})
			addCorner(sec, 10); addStroke(sec, Theme.CardStroke, 1, 0.4)
			inst("UIListLayout", { Parent = sec, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder })
			inst("UIPadding", { Parent = sec, PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) })
			inst("TextLabel", {
				Parent = sec, Text = sectionName, Font = Enum.Font.GothamBold, TextSize = 12,
				TextColor3 = Theme.Text, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18),
				TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 0, ZIndex = 14,
			})

			local section = {}
			local order = 0
			local function nextOrder() order = order + 1; return order end

			function section:CreateToggle(cfg)
				cfg = cfg or {}
				local row = inst("Frame", {
					Parent = sec, Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = Theme.CardBg,
					LayoutOrder = nextOrder(), ZIndex = 14,
				})
				addCorner(row, 8)
				inst("TextLabel", {
					Parent = row, Text = cfg.Name or "Toggle", Font = Enum.Font.Gotham, TextSize = 12,
					TextColor3 = Theme.Text, BackgroundTransparency = 1, Size = UDim2.new(1, -64, 1, 0),
					Position = UDim2.new(0, 12, 0, 0), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 15,
				})
				local sw = buildLiquidGlassSwitch(row, UDim2.fromOffset(46, 24), function(v)
					if cfg.Callback then pcall(cfg.Callback, v) end
				end, cfg.Default or false)
				sw.Frame.Position = UDim2.new(1, -56, 0.5, -12); sw.Frame.ZIndex = 15
				row.MouseEnter:Connect(function() tween(row, TweenInfo.new(0.1), { BackgroundColor3 = Theme.CardHover }) end)
				row.MouseLeave:Connect(function() tween(row, TweenInfo.new(0.1), { BackgroundColor3 = Theme.CardBg }) end)
				return { Set = sw.Set, Get = sw.Get }
			end

			function section:CreateButton(cfg)
				cfg = cfg or {}
				local btn = inst("TextButton", {
					Parent = sec, Text = cfg.Name or "Button", Font = Enum.Font.GothamMedium, TextSize = 12,
					TextColor3 = Theme.Text, BackgroundColor3 = Theme.CardBg, Size = UDim2.new(1, 0, 0, 34),
					AutoButtonColor = false, LayoutOrder = nextOrder(), ZIndex = 14,
				})
				addCorner(btn, 8); addStroke(btn, Theme.CardStroke, 1, 0.4)
				btn.MouseEnter:Connect(function() tween(btn, TweenInfo.new(0.12), { BackgroundColor3 = Theme.CardHover }) end)
				btn.MouseLeave:Connect(function() tween(btn, TweenInfo.new(0.12), { BackgroundColor3 = Theme.CardBg }) end)
				btn.MouseButton1Click:Connect(function() if cfg.Callback then pcall(cfg.Callback) end end)
				return { Button = btn }
			end

			function section:CreateDropdown(cfg)
				cfg = cfg or {}
				local options = {}; for i, v in ipairs(cfg.Options or {}) do options[i] = v end
				local current = cfg.Default or options[1] or ""
				local isOpen = false

				local row = inst("Frame", {
					Parent = sec, Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = Theme.CardBg,
					LayoutOrder = nextOrder(), ZIndex = 14,
				})
				addCorner(row, 8)

				local label = inst("TextButton", {
					Parent = row, Text = "  " .. (cfg.Name or "Dropdown") .. ":  " .. tostring(current),
					Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = Theme.Text,
					BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, 0),
					TextXAlignment = Enum.TextXAlignment.Left, AutoButtonColor = false, ZIndex = 16,
				})
				local arrow = inst("TextLabel", {
					Parent = row, Text = "v", Font = Enum.Font.GothamBold, TextSize = 10,
					TextColor3 = Theme.TextDim, BackgroundTransparency = 1,
					Size = UDim2.fromOffset(20, 34), Position = UDim2.new(1, -24, 0, 0),
					ZIndex = 15, Active = false,
				})

				local api = {}
				local closeFn = function()
					isOpen = false; arrow.Text = "v"
					local l = overlay:FindFirstChild("DropdownList"); if l then l:Destroy() end
					local b = overlay:FindFirstChild("Backdrop"); if b then b.Visible = false end
				end
				table.insert(openDropdowns, closeFn)

				local function buildList()
					local oldList = overlay:FindFirstChild("DropdownList"); if oldList then oldList:Destroy() end
					local bd = overlay:FindFirstChild("Backdrop"); if bd then bd.Visible = true; bd.ZIndex = 501 end
					local maxShow = math.min(#options, 7)
					local itemH = 26
					local listH = maxShow * itemH + 10
					local viewportY = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.Y or 720
					local absPos = row.AbsolutePosition
					local absSize = row.AbsoluteSize
					local yPos = absPos.Y + absSize.Y + 4
					if yPos + listH > viewportY - 8 then yPos = absPos.Y - listH - 4 end

					local list = inst("Frame", {
						Name = "DropdownList", Parent = overlay,
						Position = UDim2.fromOffset(absPos.X, yPos),
						Size = UDim2.new(0, absSize.X, 0, listH),
						BackgroundColor3 = Theme.HeaderBg, BorderSizePixel = 0,
						ZIndex = 520, ClipsDescendants = true,
					})
					addCorner(list, 10); addStroke(list, Theme.WindowStroke, 1, 0.3)

					local scroll = inst("ScrollingFrame", {
						Parent = list, Size = UDim2.new(1, -6, 1, -8), Position = UDim2.new(0, 3, 0, 4),
						BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(0, 0, 0, 0),
						AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3,
						ScrollBarImageColor3 = Theme.TabActive, ZIndex = 521,
					})
					inst("UIListLayout", { Parent = scroll, Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder })
					for i, opt in ipairs(options) do
						local obtn = inst("TextButton", {
							Parent = scroll, Text = "  " .. tostring(opt), Font = Enum.Font.Gotham, TextSize = 12,
							TextColor3 = Theme.Text, BackgroundColor3 = Theme.CardBg,
							Size = UDim2.new(1, 0, 0, itemH - 2), AutoButtonColor = false,
							TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = i, ZIndex = 522,
						})
						addCorner(obtn, 5)
						obtn.MouseEnter:Connect(function() tween(obtn, TweenInfo.new(0.1), { BackgroundColor3 = Theme.TabActive }) end)
						obtn.MouseLeave:Connect(function() tween(obtn, TweenInfo.new(0.1), { BackgroundColor3 = Theme.CardBg }) end)
						obtn.MouseButton1Click:Connect(function()
							current = opt
							label.Text = "  " .. (cfg.Name or "Dropdown") .. ":  " .. tostring(current)
							closeFn()
							if cfg.Callback then pcall(cfg.Callback, current) end
						end)
					end
				end

				label.MouseButton1Click:Connect(function()
					if isOpen then closeFn(); return end
					closeAllDropdowns()
					isOpen = true; arrow.Text = "^"
					if cfg.OnOpen then
						local ok, newOpts, newDefault = pcall(cfg.OnOpen, api)
						if ok and type(newOpts) == "table" then
							options = newOpts
							if newDefault ~= nil then
								current = newDefault
								label.Text = "  " .. (cfg.Name or "Dropdown") .. ":  " .. tostring(current)
							end
						end
					end
					buildList()
				end)

				function api:Refresh(newOptions, newDefault)
					options = newOptions or options
					if newDefault ~= nil then current = newDefault end
					label.Text = "  " .. (cfg.Name or "Dropdown") .. ":  " .. tostring(current)
					if isOpen then buildList() end
				end
				function api:Get() return current end
				function api:Set(v)
					current = v
					label.Text = "  " .. (cfg.Name or "Dropdown") .. ":  " .. tostring(current)
				end
				return api
			end

			function section:CreateLabel(cfg)
				cfg = cfg or {}
				local lbl = inst("TextLabel", {
					Parent = sec, Text = cfg.Text or "", Font = Enum.Font.Gotham, TextSize = 11,
					TextColor3 = Theme.TextDim, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0),
					AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = nextOrder(), ZIndex = 14,
				})
				return { Label = lbl, Set = function(self, t) lbl.Text = t end }
			end

			return section
		end

		return tab
	end

	function window:AddModeToggle(name, defaultOn, callback)
		local row = inst("Frame", {
			Parent = modesScroll, Size = UDim2.new(1, -6, 0, 34), BackgroundColor3 = Theme.CardBg,
			BorderSizePixel = 0, LayoutOrder = #modesScroll:GetChildren() + 1, ZIndex = 14,
		})
		addCorner(row, 8)
		inst("TextLabel", {
			Parent = row, Text = name, Font = Enum.Font.Gotham, TextSize = 11,
			TextColor3 = Theme.Text, BackgroundTransparency = 1, Size = UDim2.new(1, -60, 1, 0),
			Position = UDim2.new(0, 10, 0, 0), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 15,
		})
		local sw = buildLiquidGlassSwitch(row, UDim2.fromOffset(42, 22), callback, defaultOn)
		sw.Frame.Position = UDim2.new(1, -52, 0.5, -11); sw.Frame.ZIndex = 15
		row.MouseEnter:Connect(function() tween(row, TweenInfo.new(0.1), { BackgroundColor3 = Theme.CardHover }) end)
		row.MouseLeave:Connect(function() tween(row, TweenInfo.new(0.1), { BackgroundColor3 = Theme.CardBg }) end)
		window.ModeToggles[name] = sw
		return sw
	end

	return window
end

-- ================= STATE / LOGIC =================
local State = {
	AutoRaid=false, AutoBuyChip=false, AutoStartRaid=false, AutoAwakening=false,
	AutoUnstore=false, AutoHaki=true, DestroyLava=true,
	SelectChip="Flame", SelectWeapon="Auto: Melee",
	RaidMobRadius=350, FollowHeight=45, OrbitRadius=20,
	IslandHeight=120, AttackRange=80, IslandIndex=1, KillAura=false,
	OrbitOn=true, KillAuraRange=2000, IslandTweenSpeed=600,
}
local Window
local toggleAutoBuy, toggleAutoStart, toggleAutoRaid

local Cache = {
	islands = {}, islandsRefreshed = 0,
	summon = nil, npc = nil, enemies = nil,
	mob = nil, mobCheckAt = 0, island = 1, lastOrbitEnemy = nil, lastLavaScan = 0,
}

local function refreshIslands()
	local now = os.clock()
	if now - Cache.islandsRefreshed < 5 then return end
	Cache.islandsRefreshed = now
	local wo = Workspace:FindFirstChild("_WorldOrigin")
	local locs = wo and wo:FindFirstChild("Locations")
	if locs then for i = 1, 5 do Cache.islands[i] = locs:FindFirstChild("Island " .. i) end end
	if not Cache.enemies then Cache.enemies = Workspace:FindFirstChild("Enemies") end
end

local function getBackpackTools()
	local list = { "Auto: Melee", "Auto: Sword", "Auto: Gun", "Auto: Blox Fruit" }
	local seen = {}
	local function collect(c)
		if not c then return end
		for _, ch in ipairs(c:GetChildren()) do
			if ch:IsA("Tool") then
				local tip = (ch.ToolTip ~= "") and (" [" .. ch.ToolTip .. "]") or ""
				local lbl = ch.Name .. tip
				if not seen[lbl] then seen[lbl] = true; list[#list+1] = lbl end
			end
		end
	end
	collect(LocalPlayer:FindFirstChild("Backpack")); collect(LocalPlayer.Character)
	return list
end

local function getCFrameOf(obj)
	if not obj then return nil end
	if obj:IsA("BasePart") then return obj.CFrame end
	if obj:IsA("Model") then
		for _, n in ipairs({"HumanoidRootPart","Head","UpperTorso","Torso","Main","Root","Center"}) do
			local p = obj:FindFirstChild(n, true)
			if p and p:IsA("BasePart") then return p.CFrame end
		end
		if obj.PrimaryPart then return obj.PrimaryPart.CFrame end
		for _, ch in ipairs(obj:GetDescendants()) do if ch:IsA("BasePart") then return ch.CFrame end end
		return nil
	end
	if obj:IsA("Folder") then
		for _, ch in ipairs(obj:GetDescendants()) do if ch:IsA("BasePart") then return ch.CFrame end end
	end
	return nil
end

local function checkMobInRaid()
	local now = os.clock()
	if now - Cache.mobCheckAt < 0.3 then return Cache.mob end
	Cache.mobCheckAt = now
	local char = LocalPlayer.Character; if not char then Cache.mob = nil; return nil end
	local hrp = char:FindFirstChild("HumanoidRootPart"); if not hrp then Cache.mob = nil; return nil end
	refreshIslands()
	local enemies = Cache.enemies or Workspace:FindFirstChild("Enemies"); if not enemies then Cache.mob = nil; return nil end
	local best, bestD2 = nil, State.RaidMobRadius * State.RaidMobRadius
	local hp = hrp.Position
	for _, e in ipairs(enemies:GetChildren()) do
		if hasParts(e) and e.Humanoid.Health > 0 then
			local ep = e.HumanoidRootPart.Position
			local dx, dy, dz = ep.X-hp.X, ep.Y-hp.Y, ep.Z-hp.Z
			local d2 = dx*dx+dy*dy+dz*dz
			if d2 <= bestD2 then bestD2 = d2; best = e end
		end
	end
	Cache.mob = best; return best
end

local function isRaidRunning()
	local pg = LocalPlayer:FindFirstChild("PlayerGui")
	local main = pg and pg:FindFirstChild("Main")
	local hud = main and main:FindFirstChild("TopHUDList")
	local timer = hud and hud:FindFirstChild("RaidTimer")
	return timer and timer.Visible == true
end

local function checkBalo(name)
	return (LocalPlayer.Backpack and LocalPlayer.Backpack:FindFirstChild(name) ~= nil)
		or (LocalPlayer.Character and LocalPlayer.Character:FindFirstChild(name) ~= nil)
end

local function checkFruitInventory()
	local bp = LocalPlayer:FindFirstChild("Backpack")
	if bp then for _, c in ipairs(bp:GetChildren()) do if c.Name:lower():find("fruit") then return true end end end
	local ch = LocalPlayer.Character
	if ch then for _, c in ipairs(ch:GetChildren()) do if c:IsA("Tool") and c.Name:lower():find("fruit") then return true end end end
	return false
end

local function detectIsland()
	refreshIslands()
	local char = LocalPlayer.Character; if not char then return Cache.island end
	local hrp = char:FindFirstChild("HumanoidRootPart"); if not hrp then return Cache.island end
	local hp = hrp.Position
	for i = 5, 1, -1 do
		local isl = Cache.islands[i]
		if isl and isl:IsA("BasePart") and (isl.Position - hp).Magnitude <= 300 then
			Cache.island = i; return i
		end
	end
	return Cache.island
end

local function killAuraTick()
	if not State.KillAura then return end
	local enemies = Cache.enemies or Workspace:FindFirstChild("Enemies"); if not enemies then return end
	local char = LocalPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hp = hrp and hrp.Position or Vector3.zero
	local range2 = State.KillAuraRange * State.KillAuraRange
	for _, e in ipairs(enemies:GetChildren()) do
		if hasParts(e) and e.Humanoid.Health > 0 then
			local ehrp = e.HumanoidRootPart
			local ep = ehrp.Position
			local inRange = true
			if hrp then
				local dx, dy, dz = ep.X-hp.X, ep.Y-hp.Y, ep.Z-hp.Z
				inRange = (dx*dx+dy*dy+dz*dz) <= range2
			end
			if inRange then
				pcall(function()
					e.Humanoid.Health = 0
					e.Humanoid:ChangeState(14)
					if not e:GetAttribute("_KA_SET") then
						e:SetAttribute("_KA_SET", true)
						ehrp.CanCollide = false
						e.Humanoid.JumpPower = 0
						e.Humanoid.WalkSpeed = 0
						ehrp.Size = Vector3.new(50, 50, 50)
					end
				end)
			end
		end
	end
end

local function destroyLavaPass()
	local now = os.clock()
	if now - Cache.lastLavaScan < 5 then return end
	Cache.lastLavaScan = now
	local toDestroy = {}
	local function scan(root)
		for _, d in ipairs(root:GetDescendants()) do
			if d:IsA("BasePart") then
				local n = d.Name:lower()
				if n:find("lava") then toDestroy[#toDestroy+1] = d
				elseif d.BrickColor and (d.BrickColor == BrickColor.new("Bright red") or d.BrickColor == BrickColor.new("Neon orange")) then
					toDestroy[#toDestroy+1] = d
				end
			end
		end
	end
	scan(Workspace); scan(ReplicatedStorage)
	for i = 1, #toDestroy do
		local p = toDestroy[i]
		pcall(function() p.CanTouch = false; p.CanCollide = false; p:Destroy() end)
	end
end

local function findRaidSummon()
	if Cache.summon and Cache.summon.Parent then return Cache.summon end
	local map = Workspace:FindFirstChild("Map")
	if map then
		for _, path in ipairs({
			{"CircleIsland","RaidSummon2"},{"CircleIsland","RaidSummon"},
			{"Boat Castle","RaidSummon2"},{"Boat Castle","RaidSummon"},
			{"BoatCastle","RaidSummon2"},{"BoatCastle","RaidSummon"},
			{"Raids","RaidSummon2"},{"RaidIsland","RaidSummon2"},
			{"Jungle","RaidSummon2"},{"Jungle","RaidSummon"},
		}) do
			local a = map:FindFirstChild(path[1]); local b = a and a:FindFirstChild(path[2])
			if b then Cache.summon = b; return b end
		end
	end
	for _, name in ipairs({"RaidSummon2","RaidSummon"}) do
		local f = Workspace:FindFirstChild(name, true)
		if f then Cache.summon = f; return f end
	end
	return nil
end

local function getSummonButtonPart(s)
	if not s then return nil end
	local b = s:FindFirstChild("Button")
	if b then local m = b:FindFirstChild("Main"); if m then return m end; if b:IsA("BasePart") then return b end end
	return nil
end

local function getSummonClickDetector(s)
	if not s then return nil end
	local b = s:FindFirstChild("Button")
	if b then local m = b:FindFirstChild("Main"); if m then local cd = m:FindFirstChild("ClickDetector"); if cd then return cd end end end
	for _, d in ipairs(s:GetDescendants()) do if d:IsA("ClickDetector") then return d end end
	return nil
end

local function findRaidNpc()
	if Cache.npc and Cache.npc.Parent then return Cache.npc end
	local summon = findRaidSummon()
	local scf = getCFrameOf(summon); local spos = scf and scf.Position or nil
	local candidates, seen = {}, {}
	local function add(o)
		if o and not seen[o] and (o:IsA("Model") or o:IsA("BasePart") or o:IsA("Folder")) then
			local cf = getCFrameOf(o)
			if cf and cf.Position.Magnitude > 5 then seen[o] = true; candidates[#candidates+1] = o end
		end
	end
	local map = Workspace:FindFirstChild("Map")
	if map then
		for _, d in ipairs(map:GetDescendants()) do
			if d:IsA("Model") or d:IsA("BasePart") then
				local l = d.Name:lower()
				if l:find("chip") or (l:find("raid") and (l:find("npc") or l:find("dealer") or l:find("master") or l:find("merchant") or l:find("shop") or l:find("guy"))) then
					if l ~= "raidsummon" and l ~= "raidsummon2" and l ~= "button" then add(d) end
				end
			end
		end
	end
	if spos then
		for _, d in ipairs(Workspace:GetDescendants()) do
			if d:IsA("Model") then
				local cf = getCFrameOf(d)
				if cf and (cf.Position - spos).Magnitude <= 250 then
					if d:FindFirstChildOfClass("Humanoid") or d:FindFirstChildWhichIsA("ClickDetector", true) or d:FindFirstChildWhichIsA("ProximityPrompt", true) then
						if d ~= summon and not d.Name:lower():find("dummy") and not d.Name:lower():find("player") then add(d) end
					end
				end
			end
		end
	end
	if #candidates == 0 then return nil end
	local best, bestScore = nil, -math.huge
	for _, c in ipairs(candidates) do
		local cf = getCFrameOf(c); local l = c.Name:lower(); local sc = 0
		if l:find("chip") or l:find("raid") then sc = sc + 1000 end
		if spos and cf then sc = sc - (cf.Position - spos).Magnitude * 0.1 end
		if sc > bestScore then bestScore = sc; best = c end
	end
	Cache.npc = best or candidates[1]; return Cache.npc
end

local function tryBuyChipRemotes(chipName)
	pcall(function() invoke("RaidsNpc","Select",chipName) end); task.wait(0.5)
	if checkBalo("Special Microchip") then return true end
	pcall(function() invoke("RaidsNpc","Buy",chipName) end); task.wait(0.5)
	if checkBalo("Special Microchip") then return true end
	pcall(function() invoke("RaidsNpc","Select",chipName); task.wait(0.1); invoke("RaidsNpc","Buy") end); task.wait(0.5)
	if checkBalo("Special Microchip") then return true end
	pcall(function() invoke("RaidsNpc","BuyChip",chipName) end); task.wait(0.5)
	return checkBalo("Special Microchip")
end

local function buyChipFlow()
	if checkBalo("Special Microchip") then return true end
	local npc = findRaidNpc()
	if npc then
		local cf = getCFrameOf(npc)
		if cf then getgenv().PlayMove(cf * CFrame.new(0,3,3)); task.wait(0.3) end
	end
	return tryBuyChipRemotes(State.SelectChip)
end

local function startRaidFlow()
	local s = findRaidSummon(); if not s then return false end
	local bp = getSummonButtonPart(s); local cf = getCFrameOf(bp or s)
	if cf then getgenv().PlayMove(cf * CFrame.new(0,3,0)); task.wait(0.3) end
	local cd = getSummonClickDetector(s)
	if cd then fireclickdetector(cd); task.wait(1); return isRaidRunning() end
	return false
end

local function isFruitUnder1M(item)
	if item.Price and tonumber(item.Price) then return tonumber(item.Price) <= 1000000 end
	local p = FRUIT_PRICES[item.Name]; if p then return p <= 1000000 end
	local r = item.Rarity
	if type(r) == "number" then return r <= 2 end
	if type(r) == "string" then local l = r:lower(); return l:find("common") ~= nil or l:find("uncommon") ~= nil end
	return false
end

local function cleanup()
	pcall(function()
		Cache.lastOrbitEnemy = nil
		if getgenv().StopOrbit then getgenv().StopOrbit() end
		if getgenv().Tween then getgenv().Tween.alive = false end
		local c = LocalPlayer.Character
		if c then
			local h = c:FindFirstChildOfClass("Humanoid"); if h then h.PlatformStand = false end
			local hrp = c:FindFirstChild("HumanoidRootPart")
			if hrp then hrp.Velocity = Vector3.zero; hrp.AssemblyLinearVelocity = Vector3.zero end
		end
	end)
end
_G.HaikyuuRaidCleanup = cleanup

-- ================= LOOPS =================
task.spawn(function()
	while task.wait(1) do
		pcall(function()
			if State.AutoAwakening then invoke("Awakener","Awaken") end
			if State.AutoUnstore and not checkFruitInventory() then
				local inv = invoke("getInventory")
				if type(inv) == "table" then
					for _, item in ipairs(inv) do
						if item.Type == "Blox Fruit" and not checkFruitInventory() and isFruitUnder1M(item) then
							invoke("LoadFruit", item.Name); task.wait(1.5); break
						end
					end
				end
			end
		end)
	end
end)

task.spawn(function()
	local busy = false
	while task.wait(1) do
		pcall(function()
			if State.AutoBuyChip and not checkBalo("Special Microchip") and not isRaidRunning() and not busy then
				busy = true; buyChipFlow(); busy = false
			end
		end)
	end
end)

task.spawn(function()
	local busy = false
	while task.wait(1) do
		pcall(function()
			if State.AutoStartRaid and not isRaidRunning() and checkBalo("Special Microchip") and not busy then
				busy = true; startRaidFlow(); busy = false
			end
		end)
	end
end)

task.spawn(function()
	while task.wait(0.2) do
		pcall(function()
			if State.AutoRaid and isRaidRunning() then
				State.KillAura = (detectIsland() == 5)
			else State.KillAura = false end
			if State.KillAura then killAuraTick() end
		end)
	end
end)

task.spawn(function()
	while task.wait(1) do if State.DestroyLava then pcall(destroyLavaPass) end end
end)

task.spawn(function()
	while task.wait(0.10) do
		pcall(function()
			if not State.AutoRaid or not isRaidRunning() then return end
			if detectIsland() == 5 then return end
			local mob = Cache.mob
			if mob and hasParts(mob) and mob.Humanoid.Health > 0 then getgenv().doM1(State.AttackRange) end
		end)
	end
end)

task.spawn(function()
	while task.wait(0.25) do
		pcall(function()
			if not State.AutoRaid then
				if getgenv().StopOrbit then getgenv().StopOrbit() end
				Cache.lastOrbitEnemy = nil
				if Window then Window:SetStatus("Idle", false) end
				return
			end
			if not isRaidRunning() then
				if getgenv().StopOrbit then getgenv().StopOrbit() end
				Cache.lastOrbitEnemy = nil
				if Window then Window:SetStatus("Auto Raid", true) end
				return
			end
			if Window then Window:SetStatus("Raiding", true) end

			if detectIsland() == 5 then
				if getgenv().StopOrbit then getgenv().StopOrbit() end
				Cache.lastOrbitEnemy = nil
				return
			end

			local mob = checkMobInRaid()
			if mob then
				getgenv().equipWeapon(State.SelectWeapon)
				getgenv().autoHaki()
				if State.OrbitOn then
					if Cache.lastOrbitEnemy ~= mob then
						getgenv().OrbitEnemy(mob, State.FollowHeight, State.OrbitRadius)
						Cache.lastOrbitEnemy = mob
					end
				else
					getgenv().PlayMove(mob.HumanoidRootPart.CFrame * CFrame.new(0, State.FollowHeight, 0), 180)
					Cache.lastOrbitEnemy = nil
				end
			else
				Cache.lastOrbitEnemy = nil
				refreshIslands()
				for i = 5, 1, -1 do
					local isl = Cache.islands[i]
					if isl and isl:IsA("BasePart") then
						getgenv().PlayMove(isl.CFrame * CFrame.new(0, State.IslandHeight, 100), State.IslandTweenSpeed)
						break
					end
				end
			end
		end)
	end
end)

LocalPlayer.Idled:Connect(function()
	VirtualUser:Button2Down(Vector2.new(0,0), workspace.CurrentCamera.CFrame)
	task.wait(300)
	VirtualUser:Button2Up(Vector2.new(0,0), workspace.CurrentCamera.CFrame)
end)

LocalPlayer.CharacterAdded:Connect(function() task.wait(1); cleanup() end)

-- ================= BUILD UI =================
Window = createWindow("Haikyuu Raid", 660, 440)
Window:SetStatus("Idle", false)
Window.ScreenGui.Destroying:Connect(cleanup)

Window:CreateTab("Raid")
Window.AddModeToggle("Auto Raid", false, function(v) State.AutoRaid = v; if not v then cleanup() end end)
Window.AddModeToggle("Auto Buy Chip", false, function(v) State.AutoBuyChip = v end)
Window.AddModeToggle("Auto Start Raid", false, function(v) State.AutoStartRaid = v end)
Window.AddModeToggle("Destroy Lava", true, function(v) State.DestroyLava = v end)
Window.AddModeToggle("Orbit quanh quái", true, function(v) State.OrbitOn = v end)
Window.AddModeToggle("Auto Awakening", false, function(v) State.AutoAwakening = v end)
Window.AddModeToggle("Auto Unstore <=1M", false, function(v) State.AutoUnstore = v end)

toggleAutoRaid = { Set = function(self, v) State.AutoRaid = v; if not v then cleanup() end end }
toggleAutoBuy = { Set = function(self, v) State.AutoBuyChip = v end }
toggleAutoStart = { Set = function(self, v) State.AutoStartRaid = v end }

local ConfigTab = Window:CreateTab("Settings")
local combatSec = ConfigTab:CreateSection("Weapon & Combat")
local weaponDropdown = combatSec:CreateDropdown({
	Name = "Weapon", Options = { "Auto: Melee", "Auto: Sword", "Auto: Gun", "Auto: Blox Fruit" },
	Default = State.SelectWeapon, Callback = function(v) State.SelectWeapon = v end,
	OnOpen = function() return getBackpackTools(), State.SelectWeapon end,
})
combatSec:CreateButton({ Name = "Refresh Backpack Weapons", Callback = function() weaponDropdown:Refresh(getBackpackTools(), State.SelectWeapon) end })
combatSec:CreateToggle({ Name = "Auto Haki (Buso)", Default = true, Callback = function(v) State.AutoHaki = v; if getgenv().setAutoHaki then getgenv().setAutoHaki(v) end end })

local manualSec = ConfigTab:CreateSection("Manual & Debug")
manualSec:CreateButton({
	Name = "Force Start Raid",
	Callback = function()
		local s = findRaidSummon(); if not s then return end
		local bp = getSummonButtonPart(s); local cf = getCFrameOf(bp or s)
		if cf then getgenv().PlayMove(cf * CFrame.new(0,3,0)); task.wait(0.3) end
		local cd = getSummonClickDetector(s); if cd then fireclickdetector(cd) end
	end,
})
manualSec:CreateButton({
	Name = "Test Find NPC",
	Callback = function()
		local npc = findRaidNpc()
		print("[Raid] NPC:", npc and npc:GetFullName() or "nil")
		if npc then local cf = getCFrameOf(npc); print("[Raid] pos:", cf and tostring(cf.Position) or "nil") end
	end,
})
manualSec:CreateButton({
	Name = "Destroy Lava Now",
	Callback = function() Cache.lastLavaScan = 0; destroyLavaPass(); print("[Raid] Lava destroyed") end,
})
for i = 1, 5 do
	manualSec:CreateButton({
		Name = "Teleport Island " .. i,
		Callback = function()
			refreshIslands()
			local isl = Cache.islands[i]
			if isl then getgenv().PlayMove(isl.CFrame * CFrame.new(0, State.IslandHeight, 100), State.IslandTweenSpeed) end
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
		cleanup()
		print("[Raid] Forced stop.")
	end,
})
cfgSec:CreateLabel({ Text = "v20: UI gộp trong file raid. Fragments live, Fruits > 1M, Liquid Glass toggle. PlayMove 600 đảo / 180 gần quái, Orbit mượt, KillAura 2000 ở Island 5, Destroy Lava bật mặc định." })

print("[Haikyuu-raid] v20 loaded | PlaceId: " .. tostring(game.PlaceId))
