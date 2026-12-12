local import = ...
local Theme = import("Theme")
local Icons = import("Icons")
local Motion = import("Motion")
local Create = import("Util/Create")
local Object = import("Util/Object")

local UserInputService = game:GetService("UserInputService")

-- Touch has no hover: MouseEnter fires on tap and MouseLeave never follows, which
-- left the row stuck in its hover colour.
local TOUCH_ONLY = UserInputService.TouchEnabled and not UserInputService.MouseEnabled

local PageButton = {}

function PageButton.new(options, layoutOrder)
	local sizes, colors = Theme.Sizes, Theme.Colors
	local self = Object({ Selected = false, Hovered = false }, PageButton)

	self.Frame = Create.new("TextButton", {
		Name = "Page_" .. options.Name,
		LayoutOrder = layoutOrder,
		Size = UDim2.new(1, 0, 0, sizes.RowHeight),
		BackgroundColor3 = colors.Hover,
		BackgroundTransparency = 1,
		Create.new("UICorner", { CornerRadius = UDim.new(0, sizes.HighlightRadius) }),
		Create.Padding(sizes.ItemPadX, sizes.ItemPadX),
		Create.List(Enum.FillDirection.Horizontal, sizes.IconGap),
	})
	self.Activated = self.Frame.Activated

	self.Icon = Create.new("ImageLabel", {
		Name = "Icon",
		LayoutOrder = 1,
		Size = UDim2.fromOffset(sizes.IconSize, sizes.IconSize),
		ImageColor3 = colors.Muted,
		Parent = self.Frame,
	})
	local hasIcon = Icons.Apply(self.Icon, options.Icon) and true or false
	self.Icon.Visible = hasIcon

	self.Label = Create.new("TextLabel", {
		Name = "Label",
		LayoutOrder = 2,
		-- Without an icon the layout skips it, so the label takes the full width.
		Size = if hasIcon then UDim2.new(1, -(sizes.IconSize + sizes.IconGap), 1, 0) else UDim2.fromScale(1, 1),
		FontFace = Theme.Fonts.Page,
		Text = options.Name,
		TextSize = Theme.TextSizes.Page,
		TextColor3 = colors.Muted,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = self.Frame,
	})

	if TOUCH_ONLY then
		return self
	end

	self.Frame.MouseEnter:Connect(function()
		self.Hovered = true
		self:_refresh(true)
	end)
	self.Frame.MouseLeave:Connect(function()
		self.Hovered = false
		self:_refresh(true)
	end)

	return self
end

function PageButton:SetSelected(on, animate)
	if self.Selected == on and self._applied then
		return
	end
	self.Selected = on
	self:_refresh(animate)
end

function PageButton:_refresh(animate)
	local colors = Theme.Colors
	local hover = self.Hovered and not self.Selected
	local state = if self.Selected then "selected" elseif hover then "hover" else "idle"
	if state == self._applied then
		return
	end
	self._applied = state
	local color = if self.Selected then colors.Text elseif hover then colors.HoverText else colors.Muted
	-- The selected row sits on the sidebar's sliding highlight, so its own fill
	-- stays clear; hover fills only unselected rows.
	Motion.Apply(self.Frame, { BackgroundTransparency = if hover then 0 else 1 }, animate)
	Motion.Apply(self.Label, { TextColor3 = color }, animate)
	-- Font weight cannot tween; swap it only when selection really changes.
	local font = if self.Selected then Theme.Fonts.PageSelected else Theme.Fonts.Page
	if self.Label.FontFace ~= font then
		self.Label.FontFace = font
	end
	Motion.Apply(self.Icon, { ImageColor3 = color }, animate)
end

return PageButton
