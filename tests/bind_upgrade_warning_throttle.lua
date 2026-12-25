-- Unique bind-cell upgrade suggestions print at most once every 15 minutes.
-- Run with: lua5.1 tests/bind_upgrade_warning_throttle.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()
local block = assert(source:match("%-%- tygear%-bind%-upgrade%-throttle:begin\n(.-)\n%-%- tygear%-bind%-upgrade%-throttle:end"), "bind upgrade throttle block missing")

local env = {
	type = type,
	tostring = tostring,
	pairs = pairs,
}
setmetatable(env, { __index = _G })
local chunk = assert(loadstring(block))
setfenv(chunk, env)
chunk()

local now = 1000
function env.GetTime()
	return now
end

env._quiet = false
function env.TyGearUpgradeAnnouncementIsQuiet()
	return env._quiet
end

function env.TyGearItemIsUnboundCraftedGear(info)
	return info and info.boe and info.madeBy and not info.soulbound
end

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

local blocked = env.TyGearBindCellBlockedEquipMessage
local gloves = {
	guid = "glove-guid",
	link = "|Hitem:10413|h[Blackened Defias Gloves]|h",
	id = 10413,
	name = "Blackened Defias Gloves",
	rarity = 2,
	boe = 1,
}
local riveted = {
	guid = "rivet-guid",
	link = "|Hitem:5311|h[Riveted Gauntlets]|h",
	id = 5311,
	name = "Riveted Gauntlets",
	rarity = 1,
}
local otherGloves = {
	guid = "other-glove-guid",
	link = "|Hitem:10413|h[Blackened Defias Gloves]|h",
	id = 10413,
	name = "Blackened Defias Gloves",
	rarity = 2,
	bop = 1,
}

eq(env.TyGearBindUpgradeSuggestionInterval, 900, "interval is 15 minutes")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(gloves, riveted, nil, nil, 10, blocked), true, "first unique bind-cell suggestion prints")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(gloves, riveted, nil, nil, 10, blocked), false, "same suggestion is silent inside 15 minutes")

now = 1000 + 899
eq(env.TyGearShouldAnnounceUpgradeSuggestion(gloves, riveted, nil, nil, 10, blocked), false, "same suggestion stays silent at 14:59")

eq(env.TyGearShouldAnnounceUpgradeSuggestion(otherGloves, riveted, nil, nil, 10, blocked), true, "different candidate prints immediately")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(gloves, { guid = "other-equipped", rarity = 1 }, nil, nil, 10, blocked), true, "different equipped comparison prints immediately")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(gloves, riveted, nil, nil, 11, blocked), true, "same items in a different slot print immediately")
local soulboundGloves = {
	guid = gloves.guid,
	link = gloves.link,
	id = gloves.id,
	name = gloves.name,
	rarity = 2,
	bop = 1,
	soulbound = 1,
}
eq(env.TyGearShouldAnnounceUpgradeSuggestion(soulboundGloves, riveted, nil, nil, 10, blocked), true, "same items with a different bind gate print immediately")
local blueGloves = {
	guid = gloves.guid,
	link = gloves.link,
	id = gloves.id,
	name = gloves.name,
	rarity = 3,
	boe = 1,
}
eq(env.TyGearShouldAnnounceUpgradeSuggestion(blueGloves, riveted, nil, nil, 10, blocked), true, "same items with a different rarity print immediately")

now = 1000 + 900
eq(env.TyGearShouldAnnounceUpgradeSuggestion(gloves, riveted, nil, nil, 10, blocked), true, "same suggestion prints again after 15 minutes")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(gloves, riveted, nil, nil, 10, blocked), false, "reprint is throttled for another 15 minutes")

eq(env.TyGearShouldAnnounceUpgradeSuggestion(gloves, riveted, nil, nil, 10, "Equipping."), true, "first Equipping reminder prints")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(gloves, riveted, nil, nil, 10, "Would equip, but slot 10 is locked."), true, "first locked-slot warning prints")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(gloves, riveted, nil, nil, 10, "Would equip, but slot 10 is locked."), false, "same locked-slot warning is silent inside 15 minutes")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(gloves, riveted, nil, nil, 10, "Equipping."), false, "same Equipping reminder stays quiet on the next scan")

env._quiet = true
eq(env.TyGearShouldAnnounceUpgradeSuggestion(gloves, riveted, nil, nil, 10, blocked), false, "crafted quiet still suppresses the suggestion")
env._quiet = false

local main = { guid = "mh-guid", rarity = 3, boe = 1 }
local off = { guid = "oh-guid", rarity = 3, boe = 1 }
local eqMain = { guid = "eq-mh", rarity = 2 }
local eqOff = { guid = "eq-oh", rarity = 2 }
eq(env.TyGearShouldAnnounceUpgradeSuggestion(main, eqMain, off, eqOff, 16, blocked), true, "first weapon pair suggestion prints")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(main, eqMain, off, eqOff, 16, blocked), false, "same weapon pair stays silent")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(main, eqMain, { guid = "other-oh", rarity = 3, boe = 1 }, eqOff, 16, blocked), true, "a different off-hand in the pair prints immediately")

print("bind_upgrade_warning_throttle.lua: ok")
