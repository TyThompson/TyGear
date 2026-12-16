-- TyGearPreviewRollDecision must not call TyGearIsSecondaryBagUpgrade (bag scan +
-- TyGearItemInfoByLink wipe) unless the decide path could wait for offspec.
-- Run with: lua5.1 tests/preview_roll_offspec_gate.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()

local sanity = assert(source:match("%-%- tygear%-roll%-sanity:begin\n(.-)\n%-%- tygear%-roll%-sanity:end"), "roll-sanity block missing")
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
	TyGearCurrentWeighting = { Strength = 1 },
	TyGearIsOnNeedList = function() return false end,
	TyGearIsOnGreedList = function() return false end,
	TyGearAllValidGearSlotsProtected = function() return false end,
	TyGearAutoRollEnabledForItem = function() return true end,
	TyGearShouldAlwaysNeedByRollMode = function() return false end,
	TyGearShouldLeaveNonUpgradeByRollMode = function() return false end,
	TyGearIsItemIgnored = function() return false end,
	TyGearIsSecondarySpecActive = function() return "Warrior", "WARRIOR", "Protection", 1 end,
	TyGearConsiderAllItems = nil,
}
setmetatable(env, { __index = _G })

local chunk = assert(loadstring(sanity.."\n"..preview))
setfenv(chunk, env)
chunk()

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

local TyGearItemInfoByLink = { ["item:1"] = { link = "item:1", id = 1 } }
local secondaryCalls = 0
function env.TyGearIsSecondaryBagUpgrade(info)
	secondaryCalls = secondaryCalls + 1
	-- Mirror production: secondary scan drops the shared parse cache.
	for k in pairs(TyGearItemInfoByLink) do
		TyGearItemInfoByLink[k] = nil
	end
	return true
end

local gear = { id = 1, isGear = true, link = "item:1" }

local function previewWith(extras)
	secondaryCalls = 0
	TyGearItemInfoByLink["item:1"] = { link = "item:1", id = 1 }
	return env.TyGearPreviewRollDecision(gear, extras)
end

-- Main-spec upgrade: decide path never reaches offspec, so no bag scan / wipe.
local upgrade = previewWith({
	wouldNeed = true,
	canNeed = true,
	autoRollEnabled = true,
	secondarySpecActive = true,
})
eq(upgrade.reason, "upgrade", "main-spec upgrade reason")
eq(secondaryCalls, 0, "main-spec upgrade skips secondary bag scan")
eq(TyGearItemInfoByLink["item:1"] ~= nil, true, "main-spec upgrade keeps TyGearItemInfoByLink")

-- Auto-roll off: offspec wait is unreachable.
local rollOff = previewWith({
	wouldNeed = false,
	canNeed = true,
	autoRollEnabled = false,
	secondarySpecActive = true,
})
eq(rollOff.waitForOffspec, nil, "auto-roll off does not wait for offspec")
eq(secondaryCalls, 0, "auto-roll off skips secondary bag scan")
eq(TyGearItemInfoByLink["item:1"] ~= nil, true, "auto-roll off keeps TyGearItemInfoByLink")

-- No active secondary: skip the expensive check.
local noSecondary = previewWith({
	wouldNeed = false,
	canNeed = true,
	autoRollEnabled = true,
	secondarySpecActive = false,
})
eq(noSecondary.reason, "not_upgrade", "no secondary greeds non-upgrade")
eq(secondaryCalls, 0, "inactive secondary skips bag scan")
eq(TyGearItemInfoByLink["item:1"] ~= nil, true, "inactive secondary keeps TyGearItemInfoByLink")

-- Always Need mode: Explain returns before offspec.
local alwaysNeed = previewWith({
	wouldNeed = false,
	canNeed = true,
	autoRollEnabled = true,
	secondarySpecActive = true,
	alwaysNeedByMode = true,
})
eq(alwaysNeed.reason, "always_need", "Always Need wins over offspec")
eq(secondaryCalls, 0, "Always Need skips secondary bag scan")
eq(TyGearItemInfoByLink["item:1"] ~= nil, true, "Always Need keeps TyGearItemInfoByLink")

-- The decide path that can wait for offspec: non-upgrade + auto-roll + secondary.
local offspec = previewWith({
	wouldNeed = false,
	canNeed = true,
	autoRollEnabled = true,
	secondarySpecActive = true,
})
eq(offspec.waitForOffspec, true, "offspec path waits")
eq(offspec.reason, "offspec", "offspec reason")
eq(secondaryCalls, 1, "offspec path runs secondary bag scan once")
eq(TyGearItemInfoByLink["item:1"], nil, "offspec path may wipe TyGearItemInfoByLink")

-- Explicit extras.offspecBagUpgrade still wins without calling the scanner.
local forced = previewWith({
	wouldNeed = false,
	canNeed = true,
	autoRollEnabled = true,
	secondarySpecActive = true,
	offspecBagUpgrade = false,
})
eq(forced.reason, "not_upgrade", "forced false offspec greeds")
eq(secondaryCalls, 0, "explicit offspecBagUpgrade skips scanner")
eq(TyGearItemInfoByLink["item:1"] ~= nil, true, "explicit offspecBagUpgrade keeps cache")

-- Ignored loot (skipUpgrade) must not pay for a secondary bag scan either.
local ignored = previewWith({
	wouldNeed = nil,
	canNeed = true,
	autoRollEnabled = true,
	secondarySpecActive = true,
	ignored = true,
})
eq(ignored.reason, "ignored", "ignored loot reason")
eq(secondaryCalls, 0, "ignored loot skips secondary bag scan")
eq(TyGearItemInfoByLink["item:1"] ~= nil, true, "ignored loot keeps TyGearItemInfoByLink")

print("ok")
