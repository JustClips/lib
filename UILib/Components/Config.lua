local import = ...
local Files = import("Util/Files")
local Object = import("Util/Object")
local Motion = import("Motion")

local Config = {}

local AUTOLOAD = "autoload.txt"
local AUTOSAVE = "autosave.json"
local PREFS = "settings.json"
local DEFAULT = "default"
local GROUPS = "__groups"
-- Autosave waits this long after the last change, so a slider drag or a config
-- load writes once instead of once per step.
local AUTOSAVE_DELAY = 1

function Config.new(window, options)
	local folder = options.ConfigFolder or ("UILib/configs/" .. Files.Clean(options.Title or "UILib"))
	local self = Object({ Window = window, Folder = folder, AutoSave = true, _token = 0 }, Config)
	local prefs = Files.ReadJson(folder .. "/" .. PREFS)
	self.Prefs = if type(prefs) == "table" then prefs else {}
	if self.Prefs.AutoSave == false then
		self.AutoSave = false
	end
	if self.Prefs.Motion == false then
		Motion.Enabled = false
	end
	local stored = Files.ReadJson(folder .. "/" .. AUTOSAVE)
	self.Stored = if type(stored) == "table" then stored else {}
	return self
end

function Config:_path(name)
	return self.Folder .. "/" .. name .. ".json"
end

function Config:Elements()
	local list = {}
	for _, page in self.Window.Pages do
		for _, group in page.Groups do
			for _, element in group.Elements do
				if not element.NoConfig and not element.Locked and element.Flag and type(element.Get) == "function" then
					table.insert(list, element)
				end
			end
		end
	end
	return list
end

local function encode(value)
	if typeof(value) == "Color3" then
		return { Color = value:ToHex() }
	end
	return value
end

local function decode(value)
	if type(value) == "table" and type(value.Color) == "string" then
		local ok, color = pcall(Color3.fromHex, value.Color)
		return if ok then color else nil
	end
	return value
end

local function entryFor(element)
	local entry = { Value = encode(element:Get()) }
	if element.Enabled ~= nil then
		entry.Enabled = element.Enabled
	end
	return entry
end

local function applyEntry(element, entry)
	if type(entry) ~= "table" then
		return false
	end
	local value = decode(entry.Value)
	if value ~= nil and type(element.Set) == "function" then
		pcall(element.Set, element, value)
	end
	if entry.Enabled ~= nil and type(element.SetEnabled) == "function" and entry.Enabled ~= element.Enabled then
		pcall(element.SetEnabled, element, entry.Enabled)
	end
	return true
end

function Config:GroupSnapshot()
	local states = {}
	for _, page in self.Window.Pages do
		for _, group in page.Groups do
			if group.Key then
				states[group.Key] = group.Collapsed == true
			end
		end
	end
	return states
end

function Config:ApplyGroups(states, animate)
	if type(states) ~= "table" then
		return
	end
	for _, page in self.Window.Pages do
		for _, group in page.Groups do
			local collapsed = group.Key and states[group.Key]
			if type(collapsed) == "boolean" then
				group:SetCollapsed(collapsed, animate, true)
			end
		end
	end
end

function Config:RestoreGroup(group)
	local states = self.Stored[GROUPS]
	if not self.AutoSave or type(states) ~= "table" then
		return
	end
	local collapsed = states[group.Key]
	if type(collapsed) == "boolean" then
		group:SetCollapsed(collapsed, false, true)
	end
end

function Config:_file()
	return { Version = 1, Values = self:Snapshot(), Groups = self:GroupSnapshot() }
end

function Config:Snapshot()
	local values = {}
	for _, element in self:Elements() do
		values[element.Flag] = entryFor(element)
	end
	return values
end

function Config:Apply(values)
	if type(values) ~= "table" then
		return 0
	end
	local applied = 0
	for _, element in self:Elements() do
		if applyEntry(element, values[element.Flag]) then
			applied += 1
		end
	end
	return applied
end

function Config:Restore(element)
	if self.AutoSave and element.SaveKey and not element.NoConfig and not element.Locked then
		applyEntry(element, self.Stored[element.SaveKey])
	end
end

-- One pending timer at most: every call just pushes the deadline back.
function Config:QueueAutosave()
	if not self.AutoSave or self.Window.Destroyed then
		return
	end
	self._due = os.clock() + AUTOSAVE_DELAY
	if self._pending then
		return
	end
	self._pending = true
	local function check()
		local left = self._due - os.clock()
		if left > 0.05 and not self.Window.Destroyed then
			task.delay(left, check)
			return
		end
		self._pending = false
		if not self.Window.Destroyed then
			self:Flush()
		end
	end
	task.delay(AUTOSAVE_DELAY, check)
end

function Config:Flush()
	if not self.AutoSave or not Files.Available() then
		return false
	end
	for _, element in self:Elements() do
		if element.SaveKey then
			self.Stored[element.SaveKey] = entryFor(element)
		end
	end
	local groups = self.Stored[GROUPS]
	if type(groups) ~= "table" then
		groups = {}
		self.Stored[GROUPS] = groups
	end
	for key, collapsed in self:GroupSnapshot() do
		groups[key] = collapsed
	end
	Files.WriteJson(self.Folder .. "/" .. AUTOSAVE, self.Stored)
	if self:GetAutoload() == DEFAULT then
		Files.WriteJson(self:_path(DEFAULT), self:_file())
	end
	return true
end

function Config:_savePrefs()
	self.Prefs.AutoSave = self.AutoSave
	Files.WriteJson(self.Folder .. "/" .. PREFS, self.Prefs)
end

function Config:SetAutoSave(on)
	self.AutoSave = on == true
	self:_savePrefs()
	if self.AutoSave then
		self:Flush()
	end
end

function Config:SetAutoloadOff(off)
	self.Prefs.AutoloadOff = off == true
	self:_savePrefs()
end

function Config:SetMotion(on)
	Motion.Enabled = on ~= false
	self.Prefs.Motion = Motion.Enabled
	self:_savePrefs()
end

function Config:EnsureDefault()
	if not Files.Available() or self.Prefs.AutoloadOff == true or self:GetAutoload() then
		return false
	end
	if not table.find(self:List(), DEFAULT) then
		self:Save(DEFAULT)
	end
	self:SetAutoload(DEFAULT)
	return true
end

function Config:Save(name)
	name = Files.Clean(name)
	if name == "" then
		return false, "Type a config name first."
	end
	if not Files.Available() then
		return false, "This executor can't save files."
	end
	local ok, err = Files.WriteJson(self:_path(name), self:_file())
	if not ok then
		return false, err
	end
	return true, name
end

function Config:Load(name, instant)
	name = Files.Clean(name)
	if name == "" then
		return false, "Pick a config first."
	end
	local data = Files.ReadJson(self:_path(name))
	if type(data) ~= "table" then
		return false, "Couldn't read config \"" .. name .. "\"."
	end
	local applied = self:Apply(data.Values)
	self:ApplyGroups(data.Groups, not instant)
	return true, applied
end

function Config:Delete(name)
	name = Files.Clean(name)
	if name == "" then
		return false, "Pick a config first."
	end
	if not Files.Delete(self:_path(name)) then
		return false, "Couldn't delete \"" .. name .. "\"."
	end
	if self:GetAutoload() == name then
		self:SetAutoload(nil)
	end
	return true
end

function Config:List()
	local names = {}
	for _, name in Files.List(self.Folder, ".json") do
		if name .. ".json" ~= AUTOSAVE and name .. ".json" ~= PREFS then
			table.insert(names, name)
		end
	end
	table.sort(names, function(x, y)
		return string.lower(x) < string.lower(y)
	end)
	return names
end

-- Read once and cached: this is asked on every autosave and every selection
-- change in the Settings page, and readfile is slow on most executors.
function Config:GetAutoload()
	if self._autoload == nil then
		self._autoload = Files.Clean(Files.ReadText(self.Folder .. "/" .. AUTOLOAD))
	end
	return if self._autoload ~= "" then self._autoload else nil
end

function Config:SetAutoload(name)
	name = Files.Clean(name)
	local ok = Files.WriteText(self.Folder .. "/" .. AUTOLOAD, name)
	if ok then
		self._autoload = name
	end
	return ok
end

return Config
