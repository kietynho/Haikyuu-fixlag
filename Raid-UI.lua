--[[
========================================================
    Raid-UI.lua — v5 (macOS + resize grip + full close + Fragment + Fruit > 1M + Liquid Glass)
    API:
      UI:CreateWindow({Title, Width, Height})
      Window:CreateTab(name)
      Tab:CreateSection(name)
      Section:CreateToggle / CreateButton / CreateDropdown / CreateLabel
      Window:AddModeToggle(name, defaultOn, callback)
      Window:SetStatus(text, active)
      Window:SetMinimized(bool)
========================================================
]]

local TweenService      = game:GetService("TweenService")
local UserInputService  = game:GetService("UserInputService")
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Library = {}
Library.__index = Library

local Theme = {
	WindowBg       = Color3.fromRGB(18, 18, 20),
	WindowStroke   = Color3.fromRGB(52, 52, 56),
	HeaderBg       = Color3.fromRGB(24, 24, 27),
	TabInactive    = Color3.fromRGB(30, 30, 34),
	TabActive      = Color3.fromRGB(58, 58, 64),
	TabTextDim     = Color3.fromRGB(160, 160, 168),
	TabTextOn      = Color3.fromRGB(255, 255, 255),
	CardBg         = Color3.fromRGB(28, 28, 32),
	CardHover      = Color3.fromRGB(38, 38, 44),
	CardStroke     = Color3.fromRGB(48, 48, 54),
	SectionBg      = Color3.fromRGB(22, 22, 25),
	Text           = Color3.fromRGB(242, 242, 245),
	TextDim        = Color3.fromRGB(150, 150, 158),
	AccentGreen    = Color3.fromRGB(48, 209, 88),
	AccentRed      = Color3.fromRGB(255, 69, 58),
	AccentYellow   = Color3.fromRGB(255, 214, 10),
	AccentBlue     = Color3.fromRGB(90, 200, 255),
	AccentPurple   = Color3.fromRGB(175, 82, 222),
	RarityMythic   = Color3.fromRGB(255, 90, 90),
	RarityLegend   = Color3.fromRGB(210, 120, 255),
	RarityRare     = Color3.fromRGB(120, 170, 255),
	RarityUncommon = Color3.fromRGB(140, 220, 140),
}

local FRUIT_PRICES = {
	Rocket=5000, Spin=3000, Chop=30000, Spring=60000, Bomb=80000,
	Smoke=100000, Spike=180000, Flame=250000, Ice=350000, Sand=420000,
	Dark=500000, Diamond=600000, Light=650000, Rubber=750000, Barrier=800000,
	Magma=850000, Door=950000, Quake=1000000,
	Buddha=1200000, Love=1300000, Spider=1500000, Sound=1700000, Phoenix=1800000,
	Portal=1900000, Rumble=2100000, Paw=2300000, Gravity=2500000, Mammoth=2700000,
	["T-Rex"]=2700000, Dough=2800000, Shadow=2900000, Venom=3000000, Control=3200000,
	Spirit=3400000, Dragon=3500000, Leopard=5000000, Kitsune=8000000,
}

local function getFruitPrice(item)
	if item and item.Price and tonumber(item.Price) then return tonumber(item.Price) end
	if item and item.Name and FRUIT_PRICES[item.Name] then return FRUIT_PRICES[item.Name] end
	return 0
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
	for k, v in pairs(props or {}) do
		pcall(function() o[k] = v end)
	end
	return o
end

local function addCorner(obj, r)
	return inst("UICorner", { Parent = obj, CornerRadius = UDim.new(0, r or 10) })
end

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
	local s = addStroke(obj, Color3.fromRGB(255, 255, 255), thickness or 1, 0.1)
	return s, inst("UIGradient", {
		Parent = s,
		Color = ColorSequence.new(c1, c2),
		Rotation = rotation or 45,
	})
end

local function tween(obj, info, goal)
	local t = TweenService:Create(obj, info, goal)
	t:Play()
	return t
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
		if ok and cg then parent = cg else parent = Players.LocalPlayer:WaitForChild("PlayerGui") end
	end
	sg = inst("ScreenGui", {
		Name = "HaikyuuGalaxyUI",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = parent,
	})
	return sg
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
		Parent = parent,
		Size = size or UDim2.fromOffset(46, 24),
		BackgroundColor3 = Color3.fromRGB(60, 60, 68),
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	})
	addCorner(track, 999)

	local glass = inst("Frame", {
		Parent = track,
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = 0.85,
		BorderSizePixel = 0,
	})
	addCorner(glass, 999)

	inst("UIGradient", {
		Parent = glass,
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(200, 200, 255)),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.55),
			NumberSequenceKeypoint.new(0.5, 0.85),
			NumberSequenceKeypoint.new(1, 0.55),
		}),
		Rotation = 90,
	})

	local stroke = addGradientStroke(track, Color3.fromRGB(255, 255, 255), Color3.fromRGB(180, 200, 255), 1.2, 0)
	stroke.Transparency = 0.25

	local highlight = inst("Frame", {
		Parent = track,
		Size = UDim2.new(1, -8, 0.45, 0),
		Position = UDim2.new(0, 4, 0, 2),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = 0.7,
		BorderSizePixel = 0,
	})
	addCorner(highlight, 999)

	local knob = inst("Frame", {
		Parent = track,
		Size = UDim2.fromOffset(20, 20),
		Position = state and UDim2.new(1, -22, 0.5, -10) or UDim2.new(0, 2, 0.5, -10),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BorderSizePixel = 0,
	})
	addCorner(knob, 999)
	addStroke(knob, Color3.fromRGB(220, 220, 230), 1, 0.3)
	inst("UIGradient", {
		Parent = knob,
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(210, 210, 220)),
		Rotation = 90,
	})

	local function apply(v, silent)
		state = v
		local goalPos = v and UDim2.new(1, -22, 0.5, -10) or UDim2.new(0, 2, 0.5, -10)
		tween(track, TweenInfo.new(0.22), {
			BackgroundColor3 = v and Theme.AccentGreen or Color3.fromRGB(60, 60, 68),
			BackgroundTransparency = v and 0.25 or 0.35,
		})
		tween(knob, TweenInfo.new(0.22), { Position = goalPos })
		if not silent and onChanged then pcall(onChanged, v) end
	end

	local click = inst("TextButton", {
		Parent = track,
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 20,
	})
	click.MouseButton1Click:Connect(function() apply(not state) end)

	if state then apply(true, true) end
	return { Frame = track, Set = apply, Get = function() return state end }
end

function Library:CreateWindow(cfg)
	cfg = cfg or {}
	local title  = cfg.Title  or "Night Hub"
	local width  = cfg.Width  or 660
	local height = cfg.Height or 440

	local sg = getScreenGui()
	for _, oldName in ipairs({ "MainWindow", "DynamicIsland" }) do
		local old = sg:FindFirstChild(oldName)
		if old then old:Destroy() end
	end

	local overlay = sg:FindFirstChild("Overlay")
	if not overlay then
		overlay = inst("Frame", {
			Name = "Overlay",
			Parent = sg,
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = 500,
			Visible = true,
		})
		local backdrop = inst("TextButton", {
			Name = "Backdrop",
			Parent = overlay,
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Text = "",
			ZIndex = 501,
			Visible = false,
			AutoButtonColor = false,
		})
		backdrop.MouseButton1Click:Connect(function()
			backdrop.Visible = false
			local list = overlay:FindFirstChild("DropdownList")
			if list then list:Destroy() end
			if Library._CloseAllDropdowns then Library._CloseAllDropdowns() end
		end)
	end

	-- ===== DYNAMIC ISLAND =====
	local island = inst("Frame", {
		Name = "DynamicIsland",
		Parent = sg,
		Size = UDim2.fromOffset(240, 34),
		Position = UDim2.new(0.5, 0, 0, 12),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = Color3.fromRGB(14, 14, 16),
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 600,
		ClipsDescendants = true,
	})
	addCorner(island, 999)
	addStroke(island, Theme.WindowStroke, 1, 0.3)

	local islandDot = inst("Frame", {
		Parent = island,
		Size = UDim2.fromOffset(8, 8),
		Position = UDim2.new(0, 14, 0.5, -4),
		BackgroundColor3 = Theme.AccentGreen,
		BorderSizePixel = 0,
		ZIndex = 602,
	})
	addCorner(islandDot, 999)

	inst("TextLabel", {
		Parent = island,
		Text = title,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = Theme.Text,
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 110, 1, 0),
		Position = UDim2.new(0, 28, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 602,
	})

	local islandStatus = inst("TextLabel", {
		Parent = island,
		Text = "Idle",
		Font = Enum.Font.GothamMedium,
		TextSize = 11,
		TextColor3 = Theme.TextDim,
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 78, 1, 0),
		Position = UDim2.new(1, -82, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 602,
	})

	local expandBtn = inst("TextButton", {
		Parent = island,
		Text = "+",
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = Theme.AccentBlue,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(20, 20),
		Position = UDim2.new(1, -48, 0.5, -10),
		ZIndex = 603,
		AutoButtonColor = false,
	})

	-- ===== MAIN WINDOW =====
	local main = inst("Frame", {
		Name = "MainWindow",
		Parent = sg,
		Size = UDim2.fromOffset(width, height),
		Position = UDim2.new(0.5, -width / 2, 0.5, -height / 2),
		BackgroundColor3 = Theme.WindowBg,
		BorderSizePixel = 0,
		Active = true,
		ClipsDescendants = true,
		ZIndex = 10,
	})
	addCorner(main, 16)
	addStroke(main, Theme.WindowStroke, 1, 0.15)

	-- ===== HEADER =====
	local header = inst("Frame", {
		Parent = main,
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundColor3 = Theme.HeaderBg,
		BorderSizePixel = 0,
		ZIndex = 11,
	})
	addCorner(header, 16)
	inst("Frame", {
		Parent = header,
		Size = UDim2.new(1, 0, 0, 16),
		Position = UDim2.new(0, 0, 1, -16),
		BackgroundColor3 = Theme.HeaderBg,
		BorderSizePixel = 0,
		ZIndex = 11,
	})

	local window
	local function dotBtn(x, color, fn)
		local b = inst("TextButton", {
			Parent = header,
			Text = "",
			BackgroundColor3 = color,
			Size = UDim2.fromOffset(12, 12),
			Position = UDim2.new(0, x, 0.5, -6),
			AutoButtonColor = false,
			BorderSizePixel = 0,
			ZIndex = 13,
		})
		addCorner(b, 999)
		b.MouseButton1Click:Connect(fn)
		return b
	end

	dotBtn(14, Theme.AccentRed, function()
		-- full destroy: cleanup + xóa ScreenGui + clear getgenv
		pcall(function()
			if window and window.OnClose then window.OnClose() end
			if _G.HaikyuuRaidCleanup then _G.HaikyuuRaidCleanup() end
		end)
		sg:Destroy()
		getgenv().HaikyuuRaidUI = nil
	end)
	dotBtn(32, Theme.AccentYellow, function() if window then window:SetMinimized(true) end end)
	dotBtn(50, Theme.AccentGreen, function()
		main.Size = UDim2.fromOffset(math.floor(width * 1.25), math.floor(height * 1.25))
	end)

	inst("TextLabel", {
		Parent = header,
		Text = title,
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextColor3 = Theme.Text,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -80, 1, 0),
		Position = UDim2.new(0, 74, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 13,
	})

	local rightHint = inst("TextLabel", {
		Parent = header,
		Text = "",
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextColor3 = Theme.TextDim,
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 160, 1, 0),
		Position = UDim2.new(1, -170, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 13,
	})

	-- ===== TAB BAR =====
	local tabBar = inst("Frame", {
		Parent = main,
		Size = UDim2.new(1, -24, 0, 30),
		Position = UDim2.new(0, 12, 0, 50),
		BackgroundColor3 = Theme.TabInactive,
		BorderSizePixel = 0,
		ZIndex = 11,
	})
	addCorner(tabBar, 8)
	inst("UIListLayout", {
		Parent = tabBar,
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 4),
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	inst("UIPadding", {
		Parent = tabBar,
		PaddingLeft = UDim.new(0, 4),
		PaddingRight = UDim.new(0, 4),
		PaddingTop = UDim.new(0, 4),
		PaddingBottom = UDim.new(0, 4),
	})

	-- ===== BODY 2 CỘT =====
	local body = inst("Frame", {
		Parent = main,
		Size = UDim2.new(1, -24, 1, -92),
		Position = UDim2.new(0, 12, 0, 88),
		BackgroundTransparency = 1,
		ZIndex = 11,
	})

	-- ===== CỘT TRÁI =====
	local leftCol = inst("Frame", {
		Parent = body,
		Size = UDim2.new(0, 230, 1, 0),
		Position = UDim2.new(0, 0, 0, 0),
		BackgroundTransparency = 1,
		ZIndex = 12,
	})

	local fragCard = inst("Frame", {
		Parent = leftCol,
		Size = UDim2.new(1, 0, 0, 96),
		BackgroundColor3 = Theme.CardBg,
		BorderSizePixel = 0,
		ZIndex = 13,
	})
	addCorner(fragCard, 12)
	addStroke(fragCard, Theme.CardStroke, 1, 0.4)

	local fragValue = inst("TextLabel", {
		Parent = fragCard,
		Text = "0",
		Font = Enum.Font.GothamBold,
		TextSize = 32,
		TextColor3 = Theme.Text,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -24, 0, 44),
		Position = UDim2.new(0, 14, 0, 14),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 14,
	})

	inst("TextLabel", {
		Parent = fragCard,
		Text = "Fragments",
		Font = Enum.Font.Gotham,
		TextSize = 12,
		TextColor3 = Theme.TextDim,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -24, 0, 20),
		Position = UDim2.new(0, 14, 0, 62),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 14,
	})

	task.spawn(function()
		while task.wait(1.0) do
			pcall(function()
				local lp = Players.LocalPlayer
				local data = lp and lp:FindFirstChild("Data")
				local frag = data and data:FindFirstChild("Fragments")
				if frag and frag.Value then
					fragValue.Text = formatNumber(frag.Value)
				end
			end)
		end
	end)

	inst("TextLabel", {
		Parent = leftCol,
		Text = "Modes",
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = Theme.Text,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 18),
		Position = UDim2.new(0, 0, 0, 110),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 13,
	})

	local modesScroll = inst("ScrollingFrame", {
		Parent = leftCol,
		Size = UDim2.new(1, 0, 1, -140),
		Position = UDim2.new(0, 0, 0, 132),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = Theme.TabActive,
		ZIndex = 13,
	})
	inst("UIListLayout", {
		Parent = modesScroll,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})

	-- ===== CỘT PHẢI =====
	local rightCol = inst("Frame", {
		Parent = body,
		Size = UDim2.new(1, -240, 1, 0),
		Position = UDim2.new(0, 240, 0, 0),
		BackgroundTransparency = 1,
		ZIndex = 12,
	})

	inst("TextLabel", {
		Parent = rightCol,
		Text = "Fruits > 1,000,000",
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = Theme.Text,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 18),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 13,
	})

	local fruitsScroll = inst("ScrollingFrame", {
		Parent = rightCol,
		Size = UDim2.new(1, 0, 1, -24),
		Position = UDim2.new(0, 0, 0, 22),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = Theme.TabActive,
		ZIndex = 13,
	})
	inst("UIListLayout", {
		Parent = fruitsScroll,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})

	local function refreshFruits()
		pcall(function()
			for _, ch in ipairs(fruitsScroll:GetChildren()) do
				if ch:IsA("Frame") then ch:Destroy() end
			end

			local remotes = ReplicatedStorage:FindFirstChild("Remotes")
			local CommF = remotes and remotes:FindFirstChild("CommF_")
			local inv = nil
			if CommF then
				local ok, res = pcall(function() return CommF:InvokeServer("getInventory") end)
				if ok then inv = res end
			end

			local items = {}
			if type(inv) == "table" then
				for _, item in ipairs(inv) do
					if item.Type == "Blox Fruit" then
						local price = getFruitPrice(item)
						if price > 1000000 then
							items[#items + 1] = {
								name = item.Name,
								price = price,
								rarity = item.Rarity,
							}
						end
					end
				end
			end

			table.sort(items, function(a, b) return a.price > b.price end)

			for i, item in ipairs(items) do
				local card = inst("Frame", {
					Parent = fruitsScroll,
					Size = UDim2.new(1, -6, 0, 40),
					BackgroundColor3 = Theme.CardBg,
					BorderSizePixel = 0,
					LayoutOrder = i,
					ZIndex = 14,
				})
				addCorner(card, 8)

				local icon = inst("Frame", {
					Parent = card,
					Size = UDim2.fromOffset(30, 30),
					Position = UDim2.new(0, 6, 0.5, -15),
					BackgroundColor3 = getRarityColor(item.rarity),
					BorderSizePixel = 0,
					ZIndex = 15,
				})
				addCorner(icon, 6)

				inst("TextLabel", {
					Parent = card,
					Text = item.name,
					Font = Enum.Font.GothamMedium,
					TextSize = 12,
					TextColor3 = Theme.Text,
					BackgroundTransparency = 1,
					Size = UDim2.new(0, 120, 1, 0),
					Position = UDim2.new(0, 44, 0, 0),
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 15,
				})

				inst("TextLabel", {
					Parent = card,
					Text = formatNumber(item.price),
					Font = Enum.Font.Gotham,
					TextSize = 11,
					TextColor3 = Theme.TextDim,
					BackgroundTransparency = 1,
					Size = UDim2.new(0, 100, 1, 0),
					Position = UDim2.new(0, 170, 0, 0),
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 15,
				})

				inst("TextLabel", {
					Parent = card,
					Text = getRarityLabel(item.rarity),
					Font = Enum.Font.GothamMedium,
					TextSize = 11,
					TextColor3 = getRarityColor(item.rarity),
					BackgroundTransparency = 1,
					Size = UDim2.new(0, 90, 1, 0),
					Position = UDim2.new(1, -96, 0, 0),
					TextXAlignment = Enum.TextXAlignment.Right,
					ZIndex = 15,
				})
			end
		end)
	end

	task.spawn(function()
		refreshFruits()
		while task.wait(5) do refreshFruits() end
	end)

	-- ===== DRAG =====
	local dragging, dragStart, startPos
	header.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = main.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			main.Position = UDim2.new(
				startPos.X.Scale,
				startPos.X.Offset + delta.X,
				startPos.Y.Scale,
				startPos.Y.Offset + delta.Y
			)
		end
	end)

	-- ===== RESIZE HANDLE (bottom-right) =====
	local MIN_W, MIN_H = 420, 300
	local resizing = false
	local resizeStart, resizeSize

	local resizeGrip = inst("TextButton", {
		Name = "ResizeGrip",
		Parent = main,
		Size = UDim2.fromOffset(18, 18),
		Position = UDim2.new(1, -18, 1, -18),
		BackgroundColor3 = Color3.fromRGB(80, 80, 90),
		BackgroundTransparency = 0.35,
		Text = "",
		AutoButtonColor = false,
		BorderSizePixel = 0,
		ZIndex = 50,
	})
	addCorner(resizeGrip, 4)
	-- diagonal visual lines
	local line1 = inst("Frame", {
		Parent = resizeGrip,
		Size = UDim2.new(0, 10, 0, 1),
		Position = UDim2.new(1, -12, 1, -6),
		BackgroundColor3 = Color3.fromRGB(200, 200, 210),
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		ZIndex = 51,
		Rotation = -45,
	})
	local line2 = inst("Frame", {
		Parent = resizeGrip,
		Size = UDim2.new(0, 6, 0, 1),
		Position = UDim2.new(1, -9, 1, -4),
		BackgroundColor3 = Color3.fromRGB(200, 200, 210),
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		ZIndex = 51,
		Rotation = -45,
	})

	resizeGrip.MouseEnter:Connect(function()
		tween(resizeGrip, TweenInfo.new(0.12), { BackgroundTransparency = 0.1 })
	end)
	resizeGrip.MouseLeave:Connect(function()
		if not resizing then
			tween(resizeGrip, TweenInfo.new(0.12), { BackgroundTransparency = 0.35 })
		end
	end)

	resizeGrip.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			resizing = true
			resizeStart = input.Position
			resizeSize = main.AbsoluteSize
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					resizing = false
					tween(resizeGrip, TweenInfo.new(0.12), { BackgroundTransparency = 0.35 })
				end
			end)
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if resizing and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - resizeStart
			local newW = math.max(MIN_W, math.floor(resizeSize.X + delta.X))
			local newH = math.max(MIN_H, math.floor(resizeSize.Y + delta.Y))
			main.Size = UDim2.fromOffset(newW, newH)
			-- keep tracked width/height in sync for green maximize-ish
			width = newW
			height = newH
		end
	end)

	window = { Frame = main, ScreenGui = sg, ModeToggles = {} }

	function window:SetMinimized(minimized)
		main.Visible = not minimized
		island.Visible = minimized
		if minimized then
			local list = overlay:FindFirstChild("DropdownList")
			if list then list:Destroy() end
			local bd = overlay:FindFirstChild("Backdrop")
			if bd then bd.Visible = false end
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
	Library._CloseAllDropdowns = function()
		for _, closeFn in ipairs(openDropdowns) do pcall(closeFn) end
	end

	function window:CreateTab(tabName)
		local tabPage = inst("ScrollingFrame", {
			Parent = main,
			Size = UDim2.new(1, -24, 1, -92),
			Position = UDim2.new(0, 12, 0, 88),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			CanvasSize = UDim2.new(0, 0, 0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollBarThickness = 3,
			ScrollBarImageColor3 = Theme.TabActive,
			Visible = false,
			ZIndex = 12,
		})
		inst("UIListLayout", {
			Parent = tabPage,
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		})
		inst("UIPadding", {
			Parent = tabPage,
			PaddingRight = UDim.new(0, 8),
			PaddingBottom = UDim.new(0, 10),
		})

		local btn = inst("TextButton", {
			Parent = tabBar,
			Text = tabName,
			Font = Enum.Font.GothamMedium,
			TextSize = 12,
			TextColor3 = Theme.TabTextDim,
			BackgroundColor3 = Theme.TabInactive,
			Size = UDim2.new(0, 92, 1, 0),
			AutoButtonColor = false,
			LayoutOrder = #tabs + 1,
			ZIndex = 13,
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
			Library._CloseAllDropdowns()
		end

		btn.MouseButton1Click:Connect(selectTab)
		btn.MouseEnter:Connect(function()
			if not tabPage.Visible then
				tween(btn, TweenInfo.new(0.12), { BackgroundColor3 = Color3.fromRGB(42, 42, 48) })
			end
		end)
		btn.MouseLeave:Connect(function()
			if not tabPage.Visible then
				tween(btn, TweenInfo.new(0.12), { BackgroundColor3 = Theme.TabInactive })
			end
		end)

		table.insert(tabs, tab)
		if #tabs == 1 then selectTab() end

		function tab:CreateSection(sectionName)
			local sec = inst("Frame", {
				Parent = tabPage,
				Size = UDim2.new(1, 0, 0, 0),
				BackgroundColor3 = Theme.SectionBg,
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = #tabs,
				ZIndex = 13,
			})
			addCorner(sec, 10)
			addStroke(sec, Theme.CardStroke, 1, 0.4)
			inst("UIListLayout", {
				Parent = sec,
				Padding = UDim.new(0, 6),
				SortOrder = Enum.SortOrder.LayoutOrder,
			})
			inst("UIPadding", {
				Parent = sec,
				PaddingTop = UDim.new(0, 10),
				PaddingBottom = UDim.new(0, 10),
				PaddingLeft = UDim.new(0, 10),
				PaddingRight = UDim.new(0, 10),
			})

			inst("TextLabel", {
				Parent = sec,
				Text = sectionName,
				Font = Enum.Font.GothamBold,
				TextSize = 12,
				TextColor3 = Theme.Text,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 18),
				TextXAlignment = Enum.TextXAlignment.Left,
				LayoutOrder = 0,
				ZIndex = 14,
			})

			local section = {}
			local order = 0
			local function nextOrder() order = order + 1; return order end

			function section:CreateToggle(cfg)
				cfg = cfg or {}
				local row = inst("Frame", {
					Parent = sec,
					Size = UDim2.new(1, 0, 0, 36),
					BackgroundColor3 = Theme.CardBg,
					LayoutOrder = nextOrder(),
					ZIndex = 14,
				})
				addCorner(row, 8)

				inst("TextLabel", {
					Parent = row,
					Text = cfg.Name or "Toggle",
					Font = Enum.Font.Gotham,
					TextSize = 12,
					TextColor3 = Theme.Text,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, -64, 1, 0),
					Position = UDim2.new(0, 12, 0, 0),
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 15,
				})

				local sw = buildLiquidGlassSwitch(row, UDim2.fromOffset(46, 24), function(v)
					if cfg.Callback then pcall(cfg.Callback, v) end
				end, cfg.Default or false)
				sw.Frame.Position = UDim2.new(1, -56, 0.5, -12)
				sw.Frame.ZIndex = 15

				row.MouseEnter:Connect(function()
					tween(row, TweenInfo.new(0.1), { BackgroundColor3 = Theme.CardHover })
				end)
				row.MouseLeave:Connect(function()
					tween(row, TweenInfo.new(0.1), { BackgroundColor3 = Theme.CardBg })
				end)

				return { Set = sw.Set, Get = sw.Get }
			end

			function section:CreateButton(cfg)
				cfg = cfg or {}
				local btn = inst("TextButton", {
					Parent = sec,
					Text = cfg.Name or "Button",
					Font = Enum.Font.GothamMedium,
					TextSize = 12,
					TextColor3 = Theme.Text,
					BackgroundColor3 = Theme.CardBg,
					Size = UDim2.new(1, 0, 0, 34),
					AutoButtonColor = false,
					LayoutOrder = nextOrder(),
					ZIndex = 14,
				})
				addCorner(btn, 8)
				addStroke(btn, Theme.CardStroke, 1, 0.4)
				btn.MouseEnter:Connect(function()
					tween(btn, TweenInfo.new(0.12), { BackgroundColor3 = Theme.CardHover })
				end)
				btn.MouseLeave:Connect(function()
					tween(btn, TweenInfo.new(0.12), { BackgroundColor3 = Theme.CardBg })
				end)
				btn.MouseButton1Click:Connect(function()
					if cfg.Callback then pcall(cfg.Callback) end
				end)
				return { Button = btn }
			end

			function section:CreateDropdown(cfg)
				cfg = cfg or {}
				local options = {}
				for i, v in ipairs(cfg.Options or {}) do options[i] = v end
				local current = cfg.Default or options[1] or ""
				local isOpen = false

				local row = inst("Frame", {
					Parent = sec,
					Size = UDim2.new(1, 0, 0, 34),
					BackgroundColor3 = Theme.CardBg,
					LayoutOrder = nextOrder(),
					ZIndex = 14,
				})
				addCorner(row, 8)

				local label = inst("TextButton", {
					Parent = row,
					Text = "  " .. (cfg.Name or "Dropdown") .. ":  " .. tostring(current),
					Font = Enum.Font.Gotham,
					TextSize = 12,
					TextColor3 = Theme.Text,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 1, 0),
					TextXAlignment = Enum.TextXAlignment.Left,
					AutoButtonColor = false,
					ZIndex = 16,
				})
				local arrow = inst("TextLabel", {
					Parent = row,
					Text = "v",
					Font = Enum.Font.GothamBold,
					TextSize = 10,
					TextColor3 = Theme.TextDim,
					BackgroundTransparency = 1,
					Size = UDim2.fromOffset(20, 34),
					Position = UDim2.new(1, -24, 0, 0),
					ZIndex = 15,
					Active = false,
				})

				local api = {}
				local closeFn = function()
					isOpen = false
					arrow.Text = "v"
					local list = overlay:FindFirstChild("DropdownList")
					if list then list:Destroy() end
					local bd = overlay:FindFirstChild("Backdrop")
					if bd then bd.Visible = false end
				end
				table.insert(openDropdowns, closeFn)

				local function buildList()
					local oldList = overlay:FindFirstChild("DropdownList")
					if oldList then oldList:Destroy() end
					local bd = overlay:FindFirstChild("Backdrop")
					if bd then bd.Visible = true; bd.ZIndex = 501 end

					local maxShow = math.min(#options, 7)
					local itemH = 26
					local listH = maxShow * itemH + 10
					local viewportY = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.Y or 720
					local absPos = row.AbsolutePosition
					local absSize = row.AbsoluteSize
					local yPos = absPos.Y + absSize.Y + 4
					if yPos + listH > viewportY - 8 then yPos = absPos.Y - listH - 4 end

					local list = inst("Frame", {
						Name = "DropdownList",
						Parent = overlay,
						Position = UDim2.fromOffset(absPos.X, yPos),
						Size = UDim2.new(0, absSize.X, 0, listH),
						BackgroundColor3 = Theme.HeaderBg,
						BorderSizePixel = 0,
						ZIndex = 520,
						ClipsDescendants = true,
					})
					addCorner(list, 10)
					addStroke(list, Theme.WindowStroke, 1, 0.3)

					local scroll = inst("ScrollingFrame", {
						Parent = list,
						Size = UDim2.new(1, -6, 1, -8),
						Position = UDim2.new(0, 3, 0, 4),
						BackgroundTransparency = 1,
						BorderSizePixel = 0,
						CanvasSize = UDim2.new(0, 0, 0, 0),
						AutomaticCanvasSize = Enum.AutomaticSize.Y,
						ScrollBarThickness = 3,
						ScrollBarImageColor3 = Theme.TabActive,
						ZIndex = 521,
					})
					inst("UIListLayout", {
						Parent = scroll,
						Padding = UDim.new(0, 2),
						SortOrder = Enum.SortOrder.LayoutOrder,
					})

					for i, opt in ipairs(options) do
						local obtn = inst("TextButton", {
							Parent = scroll,
							Text = "  " .. tostring(opt),
							Font = Enum.Font.Gotham,
							TextSize = 12,
							TextColor3 = Theme.Text,
							BackgroundColor3 = Theme.CardBg,
							Size = UDim2.new(1, 0, 0, itemH - 2),
							AutoButtonColor = false,
							TextXAlignment = Enum.TextXAlignment.Left,
							LayoutOrder = i,
							ZIndex = 522,
						})
						addCorner(obtn, 5)
						obtn.MouseEnter:Connect(function()
							tween(obtn, TweenInfo.new(0.1), { BackgroundColor3 = Theme.TabActive })
						end)
						obtn.MouseLeave:Connect(function()
							tween(obtn, TweenInfo.new(0.1), { BackgroundColor3 = Theme.CardBg })
						end)
						obtn.MouseButton1Click:Connect(function()
							current = opt
							label.Text = "  " .. (cfg.Name or "Dropdown") .. ":  " .. tostring(current)
							closeFn()
							if cfg.Callback then pcall(cfg.Callback, current) end
						end)
					end
				end

				label.MouseButton1Click:Connect(function()
					if isOpen then
						closeFn()
						return
					end
					Library._CloseAllDropdowns()
					isOpen = true
					arrow.Text = "^"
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
					Parent = sec,
					Text = cfg.Text or "",
					Font = Enum.Font.Gotham,
					TextSize = 11,
					TextColor3 = Theme.TextDim,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Left,
					LayoutOrder = nextOrder(),
					ZIndex = 14,
				})
				return {
					Label = lbl,
					Set = function(self, t) lbl.Text = t end,
				}
			end

			return section
		end

		return tab
	end

	function window:AddModeToggle(toggleName, defaultOn, callback)
		local row = inst("Frame", {
			Parent = modesScroll,
			Size = UDim2.new(1, -6, 0, 34),
			BackgroundColor3 = Theme.CardBg,
			BorderSizePixel = 0,
			LayoutOrder = #modesScroll:GetChildren() + 1,
			ZIndex = 14,
		})
		addCorner(row, 8)

		local textLbl = inst("TextLabel", {
			Parent = row,
			Text = tostring(toggleName or "Mode"),
			Font = Enum.Font.Gotham,
			TextSize = 11,
			TextColor3 = Theme.Text,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -60, 1, 0),
			Position = UDim2.new(0, 10, 0, 0),
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 15,
		})

		local sw = buildLiquidGlassSwitch(row, UDim2.fromOffset(42, 22), callback, defaultOn)
		sw.Frame.Position = UDim2.new(1, -52, 0.5, -11)
		sw.Frame.ZIndex = 15

		row.MouseEnter:Connect(function()
			tween(row, TweenInfo.new(0.1), { BackgroundColor3 = Theme.CardHover })
		end)
		row.MouseLeave:Connect(function()
			tween(row, TweenInfo.new(0.1), { BackgroundColor3 = Theme.CardBg })
		end)

		window.ModeToggles[toggleName] = sw
		return sw
	end

	return window
end

getgenv().HaikyuuRaidUI = Library
return Library
