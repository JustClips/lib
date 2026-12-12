local import = ...
local Theme = import("Theme")
local Icons = import("Icons")
local Motion = import("Motion")
local Create = import("Util/Create")
local Object = import("Util/Object")

local UserInputService = game:GetService("UserInputService")

local PRESS = { [Enum.UserInputType.MouseButton1] = true, [Enum.UserInputType.Touch] = true }
-- Inner rows sit inside 4px of padding, so their corners follow the outer radius.
local INSET = 4

local Search = {}

local function matches(text, query)
	return string.find(string.lower(tostring(text)), query, 1, true) ~= nil
end

local function inside(gui, position)
	local origin, size = gui.AbsolutePosition, gui.AbsoluteSize
	return position.X >= origin.X and position.X <= origin.X + size.X and position.Y >= origin.Y and position.Y <= origin.Y + size.Y
end

-- Search is a magnifier button in the header's third button slot (left of – and X).
-- Tapping it grows a field leftwards over the header; the page name fades out
-- while it is open. Distance from the window's right edge to that slot's right
-- edge, using the same maths as Window's headerButton.
function Search.RightInset()
	local sizes = Theme.Sizes
	local slotRight = sizes.ContentPadX - (sizes.CloseSize - sizes.CloseIconSize) / 2 + 2 * (sizes.CloseSize + 2)
	-- The button is CloseSize wide; the field is SearchHeight tall. Centre them alike.
	return slotRight + (sizes.CloseSize - sizes.SearchHeight) / 2
end

-- Width of the collapsed button (square, the field's height).
function Search.ButtonWidth()
	return Theme.Sizes.SearchHeight
end

function Search.new(window)
	local sizes, colors = Theme.Sizes, Theme.Colors
	local self = Object({ Window = window, _rows = {}, _results = {}, _count = 0, _connections = {} }, Search)

	self.Frame = Create.new("Frame", {
		Name = "Search",
		-- Right side of the header, just left of the minimize button, so the left
		-- side is free for the current page's name.
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -Search.RightInset(), 0.5, 0),
		Size = UDim2.fromOffset(Search.ButtonWidth(), sizes.SearchHeight),
		BackgroundColor3 = colors.Search,
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = window.Header,
		Create.new("UICorner", { CornerRadius = UDim.new(0, sizes.SearchRadius) }),
	})
	self._boxStroke = Create.new("UIStroke", {
		Color = colors.GroupStroke,
		Thickness = 1,
		Transparency = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = self.Frame,
	})

	-- Same inset in both states, so the icon never moves inside the button.
	local iconPad = math.floor((sizes.SearchHeight - sizes.SearchIconSize) / 2)
	self._icon = Create.new("ImageLabel", {
		Name = "Icon",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, iconPad, 0.5, 0),
		Size = UDim2.fromOffset(sizes.SearchIconSize, sizes.SearchIconSize),
		ImageColor3 = colors.Muted,
		Parent = self.Frame,
	})
	Icons.Apply(self._icon, "search")

	local textX = iconPad + sizes.SearchIconSize + 6
	self.Box = Create.new("TextBox", {
		Name = "Input",
		Position = UDim2.fromOffset(textX, 0),
		Size = UDim2.new(1, -(textX + iconPad), 1, 0),
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		ClipsDescendants = true,
		Text = "",
		PlaceholderText = "Search",
		PlaceholderColor3 = colors.Muted,
		FontFace = Theme.Fonts.Element,
		TextSize = Theme.TextSizes.Search,
		TextColor3 = colors.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		Visible = false,
		Parent = self.Frame,
	})

	-- The button: covers the collapsed square, hidden while the field is open.
	self.Button = Create.new("TextButton", {
		Name = "Open",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = self.Frame,
	})
	self.Expanded = false
	self.Button.MouseEnter:Connect(function()
		if not self.Expanded then
			Motion.Apply(self.Frame, { BackgroundTransparency = 0 }, true)
			Motion.Apply(self._icon, { ImageColor3 = colors.Text }, true)
		end
	end)
	self.Button.MouseLeave:Connect(function()
		if not self.Expanded then
			Motion.Apply(self.Frame, { BackgroundTransparency = 1 }, true)
			Motion.Apply(self._icon, { ImageColor3 = colors.Muted }, true)
		end
	end)
	self.Button.Activated:Connect(function()
		self:Expand()
	end)

	self.Results = Create.new("Frame", {
		Name = "SearchResults",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -Search.RightInset(), 0, sizes.HeaderHeight + 4 - sizes.ResultsSlide),
		Size = UDim2.fromOffset(sizes.ResultsWidth, 0),
		BackgroundColor3 = colors.Results,
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Visible = false,
		ZIndex = 10,
		Parent = window.Frame,
		Create.new("UICorner", { CornerRadius = UDim.new(0, sizes.SearchRadius) }),
		Create.Padding(INSET, INSET, INSET, INSET),
		Create.List(Enum.FillDirection.Vertical, 0),
	})

	self._stroke = Create.new("UIStroke", {
		Color = colors.GroupStroke,
		Thickness = 1,
		Transparency = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = self.Results,
	})
	self._token = 0
	self.Shown = false

	local function focusStyle(focused)
		Motion.Apply(self._boxStroke, { Color = if focused then colors.CheckBorder else colors.GroupStroke }, true)
		Motion.Apply(self._icon, { ImageColor3 = if focused then colors.HoverText else colors.Muted }, true)
	end

	self.Box:GetPropertyChangedSignal("Text"):Connect(function()
		self:_update()
	end)
	self.Box.Focused:Connect(function()
		focusStyle(true)
		self:_update()
	end)
	self.Box.FocusLost:Connect(function(enterPressed)
		focusStyle(false)
		if enterPressed then
			local result = self._results[self._active or 1]
			if result and result.Page then
				self:_open(result)
				return
			end
		end
		-- Nothing typed: fold back into the button so the page name returns.
		if string.match(self.Box.Text, "^%s*$") then
			self:Collapse()
		end
	end)

	table.insert(self._connections, UserInputService.InputBegan:Connect(function(input)
		if not self.Shown then
			return
		end
		if PRESS[input.UserInputType] then
			task.defer(function()
				if self.Shown and not inside(self.Results, input.Position) and not inside(self.Frame, input.Position) then
					self:_hide()
					self:Collapse()
				end
			end)
		elseif input.UserInputType == Enum.UserInputType.Keyboard and self.Box:IsFocused() then
			local key = input.KeyCode
			if key == Enum.KeyCode.Down then
				self:_move(1)
			elseif key == Enum.KeyCode.Up then
				self:_move(-1)
			elseif key == Enum.KeyCode.Escape then
				self:_hide()
				self.Box.Text = ""
				self.Box:ReleaseFocus()
				self:Collapse()
			end
		end
	end))
	self.Frame.Destroying:Connect(function()
		for _, connection in self._connections do
			connection:Disconnect()
		end
		table.clear(self._connections)
		self._token += 1
	end)

	return self
end

function Search:Expand()
	if self.Expanded then
		self.Box:CaptureFocus()
		return
	end
	local sizes, colors = Theme.Sizes, Theme.Colors
	self.Expanded = true
	self.Button.Visible = false
	self.Box.Visible = true
	Motion.Apply(self.Frame, { Size = UDim2.fromOffset(sizes.SearchWidth, sizes.SearchHeight), BackgroundTransparency = 0 }, true)
	Motion.Apply(self._boxStroke, { Transparency = 0 }, true)
	Motion.Apply(self._icon, { ImageColor3 = colors.HoverText }, true)
	if self.Window._setPageHeaderShown then
		self.Window:_setPageHeaderShown(false)
	end
	self.Box:CaptureFocus()
end

function Search:Collapse()
	if not self.Expanded then
		return
	end
	local sizes, colors = Theme.Sizes, Theme.Colors
	self.Expanded = false
	self.Box.Visible = false
	self.Button.Visible = true
	if self.Box:IsFocused() then
		self.Box:ReleaseFocus()
	end
	Motion.Apply(self.Frame, { Size = UDim2.fromOffset(Search.ButtonWidth(), sizes.SearchHeight), BackgroundTransparency = 1 }, true)
	Motion.Apply(self._boxStroke, { Transparency = 1 }, true)
	Motion.Apply(self._icon, { ImageColor3 = colors.Muted }, true)
	if self.Window._setPageHeaderShown then
		self.Window:_setPageHeaderShown(true)
	end
end

function Search:Find(query)
	query = string.lower(query)
	local results = {}
	local pages = {}
	for _, page in self.Window.Pages do
		table.insert(pages, page)
	end
	table.sort(pages, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)

	for _, page in pages do
		if matches(page.Name, query) then
			table.insert(results, { Text = page.Name, Path = "Page", Page = page })
		end
		for _, group in page.Groups do
			if matches(group.Name, query) then
				table.insert(results, { Text = group.Name, Path = page.Name, Page = page, Group = group })
			end
			for _, element in group.Elements do
				if matches(element.Name, query) then
					table.insert(results, {
						Text = element.Name,
						Path = page.Name .. " › " .. group.Name,
						Page = page,
						Group = group,
						Element = element,
					})
				end
			end
		end
	end
	return results
end

-- Rows are pooled: typing only rewrites text and visibility, so the list never
-- flickers and a row under the cursor keeps its hover state between keystrokes.
function Search:_clear()
	for _, row in self._rows do
		row.Frame.Visible = false
		row.Result = nil
	end
	self._count = 0
	self._active = nil
	table.clear(self._results)
end

function Search:_update()
	local query = string.match(self.Box.Text, "^%s*(.-)%s*$")
	if query == "" then
		self:_hide()
		return
	end

	local found = self:Find(query)
	local count = math.min(#found, Theme.Sizes.MaxResults)
	table.clear(self._results)
	for index = 1, count do
		self._results[index] = found[index]
	end

	if count == 0 then
		self:_fill(1, { Text = "No results", Path = "" })
		count = 1
	else
		for index = 1, count do
			self:_fill(index, found[index])
		end
	end
	for index = count + 1, #self._rows do
		self._rows[index].Frame.Visible = false
		self._rows[index].Result = nil
	end
	self._count = count
	self:_setActive(if self._results[1] then 1 else nil, false)
	self:_show(count)
end

function Search:_show(count)
	local sizes = Theme.Sizes
	self._token += 1
	if not self.Shown then
		self.Shown = true
		self.Results.Visible = true
	end
	Motion.Apply(self.Results, {
		Size = UDim2.fromOffset(sizes.ResultsWidth, count * sizes.ResultHeight + INSET * 2),
		Position = UDim2.new(1, -Search.RightInset(), 0, sizes.HeaderHeight + 4),
		BackgroundTransparency = 0,
	}, true)
	Motion.Apply(self._stroke, { Transparency = 0 }, true)
end

function Search:_hide()
	if not self.Shown then
		return
	end
	local sizes = Theme.Sizes
	self.Shown = false
	self._token += 1
	local token = self._token
	local animate = Motion.Enabled
	Motion.Apply(self.Results, {
		Size = UDim2.fromOffset(sizes.ResultsWidth, 0),
		Position = UDim2.new(1, -Search.RightInset(), 0, sizes.HeaderHeight + 4 - sizes.ResultsSlide),
		BackgroundTransparency = 1,
	}, animate)
	Motion.Apply(self._stroke, { Transparency = 1 }, animate)

	local function finish()
		-- A newer show/hide (or Destroy) bumps the token, so a stale close never
		-- hides a list that was reopened while it was still closing.
		if self._token == token and self.Results.Parent then
			self.Results.Visible = false
			self:_clear()
		end
	end
	if animate then
		Motion.Delay(Theme.Motion.Duration, finish)
	else
		finish()
	end
end

function Search:_move(step)
	local count = #self._results
	if count == 0 then
		return
	end
	local index = ((self._active or 0) + step - 1) % count + 1
	self:_setActive(index, true)
end

function Search:_setActive(index, animate)
	local colors = Theme.Colors
	self._active = index
	for i, row in self._rows do
		local on = i == index and row.Result ~= nil
		Motion.Apply(row.Frame, { BackgroundTransparency = if on then 0 else 1 }, animate)
		if row.Result then
			Motion.Apply(row.Name, { TextColor3 = if on then colors.Text else colors.ElementText }, animate)
		end
	end
end

function Search:_fill(index, result)
	local row = self._rows[index] or self:_row(index)
	local colors = Theme.Colors
	row.Result = if result.Page then result else nil
	row.Name.Text = result.Text
	row.Name.TextColor3 = if result.Page then colors.ElementText else colors.Muted
	row.Path.Text = result.Path
	row.Frame.BackgroundTransparency = 1
	row.Frame.Visible = true
	return row
end

function Search:_row(index)
	local sizes, colors = Theme.Sizes, Theme.Colors
	local frame = Create.new("TextButton", {
		Name = "Result",
		LayoutOrder = index,
		Size = UDim2.new(1, 0, 0, sizes.ResultHeight),
		BackgroundColor3 = colors.ResultHover,
		BackgroundTransparency = 1,
		ZIndex = 10,
		Parent = self.Results,
		Create.new("UICorner", { CornerRadius = UDim.new(0, math.max(sizes.SearchRadius - INSET, 3)) }),
		Create.Padding(8, 8),
	})

	local name = Create.new("TextLabel", {
		Name = "Name",
		Size = UDim2.new(0.55, -4, 1, 0),
		FontFace = Theme.Fonts.Element,
		TextSize = Theme.TextSizes.Element,
		TextColor3 = colors.ElementText,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 10,
		Parent = frame,
	})

	local path = Create.new("TextLabel", {
		Name = "Path",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.45, -4, 1, 0),
		FontFace = Theme.Fonts.Mono,
		TextSize = Theme.TextSizes.ResultPath,
		TextColor3 = colors.SectionLabel,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 10,
		Parent = frame,
	})

	local row = { Frame = frame, Name = name, Path = path }
	self._rows[index] = row

	frame.MouseEnter:Connect(function()
		if row.Result and self._active ~= index then
			self:_setActive(index, true)
		end
	end)
	frame.Activated:Connect(function()
		if row.Result then
			self:_open(row.Result)
		end
	end)
	return row
end

function Search:_open(result)
	self:_hide()
	self.Box.Text = ""
	self.Box:ReleaseFocus()
	self:Collapse()
	self.Window:SelectPage(result.Page.Name)
	if result.Group then
		if result.Group.Collapsed then
			result.Group:SetCollapsed(false, false)
		end
		task.defer(function()
			result.Page:Reveal(result.Group, result.Element, self.Window.UIScale.Scale)
		end)
	end
end

return Search
