local import = ...
local Theme = import("Theme")
local Create = import("Util/Create")
local Object = import("Util/Object")

local Label = {}

function Label.new(group, options, order)
	local sizes, colors = Theme.Sizes, Theme.Colors
	local self = Object({ Name = options.Name }, Label)

	self.Frame = Create.new("Frame", {
		Name = "Label_" .. options.Name,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, sizes.ElementHeight),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = group.Body,
	})

	self.Label = Create.new("TextLabel", {
		Name = "Text",
		Size = UDim2.new(1, 0, 0, sizes.ElementHeight),
		AutomaticSize = Enum.AutomaticSize.Y,
		FontFace = Theme.Fonts.Element,
		RichText = options.RichText == true,
		TextSize = Theme.TextSizes.Element,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment[options.Align or "Left"] or Enum.TextXAlignment.Left,
		Parent = self.Frame,
		Create.Padding(0, 0, 4, 4),
	})

	self:SetText(options.Text or options.Name)
	self:SetColor(options.Color)
	return self
end

function Label:SetText(text)
	self.Text = tostring(text or "")
	self.Label.Text = self.Text
end

function Label:SetColor(color)
	local colors = Theme.Colors
	if type(color) == "string" and typeof(colors[color]) == "Color3" then
		-- "Muted", "Accent", and any other Theme colour name ("Success", "Warning", "Error").
		color = colors[color]
	elseif typeof(color) ~= "Color3" then
		color = colors.ElementText
	end
	self.Label.TextColor3 = color
end

return Label
