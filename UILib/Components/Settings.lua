local import = ...
local Notifications = import("Components/Notifications")
local Motion = import("Motion")
local Parts = import("Util/Parts")

local UserInputService = game:GetService("UserInputService")

-- How long the Unload button stays armed after the first press.
local CONFIRM_WINDOW = 3

local Settings = {}

local function notify(title, text, kind)
	Notifications.Notify({ Title = title, Text = text, Type = kind, Duration = 3 })
end

function Settings.Build(window, options)
	local config = window.Config
	local syncing = false

	local section = window:AddSection({ Name = "Settings", Order = 100000, ShowLabel = false })
	local page = section:AddPage({
		Name = options.SettingsName or "Settings",
		Icon = "settings",
		Description = "Configs and interface",
	})

	local configs = page:AddGroup({ Name = "CONFIGS", Side = "Left" })
	configs.NoConfig = true
	local interface = page:AddGroup({ Name = "INTERFACE", Side = "Right" })
	interface.NoConfig = true

	local nameInput = configs:AddInput({ Name = "Name", Placeholder = "my config" })
	local list, autoload

	local function selected()
		return list:Get()
	end

	local function syncAutoload()
		local name = selected()
		local on = name ~= nil and name == config:GetAutoload()
		if autoload:Get() == on then
			return
		end
		syncing = true
		autoload:Set(on)
		syncing = false
	end

	local function refresh(select)
		local names = config:List()
		list:SetOptions(names)
		if select and table.find(names, select) then
			list:Set(select)
		end
		syncAutoload()
		return names
	end

	configs:AddButton({
		Name = "Save",
		Icon = "save",
		Callback = function()
			local name = nameInput:Get()
			if name == nil or name == "" then
				name = selected()
			end
			local ok, result = config:Save(name or "")
			if ok then
				refresh(result)
				notify("Config saved", result, "Success")
			else
				notify("Couldn't save", result, "Error")
			end
		end,
	})

	list = configs:AddDropdown({
		Name = "Configs",
		Options = config:List(),
		Callback = function()
			if autoload then
				syncAutoload()
			end
		end,
	})

	configs:AddButton({
		Name = "Load",
		Icon = "folder-open",
		Callback = function()
			local name = selected()
			local ok, result = config:Load(name or "")
			if ok then
				notify("Config loaded", name .. " (" .. result .. " settings)", "Success")
			else
				notify("Couldn't load", result, "Error")
			end
		end,
	})

	configs:AddButton({
		Name = "Delete",
		Icon = "trash-2",
		Callback = function()
			local name = selected()
			local ok, result = config:Delete(name or "")
			if ok then
				refresh()
				notify("Config deleted", name or "", "Warning")
			else
				notify("Couldn't delete", result, "Error")
			end
		end,
	})

	configs:AddButton({
		Name = "Refresh",
		Icon = "refresh-cw",
		Callback = function()
			local names = refresh(selected())
			notify("Configs", #names .. " found", "Info")
		end,
	})

	autoload = configs:AddToggle({
		Name = "Autoload selected",
		Callback = function(on)
			if syncing then
				return
			end
			local name = selected()
			if on then
				if not name then
					syncing = true
					autoload:Set(false)
					syncing = false
					notify("Autoload", "Pick a config first.", "Warning")
					return
				end
				config:SetAutoload(name)
				config:SetAutoloadOff(false)
				notify("Autoload", name .. " loads on start", "Info")
			elseif config:GetAutoload() == name then
				config:SetAutoload(nil)
				config:SetAutoloadOff(true)
				notify("Autoload", "Turned off", "Info")
			end
		end,
	})

	configs:AddToggle({
		Name = "Auto Save",
		Default = config.AutoSave,
		Callback = function(on)
			config:SetAutoSave(on)
			notify("Auto Save", if on then "On: controls with a SaveKey are remembered" else "Off", "Info")
		end,
	})

	-- Rescaling the window moves the slider track under the pointer, which made
	-- the drag jump around. While a press is held the new scale is kept and
	-- applied once on release (or after a short pause on touch).
	local pendingScale, releaseConnection
	local scaleToken = 0
	local function applyScale()
		if releaseConnection then
			releaseConnection:Disconnect()
			releaseConnection = nil
		end
		if pendingScale and not window.Destroyed then
			window:SetScale(pendingScale)
		end
		pendingScale = nil
	end
	interface:AddSlider({
		Name = "UI Scale",
		Min = 70,
		Max = 150,
		Step = 5,
		Suffix = "%",
		Default = math.floor(window.UIScale.Scale * 100 + 0.5),
		Callback = function(value)
			pendingScale = value / 100
			if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
				if not releaseConnection then
					releaseConnection = UserInputService.InputEnded:Connect(function(input)
						if input.UserInputType == Enum.UserInputType.MouseButton1 then
							applyScale()
						end
					end)
				end
			elseif Parts.Touch then
				scaleToken += 1
				local token = scaleToken
				task.delay(0.3, function()
					if token == scaleToken then
						applyScale()
					end
				end)
			else
				applyScale()
			end
		end,
	})

	interface:AddToggle({
		Name = "Animations",
		Default = Motion.Enabled,
		Callback = function(on)
			config:SetMotion(on)
		end,
	})

	local unload
	local armedAt
	unload = interface:AddButton({
		Name = "Unload UI",
		Icon = "power",
		Callback = function()
			if armedAt and os.clock() - armedAt < CONFIRM_WINDOW then
				window:Destroy()
				return
			end
			local stamp = os.clock()
			armedAt = stamp
			if unload.Label then
				unload.Label.Text = if Parts.Touch then "Tap again to unload" else "Click again to unload"
			end
			task.delay(CONFIRM_WINDOW, function()
				if armedAt == stamp and not window.Destroyed then
					armedAt = nil
					if unload.Label then
						unload.Label.Text = "Unload UI"
					end
				end
			end)
		end,
	})

	window:OnClose(function()
		if releaseConnection then
			releaseConnection:Disconnect()
			releaseConnection = nil
		end
	end)

	local name = config:GetAutoload()
	if name and table.find(config:List(), name) then
		list:Set(name)
		syncAutoload()
	end

	return {
		Page = page,
		Refresh = refresh,
		Autoload = function()
			local created = config:EnsureDefault()
			local autoName = config:GetAutoload()
			if not autoName then
				return
			end
			refresh(autoName)
			if created then
				notify("Autoload on", "Saved your settings as \"" .. autoName .. "\"", "Info")
				return
			end
			local ok, result = config:Load(autoName, true)
			if ok then
				notify("Config loaded", autoName .. " (autoload)", "Success")
			else
				notify("Autoload failed", result, "Error")
			end
		end,
	}
end

return Settings
