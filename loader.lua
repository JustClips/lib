local REPO = "JustClips/lib"
local BRANCH = "main"

-- How long one HTTP fetch may take before it counts as failed, and how often a
-- failed module download is retried before giving up.
local FETCH_TIMEOUT = 20
local COMMIT_TIMEOUT = 6
local RETRIES = 2

-- game:HttpGet on its own thread with a deadline. Returns the body string, or
-- nil plus a reason. Never errors and never waits longer than `timeout`.
local function fetch(url, timeout)
	local done, ok, body = false, false, nil
	task.spawn(function()
		local success, result = pcall(function()
			return game:HttpGet(url)
		end)
		ok, body, done = success, result, true
	end)
	local deadline = os.clock() + timeout
	while not done do
		if os.clock() >= deadline then
			return nil, "timed out"
		end
		task.wait()
	end
	if not ok then
		return nil, tostring(body)
	end
	if type(body) ~= "string" or body == "" then
		return nil, "empty response"
	end
	-- raw.githubusercontent answers errors with a plain "404: Not Found" style body.
	local status = string.match(body, "^(%d%d%d): ")
	if status then
		return nil, "HTTP " .. status
	end
	return body
end

-- Pin to the latest commit so a fresh push isn't served stale by the raw CDN.
-- The API is rate limited (60/hour unauthenticated) and then answers with a
-- JSON error that has no "sha"; any failure falls back to the branch name.
local function latestCommit()
	local body = fetch("https://api.github.com/repos/" .. REPO .. "/commits/" .. BRANCH, COMMIT_TIMEOUT)
	local sha = body and string.match(body, '^%s*{%s*"sha"%s*:%s*"(%x+)"')
	if sha and #sha == 40 then
		return sha
	end
	return nil
end

local COMMIT = latestCommit()
local BASE_URL = "https://raw.githubusercontent.com/" .. REPO .. "/" .. (COMMIT or BRANCH) .. "/UILib/"
local FALLBACK_URL = "https://raw.githubusercontent.com/" .. REPO .. "/" .. BRANCH .. "/UILib/"

local PENDING, FAILED = {}, {}
local sources, errors, modules, loading = {}, {}, {}, {}

local function fetchModule(path)
	local reason
	for attempt = 1, RETRIES + 1 do
		-- Last attempt goes to the branch URL in case the pinned commit is the problem.
		local base = if attempt > RETRIES and COMMIT then FALLBACK_URL else BASE_URL
		local body, why = fetch(base .. path .. ".lua", FETCH_TIMEOUT)
		if body then
			return body
		end
		reason = why
		if attempt <= RETRIES then
			task.wait(0.5 * attempt)
		end
	end
	return nil, reason
end

-- Starts a background download of `path` and prefetches its imports. Each path
-- is fetched at most once; every task always ends in a body or FAILED, so
-- nothing waiting on it can spin forever.
local function download(path)
	if sources[path] ~= nil then
		return
	end
	sources[path] = PENDING
	task.spawn(function()
		local ok, body, reason = pcall(fetchModule, path)
		if ok and body then
			sources[path] = body
			for dependency in string.gmatch(body, 'import%("([^"]+)"%)') do
				download(dependency)
			end
		else
			errors[path] = if ok then reason else body
			sources[path] = FAILED
		end
	end)
end

local function source(path)
	download(path)
	-- Hard ceiling: all attempts plus their backoff, with headroom.
	local deadline = os.clock() + (FETCH_TIMEOUT + 2) * (RETRIES + 1) + 5
	while sources[path] == PENDING do
		if os.clock() >= deadline then
			sources[path] = FAILED
			errors[path] = "timed out"
			break
		end
		task.wait()
	end
	if sources[path] == FAILED then
		error("UILib: could not download " .. BASE_URL .. path .. ".lua (" .. tostring(errors[path] or "unknown error") .. ")", 0)
	end
	return sources[path]
end

local function import(path)
	if modules[path] ~= nil then
		return modules[path]
	end
	if loading[path] then
		error("UILib: circular import of " .. path, 0)
	end
	loading[path] = true

	-- Clear the loading flag on failure too, so a later import reports the real
	-- error instead of a bogus "circular import".
	local ok, result = pcall(function()
		local chunk, err = loadstring(source(path), "=UILib/" .. path)
		if not chunk then
			error("UILib: failed to compile " .. path .. ": " .. tostring(err), 0)
		end
		return chunk(import)
	end)
	loading[path] = nil
	if not ok then
		error(result, 0)
	end

	modules[path] = if result == nil then true else result
	return modules[path]
end

return import("init")
