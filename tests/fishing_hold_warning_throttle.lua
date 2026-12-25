-- Fishing casts and fish loot reprint the hold warning unless the exact chat line is throttled.
-- Each individual fishing-hold warning prints at most once every 15 minutes.
-- Run with: lua5.1 tests/fishing_hold_warning_throttle.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()

local throttle = assert(source:match("%-%- tygear%-bind%-upgrade%-throttle:begin\n(.-)\n%-%- tygear%-bind%-upgrade%-throttle:end"), "bind upgrade throttle block missing")
local loot = assert(source:match("%-%- tygear%-loot%-upgrade%-scan:begin\n(.-)\n%-%- tygear%-loot%-upgrade%-scan:end"), "loot upgrade scan block missing")
local printFn = assert(source:match("(function TyGearPrint%(text, verbosity%).-\nend)"), "TyGearPrint missing")

local env = {
	type = type,
	tostring = tostring,
	pairs = pairs,
	string = string,
	ipairs = ipairs,
	pcall = pcall,
	print = print,
	table = table,
	time = time,
	TyGearDB = { AllowedVerbosity = 1 },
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

function env.TyGearColorize(text)
	return text
end

function env.TyGearIsSecret(value)
	return value == env._secret
end

local printed = {}
local realPrint = print
function env.print(text)
	printed[#printed + 1] = text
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

local function lootPattern(fmt)
	return (fmt:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)"):gsub("^", "^"))
end
env.TyGearLootPatterns = {
	lootPattern("You receive loot: %sx%d"),
	lootPattern("You receive loot: %s"),
}
function env.TyGearGetLootPatterns()
	return env.TyGearLootPatterns
end

function env.TyGearCallItemAPI(func, ...)
	local ok, value = pcall(func, ...)
	if not ok then return nil end
	return value
end

-- Forever fish such as Raw Brilliant Smallfish is cooking loot, not gear.
local fishLink = "|Hitem:6291|h[Raw Brilliant Smallfish]|h"
env.C_Item = {
	GetItemInventoryTypeByID = function(link)
		if type(link) == "string" and link:sub(-1) == "." then return nil end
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

local printChunk = assert(loadstring(printFn))
setfenv(printChunk, env)
printChunk()

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

local warning = "TyGear: Fishing equipment is equipped, so better gear for that slot stays in your bags."
-- Forever loot chat can end with a period the format string does not include.
local fishChat = "You receive loot: "..fishLink.."."

local function resetPrints()
	printed = {}
end

local function fishingCastOrLoot()
	-- A cast does not scan by itself. Close can arrive before the fish line.
	-- A fish-only window must not scan, and must not announce the hold line.
	if env.TyGearBeginLootWindow then
		env.TyGearBeginLootWindow()
	elseif env.TyGearResetLootWindowScanState then
		env.TyGearResetLootWindowScanState()
	end
	local closeResult = "scan"
	if env.TyGearHandleLootClosed then
		closeResult = env.TyGearHandleLootClosed()
	end
	local chatResult = "scan"
	if env.TyGearHandleLootChat then
		chatResult = env.TyGearHandleLootChat(fishChat)
	elseif env.TyGearLootChatShouldRequestUpgradeScan(fishChat) then
		env.TyGearRequestUpgradeScan()
	end
	if closeResult == "scan" or chatResult == "scan" then
		env.TyGearAnnounceFishingHoldWarning()
	end
end

eq(env.TyGearFishingHoldWarningMessage, "Fishing equipment is equipped, so better gear for that slot stays in your bags.", "fishing-hold warning text matches the printed line")
eq(env.TyGearBindUpgradeSuggestionInterval, 900, "interval is 15 minutes")
eq(source:find("string.find(text, TyGearFishingHoldWarningMessage, 1, true) and (not TyGearShouldPrintFishingHoldWarning())", 1, true) ~= nil, true, "TyGearPrint gates the fishing-hold sentence")

-- Fish loot: chat skips the upgrade scan, and a fish-only close skips it too.
eq(env.TyGearLootChatShouldRequestUpgradeScan(fishChat), false, "known fish loot skips the chat upgrade scan")
env.TyGearResetLootWindowScanState()
env.TyGearRecordLootWindowChat(fishChat)
dirty, queued = 0, 0
eq(env.TyGearLootClosedShouldRequestUpgradeScan(), false, "fish-only LOOT_CLOSED skips the bag scan")
eq(queued, 0, "fish-only close does not queue TyGearQueueScan")
env.TyGearResetLootWindowScanState()

resetPrints()
fishingCastOrLoot()
eq(#printed, 0, "fish-only close does not print the fishing-hold warning")
env.TyGearAnnounceFishingHoldWarning()
eq(#printed, 1, "a scan that still runs can print the fishing-hold warning")
eq(printed[1], warning, "printed fishing-hold warning text")

-- Repeated casts and loots must stay quiet inside the window.
resetPrints()
fishingCastOrLoot()
fishingCastOrLoot()
fishingCastOrLoot()
eq(#printed, 0, "later fishing casts and loots stay silent inside 15 minutes")

now = 1000 + 899
resetPrints()
fishingCastOrLoot()
eq(#printed, 0, "same fishing-hold warning stays silent at 14:59")

-- Combat defers the scan; regen and a later loot scan must keep the same memory.
env._inCombat = true
dirty, queued = 0, 0
eq(env.TyGearRequestUpgradeScan(), "deferred", "combat defers the fish-loot scan")
eq(queued, 0, "combat does not queue yet")
env._inCombat = false
eq(env.TyGearFlushPendingUpgradeScan(), true, "regen flushes the deferred fish-loot scan")
resetPrints()
env.TyGearAnnounceFishingHoldWarning()
eq(#printed, 0, "post-combat scan does not reprint the fishing-hold warning")

-- Clearing the shared bind/locked-slot table must not reprint the fishing line.
env.TyGearBindUpgradeSuggestionPrintedAt = {}
resetPrints()
fishingCastOrLoot()
eq(#printed, 0, "wiping the shared warning table does not reprint the fishing-hold line")

-- A direct TyGearPrint of the same sentence is the same warning.
resetPrints()
env.TyGearPrint(warning, 1)
eq(#printed, 0, "direct TyGearPrint of the fishing-hold sentence stays throttled")

-- Item identity can settle from name-only to id/GUID between scans. The printed
-- fishing line stays the same, so the memory must ignore those item fields.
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
resetPrints()
env.TyGearAnnounceFishingHoldWarning()
eq(#printed, 0, "id-versus-name scan identity does not reprint the fishing-hold warning")

-- A different unique warning still prints immediately.
local locked16 = "Would equip, but slot 16 is locked."
local hammer = { id = 1, name = "Goblin Hammer", rarity = 2, soulbound = 1 }
local harpoon = { id = 3, name = "Impaling Harpoon", rarity = 2 }
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, nil, nil, 16, locked16), true, "a different unique locked-slot warning prints immediately")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(hammer, harpoon, nil, nil, 16, env.TyGearBindCellBlockedEquipMessage), true, "a different unique bind-cell warning prints immediately")
resetPrints()
env.TyGearAnnounceFishingHoldWarning()
eq(#printed, 0, "other warnings do not reset the fishing-hold throttle")

now = 1000 + 900
resetPrints()
env.TyGearAnnounceFishingHoldWarning()
eq(#printed, 1, "same fishing-hold warning prints again after 15 minutes")
eq(printed[1], warning, "reprint after 15 minutes uses the same fishing-hold text")
resetPrints()
env.TyGearAnnounceFishingHoldWarning()
eq(#printed, 0, "reprint is throttled for another 15 minutes")

-- A later loot must stay quiet if GetTime drops out and time() would jump to unix seconds.
env.TyGearFishingHoldWarningPrintedAt = nil
env.TyGearFishingHoldWarningPrintedSession = nil
now = 5000
function env.GetTime()
	return now
end
function env.time()
	return 1700000000
end
resetPrints()
env.TyGearAnnounceFishingHoldWarning()
eq(#printed, 1, "fishing-hold warning prints before the clock fallback")
function env.GetTime()
	error("GetTime unavailable")
end
resetPrints()
env.TyGearAnnounceFishingHoldWarning()
eq(#printed, 0, "falling back from GetTime to time() does not reprint the fishing-hold warning")
eq(env.TyGearFishingHoldWarningPrintedAt, 5000, "clock fallback does not replace the GetTime stamp with unix time")

-- An unreadable first print must stay quiet when a clock appears on the next loot.
env.TyGearFishingHoldWarningPrintedAt = nil
env.TyGearFishingHoldWarningPrintedSession = nil
env._secret = {}
function env.GetTime()
	return env._secret
end
function env.time()
	return nil
end
resetPrints()
env.TyGearAnnounceFishingHoldWarning()
eq(#printed, 1, "fishing-hold warning prints once while the clock is unreadable")
function env.GetTime()
	return 8000
end
resetPrints()
env.TyGearAnnounceFishingHoldWarning()
eq(#printed, 0, "a readable clock on the next loot does not reprint the fishing-hold warning")

-- The same bag upgrade reminder must not reprint on every fish loot scan.
now = 9000
function env.GetTime()
	return now
end
local betterChest = { id = 10, name = "Better Chest", link = "|Hitem:10|h[Better Chest]|h" }
local wornChest = { id = 11, name = "Worn Chest", link = "|Hitem:11|h[Worn Chest]|h" }
eq(env.TyGearShouldAnnounceUpgradeSuggestion(betterChest, wornChest, nil, nil, 5, "Equipping."), true, "first fish-loot scan prints the Equipping reminder")
eq(env.TyGearShouldAnnounceUpgradeSuggestion(betterChest, wornChest, nil, nil, 5, "Equipping."), false, "later fish loot does not reprint the same Equipping reminder")
eq(env.TyGearShouldAnnounceUpgradeSuggestion({ name = "Better Chest" }, { name = "Worn Chest" }, nil, nil, 5, "Equipping."), false, "name-only fish-loot scan does not reprint the Equipping reminder")
eq(env.TyGearShouldAnnounceUpgradeSuggestion({ id = 12, name = "Other Chest" }, wornChest, nil, nil, 5, "Equipping."), true, "a different bag upgrade still prints immediately")

-- Unreadable GetTime must not fail open and reprint on every cast.
env.TyGearFishingHoldWarningPrintedAt = nil
env.TyGearFishingHoldWarningPrintedSession = nil
env._secret = {}
function env.GetTime()
	return env._secret
end
function env.time()
	return nil
end
resetPrints()
env.TyGearAnnounceFishingHoldWarning()
eq(#printed, 1, "first fishing-hold warning still prints when the clock is unreadable")
resetPrints()
env.TyGearAnnounceFishingHoldWarning()
env.TyGearAnnounceFishingHoldWarning()
eq(#printed, 0, "unreadable clock does not reprint the fishing-hold warning on later casts")

-- Restore a normal clock print sink so a failed assertion still shows up.
env.print = realPrint

-- The three live announce sites must still reach TyGearPrint, which owns the gate.
eq(source:find('TyGearPrint("TyGear: Fishing equipment is equipped, so better gear for that slot stays in your bags.", 1)', 1, true), nil, "live code no longer prints the fishing-hold line without TyGearPrint")
local announceCalls = 0
for _ in source:gmatch("TyGearAnnounceFishingHoldWarning%(%)") do
	announceCalls = announceCalls + 1
end
eq(announceCalls >= 4, true, "scan hold, dropped queue, and blocked equip all announce through TyGearPrint")

print("fishing_hold_warning_throttle.lua: ok")
