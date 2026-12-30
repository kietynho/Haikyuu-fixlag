--[[
========================================================
    Raid-UI.lua — Galaxy Theme UI Library
    Standalone, no external dependencies.
    API: UI:CreateWindow({...}) → Window:CreateTab(name)
         → Tab:CreateSection(name) → Section:CreateToggle/Button/Dropdown/Slider/Label
========================================================
]]

local TweenService       = game:GetService("TweenService")
local UserInputService   = game:GetService("UserInputService")
local Players            = game:GetService("Players")

local Library = {}
Library.__index = Library

-- ============ THEME (Galaxy) ============
local Theme = {
	Bg         = Color3.fromRGB(13, 8, 28),
	BgPanel    = Color3.fromRGB(22, 14, 42),
	BgSection  = Color3.fromRGB(30, 19, 54),
	BgInput    = Color3.fromRGB(38, 24, 66),
	BgHover    = Color3.fromRGB(48, 30, 80),
	Accent     = Color3.fromRGB(155, 89, 255),   -- purple
	AccentPink = Color3.fromRGB(255, 89, 200),   -- pink
	AccentCyan = Color3.fromRGB(89, 200, 255),   -- cyan
	Text       = Color3.fromRGB(240, 235, 255),
	TextDim    = Color3.fromRGB(160, 150, 190),
	Stroke     = Color3.fromRGB(90, 60, 140),
	Success    = Color3.fromRGB(120, 255, 180),
}

-- ============ HELPERS ============
local function inst(className, props)
	local o = Instance.new(className)
	for k, v in pairs(props or {}) do o[k] = v end
	return o
end

local function getParent()
	if gethui then
		local ok, h = pcall(gethui)
		if ok and h then return h end
	end
	local ok, cg = pcall(function() return game:GetService("CoreGui") end)
	if ok and cg then return cg end
	return Players.LocalPlayer:WaitForChild("PlayerGui")
end

local function addCorner(obj, r)
	return inst("UICorner", { Parent = obj, CornerRadius = UDim.new(0, r or 8) })
end

local function addStroke(obj, color, thickness, transparency)
	return inst("UIStroke", {
		Parent = obj,
		Color = color or Theme.Stroke,
		Thickness = thickness or 1,
		Transparency = transparency or 0.35,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

local function addGradientStroke(obj, c1, c2, thickness)
	local s = addStroke(obj, Color3.fromRGB(255,255,255), thickness or 1, 0.2)
	local g = inst("UIGradient", {
		Parent = s,
		Color = ColorSequence.new(c1, c2),
		Rotation = 45,
	})
	return s, g
end

local function addGradient(obj, c1, c2, rotation)
	return inst("UIGradient", {
		Parent = obj,
		Color = ColorSequence.new(c1, c2),
		Rotation = rotation or 0,
	})
end

local function tween(obj, info, goal)
	local t = TweenService:Create(obj, info, goal)
	t:Play()
	return t
end

local function hexCode(str)
	local parent = getParent()
	local func = Instance.new("LocalScript")
	func.Parent = parent
	-- simple string -> pure tonumber (not Color3) — used for user info
	func:Destroy()
	return str
end

-- ============ WINDOW ============
function Library:CreateWindow(config)
	config = config or {}
	local title = config.Title or "Galaxy Hub"
	local width = config.Size and config.Size.X.Offset or 620
	local height = config.Size and config.Size.Y.Offset or 440

	local parent = getParent()
	local old = parent:FindFirstChild("GalaxyUI")
	if old then old:Destroy() end

	local main = inst("Frame", {
		Name = "GalaxyUI",
		Parent = parent,
		Size = UDim2.fromOffset(width, height),
		Position = UDim2.new(0.5, -width/2, 0.5, -height/2),
		BackgroundColor3 = Theme.Bg,
		BorderSizePixel = 0,
		Active = true,
		ClipsDescendants = true,
	})
	addCorner(main, 14)
	addGradientStroke(main, Theme.Accent, Theme.AccentCyan, 1.4)

	-- subtle radial bg glow
	local glow = inst("ImageLabel", {
		Parent = main,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, 0),
		Image = "rbxassetid://5028857084",  -- radial gradient
		ImageColor3 = Theme.Accent,
		ImageTransparency = 0.94,
		ZIndex = 0,
	})

	-- === Title bar ===
	local titleBar = inst("Frame", {
		Parent = main,
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundColor3 = Theme.BgPanel,
		BorderSizePixel = 0,
		ZIndex = 2,
	})
	addCorner(titleBar, 14)
	-- flatten bottom corners
	inst("Frame", {
		Parent = titleBar,
		Size = UDim2.new(1, 0, 0, 14),
		Position = UDim2.new(0, 0, 1, -14),
		BackgroundColor3 = Theme.BgPanel,
		BorderSizePixel = 0,
		ZIndex = 2,
	})
	addStroke(titleBar, Theme.Stroke, 1, 0.5)

	local titleLabel = inst("TextLabel", {
		Parent = titleBar,
		Text = "✦ " .. title,
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = Theme.Text,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -100, 1, 0),
		Position = UDim2.new(0, 14, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
	})
	addGradient(titleLabel, Theme.AccentPink, Theme.AccentCyan, 0)

	-- Close button
	local closeBtn = inst("TextButton", {
		Parent = titleBar,
		Text = "✕",
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextColor3 = Theme.TextDim,
		BackgroundColor3 = Theme.BgInput,
		Size = UDim2.fromOffset(28, 24),
		Position = UDim2.new(1, -36, 0.5, -12),
		AutoButtonColor = false,
		ZIndex = 3,
	})
	addCorner(closeBtn, 6)
	closeBtn.MouseEnter:Connect(function() tween(closeBtn, TweenInfo.new(0.15), {BackgroundColor3 = Theme.AccentPink, TextColor3 = Theme.Text}) end)
	closeBtn.MouseLeave:Connect(function() tween(closeBtn, TweenInfo.new(0.15), {BackgroundColor3 = Theme.BgInput, TextColor3 = Theme.TextDim}) end)
	closeBtn.MouseButton1Click:Connect(function() main:Destroy() end)

	-- Minimize button
	local minBtn = inst("TextButton", {
		Parent = titleBar,
		Text = "—",
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextColor3 = Theme.TextDim,
		BackgroundColor3 = Theme.BgInput,
		Size = UDim2.fromOffset(28, 24),
		Position = UDim2.new(1, -70, 0.5, -12),
		AutoButtonColor = false,
		ZIndex = 3,
	})
	addCorner(minBtn, 6)
	local minimized = false
	minBtn.MouseButton1Click:Connect(function()
		minimized = not minimized
		local targetH = minimized and 40 or height
		tween(main, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Size = UDim2.fromOffset(width, targetH)})
	end)

	-- === Tabs panel (left) ===
	local tabBar = inst("Frame", {
		Parent = main,
		Size = UDim2.new(0, 150, 1, -40),
		Position = UDim2.new(0, 0, 0, 40),
		BackgroundColor3 = Theme.BgPanel,
		BorderSizePixel = 0,
		ZIndex = 2,
	})
	addStroke(tabBar, Theme.Stroke, 1, 0.55)

	-- === Content panel (right) ===
	local content = inst("ScrollingFrame", {
		Parent = main,
		Size = UDim2.new(1, -150, 1, -40),
		Position = UDim2.new(0, 150, 0, 40),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.Accent,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ZIndex = 2,
	})
	local contentLayout = inst("UIListLayout", {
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

	-- === Dragging ===
	local dragging, dragStart, startPos
	titleBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
		   or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = main.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then dragging = false end
			end)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
		   or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X,
				startPos.Y.Scale, startPos.Y.Offset + delta.Y)
		end
	end)

	-- === Tab creation ===
	local tabs = {}
	local tabBtnLayout = inst("UIListLayout", {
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

	local window = {}
	window.Frame = main

	function window:CreateTab(tabName)
		local tabPage = inst("Frame", {
			Parent = content,
			Size = UDim2.new(1, 0, 0, 0),
			BackgroundTransparency = 1,
			Visible = false,
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = #tabs + 1,
		})
		local pageLayout = inst("UIListLayout", {
			Parent = tabPage,
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		})

		local btn = inst("TextButton", {
			Parent = tabBar,
			Text = tabName,
			Font = Enum.Font.Gotham,
			TextSize = 13,
			TextColor3 = Theme.TextDim,
			BackgroundColor3 = Theme.BgInput,
			Size = UDim2.new(1, 0, 0, 30),
			AutoButtonColor = false,
			LayoutOrder = #tabs + 1,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		addCorner(btn, 6)
		addStroke(btn, Theme.Stroke, 1, 0.6)
		inst("UIPadding", {
			Parent = btn,
			PaddingLeft = UDim.new(0, 10),
		})

		local tab = { Button = btn, Page = tabPage }

		local function selectTab()
			for _, t in ipairs(tabs) do
				t.Page.Visible = false
				tween(t.Button, TweenInfo.new(0.15), {
					BackgroundColor3 = Theme.BgInput,
					TextColor3 = Theme.TextDim,
				})
				local g = t.Button:FindFirstChildOfClass("UIGradient")
				if g then g:Destroy() end
			end
			tabPage.Visible = true
			tween(btn, TweenInfo.new(0.15), {
				BackgroundColor3 = Theme.Accent,
				TextColor3 = Theme.Text,
			})
			addGradient(btn, Theme.Accent, Theme.AccentCyan, 0)
		end
		btn.MouseButton1Click:Connect(selectTab)
		btn.MouseEnter:Connect(function()
			if tabPage.Visible then return end
			tween(btn, TweenInfo.new(0.15), {BackgroundColor3 = Theme.BgHover})
		end)
		btn.MouseLeave:Connect(function()
			if tabPage.Visible then return end
			tween(btn, TweenInfo.new(0.15), {BackgroundColor3 = Theme.BgInput})
		end)

		table.insert(tabs, tab)
		if #tabs == 1 then selectTab() end

		-- === Section ===
		function tab:CreateSection(sectionName)
			local sec = inst("Frame", {
				Parent = tabPage,
				Size = UDim2.new(1, 0, 0, 0),
				BackgroundColor3 = Theme.BgSection,
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = #tabs,
			})
			addCorner(sec, 10)
			addStroke(sec, Theme.Stroke, 1, 0.55)
			local secLayout = inst("UIListLayout", {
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

			-- section header
			local header = inst("TextLabel", {
				Parent = sec,
				Text = "◆ " .. sectionName,
				Font = Enum.Font.GothamBold,
				TextSize = 12,
				TextColor3 = Theme.AccentCyan,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 20),
				TextXAlignment = Enum.TextXAlignment.Left,
				LayoutOrder = 0,
			})
			addGradient(header, Theme.AccentCyan, Theme.AccentPink, 0)

			local section = {}
			section.Container = sec
			local order = 0
			local function nextOrder() order = order + 1 return order end

			-- ===== Toggle =====
			function section:CreateToggle(cfg)
				cfg = cfg or {}
				local state = cfg.Default or false

				local row = inst("Frame", {
					Parent = sec,
					Size = UDim2.new(1, 0, 0, 30),
					BackgroundColor3 = Theme.BgInput,
					LayoutOrder = nextOrder(),
				})
				addCorner(row, 6)
				addStroke(row, Theme.Stroke, 1, 0.6)

				inst("TextLabel", {
					Parent = row,
					Text = cfg.Name or "Toggle",
					Font = Enum.Font.Gotham,
					TextSize = 13,
					TextColor3 = Theme.Text,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, -50, 1, 0),
					Position = UDim2.new(0, 10, 0, 0),
					TextXAlignment = Enum.TextXAlignment.Left,
				})

				local switch = inst("Frame", {
					Parent = row,
					Size = UDim2.fromOffset(38, 18),
					Position = UDim2.new(1, -48, 0.5, -9),
					BackgroundColor3 = state and Theme.Accent or Theme.BgSection,
					BorderSizePixel = 0,
				})
				addCorner(switch, 9)
				addStroke(switch, Theme.Stroke, 1, 0.5)

				local knob = inst("Frame", {
					Parent = switch,
					Size = UDim2.fromOffset(14, 14),
					Position = state and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7),
					BackgroundColor3 = Theme.Text,
					BorderSizePixel = 0,
				})
				addCorner(knob, 7)

				local function apply(v)
					state = v
					tween(switch, TweenInfo.new(0.18), {BackgroundColor3 = v and Theme.Accent or Theme.BgSection})
					tween(knob, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{Position = v and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7)})
					if cfg.Callback then pcall(cfg.Callback, v) end
				end

				local click = inst("TextButton", {
					Parent = row,
					Size = UDim2.new(1, 0, 1, 0),
					BackgroundTransparency = 1,
					Text = "",
				})
				click.MouseButton1Click:Connect(function() apply(not state) end)

				if cfg.Default then apply(cfg.Default) end

				local toggleApi = {}
				function toggleApi:Set(v) apply(v) end
				function toggleApi:Get() return state end
				return toggleApi
			end

			-- ===== Button =====
			function section:CreateButton(cfg)
				cfg = cfg or {}
				local btn = inst("TextButton", {
					Parent = sec,
					Text = cfg.Name or "Button",
					Font = Enum.Font.Gotham,
					TextSize = 13,
					TextColor3 = Theme.Text,
					BackgroundColor3 = Theme.BgInput,
					Size = UDim2.new(1, 0, 0, 30),
					AutoButtonColor = false,
					LayoutOrder = nextOrder(),
				})
				addCorner(btn, 6)
				addGradientStroke(btn, Theme.Accent, Theme.AccentCyan, 1)

				btn.MouseEnter:Connect(function()
					tween(btn, TweenInfo.new(0.15), {BackgroundColor3 = Theme.Accent})
				end)
				btn.MouseLeave:Connect(function()
					tween(btn, TweenInfo.new(0.15), {BackgroundColor3 = Theme.BgInput})
				end)
				btn.MouseButton1Click:Connect(function()
					if cfg.Callback then pcall(cfg.Callback) end
				end)
				return { Button = btn }
			end

			-- ===== Dropdown =====
			function section:CreateDropdown(cfg)
				cfg = cfg or {}
				local options = cfg.Options or {}
				local current = cfg.Default or options[1] or ""
				local open = false

				local row = inst("Frame", {
					Parent = sec,
					Size = UDim2.new(1, 0, 0, 30),
					BackgroundColor3 = Theme.BgInput,
					LayoutOrder = nextOrder(),
					ClipsDescendants = false,
				})
				addCorner(row, 6)
				addStroke(row, Theme.Stroke, 1, 0.6)

				local label = inst("TextButton", {
					Parent = row,
					Text = "  " .. (cfg.Name or "Dropdown") .. ":  " .. current,
					Font = Enum.Font.Gotham,
					TextSize = 13,
					TextColor3 = Theme.Text,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 1, 0),
					TextXAlignment = Enum.TextXAlignment.Left,
					AutoButtonColor = false,
				})

				local arrow = inst("TextLabel", {
					Parent = row,
					Text = "▼",
					Font = Enum.Font.GothamBold,
					TextSize = 10,
					TextColor3 = Theme.TextDim,
					BackgroundTransparency = 1,
					Size = UDim2.fromOffset(20, 30),
					Position = UDim2.new(1, -24, 0, 0),
				})

				local list = inst("Frame", {
					Parent = row,
					Size = UDim2.new(1, 0, 0, math.min(#options, 6) * 26),
					Position = UDim2.new(0, 0, 1, 4),
					BackgroundColor3 = Theme.BgSection,
					Visible = false,
					ZIndex = 10,
				})
				addCorner(list, 6)
				addStroke(list, Theme.Stroke, 1, 0.5)
				local listLayout = inst("UIListLayout", {
					Parent = list,
					Padding = UDim.new(0, 2),
					SortOrder = Enum.SortOrder.LayoutOrder,
				})
				inst("UIPadding", {
					Parent = list,
					PaddingTop = UDim.new(0, 4),
					PaddingBottom = UDim.new(0, 4),
					PaddingLeft = UDim.new(0, 4),
					PaddingRight = UDim.new(0, 4),
				})

				for i, opt in ipairs(options) do
					local obtn = inst("TextButton", {
						Parent = list,
						Text = opt,
						Font = Enum.Font.Gotham,
						TextSize = 12,
						TextColor3 = Theme.Text,
						BackgroundColor3 = Theme.BgInput,
						Size = UDim2.new(1, 0, 0, 22),
						AutoButtonColor = false,
						LayoutOrder = i,
					})
					addCorner(obtn, 4)
					obtn.MouseEnter:Connect(function()
						tween(obtn, TweenInfo.new(0.12), {BackgroundColor3 = Theme.Accent})
					end)
					obtn.MouseLeave:Connect(function()
						tween(obtn, TweenInfo.new(0.12), {BackgroundColor3 = Theme.BgInput})
					end)
					obtn.MouseButton1Click:Connect(function()
						current = opt
						label.Text = "  " .. (cfg.Name or "Dropdown") .. ":  " .. current
						list.Visible = false
						open = false
						tween(row, TweenInfo.new(0.15), {Size = UDim2.new(1, 0, 0, 30)})
						if cfg.Callback then pcall(cfg.Callback, opt) end
					end)
				end

				label.MouseButton1Click:Connect(function()
					open = not open
					list.Visible = open
					tween(row, TweenInfo.new(0.18), {Size = UDim2.new(1, 0, 0, open and (30 + list.Size.Y.Offset + 8) or 30)})
					arrow.Text = open and "▲" or "▼"
				end)

				return { Set = function(v) current = v; label.Text = "  " .. (cfg.Name or "Dropdown") .. ":  " .. v end,
				         Get = function() return current end }
			end

			-- ===== Slider =====
			function section:CreateSlider(cfg)
				cfg = cfg or {}
				local min   = cfg.Min or 0
				local max   = cfg.Max or 100
				local value = cfg.Default or min

				local row = inst("Frame", {
					Parent = sec,
					Size = UDim2.new(1, 0, 0, 46),
					BackgroundColor3 = Theme.BgInput,
					LayoutOrder = nextOrder(),
				})
				addCorner(row, 6)
				addStroke(row, Theme.Stroke, 1, 0.6)

				local label = inst("TextLabel", {
					Parent = row,
					Text = (cfg.Name or "Slider") .. " : " .. tostring(value),
					Font = Enum.Font.Gotham,
					TextSize = 12,
					TextColor3 = Theme.Text,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, -20, 0, 20),
					Position = UDim2.new(0, 10, 0, 4),
					TextXAlignment = Enum.TextXAlignment.Left,
				})

				local track = inst("Frame", {
					Parent = row,
					Size = UDim2.new(1, -20, 0, 6),
					Position = UDim2.new(0, 10, 0, 30),
					BackgroundColor3 = Theme.BgSection,
					BorderSizePixel = 0,
				})
				addCorner(track, 3)

				local fill = inst("Frame", {
					Parent = track,
					Size = UDim2.new((value - min)/(max - min), 0, 1, 0),
					BackgroundColor3 = Theme.Accent,
					BorderSizePixel = 0,
				})
				addCorner(fill, 3)
				addGradient(fill, Theme.Accent, Theme.AccentCyan, 0)

				local knob = inst("Frame", {
					Parent = track,
					Size = UDim2.fromOffset(14, 14),
					Position = UDim2.new((value - min)/(max - min), -7, 0.5, -7),
					BackgroundColor3 = Theme.Text,
					BorderSizePixel = 0,
				})
				addCorner(knob, 7)

				local draggingSlider = false
				track.InputBegan:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseButton1
					   or input.UserInputType == Enum.UserInputType.Touch then
						draggingSlider = true
					end
				end)
				UserInputService.InputEnded:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseButton1
					   or input.UserInputType == Enum.UserInputType.Touch then
						draggingSlider = false
					end
				end)
				UserInputService.InputChanged:Connect(function(input)
					if draggingSlider and (input.UserInputType == Enum.UserInputType.MouseMovement
					   or input.UserInputType == Enum.UserInputType.Touch) then
						local mouseX = input.Position.X
						local trackAbsPos = track.AbsolutePosition.X
						local trackAbsSize = track.AbsoluteSize.X
						local pct = math.clamp((mouseX - trackAbsPos) / trackAbsSize, 0, 1)
						local newVal = math.floor(min + (max - min) * pct)
						value = newVal
						label.Text = (cfg.Name or "Slider") .. " : " .. tostring(newVal)
						fill.Size = UDim2.new(pct, 0, 1, 0)
						knob.Position = UDim2.new(pct, -7, 0.5, -7)
						if cfg.Callback then pcall(cfg.Callback, newVal) end
					end
				end)

				return { Set = function(v) value = v; label.Text = (cfg.Name or "Slider") .. " : " .. tostring(v) end,
				         Get = function() return value end }
			end

			-- ===== Label / Paragraph =====
			function section:CreateLabel(cfg)
				cfg = cfg or {}
				local lbl = inst("TextLabel", {
					Parent = sec,
					Text = cfg.Text or "",
					Font = Enum.Font.Gotham,
					TextSize = 12,
					TextColor3 = Theme.TextDim,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Left,
					LayoutOrder = nextOrder(),
				})
				return { Label = lbl,
				         Set = function(self, t) lbl.Text = t end }
			end

			return section
		end

		return tab
	end

	return window
end

return Library