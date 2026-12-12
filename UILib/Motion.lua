local import = ...
local Theme = import("Theme")

local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")

-- Enabled is the master switch. RespectSystem also turns motion off when the
-- player has Roblox's "Reduced Motion" accessibility setting on.
local Motion = { Enabled = true, RespectSystem = true }

local TWEENABLE = { number = true, Color3 = true, UDim = true, UDim2 = true, Vector2 = true }

-- playing[instance] = { tweens = { [prop] = Tween }, destroying = RBXScriptConnection }
-- One tween per property, so cancelling one property never strands another one
-- halfway (a shared tween for {A, B} cancelled because of a new A used to leave B
-- frozen mid-way). Entries are removed as soon as their last tween ends, and the
-- whole entry is dropped when the instance is destroyed.
local playing = {}

local function systemReduced()
	local ok, reduced = pcall(function()
		return GuiService.ReducedMotionEnabled
	end)
	return ok and reduced == true
end

-- True when animations should play right now.
function Motion.IsEnabled()
	if not Motion.Enabled then
		return false
	end
	return not (Motion.RespectSystem and systemReduced())
end

local function release(instance, entry)
	if playing[instance] == entry and next(entry.tweens) == nil then
		playing[instance] = nil
		if entry.destroying then
			entry.destroying:Disconnect()
		end
	end
end

local function stop(instance, entry, prop)
	local tween = entry.tweens[prop]
	if tween then
		entry.tweens[prop] = nil
		-- Destroy disconnects Completed, so a cancelled tween never runs its cleanup late.
		tween:Cancel()
		tween:Destroy()
	end
end

-- Cancels running tweens on instance. props is a set/map of property names
-- (e.g. { Size = true } or the same table passed to Apply); nil cancels all.
-- The properties keep whatever value they had reached.
function Motion.Cancel(instance, props)
	local entry = playing[instance]
	if not entry then
		return
	end
	if props then
		for prop in props do
			stop(instance, entry, prop)
		end
	else
		for prop in entry.tweens do
			stop(instance, entry, prop)
		end
	end
	release(instance, entry)
end

-- True if prop (or, without prop, anything) on instance is tweening.
function Motion.IsPlaying(instance, prop)
	local entry = playing[instance]
	if not entry then
		return false
	end
	if prop then
		return entry.tweens[prop] ~= nil
	end
	return next(entry.tweens) ~= nil
end

-- A duration that collapses to 0 when motion is off.
function Motion.Time(duration)
	if not Motion.IsEnabled() then
		return 0
	end
	return duration or Theme.Motion.Duration
end

-- task.delay that waits for an animation to finish, or only until the next
-- resumption point when motion is off. Returns the thread (task.cancel-able).
function Motion.Delay(duration, callback, ...)
	return task.delay(Motion.Time(duration), callback, ...)
end

function Motion.Apply(instance, props, animate, duration, style)
	local entry = playing[instance]
	if entry then
		for prop in props do
			stop(instance, entry, prop)
		end
		release(instance, entry)
	end

	local enabled = animate and Motion.IsEnabled()
	local time = duration or Theme.Motion.Duration
	local info

	for prop, value in props do
		if not enabled or time <= 0 or not TWEENABLE[typeof(value)] then
			instance[prop] = value
		elseif instance[prop] ~= value then
			info = info or TweenInfo.new(time, style or Theme.Motion.Style, Enum.EasingDirection.Out)
			local tween = TweenService:Create(instance, info, { [prop] = value })

			entry = playing[instance]
			if not entry then
				entry = { tweens = {} }
				entry.destroying = instance.Destroying:Connect(function()
					Motion.Cancel(instance)
				end)
				playing[instance] = entry
			end
			entry.tweens[prop] = tween

			local owner = entry
			tween.Completed:Connect(function()
				if owner.tweens[prop] == tween then
					owner.tweens[prop] = nil
					release(instance, owner)
				end
				tween:Destroy()
			end)
			tween:Play()
		end
	end
end

return Motion
