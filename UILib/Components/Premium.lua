local import = ...
local Theme = import("Theme")
local Icons = import("Icons")
local Motion = import("Motion")
local Create = import("Util/Create")
local Notifications = import("Components/Notifications")
local Backend = import("Key/Backend")

local Premium = {}

function Premium.Prompt(window)
	local link = window.PremiumLink or ""
	if window.Premium then
		Notifications.Notify({ Title = "Premium", Text = "Premium is active. Thanks for the support!", Type = "Success", Duration = 3 })
		return
	end
	if type(window.OnBuyPremium) == "function" then
		local ok, handled = pcall(window.OnBuyPremium, link)
		if ok and handled == true then
			return
		end
	end
	if link == "" then
		Notifications.Notify({ Title = "Premium feature", Text = "Buy Premium to unlock it.", Type = "Warning", Duration = 3 })
	elseif Backend.CopyToClipboard(link) then
		Notifications.Notify({ Title = "Premium feature", Text = "Link copied. Buy Premium to unlock it.", Type = "Info", Duration = 4 })
	else
		Notifications.Notify({ Title = "Premium feature", Text = "Buy Premium at " .. link, Type = "Info", Duration = 6 })
	end
end

-- Dim levels for the locked overlay (Theme.Colors.Locked). Resting keeps the row
-- readable but clearly unavailable; hover lifts the dim slightly so the row
-- still answers the pointer.
local LOCK_REST = 0.4
local LOCK_HOVER = 0.55

-- The row a lock should cover. Dropdowns and colour pickers keep their row in
-- `Header` while `Frame` is an auto-sized list (row + expandable panel). An
-- overlay parented to that list would become a layout item itself, sized to the
-- whole frame, and grow the frame without limit: the tall empty panel.
local function rowOf(element)
	local header = element.Header
	if typeof(header) == "Instance" and header:IsA("GuiObject") then
		return header
	end
	return element.Frame
end

function Premium.Lock(window, element)
	if element.Locked or not element.Frame then
		return
	end
	local sizes, colors = Theme.Sizes, Theme.Colors
	element.Locked = true

	-- Collapse any open panel so nothing interactive is left outside the overlay.
	if element.Opened and type(element.Close) == "function" then
		pcall(element.Close, element)
	end

	local overlay = Create.new("TextButton", {
		Name = "PremiumLock",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = colors.Locked,
		BackgroundTransparency = LOCK_REST,
		ZIndex = 20,
		Parent = rowOf(element),
		Create.new("UICorner", { CornerRadius = UDim.new(0, sizes.DropdownRadius) }),
	})

	local list = Create.List(Enum.FillDirection.Horizontal, 4)
	local stroke = Create.new("UIStroke", {
		Color = colors.SwatchStroke,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
	-- Right edge sits on the row's right edge, the same line every right-side
	-- control (switch, track, selector, box) ends on.
	local badge = Create.new("Frame", {
		Name = "Badge",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(0, sizes.PremiumBadgeHeight),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = colors.AccentSurface,
		ZIndex = 21,
		Parent = overlay,
		Create.new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		Create.Padding(6, 6),
		stroke,
		list,
	})
	local icon = Create.new("ImageLabel", {
		Name = "Icon",
		LayoutOrder = 1,
		Size = UDim2.fromOffset(sizes.PremiumIcon, sizes.PremiumIcon),
		ImageColor3 = colors.Muted,
		ZIndex = 22,
		Parent = badge,
	})
	Icons.Apply(icon, "lock")
	local text = Create.new("TextLabel", {
		Name = "Text",
		LayoutOrder = 2,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		FontFace = Theme.Fonts.Mono,
		Text = "PREMIUM",
		TextSize = Theme.TextSizes.Premium,
		TextColor3 = colors.Accent,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 22,
		Parent = badge,
	})

	local hovered = false
	local function paint(on)
		if on == hovered then
			return
		end
		hovered = on
		Motion.Apply(overlay, { BackgroundTransparency = if on then LOCK_HOVER else LOCK_REST }, true)
		Motion.Apply(stroke, { Color = if on then colors.SwatchStrokeHover else colors.SwatchStroke }, true)
		Motion.Apply(icon, { ImageColor3 = if on then colors.Accent else colors.Muted }, true)
		Motion.Apply(text, { TextColor3 = if on then colors.Text else colors.Accent }, true)
	end
	overlay.MouseEnter:Connect(function()
		paint(true)
	end)
	overlay.MouseLeave:Connect(function()
		paint(false)
	end)
	overlay.Activated:Connect(function()
		Premium.Prompt(window)
	end)
	element.PremiumOverlay = overlay
end

function Premium.Unlock(element)
	element.Locked = false
	if element.PremiumOverlay then
		element.PremiumOverlay:Destroy()
		element.PremiumOverlay = nil
	end
end

function Premium.Refresh(window)
	for _, page in window.Pages do
		for _, group in page.Groups do
			for _, element in group.Elements do
				if element.PremiumOnly then
					if window.Premium then
						Premium.Unlock(element)
					else
						Premium.Lock(window, element)
					end
				end
			end
		end
	end
	if window.PremiumRow then
		Premium.PaintRow(window, false)
	end
end

function Premium.PaintRow(window, animate)
	local row, colors = window.PremiumRow, Theme.Colors
	local active = window.Premium
	row.Label.Text = if active then "Premium ✓" else "Get Premium"
	local color = if active then colors.Accent elseif row.Hovered then colors.Text else colors.Accent
	Motion.Apply(row.Frame, { BackgroundTransparency = if row.Hovered and not active then 0 else 1 }, animate)
	Motion.Apply(row.Label, { TextColor3 = color }, animate)
	Motion.Apply(row.Icon, { ImageColor3 = color }, animate)
end

function Premium.BuildRow(window)
	local sizes, colors = Theme.Sizes, Theme.Colors
	local sidebar = window.Sidebar
	local reserve = sizes.RowHeight + sizes.ItemGap
	sidebar.List.Size = UDim2.new(1, 0, 1, -reserve)

	local frame = Create.new("TextButton", {
		Name = "Premium",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, sizes.RowHeight),
		BackgroundColor3 = colors.Hover,
		BackgroundTransparency = 1,
		Parent = sidebar.Frame,
		Create.new("UICorner", { CornerRadius = UDim.new(0, sizes.HighlightRadius) }),
		Create.Padding(sizes.ItemPadX, sizes.ItemPadX),
		Create.List(Enum.FillDirection.Horizontal, sizes.IconGap),
	})
	local icon = Create.new("ImageLabel", {
		Name = "Icon",
		LayoutOrder = 1,
		Size = UDim2.fromOffset(sizes.IconSize, sizes.IconSize),
		ImageColor3 = colors.Accent,
		Parent = frame,
	})
	Icons.Apply(icon, "crown")
	local label = Create.new("TextLabel", {
		Name = "Label",
		LayoutOrder = 2,
		Size = UDim2.new(1, -(sizes.IconSize + sizes.IconGap), 1, 0),
		FontFace = Theme.Fonts.PageSelected,
		Text = "Get Premium",
		TextSize = Theme.TextSizes.Page,
		TextColor3 = colors.Accent,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = frame,
	})

	local row = { Frame = frame, Icon = icon, Label = label, Hovered = false }
	window.PremiumRow = row
	frame.MouseEnter:Connect(function()
		row.Hovered = true
		Premium.PaintRow(window, true)
	end)
	frame.MouseLeave:Connect(function()
		row.Hovered = false
		Premium.PaintRow(window, true)
	end)
	frame.Activated:Connect(function()
		if not window.Premium and window.Gate and window.Gate.Unlocked then
			window.Gate:Upgrade()
		else
			Premium.Prompt(window)
		end
	end)
	Premium.PaintRow(window, false)
	return row
end

return Premium
