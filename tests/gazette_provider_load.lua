-- GazetteProvider.lua must TOC-load cleanly with and without Addon Gazette.
-- Forever treats a nil/false chunk return as Error loading …/GazetteProvider.lua.
-- Run with: lua5.1 tests/gazette_provider_load.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end

local handle = assert(io.open(sourcePath .. "GazetteProvider.lua", "r"))
local source = handle:read("*a")
handle:close()

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label .. "\n  expected: " .. tostring(expected) .. "\n  actual:   " .. tostring(actual), 2)
	end
end

local function loadProvider(env, name)
	local chunk = assert(loadstring(source, "@GazetteProvider.lua"))
	setfenv(chunk, env)
	local results = { chunk(name or "TyGear") }
	assert(results[1], "GazetteProvider chunk returned a falsey value")
	return results[1], env
end

local function baseEnv()
	local env = {
		_G = {},
		pcall = pcall,
		pairs = pairs,
		ipairs = ipairs,
		type = type,
		rawget = rawget,
		rawset = rawset,
		select = select,
		assert = assert,
		error = error,
		math = math,
		string = string,
		table = table,
		tonumber = tonumber,
		tostring = tostring,
		unpack = unpack,
	}
	env._G = env
	setmetatable(env, { __index = _G })
	return env
end

-- Without Addon Gazette: early exit, no pending queue, truthy return.
do
	local env = baseEnv()
	env.C_AddOns = {
		DoesAddOnExist = function()
			return false
		end,
		GetAddOnEnableState = function()
			return 0
		end,
		GetAddOnInfo = function(name)
			return name
		end,
	}
	local ret = loadProvider(env)
	eq(ret, true, "no Gazette returns true")
	eq(env.AddonGazettePendingV1, nil, "no Gazette does not queue")
end

-- Gazette folder present but API not ready yet: queue for later drain.
do
	local env = baseEnv()
	env.C_AddOns = {
		DoesAddOnExist = function(name)
			return name == "AddonGazette"
		end,
		GetAddOnEnableState = function()
			return 2
		end,
		GetAddOnInfo = function(name)
			return name
		end,
	}
	local ret = loadProvider(env)
	eq(ret, true, "pending Gazette returns true")
	eq(type(env.AddonGazettePendingV1), "table", "pending queue created")
	eq(#env.AddonGazettePendingV1, 1, "one queued provider")
	eq(env.AddonGazettePendingV1[1][1], "TyGear", "queued addon name")
	eq(env.AddonGazettePendingV1[1][2].currentVersion, "3-0-17-release", "current version")
	eq(env.AddonGazettePendingV1[1][2].schemaVersion, 1.1, "schema 1.1")
end

-- Gazette API ready: Register is called; false/error must not fail TOC load.
do
	local env = baseEnv()
	local registered
	env.AddonGazette = {
		apiVersion = 1,
		apiMinorVersion = 1,
		Register = function(name, provider)
			registered = { name = name, provider = provider }
			return false, "invalid_batch"
		end,
	}
	env.C_AddOns = {
		DoesAddOnExist = function()
			return true
		end,
		GetAddOnEnableState = function()
			return 2
		end,
		GetAddOnInfo = function(name)
			return name
		end,
	}
	local ret = loadProvider(env)
	eq(ret, true, "Register false still returns true")
	eq(registered.name, "TyGear", "Register received addon name")
	eq(type(registered.provider.getReleases), "function", "provider has getReleases")
	local batch = registered.provider.getReleases(nil)
	eq(type(batch), "table", "full batch is a table")
	eq(#batch >= 1, true, "full batch is non-empty")
end

do
	local env = baseEnv()
	env.AddonGazette = {
		apiVersion = 1,
		apiMinorVersion = 1,
		Register = function()
			error("register boom")
		end,
	}
	env.C_AddOns = {
		DoesAddOnExist = function()
			return true
		end,
		GetAddOnEnableState = function()
			return 2
		end,
		GetAddOnInfo = function(name)
			return name
		end,
	}
	local ret = loadProvider(env)
	eq(ret, true, "Register error still returns true")
end

-- Forever folder case: ... may be TyGear while the installed folder is tygear.
do
	local env = baseEnv()
	local registered
	env.AddonGazette = {
		apiVersion = 1,
		apiMinorVersion = 1,
		Register = function(name, provider)
			registered = { name = name, provider = provider }
			return true
		end,
	}
	env.C_AddOns = {
		DoesAddOnExist = function()
			return true
		end,
		GetAddOnEnableState = function()
			return 2
		end,
		GetAddOnInfo = function(nameOrIndex)
			if nameOrIndex == "TyGear" or nameOrIndex == "tygear" then
				return "tygear"
			end
			if nameOrIndex == 1 then
				return "tygear"
			end
		end,
		GetNumAddOns = function()
			return 1
		end,
	}
	local ret = loadProvider(env, "TyGear")
	eq(ret, true, "canonical folder Register returns true")
	eq(registered.name, "tygear", "Register uses Forever installed folder case")
end

-- Case-insensitive scan when GetAddOnInfo(hint) misses.
do
	local env = baseEnv()
	local registered
	env.AddonGazette = {
		apiVersion = 1,
		apiMinorVersion = 1,
		Register = function(name, provider)
			registered = { name = name, provider = provider }
			return true
		end,
	}
	env.C_AddOns = {
		DoesAddOnExist = function()
			return true
		end,
		GetAddOnEnableState = function()
			return 2
		end,
		GetAddOnInfo = function(nameOrIndex)
			if type(nameOrIndex) == "number" then
				if nameOrIndex == 1 then
					return "tygear"
				end
				return
			end
			-- String lookup misses; scan must recover the folder case.
		end,
		GetNumAddOns = function()
			return 1
		end,
	}
	local ret = loadProvider(env, "TyGear")
	eq(ret, true, "scan fallback Register returns true")
	eq(registered.name, "tygear", "scan fallback uses installed folder case")
end

-- Presence probes that throw must not fail TOC load.
do
	local env = baseEnv()
	env.C_AddOns = {
		DoesAddOnExist = function()
			error("DoesAddOnExist boom")
		end,
		GetAddOnEnableState = function()
			error("GetAddOnEnableState boom")
		end,
		GetAddOnInfo = function(name)
			return name
		end,
	}
	local ret = loadProvider(env)
	eq(ret, true, "presence probe errors still return true")
	eq(env.AddonGazettePendingV1, nil, "failed presence probe does not queue")
end

-- TOC: GazetteProvider first, SavedVariables before files, optional Gazette.
do
	local toc = assert(io.open(sourcePath .. "TyGear.toc", "r"))
	local tocText = toc:read("*a")
	toc:close()
	local files = {}
	for line in tocText:gmatch("[^\r\n]+") do
		if line:match("^%s*[^#].+") and not line:match("^%s*##") then
			files[#files + 1] = line:match("^%s*(.-)%s*$")
		end
	end
	eq(files[1], "GazetteProvider.lua", "GazetteProvider.lua is first TOC file")
	local count = 0
	for _, name in ipairs(files) do
		if name == "GazetteProvider.lua" then
			count = count + 1
		end
	end
	eq(count, 1, "TOC lists GazetteProvider.lua once")
	assert(tocText:find("X%-AddonGazette:%s*1"), "TOC has X-AddonGazette marker")
	local svPos = tocText:find("## SavedVariables:")
	local gpPos = tocText:find("\nGazetteProvider%.lua") or tocText:find("^GazetteProvider%.lua")
	assert(svPos and gpPos and svPos < gpPos, "SavedVariables appear before GazetteProvider.lua")
	local optionalLine = tocText:match("## OptionalDeps:[^\r\n]*")
	assert(optionalLine and not optionalLine:find("AddonGazette", 1, true), "AddonGazette is not a hard OptionalDep")
end

-- Addon Gazette validate runs without pcall/rawget/rawset.
do
	local env = {
		_G = {},
		pairs = pairs,
		ipairs = ipairs,
		type = type,
		select = select,
		assert = assert,
		error = error,
		math = math,
		string = string,
		table = table,
		tonumber = tonumber,
		tostring = tostring,
		unpack = unpack,
	}
	env._G = env
	env.C_AddOns = {
		DoesAddOnExist = function()
			return true
		end,
		GetAddOnEnableState = function()
			return 2
		end,
	}
	local registered
	env.AddonGazette = {
		apiVersion = 1,
		apiMinorVersion = 1,
		Register = function(name, provider)
			registered = { name = name, provider = provider }
			return true
		end,
	}
	local ret = loadProvider(env)
	eq(ret, true, "validator sandbox returns true")
	eq(registered.name, "TyGear", "validator sandbox Register name")
	eq(registered.provider.currentVersion, "3-0-17-release", "validator sandbox current version")
end

-- Keep the provider small like JustLevel (short checked-in history).
do
	local ids = {}
	for id in source:gmatch('%["id"%]%s*=%s*(%d+)') do
		ids[#ids + 1] = tonumber(id)
	end
	eq(#ids <= 5, true, "at most five bundled releases")
	eq(#ids >= 1, true, "at least one bundled release")
	assert(source:find("return true"), "adapter always returns true")
end

print("gazette provider load: ok")
