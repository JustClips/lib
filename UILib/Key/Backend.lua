local import = ...
local Theme = import("Theme")

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local Backend = {}

-- Monolith site. Change BASE_URL here (or pass ApiUrl to CreateWindow) when the
-- site moves to its own domain; every link below follows it.
Backend.BASE_URL = "https://getmonolith.cc"
-- What Get Key copies: the Monolith Discord server. Forced everywhere: it wins
-- over a script's GetKeyLink / KeyLink option and over a creator's key link.
Backend.DISCORD_INVITE = "https://discord.gg/aeyVZ7Ppww"

-- The content creator whose loader started this script, if any: their
-- loader (the main loader plus their code) leaves the code here.
function Backend.Creator()
	local ok, code = pcall(function()
		return getgenv and getgenv().MONOLITH_CREATOR
	end)
	if ok and type(code) == "string" and #code <= 32 and string.match(code, "^[%w_%-]+$") then
		return code
	end
	return nil
end

function Backend.Urls(base)
	base = string.gsub(Backend.Trim(base or Backend.BASE_URL), "/+$", "")
	local creator = Backend.Creator()
	return {
		Verify = base .. "/api/v1/verify", -- POST {key, robloxId, robloxName, placeId, gameId, executor, hwid}
		-- Get Key always copies the Discord invite (Dj, Dec 16: forced everywhere).
		KeyLink = Backend.DISCORD_INVITE,
		-- The creator's own key page, kept for scripts that want it.
		CreatorKeyLink = if creator then base .. "/key?c=" .. creator else nil,
		PremiumLink = base .. "/profile/purchase", -- buy Premium
	}
end
-- Executor request functions can hang on a dead connection; give up after this.
Backend.REQUEST_TIMEOUT = 15

local function trim(value)
	return (string.gsub(tostring(value or ""), "^%s*(.-)%s*$", "%1"))
end
Backend.Trim = trim

do
	local urls = Backend.Urls()
	Backend.DEFAULT_VERIFY_URL = urls.Verify
	Backend.DEFAULT_KEY_LINK = urls.KeyLink
	Backend.DEFAULT_PREMIUM_LINK = urls.PremiumLink
end

local function env(name)
	local ok, value = pcall(function()
		return (getgenv and getgenv()[name]) or getfenv(0)[name]
	end)
	return if ok then value else nil
end

function Backend.RequestFunction()
	for _, candidate in {
		env("request"),
		env("http_request"),
		(env("http") or {}).request,
		(env("syn") or {}).request,
		(env("fluxus") or {}).request,
	} do
		if type(candidate) == "function" then
			return candidate
		end
	end
	return nil
end

function Backend.Hwid()
	local sources = {
		function()
			return env("get_hwid") and env("get_hwid")()
		end,
		function()
			return env("gethwid") and env("gethwid")()
		end,
		function()
			return game:GetService("RbxAnalyticsService"):GetClientId()
		end,
	}
	for _, source in sources do
		local ok, value = pcall(source)
		if ok and value and tostring(value) ~= "" then
			return tostring(value)
		end
	end
	return ""
end

function Backend.KeySecondsRemaining(payload)
	if type(payload) ~= "table" then
		return nil
	end
	return tonumber(payload.keySecondsRemaining or payload.key_seconds_remaining or payload.secondsRemaining or payload.seconds_remaining)
end

local function statusCode(response)
	if type(response) ~= "table" then
		return 0
	end
	return tonumber(response.StatusCode or response.Status or response.status_code or response.status) or 0
end

local function body(response)
	if type(response) == "string" then
		return response
	end
	if type(response) ~= "table" then
		return ""
	end
	return tostring(response.Body or response.body or response.ResponseBody or "")
end

-- Runs request(options) on its own thread and parks the caller until it returns
-- or the timeout passes, so a hung request can never freeze the key card.
local function requestWithTimeout(request, options, timeout)
	local caller = coroutine.running()
	local result, parked
	task.spawn(function()
		local ok, response = pcall(request, options)
		if result then
			return
		end
		result = { ok, response }
		if parked then
			task.spawn(caller)
		end
	end)
	if not result then
		local timer = task.delay(timeout, function()
			if not result then
				result = { false, "TIMEOUT" }
				task.spawn(caller)
			end
		end)
		parked = true
		while not result do
			coroutine.yield()
		end
		pcall(task.cancel, timer)
	end
	return result[1], result[2]
end

local function failure(code, message)
	return false, { code = code, message = message }
end

local function executorName()
	local identify = env("identifyexecutor") or env("getexecutorname")
	if type(identify) == "function" then
		local ok, name = pcall(identify)
		if ok and name then
			return trim(name)
		end
	end
	return ""
end

-- Checks a key with the Monolith API (POST /api/v1/verify). The API always answers
-- HTTP 200 with {valid, code, message, tier, expiresIn, keyless, ...}; code is
-- ok, missing_key, invalid_key, expired or banned. An empty key is sent too when
-- allowEmpty is set, so "no key needed" mode can let players straight in.
function Backend.CheckRemote(verifyUrl, key, allowEmpty)
	key = trim(key)
	if key == "" and not allowEmpty then
		return failure("KEY_EMPTY", "Enter a key first.")
	end
	if trim(verifyUrl) == "" then
		return failure("MONOLITH_REQUEST_UNAVAILABLE", "No key verify URL configured.")
	end

	local player = Players.LocalPlayer
	local fields = {
		key = key,
		robloxId = if player then player.UserId else 0,
		robloxName = if player then player.Name else "",
		placeId = game.PlaceId or 0,
		gameId = game.GameId or 0,
		executor = executorName(),
		hwid = Backend.Hwid(),
	}

	local request = Backend.RequestFunction()
	local okRequest, response
	if request then
		local okEncode, encoded = pcall(HttpService.JSONEncode, HttpService, fields)
		if not okEncode then
			return failure("MONOLITH_REQUEST_FAILED", "Could not encode the key request.")
		end
		okRequest, response = requestWithTimeout(request, {
			Url = verifyUrl,
			Method = "POST",
			Headers = { ["Content-Type"] = "application/json", ["Accept"] = "application/json" },
			Body = encoded,
		}, Backend.REQUEST_TIMEOUT)
	else
		-- No request(): /verify answers GET too, with the same fields as a query.
		local query = {}
		for name, value in fields do
			table.insert(query, name .. "=" .. HttpService:UrlEncode(tostring(value)))
		end
		local url = verifyUrl .. (if string.find(verifyUrl, "?", 1, true) then "&" else "?") .. table.concat(query, "&")
		okRequest, response = requestWithTimeout(function()
			return game:HttpGet(url)
		end, nil, Backend.REQUEST_TIMEOUT)
	end
	if not okRequest then
		if response == "TIMEOUT" then
			return failure("MONOLITH_REQUEST_FAILED", "Key server timed out. Try again.")
		end
		-- Executors put long stack-ish text in errors; keep the status line readable.
		local reason = trim(string.gsub(tostring(response or ""), "^.-:%d+: ", ""))
		return failure("MONOLITH_REQUEST_FAILED", if reason ~= "" then "Request failed: " .. reason else "Could not reach the key server.")
	end
	if response == nil then
		return failure("MONOLITH_REQUEST_FAILED", "Could not reach the key server.")
	end

	local code = statusCode(response)
	local raw = body(response)
	local okDecode, payload = false, nil
	if raw ~= "" then
		okDecode, payload = pcall(HttpService.JSONDecode, HttpService, raw)
	end
	if code == 429 then
		return failure("MONOLITH_RATE_LIMITED", "Too many attempts. Wait a moment and retry.")
	end
	if not okDecode or type(payload) ~= "table" then
		return failure(
			"MONOLITH_BAD_RESPONSE",
			if code > 0 then "Key server returned HTTP " .. code .. "." else "Could not reach the key server."
		)
	end
	-- Errors come as {"error": {"code", "message"}} (bad request, server error).
	if type(payload.error) == "table" then
		return failure(
			if code >= 500 then "MONOLITH_BAD_RESPONSE" else tostring(payload.error.code or "MONOLITH_BAD_RESPONSE"),
			tostring(payload.error.message or ("Key server returned HTTP " .. code .. "."))
		)
	end

	-- Fields the rest of the lib reads.
	payload.keyType = payload.tier
	payload.premium = payload.tier == "premium"
	if type(payload.expiresIn) == "number" then
		payload.keySecondsRemaining = payload.expiresIn
	end
	-- Bans: add the reason given on the admin Users page, unless the message has it already.
	if payload.code == "banned" and type(payload.reason) == "string" and payload.reason ~= ""
		and type(payload.message) == "string" and not string.find(payload.message, payload.reason, 1, true)
	then
		payload.message = payload.message .. " (" .. payload.reason .. ")"
	end
	if payload.valid == true then
		return true, payload
	end
	if type(payload.code) ~= "string" or payload.code == "" then
		payload.code = "invalid_key"
	end
	if type(payload.message) ~= "string" or payload.message == "" then
		payload.message = payload.code
	end
	return false, payload
end

-- Status tones for the key card: monochrome, red only for real errors.
local WARN = Theme.Colors.GroupTitle
local BAD = Theme.Colors.Error

function Backend.Describe(status)
	local code = string.lower(trim(type(status) == "table" and status.code or ""))
	local message = type(status) == "table" and status.message or nil
	local hasMessage = type(message) == "string" and message ~= ""
	if code == "key_empty" or code == "missing_key" then
		return "Enter a key first.", BAD
	elseif code == "monolith_rate_limited" or code == "rate_limited" then
		return "Too many attempts. Wait a moment and retry.", WARN
	elseif string.sub(code, 1, 9) == "monolith_" then
		return tostring(message or "Key verification failed."), WARN
	elseif code == "expired" then
		-- The API's own wording says which kind of key ran out and what to do.
		return if hasMessage then message else "Key expired. Get a new one and retry.", WARN
	elseif code == "banned" then
		return if hasMessage then message else "This key is banned.", BAD
	elseif code == "invalid_key" or code == "key_invalid" then
		return if hasMessage then message else "Invalid key.", BAD
	elseif hasMessage then
		return message, BAD
	end
	return "Invalid key.", BAD
end

local function fileApi(name)
	local value = env(name)
	return if type(value) == "function" then value else nil
end

local function path(folder, tag)
	return folder .. "/" .. string.gsub(tag, "[^%w_%-]", "_") .. ".json"
end

function Backend.Read(folder, tag)
	local isfile, readfile = fileApi("isfile"), fileApi("readfile")
	if not readfile then
		return nil
	end
	local file = path(folder, tag)
	local ok, data = pcall(function()
		if isfile and not isfile(file) then
			return nil
		end
		return HttpService:JSONDecode(readfile(file))
	end)
	return if ok then data else nil
end

function Backend.Write(folder, tag, value)
	local writefile = fileApi("writefile")
	if not writefile then
		return false
	end
	local isfolder, makefolder = fileApi("isfolder"), fileApi("makefolder")
	return (pcall(function()
		if makefolder and not (isfolder and isfolder(folder)) then
			makefolder(folder)
		end
		writefile(path(folder, tag), HttpService:JSONEncode(value))
	end))
end

function Backend.IsPremium(meta)
	if type(meta) ~= "table" then
		return false
	end
	if meta.premium == true or meta.isPremium == true then
		return true
	end
	local kind = string.lower(trim(meta.keyType or meta.key_type or meta.tier or ""))
	return kind == "premium"
end

-- Shares the key with your script: getgenv().MonolithKey and getgenv().Monolith
-- ({ key, premium, tier, expiresIn, getKey() }), also on _G and shared, and as
-- UILib.Key / UILib.GetKey(). UnknownHubKey is still set as an alias so older
-- scripts keep working.
function Backend.Publish(library, key, meta)
	local premium = Backend.IsPremium(meta)
	local info = if type(meta) == "table" then meta else {}

	local function update(store)
		if type(store) ~= "table" then
			return
		end
		store.MonolithKey = key
		store.UnknownHubKey = key
		local hub = if type(store.Monolith) == "table" then store.Monolith else {}
		store.Monolith = hub
		hub.key, hub.Key = key, key
		hub.premium, hub.Premium = premium, premium
		hub.tier = info.tier
		hub.expiresIn = info.expiresIn
		hub.keyless = info.keyless == true
		hub.getKey = function()
			return key
		end
		hub.GetKey = hub.getKey
	end

	local getgenv = env("getgenv")
	if type(getgenv) == "function" then
		local ok, genv = pcall(getgenv)
		if ok then
			pcall(update, genv)
		end
	end
	pcall(update, _G)
	if type(shared) == "table" then
		pcall(update, shared)
	end

	if library then
		library.Key, library.key = key, key
		library.Premium = premium
		library.GetKey = function()
			return key
		end
		library.getKey = library.GetKey
	end
end

function Backend.CopyToClipboard(text)
	text = trim(text)
	if text == "" then
		return false
	end
	for _, name in { "setclipboard", "toclipboard", "set_clipboard", "writeclipboard" } do
		local fn = fileApi(name)
		if fn and pcall(fn, text) then
			return true
		end
	end
	local syn = env("syn")
	if type(syn) == "table" and type(syn.write_clipboard) == "function" and pcall(syn.write_clipboard, text) then
		return true
	end
	return false
end

function Backend.FormatDuration(seconds)
	seconds = math.max(0, math.floor(tonumber(seconds) or 0))
	local days = math.floor(seconds / 86400)
	local hours = math.floor(seconds % 86400 / 3600)
	local minutes = math.floor(seconds % 3600 / 60)
	local secs = seconds % 60
	if days > 0 then
		return string.format("%dd %02dh %02dm", days, hours, minutes)
	elseif hours > 0 then
		return string.format("%02dh %02dm %02ds", hours, minutes, secs)
	end
	return string.format("%02dm %02ds", minutes, secs)
end

return Backend
