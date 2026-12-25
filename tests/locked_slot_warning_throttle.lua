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

eq(env.TyGearShouldAnnounceUpgradeSuggestion({ guid = "other-hammer", id = 9, name = "Other Hammer", rarity = 2, soulbound = 1 }, harpoon, shield, nil, 19, locked16), true, "different candidate prints immediately")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, { guid = "other-equipped", id = 8, name = "Other Harpoon", rarity = 2 }, shield, nil, 19, locked16), true, "different equipped comparison prints immediately")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, { guid = "other-shield", id = 7, name = "Other Shield", rarity = 2, soulbound = 1 }, nil, 19, locked16), true, "different paired off-hand prints immediately")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 16, locked16), false, "same printed locked-slot line stays silent when the announce slot changes")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, { empty = 1, name = "nothing" }, 16, locked16), false, "2H path and 1H path with an empty off-hand share one locked-slot line")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, locked17), true, "same items with a different locked slot print immediately")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, env.TyGearBindCellBlockedEquipMessage), true, "a bind-cell warning for the same items prints immediately")

local hammerNoGuid = {
	link = hammer.link,
	id = hammer.id,
	name = hammer.name,
	rarity = 2,
	soulbound = 1,
}
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammerNoGuid, harpoon, shield, nil, 19, locked16), false, "GUID appearing after a link-only parse does not reprint the same locked-slot line")
local hammerUnbound = {
	guid = hammer.guid,
	link = hammer.link,
	id = hammer.id,
	name = hammer.name,
	rarity = 2,
	bop = 1,
}
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammerUnbound, harpoon, shield, nil, 19, locked16), false, "soulbound settling does not reprint the same locked-slot line")
local hammerRelink = {
	link = "|Hitem:1:0:0:0:0:0:0:99|h[Goblin Hammer]|h",
	id = 1,
	name = "Goblin Hammer",
	rarity = 2,
	soulbound = 1,
}
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammerRelink, harpoon, shield, nil, 19, locked16), false, "item-link unique-id text changing does not reprint the same locked-slot line")

now = 1000
env.TyGearBindUpgradeSuggestionPrintedAt = {}
local hammerNameOnly = { name = "Goblin Hammer", rarity = 2, soulbound = 1 }
local shieldNameOnly = { name = "Box Shield", rarity = 0 }
local harpoonNameOnly = { name = "Impaling Harpoon", rarity = 3 }
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammerNameOnly, harpoonNameOnly, shieldNameOnly, nil, 19, locked16), true, "post-combat name-only locked-slot suggestion prints once")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, locked16), false, "later loot scan with item ids does not reprint the same locked-slot line")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammerNameOnly, harpoonNameOnly, shieldNameOnly, nil, 19, locked16), false, "name-only rescan stays quiet after the id scan")

env.TyGearBindUpgradeSuggestionPrintedAt = {}
local hammerMarkup = {
	id = hammer.id,
	name = "|cff0070ddGoblin Hammer|r",
	rarity = 2,
	soulbound = 1,
}
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammerMarkup, harpoon, shield, nil, 19, locked16), true, "markup name still prints the first locked-slot suggestion")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, locked16), false, "plain name after a markup name does not reprint the same locked-slot line")

now = 1000 + 900
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, locked16), true, "same locked-slot suggestion prints again after 15 minutes")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, locked16), false, "reprint is throttled for another 15 minutes")

eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, "Equipping."), true, "first Equipping reminder prints")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, "Equipping."), false, "same Equipping reminder stays quiet on the next scan")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, "Asking before equipping this crafted bind-on-equip item."), true, "crafted prompts are not this throttle")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, "Asking before equipping this crafted bind-on-equip item."), true, "crafted prompts still print on the next scan")

env._quiet = true
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, shield, nil, 19, locked16), false, "crafted quiet still suppresses the suggestion")
env._quiet = false

print("locked_slot_warning_throttle.lua: ok")
