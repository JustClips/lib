local import = ...
local Theme = import("Theme")
local Icons = import("Icons")
local Motion = import("Motion")
local Create = import("Util/Create")
local Parts = import("Util/Parts")
local Object = import("Util/Object")

local Dropdown = {}

-- Space between the row and the open list, and the list's inner padding (4px grid).
local PANEL_GAP = 4
local LIST_PAD = 4

function Dropdown.new(group, options, order)
	local sizes, colors = Theme.Sizes, Theme.Colors
	local trailing = Parts.Trailing(options.Accessory)
	local self = Object({
		Name = options.Name,
		Multi = options.Multi == true,
		Searchable = options.Search ~= false,
		Query = "",
		Options = {},
		Opened = false,
		_rows = {},
		_selected = {},
		_token = 0,
	}, Dropdown)

	-- The Frame is exactly one row tall while closed and grows by the list height
	-- while open. Its height is set explicitly (no AutomaticSize, no UIListLayout)
	-- so the open/close tween never fights a layout, and anything parented to it
	-- with a scale size (the Premium overlay) covers the row, not a huge area.
	self.Frame = Create.new("Frame", {
		Name = "Dropdown_" .. options.Name,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, sizes.ElementHeight),
		BackgroundTransparency = 1,
		Parent = group.Body,
	})

	self.Header = Create.new("TextButton", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, sizes.ElementHeight),
		BackgroundTransparency = 1,
		Parent = self.Frame,
	})

	self.Label = Create.new("TextLabel", {
		Name = "Label",
		Size = UDim2.new(1 - sizes.SliderBarWidth, -(trailing + 6), 1, 0),
		FontFace = Theme.Fonts.Element,
		Text = options.Name,
		TextSize = Theme.TextSizes.Element,
		TextColor3 = colors.ElementText,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = self.Header,
	})
	Parts.ClipLabel(self.Label)

	self.Selector = Create.new("Frame", {
		Name = "Selector",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -trailing, 0.5, 0),
		Size = UDim2.new(sizes.SliderBarWidth, 0, 0, sizes.DropdownHeight),
		BackgroundColor3 = colors.Track,
		BorderSizePixel = 0,
		Parent = self.Header,
		Create.new("UICorner", { CornerRadius = UDim.new(0, sizes.DropdownRadius) }),
	})

	self.ValueLabel = Create.new("TextLabel", {
		Name = "Value",
		Position = UDim2.fromOffset(sizes.DropdownPad, 0),
		Size = UDim2.new(1, -(sizes.DropdownPad * 2 + sizes.ChevronSize + 4), 1, 0),
		FontFace = Theme.Fonts.Value,
		TextSize = Theme.TextSizes.Dropdown,
		TextColor3 = colors.Text,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = self.Selector,
	})

	self.Chevron = Create.new("ImageLabel", {
		Name = "Chevron",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -sizes.DropdownPad, 0.5, 0),
		Size = UDim2.fromOffset(sizes.ChevronSize, sizes.ChevronSize),
		ImageColor3 = colors.Muted,
		Parent = self.Selector,
	})
	Icons.Apply(self.Chevron, "chevron-down")

	self.Panel = Create.new("Frame", {
		Name = "Options",
		Position = UDim2.fromOffset(0, sizes.ElementHeight + PANEL_GAP),
		Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = colors.Track,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Visible = false,
		Parent = self.Frame,
		Create.new("UICorner", { CornerRadius = UDim.new(0, sizes.DropdownRadius) }),
	})

	local top = if self.Searchable then sizes.DropdownSearchHeight + 4 else 0
	self.List = Create.new("ScrollingFrame", {
		Name = "List",
		Position = UDim2.fromOffset(0, top),
		Size = UDim2.new(1, 0, 1, -top),
		ScrollBarImageColor3 = colors.CheckBorder,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
		Parent = self.Panel,
		Create.Padding(LIST_PAD, LIST_PAD, LIST_PAD, LIST_PAD),
		Create.List(Enum.FillDirection.Vertical, 0),
	})

	if self.Searchable then
		self:_buildSearch()
	end

	self.Empty = Create.new("TextLabel", {
		Name = "Empty",
		LayoutOrder = 1000000,
		Size = UDim2.new(1, 0, 0, sizes.OptionHeight),
		FontFace = Theme.Fonts.Element,
		Text = "No results",
		TextSize = Theme.TextSizes.Dropdown,
		TextColor3 = colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = false,
		Parent = self.List,
	})

	self.Row = self.Header
	self.Header.Activated:Connect(function()
		if self.Opened then
			self:Close()
		else
			self:Open()
		end
	end)

	Parts.Attach(self, self.Header, options)
	Parts.Hover(self, self.Header, function(hovered)
		Motion.Apply(self.Selector, { BackgroundColor3 = if hovered then colors.TrackHover else colors.Track }, true)
		Motion.Apply(self.Chevron, { ImageColor3 = if hovered then colors.Text else colors.Muted }, true)
	end)
	-- A Premium lock added while the list is open would sit over the open list:
	-- fold it first so the lock only ever covers the row.
	self.Frame.ChildAdded:Connect(function(child)
		if child.Name == "PremiumLock" and self.Opened then
			self:Close()
		end
	end)
	self.Frame.Destroying:Connect(function()
		self.Opened = false
		self._token += 1
	end)

	self:SetOptions(options.Options or {})
	if options.Default ~= nil then
		self:_select(options.Default)
	end
	self.Callback = options.Callback
	return self
end

function Dropdown:_buildSearch()
	local sizes, colors = Theme.Sizes, Theme.Colors
	local pad = sizes.DropdownPad
	local iconSize = sizes.DropdownSearchIcon

	self.SearchFrame = Create.new("Frame", {
		Name = "Search",
		Position = UDim2.fromOffset(LIST_PAD, LIST_PAD),
		Size = UDim2.new(1, -LIST_PAD * 2, 0, sizes.DropdownSearchHeight),
		BackgroundColor3 = colors.Search,
		BorderSizePixel = 0,
		Parent = self.Panel,
		Create.new("UICorner", { CornerRadius = UDim.new(0, sizes.DropdownRadius - 2) }),
	})

	local icon = Create.new("ImageLabel", {
		Name = "Icon",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, pad, 0.5, 0),
		Size = UDim2.fromOffset(iconSize, iconSize),
		ImageColor3 = colors.Muted,
		Parent = self.SearchFrame,
	})
	Icons.Apply(icon, "search")

	self.SearchBox = Create.new("TextBox", {
		Name = "Box",
		Position = UDim2.fromOffset(pad + iconSize + 6, 0),
		Size = UDim2.new(1, -(pad * 2 + iconSize + 6), 1, 0),
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		FontFace = Theme.Fonts.Element,
		PlaceholderText = "Search...",
		PlaceholderColor3 = colors.Muted,
		Text = "",
		TextColor3 = colors.Text,
		TextSize = Theme.TextSizes.Dropdown,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = self.SearchFrame,
	})

	self.SearchBox:GetPropertyChangedSignal("Text"):Connect(function()
		self:Filter(self.SearchBox.Text)
	end)
	self.SearchBox.Focused:Connect(function()
		Motion.Apply(icon, { ImageColor3 = colors.Accent }, true)
	end)
	self.SearchBox.FocusLost:Connect(function()
		Motion.Apply(icon, { ImageColor3 = colors.Muted }, true)
	end)
end

function Dropdown:Filter(query)
	self.Query = string.lower(tostring(query or ""))
	local shown = 0
	for _, row in self._rows do
		local match = self.Query == "" or string.find(string.lower(tostring(row.Option)), self.Query, 1, true) ~= nil
		row.Button.Visible = match
		if match then
			shown += 1
		end
	end
	self.Empty.Visible = shown == 0 and #self._rows > 0
	self.List.CanvasPosition = Vector2.zero
	if self.Opened then
		self:_layout(true)
	end
	return shown
end

function Dropdown:_shownCount()
	local shown = 0
	for _, row in self._rows do
		if row.Button.Visible then
			shown += 1
		end
	end
	return shown
end

-- Resizes the row Frame and the list together so the group below moves with the list.
function Dropdown:_resize(panelHeight, animate)
	local rowHeight = Theme.Sizes.ElementHeight
	local frameHeight = if panelHeight > 0 then rowHeight + PANEL_GAP + panelHeight else rowHeight
	Motion.Apply(self.Panel, { Size = UDim2.new(1, 0, 0, panelHeight) }, animate)
	Motion.Apply(self.Frame, { Size = UDim2.new(1, 0, 0, frameHeight) }, animate)
end

function Dropdown:_layout(animate)
	local sizes = Theme.Sizes
	if #self.Options == 0 then
		self.Panel.Visible = false
		self:_resize(0, false)
		return
	end
	local shown = self:_shownCount()
	local rows = math.max(math.min(shown, sizes.MaxVisibleOptions), if self.Empty.Visible then 1 else 0)
	local height = rows * sizes.OptionHeight + LIST_PAD * 2
	if self.Searchable then
		height += sizes.DropdownSearchHeight + LIST_PAD
	end
	-- Only show a scrollbar when the list actually scrolls.
	self.List.ScrollBarThickness = if shown > sizes.MaxVisibleOptions then 2 else 0
	self.Panel.Visible = true
	self:_resize(height, animate)
end

function Dropdown:SetOptions(list)
	for _, row in self._rows do
		row.Button:Destroy()
	end
	table.clear(self._rows)
	self.Options = table.clone(list)

	for index, option in self.Options do
		table.insert(self._rows, self:_row(option, index))
	end

	local kept = {}
	for _, option in self.Options do
		if self._selected[option] then
			kept[option] = true
		end
	end
	self._selected = kept
	self:_refresh(false)
	self:Filter(if self.SearchBox then self.SearchBox.Text else "")
	if self.Opened then
		self:Open()
	end
end

function Dropdown:_row(option, index)
	local sizes, colors = Theme.Sizes, Theme.Colors
	local button = Create.new("TextButton", {
		Name = "Option",
		LayoutOrder = index,
		Size = UDim2.new(1, 0, 0, sizes.OptionHeight),
		-- OptionHover matches the list's Track fill, so the hover would be invisible.
		BackgroundColor3 = colors.TrackHover,
		BackgroundTransparency = 1,
		Parent = self.List,
		Create.new("UICorner", { CornerRadius = UDim.new(0, sizes.DropdownRadius - 2) }),
	})

	local pad = sizes.DropdownPad
	local box, stroke, check
	if self.Multi then
		box = Create.new("Frame", {
			Name = "Box",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -pad, 0.5, 0),
			Size = UDim2.fromOffset(sizes.CheckBoxSize, sizes.CheckBoxSize),
			BackgroundColor3 = colors.CheckBox,
			BorderSizePixel = 0,
			Parent = button,
			Create.new("UICorner", { CornerRadius = UDim.new(0, sizes.CheckBoxRadius) }),
		})
		stroke = Create.new("UIStroke", { Color = colors.CheckBorder, Thickness = 1, Parent = box })
		check = Create.new("ImageLabel", {
			Name = "Check",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(sizes.CheckBoxIcon, sizes.CheckBoxIcon),
			-- Drawn on the box's silver fill when ticked.
			ImageColor3 = colors.OnAccent,
			ImageTransparency = 1,
			Parent = box,
		})
	else
		check = Create.new("ImageLabel", {
			Name = "Check",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -pad, 0.5, 0),
			Size = UDim2.fromOffset(sizes.OptionCheckSize, sizes.OptionCheckSize),
			ImageColor3 = colors.Accent,
			ImageTransparency = 1,
			Parent = button,
		})
	end
	Icons.Apply(check, "check")

	local marker = if self.Multi then sizes.CheckBoxSize else sizes.OptionCheckSize
	local label = Create.new("TextLabel", {
		Name = "Label",
		Position = UDim2.fromOffset(pad, 0),
		Size = UDim2.new(1, -(pad * 2 + marker + 6), 1, 0),
		FontFace = Theme.Fonts.Element,
		Text = tostring(option),
		TextSize = Theme.TextSizes.Dropdown,
		TextColor3 = colors.Muted,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = button,
	})

	button.MouseEnter:Connect(function()
		Motion.Apply(button, { BackgroundTransparency = 0 }, true)
	end)
	button.MouseLeave:Connect(function()
		Motion.Apply(button, { BackgroundTransparency = 1 }, true)
	end)
	button.Activated:Connect(function()
		if self.Multi then
			self._selected[option] = not self._selected[option] or nil
		else
			self._selected = { [option] = true }
		end
		self:_refresh(true)
		self:_fire()
		if not self.Multi then
			self:Close()
		end
	end)

	return { Option = option, Button = button, Label = label, Check = check, Box = box, Stroke = stroke }
end

function Dropdown:_refresh(animate)
	local colors = Theme.Colors
	local picked = {}
	for _, row in self._rows do
		local on = self._selected[row.Option] == true
		if on then
			table.insert(picked, tostring(row.Option))
		end
		Motion.Apply(row.Check, { ImageTransparency = if on then 0 else 1 }, animate)
		if row.Box then
			Motion.Apply(row.Box, { BackgroundColor3 = if on then colors.Accent else colors.CheckBox }, animate)
			Motion.Apply(row.Stroke, { Color = if on then colors.Accent else colors.CheckBorder }, animate)
		end
		Motion.Apply(row.Label, { TextColor3 = if on then colors.Text else colors.Muted }, animate)
	end

	if self.Multi then
		self.Value = {}
		for _, option in self.Options do
			if self._selected[option] then
				table.insert(self.Value, option)
			end
		end
	else
		self.Value = nil
		for _, option in self.Options do
			if self._selected[option] then
				self.Value = option
			end
		end
	end

	local all = self.Multi and #self.Options > 1 and #picked == #self.Options
	self.ValueLabel.Text = if all then "All" elseif #picked > 0 then table.concat(picked, ", ") else "None"
	self.ValueLabel.TextColor3 = if #picked > 0 then colors.Text else colors.Muted
end

function Dropdown:_fire()
	Parts.Fire(self, self:Get())
end

Dropdown.SetEnabled = Parts.SetEnabled

function Dropdown:_select(value)
	self._selected = {}
	if self.Multi and type(value) == "table" then
		for _, option in value do
			self._selected[option] = true
		end
	elseif value ~= nil then
		self._selected[value] = true
	end
	self:_refresh(true)
end

function Dropdown:Set(value)
	self:_select(value)
	self:_fire()
end

function Dropdown:Get()
	return if self.Multi then table.clone(self.Value) else self.Value
end

function Dropdown:_scrollToSelected()
	local sizes = Theme.Sizes
	if self.Multi or self:_shownCount() <= sizes.MaxVisibleOptions then
		self.List.CanvasPosition = Vector2.zero
		return
	end
	local index = 0
	for _, row in self._rows do
		if row.Button.Visible then
			index += 1
			if self._selected[row.Option] then
				local maxY = (self:_shownCount() - sizes.MaxVisibleOptions) * sizes.OptionHeight
				local y = math.clamp((index - 1) * sizes.OptionHeight, 0, maxY)
				self.List.CanvasPosition = Vector2.new(0, y)
				return
			end
		end
	end
end

function Dropdown:Open()
	if self.Locked or not self.Frame.Parent then
		return
	end
	local wasOpen = self.Opened
	self.Opened = true
	self._token += 1
	if not wasOpen then
		self:_scrollToSelected()
	end
	self:_layout(true)
	Motion.Apply(self.Chevron, { Rotation = 180 }, true)
end

function Dropdown:Close()
	if not self.Opened and not self.Panel.Visible then
		return
	end
	self.Opened = false
	self._token += 1
	local token = self._token
	if self.SearchBox and self.SearchBox:IsFocused() then
		self.SearchBox:ReleaseFocus()
	end
	self:_resize(0, true)
	Motion.Apply(self.Chevron, { Rotation = 0 }, true)

	local function finish()
		if self._token ~= token then
			return
		end
		self.Panel.Visible = false
		-- Setting the text runs Filter through the Text changed signal.
		if self.SearchBox and self.SearchBox.Text ~= "" then
			self.SearchBox.Text = ""
		end
	end
	if Motion.Enabled then
		Motion.Delay(Theme.Motion.Duration, finish)
	else
		finish()
	end
end

function Dropdown:Destroy()
	self.Opened = false
	self._token += 1
	self.Callback = nil
	self.Frame:Destroy()
end

return Dropdown
