-- Ignored loot must resolve before skipUpgrade so ConsiderAllItems never runs.
-- Run with: lua5.1 tests/preview_roll_ignored.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()
local explain = assert(source:match("%-%- tygear%-roll%-sanity:begin\n(.-)\n%-%- tygear%-roll%-sanity:end"), "roll-sanity block missing")
local preview = assert(source:match("\n(function TyGearPreviewRollDecision%(info, extras%)\n.-\nend)\n"), "TyGearPreviewRollDecision missing")

local env = {
	type = type,
	string = string,
	tonumber = tonumber,
	tostring = tostring,
	ipairs = ipairs,
	pairs = pairs,
	math = math,
	select = select,
	L = setmetatable({}, { __index = function(_, key) return key end }),
	GREEN_FONT_COLOR_CODE = "|cff00ff00",
	RED_FONT_COLOR_CODE = "|cffff2020",
	FONT_COLOR_CODE_CLOSE = "|r",
	TyGearDB = {},
	TyGearCurrentWeighting = {},
	TyGearIsOnNeedList = function() return false end,
	TyGearIsOnGreedList = function() return false end,
	TyGearAllValidGearSlotsProtected = function() return false end,
	TyGearAutoRollEnabledForItem = function() return true end,
	TyGearShouldAlwaysNeedByRollMode = function() return false end,
	TyGearShouldLeaveNonUpgradeByRollMode = function() return false end,
	GetItemCount = function() return 0 end,
}
setmetatable(env, { __index = _G })
local chunk = assert(loadstring(explain.."\n"..preview))
setfenv(chunk, env)
chunk()

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

local considerCalls = 0
env.TyGearConsiderAllItems = function()
	considerCalls = considerCalls + 1
	return true
end

env.TyGearIsItemIgnored = function(info)
	return info and info.id == 19019
end

-- Regression: extras.ignored omitted; TyGearIsItemIgnored must still skip upgrade eval.
considerCalls = 0
local ignoredResult = env.TyGearPreviewRollDecision({ id = 19019, isGear = true })
eq(considerCalls, 0, "ignored loot must not call TyGearConsiderAllItems")
eq(ignoredResult.reason, "ignored", "ignored loot decision reason")
eq(ignoredResult.rollType, nil, "ignored loot does not roll")
eq(ignoredResult.willRoll, false, "ignored loot is not automatic")

-- Explicit extras.ignored still skips ConsiderAllItems without calling TyGearIsItemIgnored.
local isItemIgnoredCalls = 0
env.TyGearIsItemIgnored = function()
	isItemIgnoredCalls = isItemIgnoredCalls + 1
	return false
end
considerCalls = 0
local explicit = env.TyGearPreviewRollDecision({ id = 1, isGear = true }, { ignored = true })
eq(considerCalls, 0, "extras.ignored true must not call TyGearConsiderAllItems")
eq(isItemIgnoredCalls, 0, "extras.ignored true does not re-resolve via TyGearIsItemIgnored")
eq(explicit.reason, "ignored", "extras.ignored true decision reason")

-- Non-ignored gear still evaluates upgrades via ConsiderAllItems.
env.TyGearIsItemIgnored = function() return false end
considerCalls = 0
local upgrade = env.TyGearPreviewRollDecision({ id = 2, isGear = true })
eq(considerCalls, 1, "non-ignored loot still calls TyGearConsiderAllItems")
eq(upgrade.reason, "upgrade", "non-ignored upgrade NEEDs")
eq(upgrade.rollType, 1, "non-ignored upgrade roll type is NEED")

print("ok")
