local import = ...
local Theme = import("Theme")
local Motion = import("Motion")
local Create = import("Util/Create")
local Parts = import("Util/Parts")
local Object = import("Util/Object")

local Input = {}

function Input.new(group, options, order)
	local sizes, colors = Theme.Sizes, Theme.Colors
	local self = Object({
		Name = options.Name,
		Numeric = options.Numeric == true,
		Live = options.Live == true,
		Focused = false,
	}, Input)

	self.Frame = Create.new("Frame", {
		Name = "Input_" .. options.Name,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, sizes.ElementHeight),
		BackgroundTransparency = 1,
		Parent = group.Body,
	})

	self.Label = Create.new("TextLabel", {
		Name = "Label",
		Size = UDim2.new(1 - sizes.SliderBarWidth, -6, 1, 0),
		FontFace = Theme.Fonts.Element,
		Text = options.Name,
		TextSize = Theme.TextSizes.Element,
		TextColor3 = colors.ElementText,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = self.Frame,
	})
	Parts.ClipLabel(self.Label)

	-- The field is a plain frame that owns the fill, corner and focus stroke; the TextBox
	-- inside it only clips its own text, so the stroke is never cut off. Same width, height
	-- and right edge as the Dropdown selector and Slider track.
	self.Field = Create.new("Frame", {
		Name = "Field",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.new(sizes.SliderBarWidth, 0, 0, sizes.DropdownHeight),
		BackgroundColor3 = colors.Track,
		Parent = self.Frame,
		Create.new("UICorner", { CornerRadius = UDim.new(0, sizes.DropdownRadius) }),
	})
	self.Stroke = Create.new("UIStroke", {
		Color = colors.Accent,
		Thickness = 1,
		Transparency = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = self.Field,
	})

	self.Box = Create.new("TextBox", {
		Name = "Box",
		Position = UDim2.fromOffset(sizes.DropdownPad, 0),
		Size = UDim2.new(1, -sizes.DropdownPad * 2, 1, 0),
		BackgroundTransparency = 1,
		ClearTextOnFocus = options.ClearOnFocus == true,
		ClipsDescendants = true,
		FontFace = Theme.Fonts.Value,
		PlaceholderText = options.Placeholder or "",
		PlaceholderColor3 = colors.SectionLabel,
		Text = "",
		TextSize = Theme.TextSizes.Dropdown,
		TextColor3 = colors.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		Parent = self.Field,
	})

	local function paint()
		local background = if self.Focused or self.Hovered then colors.TrackHover else colors.Track
		Motion.Apply(self.Field, { BackgroundColor3 = background }, true)
		Motion.Apply(self.Stroke, { Transparency = if self.Focused then 0.4 else 1 }, true)
	end

	Parts.Hover(self, self.Frame, function()
		paint()
	end)

	-- Tapping anywhere on the field (including its padding) focuses the box.
	self.Field.InputBegan:Connect(function(input)
		if
			(input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch)
			and not self.Box:IsFocused()
		then
			self.Box:CaptureFocus()
		end
	end)

	self.Box:GetPropertyChangedSignal("Text"):Connect(function()
		local text = self.Box.Text
		if self.Numeric then
			local cleaned = Input._sanitize(text)
			if cleaned ~= text then
				local cursor = self.Box.CursorPosition
				self.Box.Text = cleaned
				if cursor > 0 then
					self.Box.CursorPosition = math.clamp(cursor - (#text - #cleaned), 1, #cleaned + 1)
				end
				return
			end
		end
		if self.Live then
			-- While typing a number, "-" or "." alone is not a value yet; don't fire nil for it.
			local value = self:_parse(text)
			if value ~= nil or not self.Numeric or text == "" then
				self:_commit(text)
			end
		end
	end)

	self.Box.Focused:Connect(function()
		self.Focused = true
		paint()
	end)

	self.Box.FocusLost:Connect(function()
		self.Focused = false
		paint()
		local text = self.Box.Text
		if self.Numeric and text ~= "" and self:_parse(text) == nil then
			-- Half-typed number ("-", "."): go back to the last valid value.
			self.Box.Text = if self.Value == nil then "" else tostring(self.Value)
			return
		end
		self:_commit(text)
	end)

	if options.Default ~= nil then
		local text = tostring(options.Default)
		self.Box.Text = if self.Numeric then Input._sanitize(text) else text
	end
	self.Value = self:_parse(self.Box.Text)
	self.Callback = options.Callback
	return self
end

-- Keeps only what can become a number: one leading "-", digits, and a single ".".
function Input._sanitize(text)
	local out = {}
	local dot = false
	for index = 1, #text do
		local char = string.sub(text, index, index)
		if string.match(char, "%d") then
			table.insert(out, char)
		elseif char == "." and not dot then
			dot = true
			table.insert(out, char)
		elseif char == "-" and #out == 0 then
			table.insert(out, char)
		end
	end
	return table.concat(out)
end

function Input:_parse(text)
	if self.Numeric then
		return tonumber(text)
	end
	return text
end

function Input:_commit(text)
	local value = self:_parse(text)
	if value ~= self.Value then
		self.Value = value
		if self.Callback then
			task.spawn(self.Callback, value)
		end
	end
end

function Input:Set(value)
	local text = if value == nil then "" else tostring(value)
	if self.Numeric then
		text = Input._sanitize(text)
	end
	self.Box.Text = text
	self:_commit(self.Box.Text)
end

function Input:Get()
	return self.Value
end

return Input
