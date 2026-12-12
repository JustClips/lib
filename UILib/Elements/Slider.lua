local import = ...
local Theme = import("Theme")
local Motion = import("Motion")
local Create = import("Util/Create")
local Parts = import("Util/Parts")
local Object = import("Util/Object")

local UserInputService = game:GetService("UserInputService")

local PRESS = { [Enum.UserInputType.MouseButton1] = true, [Enum.UserInputType.Touch] = true }
local MOVE = { [Enum.UserInputType.MouseMovement] = true, [Enum.UserInputType.Touch] = true }

local Slider = {}

local function decimalsOf(step)
	local text = tostring(step)
	local dot = string.find(text, ".", 1, true)
	return if dot then #text - dot else 0
end

function Slider.new(group, options, order)
	local sizes, colors = Theme.Sizes, Theme.Colors
	local trailing = Parts.Trailing(options.Accessory)
	local self = Object({
		Name = options.Name,
		Min = options.Min or 0,
		Max = options.Max or 100,
		Step = options.Step or 1,
		Suffix = options.Suffix or "",
	}, Slider)
	assert(self.Max > self.Min, "UILib: Slider Max must be greater than Min")
	self._format = "%." .. decimalsOf(self.Step) .. "f"

	self.Frame = Create.new("Frame", {
		Name = "Slider_" .. options.Name,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, sizes.ElementHeight),
		BackgroundTransparency = 1,
		Parent = group.Body,
	})

	self.Label = Create.new("TextLabel", {
		Name = "Label",
		-- The label always gets the same share of the row; a toggle or button on the
		-- right takes its room from the track instead, so names don't get cut and
		-- every track starts on the same column.
		Size = UDim2.new(1 - sizes.SliderBarWidth, -6, 1, 0),
		FontFace = Theme.Fonts.Element,
		Text = options.Name,
		TextSize = Theme.TextSizes.Element,
		TextColor3 = colors.ElementText,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = self.Frame,
	})
	Parts.ClipLabel(self.Label)

	self.Track = Create.new("TextButton", {
		Name = "Track",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -trailing, 0.5, 0),
		Size = UDim2.new(sizes.SliderBarWidth, -trailing, 0, sizes.SliderBarHeight),
		BackgroundColor3 = colors.Track,
		ClipsDescendants = true,
		Parent = self.Frame,
		Create.new("UICorner", { CornerRadius = UDim.new(0, sizes.SliderRadius) }),
	})

	-- The value sits in the same column as the Input/Dropdown text (left, DropdownPad in).
	local function valueLabel(name, color, zindex, parent)
		return Create.new("TextLabel", {
			Name = name,
			Size = UDim2.fromScale(1, 1),
			FontFace = Theme.Fonts.SliderValue,
			TextSize = Theme.TextSizes.SliderValue,
			TextColor3 = color,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = zindex,
			Parent = parent,
			Create.Padding(sizes.DropdownPad, sizes.DropdownPad),
		})
	end

	-- Plain text on the dark track.
	self.ValueLabel = valueLabel("Value", colors.Text, 1, self.Track)

	-- The silver fill clips a second, dark copy of the value, so the part of the text
	-- that sits on the fill stays legible (OnAccent) and the rest stays white.
	self.Fill = Create.new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = colors.Accent,
		ClipsDescendants = true,
		ZIndex = 2,
		Parent = self.Track,
		Create.new("UICorner", { CornerRadius = UDim.new(0, sizes.SliderRadius) }),
	})
	self.FillValueLabel = valueLabel("Value", colors.OnAccent, 3, self.Fill)

	-- Keep the dark copy as wide as the track so both copies line up exactly; driven by
	-- the fill's own Size so it follows tweens without a per-frame loop.
	local function syncFillLabel()
		local alpha = self.Fill.Size.X.Scale
		self.FillValueLabel.Size = UDim2.fromScale(if alpha > 0.001 then 1 / alpha else 1000, 1)
	end
	self.Fill:GetPropertyChangedSignal("Size"):Connect(syncFillLabel)
	syncFillLabel()

	-- Drag state. Move/end listeners only exist while a drag is in progress.
	local drag = nil -- { Input, Connections, Scrolls }
	local function slideTo(x, live)
		local track = self.Track
		local alpha = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
		self:_set(self.Min + alpha * (self.Max - self.Min), true, live)
	end

	local function stopDrag()
		local current = drag
		if not current then
			return
		end
		drag = nil
		for _, connection in current.Connections do
			connection:Disconnect()
		end
		-- Give scrolling back only to frames this drag locked, restoring their own state.
		for scroller, enabled in current.Scrolls do
			if scroller.Parent then
				scroller.ScrollingEnabled = enabled
			end
		end
	end

	local function lockScroll()
		local scrolls = {}
		local parent = self.Frame.Parent
		while parent do
			if parent:IsA("ScrollingFrame") then
				scrolls[parent] = parent.ScrollingEnabled
				parent.ScrollingEnabled = false
			end
			parent = parent.Parent
		end
		return scrolls
	end

	self.Track.InputBegan:Connect(function(input)
		if not PRESS[input.UserInputType] or input.UserInputState ~= Enum.UserInputState.Begin then
			return
		end
		stopDrag()
		local touch = input.UserInputType == Enum.UserInputType.Touch
		local current = { Input = input, Scrolls = lockScroll(), Connections = {} }
		drag = current
		current.Connections = {
			UserInputService.InputChanged:Connect(function(changed)
				if drag ~= current or not MOVE[changed.UserInputType] then
					return
				end
				-- A touch drag only follows the finger that started it.
				if touch and changed ~= input then
					return
				end
				if not touch and changed.UserInputType ~= Enum.UserInputType.MouseMovement then
					return
				end
				slideTo(changed.Position.X, true)
			end),
			UserInputService.InputEnded:Connect(function(ended)
				if ended == input or (not touch and ended.UserInputType == input.UserInputType) then
					stopDrag()
				end
			end),
		}
		slideTo(input.Position.X, false)
	end)

	self.Frame.Destroying:Connect(stopDrag)

	Parts.Attach(self, self.Frame, options)
	Parts.Hover(self, self.Frame, function(hovered)
		Motion.Apply(self.Track, { BackgroundColor3 = if hovered then colors.TrackHover else colors.Track }, true)
	end)
	self:_set(options.Default or self.Min, false)
	self.Callback = options.Callback
	return self
end

function Slider:Set(value)
	self:_set(value, true)
end

function Slider:_set(value, animate, dragging)
	value = tonumber(value) or self.Value or self.Min
	value = math.clamp(value, self.Min, self.Max)
	value = self.Min + math.floor((value - self.Min) / self.Step + 0.5) * self.Step
	value = tonumber(string.format(self._format, math.clamp(value, self.Min, self.Max)))

	local size = UDim2.fromScale((value - self.Min) / (self.Max - self.Min), 1)
	if dragging then
		Motion.Apply(self.Fill, { Size = size }, true, Theme.Motion.DragDuration, Theme.Motion.DragStyle)
	else
		Motion.Apply(self.Fill, { Size = size }, animate)
	end
	local text = string.format(self._format, value) .. self.Suffix
	self.ValueLabel.Text = text
	self.FillValueLabel.Text = text

	if value ~= self.Value then
		self.Value = value
		self:_fire()
	end
end

function Slider:_fire()
	Parts.Fire(self, self.Value)
end

Slider.SetEnabled = Parts.SetEnabled

function Slider:Get()
	return self.Value
end

return Slider
