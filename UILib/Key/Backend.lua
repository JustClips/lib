local import = ...
local Theme = import("Theme")

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local Backend = {}

Backend.DEFAULT_VERIFY_URL = "https://unknownhub.win/api/lua/key/verify"
Backend.DEFAULT_KEY_LINK = "https://unknownhub.win/#get-key"
Backend.DEFAULT_PREMIUM_LINK = "https://unknownhub.win/premium"
-- Executor request functions can hang on a dead connection; give up after this.
Backend.REQUEST_TIMEOUT = 15

local function trim(value)
	return (string.gsub(tostring(value or ""), "^%s*(.-)%s*$", "%1"))
end
Backend.Trim = trim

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

local function ticketFrom(payload)
	if type(payload) ~= "table" then
		return "", "", nil
	end
	local ticket = trim(payload.ticket or payload.unlockTicket or payload.keyTicket)
	local expiresAt = trim(payload.ticketExpiresAt or payload.ticket_expires_at or payload.unlockTicketExpiresAt)
	local seconds = tonumber(payload.ticketSecondsRemaining or payload.ticket_seconds_remaining or payload.ticketTtlSeconds or payload.ticket_ttl_seconds)
	return ticket, expiresAt, seconds
end
Backend.TicketFrom = ticketFrom

function Backend.KeySecondsRemaining(payload)
	if type(payload) ~= "table" then
		return nil
	end
	return tonumber(payload.keySecondsRemaining or payload.key_seconds_remaining or payload.secondsRemaining or payload.seconds_remaining)
end

local function ticketLooksSigned(ticket)
	return type(ticket) == "string" and #ticket >= 80 and string.match(ticket, "^[%w_%-]+%.[%w_%-]+$") ~= nil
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

function Backend.CheckRemote(verifyUrl, scriptId, projectId, key)
	scriptId, projectId, key = trim(scriptId), trim(projectId), trim(key)
	if scriptId == "" and projectId == "" then
		return failure("UNKNOWNHUB_TARGET_ID_MISSING", "ScriptId or ProjectId is missing.")
	end
	if key == "" then
		return failure("KEY_EMPTY", "Enter a key first.")
	end
	if trim(verifyUrl) == "" then
		return failure("UNKNOWNHUB_REQUEST_UNAVAILABLE", "No key verify URL configured.")
	end

	local request = Backend.RequestFunction()
	if not request then
		return failure("UNKNOWNHUB_REQUEST_UNAVAILABLE", "Executor HTTP request is unavailable.")
	end

	local player = Players.LocalPlayer
	local okEncode, encoded = pcall(HttpService.JSONEncode, HttpService, {
		key = key,
		script_id = scriptId,
		project_id = projectId,
		roblox_user_id = if player then tostring(player.UserId) else "",
		place_id = tostring(game.PlaceId or ""),
		job_id = tostring(game.JobId or ""),
		hwid = Backend.Hwid(),
	})
	if not okEncode then
		return failure("UNKNOWNHUB_REQUEST_FAILED", "Could not encode the key request.")
	end

	local okRequest, response = requestWithTimeout(request, {
		Url = verifyUrl,
		Method = "POST",
		Headers = { ["Content-Type"] = "application/json", ["Accept"] = "application/json" },
		Body = encoded,
	}, Backend.REQUEST_TIMEOUT)
	if not okRequest then
		if response == "TIMEOUT" then
			return failure("UNKNOWNHUB_REQUEST_FAILED", "Key server timed out. Try again.")
		end
		-- Executors put long stack-ish text in errors; keep the status line readable.
		local reason = trim(string.gsub(tostring(response or ""), "^.-:%d+: ", ""))
		return failure("UNKNOWNHUB_REQUEST_FAILED", if reason ~= "" then "Request failed: " .. reason else "Could not reach the key server.")
	end
	if response == nil then
		return failure("UNKNOWNHUB_REQUEST_FAILED", "Could not reach the key server.")
	end

	local code = statusCode(response)
	local raw = body(response)
	local okDecode, payload = false, nil
	if raw ~= "" then
		okDecode, payload = pcall(HttpService.JSONDecode, HttpService, raw)
	end
	if not okDecode or type(payload) ~= "table" then
		if code == 429 then
			return failure("UNKNOWNHUB_RATE_LIMITED", "Too many attempts. Wait a moment and retry.")
		end
		return failure(
			"UNKNOWNHUB_BAD_RESPONSE",
			if code > 0 then "Key server returned HTTP " .. code .. "." else "Could not reach the key server."
		)
	end

	if payload.valid == true then
		local ticket, expiresAt, seconds = ticketFrom(payload)
		if not ticketLooksSigned(ticket) then
			return failure("KEY_TICKET_MISSING", "Key server did not return a signed unlock ticket.")
		end
		if seconds ~= nil and seconds <= 0 then
			return failure("KEY_TICKET_EXPIRED", "Key unlock ticket expired. Try again.")
		end
		payload.ticket, payload.unlockTicket = ticket, ticket
		payload.ticketExpiresAt, payload.ticketSecondsRemaining = expiresAt, seconds
		return true, payload
	end

	local hasCode = type(payload.code) == "string" and payload.code ~= ""
	local errorText = if type(payload.error) == "string" and payload.error ~= "" then payload.error else nil
	if not hasCode then
		-- A JSON error body from a 429/5xx is a server problem, not a wrong key.
		if code == 429 then
			payload.code = "UNKNOWNHUB_RATE_LIMITED"
		elseif code >= 500 then
			payload.code = "UNKNOWNHUB_BAD_RESPONSE"
			payload.message = payload.message or ("Key server returned HTTP " .. code .. ".")
		else
			payload.code = errorText or "KEY_INVALID"
		end
	end
	if type(payload.message) ~= "string" or payload.message == "" then
		payload.message = errorText or payload.code
	end
	return false, payload
end

-- Status tones for the key card: monochrome, red only for real errors.
local WARN = Theme.Colors.GroupTitle
local BAD = Theme.Colors.Error

function Backend.Describe(status)
	local code = string.lower(trim(type(status) == "table" and status.code or ""))
	local message = type(status) == "table" and status.message or nil
	if code == "key_empty" then
		return "Enter a key first.", BAD
	elseif code == "unknownhub_target_id_missing" or code == "unknownhub_script_id_missing" or code == "missing_script_id" then
		return "ScriptId or ProjectId is missing.", BAD
	elseif code == "unknownhub_request_unavailable" or code == "unknownhub_request_failed" or code == "unknownhub_bad_response" then
		return tostring(message or "Key verification failed."), WARN
	elseif code == "unknownhub_rate_limited" or code == "rate_limited" or code == "too_many_requests" then
		return "Too many attempts. Wait a moment and retry.", WARN
	elseif code == "script_disabled" then
		return "The owner has temporarily disabled the script.", WARN
	elseif code == "script_unknown" then
		return "Script is not registered.", WARN
	elseif code == "key_expired" or code == "expired" then
		return "Key expired. Get a new one and retry.", WARN
	elseif code == "key_incorrect" or code == "key_invalid" or code == "invalid_key" then
		return "Invalid key.", BAD
	elseif type(message) == "string" and message ~= "" then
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

function Backend.Publish(library, key, meta)
	local premium = Backend.IsPremium(meta)
	local ticket, expiresAt, seconds = ticketFrom(meta)

	local function update(store)
		if type(store) ~= "table" then
			return
		end
		store.UnknownHubKey, store.unknownHubKey, store.unknownhub_key = key, key, key
		if ticket ~= "" then
			store.UnknownHubTicket, store.unknownHubTicket, store.unknownhub_ticket = ticket, ticket, ticket
		end
		if expiresAt ~= "" then
			store.UnknownHubTicketExpiresAt = expiresAt
		end
		if seconds ~= nil then
			store.UnknownHubTicketSecondsRemaining = seconds
		end
		local hub = if type(store.UnknownHub) == "table" then store.UnknownHub else {}
		store.UnknownHub = hub
		hub.key, hub.Key, hub.script_key, hub.scriptKey, hub.license_key, hub.licenseKey, hub.value = key, key, key, key, key, key, key
		if ticket ~= "" then
			hub.ticket, hub.Ticket, hub.unlock_ticket, hub.unlockTicket = ticket, ticket, ticket, ticket
		end
		if expiresAt ~= "" then
			hub.ticketExpiresAt, hub.unlockTicketExpiresAt = expiresAt, expiresAt
		end
		if seconds ~= nil then
			hub.ticketSecondsRemaining = seconds
		end
		hub.premium, hub.Premium, hub.keyType = premium, premium, if type(meta) == "table" then meta.keyType else nil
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
		library.Key, library.key, library.UnknownHubKey = key, key, key
		library.Premium = premium
		if ticket ~= "" then
			library.UnknownHubTicket = ticket
		end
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
