local import = ...
local Theme = import("Theme")
local Icons = import("Icons")
local Motion = import("Motion")
local Create = import("Util/Create")

local Slider = import("Elements/Slider")
local Dropdown = import("Elements/Dropdown")
local Input = import("Elements/Input")
local Object = import("Util/Object")
local Premium = import("Components/Premium")

local function variant(element, overrides)
	return {
		new = function(group, options, order)
			local merged = table.clone(options)
			for key, value in overrides do
				merged[key] = value
			end
			return element.new(group, merged, order)
		end,
	}
end

local Elements = {
	Slider = Slider,
	Toggle = import("Elements/Toggle"),
	Button = import("Elements/Button"),
	Dropdown = Dropdown,
	ColorPicker = import("Elements/ColorPicker"),
	Input = Input,
	Label = import("Elements/Label"),
	TextBox = Input,
	SliderToggle = variant(Slider, { Accessory = "Toggle" }),
	DropdownToggle = variant(Dropdown, { Accessory = "Toggle" }),
	DropdownButton = variant(Dropdown, { Accessory = "Button" }),
	MultiDropdown = variant(Dropdown, { Multi = true }),
	MultiDropdownToggle = variant(Dropdown, { Multi = true, Accessory = "Toggle" }),
}

local Group = {}

-- The website cards fade from #0d0e10 to #08090a. A UIGradient multiplies the
-- fill, so the card keeps Theme.Colors.Group as its colour (and the search flash
-- can still tween BackgroundColor3) while the bottom edge settles ~20% darker.
local CARD_SHADE = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.8, 0.8, 0.8))

function Group.new(column, options, order)
	local sizes, colors = Theme.Sizes, Theme.Colors
	local pad = sizes.GroupPad
	local self = Object({ Name = options.Name, Elements = {}, Collapsed = false, _token = 0, _flash = 0 }, Group)

	self.Frame = Create.new("Frame", {
		Name = "Group_" .. options.Name,
		LayoutOrder = order,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = colors.Group,
		Parent = column,
		Create.new("UICorner", { CornerRadius = UDim.new(0, sizes.GroupRadius) }),
		Create.new("UIGradient", { Color = CARD_SHADE, Rotation = 90 }),
		Create.new("UIStroke", {
			Color = colors.GroupStroke,
			Thickness = sizes.GroupStroke,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		Create.List(Enum.FillDirection.Vertical, 0),
	})

	self.Header = Create.new("TextButton", {
		Name = "Header",
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, sizes.GroupHeaderHeight),
		BackgroundTransparency = 1,
		Parent = self.Frame,
	})

	-- Eyebrow style: mono face, uppercase. self.Name keeps the original casing
	-- so search, config keys and flags are unchanged.
	self.Title = Create.new("TextLabel", {
		Name = "Title",
		Position = UDim2.fromOffset(pad, 0),
		Size = UDim2.new(1, -(pad * 2 + sizes.GroupChevron + 4), 1, 0),
		FontFace = Theme.Fonts.GroupTitle,
		Text = string.upper(options.Name),
		TextSize = Theme.TextSizes.GroupTitle,
		TextColor3 = colors.GroupTitle,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = self.Header,
	})

	self.Chevron = Create.new("ImageLabel", {
		Name = "Chevron",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -pad, 0.5, 0),
		Size = UDim2.fromOffset(sizes.GroupChevron, sizes.GroupChevron),
		ImageColor3 = colors.Muted,
		Parent = self.Header,
	})
	Icons.Apply(self.Chevron, "chevron-up")

	self.Line = Create.new("Frame", {
		Name = "Line",
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = colors.GroupLine,
		Parent = self.Frame,
	})

	self.Clip = Create.new("Frame", {
		Name = "Clip",
		LayoutOrder = 3,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = self.Frame,
	})

	self.Body = Create.new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = self.Clip,
		Create.Padding(pad, pad, sizes.GroupPadTop, sizes.GroupPadBottom),
		Create.List(Enum.FillDirection.Vertical, sizes.GroupItemGap),
	})

	self.Header.MouseEnter:Connect(function()
		Motion.Apply(self.Chevron, { ImageColor3 = colors.Text }, true)
		Motion.Apply(self.Title, { TextColor3 = colors.Text }, true)
	end)
	self.Header.MouseLeave:Connect(function()
		Motion.Apply(self.Chevron, { ImageColor3 = colors.Muted }, true)
		Motion.Apply(self.Title, { TextColor3 = colors.GroupTitle }, true)
	end)
	self.Header.Activated:Connect(function()
		self:Toggle()
	end)

	self.SaveKey = options.SaveKey
	if options.Collapsed or options.Minimized then
		self:SetCollapsed(true, false, true)
	end
	return self
end

-- Ratio between rendered pixels and layout offsets (the window's UIScale).
function Group:_scale()
	local height = self.Header.AbsoluteSize.Y
	return if height > 0 then height / Theme.Sizes.GroupHeaderHeight else 1
end

function Group:_bodyHeight()
	return self.Body.AbsoluteSize.Y / self:_scale()
end

function Group:SetCollapsed(collapsed, animate, silent)
	if animate == nil then
		animate = true
	end
	collapsed = collapsed == true
	if collapsed == self.Collapsed then
		return
	end
	self.Collapsed = collapsed
	self._token += 1
	local token = self._token
	animate = animate and Motion.Enabled

	local clip = self.Clip
	if clip.AutomaticSize ~= Enum.AutomaticSize.None then
		-- Freeze at the height it is drawn at now. When a toggle interrupts a
		-- running tween, the tween continues from where it is instead of
		-- snapping to the full body height first.
		clip.Size = UDim2.new(1, 0, 0, clip.AbsoluteSize.Y / self:_scale())
		clip.AutomaticSize = Enum.AutomaticSize.None
	end

	if collapsed then
		Motion.Apply(clip, { Size = UDim2.fromScale(1, 0) }, animate)
	else
		local function release()
			if self._token == token and not self.Collapsed then
				clip.AutomaticSize = Enum.AutomaticSize.Y
				clip.Size = UDim2.fromScale(1, 0)
			end
		end
		local height = self:_bodyHeight()
		if animate and height > 0 then
			Motion.Apply(clip, { Size = UDim2.new(1, 0, 0, height) }, true)
			Motion.Delay(Theme.Motion.Duration, release)
		else
			Motion.Apply(clip, { Size = UDim2.new(1, 0, 0, height) }, false)
			release()
		end
	end
	Motion.Apply(self.Chevron, { Rotation = if collapsed then 180 else 0 }, animate)
	Motion.Apply(self.Line, { BackgroundTransparency = if collapsed then 1 else 0 }, animate)

	local config = not silent and self.Page and self.Page.Window and self.Page.Window.Config
	if config then
		config:QueueAutosave()
	end
end

-- Search highlight: the card lifts to Theme.Colors.Flash and settles back, and
-- the matched element row gets a soft rounded wash behind it.
function Group:Flash(element)
	local colors, sizes, motion = Theme.Colors, Theme.Sizes, Theme.Motion
	self._flash += 1
	local token = self._flash
	local rise = 0.15

	Motion.Apply(self.Frame, { BackgroundColor3 = colors.Flash }, true, rise, Enum.EasingStyle.Quad)

	if self._wash then
		self._wash:Destroy()
		self._wash = nil
	end
	local row = element and (element.Header or element.Frame)
	if row and row.Parent then
		local scale = self:_scale()
		local inset = sizes.GroupPad / 2
		local y = (row.AbsolutePosition.Y - self.Clip.AbsolutePosition.Y) / scale
		local wash = Create.new("Frame", {
			Name = "Flash",
			Position = UDim2.fromOffset(inset, y - 2),
			Size = UDim2.new(1, -inset * 2, 0, row.AbsoluteSize.Y / scale + 4),
			BackgroundColor3 = colors.Flash,
			BackgroundTransparency = 1,
			ZIndex = 1,
			Parent = self.Clip,
			Create.new("UICorner", { CornerRadius = UDim.new(0, sizes.GroupRadius) }),
		})
		self._wash = wash
		Motion.Apply(wash, { BackgroundTransparency = 0 }, true, rise, Enum.EasingStyle.Quad)
	end

	task.delay(rise, function()
		if self._flash ~= token then
			return
		end
		Motion.Apply(self.Frame, { BackgroundColor3 = colors.Group }, true, motion.FlashDuration, Enum.EasingStyle.Quad)
		local wash = self._wash
		if wash then
			Motion.Apply(wash, { BackgroundTransparency = 1 }, true, motion.FlashDuration, Enum.EasingStyle.Quad)
			-- A beat after the fade so the tween finishes before the frame goes.
			task.delay(if Motion.Enabled then motion.FlashDuration + 0.1 else 0, function()
				if self._wash == wash then
					self._wash = nil
				end
				wash:Destroy()
			end)
		end
	end)
end

function Group:Toggle()
	self:SetCollapsed(not self.Collapsed)
end

function Group:_add(kind, options)
	assert(type(options) == "table" and options.Name, "UILib: Add" .. kind .. " needs a Name")
	local element = Elements[kind].new(self, options, #self.Elements + 1)
	element.Kind = kind
	element.Group = self
	element.SaveKey = options.SaveKey
	element.Flag = options.Flag or options.SaveKey or table.concat({ if self.Page then self.Page.Name else "", self.Name, options.Name }, ".")
	element.NoConfig = options.NoConfig == true or self.NoConfig == true
	element.PremiumOnly = options.Premium == true
	table.insert(self.Elements, element)

	local window = self.Page and self.Page.Window
	if element.PremiumOnly and window and not window.Premium then
		Premium.Lock(window, element)
	end
	local config = window and window.Config
	if config and not element.NoConfig and type(element.Get) == "function" then
		local original = element.Callback
		element.Callback = function(...)
			config:QueueAutosave()
			if original then
				original(...)
			end
		end
		config:Restore(element)
	end
	if element.PremiumOnly then
		local inner = element.Callback
		element.Callback = function(...)
			if not element.Locked and inner then
				inner(...)
			end
		end
	end
	return element
end

for kind in Elements do
	Group["Add" .. kind] = function(self, options)
		return self:_add(kind, options)
	end
end

function Group:AddLabel(options)
	if type(options) ~= "table" then
		options = { Text = tostring(options or "") }
	end
	options = table.clone(options)
	options.Name = options.Name or options.Text or "Label"
	return self:_add("Label", options)
end

return Group
