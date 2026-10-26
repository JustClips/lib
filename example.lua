local UILib = loadstring(game:HttpGet("https://raw.githubusercontent.com/megafartCc/UILibrary/main/loader.lua"))()

local Window = UILib:CreateWindow({
	Title = "Black Box",
	Footer = "v1.0",
	DefaultPage = "Home",
	KeySystem = true,
	Key = "blackbox",
	PremiumKeys = { "blackbox-premium" },
	PremiumLink = "https://unknownhub.win/premium",
	GetKeyLink = "https://github.com/megafartCc/UILibrary",
	OnClose = function()
		print("UI closed")
	end,
})

UILib:Notify({
	Title = "Key accepted",
	Text = if Window:IsPremium() then "Premium unlocked, enjoy everything" else "Free key. Use blackbox-premium to try Premium",
	Duration = 4,
	Type = if Window:IsPremium() then "Success" else "Info",
})

local Main = Window:AddSection({ Name = "Main", Order = 1 })
local Home = Main:AddPage({ Name = "Home", Icon = "home", Order = 1, Description = "Aimbot, visuals and world" })
local Play = Main:AddPage({ Name = "Play", Icon = "play", Order = 2, Description = "Movement and gameplay" })

local Items = Window:AddSection({ Name = "Items", Order = 2 })
Items:AddPage({ Name = "Shop", Icon = "shopping-bag" })
Items:AddPage({ Name = "Inventory", Icon = "package" })

local Other = Window:AddSection({ Name = "Other", Order = 3 })
Other:AddPage({ Name = "Credits", Icon = "info" })

local Aimbot = Home:AddGroup({ Name = "AIMBOT", Side = "Left" })
Aimbot:AddToggle({
	Name = "Enabled",
	SaveKey = "aimbot_enabled",
	Default = true,
	Callback = function(on)
		print("Aimbot", on)
	end,
})
Aimbot:AddToggle({ Name = "Team Check", SaveKey = "team_check" })
Aimbot:AddInput({
	Name = "Walk Speed",
	Numeric = true,
	Default = 16,
	Placeholder = "16",
	Callback = function(speed)
		print("Walk Speed", speed)
	end,
})
Aimbot:AddDropdown({
	Name = "Target Part",
	Options = { "Head", "Torso", "Closest" },
	Default = "Head",
	Callback = function(part)
		print("Target Part", part)
	end,
})
Aimbot:AddSlider({ Name = "FOV", SaveKey = "aimbot_fov", Min = 0, Max = 100, Default = 25, Suffix = "%" })
Aimbot:AddSlider({ Name = "Smoothness", Min = 0, Max = 1, Step = 0.05, Default = 0.5 })

local Visuals = Home:AddGroup({ Name = "VISUALS", Side = "Right" })
Visuals:AddSliderToggle({
	Name = "Field of View",
	Min = 70,
	Max = 120,
	Default = 90,
	Enabled = false,
	Callback = function(value, enabled)
		print("FOV", value, enabled)
	end,
})
Visuals:AddDropdownToggle({
	Name = "Skybox",
	Options = { "Default", "Night", "Space" },
	Default = "Night",
	Callback = function(choice, enabled)
		print("Skybox", choice, enabled)
	end,
})
Visuals:AddSlider({
	Name = "Brightness",
	Min = 0,
	Max = 200,
	Default = 100,
	Suffix = "%",
	Callback = function(value)
		print("Brightness", value)
	end,
})

local Misc = Home:AddGroup({ Name = "MISC", Side = "Left", Minimized = true })
Misc:AddDropdownButton({
	Name = "Teleport",
	Options = { "Spawn", "Shop", "Arena" },
	Default = "Spawn",
	Callback = function(place)
		UILib:Notify({ Title = "Teleport", Text = "Going to " .. place })
	end,
})
Misc:AddToggle({ Name = "Anti AFK", Default = true })
Misc:AddInput({
	Name = "Player",
	Placeholder = "Username",
	Callback = function(text)
		UILib:Notify({ Title = "Target set", Text = text, Type = "Success" })
	end,
})
Misc:AddToggle({ Name = "Auto Respawn" })
Misc:AddToggle({
	Name = "Auto Farm+",
	Premium = true,
	Callback = function(on)
		print("Auto Farm+", on)
	end,
})
Misc:AddButton({
	Name = "Rejoin",
	Callback = function()
		UILib:Notify({ Title = "Rejoin", Text = "Rejoining the server...", Duration = 3, Type = "Info" })
	end,
})
local World = Home:AddGroup({ Name = "WORLD", Side = "Right" })
World:AddLabel({ Text = "ESP settings apply to every player in the server.", Color = "Muted" })
World:AddColorPicker({
	Name = "ESP Color",
	SaveKey = "esp_color",
	Default = Color3.fromRGB(255, 70, 95),
	Callback = function(color)
		print("ESP Color", color:ToHex())
	end,
})
World:AddMultiDropdown({
	Name = "ESP Targets",
	Options = { "Players", "NPCs", "Items", "Chests" },
	Default = { "Players" },
	Callback = function(selected)
		print("ESP Targets", table.concat(selected, ", "))
	end,
})

local Movement = Play:AddGroup({ Name = "MOVEMENT", Side = "Left" })
Movement:AddSlider({ Name = "Walk Speed", Min = 16, Max = 100, Default = 16 })
Movement:AddToggle({ Name = "Infinite Jump" })
Movement:AddToggle({
	Name = "Fly",
	Premium = true,
	Callback = function(on)
		print("Fly", on)
	end,
})
Movement:AddSliderToggle({ Name = "Fly Speed", Min = 10, Max = 200, Default = 60, Premium = true })

local Farm = Play:AddGroup({ Name = "PREMIUM FARM", Side = "Right" })
Farm:AddToggle({
	Name = "Auto Collect",
	Premium = true,
	Callback = function(on)
		print("Auto Collect", on)
	end,
})
Farm:AddDropdown({
	Name = "Farm Area",
	Options = { "Spawn", "Desert", "Volcano" },
	Default = "Spawn",
	Premium = true,
})
Farm:AddSlider({ Name = "Farm Delay", Min = 0, Max = 5, Step = 0.1, Default = 1, Suffix = "s", Premium = true })
Farm:AddButton({
	Name = "Collect All Now",
	Premium = true,
	Callback = function()
		UILib:Notify({ Title = "Farm", Text = "Collected everything", Type = "Success" })
	end,
})

UILib:Notify({ Title = "Black Box", Text = "Loaded successfully", Duration = 4 })
