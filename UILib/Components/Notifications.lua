local import = ...
local Theme = import("Theme")
local Motion = import("Motion")
local Create = import("Util/Create")
local Icons = import("Icons")
local GuiParent = import("Util/GuiParent")

-- Status colour is only ever used on the icon and the thin timer line; the card
-- itself stays the same near-black for every kind.
local KINDS = {
	success = { Icon = "circle-check", Color = "Success" },
	warning = { Icon = "triangle-alert", Color = "Warning" },
	error = { Icon = "circle-x", Color = "Error" },
	info = { Icon = "info", Color = "Info" },
}

local Players = game:GetService("Players")

local Notifications = {}

local gui, root
local toasts = {} -- open toasts, newest first
local alive = {} -- every toast whose slot still exists (open or closing)
local serial = 0

-- Stops every timer/connection of a toast without animating (used when the host
-- goes away, so nothing runs against destroyed instances later).
local function kill(toast)
	toast.Closed = true
	for _, thread in toast._threads do
		if coroutine.status(thread) ~= "dead" then
			pcall(task.cancel, thread)
		end
	end
	table.clear(toast._threads)
	for _, connection in toast._connections do
		connection:Disconnect()
	end
	table.clear(toast._connections)
end

local function purge()
	for toast in alive do
		kill(toast)
	end
	table.clear(alive)
	table.clear(toasts)
end

local function host()
	if root and root.Parent and gui and gui.Parent then
		return root
	end
	-- The old host was destroyed from outside: drop its toasts and their timers.
	purge()
	if gui then
		gui:Destroy()
	end
	local sizes = Theme.Sizes
	gui = Create.new("ScreenGui", {
		Name = "UILibNotifications",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ScreenInsets = Enum.ScreenInsets.None,
		DisplayOrder = 1000001,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	root = Create.new("Frame", {
		Name = "Root",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -sizes.NotifyMargin, 0, sizes.NotifyMargin),
		Size = UDim2.new(0, sizes.NotifyWidth, 1, -2 * sizes.NotifyMargin),
		BackgroundTransparency = 1,
		Parent = gui,
		-- The gap lives inside each slot (below the card), so a closing toast
		-- collapses its gap too and the stack reflows without a final jump.
		Create.List(Enum.FillDirection.Vertical, 0),
	})
	gui.Parent = GuiParent()
	GuiParent.Guard(gui)
	return root
end

function Notifications.Notify(options, text, duration)
	if type(options) ~= "table" then
		options = { Title = options, Text = text, Duration = duration }
	end
	local sizes, colors, motion = Theme.Sizes, Theme.Colors, Theme.Motion
	local pad = sizes.NotifyPad
	local gap = sizes.NotifyGap
	local lifetime = math.clamp(tonumber(options.Duration) or 3, 0.5, 60)
	local parent = host()

	serial += 1
	-- The slot is the layout cell; its height is animated so the stack reflows
	-- smoothly. It does not clip: clipping cut off the card's stroke and the
	-- slide-in. The card is fully faded before the slot collapses instead.
	local slot = Create.new("Frame", {
		Name = "Notification",
		LayoutOrder = -serial,
		Size = UDim2.fromScale(1, 0),
		BackgroundTransparency = 1,
		Parent = parent,
	})

	local card = Create.new("TextButton", {
		Name = "Card",
		Position = UDim2.fromOffset(sizes.NotifySlide, 0),
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		-- White so the gradient below supplies the real colours (top -> bottom, like the site's cards).
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1,
		Parent = slot,
		Create.new("UICorner", { CornerRadius = UDim.new(0, sizes.NotifyRadius) }),
		Create.new("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(colors.NotifyTop or colors.Notify, colors.NotifyBottom or colors.Notify),
		}),
	})
	local stroke = Create.new("UIStroke", {
		Color = colors.NotifyStroke,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Transparency = 1,
		Parent = card,
	})

	local lineGap = 8
	local content = Create.new("Frame", {
		Name = "Content",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = card,
		Create.Padding(pad, pad, pad, pad + sizes.NotifyLine + lineGap),
		Create.List(Enum.FillDirection.Vertical, 4),
	})

	local kind = KINDS[string.lower(tostring(options.Type or ""))]
	local tint = if kind then colors[kind.Color] else colors.Accent
	local iconSize = sizes.NotifyIcon
	local titleHeight = Theme.TextSizes.NotifyTitle + 2

	local titleRow = Create.new("Frame", {
		Name = "TitleRow",
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, math.max(titleHeight, if kind then iconSize else 0)),
		BackgroundTransparency = 1,
		Parent = content,
	})

	local icon
	if kind then
		icon = Create.new("ImageLabel", {
			Name = "Icon",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.fromOffset(iconSize, iconSize),
			ImageColor3 = tint,
			ImageTransparency = 1,
			Parent = titleRow,
		})
		Icons.Apply(icon, kind.Icon)
	end

	local titleX = if kind then iconSize + 8 else 0
	local title = Create.new("TextLabel", {
		Name = "Title",
		Position = UDim2.fromOffset(titleX, 0),
		Size = UDim2.new(1, -titleX, 1, 0),
		FontFace = Theme.Fonts.NotifyTitle,
		Text = tostring(options.Title or "Notification"),
		TextSize = Theme.TextSizes.NotifyTitle,
		TextColor3 = colors.Text,
		TextTransparency = 1,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextYAlignment = Enum.TextYAlignment.Center,
		Parent = titleRow,
	})

	local hasText = options.Text ~= nil and options.Text ~= ""
	local body = Create.new("TextLabel", {
		Name = "Text",
		LayoutOrder = 2,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		FontFace = Theme.Fonts.NotifyText,
		Text = tostring(options.Text or ""),
		TextSize = Theme.TextSizes.NotifyText,
		TextColor3 = colors.NotifyText or colors.ElementText,
		TextTransparency = 1,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Visible = hasText,
		Parent = content,
	})

	local line = Create.new("Frame", {
		Name = "Line",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, pad, 1, -pad),
		Size = UDim2.new(1, -2 * pad, 0, sizes.NotifyLine),
		BackgroundColor3 = colors.Track,
		BackgroundTransparency = 1,
		Parent = card,
		Create.new("UICorner", { CornerRadius = UDim.new(1, 0) }),
	})
	local fill = Create.new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = tint,
		BackgroundTransparency = 1,
		Parent = line,
		Create.new("UICorner", { CornerRadius = UDim.new(1, 0) }),
	})

	local toast = {
		Closed = false,
		Type = if kind then string.lower(tostring(options.Type)) else nil,
		_threads = {},
		_connections = {},
	}

	local function later(delay, callback)
		local thread = task.delay(delay, callback)
		table.insert(toast._threads, thread)
		return thread
	end

	local function connect(signal, callback)
		local connection = signal:Connect(callback)
		table.insert(toast._connections, connection)
		return connection
	end

	local function fade(visible, animate)
		local alpha = if visible then 0 else 1
		Motion.Apply(card, {
			Position = UDim2.fromOffset(if visible then 0 else sizes.NotifySlide, 0),
			BackgroundTransparency = alpha,
		}, animate)
		Motion.Apply(stroke, { Transparency = alpha }, animate)
		Motion.Apply(title, { TextTransparency = alpha }, animate)
		Motion.Apply(body, { TextTransparency = alpha }, animate)
		if icon then
			Motion.Apply(icon, { ImageTransparency = alpha }, animate)
		end
		Motion.Apply(line, { BackgroundTransparency = alpha }, animate)
		Motion.Apply(fill, { BackgroundTransparency = alpha }, animate)
	end

	-- Timer: counts down `remaining`, pauses while the mouse is over the card.
	local remaining = lifetime
	local startedAt, timer

	local function startTimer()
		if toast.Closed or timer then
			return
		end
		startedAt = os.clock()
		timer = later(remaining, toast.Close)
		if Motion.IsEnabled() then
			Motion.Apply(fill, { Size = UDim2.fromScale(0, 1) }, true, remaining, Enum.EasingStyle.Linear)
		end
	end

	local function pauseTimer()
		if toast.Closed or not timer then
			return
		end
		task.cancel(timer)
		timer = nil
		remaining = math.max(remaining - (os.clock() - startedAt), 0.25)
		Motion.Cancel(fill, { Size = true })
	end

	function toast.Close()
		if toast.Closed then
			return
		end
		-- Stops the timer, the entrance and every input connection. Threads made
		-- below are still collected, so Clear can stop a close halfway through.
		kill(toast)
		timer = nil
		local index = table.find(toasts, toast)
		if index then
			table.remove(toasts, index)
		end

		-- 1) slide + fade the card out, 2) collapse the slot so the others move up,
		-- 3) destroy. Fading first means nothing overlaps while the stack reflows.
		Motion.Cancel(fill, { Size = true })
		fade(false, true)
		later(Motion.Time(motion.Duration), function()
			Motion.Apply(slot, { Size = UDim2.fromScale(1, 0) }, true)
			later(Motion.Time(motion.Duration), function()
				alive[toast] = nil
				slot:Destroy()
			end)
		end)
	end

	connect(card.Activated, toast.Close)
	connect(card.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			pauseTimer()
		end
	end)
	connect(card.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			startTimer()
		end
	end)

	-- Keep the slot as tall as the card (+ gap). The first real size also starts
	-- the entrance, so it never animates from a 0-height measurement.
	local opened = false
	local function fit()
		if toast.Closed then
			return
		end
		local height = card.AbsoluteSize.Y
		if height <= 0 then
			return
		end
		Motion.Apply(slot, { Size = UDim2.new(1, 0, 0, height + gap) }, true)
		if not opened then
			opened = true
			fade(true, true)
			startTimer()
		end
	end
	connect(card:GetPropertyChangedSignal("AbsoluteSize"), fit)
	table.insert(toast._threads, task.defer(fit))

	alive[toast] = true
	table.insert(toasts, 1, toast)
	while #toasts > sizes.NotifyMax do
		toasts[#toasts].Close()
	end

	return toast
end

function Notifications.Clear()
	purge()
	if gui then
		gui:Destroy()
	end
	gui, root = nil, nil
end

return Notifications
