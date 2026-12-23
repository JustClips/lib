local Create = {}

local DEFAULTS = {
	TextLabel = { BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left },
	ImageLabel = { BackgroundTransparency = 1 },
	TextButton = { AutoButtonColor = false, Text = "" },
	ScrollingFrame = {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 0,
		ScrollBarImageTransparency = 1,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	},
}

-- Every GuiObject starts with BorderSizePixel = 1 and a dark blue BorderColor3
-- (27, 42, 53). That default is what showed up as blue edges around rows, so it
-- is switched off for everything this library makes.
local NO_BORDER = { BorderSizePixel = 0 }

local function assign(instance, props)
	for key, value in props do
		if type(key) == "number" then
			value.Parent = instance
		elseif key ~= "Parent" then
			instance[key] = value
		end
	end
end

function Create.new(className, props)
	local instance = Instance.new(className)
	if instance:IsA("GuiObject") then
		assign(instance, NO_BORDER)
	elseif className == "UIScale" then
		-- Marks the library's own scales, so GuiParent.Guard can tell them apart
		-- from ones a game's button animator injects.
		instance:SetAttribute("UILibOwn", true)
	end
	if DEFAULTS[className] then
		assign(instance, DEFAULTS[className])
	end
	if props then
		assign(instance, props)
		if props.Parent then
			instance.Parent = props.Parent
		end
	end
	return instance
end

function Create.Padding(left, right, top, bottom)
	return Create.new("UIPadding", {
		PaddingLeft = UDim.new(0, left or 0),
		PaddingRight = UDim.new(0, right or 0),
		PaddingTop = UDim.new(0, top or 0),
		PaddingBottom = UDim.new(0, bottom or 0),
	})
end

function Create.List(direction, gap)
	local list = Create.new("UIListLayout", {
		FillDirection = direction or Enum.FillDirection.Vertical,
		Padding = UDim.new(0, gap or 0),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	if direction == Enum.FillDirection.Horizontal then
		list.VerticalAlignment = Enum.VerticalAlignment.Center
	end
	return list
end

return Create
