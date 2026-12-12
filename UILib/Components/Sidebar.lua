local import = ...
local Theme = import("Theme")
local Motion = import("Motion")
local Create = import("Util/Create")
local Section = import("Components/Section")
local Object = import("Util/Object")

-- Extra air above a section label that follows other rows, so sections read as
-- groups (4px grid). Falls back until Theme.Sizes.SectionGap exists.
local function sectionGap()
	return Theme.Sizes.SectionGap or 8
end

local Sidebar = {}

function Sidebar.new(window)
	local sizes = Theme.Sizes
	local self = Object({ Window = window, Sections = {}, _autoOrder = 0 }, Sidebar)

	local top = sizes.HeaderHeight + 1
	self.Frame = Create.new("Frame", {
		Name = "Sidebar",
		Position = UDim2.fromOffset(0, top),
		Size = UDim2.new(0, sizes.SidebarWidth, 1, -(top + sizes.BottomHeight + 1)),
		BackgroundTransparency = 1,
		Create.Padding(sizes.SidebarPadX, sizes.SidebarPadX, sizes.EdgePadY, sizes.EdgePadY),
	})

	self.List = Create.new("ScrollingFrame", {
		Name = "Pages",
		Size = UDim2.fromScale(1, 1),
		Parent = self.Frame,
	})

	self.HighlightFrame = Create.new("Frame", {
		Name = "Highlight",
		Size = UDim2.new(1, 0, 0, sizes.RowHeight),
		BackgroundColor3 = Theme.Colors.Selected,
		Visible = false,
		ZIndex = 1,
		Parent = self.List,
		Create.new("UICorner", { CornerRadius = UDim.new(0, sizes.HighlightRadius) }),
	})

	local layout = Create.List(Enum.FillDirection.Vertical, sizes.ItemGap)
	self.Items = Create.new("Frame", {
		Name = "Items",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = self.List,
		layout,
	})

	-- Adding many pages fires this once per page; coalesce into one deferred pass.
	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		if self._pending then
			return
		end
		self._pending = true
		task.defer(function()
			self._pending = false
			if not self.Items.Parent then
				return
			end
			self:_spaceSections()
			if self._selected then
				self:Highlight(self._selected, false)
			end
		end)
	end)

	return self
end

function Sidebar:Highlight(button, animate)
	self._selected = button
	local frame = button.Frame
	if not frame.Parent then
		return
	end
	local rowHeight = Theme.Sizes.RowHeight
	local scale = if frame.AbsoluteSize.Y > 0 then frame.AbsoluteSize.Y / rowHeight else 1
	local y = math.floor((frame.AbsolutePosition.Y - self.Items.AbsolutePosition.Y) / scale + 0.5)
	local highlight = self.HighlightFrame
	if not highlight.Visible then
		-- First selection: place it, never slide in from the top of the list.
		highlight.Visible = true
		animate = false
	elseif y == self._goalY then
		-- Same target (e.g. a layout re-check while the slide is still running):
		-- leave the running tween alone instead of snapping it to the end.
		return
	end
	self._goalY = y
	Motion.Apply(highlight, { Position = UDim2.fromOffset(0, y) }, animate)
end

-- Section labels. With one section the label is hidden (a lone "Main" is noise)
-- unless the window sets SectionLabels = true; SectionLabels = false hides them
-- all. With several, every label after the first gets a gap and a thin divider.
function Sidebar:_spaceSections()
	local sizes = Theme.Sizes
	local mode = self.Window and self.Window._sectionLabels
	local wanted = {}
	for _, section in self.Sections do
		if section.Label and section.WantLabel ~= false then
			table.insert(wanted, section)
		end
	end
	table.sort(wanted, function(a, b)
		return a.Label.LayoutOrder < b.Label.LayoutOrder
	end)
	local show = if mode == true then true elseif mode == false then false else #wanted > 1

	for _, section in self.Sections do
		if section.Label and section.WantLabel == false then
			section.Label.Visible = false
		end
	end
	for index, section in wanted do
		local label = section.Label
		label.Visible = show
		local gap = if show and index > 1 then sectionGap() else 0
		local height = sizes.SectionLabelHeight + gap
		if label.Size.Y.Offset ~= height then
			label.Size = UDim2.new(1, 0, 0, height)
		end
		if section.Padding and section.Padding.PaddingTop.Offset ~= gap then
			section.Padding.PaddingTop = UDim.new(0, gap)
		end
		if section.Line then
			section.Line.Visible = gap > 0
			section.Line.Position = UDim2.new(0, 0, 0, -gap / 2)
		end
	end
end

function Sidebar:AddSection(options)
	if type(options) == "string" then
		options = { Name = options }
	end
	assert(type(options) == "table" and options.Name, "UILib: AddSection needs a Name")

	local section = self.Sections[options.Name]
	if not section then
		local order = options.Order
		if not order then
			self._autoOrder += 1
			order = self._autoOrder
		end
		section = Section.new(self, options, order)
		local label = section.Label
		if label then
			label.FontFace = Theme.Fonts.SectionLabel
			label.TextColor3 = Theme.Colors.SectionLabel
			label.TextYAlignment = Enum.TextYAlignment.Center
		end
		self.Sections[options.Name] = section
		self:_spaceSections()
	end
	return section
end

return Sidebar
