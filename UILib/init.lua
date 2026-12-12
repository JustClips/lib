local import = ...
local Window = import("Components/Window")
local Notifications = import("Components/Notifications")

local UILib = {
	Theme = import("Theme"),
	Icons = import("Icons"),
	Motion = import("Motion"),
	Window = Window,
	Premium = false,
}

local windows = {}

function UILib.new(options)
	local window = Window.new(options, UILib)
	if not window.Destroyed then
		table.insert(windows, window)
		-- Drop closed windows so the list doesn't keep destroyed GUIs alive.
		window:OnClose(function()
			local index = table.find(windows, window)
			if index then
				table.remove(windows, index)
			end
		end)
	end
	return window
end

function UILib:CreateWindow(options)
	return UILib.new(options)
end

function UILib:Notify(options, text, duration)
	return Notifications.Notify(options, text, duration)
end

function UILib.IsPremium()
	return UILib.Premium == true
end

function UILib:Destroy()
	-- Iterate a copy: each Destroy fires OnClose, which edits `windows`.
	for _, window in table.clone(windows) do
		window:Destroy()
	end
	table.clear(windows)
	Notifications.Clear()
end

return UILib
