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

env.TyGearLootPatterns = {
	"^You receive loot: (.+)$",
	"^You receive item: (.+)$",
}
function env.TyGearGetLootPatterns()
	return env.TyGearLootPatterns
end

env.C_Item = {
	GetItemInventoryTypeByID = function(link)
		if link == "gear-link" then return env.Enum.InventoryType.IndexChestType end
		if link == "junk-link" then return env.Enum.InventoryType.IndexNonEquipType end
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
eq(env.TyGearLootChatShouldRequestUpgradeScan("You receive loot: throw-link"), true, "inventory-type errors still request a scan")
eq(env.TyGearLootChatShouldRequestUpgradeScan("You receive loot: unknown-link"), true, "unknown inventory type still requests a scan")
eq(env.TyGearLootChatShouldRequestUpgradeScan("Someone won: gear-link"), true, "unmatched loot chat still requests a scan")
eq(env.TyGearLootChatShouldRequestUpgradeScan(nil), true, "nil loot payload requests a scan")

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
	local requested = env.TyGearLootClosedShouldRequestUpgradeScan()
	if requested then
		env.TyGearRequestUpgradeScan()
	end
	env.TyGearResetLootWindowScanState()
	return requested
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

-- No self-loot line means the close cannot prove the window was non-gear.
env.TyGearResetLootWindowScanState()
eq(env.TyGearLootClosedShouldRequestUpgradeScan(), true, "a loot window with no recorded self-loot keeps the backup scan")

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

eq(source:find("TyGearLootClosedShouldRequestUpgradeScan", 1, true) ~= nil, true, "LOOT_CLOSED asks whether the recorded window needs a scan")
eq(source:find("fishing gear came off: pick up the upgrades that were left in the bags", 1, true) ~= nil, true, "taking fishing gear off still has its own scan")

print("loot_upgrade_scan: ok")
