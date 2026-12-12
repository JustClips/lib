local import = ...
local Theme = import("Theme")
local Icons = import("Icons")
local Motion = import("Motion")
local Create = import("Util/Create")

local Parts = {}

local TextService = game:GetService("TextService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

Parts.Touch = UserInputService.TouchEnabled and not UserInputService.MouseEnabled

-- Weak keys so a label that is dropped without :Destroy() doesn't pin its state.
local marquees = setmetatable({}, { __mode = "k" })
local widths = {}

local function disconnectAll(list)
	for index, connection in list do
		connection:Disconnect()
		list[index] = nil
	end
end

local function stopTweens(state)
	for _, tween in state.Tweens do
		tween:Cancel()
	end
	table.clear(state.Tweens)
end

function Parts.ClipLabel(label)
	local clip = Create.new("Frame", {
		Name = label.Name .. "Clip",
		AnchorPoint = label.AnchorPoint,
		Position = label.Position,
		Size = label.Size,
		LayoutOrder = label.LayoutOrder,
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = label.Parent,
	})
	label.AnchorPoint = Vector2.zero
	label.Position = UDim2.fromScale(0, 0)
	label.Size = UDim2.fromScale(1, 1)
	label.Parent = clip
	local state = { Clip = clip, Token = 0, Tweens = {}, Watch = {} }
	marquees[label] = state
	label.Destroying:Connect(function()
		state.Token += 1
		stopTweens(state)
		disconnectAll(state.Watch)
		if state.GhostSync then
			state.GhostSync:Disconnect()
		end
		marquees[label] = nil
	end)
	return clip
end

-- Unscaled width of the label's full text. Cached per text/font/size, so the
-- ticker never measures the same string twice.
local function textWidth(label)
	local text, size, font = label.Text, label.TextSize, label.FontFace
	local key = text .. "\0" .. size .. "\0" .. font.Family .. "\0" .. font.Weight.Name
	local cached = widths[key]
	if cached then
		return cached
	end
	local ok, bounds = pcall(function()
		local params = Instance.new("GetTextBoundsParams")
		params.Text = text
		params.Font = font
		params.Size = size
		params.Width = 100000
		return TextService:GetTextBoundsAsync(params)
	end)
	if not (ok and bounds) then
		ok, bounds = pcall(function()
			return TextService:GetTextSize(text, size, Enum.Font.BuilderSansMedium, Vector2.new(100000, 100000))
		end)
	end
	local width = if ok and bounds then bounds.X else 0
	widths[key] = width
	return width
end

-- Product of every UIScale above the clip (the window's scale), so
-- AbsoluteSize can be compared with unscaled text bounds.
local function scaleOf(instance)
	local scale = 1
	local node = instance
	while node do
		local uiScale = node:FindFirstChildOfClass("UIScale")
		if uiScale then
			scale *= uiScale.Scale
		end
		node = node.Parent
	end
	return if scale > 0 then scale else 1
end

local function clearGhost(state)
	if state.Ghost then
		state.GhostSync:Disconnect()
		state.Ghost:Destroy()
		state.Ghost = nil
		state.GhostSync = nil
	end
end

local function settle(state, label)
	stopTweens(state)
	clearGhost(state)
	label.Position = UDim2.fromScale(0, 0)
	label.Size = UDim2.fromScale(1, 1)
	label.TextTruncate = Enum.TextTruncate.AtEnd
	state.Text = nil
end

-- Brings the text back to rest. When it is mid-scroll it eases to whichever
-- copy (label or ghost) is closer to the start instead of snapping back.
local function rest(state, label, animate)
	stopTweens(state)
	local x = label.Position.X.Offset
	local distance = state.Distance or 0
	if not (animate and Motion.Enabled and state.Ghost and x < 0 and distance > 0) then
		settle(state, label)
		return
	end
	local token = state.Token
	local target = if x < -distance / 2 then -distance else 0
	local tween = TweenService:Create(
		label,
		TweenInfo.new(Theme.Motion.Duration, Theme.Motion.Style, Enum.EasingDirection.Out),
		{ Position = UDim2.fromOffset(target, 0) }
	)
	table.insert(state.Tweens, tween)
	tween.Completed:Connect(function(status)
		if status == Enum.PlaybackState.Completed and state.Token == token then
			settle(state, label)
		end
	end)
	tween:Play()
end

local function ghostOf(state, label, offset)
	local ghost = state.Ghost
	if not ghost then
		ghost = label:Clone()
		for _, child in ghost:GetChildren() do
			child:Destroy()
		end
		ghost.Name = "Ghost"
		ghost.BorderSizePixel = 0
		ghost.Parent = label
		state.Ghost = ghost
		state.GhostSync = label:GetPropertyChangedSignal("TextColor3"):Connect(function()
			ghost.TextColor3 = label.TextColor3
		end)
	end
	ghost.Text = label.Text
	ghost.TextColor3 = label.TextColor3
	ghost.TextTruncate = Enum.TextTruncate.None
	ghost.AnchorPoint = Vector2.zero
	ghost.Position = UDim2.fromOffset(offset, 0)
	ghost.Size = UDim2.fromScale(1, 1)
	return ghost
end

local function tick(state, label, token, full)
	local motion = Theme.Motion
	local width = math.ceil(full)
	local distance = width + motion.MarqueeGap
	stopTweens(state)
	-- Same text and the ticker was already running: carry on from where it is.
	if state.Text ~= label.Text or state.Distance ~= distance or not state.Ghost then
		label.Position = UDim2.fromOffset(0, 0)
	end
	state.Text = label.Text
	state.Distance = distance
	label.TextTruncate = Enum.TextTruncate.None
	label.Size = UDim2.new(0, width + 2, 1, 0)
	ghostOf(state, label, distance)

	local x = math.clamp(label.Position.X.Offset, -distance, 0)
	local goal = { Position = UDim2.fromOffset(-distance, 0) }
	local speed = math.max(motion.MarqueeSpeed, 1)
	local first = TweenService:Create(label, TweenInfo.new((distance + x) / speed, Enum.EasingStyle.Linear), goal)
	local loop = TweenService:Create(
		label,
		TweenInfo.new(distance / speed, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1, false, motion.MarqueePause),
		goal
	)
	state.Tweens = { first, loop }
	first.Completed:Connect(function(status)
		if status == Enum.PlaybackState.Completed and state.Token == token then
			label.Position = UDim2.fromOffset(0, 0)
			loop:Play()
		end
	end)
	first:Play()
end

-- Scrolls a clipped label whose text doesn't fit. Event driven: it re-measures
-- only when the text or the clip size changes, and it never polls.
function Parts.Marquee(label, active, _persistent)
	local state = marquees[label]
	if not state then
		return
	end
	state.Token += 1
	local token = state.Token
	disconnectAll(state.Watch)
	if not active or not Motion.Enabled then
		rest(state, label, not active)
		return
	end

	local function alive()
		return state.Token == token and label.Parent ~= nil
	end

	local queued = false
	local function run()
		queued = false
		if not alive() then
			return
		end
		local clip = state.Clip
		if clip.AbsoluteSize.X <= 0 or clip.AbsoluteSize.Y <= 0 then
			return
		end
		local full = textWidth(label)
		if not alive() then
			return
		end
		local overflow = full - clip.AbsoluteSize.X / scaleOf(clip)
		if overflow <= 1 then
			rest(state, label, false)
		else
			tick(state, label, token, full)
		end
	end
	local function schedule()
		if not queued then
			queued = true
			task.defer(run)
		end
	end

	table.insert(state.Watch, state.Clip:GetPropertyChangedSignal("AbsoluteSize"):Connect(schedule))
	table.insert(state.Watch, label:GetPropertyChangedSignal("Text"):Connect(schedule))
	table.insert(state.Watch, label:GetPropertyChangedSignal("TextSize"):Connect(schedule))

	local delay = Theme.Motion.MarqueeDelay
	if delay and delay > 0 then
		queued = true
		task.delay(delay, run)
	else
		schedule()
	end
end

function Parts.Switch(parent)
	local sizes, colors = Theme.Sizes, Theme.Colors
	local inset = sizes.KnobInset
	local knobSize = sizes.SwitchHeight - 2 * inset

	local frame = Create.new("Frame", {
		Name = "Switch",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(sizes.SwitchWidth, sizes.SwitchHeight),
		BackgroundColor3 = colors.SwitchOff,
		BorderSizePixel = 0,
		Parent = parent,
		Create.new("UICorner", { CornerRadius = UDim.new(1, 0) }),
	})

	local knob = Create.new("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, inset, 0.5, 0),
		Size = UDim2.fromOffset(knobSize, knobSize),
		BackgroundColor3 = colors.Knob,
		BorderSizePixel = 0,
		Parent = frame,
		Create.new("UICorner", { CornerRadius = UDim.new(1, 0) }),
	})

	local switch = { Frame = frame, Knob = knob, On = false, Hovered = false }

	-- On: silver track with a black knob so it reads. Off: dark track, light knob.
	local function paint(animate)
		local off = if switch.Hovered then colors.SwitchOffHover else colors.SwitchOff
		Motion.Apply(frame, { BackgroundColor3 = if switch.On then colors.Accent else off }, animate)
		Motion.Apply(knob, { BackgroundColor3 = if switch.On then colors.OnAccent else colors.Knob }, animate)
	end

	function switch.Set(on, animate)
		switch.On = on
		local x = if on then sizes.SwitchWidth - sizes.SwitchHeight + inset else inset
		paint(animate)
		Motion.Apply(knob, { Position = UDim2.new(0, x, 0.5, 0) }, animate)
	end

	function switch.SetHover(hovered)
		switch.Hovered = hovered
		paint(true)
	end

	return switch
end

function Parts.Square(parent, icon)
	local sizes, colors = Theme.Sizes, Theme.Colors

	local frame = Create.new("Frame", {
		Name = "Square",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(sizes.ButtonSize, sizes.ButtonSize),
		BackgroundColor3 = colors.Track,
		BorderSizePixel = 0,
		Parent = parent,
		Create.new("UICorner", { CornerRadius = UDim.new(0, sizes.ButtonRadius) }),
	})
	local scale = Create.new("UIScale", { Parent = frame })

	local image = Create.new("ImageLabel", {
		Name = "Icon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(sizes.ButtonIconSize, sizes.ButtonIconSize),
		ImageColor3 = colors.Muted,
		Parent = frame,
	})
	Icons.Apply(image, icon or "pointer")

	local square = { Frame = frame, Icon = image, Scale = scale, Hovered = false }
	local pressToken = 0

	local function rest()
		return if square.Hovered then colors.TrackHover else colors.Track, if square.Hovered then colors.Text else colors.Muted
	end

	-- Calm press: ease down quickly, ease back with quint out (no Back overshoot,
	-- no instant scale jump). Rapid presses restart cleanly via the token.
	function square.Press()
		local motion = Theme.Motion
		local background, iconColor = rest()
		pressToken += 1
		local token = pressToken
		frame.BackgroundColor3 = colors.Accent
		image.ImageColor3 = colors.OnAccent
		Motion.Apply(frame, { BackgroundColor3 = background }, true, motion.PressDuration, Enum.EasingStyle.Quad)
		Motion.Apply(image, { ImageColor3 = iconColor }, true, motion.PressDuration, Enum.EasingStyle.Quad)
		if not Motion.Enabled then
			scale.Scale = 1
			return
		end
		local down = motion.PressDuration * 0.25
		Motion.Apply(scale, { Scale = motion.PressScale }, true, down, Enum.EasingStyle.Quad)
		task.delay(down, function()
			if pressToken == token and frame.Parent then
				Motion.Apply(scale, { Scale = 1 }, true, motion.PressDuration - down, Enum.EasingStyle.Quint)
			end
		end)
	end

	function square.SetHover(hovered)
		square.Hovered = hovered
		local background, iconColor = rest()
		Motion.Apply(frame, { BackgroundColor3 = background }, true)
		Motion.Apply(image, { ImageColor3 = iconColor }, true)
	end

	return square
end

function Parts.Hover(element, row, extra)
	local colors = Theme.Colors
	local function set(hovered)
		element.Hovered = hovered
		if element.Label then
			Motion.Apply(element.Label, { TextColor3 = if hovered then colors.ElementTextHover else colors.ElementText }, true)
			if not Parts.Touch then
				Parts.Marquee(element.Label, hovered)
			end
		end
		if type(element.Switch) == "table" then
			element.Switch.SetHover(hovered)
		end
		if type(element.Square) == "table" then
			element.Square.SetHover(hovered)
		end
		if extra then
			extra(hovered)
		end
	end
	row.MouseEnter:Connect(function()
		if not element.Hovered then
			set(true)
		end
	end)
	row.MouseLeave:Connect(function()
		if element.Hovered then
			set(false)
		end
	end)
	if not Parts.Touch then
		row.InputChanged:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseMovement and not element.Hovered then
				set(true)
			end
		end)
	end
	if Parts.Touch and element.Label then
		Parts.Marquee(element.Label, true, true)
	end
end

-- Remembers each ScrollingFrame's own setting so unlocking restores it
-- instead of forcing scrolling back on.
local scrollSaved = setmetatable({}, { __mode = "k" })

function Parts.LockScroll(object, locked)
	local parent = object.Parent
	while parent do
		if parent:IsA("ScrollingFrame") then
			if locked then
				if scrollSaved[parent] == nil then
					scrollSaved[parent] = parent.ScrollingEnabled
				end
				parent.ScrollingEnabled = false
			else
				local saved = scrollSaved[parent]
				scrollSaved[parent] = nil
				parent.ScrollingEnabled = if saved == nil then true else saved
			end
		end
		parent = parent.Parent
	end
end

function Parts.Trailing(kind)
	local sizes = Theme.Sizes
	if kind == "Button" then
		-- The square sits flush with the row's right edge, same as the switch.
		return sizes.ButtonSize + sizes.AccessoryGap
	elseif kind then
		return sizes.SwitchWidth + sizes.AccessoryGap
	end
	return 0
end

function Parts.Attach(element, row, options)
	local kind = options.Accessory
	if not kind then
		return
	end
	element.Accessory = kind

	local hit = Create.new("TextButton", {
		Name = "Hit",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.new(0, Theme.Sizes.SwitchWidth + 4, 1, 0),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = row,
	})

	if kind == "Toggle" then
		element.Switch = Parts.Switch(row)
		element.Enabled = options.Enabled == true
		element.Switch.Set(element.Enabled, false)
		hit.Activated:Connect(function()
			element:SetEnabled(not element.Enabled)
		end)
	elseif kind == "Button" then
		element.Square = Parts.Square(row, options.Icon)
		hit.Activated:Connect(function()
			element.Square.Press()
			if element.Callback then
				task.spawn(element.Callback, element:Get())
			end
		end)
	end
end

function Parts.SetEnabled(element, on)
	element.Enabled = on == true
	element.Switch.Set(element.Enabled, true)
	element:_fire()
end

function Parts.Fire(element, value)
	if not element.Callback or element.Accessory == "Button" then
		return
	end
	if element.Accessory == "Toggle" then
		task.spawn(element.Callback, value, element.Enabled)
	else
		task.spawn(element.Callback, value)
	end
end

return Parts
