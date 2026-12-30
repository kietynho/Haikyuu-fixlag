--[[
========================================================
    Raid-UI.lua — Galaxy Theme UI Library (Fixed)
    - ScreenGui chuẩn (Sibling) → không bị nền che nút
    - Dropdown floating overlay, có scroll, tự lật lên
    - Dynamic Island khi thu nhỏ (top-center pill)
    - Không dùng unicode dễ lỗi font
========================================================
]]

local TweenService     = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Players          = game:GetService("Players")

local Library = {}
Library.__index = Library

local Theme = {
	Bg         = Color3.fromRGB(12, 8, 26),
	BgPanel    = Color3.fromRGB(20, 13, 40),
	BgSection  = Color3.fromRGB(27, 18, 52),
	BgInput    = Color3.fromRGB(36, 23, 66),
	BgHover    = Color3.fromRGB(50, 32, 86),
	Accent     = Color3.fromRGB(150, 85, 255),
	AccentPink = Color3.fromRGB(255, 90, 200),
	AccentCyan = Color3.fromRGB(85, 205, 255),
	Text       = Color3.fromRGB(242, 238, 255),
	TextDim    = Color3.fromRGB(165, 155, 200),
	Stroke     = Color3.fromRGB(95, 65, 155),
	Success    = Color3.fromRGB(110, 255, 175),
	Warn       = Color3.fromRGB(255, 190, 90),
}

local function inst(class, props)
	local o = Instance.new(class)
	for k, v in pairs(props or {}) do o[k] = v end
	return o
end

local function addCorner(obj, r)
	return inst("UICorner", { Parent = obj, CornerRadius = UDim.new(0, r or 8) })
end

local function addStroke(obj, color, thickness, trans)
	return inst("UIStroke", {
		Parent = obj,
		Color = color or Theme.Stroke,
		Thickness = thickness or 1,
		Transparency = trans or 0.35,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

local function addGradientStroke(obj, c1, c2, thickness)
	local s = addStroke(obj, Color3.fromRGB(255, 255, 255), thickness or 1.2, 0.15)
	return s, inst("UIGradient", {
		Parent = s,
		Color = ColorSequence.new(c1, c2),
		Rotation = 45,
	})
end

local function addGradient(obj, c1, c2, rot)
	return inst("UIGradient", {
		Parent = obj,
		Color = ColorSequence.new(c1, c2),
		Rotation = rot or 0,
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
	if gethui then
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

function Library:CreateWindow(cfg)
	cfg = cfg or {}
	local title  = cfg.Title or "Haikyuu Raid"
	local width  = cfg.Width  or 540
	local height = cfg.Height or 400

	local sg = getScreenGui()
	local old = sg:FindFirstChild("MainWindow")
	if old then old:Destroy() end
	local oldIsland = sg:FindFirstChild("DynamicIsland")
	if oldIsland then oldIsland:Destroy() end

	-- Overlay cho dropdown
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
		Size = UDim2.fromOffset(236, 34),
		Position = UDim2.new(0.5, 0, 0, 10),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = Color3.fromRGB(13, 9, 28),
		BackgroundTransparency = 0.06,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 600,
		ClipsDescendants = true,
	})
	addCorner(island, 999)
	addGradientStroke(island, Theme.AccentPink, Theme.AccentCyan, 1.4)

	local islandDot = inst("Frame", {
		Parent = island,
		Size = UDim2.fromOffset(8, 8),
		Position = UDim2.new(0, 14, 0.5, -4),
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		ZIndex = 602,
	})
	addCorner(islandDot, 999)

	local islandTitle = inst("TextLabel", {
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
		TextColor3 = Theme.AccentCyan,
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
		BackgroundColor3 = Theme.Bg,
		BorderSizePixel = 0,
		Active = true,
		ClipsDescendants = true,
		ZIndex = 10,
	})
	addCorner(main, 12)
	addGradientStroke(main, Theme.Accent, Theme.AccentCyan, 1.4)

	-- ===== TITLE BAR =====
	local titleBar = inst("Frame", {
		Parent = main,
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundColor3 = Theme.BgPanel,
		BorderSizePixel = 0,
		ZIndex = 11,
	})
	addCorner(titleBar, 12)
	inst("Frame", {
		Parent = titleBar,
		Size = UDim2.new(1, 0, 0, 12),
		Position = UDim2.new(0, 0, 1, -12),
		BackgroundColor3 = Theme.BgPanel,
		BorderSizePixel = 0,
		ZIndex = 11,
	})
	addStroke(titleBar, Theme.Stroke, 1, 0.5)

	local titleLabel = inst("TextLabel", {
		Parent = titleBar,
		Text = title,
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextColor3 = Theme.Text,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -100, 1, 0),
		Position = UDim2.new(0, 14, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 13,
	})
	addGradient(titleLabel, Theme.AccentPink, Theme.AccentCyan, 0)

	local minBtn = inst("TextButton", {
		Parent = titleBar,
		Text = "-",
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		TextColor3 = Theme.TextDim,
		BackgroundColor3 = Theme.BgInput,
		Size = UDim2.fromOffset(26, 22),
		Position = UDim2.new(1, -66, 0.5, -11),
		AutoButtonColor = false,
		ZIndex = 13,
	})
	addCorner(minBtn, 6)
	minBtn.MouseEnter:Connect(function() tween(minBtn, TweenInfo.new(0.12), {BackgroundColor3 = Theme.Accent, TextColor3 = Theme.Text}) end)
	minBtn.MouseLeave:Connect(function() tween(minBtn, TweenInfo.new(0.12), {BackgroundColor3 = Theme.BgInput, TextColor3 = Theme.TextDim}) end)

	local closeBtn = inst("TextButton", {
		Parent = titleBar,
		Text = "X",
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = Theme.TextDim,
		BackgroundColor3 = Theme.BgInput,
		Size = UDim2.fromOffset(26, 22),
		Position = UDim2.new(1, -34, 0.5, -11),
		AutoButtonColor = false,
		ZIndex = 13,
	})
	addCorner(closeBtn, 6)
	closeBtn.MouseEnter:Connect(function() tween(closeBtn, TweenInfo.new(0.12), {BackgroundColor3 = Theme.AccentPink, TextColor3 = Theme.Text}) end)
	closeBtn.MouseLeave:Connect(function() tween(closeBtn, TweenInfo.new(0.12), {BackgroundColor3 = Theme.BgInput, TextColor3 = Theme.TextDim}) end)
	closeBtn.MouseButton1Click:Connect(function()
		sg:Destroy()
	end)

	-- ===== TAB BAR =====
	local tabBar = inst("Frame", {
		Parent = main,
		Size = UDim2.new(0, 126, 1, -38),
		Position = UDim2.new(0, 0, 0, 38),
		BackgroundColor3 = Theme.BgPanel,
		BorderSizePixel = 0,
		ZIndex = 11,
	})
	addStroke(tabBar, Theme.Stroke, 1, 0.6)
	inst("UIListLayout", {
		Parent = tabBar,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	inst("UIPadding", {
		Parent = tabBar,
		PaddingTop = UDim.new(0, 8),
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 8),
	})

	-- ===== CONTENT =====
	local content = inst("ScrollingFrame", {
		Parent = main,
		Size = UDim2.new(1, -126, 1, -38),
		Position = UDim2.new(0, 126, 0, 38),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.Accent,
		ZIndex = 11,
	})
	inst("UIListLayout", {
		Parent = content,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	inst("UIPadding", {
		Parent = content,
		PaddingTop = UDim.new(0, 10),
		PaddingBottom = UDim.new(0, 10),
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
	})

	-- ===== DRAG =====
	local dragging, dragStart, startPos
	titleBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = main.Position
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

	local window = {}
	window.Frame = main
	window.ScreenGui = sg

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
		islandStatus.TextColor3 = active and Theme.Success or Theme.TextDim
		islandDot.BackgroundColor3 = active and Theme.Success or Theme.Accent
	end

	minBtn.MouseButton1Click:Connect(function() window:SetMinimized(true) end)
	expandBtn.MouseButton1Click:Connect(function() window:SetMinimized(false) end)
	island.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			window:SetMinimized(false)
		end
	end)

	-- ===== TABS =====
	local tabs = {}
	local openDropdowns = {}
	Library._CloseAllDropdowns = function()
		for _, closeFn in ipairs(openDropdowns) do pcall(closeFn) end
	end

	function window:CreateTab(tabName)
		local tabPage = inst("Frame", {
			Parent = content,
			Size = UDim2.new(1, 0, 0, 0),
			BackgroundTransparency = 1,
			Visible = false,
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = #tabs + 1,
			ZIndex = 12,
		})
		inst("UIListLayout", {
			Parent = tabPage,
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		})

		local btn = inst("TextButton", {
			Parent = tabBar,
			Text = "  " .. tabName,
			Font = Enum.Font.GothamMedium,
			TextSize = 12,
			TextColor3 = Theme.TextDim,
			BackgroundColor3 = Theme.BgInput,
			Size = UDim2.new(1, 0, 0, 30),
			AutoButtonColor = false,
			LayoutOrder = #tabs + 1,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 13,
		})
		addCorner(btn, 6)
		addStroke(btn, Theme.Stroke, 1, 0.6)

		local tab = { Button = btn, Page = tabPage }

		local function selectTab()
			for _, t in ipairs(tabs) do
				t.Page.Visible = false
				t.Button.BackgroundColor3 = Theme.BgInput
				t.Button.TextColor3 = Theme.TextDim
				local g = t.Button:FindFirstChildOfClass("UIGradient")
				if g then g:Destroy() end
			end
			tabPage.Visible = true
			btn.BackgroundColor3 = Theme.Accent
			btn.TextColor3 = Theme.Text
			addGradient(btn, Theme.Accent, Theme.AccentCyan, 0)
			Library._CloseAllDropdowns()
		end

		btn.MouseButton1Click:Connect(selectTab)
		btn.MouseEnter:Connect(function()
			if not tabPage.Visible then btn.BackgroundColor3 = Theme.BgHover end
		end)
		btn.MouseLeave:Connect(function()
			if not tabPage.Visible then btn.BackgroundColor3 = Theme.BgInput end
		end)

		table.insert(tabs, tab)
		if #tabs == 1 then selectTab() end

		-- ===== SECTION =====
		function tab:CreateSection(sectionName)
			local sec = inst("Frame", {
				Parent = tabPage,
				Size = UDim2.new(1, 0, 0, 0),
				BackgroundColor3 = Theme.BgSection,
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = #tabs,
				ZIndex = 12,
			})
			addCorner(sec, 10)
			addStroke(sec, Theme.Stroke, 1, 0.55)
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

			local header = inst("TextLabel", {
				Parent = sec,
				Text = "> " .. sectionName,
				Font = Enum.Font.GothamBold,
				TextSize = 12,
				TextColor3 = Theme.AccentCyan,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 18),
				TextXAlignment = Enum.TextXAlignment.Left,
				LayoutOrder = 0,
				ZIndex = 13,
			})
			addGradient(header, Theme.AccentCyan, Theme.AccentPink, 0)

			local section = {}
			local order = 0
			local function nextOrder() order = order + 1 return order end

			-- TOGGLE
			function section:CreateToggle(cfg)
				cfg = cfg or {}
				local state = cfg.Default or false

				local row = inst("Frame", {
					Parent = sec,
					Size = UDim2.new(1, 0, 0, 30),
					BackgroundColor3 = Theme.BgInput,
					LayoutOrder = nextOrder(),
					ZIndex = 13,
				})
				addCorner(row, 6)
				addStroke(row, Theme.Stroke, 1, 0.6)

				inst("TextLabel", {
					Parent = row,
					Text = cfg.Name or "Toggle",
					Font = Enum.Font.Gotham,
					TextSize = 12,
					TextColor3 = Theme.Text,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, -52, 1, 0),
					Position = UDim2.new(0, 10, 0, 0),
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 14,
				})

				local switch = inst("Frame", {
					Parent = row,
					Size = UDim2.fromOffset(36, 18),
					Position = UDim2.new(1, -46, 0.5, -9),
					BackgroundColor3 = state and Theme.Accent or Theme.BgSection,
					BorderSizePixel = 0,
					ZIndex = 14,
				})
				addCorner(switch, 9)
				addStroke(switch, Theme.Stroke, 1, 0.5)

				local knob = inst("Frame", {
					Parent = switch,
					Size = UDim2.fromOffset(14, 14),
					Position = state and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7),
					BackgroundColor3 = Theme.Text,
					BorderSizePixel = 0,
					ZIndex = 15,
				})
				addCorner(knob, 7)

				local function apply(v)
					state = v
					tween(switch, TweenInfo.new(0.15), {BackgroundColor3 = v and Theme.Accent or Theme.BgSection})
					tween(knob, TweenInfo.new(0.15), {Position = v and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7)})
					if cfg.Callback then pcall(cfg.Callback, v) end
				end

				local click = inst("TextButton", {
					Parent = row,
					Size = UDim2.new(1, 0, 1, 0),
					BackgroundTransparency = 1,
					Text = "",
					ZIndex = 16,
				})
				click.MouseButton1Click:Connect(function() apply(not state) end)
				if cfg.Default then apply(cfg.Default) end

				return { Set = apply, Get = function() return state end }
			end

			-- BUTTON
			function section:CreateButton(cfg)
				cfg = cfg or {}
				local btn = inst("TextButton", {
					Parent = sec,
					Text = cfg.Name or "Button",
					Font = Enum.Font.GothamMedium,
					TextSize = 12,
					TextColor3 = Theme.Text,
					BackgroundColor3 = Theme.BgInput,
					Size = UDim2.new(1, 0, 0, 30),
					AutoButtonColor = false,
					LayoutOrder = nextOrder(),
					ZIndex = 13,
				})
				addCorner(btn, 6)
				addGradientStroke(btn, Theme.Accent, Theme.AccentCyan, 1)
				btn.MouseEnter:Connect(function() tween(btn, TweenInfo.new(0.12), {BackgroundColor3 = Theme.Accent}) end)
				btn.MouseLeave:Connect(function() tween(btn, TweenInfo.new(0.12), {BackgroundColor3 = Theme.BgInput}) end)
				btn.MouseButton1Click:Connect(function()
					if cfg.Callback then pcall(cfg.Callback) end
				end)
				return { Button = btn }
			end

			-- DROPDOWN (FLOATING OVERLAY)
			function section:CreateDropdown(cfg)
				cfg = cfg or {}
				local options = {}
				for i, v in ipairs(cfg.Options or {}) do options[i] = v end
				local current = cfg.Default or options[1] or ""
				local isOpen = false

				local row = inst("Frame", {
					Parent = sec,
					Size = UDim2.new(1, 0, 0, 30),
					BackgroundColor3 = Theme.BgInput,
					LayoutOrder = nextOrder(),
					ZIndex = 13,
				})
				addCorner(row, 6)
				addStroke(row, Theme.Stroke, 1, 0.6)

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
					ZIndex = 14,
				})

				local arrow = inst("TextLabel", {
					Parent = row,
					Text = "v",
					Font = Enum.Font.GothamBold,
					TextSize = 10,
					TextColor3 = Theme.TextDim,
					BackgroundTransparency = 1,
					Size = UDim2.fromOffset(20, 30),
					Position = UDim2.new(1, -24, 0, 0),
					ZIndex = 14,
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
					local itemH = 24
					local listH = maxShow * itemH + 8
					local viewportY = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.Y or 720
					local absPos = row.AbsolutePosition
					local absSize = row.AbsoluteSize
					local yPos = absPos.Y + absSize.Y + 4
					if yPos + listH > viewportY - 8 then
						yPos = absPos.Y - listH - 4
					end

					local list = inst("Frame", {
						Name = "DropdownList",
						Parent = overlay,
						Position = UDim2.fromOffset(absPos.X, yPos),
						Size = UDim2.new(0, absSize.X, 0, listH),
						BackgroundColor3 = Theme.BgSection,
						BorderSizePixel = 0,
						ZIndex = 520,
						ClipsDescendants = true,
					})
					addCorner(list, 8)
					addGradientStroke(list, Theme.Accent, Theme.AccentCyan, 1)

					local scroll = inst("ScrollingFrame", {
						Parent = list,
						Size = UDim2.new(1, -6, 1, -8),
						Position = UDim2.new(0, 3, 0, 4),
						BackgroundTransparency = 1,
						BorderSizePixel = 0,
						CanvasSize = UDim2.new(0, 0, 0, 0),
						AutomaticCanvasSize = Enum.AutomaticSize.Y,
						ScrollBarThickness = 3,
						ScrollBarImageColor3 = Theme.Accent,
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
							BackgroundColor3 = Theme.BgInput,
							Size = UDim2.new(1, 0, 0, itemH - 2),
							AutoButtonColor = false,
							TextXAlignment = Enum.TextXAlignment.Left,
							LayoutOrder = i,
							ZIndex = 522,
						})
						addCorner(obtn, 4)
						obtn.MouseEnter:Connect(function()
							tween(obtn, TweenInfo.new(0.1), {BackgroundColor3 = Theme.Accent})
						end)
						obtn.MouseLeave:Connect(function()
							tween(obtn, TweenInfo.new(0.1), {BackgroundColor3 = Theme.BgInput})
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

			-- LABEL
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
					ZIndex = 13,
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

	return window
end

getgenv().HaikyuuRaidUI = Library
return Library
