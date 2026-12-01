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

eq(env.TyGearVersionHeader("@project-version@", "1764521231", formatDate), "Version dev  |  11-30-2026", "source checkout still shows a packager time")
eq(env.TyGearVersionHeader("@project-version@", "@project-timestamp@", formatDate, "2026-11-30"), "Version dev  |  11-30-2026", "unpacked source shows the stamped date")
eq(env.TyGearVersionHeader("  ", "@project-timestamp@", formatDate), "Version dev", "blank version without a date stays dev")
eq(env.TyGearVersionHeader(nil, nil, formatDate), "Version dev", "missing version without a date stays dev")
eq(env.TyGearVersionHeader("  2-0-15-release  ", "@project-timestamp@", formatDate), "Version 2-0-15-release", "unreplaced date token is omitted")
eq(env.TyGearVersionHeader("2-0-15-release", nil, formatDate), "Version 2-0-15-release", "missing date leaves the version")
eq(env.TyGearVersionHeader("2-0-15-release", "not-a-time", formatDate), "Version 2-0-15-release", "bad timestamp leaves the version")
eq(env.TyGearVersionHeader("2-0-15-release", "0", formatDate), "Version 2-0-15-release", "zero timestamp leaves the version")
eq(env.TyGearVersionHeader("2-0-15-release", "1764521231", nil), "Version 2-0-15-release", "no date formatter leaves the version")
eq(env.TyGearVersionHeader("2-0-15-release", "1764521231", function() return {} end), "Version 2-0-15-release", "incomplete date parts leave the version")
eq(env.TyGearVersionHeader("2-0-15-release", "1764521231", formatDate), "Version 2-0-15-release  |  11-30-2026", "version and local date")
eq(env.TyGearVersionHeader("2-0-15-release", "1764521231", function() return { year = 2026, month = 1, day = 5 } end), "Version 2-0-15-release  |  01-05-2026", "month-day-year is zero-padded")
eq(env.TyGearVersionHeader("2-0-15-release", "1764521231", formatDate, "2020-01-01"), "Version 2-0-15-release  |  11-30-2026", "packager time wins over the stamped date")
eq(env.TyGearVersionHeader("2-0-15-release", "@project-timestamp@", formatDate, "2026-11-30"), "Version 2-0-15-release  |  11-30-2026", "release with no packager time uses the stamped date")
eq(env.TyGearUpdatedDate("1764521231", function() return { year = 2026, month = 1, day = 5 } end), "2026-01-05", "stored date stays year-month-day")
eq(env.TyGearUpdatedDate("2026-11-30"), "2026-11-30", "a calendar date is used as written")
eq(env.TyGearMonthDayYear("2026-11-30"), "11-30-2026", "header date is month-day-year")
eq(env.TyGearUpdatedDate("2026-13-01"), nil, "an impossible month is ignored")
eq(env.TyGearUpdatedDate("@project-timestamp@"), nil, "the packager token is not a date")

local stamped = assert(source:match('TyGearVersionHeader%(version, updated, date, "(%d%d%d%d%-%d%d%-%d%d)"%) %-%- tygear%-source%-updated'), "stamped source date missing")
local pipe = assert(io.popen('TZ=America/New_York git -C "'..sourcePath..'" log -1 --date=format-local:%Y-%m-%d --format=%cd'))
local headDate = pipe:read("*l")
pipe:close()
eq(stamped, headDate, "stamped source date matches the latest commit in Eastern time")

print("version label: ok")
