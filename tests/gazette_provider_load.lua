-- GazetteProvider.lua must TOC-load cleanly with and without Addon Gazette.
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

local function loadProvider(env)
	local chunk = assert(loadstring(source, "@GazetteProvider.lua"))
	setfenv(chunk, env)
	-- Forever TOC load must succeed even if a loader asserts the chunk return.
	local results = { chunk("TyGear") }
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
	}
	local ret = loadProvider(env)
	eq(ret, true, "pending Gazette returns true")
	eq(type(env.AddonGazettePendingV1), "table", "pending queue created")
	eq(#env.AddonGazettePendingV1, 1, "one queued provider")
	eq(env.AddonGazettePendingV1[1][1], "TyGear", "queued addon name")
	eq(type(env.AddonGazettePendingV1[1][2]), "table", "queued provider table")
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
	}
	local ret = loadProvider(env)
	eq(ret, true, "Register false still returns true")
	eq(registered.name, "TyGear", "Register received addon name")
	eq(type(registered.provider.getReleases), "function", "provider has getReleases")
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
	}
	local ret = loadProvider(env)
	eq(ret, true, "Register error still returns true")
end

-- TOC must list the provider exactly once and keep Gazette optional.
do
	local toc = assert(io.open(sourcePath .. "TyGear.toc", "r"))
	local tocText = toc:read("*a")
	toc:close()
	local count = 0
	for line in tocText:gmatch("[^\r\n]+") do
		if line:match("^%s*GazetteProvider%.lua%s*$") then
			count = count + 1
		end
	end
	eq(count, 1, "TOC lists GazetteProvider.lua once")
	assert(tocText:find("X%-AddonGazette:%s*1"), "TOC has X-AddonGazette marker")
	assert(tocText:find("OptionalDeps:.-AddonGazette"), "AddonGazette is an OptionalDep")
end

print("gazette provider load: ok")
