local import = ...
local Theme = import("Theme")
local Motion = import("Motion")
local Create = import("Util/Create")
local Parts = import("Util/Parts")
local Object = import("Util/Object")

local UserInputService = game:GetService("UserInputService")

local PRESS = { [Enum.UserInputType.MouseButton1] = true, [Enum.UserInputType.Touch] = true }
local MOVE = { [Enum.UserInputType.MouseMovement] = true, [Enum.UserInputType.Touch] = true }

-- Space between the header row and the panel card.
local GAP = 4

local ColorPicker = {}

local function hueSequence()
	local points = {}
	for index = 0, 6 do
		table.insert(points, ColorSequenceKeypoint.new(index / 6, Color3.fromHSV(index / 6 % 1, 1, 1)))
	end
	return ColorSequence.new(points)
end

-- White/black fades that turn the hue fill into the saturation/value field. These
-- two colours are functional (they define the colour space), not theme colours.
local function overlay(parent, color, rotation, radius, zindex)
	return Create.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color,
		ZIndex = zindex,
		Parent = parent,
		Create.new("UICorner", { CornerRadius = UDim.new(0, radius) }),
		Create.new("UIGradient", {
			Rotation = rotation,
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }),
		}),
	})
end

local function parseHex(text)
	local digits = string.gsub(tostring(text or ""), "[^%x]", "")
	if #digits == 3 then
		digits = string.gsub(digits, "%x", "%0%0")
	end
	if #digits ~= 6 then
		return nil
	end
	local ok, color = pcall(Color3.fromHex, digits)
	return if ok then color else nil
end

local function panelHeight()
	local sizes = Theme.Sizes
	return sizes.PickerPad * 3 + sizes.PickerHeight + sizes.HexHeight
end

function ColorPicker.new(group, options, order)
	local sizes, colors = Theme.Sizes, Theme.Colors
	local pad, radius = sizes.PickerPad, sizes.PickerRadius
	local self = Object({ Name = options.Name, Opened = false, _token = 0 }, ColorPicker)

	-- Explicit height (no UIListLayout / AutomaticSize): the row is exactly one
	-- ElementHeight while closed and grows by the panel while open. Anything parented
	-- to Frame (e.g. the Premium overlay) is therefore never pulled into a layout.
	self.Frame = Create.new("Frame", {
		Name = "ColorPicker_" .. options.Name,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, sizes.ElementHeight),
		BackgroundTransparency = 1,
		Parent = group.Body,
	})

	self.Header = Create.new("TextButton", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, sizes.ElementHeight),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Parent = self.Frame,
	})

	self.Label = Create.new("TextLabel", {
		Name = "Label",
		Size = UDim2.new(1, -Parts.Trailing(true), 1, 0),
		FontFace = Theme.Fonts.Element,
		Text = options.Name,
		TextSize = Theme.TextSizes.Element,
		TextColor3 = colors.ElementText,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = self.Header,
	})
	Parts.ClipLabel(self.Label)

	self.Swatch = Create.new("Frame", {
		Name = "Swatch",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -(sizes.SwitchWidth - sizes.SwatchSize) / 2, 0.5, 0),
		Size = UDim2.fromOffset(sizes.SwatchSize, sizes.SwatchSize),
		Parent = self.Header,
		Create.new("UICorner", { CornerRadius = UDim.new(0, sizes.SwatchRadius) }),
	})
	self.SwatchStroke = Create.new("UIStroke", {
		Color = colors.SwatchStroke,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = self.Swatch,
	})

	-- Panel styled like a website card: near-black fill, thin 1px line.
	-- Inset by 1px so the stroke is never clipped by a parent.
	self.Panel = Create.new("Frame", {
		Name = "Picker",
		Position = UDim2.fromOffset(1, sizes.ElementHeight + GAP),
		Size = UDim2.new(1, -2, 0, 0),
		BackgroundColor3 = colors.Bar,
		ClipsDescendants = true,
		Visible = false,
		Parent = self.Frame,
		Create.new("UICorner", { CornerRadius = UDim.new(0, sizes.DropdownRadius) }),
		Create.new("UIStroke", {
			Color = colors.GroupStroke,
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
	})

	self.Saturation = Create.new("TextButton", {
		Name = "Saturation",
		Position = UDim2.fromOffset(pad, pad),
		Size = UDim2.new(1, -(pad * 3 + sizes.HueWidth), 0, sizes.PickerHeight),
		Text = "",
		AutoButtonColor = false,
		Parent = self.Panel,
		Create.new("UICorner", { CornerRadius = UDim.new(0, radius) }),
	})
	overlay(self.Saturation, Color3.new(1, 1, 1), 0, radius, 1)
	overlay(self.Saturation, Color3.new(0, 0, 0), 270, radius, 2)

	self.Cursor = Create.new("Frame", {
		Name = "Cursor",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(sizes.PickerCursor, sizes.PickerCursor),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = self.Saturation,
		Create.new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		Create.new("UIStroke", { Color = colors.Knob, Thickness = 1.5 }),
	})

	self.Hue = Create.new("TextButton", {
		Name = "Hue",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -pad, 0, pad),
		Size = UDim2.fromOffset(sizes.HueWidth, sizes.PickerHeight),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Text = "",
		AutoButtonColor = false,
		Parent = self.Panel,
		Create.new("UICorner", { CornerRadius = UDim.new(0, radius) }),
		Create.new("UIGradient", { Color = hueSequence(), Rotation = 90 }),
	})

	self.HueBar = Create.new("Frame", {
		Name = "Bar",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.new(1, 4, 0, 3),
		BackgroundColor3 = colors.Knob,
		Parent = self.Hue,
		Create.new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		Create.new("UIStroke", { Color = colors.Box, Thickness = 1, Transparency = 0.4 }),
	})

	self.Hex = Create.new("TextBox", {
		Name = "Hex",
		Position = UDim2.fromOffset(pad, pad * 2 + sizes.PickerHeight),
		Size = UDim2.new(1, -pad * 2, 0, sizes.HexHeight),
		BackgroundColor3 = colors.Track,
		ClearTextOnFocus = false,
		FontFace = Theme.Fonts.Mono,
		Text = "",
		PlaceholderText = "#FFFFFF",
		PlaceholderColor3 = colors.SectionLabel,
		TextSize = Theme.TextSizes.Dropdown,
		TextColor3 = colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		Parent = self.Panel,
		Create.new("UICorner", { CornerRadius = UDim.new(0, radius) }),
		Create.Padding(sizes.DropdownPad, sizes.DropdownPad),
	})
	self.HexStroke = Create.new("UIStroke", {
		Color = colors.Accent,
		Thickness = 1,
		Transparency = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = self.Hex,
	})

	Parts.Hover(self, self.Header, function(hovered)
		Motion.Apply(self.SwatchStroke, { Color = if hovered then colors.SwatchStrokeHover else colors.SwatchStroke }, true)
	end)

	self.Header.Activated:Connect(function()
		if self.Opened then
			self:Close()
		else
			self:Open()
		end
	end)

	self.Hex.Focused:Connect(function()
		Motion.Apply(self.HexStroke, { Transparency = 0.3 }, true)
		Motion.Apply(self.Hex, { TextColor3 = colors.Text }, true)
	end)
	self.Hex.FocusLost:Connect(function()
		Motion.Apply(self.HexStroke, { Transparency = 1 }, true)
		Motion.Apply(self.Hex, { TextColor3 = colors.Muted }, true)
		local color = parseHex(self.Hex.Text)
		if color then
			self:Set(color)
		else
			self:_apply(false)
		end
	end)

	-- Drag: global input connections live only for the duration of one drag.
	local dragging, dragConnections = nil, {}

	local function drag(target, position)
		local origin, size = target.AbsolutePosition, target.AbsoluteSize
		local x = math.clamp((position.X - origin.X) / math.max(size.X, 1), 0, 1)
		local y = math.clamp((position.Y - origin.Y) / math.max(size.Y, 1), 0, 1)
		if target == self.Saturation then
			self._s, self._v = x, 1 - y
		else
			self._h = y
		end
		self:_apply(true)
	end

	local function stopDrag()
		if not dragging then
			return
		end
		dragging = nil
		for _, connection in dragConnections do
			connection:Disconnect()
		end
		table.clear(dragConnections)
		Parts.LockScroll(self.Frame, false)
	end
	self._stopDrag = stopDrag

	for _, target in { self.Saturation, self.Hue } do
		target.InputBegan:Connect(function(input)
			if not PRESS[input.UserInputType] or self.Locked then
				return
			end
			stopDrag()
			dragging = target
			Parts.LockScroll(self.Frame, true)
			dragConnections = {
				UserInputService.InputChanged:Connect(function(moved)
					if dragging and MOVE[moved.UserInputType] then
						drag(dragging, moved.Position)
					end
				end),
				UserInputService.InputEnded:Connect(function(ended)
					if PRESS[ended.UserInputType] then
						stopDrag()
					end
				end),
			}
			drag(target, input.Position)
		end)
	end

	-- A Premium lock covers the row; never leave the panel open (or a drag
	-- running) underneath it.
	self.Frame.ChildAdded:Connect(function(child)
		if child.Name == "PremiumLock" then
			stopDrag()
			if self.Opened then
				self:Close(false)
			end
		end
	end)

	self.Frame.Destroying:Connect(function()
		self._token += 1
		stopDrag()
	end)

	local default = typeof(options.Default) == "Color3" and options.Default
		or (type(options.Default) == "string" and parseHex(options.Default))
		or Color3.new(1, 1, 1)
	self._h, self._s, self._v = default:ToHSV()
	self:_apply(false)
	self.Callback = options.Callback
	return self
end

function ColorPicker:_apply(fire)
	local sizes = Theme.Sizes
	local color = Color3.fromHSV(self._h, self._s, self._v)
	local cursor, bar = sizes.PickerCursor, 3
	self.Swatch.BackgroundColor3 = color
	self.Saturation.BackgroundColor3 = Color3.fromHSV(self._h, 1, 1)
	-- Keep the cursor/bar fully inside their field at the extremes.
	self.Cursor.Position = UDim2.new(self._s, (0.5 - self._s) * cursor, 1 - self._v, (self._v - 0.5) * cursor)
	self.HueBar.Position = UDim2.new(0.5, 0, self._h, (0.5 - self._h) * bar)
	if not self.Hex:IsFocused() then
		self.Hex.Text = "#" .. string.upper(color:ToHex())
	end

	local changed = self.Value == nil or self.Value:ToHex() ~= color:ToHex()
	self.Value = color
	if fire and changed and self.Callback then
		task.spawn(self.Callback, color)
	end
end

function ColorPicker:Set(color)
	if type(color) == "string" then
		color = parseHex(color)
	end
	if typeof(color) ~= "Color3" then
		return
	end
	local h, s, v = color:ToHSV()
	-- Greys/black carry no hue: keep the current one so the hue bar doesn't jump.
	if s == 0 or v == 0 then
		h = self._h
	end
	if v == 0 then
		s = self._s
	end
	self._h, self._s, self._v = h, s, v
	self:_apply(true)
end

function ColorPicker:Get()
	return self.Value
end

function ColorPicker:Open(animate)
	if self.Locked or self.Opened then
		return
	end
	animate = animate ~= false
	local sizes = Theme.Sizes
	local height = panelHeight()
	self.Opened = true
	self._token += 1
	self.Panel.Visible = true
	Motion.Apply(self.Panel, { Size = UDim2.new(1, -2, 0, height) }, animate)
	Motion.Apply(self.Frame, { Size = UDim2.new(1, 0, 0, sizes.ElementHeight + GAP + height + 1) }, animate)
end

function ColorPicker:Close(animate)
	if not self.Opened then
		return
	end
	animate = animate ~= false
	self.Opened = false
	self._token += 1
	local token = self._token
	if self._stopDrag then
		self._stopDrag()
	end
	if self.Hex:IsFocused() then
		self.Hex:ReleaseFocus()
	end
	Motion.Apply(self.Panel, { Size = UDim2.new(1, -2, 0, 0) }, animate)
	Motion.Apply(self.Frame, { Size = UDim2.new(1, 0, 0, Theme.Sizes.ElementHeight) }, animate)
	if animate and Motion.Enabled then
		Motion.Delay(Theme.Motion.Duration, function()
			if self._token == token and self.Panel.Parent then
				self.Panel.Visible = false
			end
		end)
	else
		self.Panel.Visible = false
	end
end

return ColorPicker
