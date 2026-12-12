local import = ...

local Sheet = {}
do
	local ok, data = pcall(import, "Vendor/Lucide/IconData")
	if ok and type(data) == "table" and type(data["48px"]) == "table" then
		Sheet = data["48px"]
	else
		warn("UILib: Lucide icon data failed to load; named icons are unavailable")
	end
end

local Icons = {}
local custom = {}
local warned = {}

-- Names that moved between Lucide versions.
local ALIASES = {
	house = "home",
	["circle-question-mark"] = "circle-help",
	["triangle-alert"] = "alert-triangle",
	["octagon-alert"] = "alert-octagon",
	["circle-alert"] = "alert-circle",
}

local function normalize(name)
	name = string.gsub(name, "^%s*(.-)%s*$", "%1")
	name = string.gsub(name, "(%l)(%u)", "%1-%2") -- ChevronUp -> Chevron-Up
	name = string.lower(name)
	name = string.gsub(name, "[%s_]+", "-")
	name = string.gsub(name, "^lucide[-:]", "")
	return name
end

local function lookup(name)
	local entry = Sheet[name]
	if entry then
		return entry
	end
	local alias = ALIASES[name]
	if alias and Sheet[alias] then
		return Sheet[alias]
	end
	-- "circle-x" <-> "x-circle", "square-check" <-> "check-square"
	local shape, rest = string.match(name, "^(%a+)%-(.+)$")
	if shape == "circle" or shape == "square" then
		entry = Sheet[rest .. "-" .. shape]
		if entry then
			return entry
		end
	end
	rest, shape = string.match(name, "^(.+)%-(%a+)$")
	if shape == "circle" or shape == "square" then
		return Sheet[shape .. "-" .. rest]
	end
	return nil
end

local function asset(image)
	return { Image = image, ImageRectSize = Vector2.zero, ImageRectOffset = Vector2.zero }
end

function Icons.Register(name, image)
	if type(name) ~= "string" or name == "" then
		return
	end
	custom[normalize(name)] = image
end

function Icons.Get(icon)
	if icon == nil or icon == "" then
		return nil
	end
	if type(icon) == "table" then
		if type(icon.Image) ~= "string" then
			return nil
		end
		return {
			Image = icon.Image,
			ImageRectSize = icon.ImageRectSize or Vector2.zero,
			ImageRectOffset = icon.ImageRectOffset or Vector2.zero,
		}
	end
	if type(icon) == "string" then
		local registered = custom[normalize(icon)]
		if registered ~= nil then
			icon = registered
		end
	end
	if type(icon) == "number" then
		return asset("rbxassetid://" .. math.floor(icon))
	end
	if type(icon) ~= "string" then
		return nil
	end
	if string.find(icon, "://", 1, true) then
		return asset(icon)
	end
	if string.match(icon, "^%d+$") then
		return asset("rbxassetid://" .. icon)
	end

	local name = normalize(icon)
	local entry = lookup(name)
	if not entry then
		if not warned[name] then
			warned[name] = true
			warn('UILib: no Lucide icon named "' .. icon .. '"')
		end
		return nil
	end
	return {
		Image = "rbxassetid://" .. entry[1],
		ImageRectSize = Vector2.new(entry[2][1], entry[2][2]),
		ImageRectOffset = Vector2.new(entry[3][1], entry[3][2]),
	}
end

function Icons.Apply(imageLabel, icon)
	local found = Icons.Get(icon)
	if found and imageLabel then
		imageLabel.Image = found.Image
		imageLabel.ImageRectSize = found.ImageRectSize
		imageLabel.ImageRectOffset = found.ImageRectOffset
	end
	return found ~= nil
end

return Icons
