local import = ...
local Theme = import("Theme")
local Icons = import("Icons")
local Motion = import("Motion")
local Create = import("Util/Create")
local Parts = import("Util/Parts")
local Sidebar = import("Components/Sidebar")
local PageButton = import("Components/PageButton")
local Page = import("Components/Page")
local Search = import("Components/Search")
local Gate = import("Key/Gate")
local Config = import("Components/Config")
local Settings = import("Components/Settings")
local Object = import("Util/Object")
local Premium = import("Components/Premium")
local Backend = import("Key/Backend")
local GuiParent = import("Util/GuiParent")

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local PRESS = { [Enum.UserInputType.MouseButton1] = true, [Enum.UserInputType.Touch] = true }
local MOUSE = Enum.UserInputType.MouseButton1
-- Pointer travel (px) before a press becomes a drag, so taps never nudge the target.
local DRAG_THRESHOLD = 4
-- Starting scale for the show / restore entrance (eased up to 1, no overshoot).
local POP = 0.96
-- Website cards: 1px white line at 8% opacity.
local LINE_TRANSPARENCY = 0.92

local function lineColor()
	return Theme.Colors.Line or Theme.Colors.Text
end

local function popIn(uiScale, scale)
	Motion.Apply(uiScale, { Scale = scale * POP }, false)
	Motion.Apply(uiScale, { Scale = scale }, true)
end

-- Rounds only the outer corners of a bar: a UICorner rounds all four, then a square
-- strip of the same color re-squares the edge that meets the window body.
local function roundOuter(bar, radius, top)
	Create.new("UICorner", { CornerRadius = UDim.new(0, radius), Parent = bar })
	Create.new("Frame", {
		Name = "Square",
		AnchorPoint = Vector2.new(0, if top then 1 else 0),
		Position = UDim2.fromScale(0, if top then 1 else 0),
		Size = UDim2.new(1, 0, 0, radius),
		BackgroundColor3 = bar.BackgroundColor3,
		ZIndex = 0,
		Parent = bar,
	})
end

local Window = {}

function Window.new(options, library)
	options = options or {}
	local sizes, colors = Theme.Sizes, Theme.Colors
	local self = Object({
		Pages = {},
		SelectedPage = nil,
		Destroyed = false,
		_defaultPage = options.DefaultPage,
		_pageTitles = options.PageTitles ~= false,
		-- nil/"Auto": hide the section label when there is only one section.
		_sectionLabels = if options.SectionLabels == true or options.SectionLabels == false then options.SectionLabels else nil,
		-- "Top" (default): the selected page's name and description sit in the
		-- header bar. "Content": the old title block at the top of each page.
		_pageHeader = if options.PageHeader == "Content" then "Content" else "Top",
		_userPicked = false,
		_onClose = {},
	}, Window)
	if options.OnClose then
		table.insert(self._onClose, options.OnClose)
	end

	self.Gui = Create.new("ScreenGui", {
		Name = options.Title or "UILib",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		-- Above the game's own full-screen GUIs (scope overlays, fades), which
		-- go up to 10000, for when it has to live in PlayerGui.
		DisplayOrder = 1000000,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})

	self.Frame = Create.new("Frame", {
		Name = "Window",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(options.Width or sizes.WindowWidth, options.Height or sizes.WindowHeight),
		BackgroundColor3 = colors.Box,
		ClipsDescendants = true,
		Parent = self.Gui,
	})
	local radius = sizes.WindowRadius or 8
	Create.new("UICorner", { CornerRadius = UDim.new(0, radius), Parent = self.Frame })
	self.Stroke = Create.new("UIStroke", {
		Color = lineColor(),
		Transparency = LINE_TRANSPARENCY,
		Thickness = 1,
		Parent = self.Frame,
	})
	-- The key gate turns the window body transparent and draws its own card; hide the shell edge then.
	self.Frame:GetPropertyChangedSignal("BackgroundTransparency"):Connect(function()
		self.Stroke.Enabled = self.Frame.BackgroundTransparency < 1
	end)
	self._fullSize = self.Frame.Size
	self._baseScale = options.Scale or Theme.Scale
	self._scale = self._baseScale
	self.UIScale = Create.new("UIScale", { Scale = self._baseScale, Parent = self.Frame })

	local top = sizes.HeaderHeight + 1
	local middle = top + sizes.BottomHeight + 1
	local textX = sizes.SidebarPadX + sizes.ItemPadX

	self.Header = Create.new("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, sizes.HeaderHeight),
		BackgroundColor3 = colors.Bar,
		ZIndex = 3,
		Parent = self.Frame,
	})
	roundOuter(self.Header, radius, true)
	Create.new("Frame", {
		Name = "Line",
		Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = colors.Divider,
		Parent = self.Header,
	})

	self.Title = Create.new("TextLabel", {
		Name = "Title",
		Position = UDim2.fromOffset(textX, 0),
		Size = UDim2.new(0, sizes.SidebarWidth - textX - 4, 1, 0),
		FontFace = Theme.Fonts.Title,
		Text = options.Title or "UI Library",
		TextSize = Theme.TextSizes.Title,
		TextColor3 = colors.Text,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = self.Header,
	})

	-- Current page name (and description) in the header, starting on the same
	-- left edge as the boxes below it and stopping before the search box.
	if self._pageTitles and self._pageHeader == "Top" then
		local left = sizes.SidebarWidth + sizes.ContentPadX + 1
		local list = Create.List(Enum.FillDirection.Horizontal, 8)
		list.VerticalAlignment = Enum.VerticalAlignment.Center
		self.PageHeader = Create.new("Frame", {
			Name = "PageHeader",
			Position = UDim2.fromOffset(left, 0),
			Size = UDim2.new(1, -(left + Search.ButtonWidth() + Search.RightInset() + 8), 1, 0),
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			Parent = self.Header,
			list,
		})
		self.PageTitle = Create.new("TextLabel", {
			Name = "PageTitle",
			LayoutOrder = 1,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			FontFace = Theme.Fonts.PageSelected,
			Text = "",
			TextSize = Theme.TextSizes.Page,
			TextColor3 = colors.Text,
			Parent = self.PageHeader,
		})
		self.PageSlash = Create.new("TextLabel", {
			Name = "PageSlash",
			LayoutOrder = 2,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			FontFace = Theme.Fonts.PageDesc,
			Text = "/",
			TextSize = Theme.TextSizes.Page,
			TextColor3 = colors.SectionLabel,
			Visible = false,
			Parent = self.PageHeader,
		})
		self.PageDescription = Create.new("TextLabel", {
			Name = "PageDescription",
			LayoutOrder = 3,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			FontFace = Theme.Fonts.PageDesc,
			Text = "",
			TextSize = Theme.TextSizes.Element,
			TextColor3 = colors.Muted,
			Visible = false,
			Parent = self.PageHeader,
		})
	end

	local function headerButton(name, icon, slot, onClick)
		local right = sizes.ContentPadX - (sizes.CloseSize - sizes.CloseIconSize) / 2 + slot * (sizes.CloseSize + 2)
		local button = Create.new("TextButton", {
			Name = name,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -right, 0.5, 0),
			Size = UDim2.fromOffset(sizes.CloseSize, sizes.CloseSize),
			BackgroundColor3 = colors.Selected,
			BackgroundTransparency = 1,
			Parent = self.Header,
			Create.new("UICorner", { CornerRadius = UDim.new(0, sizes.HighlightRadius) }),
		})
		local image = Create.new("ImageLabel", {
			Name = "Icon",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(sizes.CloseIconSize, sizes.CloseIconSize),
			ImageColor3 = colors.Muted,
			Parent = button,
		})
		Icons.Apply(image, icon)
		local function hover(on, animate)
			Motion.Apply(button, { BackgroundTransparency = if on then 0 else 1 }, animate)
			Motion.Apply(image, { ImageColor3 = if on then colors.Text else colors.Muted }, animate)
		end
		button.MouseEnter:Connect(function()
			hover(true, true)
		end)
		button.MouseLeave:Connect(function()
			hover(false, true)
		end)
		button.Activated:Connect(function()
			-- The click hides the header (minimize) or the window, so MouseLeave never
			-- arrives; clear the hover now or it is stuck on when the window returns.
			hover(false, false)
			onClick()
		end)
		return button
	end

	self.CloseButton = headerButton("Close", "x", 0, function()
		self:Destroy()
	end)
	self.MinimizeButton = headerButton("Minimize", "minus", 1, function()
		self:Minimize()
	end)

	self.Bottom = Create.new("Frame", {
		Name = "Bottom",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, sizes.BottomHeight),
		BackgroundColor3 = colors.Bar,
		ZIndex = 3,
		Parent = self.Frame,
	})
	roundOuter(self.Bottom, radius, false)
	Create.new("Frame", {
		Name = "Line",
		Position = UDim2.fromOffset(0, -1),
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = colors.Divider,
		Parent = self.Bottom,
	})
	-- Left half only: the key expiry label ("expires never") owns the right half with
	-- the same edge inset, so the two never overlap.
	self.Footer = Create.new("TextLabel", {
		Name = "Footer",
		Position = UDim2.fromOffset(textX, 0),
		Size = UDim2.new(0.5, -textX, 1, 0),
		FontFace = Theme.Fonts.Footer,
		Text = options.Footer or "",
		TextSize = Theme.TextSizes.Footer,
		TextColor3 = colors.SectionLabel,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = self.Bottom,
	})

	self:_makeDraggable({ self.Header, self.Bottom })
	self.Search = Search.new(self)

	self.Sidebar = Sidebar.new(self)
	self.Sidebar.Frame.Parent = self.Frame

	self.Divider = Create.new("Frame", {
		Name = "Divider",
		Position = UDim2.fromOffset(sizes.SidebarWidth - 1, top),
		Size = UDim2.new(0, 1, 1, -middle),
		BackgroundColor3 = colors.Divider,
		ZIndex = 2,
		Parent = self.Frame,
	})

	self.Content = Create.new("Frame", {
		Name = "Content",
		Position = UDim2.fromOffset(sizes.SidebarWidth, top),
		Size = UDim2.new(1, -sizes.SidebarWidth, 1, -middle),
		BackgroundTransparency = 1,
		Parent = self.Frame,
	})

	self.Config = Config.new(self, options)
	if options.SettingsPage ~= false then
		self.Settings = Settings.Build(self, options)
	end

	for _, pageOptions in ipairs(options.Pages or {}) do
		self:AddPage(pageOptions)
	end

	self.Premium = false
	self.OnBuyPremium = options.OnBuyPremium
	self._isPremium = options.IsPremium
	self._library = library
	if options.PremiumLink == false then
		self.PremiumLink = ""
	elseif type(options.PremiumLink) == "string" then
		self.PremiumLink = options.PremiumLink
	elseif options.MonolithKey or options.UnknownHubKey or options.UnknownHubKeySystem
		or (options.KeySystem == true and (options.Key == nil or options.Key == "")) then
		self.PremiumLink = Backend.Urls(options.ApiUrl or options.MonolithUrl).PremiumLink
	else
		self.PremiumLink = ""
	end
	if self.PremiumLink ~= "" and options.PremiumButton ~= false then
		Premium.BuildRow(self)
	end

	self.KeyVerified = true
	self.Gate = Gate.new(self, options, library)
	if not self.Gate then
		self:_setPremium(nil)
	end

	local parent = options.Parent or GuiParent()
	-- Re-running a script replaces its old window, also one that a short-lived
	-- version of the library put in gethui/CoreGui.
	local previous = parent:FindFirstChild(self.Gui.Name)
	if previous and previous:GetAttribute("UILib") then
		previous:Destroy()
	end
	pcall(function()
		for _, holder in { gethui and gethui(), game:GetService("CoreGui") } do
			local stale = holder and holder ~= parent and holder:FindFirstChild(self.Gui.Name)
			if stale and stale:GetAttribute("UILib") then
				stale:Destroy()
			end
		end
	end)
	self.Gui:SetAttribute("UILib", true)
	self.Gui.Parent = parent
	-- Undo game-wide button animators (injected UIScales / sounds) on our rows.
	GuiParent.Guard(self.Gui)
	self.Gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		self:_fit()
	end)
	self:_fit()

	if self.Gate and options.WaitForKey ~= false then
		self.Gate:Wait()
	end

	if options.MobileButton == true or (options.MobileButton == nil and Parts.Touch) then
		self:_buildToggleButton()
	end

	if self.Settings and options.Autoload ~= false then
		task.delay(options.AutoloadDelay or 1, function()
			if not self.Destroyed then
				self.Settings.Autoload()
			end
		end)
	end
	return self
end

function Window:SetTitle(text)
	self.Title.Text = text
	self.Gui.Name = text
	if self.MiniBar then
		self.MiniBar.Title.Text = text
	end
end

function Window:SetScale(scale)
	self._baseScale = scale
	self:_fit()
end

function Window:_fit()
	local screen = self.Gui.AbsoluteSize
	local scale = self._baseScale
	if screen.X > 0 and screen.Y > 0 then
		local margin = Theme.Motion.FitMargin
		local size = self._fullSize
		scale = math.min(scale, screen.X * margin / size.X.Offset, screen.Y * margin / size.Y.Offset)
	end
	self._scale = scale
	-- Instant set through Motion so a running show/restore tween can't overwrite it.
	Motion.Apply(self.UIScale, { Scale = scale }, false)
	if self.MiniBar then
		Motion.Apply(self.MiniBar.UIScale, { Scale = scale }, false)
	end
end

function Window:SetVisible(visible)
	if self.Destroyed then
		return
	end
	self.Hidden = not visible
	if not visible then
		self.Search:_hide()
		self.Search:Collapse()
	end
	local showFrame = visible and not self.Minimized
	if showFrame and not self.Frame.Visible then
		popIn(self.UIScale, self._scale)
	end
	self.Frame.Visible = showFrame
	if self.MiniBar then
		local showMini = visible and self.Minimized == true
		if showMini and not self.MiniBar.Visible then
			popIn(self.MiniBar.UIScale, self._scale)
		end
		self.MiniBar.Visible = showMini
	end
end

function Window:ToggleVisible()
	if self.Minimized and not self.Hidden then
		self:Restore()
		return
	end
	self:SetVisible(self.Hidden == true)
end

function Window:_buildToggleButton()
	local sizes, colors = Theme.Sizes, Theme.Colors
	local button = Create.new("TextButton", {
		Name = "ToggleButton",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(sizes.ToggleButton / 2 + 12, sizes.ToggleTop),
		Size = UDim2.fromOffset(sizes.ToggleButton, sizes.ToggleButton),
		BackgroundColor3 = colors.Bar,
		ZIndex = 10,
		Parent = self.Gui,
		Create.new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		Create.new("UIStroke", { Color = lineColor(), Transparency = LINE_TRANSPARENCY, Thickness = 1 }),
	})
	local icon = Create.new("ImageLabel", {
		Name = "Icon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(sizes.ToggleIcon, sizes.ToggleIcon),
		ImageColor3 = colors.Text,
		ZIndex = 11,
		Parent = button,
	})
	Icons.Apply(icon, "layout-grid")

	-- Touch has no hover: give the press itself a quiet surface change.
	button.InputBegan:Connect(function(input)
		if PRESS[input.UserInputType] then
			Motion.Apply(button, { BackgroundColor3 = colors.Selected }, true)
		end
	end)
	button.InputEnded:Connect(function(input)
		if PRESS[input.UserInputType] then
			Motion.Apply(button, { BackgroundColor3 = colors.Bar }, true)
		end
	end)

	local drag = self:_makeDraggable({ button }, button)
	button.Activated:Connect(function()
		if drag.Moved then
			drag.Moved = false
			return
		end
		self:ToggleVisible()
	end)
	self.ToggleButton = button
end

function Window:SaveConfig(name)
	return self.Config:Save(name)
end

function Window:LoadConfig(name)
	return self.Config:Load(name)
end

function Window:SetFooter(text)
	self.Footer.Text = text
end

function Window:AddSection(options)
	return self.Sidebar:AddSection(options)
end

function Window:AddPage(options)
	return self:AddSection(options.Section or ""):AddPage(options)
end

function Window:GetPage(name)
	return self.Pages[name]
end

function Window:SelectPage(name)
	if not self.Pages[name] then
		warn("UILib: no page named " .. tostring(name))
		return
	end
	self._userPicked = true
	self:_show(name, true)
end

function Window:_setPremium(meta)
	local premium = Backend.IsPremium(meta)
	if type(self._isPremium) == "function" then
		local ok, result = pcall(self._isPremium, meta)
		if ok then
			premium = result == true
		end
	elseif type(self._isPremium) == "boolean" then
		premium = self._isPremium
	end
	self.Premium = premium
	if self._library then
		self._library.Premium = premium
	end
	Premium.Refresh(self)
end

function Window:IsPremium()
	return self.Premium == true
end

function Window:SetPremium(on)
	self._isPremium = on == true
	self:_setPremium(nil)
end

function Window:PromptPremium()
	Premium.Prompt(self)
end

function Window:OnClose(callback)
	table.insert(self._onClose, callback)
end

function Window:Destroy()
	if self.Destroyed then
		return
	end
	if self.Config then
		self.Config:Flush()
	end
	self.Destroyed = true

	for _, callback in self._onClose do
		task.spawn(callback)
	end
	table.clear(self._onClose)

	for _, page in self.Pages do
		for _, group in page.Groups do
			for _, element in group.Elements do
				if type(element.Destroy) == "function" then
					pcall(element.Destroy, element)
				end
				element.Callback = nil
				element.Value = nil
			end
			table.clear(group.Elements)
		end
		table.clear(page.Groups)
	end

	self.Gui:Destroy()
	table.clear(self.Pages)
	self.SelectedPage = nil
end

function Window:_makeDraggable(handles, target)
	target = target or self.Frame
	local state = { Moved = false }
	local dragInput, startPointer, startPosition
	-- Global input listeners live only while a drag is in progress.
	local live = {}

	local function stop()
		dragInput = nil
		for _, connection in live do
			connection:Disconnect()
		end
		table.clear(live)
	end

	local function clamp(value, size, screen)
		if size >= screen then
			return value
		end
		return math.clamp(value, size / 2, screen - size / 2)
	end

	local function move(input)
		local delta = input.Position - startPointer
		if not state.Moved then
			if math.abs(delta.X) + math.abs(delta.Y) <= DRAG_THRESHOLD then
				return
			end
			state.Moved = true
		end
		local screen, size = self.Gui.AbsoluteSize, target.AbsoluteSize
		local x = clamp(startPosition.X.Scale * screen.X + startPosition.X.Offset + delta.X, size.X, screen.X)
		local y = clamp(startPosition.Y.Scale * screen.Y + startPosition.Y.Offset + delta.Y, size.Y, screen.Y)
		Motion.Apply(target, { Position = UDim2.fromOffset(x, y) }, true, Theme.Motion.DragDuration, Theme.Motion.DragStyle)
	end

	local function begin(input)
		if dragInput or self.Destroyed or not PRESS[input.UserInputType] then
			return
		end
		dragInput = input
		startPointer = input.Position
		startPosition = target.Position
		state.Moved = false
		table.insert(live, UserInputService.InputChanged:Connect(function(changed)
			if changed == dragInput then
				move(changed)
			elseif dragInput.UserInputType == MOUSE and changed.UserInputType == Enum.UserInputType.MouseMovement then
				move(changed)
			end
		end))
		table.insert(live, UserInputService.InputEnded:Connect(function(ended)
			if ended == dragInput or (dragInput.UserInputType == MOUSE and ended.UserInputType == MOUSE) then
				stop()
			end
		end))
	end

	for _, handle in handles do
		handle.InputBegan:Connect(begin)
	end
	self.Gui.Destroying:Connect(stop)
	return state
end

function Window:_buildMiniBar()
	local sizes, colors = Theme.Sizes, Theme.Colors
	self.MiniBar = Create.new("TextButton", {
		Name = "Minimized",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, sizes.MiniTop + sizes.MiniHeight / 2),
		Size = UDim2.fromOffset(sizes.MiniWidth, sizes.MiniHeight),
		BackgroundColor3 = colors.Bar,
		Visible = false,
		Parent = self.Gui,
		Create.new("UICorner", { CornerRadius = UDim.new(0, sizes.MiniRadius) }),
		Create.new("UIStroke", { Color = lineColor(), Transparency = LINE_TRANSPARENCY, Thickness = 1 }),
		Create.new("UIScale", { Scale = self._scale }),
	})

	Create.new("TextLabel", {
		Name = "Title",
		Position = UDim2.fromOffset(sizes.MiniPad, 0),
		Size = UDim2.new(1, -(sizes.MiniPad * 2 + sizes.CloseIconSize + 6), 1, 0),
		FontFace = Theme.Fonts.Title,
		Text = self.Title.Text,
		TextSize = Theme.TextSizes.Mini,
		TextColor3 = colors.Text,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = self.MiniBar,
	})

	local icon = Create.new("ImageLabel", {
		Name = "Icon",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -sizes.MiniPad, 0.5, 0),
		Size = UDim2.fromOffset(sizes.CloseIconSize, sizes.CloseIconSize),
		ImageColor3 = colors.Muted,
		Parent = self.MiniBar,
	})
	Icons.Apply(icon, "maximize-2")

	local function hover(on, animate)
		Motion.Apply(self.MiniBar, { BackgroundColor3 = if on then colors.Selected else colors.Bar }, animate)
		Motion.Apply(icon, { ImageColor3 = if on then colors.Text else colors.Muted }, animate)
	end
	self._miniHover = hover
	self.MiniBar.MouseEnter:Connect(function()
		hover(true, true)
	end)
	self.MiniBar.MouseLeave:Connect(function()
		hover(false, true)
	end)

	local drag = self:_makeDraggable({ self.MiniBar }, self.MiniBar)
	self.MiniBar.Activated:Connect(function()
		if drag.Moved then
			drag.Moved = false
			return
		end
		self:Restore()
	end)
end

function Window:Minimize()
	if self.Minimized or self.Destroyed then
		return
	end
	self.Minimized = true
	if not self.MiniBar then
		self:_buildMiniBar()
	end
	self.Search:_hide()
	self.Search:Collapse()
	self.Frame.Visible = false
	if self.Hidden then
		return
	end
	popIn(self.MiniBar.UIScale, self._scale)
	self.MiniBar.Visible = true
end

function Window:Restore()
	if not self.Minimized or self.Destroyed then
		return
	end
	self.Minimized = false
	-- The bar is hidden under the pointer, so MouseLeave never fires: reset its hover.
	self._miniHover(false, false)
	self.MiniBar.Visible = false
	if self.Hidden then
		return
	end
	popIn(self.UIScale, self._scale)
	self.Frame.Visible = true
end

function Window:ToggleMinimize()
	if self.Minimized then
		self:Restore()
	else
		self:Minimize()
	end
end

function Window:_show(name, animate)
	local previous = self.Pages[self.SelectedPage]
	if previous then
		previous:SetSelected(false, animate)
	end
	local page = self.Pages[name]
	page:SetSelected(true, animate)
	self.Sidebar:Highlight(page.Button, animate)
	self.SelectedPage = name
	self:_paintPageHeader(page, animate)
end

-- Fades the page name out while the search field is open over it.
function Window:_setPageHeaderShown(on)
	if not self.PageHeader then
		return
	end
	local transparency = if on then 0 else 1
	for _, label in { self.PageTitle, self.PageSlash, self.PageDescription } do
		Motion.Apply(label, { TextTransparency = transparency }, true)
	end
end

function Window:_paintPageHeader(page, animate)
	if not self.PageTitle or self.Pages[self.SelectedPage] ~= page then
		return
	end
	local description = page.DescriptionText or ""
	self.PageTitle.Text = page.TitleText or page.Name
	self.PageDescription.Text = description
	self.PageDescription.Visible = description ~= ""
	self.PageSlash.Visible = description ~= ""
	if animate then
		-- Quick fade so switching pages reads as a change, not a jump.
		self.PageTitle.TextTransparency = 0.6
		self.PageDescription.TextTransparency = 0.6
		self.PageSlash.TextTransparency = 0.6
		Motion.Apply(self.PageSlash, { TextTransparency = 0 }, true)
		Motion.Apply(self.PageTitle, { TextTransparency = 0 }, true)
		Motion.Apply(self.PageDescription, { TextTransparency = 0 }, true)
	end
end

function Window:_addPage(options, layoutOrder)
	local name = options.Name
	if self.Pages[name] then
		return self.Pages[name]
	end

	if not self._pageTitles and options.Title == nil then
		options = table.clone(options)
		options.Title = false
	elseif self._pageHeader == "Top" then
		-- The name lives in the header bar; the page itself starts with its boxes.
		options = table.clone(options)
		options._HeaderTitle = true
	end
	local page = Page.new(options)
	page.Window = self
	page.LayoutOrder = layoutOrder
	page.Button = PageButton.new(options, layoutOrder)
	page.Button.Frame.Parent = self.Sidebar.Items
	page.Frame.Parent = self.Content
	self.Pages[name] = page

	page.Button.Activated:Connect(function()
		self:SelectPage(name)
	end)

	if not self._userPicked then
		local current = self.Pages[self.SelectedPage]
		local default = self._defaultPage
		if not current or name == default or (not default and layoutOrder < current.LayoutOrder) then
			self:_show(name)
		end
	end
	return page
end

return Window
