-- Settings header: release tag plus the last-updated date.
-- Run with: lua5.1 tests/version_label.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()
local body = assert(source:match("%-%- tygear%-version%-label:begin\n(.-)\n%-%- tygear%-version%-label:end"), "version label block missing")

local env = { string = string, type = type, tonumber = tonumber }
setmetatable(env, { __index = _G })
local chunk = assert(loadstring(body))
setfenv(chunk, env)
chunk()

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

local function formatDate()
	return { year = 2026, month = 11, day = 30 }
end

eq(env.TyGearVersionHeader("@project-version@", "1764521231", formatDate), "dev", "unpacked source shows dev")
eq(env.TyGearVersionHeader("  ", "1764521231", formatDate), "dev", "blank version shows dev")
eq(env.TyGearVersionHeader(nil, "1764521231", formatDate), "dev", "missing version shows dev")
eq(env.TyGearVersionHeader("  2-0-15-release  ", "@project-timestamp@", formatDate), "2-0-15-release", "unreplaced date token is omitted")
eq(env.TyGearVersionHeader("2-0-15-release", nil, formatDate), "2-0-15-release", "missing date leaves the version")
eq(env.TyGearVersionHeader("2-0-15-release", "not-a-time", formatDate), "2-0-15-release", "bad timestamp leaves the version")
eq(env.TyGearVersionHeader("2-0-15-release", "0", formatDate), "2-0-15-release", "zero timestamp leaves the version")
eq(env.TyGearVersionHeader("2-0-15-release", "1764521231", nil), "2-0-15-release", "no date formatter leaves the version")
eq(env.TyGearVersionHeader("2-0-15-release", "1764521231", function() return {} end), "2-0-15-release", "incomplete date parts leave the version")
eq(env.TyGearVersionHeader("2-0-15-release", "1764521231", formatDate), "2-0-15-release · updated 2026-11-30", "version and local date")
eq(env.TyGearVersionHeader("2-0-15-release", "1764521231", formatDate, "aktualisiert %s"), "2-0-15-release · aktualisiert 2026-11-30", "localized updated label")
eq(env.TyGearUpdatedDate("1764521231", function() return { year = 2026, month = 1, day = 5 } end), "2026-01-05", "date is zero-padded")

print("version label: ok")
