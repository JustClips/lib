-- Where the library's ScreenGuis live: PlayerGui. The window and toasts get a
-- DisplayOrder far above the game's own GUIs (those go up to 10000), so a
-- game's full-screen fade or scope overlay can't cover them.
--
-- Not gethui/CoreGui: some executors run code after a yield (key check, HTTP)
-- or from signal callbacks without the capability to touch CoreGui, and the
-- window then fails to build ("lacking capability Plugin").

local Players = game:GetService("Players")

local function parent()
	return Players.LocalPlayer:WaitForChild("PlayerGui")
end

-- Some games run a button animator over every GuiButton in PlayerGui: it drops
-- a UIScale into each (grow on hover, shrink on press) plus hover/click sounds.
-- On the library's rows that shifts switches sideways and makes rows jump.
-- Guard removes any UIScale the library didn't make and any Sound put inside a
-- button, now and whenever one is added later.
local function strip(instance)
	local holder = instance.Parent
	if not holder then
		return
	end
	if instance:IsA("UIScale") and not instance:GetAttribute("UILibOwn") then
		instance:Destroy()
	elseif instance:IsA("Sound") and holder:IsA("GuiButton") then
		instance:Destroy()
	end
end

local function guard(gui)
	for _, descendant in gui:GetDescendants() do
		pcall(strip, descendant)
	end
	return gui.DescendantAdded:Connect(function(descendant)
		-- Deferred: the animator may set the scale's parent and props in steps.
		task.defer(function()
			pcall(strip, descendant)
		end)
	end)
end

return setmetatable({ Guard = guard }, {
	__call = function()
		return parent()
	end,
})
