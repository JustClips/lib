-- Where the library's ScreenGuis live: PlayerGui. The window and toasts get a
-- DisplayOrder far above the game's own GUIs (those go up to 10000), so a
-- game's full-screen fade or scope overlay can't cover them.
--
-- Not gethui/CoreGui: some executors run code after a yield (key check, HTTP)
-- or from signal callbacks without the capability to touch CoreGui, and the
-- window then fails to build ("lacking capability Plugin").

local Players = game:GetService("Players")

return function()
	return Players.LocalPlayer:WaitForChild("PlayerGui")
end
