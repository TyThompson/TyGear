-- Merchant close scans only when gear was bought or the purchase stayed unclear.
-- Known non-gear buys, sell-only visits, and unchanged bags skip the upgrade scan.
-- Run with: lua5.1 tests/merchant_upgrade_scan.lua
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
	tonumber = tonumber,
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
env.NUM_BAG_SLOTS = 0

local dirty = 0
function env.TyGearMarkBestItemsDirty()
	dirty = dirty + 1
end

local queued = 0
function env.TyGearQueueScan()
	queued = queued + 1
end

function env.TyGearIsSecret(value)
	return value == "secret-link" or value == "secret-count"
end

function env.TyGearCallItemAPI(func, ...)
	local ok, value = pcall(func, ...)
	if not ok then return nil end
	return value
end

env.C_Item = {
	GetItemInventoryTypeByID = function(link)
		if link == "gear-link" or link == 19019 then return env.Enum.InventoryType.IndexChestType end
		if link == "food-link" or link == "reagent-link" or link == "fish-link" or link == 117 then
			return env.Enum.InventoryType.IndexNonEquipType
		end
		if link == "throw-link" then error("inventory type unavailable") end
		return nil
	end,
}

local bags = {
	[0] = {},
}

function env.GetContainerNumSlots(bag)
	local slots = bags[bag]
	if not slots then return 0 end
	return slots.n or 4
end

function env.GetContainerItemLink(bag, slot)
	local slots = bags[bag]
	local item = slots and slots[slot]
	if item then return item.link end
end

function env.GetContainerItemID(bag, slot)
	local slots = bags[bag]
	local item = slots and slots[slot]
	if item then return item.id end
end

function env.TyGearGetContainerItemInfo(bag, slot)
	local slots = bags[bag]
	local item = slots and slots[slot]
	if item then return item.count or 1 end
end

local function setBag(slot, link, id, count)
	bags[0][slot] = link and { link = link, id = id, count = count or 1 } or nil
end

local chunk = assert(loadstring(block))
setfenv(chunk, env)
chunk()

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

local function openMerchant()
	dirty, queued = 0, 0
	env._inCombat = false
	env._dead = false
	env.TyGearBeginMerchantSession()
end

local function closeMerchant()
	eq(env.TyGearHandleMerchantClosed(), "wait", "merchant close waits for bags to settle")
	return env.TyGearFinishMerchantClose()
end

-- Sell-only visit: bags lose an item, nothing new arrives.
setBag(1, "food-link", 117, 2)
openMerchant()
setBag(1, nil)
eq(closeMerchant(), "skip", "closing a merchant after only selling skips the scan")
eq(queued, 0, "sell-only close does not queue TyGearQueueScan")

-- Buying food is known non-gear.
setBag(1, nil)
openMerchant()
setBag(1, "food-link", 117, 5)
eq(closeMerchant(), "skip", "buying food skips the upgrade scan")
eq(queued, 0, "food purchase does not queue TyGearQueueScan")

-- Buying a reagent is known non-gear.
setBag(1, nil)
openMerchant()
setBag(1, "reagent-link", 2589, 20)
eq(closeMerchant(), "skip", "buying a reagent skips the upgrade scan")
eq(queued, 0, "reagent purchase does not queue TyGearQueueScan")

-- Buying gear still scans.
setBag(1, nil)
openMerchant()
setBag(1, "gear-link", 19019, 1)
eq(closeMerchant(), "scan", "buying gear requests the upgrade scan")
eq(queued, 1, "gear purchase queues TyGearQueueScan")

-- An unclear new item still scans.
setBag(1, nil)
openMerchant()
setBag(1, "unknown-link", 999, 1)
eq(closeMerchant(), "scan", "an unclear purchase still requests the upgrade scan")
eq(queued, 1, "unclear purchase queues TyGearQueueScan")

-- A secret bag link is unclear and keeps the scan.
setBag(1, nil)
openMerchant()
setBag(1, "secret-link", 1, 1)
eq(closeMerchant(), "scan", "a secret purchased link still requests the upgrade scan")

-- Hooked buy of gear scans even if the bag snapshot has not changed yet.
setBag(1, nil)
openMerchant()
env.TyGearRecordMerchantPurchase("gear-link")
eq(closeMerchant(), "scan", "a recorded gear buy requests the scan before bags change")
eq(queued, 1, "recorded gear buy queues TyGearQueueScan")

-- Hooked buy of food skips when bags only gained that food.
setBag(1, nil)
openMerchant()
env.TyGearRecordMerchantPurchase("food-link")
setBag(1, "food-link", 117, 1)
eq(closeMerchant(), "skip", "a recorded food buy skips the scan")
eq(queued, 0, "recorded food buy does not queue TyGearQueueScan")

-- Missing bag APIs keep the scan.
env.GetContainerNumSlots = nil
env.GetContainerItemLink = nil
env.GetContainerItemID = nil
env.C_Container = nil
openMerchant()
eq(closeMerchant(), "scan", "missing bag APIs keep the merchant close scan")
eq(queued, 1, "missing bag APIs queue TyGearQueueScan")

-- Combat still defers a gear purchase scan.
env.GetContainerNumSlots = function(bag)
	local slots = bags[bag]
	if not slots then return 0 end
	return slots.n or 4
end
env.GetContainerItemLink = function(bag, slot)
	local slots = bags[bag]
	local item = slots and slots[slot]
	if item then return item.link end
end
env.GetContainerItemID = function(bag, slot)
	local slots = bags[bag]
	local item = slots and slots[slot]
	if item then return item.id end
end
setBag(1, nil)
openMerchant()
env._inCombat = true
setBag(1, "gear-link", 19019, 1)
eq(env.TyGearHandleMerchantClosed(), "wait", "combat merchant close still waits")
eq(env.TyGearFinishMerchantClose(), "scan", "combat gear purchase still requests a scan")
eq(queued, 0, "combat does not queue the merchant scan yet")
eq(env.TyGearPendingUpgradeScan, true, "combat merchant gear buy sets the pending scan")
env._inCombat = false
eq(env.TyGearFlushPendingUpgradeScan(), true, "regen flushes the merchant gear scan")
eq(queued, 1, "regen queues the deferred merchant scan")

eq(source:find("BuyMerchantItem", 1, true) ~= nil, true, "merchant buys are observed through BuyMerchantItem when it exists")
eq(source:find("BuybackItem", 1, true) ~= nil, true, "buyback is observed through BuybackItem when it exists")
eq(source:find("type(GetNumLootItems) ~= \"function\" or type(GetLootSlotLink) ~= \"function\"", 1, true) ~= nil, true, "loot slot APIs stay type-checked")

print("merchant_upgrade_scan: ok")
