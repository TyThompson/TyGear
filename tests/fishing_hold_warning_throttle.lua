-- Looting a fish while fishing gear is worn reprints the hold warning on every scan.
-- Each individual fishing-hold warning prints at most once every 15 minutes.
-- Run with: lua5.1 tests/fishing_hold_warning_throttle.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()

local throttle = assert(source:match("%-%- tygear%-bind%-upgrade%-throttle:begin\n(.-)\n%-%- tygear%-bind%-upgrade%-throttle:end"), "bind upgrade throttle block missing")
local loot = assert(source:match("%-%- tygear%-loot%-upgrade%-scan:begin\n(.-)\n%-%- tygear%-loot%-upgrade%-scan:end"), "loot upgrade scan block missing")

local env = {
	type = type,
	tostring = tostring,
	pairs = pairs,
	string = string,
	ipairs = ipairs,
	pcall = pcall,
	print = print,
	table = table,
	Enum = {
		InventoryType = {
			IndexNonEquipType = 0,
			IndexHeadType = 1,
			IndexChestType = 5,
		},
	},
}
setmetatable(env, { __index = _G })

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

local printed = {}
function env.TyGearPrint(text, verbosity)
	printed[#printed + 1] = { text = text, verbosity = verbosity }
end

env.TyGearActionQueue = {}
env._inCombat = false
env._dead = false
function env.UnitAffectingCombat()
	return env._inCombat
end
function env.UnitIsDeadOrGhost()
	return env._dead
end

local dirty = 0
function env.TyGearMarkBestItemsDirty()
	dirty = dirty + 1
end

local queued = 0
function env.TyGearQueueScan()
	queued = queued + 1
end

function env.TyGearIsSecret(value)
	return value == "secret-message" or value == "secret-link"
end

function env.TyGearCallItemAPI(func, ...)
	local ok, value = pcall(func, ...)
	if not ok then return nil end
	return value
end

env.TyGearLootPatterns = {
	"^You receive loot: (.+)$",
	"^You receive item: (.+)$",
}
function env.TyGearGetLootPatterns()
	return env.TyGearLootPatterns
end

-- Forever fish such as Raw Brilliant Smallfish is cooking loot, not gear.
local fishLink = "|Hitem:6291|h[Raw Brilliant Smallfish]|h"
env.C_Item = {
	GetItemInventoryTypeByID = function(link)
		if link == fishLink or link == "fish-link" then
			return env.Enum.InventoryType.IndexNonEquipType
		end
		if link == "gear-link" then return env.Enum.InventoryType.IndexChestType end
		return nil
	end,
}

local throttleChunk = assert(loadstring(throttle))
setfenv(throttleChunk, env)
throttleChunk()

local lootChunk = assert(loadstring(loot))
setfenv(lootChunk, env)
lootChunk()

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

local warning = "TyGear: Fishing equipment is equipped, so better gear for that slot stays in your bags."
local fishChat = "You receive loot: "..fishLink

eq(env.TyGearFishingHoldWarningMessage, "Fishing equipment is equipped, so better gear for that slot stays in your bags.", "fishing-hold warning text matches the printed line")
eq(env.TyGearBindUpgradeSuggestionInterval, 900, "interval is 15 minutes")

-- Fish loot: chat can skip the upgrade scan, but closing loot still queues one.
eq(env.TyGearLootChatShouldRequestUpgradeScan(fishChat), false, "known fish loot skips the chat upgrade scan")
dirty, queued = 0, 0
eq(env.TyGearRequestUpgradeScan(), "queued", "LOOT_CLOSED still queues a bag scan after fish loot")
eq(queued, 1, "fish loot close queues TyGearQueueScan")

-- First scan while a pole or +fishing piece is worn and better bag gear exists.
printed = {}
env.TyGearAnnounceFishingHoldWarning()
eq(#printed, 1, "first fish-loot scan prints the fishing-hold warning")
eq(printed[1].text, warning, "printed fishing-hold warning text")
eq(printed[1].verbosity, 1, "fishing-hold warning stays at verbosity 1")

-- Next fish, bag update, or rescan reprints unless the warning is throttled.
printed = {}
env.TyGearAnnounceFishingHoldWarning()
eq(#printed, 0, "second fish-loot scan stays silent inside 15 minutes")

now = 1000 + 899
printed = {}
env.TyGearAnnounceFishingHoldWarning()
eq(#printed, 0, "same fishing-hold warning stays silent at 14:59")

-- Combat defers the scan; regen and a later loot scan must keep the same key.
env._inCombat = true
dirty, queued = 0, 0
eq(env.TyGearRequestUpgradeScan(), "deferred", "combat defers the fish-loot scan")
eq(queued, 0, "combat does not queue yet")
env._inCombat = false
eq(env.TyGearFlushPendingUpgradeScan(), true, "regen flushes the deferred fish-loot scan")
printed = {}
env.TyGearAnnounceFishingHoldWarning()
eq(#printed, 0, "post-combat scan does not reprint the fishing-hold warning")

-- Item identity can settle from name-only to id/GUID between scans. The printed
-- fishing line stays the same, so the key must ignore those item fields.
local nameOnlyPole = { name = "Fishing Pole" }
local idPole = {
	guid = "pole-guid",
	link = "|Hitem:6256|h[Fishing Pole]|h",
	id = 6256,
	name = "Fishing Pole",
}
eq(env.TyGearFishingHoldWarningKey(), "fishing-hold|"..env.TyGearFishingHoldWarningMessage, "fishing-hold key is the printed sentence")
eq(nameOnlyPole.id, nil, "name-only scan has no item id")
eq(idPole.id, 6256, "later loot scan can fill in the item id")
printed = {}
env.TyGearAnnounceFishingHoldWarning()
eq(#printed, 0, "id-versus-name scan identity does not reprint the fishing-hold warning")

-- A different unique warning still prints immediately.
local locked16 = "Would equip, but slot 16 is locked."
local hammer = { id = 1, name = "Goblin Hammer", rarity = 2, soulbound = 1 }
local harpoon = { id = 3, name = "Impaling Harpoon", rarity = 2 }
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, nil, nil, 16, locked16), true, "a different unique locked-slot warning prints immediately")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, nil, nil, 16, env.TyGearBindCellBlockedEquipMessage), true, "a different unique bind-cell warning prints immediately")
printed = {}
env.TyGearAnnounceFishingHoldWarning()
eq(#printed, 0, "other warnings do not reset the fishing-hold throttle")

now = 1000 + 900
printed = {}
env.TyGearAnnounceFishingHoldWarning()
eq(#printed, 1, "same fishing-hold warning prints again after 15 minutes")
eq(printed[1].text, warning, "reprint after 15 minutes uses the same fishing-hold text")
printed = {}
env.TyGearAnnounceFishingHoldWarning()
eq(#printed, 0, "reprint is throttled for another 15 minutes")

-- The three live print sites must go through the throttle, not a bare TyGearPrint.
eq(source:find('TyGearPrint("TyGear: Fishing equipment is equipped, so better gear for that slot stays in your bags.", 1)', 1, true), nil, "live code no longer prints the fishing-hold line without the throttle")
local announceCalls = 0
for _ in source:gmatch("TyGearAnnounceFishingHoldWarning%(%)") do
	announceCalls = announceCalls + 1
end
eq(announceCalls >= 4, true, "scan hold, dropped queue, and blocked equip all announce through the throttle")

print("fishing_hold_warning_throttle.lua: ok")
