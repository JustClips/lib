local import = ...
local Theme = import("Theme")
local Create = import("Util/Create")
local Object = import("Util/Object")

local SLOT = 1000

local Section = {}

function Section.new(sidebar, options, order)
	local self = Object({ Sidebar = sidebar, Name = options.Name, Order = order, _pageCount = 0 }, Section)
	local sizes = Theme.Sizes
	-- Breathing room above every section after the first, so a new label does
	-- not sit 2px under the previous section's last page row.
	local gap = if order > 1 then sizes.SectionGap or 8 else 0
	-- The label box is SectionLabelHeight tall (same as the page title) with the
	-- text centred in it, so the first label lines up with the page title. The
	-- gap above later sections is top padding, not extra text space.
	self.Padding = Create.Padding(sizes.ItemPadX, sizes.ItemPadX, gap, 0)

	self.Label = Create.new("TextLabel", {
		Name = "Section_" .. options.Name,
		LayoutOrder = order * SLOT,
		Size = UDim2.new(1, 0, 0, sizes.SectionLabelHeight + gap),
		FontFace = Theme.Fonts.SectionLabel,
		Text = options.Name,
		TextSize = Theme.TextSizes.SectionLabel,
		TextColor3 = Theme.Colors.SectionLabel,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Visible = options.Name ~= "" and options.ShowLabel ~= false,
		Parent = sidebar.Items,
		self.Padding,
	})
	-- Whether this section wants a label at all; the sidebar still hides it when
	-- there is only one section (a lone "Main" says nothing).
	self.WantLabel = self.Label.Visible
	-- Thin divider in the middle of the gap above every section after the first.
	self.Line = Create.new("Frame", {
		Name = "Line",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0, -gap / 2),
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = Theme.Colors.Divider,
		Visible = gap > 0,
		Parent = self.Label,
	})

	return self
end

function Section:AddPage(options)
	assert(type(options) == "table" and options.Name, "UILib: AddPage needs a Name")
	self._pageCount += 1
	local order = math.clamp(options.Order or self._pageCount, 1, SLOT - 1)
	return self.Sidebar.Window:_addPage(options, self.Order * SLOT + order)
end

return Section
