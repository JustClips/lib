-- Where the library's ScreenGuis live. Games draw their own full-screen GUIs in
-- PlayerGui (scope overlays, black fades, cutscenes), and anything in PlayerGui
-- can end up under them. The executor's hidden GUI folder (gethui) or CoreGui
-- draws above every PlayerGui, so the window and toasts stay visible and the
-- game's scripts can't see them. PlayerGui is only the last resort.

local Players = game:GetService("Players")

local cached

local function canUse(container)
	if typeof(container) ~= "Instance" then
		return false
	end
	-- Some executors expose CoreGui but refuse writes to it; try a throwaway child.
	local ok = pcall(function()
		local probe = Instance.new("Folder")
		probe.Name = "UILibProbe"
		probe.Parent = container
		probe:Destroy()
	end)
	return ok
end

return function()
	if cached then
		return cached
	end
	local found
	if type(gethui) == "function" then
		local ok, hui = pcall(gethui)
		if ok and canUse(hui) then
			found = hui
		end
	end
	if not found then
		local ok, core = pcall(function()
			return game:GetService("CoreGui")
		end)
		if ok and canUse(core) then
			found = core
		end
	end
	if not found then
		found = Players.LocalPlayer:WaitForChild("PlayerGui")
	end
	cached = found
	return found
end
