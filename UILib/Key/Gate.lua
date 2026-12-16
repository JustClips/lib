local import = ...
local Theme = import("Theme")
local Motion = import("Motion")
local Create = import("Util/Create")
local Backend = import("Key/Backend")
local Object = import("Util/Object")

local Gate = {}

-- Card styling, matched to the website's /key page: near-black card with a
-- 1px white stroke at 8% opacity, mono eyebrow, white primary button, ghost
-- secondary buttons. Everything comes from Theme so it follows the palette.
local colors = Theme.Colors
local CARD = {
	-- Original card colours (before the Dec 12 restyle).
	GradientTop = Color3.fromRGB(22, 22, 22),
	GradientBottom = Color3.fromRGB(22, 22, 22),
	Line = Color3.fromRGB(29, 29, 29),
	LineTransparency = 0,
	FieldLineTransparency = 0,
	FieldFocusTransparency = 0.35,
	Text = Color3.fromRGB(229, 229, 229),
	TextDim = Color3.fromRGB(150, 150, 150),
	TextMuted = Color3.fromRGB(100, 100, 100),
	Input = Color3.fromRGB(28, 28, 28),
	Primary = Color3.fromRGB(45, 25, 30),
	PrimaryHover = Color3.fromRGB(60, 30, 38),
	PrimaryText = Color3.fromRGB(255, 255, 255),
	Ghost = Color3.fromRGB(42, 42, 42),
	GhostFill = Color3.fromRGB(32, 32, 32),
	GhostText = colors.ElementText,
	GhostTextHover = colors.ElementTextHover,
	Neutral = colors.Accent,
	Error = colors.Error,
	Success = colors.Success,
	Radius = 8,
	ControlRadius = 6,
	Pad = 16,
	Width = 376,
	Height = 188,
	PopScale = 0.96,
}

-- Status tones: monochrome, except true errors and successes.
local NEUTRAL, BAD, GOOD = CARD.Neutral, CARD.Error, CARD.Success
local WARN = colors.Warning

local function first(options, ...)
	for index = 1, select("#", ...) do
		local value = options[select(index, ...)]
		if value ~= nil then
			return value
		end
	end
	return nil
end

function Gate.new(window, options, library)
	local trim = Backend.Trim
	local fixedKey = trim(options.Key)
	local enabled = options.KeySystem == true
	-- Keys are checked by the Monolith API: KeySystem = true without a fixed Key,
	-- or MonolithKey = true. (UnknownHubKey from the old site still
	-- switch it on, so old scripts keep working, but they talk to Monolith now.)
	local remote = options.MonolithKey == true
		or options.UnknownHubKey == true
		or options.UnknownHubKeySystem == true
		or (enabled and fixedKey == "")
	local mode = if remote then "remote" elseif enabled and fixedKey ~= "" then "fixed" else nil
	if not mode then
		return nil
	end
	local urls = Backend.Urls(first(options, "ApiUrl", "MonolithUrl"))

	local premiumKeys = {}
	for _, value in (if type(options.PremiumKeys) == "table" then options.PremiumKeys else { options.PremiumKey }) do
		value = trim(value)
		if value ~= "" then
			premiumKeys[value] = true
		end
	end

	local self = Object({
		PremiumKeys = premiumKeys,
		Window = window,
		Library = library,
		Mode = mode,
		FixedKey = fixedKey,
		DeveloperKey = trim(first(options, "DeveloperKey", "DevKey")),
		VerifyUrl = trim(first(options, "KeyVerifyUrl") or urls.Verify),
		-- Forced: GetKeyLink / KeyLink options are ignored, Get Key always copies the Discord invite.
		Link = Backend.DISCORD_INVITE,
		OnGetKey = options.OnGetKey,
		Folder = trim(options.KeyFolder or "UILib"),
		Tag = trim(options.KeyStorageTag or (if remote then "monolith_key" else "key")),
		ExpireText = options.Expire,
		SubmitText = options.SubmitKeyText or "Unlock",
		Unlocked = false,
		Busy = false,
	}, Gate)

	self.GetKeyText = options.GetKeyText or "Get Key"
	self:_build(self.GetKeyText)
	self:_buildExpiry()

	local saved = Backend.Read(self.Folder, self.Tag)
	local savedKey = trim(if type(saved) == "table" then saved.key or saved.value else saved)
	if savedKey ~= "" then
		self.Input.Text = savedKey
	end
	if savedKey ~= "" and self.Mode ~= "remote" then
		-- Fixed keys check instantly, so a valid saved key never shows the card.
		local ok, meta = self:_validate(savedKey)
		if ok then
			self:_accept(savedKey, meta, false)
		end
	end
	if not self.Unlocked then
		self:_lock(false)
	end
	if savedKey == "" and self.Mode == "remote" then
		-- No saved key: ask once with an empty key. When the site is in "no key
		-- needed" mode the API says valid + keyless and the card never shows.
		task.spawn(function()
			local okCall, ok, meta = pcall(Backend.CheckRemote, self.VerifyUrl, "", true)
			if okCall and ok and type(meta) == "table" and meta.keyless == true
				and not self.Window.Destroyed and not self.Unlocked then
				self:_accept("", meta, true)
			end
		end)
	end
	if savedKey ~= "" and self.Mode == "remote" then
		-- A remote check is an HTTP request: run it off the constructor's thread so the
		-- window is parented and drawn (card showing "Checking saved key...") meanwhile.
		self:_setBusy(true)
		self:_status("Checking saved key...", NEUTRAL)
		task.spawn(function()
			local okCall, ok, meta = pcall(self._validate, self, savedKey)
			if not okCall then
				ok, meta = false, { code = "MONOLITH_REQUEST_FAILED", message = "Key check failed: " .. tostring(ok) }
			end
			if self.Window.Destroyed or self.Unlocked then
				return
			end
			self:_setBusy(false)
			if ok then
				self:_accept(savedKey, meta, true)
			else
				local text, color = Backend.Describe(meta)
				self:_status(text, color)
			end
		end)
	end
	return self
end

function Gate:_build(getKeyText)
	local fonts, pad = Theme.Fonts, CARD.Pad
	local width = math.min(CARD.Width, Theme.Sizes.KeyWidth - 16)
	local height = math.min(CARD.Height, Theme.Sizes.KeyHeight - 16)

	self.Frame = Create.new("Frame", {
		Name = "KeyGateRoot",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 4,
		Parent = self.Window.Frame,
	})

	self.Card = Create.new("Frame", {
		Name = "KeyGateCard",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(width, height),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = self.Frame,
		Create.new("UICorner", { CornerRadius = UDim.new(0, CARD.Radius) }),
		Create.new("UIGradient", {
			Color = ColorSequence.new(CARD.GradientTop, CARD.GradientBottom),
			Rotation = 90,
		}),
		Create.new("UIStroke", {
			Color = CARD.Line,
			Transparency = CARD.LineTransparency,
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
	})
	self.CardScale = Create.new("UIScale", { Scale = 1, Parent = self.Card })

	Create.new("TextLabel", {
		Name = "Eyebrow",
		Position = UDim2.fromOffset(pad, pad),
		Size = UDim2.new(1, -pad * 2, 0, 12),
		FontFace = fonts.Mono,
		Text = "KEY SYSTEM",
		TextSize = 10,
		TextColor3 = CARD.TextMuted,
		TextYAlignment = Enum.TextYAlignment.Center,
		Parent = self.Card,
	})

	Create.new("TextLabel", {
		Name = "Title",
		Position = UDim2.fromOffset(pad, pad + 16),
		Size = UDim2.new(1, -pad * 2, 0, 20),
		FontFace = fonts.Title,
		Text = "Unlock access",
		TextSize = 18,
		TextColor3 = CARD.Text,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = self.Card,
	})

	Create.new("TextLabel", {
		Name = "Subtitle",
		Position = UDim2.fromOffset(pad, pad + 36),
		Size = UDim2.new(1, -pad * 2, 0, 16),
		FontFace = fonts.Element,
		Text = "Enter your key to unlock the window.",
		TextSize = 12,
		TextColor3 = CARD.TextDim,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = self.Card,
	})

	self.Input = Create.new("TextBox", {
		Name = "KeyInput",
		Position = UDim2.fromOffset(pad, pad + 64),
		Size = UDim2.new(1, -pad * 2, 0, 32),
		BackgroundColor3 = CARD.Input,
		ClearTextOnFocus = false,
		ClipsDescendants = true,
		FontFace = fonts.Mono,
		PlaceholderText = "Enter key here",
		PlaceholderColor3 = CARD.TextMuted,
		Text = "",
		TextColor3 = CARD.Text,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		Parent = self.Card,
		Create.new("UICorner", { CornerRadius = UDim.new(0, CARD.ControlRadius) }),
		Create.Padding(12, 12),
	})
	self.InputStroke = Create.new("UIStroke", {
		Color = CARD.Line,
		Transparency = CARD.FieldLineTransparency,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = self.Input,
	})
	self.Input.Focused:Connect(function()
		self._focused = true
		if not self._pulsing then
			Motion.Apply(self.InputStroke, { Color = CARD.Line, Transparency = CARD.FieldFocusTransparency }, true)
		end
	end)

	self.Status = Create.new("TextLabel", {
		Name = "Status",
		Position = UDim2.fromOffset(pad, pad + 100),
		Size = UDim2.new(1, -pad * 2, 0, 16),
		FontFace = fonts.Element,
		Text = "",
		TextSize = 11,
		TextColor3 = NEUTRAL,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = self.Card,
	})

	local function button(name, text, anchorX, position, primary)
		local idle = {
			BackgroundColor3 = if primary then CARD.Primary else CARD.GhostFill,
			BackgroundTransparency = 0,
			TextColor3 = if primary then CARD.PrimaryText else CARD.GhostText,
		}
		local hover = {
			BackgroundColor3 = if primary then CARD.PrimaryHover else CARD.Ghost,
			BackgroundTransparency = 0,
			TextColor3 = if primary then CARD.PrimaryText else CARD.GhostTextHover,
		}
		local frame = Create.new("TextButton", {
			Name = name,
			AnchorPoint = Vector2.new(anchorX, 1),
			Position = position,
			Size = UDim2.new(0.5, -(pad + 4), 0, 32),
			BackgroundColor3 = idle.BackgroundColor3,
			BackgroundTransparency = idle.BackgroundTransparency,
			FontFace = fonts.Value,
			Text = text,
			TextColor3 = idle.TextColor3,
			TextSize = 12,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Selectable = false,
			Parent = self.Card,
			Create.new("UICorner", { CornerRadius = UDim.new(0, CARD.ControlRadius) }),
		})
		if not primary then
			Create.new("UIStroke", {
				Color = CARD.Line,
				Transparency = CARD.FieldLineTransparency,
				Thickness = 1,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Parent = frame,
			})
		end
		frame.MouseEnter:Connect(function()
			Motion.Apply(frame, hover, true)
		end)
		frame.MouseLeave:Connect(function()
			Motion.Apply(frame, idle, true)
		end)
		return frame
	end

	-- Ghost on the left, primary on the right; both sit `pad` from the card edges.
	self.GetButton = button("GetKeyButton", getKeyText, 0, UDim2.new(0, pad, 1, -pad), false)
	self.SubmitButton = button("SubmitKeyButton", self.SubmitText, 1, UDim2.new(1, -pad, 1, -pad), true)
	if self.Window.PremiumLink ~= "" then
		self.PremiumButton = button("BuyPremiumButton", "Buy Premium", 0.5, UDim2.new(0.5, 0, 1, -pad), false)
		-- Three equal columns with 8px gaps: (width - 2*pad - 2*8) / 3.
		local third = UDim2.new(1 / 3, -(pad * 2 + 16) / 3, 0, 32)
		self.GetButton.Size, self.PremiumButton.Size, self.SubmitButton.Size = third, third, third
		self.PremiumButton.Activated:Connect(function()
			self:BuyPremium()
		end)
	end

	self.GetButton.Activated:Connect(function()
		if self.Upgrading then
			self:CancelUpgrade()
		else
			self:GetKey()
		end
	end)

	self.SubmitButton.Activated:Connect(function()
		self:TryUnlock()
	end)
	self.Input.FocusLost:Connect(function(enterPressed)
		self._focused = false
		if not self._pulsing then
			Motion.Apply(self.InputStroke, { Color = CARD.Line, Transparency = CARD.FieldLineTransparency }, true)
		end
		if enterPressed then
			self:TryUnlock()
		end
	end)

	self.Window:_makeDraggable({ self.Card })

	-- Wake any Wait() callers if the window goes away before unlocking.
	self._waiters = {}
	self.Frame.Destroying:Connect(function()
		self:_wake()
	end)
	self.Window:OnClose(function()
		self:_wake()
	end)
end

function Gate:_buildExpiry()
	local sizes, window = Theme.Sizes, self.Window
	self.ExpiryLabel = Create.new("TextLabel", {
		Name = "Expiry",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -(sizes.SidebarPadX + sizes.ItemPadX), 0, 0),
		Size = UDim2.new(0.5, 0, 1, 0),
		FontFace = Theme.Fonts.Footer,
		RichText = true,
		Text = "",
		TextSize = Theme.TextSizes.Footer,
		TextColor3 = Theme.Colors.SectionLabel,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextYAlignment = Enum.TextYAlignment.Center,
		Parent = window.Bottom,
	})
	self:_tickExpiry()
end

-- The countdown only ticks while there is a deadline; otherwise the label is static.
function Gate:_startTicker()
	self:_tickExpiry()
	if self._ticking or not self.Deadline then
		return
	end
	self._ticking = true
	task.spawn(function()
		while self.Deadline and self.ExpiryLabel.Parent and not self.Window.Destroyed do
			task.wait(1)
			self:_tickExpiry()
		end
		self._ticking = false
	end)
end

function Gate:_tickExpiry()
	local value
	if self.Deadline then
		local remaining = math.max(0, math.ceil(self.Deadline - os.clock()))
		if remaining <= 0 then
			value = "expired"
			if self.Unlocked then
				self:Expire()
			end
		else
			value = Backend.FormatDuration(remaining)
		end
	elseif self._expired then
		value = "expired"
	else
		value = tostring(self.ExpireText or "never")
	end
	local label = self.ExpiryLabel
	if not label or not label.Parent then
		return
	end
	local accent = "#" .. string.upper(Theme.Colors.Accent:ToHex())
	local text = string.format('expires <font color="%s">%s</font>', accent, value)
	if label.Text ~= text then
		label.Text = text
	end
end

function Gate:_status(text, color)
	self.Status.Text = tostring(text or "")
	self.Status.TextColor3 = color or NEUTRAL
end

function Gate:_pulse(color)
	self._pulseId = (self._pulseId or 0) + 1
	local id = self._pulseId
	self._pulsing = true
	Motion.Apply(self.InputStroke, { Color = color, Transparency = 0.2 }, true)
	task.delay(0.6, function()
		if self._pulseId ~= id or not self.InputStroke.Parent then
			return
		end
		self._pulsing = false
		Motion.Apply(self.InputStroke, {
			Color = CARD.Line,
			Transparency = if self._focused then CARD.FieldFocusTransparency else CARD.FieldLineTransparency,
		}, true)
	end)
end

function Gate:_setBusy(busy, label)
	self.Busy = busy
	self.SubmitButton.Text = if busy then (label or "Checking...") else self.SubmitText
	self.Input.TextEditable = not busy
end

function Gate:_validate(key)
	key = Backend.Trim(key)
	if key == "" then
		return false, { code = "KEY_EMPTY", message = "Enter a key first." }
	end
	if self.DeveloperKey ~= "" and key == self.DeveloperKey then
		return true, { code = "KEY_VALID", message = "Developer key valid.", keyType = "premium" }
	end
	if self.Mode == "fixed" then
		if self.PremiumKeys[key] then
			return true, { code = "KEY_VALID", message = "Premium key valid.", keyType = "premium" }
		end
		if key == self.FixedKey then
			return true, { code = "KEY_VALID", message = "Key valid." }
		end
		return false, { code = "KEY_INVALID", message = "Invalid key." }
	end
	return Backend.CheckRemote(self.VerifyUrl, key)
end

function Gate:TryUnlock()
	if self.Busy or self.Unlocked or self.Window.Destroyed then
		return false
	end
	local key = Backend.Trim(self.Input.Text)
	if key == "" then
		self:_status("Enter a key first.", BAD)
		self:_pulse(BAD)
		return false
	end

	-- Remote checks yield on HTTP. Callers are button/FocusLost handlers, which run on
	-- their own threads, and Busy blocks re-entry while the request is in flight.
	self:_setBusy(true)
	if self.Mode == "remote" then
		self:_status("Checking key...", NEUTRAL)
	end
	local okCall, ok, meta = pcall(self._validate, self, key)
	if self.Window.Destroyed then
		return false
	end
	self:_setBusy(false)
	if not okCall then
		ok, meta = false, { code = "MONOLITH_REQUEST_FAILED", message = "Key check failed: " .. tostring(ok) }
	end
	if self.Unlocked then
		return ok == true
	end

	if not ok then
		local text, color = Backend.Describe(meta)
		self:_status(text, color)
		self:_pulse(BAD)
		return false
	end

	self:_accept(key, meta, true)
	return true
end

function Gate:_accept(key, meta, animate)
	-- A keyless pass (site in "no key needed" mode) has no key worth saving.
	if key ~= "" then
		Backend.Write(self.Folder, self.Tag, {
			key = key,
			value = key,
			verified = true,
			mode = self.Mode,
		})
	end
	Backend.Publish(self.Library, key, meta)

	local remaining = Backend.KeySecondsRemaining(meta)
	self.Deadline = if remaining then os.clock() + math.max(0, remaining) else nil
	self._expired = false
	self.Meta = meta
	self.Key = key
	if self.Upgrading then
		self.Upgrading = false
		self.GetButton.Text = self.GetKeyText
	end
	self.Window:_setPremium(meta)
	self:_unlock(animate)
	self:_startTicker()
end

function Gate:GetKey()
	if type(self.OnGetKey) == "function" then
		local ok, handled = pcall(self.OnGetKey, self.Link)
		if ok and handled == true then
			return
		end
	end
	if self.Link == "" then
		self:_status("No key link configured.", BAD)
	elseif Backend.CopyToClipboard(self.Link) then
		self:_status("Key link copied to clipboard.", GOOD)
	else
		self:_status("Clipboard unavailable: " .. self.Link, WARN)
	end
end

function Gate:BuyPremium()
	local link = self.Window.PremiumLink
	if type(self.Window.OnBuyPremium) == "function" then
		local ok, handled = pcall(self.Window.OnBuyPremium, link)
		if ok and handled == true then
			return
		end
	end
	if Backend.CopyToClipboard(link) then
		self:_status("Premium link copied. A premium key skips the free key.", GOOD)
	else
		self:_status("Clipboard unavailable: " .. link, WARN)
	end
end

function Gate:Upgrade()
	if not self.Unlocked or self.Upgrading then
		return
	end
	self.Upgrading = true
	self.Input.Text = ""
	self.GetButton.Text = "Back"
	self:_lock(true)
	self:_status("Enter your premium key, or tap Buy Premium.", NEUTRAL)
end

function Gate:CancelUpgrade()
	if not self.Upgrading then
		return
	end
	self.Upgrading = false
	self.GetButton.Text = self.GetKeyText
	self.Input.Text = self.Key or ""
	self:_unlock(true)
end

function Gate:Expire()
	if self.Upgrading then
		self.Upgrading = false
		self.GetButton.Text = self.GetKeyText
	end
	self.Deadline = nil
	self._expired = true
	self.Input.Text = ""
	self:_lock(true)
	self:_status("Key expired. Get a new one and retry.", WARN)
	self:_tickExpiry()
end

function Gate:_setChrome(visible)
	local window = self.Window
	window.Header.Visible = visible
	window.Bottom.Visible = visible
	window.Sidebar.Frame.Visible = visible
	window.Content.Visible = visible
	window.Divider.Visible = visible
	window.Frame.BackgroundTransparency = if visible then 0 else 1
	if not visible then
		window.Search:_hide()
	end
end

function Gate:_lock(animate)
	local sizes = Theme.Sizes
	local wasOpen = self.Frame.Visible
	self.Unlocked = false
	self.Window.KeyVerified = false
	self:_setChrome(false)
	self.Frame.Visible = true
	Motion.Apply(self.Window.Frame, { Size = UDim2.fromOffset(sizes.KeyWidth, sizes.KeyHeight) }, animate)
	if not wasOpen then
		-- Open: the window morphs down to the key size while the card settles in from
		-- a slight scale. Motion.Apply cancels any running close/open tween first.
		if animate and Motion.Enabled then
			self.CardScale.Scale = CARD.PopScale
		end
		Motion.Apply(self.CardScale, { Scale = 1 }, animate)
	end
end

function Gate:_unlock(animate)
	self.Unlocked = true
	self.Window.KeyVerified = true
	-- Close: hide the card at once (no half-faded card over the chrome) and let the
	-- window grow back to full size, revealing the chrome through ClipsDescendants.
	Motion.Apply(self.CardScale, { Scale = 1 }, false)
	self.Frame.Visible = false
	self:_status("")
	self:_setChrome(true)
	Motion.Apply(self.Window.Frame, { Size = self.Window._fullSize }, animate)
	self:_wake()
end

function Gate:_wake()
	local waiters = self._waiters
	if not waiters or #waiters == 0 then
		return
	end
	self._waiters = {}
	for _, thread in waiters do
		if coroutine.status(thread) == "suspended" then
			task.spawn(thread)
		end
	end
end

function Gate:Wait()
	-- Event-driven: parks the caller until _unlock or the window is destroyed,
	-- instead of polling every frame.
	while not self.Unlocked and not self.Window.Destroyed and self.Frame.Parent do
		table.insert(self._waiters, coroutine.running())
		coroutine.yield()
	end
	if not self.Unlocked then
		error("UILib: the key window was closed before the key was verified", 0)
	end
end

return Gate
