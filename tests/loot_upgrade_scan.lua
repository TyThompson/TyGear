-- Loot → upgrade-scan trigger: out-of-combat queues immediately; combat defers until regen.
-- CHAT_MSG_LOOT classification must not drop gear scans when inventory type is unknown.
-- Run with: lua5.1 tests/loot_upgrade_scan.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()

local block = assert(source:match("%-%- tygear%-loot%-upgrade%-scan:begin\n(.-)\n%-%- tygear%-loot%-upgrade%-scan:end"), "loot upgrade scan block missing")

local env = {
	type = type,
	string = string,
	ipairs = ipairs,
	pairs = pairs,
	pcall = pcall,
	tostring = tostring,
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

env.TyGearActionQueue = {}
env.GetTime = function() return 100 end
env.UnitAffectingCombat = function() return env._inCombat end
env.UnitIsDeadOrGhost = function() return env._dead end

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

-- Build patterns the same way TyGearGetLootPatterns does from Forever's strings.
local function lootPattern(fmt)
	return (fmt:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)"):gsub("^", "^"))
end
env.TyGearLootPatterns = {
	lootPattern("You receive loot: %sx%d"),
	lootPattern("You receive item: %sx%d"),
	lootPattern("You receive loot: %s"),
	lootPattern("You receive item: %s"),
}
function env.TyGearGetLootPatterns()
	return env.TyGearLootPatterns
end

local function fishLink(link)
	if type(link) ~= "string" then return false end
	return link == "junk-link"
		or link:find("Raw Rockscale Cod", 1, true) ~= nil
		or link:find("Oily Blackmouth", 1, true) ~= nil
		or link:find("item:6362", 1, true) ~= nil
		or link:find("item:6358", 1, true) ~= nil
end

env.C_Item = {
	GetItemInventoryTypeByID = function(link)
		if link == "gear-link" then return env.Enum.InventoryType.IndexChestType end
		if fishLink(link) or link == "food-link" or link == "reagent-link" then
			return env.Enum.InventoryType.IndexNonEquipType
		end
		if link == "throw-link" then error("inventory type unavailable") end
		return nil
	end,
}

local chunk = assert(loadstring(block))
setfenv(chunk, env)
chunk()

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

-- Classification
eq(env.TyGearLootChatShouldRequestUpgradeScan("secret-message"), true, "secret loot chat always requests a scan")
eq(env.TyGearLootChatShouldRequestUpgradeScan("You receive loot: gear-link"), true, "gear loot requests a scan")
eq(env.TyGearLootChatShouldRequestUpgradeScan("You receive loot: junk-link"), false, "known non-gear loot skips the upgrade scan")

-- Screenshot chat. There is no period after the item.
local rockscaleChat = "You receive loot: [Raw Rockscale Cod]"
local rockscaleLinkChat = "You receive loot: |cffffffff|Hitem:6362|h[Raw Rockscale Cod]|h|r"
local blackmouthChat = "You receive loot: |cffffffff|Hitem:6358|h[Oily Blackmouth]|h|r"
eq(env.TyGearLootChatShouldRequestUpgradeScan(rockscaleChat), false, "screenshot Rockscale Cod line classifies as known non-gear")
eq(env.TyGearLootChatShouldRequestUpgradeScan(rockscaleLinkChat), false, "Rockscale Cod link classifies as known non-gear")
eq(env.TyGearLootChatShouldRequestUpgradeScan(blackmouthChat), false, "Oily Blackmouth link classifies as known non-gear")
eq(env.TyGearLootChatShouldRequestUpgradeScan("You receive loot: throw-link"), true, "inventory-type errors still request a scan")
eq(env.TyGearLootChatShouldRequestUpgradeScan("You receive loot: unknown-link"), true, "unknown inventory type still requests a scan")
eq(env.TyGearLootChatShouldRequestUpgradeScan("Someone won: gear-link"), true, "unmatched loot chat still requests a scan")
eq(env.TyGearLootChatShouldRequestUpgradeScan(nil), true, "nil loot payload requests a scan")
eq(env.TyGearLootChatShouldRequestUpgradeScan("You receive loot: food-link"), false, "known food loot skips the upgrade scan")
eq(env.TyGearLootChatShouldRequestUpgradeScan("You receive loot: reagent-link"), false, "known reagent loot skips the upgrade scan")
eq(env.TyGearLootChatShouldRequestUpgradeScan("Bob receives loot: gear-link"), false, "another player's gear loot does not scan")
eq(env.TyGearLootChatShouldRequestUpgradeScan("Bob receives loot: junk-link"), false, "another player's non-gear loot does not scan")
eq(env.TyGearLootChatIsOtherPlayerLoot("Bob receives loot: gear-link"), true, "other-player loot chat is recognized")
eq(env.TyGearLootChatIsOtherPlayerLoot("You receive loot: gear-link"), false, "self loot is not treated as another player's")

-- Out of combat: queue immediately
env._inCombat = false
env._dead = false
dirty, queued = 0, 0
env.TyGearPendingUpgradeScan = nil
eq(env.TyGearRequestUpgradeScan(), "queued", "out of combat queues a scan")
eq(queued, 1, "out of combat calls TyGearQueueScan")
eq(dirty >= 1, true, "out of combat marks BestItems dirty")
eq(env.TyGearPendingUpgradeScan, nil, "out of combat clears pending flag")

-- In combat: defer
env._inCombat = true
dirty, queued = 0, 0
eq(env.TyGearRequestUpgradeScan(), "deferred", "in combat defers the scan")
eq(queued, 0, "in combat does not queue yet")
eq(env.TyGearPendingUpgradeScan, true, "in combat sets pending flag")

-- Still in combat: flush is a no-op
eq(env.TyGearFlushPendingUpgradeScan(), nil, "flush while in combat stays pending")
eq(queued, 0, "flush while in combat does not queue")
eq(env.TyGearPendingUpgradeScan, true, "pending survives in-combat flush")

-- Combat ends: flush queues
env._inCombat = false
eq(env.TyGearFlushPendingUpgradeScan(), true, "regen flushes the pending scan")
eq(queued, 1, "regen queues TyGearQueueScan")
eq(env.TyGearPendingUpgradeScan, nil, "regen clears pending flag")

-- Dead/ghost also defers
env._dead = true
dirty, queued = 0, 0
eq(env.TyGearRequestUpgradeScan(), "deferred", "dead/ghost defers the scan")
eq(queued, 0, "dead/ghost does not queue yet")
env._dead = false
env._inCombat = false

local function closeLootWindow()
	local result = env.TyGearHandleLootClosed()
	if result == "wait" then
		-- The test decides later whether the loot line arrived.
		return true
	end
	return result == "scan"
end

-- Fish-only loot: every self-loot line is known non-gear, so close skips the full scan.
env.TyGearResetLootWindowScanState()
dirty, queued = 0, 0
env.TyGearRecordLootWindowChat("You receive loot: junk-link")
eq(env.TyGearLootChatShouldRequestUpgradeScan("You receive loot: junk-link"), false, "fish-only chat still classifies as non-gear")
eq(closeLootWindow(), false, "fish-only loot window skips the close scan")
eq(queued, 0, "fish-only close does not queue TyGearQueueScan")

-- Mixed loot: one gear line keeps the close scan.
env.TyGearResetLootWindowScanState()
dirty, queued = 0, 0
env.TyGearRecordLootWindowChat("You receive loot: junk-link")
env.TyGearRecordLootWindowChat("You receive loot: gear-link")
eq(closeLootWindow(), true, "mixed gear and non-gear loot still requests the close scan")
eq(queued, 1, "mixed loot close queues TyGearQueueScan")

-- An unreadable loot line keeps the backup scan even if a fish line was also seen.
env.TyGearResetLootWindowScanState()
dirty, queued = 0, 0
env.TyGearRecordLootWindowChat("You receive loot: junk-link")
env.TyGearRecordLootWindowChat("secret-message")
eq(closeLootWindow(), true, "secret loot chat keeps the backup close scan")
eq(queued, 1, "unreadable loot line queues TyGearQueueScan")

env.TyGearResetLootWindowScanState()
dirty, queued = 0, 0
env.TyGearRecordLootWindowChat("You receive loot: unknown-link")
eq(closeLootWindow(), true, "missing inventory type keeps the backup close scan")

env.TyGearResetLootWindowScanState()
dirty, queued = 0, 0
env.TyGearRecordLootWindowChat("Someone won: gear-link")
eq(closeLootWindow(), true, "unmatched loot chat keeps the backup close scan")

-- Close can fire before the fish line. Waiting is not itself a scan; a missing line still is.
env.TyGearResetLootWindowScanState()
dirty, queued = 0, 0
eq(env.TyGearHandleLootClosed(), "wait", "close before the Rockscale Cod line waits for chat")
eq(queued, 0, "close before the fish line does not scan yet")
eq(env.TyGearHandleLootChat(rockscaleLinkChat), "skip", "Rockscale Cod line after close skips the scan")
eq(queued, 0, "fish-only chat after close does not queue TyGearQueueScan")

env.TyGearResetLootWindowScanState()
dirty, queued = 0, 0
eq(env.TyGearHandleLootClosed(), "wait", "close with no loot line waits")
eq(env.TyGearLootCloseChatTimedOut(), "scan", "a missing loot line still runs the backup scan")
eq(queued, 1, "missing loot line queues TyGearQueueScan")

env.TyGearResetLootWindowScanState()
dirty, queued = 0, 0
eq(env.TyGearHandleLootClosed(), "wait", "close before an unclear line waits")
eq(env.TyGearHandleLootChat("secret-message"), "scan", "unclear chat after close keeps the backup scan")
eq(queued, 1, "unclear chat after close queues TyGearQueueScan")

-- Slots read on open let close skip even when chat has not arrived.
local codLink = "|cffffffff|Hitem:6362|h[Raw Rockscale Cod]|h|r"
env.GetNumLootItems = function() return 1 end
env.GetLootSlotLink = function() return codLink end
env.TyGearBeginLootWindow()
dirty, queued = 0, 0
eq(env.TyGearHandleLootClosed(), "skip", "fish loot slot recorded on open skips the close scan")
eq(queued, 0, "recorded fish slot does not queue TyGearQueueScan")
eq(env.TyGearHandleLootChat(rockscaleLinkChat), "skip", "late Rockscale Cod chat does not scan after a fish-only close")
eq(queued, 0, "late fish chat does not queue TyGearQueueScan")
env.GetNumLootItems = nil
env.GetLootSlotLink = nil

-- Inventory type can be missing before the item is cached. An empty equip location is still non-gear.
env.GetItemInfoInstant = function(link)
	if fishLink(link) or link == "uncached-fish" then
		return 6362, "Tradeskill", "Cooking", "", 1, 7, 0
	end
end
eq(env.TyGearLootChatShouldRequestUpgradeScan("You receive loot: uncached-fish"), false, "empty equip location classifies uncached fish as non-gear")
env.GetItemInfoInstant = nil
eq(env.TyGearLootChatShouldRequestUpgradeScan("You receive loot: unknown-link"), true, "unknown inventory type still requests a scan")

-- No self-loot line means the close cannot prove the window was non-gear.
env.TyGearResetLootWindowScanState()
eq(env.TyGearLootClosedShouldRequestUpgradeScan(), true, "a loot window with no recorded self-loot keeps the backup scan")

-- Another player's loot during a waiting close must not stand in for the self-loot line.
env.TyGearResetLootWindowScanState()
dirty, queued = 0, 0
eq(env.TyGearHandleLootClosed(), "wait", "close with no self-loot line waits")
eq(env.TyGearHandleLootChat("Bob receives loot: gear-link"), "wait", "other-player loot does not finish a waiting close")
eq(queued, 0, "other-player loot does not queue TyGearQueueScan")
eq(env.TyGearHandleLootChat(rockscaleLinkChat), "skip", "the later fish line still skips the scan")
eq(queued, 0, "fish chat after other-player loot does not queue TyGearQueueScan")

env.TyGearResetLootWindowScanState()
dirty, queued = 0, 0
eq(env.TyGearHandleLootChat("Bob receives loot: gear-link"), "skip", "other-player loot outside a waiting close does not scan")
eq(queued, 0, "other-player loot chat does not queue TyGearQueueScan")

-- A gear scan already queued stays queued when a later fish-only close skips.
env.TyGearResetLootWindowScanState()
dirty, queued = 0, 0
env.TyGearRecordLootWindowChat("You receive loot: gear-link")
env.TyGearRequestUpgradeScan()
eq(queued, 1, "gear chat queues a scan before the window closes")
env.TyGearResetLootWindowScanState()
env.TyGearRecordLootWindowChat("You receive loot: junk-link")
eq(closeLootWindow(), false, "later fish-only window skips its own close scan")
eq(queued, 1, "skipping the fish-only close leaves the earlier gear scan queued")

eq(source:find("TyGearHandleLootClosed", 1, true) ~= nil, true, "LOOT_CLOSED waits when the fish line has not arrived")
eq(source:find("TyGearHandleLootChat", 1, true) ~= nil, true, "CHAT_MSG_LOOT finishes a close that was waiting for the fish line")
eq(source:find("fishing gear came off: pick up the upgrades that were left in the bags", 1, true) ~= nil, true, "taking fishing gear off still has its own scan")
eq(source:find("TyGearBeginMerchantSession", 1, true) ~= nil, true, "MERCHANT_SHOW starts a merchant session")
eq(source:find("TyGearHandleMerchantClosed", 1, true) ~= nil, true, "MERCHANT_CLOSED waits before deciding whether to scan")
eq(source:find('event == "MERCHANT_CLOSED" or event == "PLAYER_LEVEL_UP"', 1, true) == nil, true, "level-up no longer shares the merchant close scan")

print("loot_upgrade_scan: ok")
