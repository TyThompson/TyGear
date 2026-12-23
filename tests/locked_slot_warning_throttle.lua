-- Unique locked-slot upgrade suggestions print at most once every 15 minutes.
-- Run with: lua5.1 tests/locked_slot_warning_throttle.lua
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

local locked16 = "Would equip, but slot 16 is locked."
local locked17 = "Would equip, but slot 17 is locked."
local hammer = {
	guid = "hammer-guid",
	link = "|Hitem:1|h[Goblin Hammer]|h",
	id = 1,
	name = "Goblin Hammer",
	rarity = 2,
	soulbound = 1,
}
local shield = {
	guid = "shield-guid",
	link = "|Hitem:2|h[Box Shield]|h",
	id = 2,
	name = "Box Shield",
	rarity = 2,
	soulbound = 1,
}
local harpoon = {
	guid = "harpoon-guid",
	link = "|Hitem:3|h[Impaling Harpoon]|h",
	id = 3,
	name = "Impaling Harpoon",
	rarity = 2,
}

eq(env.TyGearBindUpgradeSuggestionInterval, 900, "interval is 15 minutes")
eq(env.TyGearDecisionIsLockedSlotWarning(locked16), true, "locked-slot decision text is recognized")
eq(env.TyGearDecisionIsLockedSlotWarning("Equipping."), false, "Equipping is not a locked-slot warning")
eq(env.TyGearDecisionIsLockedSlotWarning(env.TyGearBindCellBlockedEquipMessage), false, "bind-cell text is not a locked-slot warning")

eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, locked16), true, "first unique locked-slot suggestion prints")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, locked16), false, "same locked-slot suggestion is silent inside 15 minutes")

now = 1000 + 899
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, locked16), false, "same locked-slot suggestion stays silent at 14:59")

eq(env.TyGearShouldAnnounceUpgradeSuggestion({ guid = "other-hammer", rarity = 2, soulbound = 1 }, harpoon, shield, nil, 19, locked16), true, "different candidate prints immediately")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, { guid = "other-equipped", rarity = 2 }, shield, nil, 19, locked16), true, "different equipped comparison prints immediately")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, { guid = "other-shield", rarity = 2, soulbound = 1 }, nil, 19, locked16), true, "different paired off-hand prints immediately")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 16, locked16), true, "same items in a different announce slot print immediately")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, locked17), true, "same items with a different locked slot print immediately")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, env.TyGearBindCellBlockedEquipMessage), true, "a bind-cell warning for the same items prints immediately")

now = 1000 + 900
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, locked16), true, "same locked-slot suggestion prints again after 15 minutes")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, locked16), false, "reprint is throttled for another 15 minutes")

eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, "Equipping."), true, "Equipping is not throttled")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, "Equipping."), true, "Equipping still prints on the next scan")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, "Asking before equipping this crafted bind-on-equip item."), true, "crafted prompts are not this throttle")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, "Asking before equipping this crafted bind-on-equip item."), true, "crafted prompts still print on the next scan")

env._quiet = true
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, locked16), false, "crafted quiet still suppresses the suggestion")
env._quiet = false

print("locked_slot_warning_throttle.lua: ok")
