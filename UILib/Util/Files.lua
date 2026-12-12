local HttpService = game:GetService("HttpService")

-- Thin, crash-proof wrapper over executor file APIs (writefile, readfile, ...).
-- Every executor call is pcall'd: some executors don't expose a function, some
-- throw on missing paths, and some return non-strings. Failures return
-- nil/false plus an error message; nothing here ever raises.
local Files = {}

local function api(name)
	local ok, value = pcall(function()
		local env = getgenv and getgenv()
		local found = env and env[name]
		if found == nil then
			found = getfenv(0)[name]
		end
		return found
	end)
	return if ok and type(value) == "function" then value else nil
end

local function call(fn, ...)
	local result = table.pack(pcall(fn, ...))
	if not result[1] then
		return false, tostring(result[2])
	end
	return true, table.unpack(result, 2, result.n)
end

local function exists(path)
	local isfile = api("isfile")
	if not isfile then
		return nil -- unknown
	end
	local ok, value = call(isfile, path)
	return if ok then value == true else nil
end

local function ensureParent(path)
	local folder = string.match(path, "^(.*)/[^/]+$")
	if folder then
		Files.EnsureFolder(folder)
	end
end

function Files.Available()
	return api("writefile") ~= nil and api("readfile") ~= nil
end

function Files.EnsureFolder(path)
	local isfolder, makefolder = api("isfolder"), api("makefolder")
	if not makefolder or type(path) ~= "string" then
		return
	end
	local current = ""
	for part in string.gmatch(string.gsub(path, "\\", "/"), "[^/]+") do
		current = if current == "" then part else current .. "/" .. part
		local present = false
		if isfolder then
			local ok, value = call(isfolder, current)
			present = ok and value == true
		end
		if not present then
			call(makefolder, current)
		end
	end
end

-- Safe file name: trims, drops path separators and other symbols, and strips
-- leading dots so "..", "." or ".hidden" can't escape or hide.
function Files.Clean(name)
	local cleaned = string.gsub(tostring(name or ""), "^%s*(.-)%s*$", "%1")
	cleaned = string.gsub(cleaned, "[^%w%s_%-%.]", "")
	cleaned = string.gsub(cleaned, "^%.+", "")
	cleaned = string.gsub(cleaned, "^%s*(.-)%s*$", "%1")
	return cleaned
end

function Files.WriteJson(path, value)
	local writefile = api("writefile")
	if not writefile then
		return false, "This executor can't write files."
	end
	-- Encode first: a value that can't be encoded must not truncate the old file.
	local encoded, json = call(HttpService.JSONEncode, HttpService, value)
	if not encoded then
		return false, "Couldn't encode settings: " .. json
	end
	ensureParent(path)
	local ok, err = call(writefile, path, json)
	return ok, if ok then nil else err
end

-- Returns the decoded value, or nil plus a reason ("missing", or the read/JSON error).
function Files.ReadJson(path)
	local text, reason = Files.ReadText(path)
	if text == nil then
		return nil, reason
	end
	if string.match(text, "^%s*$") then
		return nil, "empty"
	end
	local ok, value = call(HttpService.JSONDecode, HttpService, text)
	if not ok then
		return nil, "Invalid JSON: " .. value
	end
	return value
end

function Files.WriteText(path, text)
	local writefile = api("writefile")
	if not writefile then
		return false, "This executor can't write files."
	end
	ensureParent(path)
	local ok, err = call(writefile, path, tostring(text or ""))
	return ok, if ok then nil else err
end

-- Returns the file's text, or nil plus a reason.
function Files.ReadText(path)
	local readfile = api("readfile")
	if not readfile then
		return nil, "This executor can't read files."
	end
	if exists(path) == false then
		return nil, "missing"
	end
	local ok, value = call(readfile, path)
	if not ok then
		return nil, value
	end
	if type(value) ~= "string" then
		return nil, "missing"
	end
	return value
end

function Files.Delete(path)
	local delfile = api("delfile")
	if not delfile then
		return false, "This executor can't delete files."
	end
	if exists(path) == false then
		return false, "missing"
	end
	local ok, err = call(delfile, path)
	return ok, if ok then nil else err
end

function Files.List(folder, extension)
	local listfiles = api("listfiles")
	if not listfiles then
		return {}
	end
	local isfolder = api("isfolder")
	if isfolder then
		local ok, present = call(isfolder, folder)
		if ok and present ~= true then
			return {}
		end
	end
	local ok, entries = call(listfiles, folder)
	if not ok or type(entries) ~= "table" then
		return {}
	end
	extension = extension or ""
	local names, seen = {}, {}
	for _, entry in entries do
		local file = string.match((string.gsub(tostring(entry), "\\", "/")), "([^/]+)$")
		if file and (extension == "" or (#file > #extension and string.sub(file, -#extension) == extension)) then
			local name = if extension == "" then file else string.sub(file, 1, -#extension - 1)
			if not seen[name] then
				seen[name] = true
				table.insert(names, name)
			end
		end
	end
	table.sort(names, function(a, b)
		return string.lower(a) < string.lower(b)
	end)
	return names
end

return Files
