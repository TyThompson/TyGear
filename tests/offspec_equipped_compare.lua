-- Offspec rolls compare the drop with worn gear the secondary spec can use, then bags.
-- Run with: lua5.1 tests/offspec_equipped_compare.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()

local function extractFunction(name)
	local pattern = "\nfunction "..name.."("
	local startPos = source:find(pattern, 1, true)
	if not startPos then
		error("missing function "..name)
	end
	startPos = startPos + 1
	local nextFn = source:find("\nfunction ", startPos + 1, true)
	if not nextFn then
		error("unterminated function "..name)
	end
	return source:sub(startPos, nextFn - 1)
end

local CHEST = 5
local DISC_ARMOR = 0.0001
local DISC_INTELLECT = 0.26
local DISC_SPIRIT = 1
local DISC_SPELL_POWER = 0.8

local function discScore(info)
	if not info or info.empty then return 0 end
	return (info.Armor or 0) * DISC_ARMOR
		+ (info.Intellect or 0) * DISC_INTELLECT
		+ (info.Spirit or 0) * DISC_SPIRIT
		+ (info.SpellPower or 0) * DISC_SPELL_POWER
end

local env = {
	pairs = pairs,
	ipairs = ipairs,
	pcall = pcall,
	tostring = tostring,
	type = type,
	INVSLOT_FIRST_EQUIPPED = 1,
	INVSLOT_LAST_EQUIPPED = 19,
	INVSLOT_MAINHAND = 16,
	INVSLOT_OFFHAND = 17,
	INVSLOT_TABARD = 19,
	TyGearLastManagedGearSlot = 19,
	TyGearScoreCache = {},
	TyGearItemInfoByLink = {},
	TyGearEquippedParsedBySlot = {},
	TyGearEquippedItems = {},
	TyGearBestItems = {},
	TyGearBestItemsAlreadyAdded = {},
	TyGearCurrentWeighting = { Armor = DISC_ARMOR },
	weapons = "any",
}
setmetatable(env, { __index = _G })

function env.TyGearWipeTable(t)
	if type(t) ~= "table" then return t end
	for k in pairs(t) do t[k] = nil end
	return t
end

function env.TyGearIsSecondarySpecActive()
	return "Priest", "PRIEST", "Discipline", 5
end

function env.TyGearSetStatWeights()
	env.TyGearCurrentWeighting = {
		Armor = DISC_ARMOR,
		Intellect = DISC_INTELLECT,
		Spirit = DISC_SPIRIT,
		SpellPower = DISC_SPELL_POWER,
	}
end

function env.TyGearApplyWeaponsPreference()
end

function env.TyGearIsManagedGearSlot(slot)
	return slot and slot >= 1 and slot <= 19
end

function env.TyGearIs1hWorthwhile()
	return true
end

function env.TyGearIsBest2hBetterThanBestMainAndOff()
	return true
end

-- Production re-reads equipped items under the secondary weights.
function env.TyGearUpdateEquippedItems()
	env.updatedEquipped = (env.updatedEquipped or 0) + 1
	for _, data in pairs(env.TyGearEquippedItems) do
		if data and data.info and not data.info.empty then
			data.score = discScore(data.info)
		end
	end
end

function env.TyGearResetBestItemsFromEquipped()
	env.TyGearWipeTable(env.TyGearBestItems)
	env.TyGearWipeTable(env.TyGearBestItemsAlreadyAdded)
	for slot, data in pairs(env.TyGearEquippedItems) do
		env.TyGearBestItems[slot] = {
			info = data.info,
			score = data.score,
			equipped = data.equipped,
		}
	end
end

function env.TyGearConsiderItem(info, bag, slot, rollOn)
	if not info or info.empty or info.unusable then return end
	local best = env.TyGearBestItems[CHEST]
	if not best then
		best = { info = env.TyGearEmptyGearSlotInfo(), score = 0 }
		env.TyGearBestItems[CHEST] = best
	end
	local empty = (not best.info) or best.info.empty
	local currentScore = empty and 0 or (best.score or 0)
	local score = discScore(info)
	if empty or score > currentScore then
		env.TyGearBestItems[CHEST] = {
			info = info,
			score = score,
			bag = bag,
			slot = slot,
			rollOn = rollOn,
		}
		return true
	end
end

function env.TyGearScanBagsForBestItems()
	for _, item in ipairs(env.bags or {}) do
		env.TyGearConsiderItem(item, 0, 1, nil)
	end
end

local chunk = assert(loadstring(
	extractFunction("TyGearEmptyGearSlotInfo").."\n"
	..extractFunction("TyGearSeedOffspecBestItemsFromEquipped").."\n"
	..extractFunction("TyGearWouldNeedFromBestItems").."\n"
	..extractFunction("TyGearIsSecondaryBagUpgrade")
))
setfenv(chunk, env)
chunk()

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

local function truthy(actual, label)
	if not actual then
		error(label.."\n  expected a truthy value\n  actual:   "..tostring(actual))
	end
end

-- Native Vest of Fiery Wrath: 29 armor. Discipline does not parse the +6 fire line.
local fieryVest = {
	id = 14096,
	name = "Native Vest of Fiery Wrath",
	link = "item:14096:0:0:0:0:0:0:0",
	isGear = true,
	usable = 1,
	Armor = 29,
	SpellPower = 0,
}

-- Worn Shadow priest set chest Ty can use on Discipline: intellect, spirit, spell power.
local shadowChest = {
	id = 100,
	name = "Shadoweave Robe",
	isGear = true,
	usable = 1,
	Armor = 40,
	Intellect = 10,
	Spirit = 8,
	SpellPower = 12,
}

local betterBagChest = {
	id = 101,
	name = "Discipline bag chest",
	isGear = true,
	usable = 1,
	Armor = 45,
	Intellect = 14,
	Spirit = 10,
	SpellPower = 16,
}

local realUpgrade = {
	id = 102,
	name = "Real Discipline chest",
	isGear = true,
	usable = 1,
	Armor = 42,
	Intellect = 11,
	Spirit = 9,
	SpellPower = 8,
}

eq(discScore(fieryVest) > 0, true, "fiery vest still has a tiny armor score")
eq(discScore(shadowChest) > discScore(fieryVest), true, "worn shadow chest outscores the fiery vest")
eq(discScore(betterBagChest) > discScore(shadowChest), true, "bag chest outscores the worn chest")

local function wear(info)
	env.TyGearEquippedItems = {
		[CHEST] = {
			info = info or { empty = 1, name = "nothing" },
			score = discScore(info),
			equipped = 1,
		},
	}
end

-- Worn Shadow chest beats Native Vest of Fiery Wrath on a Discipline offspec roll.
wear(shadowChest)
env.bags = {}
eq(env.TyGearIsSecondaryBagUpgrade(fieryVest), nil, "worn shadow chest beats fiery vest for discipline offspec")
truthy(env.updatedEquipped and env.updatedEquipped > 0, "offspec roll re-reads equipped gear")

-- A better Discipline chest in bags still wins, so the weaker vest is not an upgrade.
wear(shadowChest)
env.bags = { betterBagChest }
eq(env.TyGearIsSecondaryBagUpgrade(fieryVest), nil, "better bag chest still blocks the fiery vest")
eq(env.TyGearIsSecondaryBagUpgrade(realUpgrade), nil, "real upgrade loses when bags already hold a better chest")

-- Empty chest and empty bags: a real upgrade is still a bag upgrade.
wear(nil)
env.bags = {}
eq(env.TyGearIsSecondaryBagUpgrade(realUpgrade), true, "empty chest and empty bags treat a real upgrade as an upgrade")

-- Empty worn chest, but a better bag chest: the drop must beat the bag piece.
wear(nil)
env.bags = { betterBagChest }
eq(env.TyGearIsSecondaryBagUpgrade(realUpgrade), nil, "empty chest still compares against a better bag chest")

-- Unusable worn gear does not block a drop the secondary spec can use.
wear({
	id = 200,
	name = "Unusable chest",
	isGear = true,
	unusable = 1,
	Armor = 80,
	Intellect = 20,
	Spirit = 20,
	SpellPower = 20,
})
env.bags = {}
eq(env.TyGearIsSecondaryBagUpgrade(realUpgrade), true, "unusable worn chest does not block a usable offspec upgrade")

-- Option text must no longer say offspec ignores equipped gear.
if source:find("against gear in your bags (not equipped gear)", 1, true) then
	error("secondary spec option still says offspec ignores equipped gear")
end
if not source:find("equipped gear that spec can use and against gear in your bags", 1, true) then
	error("secondary spec option does not say equipped gear is included")
end
if source:find("NEED bag upgrades", 1, true) then
	error("player-facing offspec text still says NEED bag upgrades")
end
if source:find("bag upgrade and nobody else is rolling", 1, true)
or source:find("bag upgrade. Waiting to see if the rest of the group greeds", 1, true) then
	error("offspec roll chat still calls the drop a bag upgrade")
end
if not source:find("offspec upgrade and nobody else is rolling", 1, true)
or not source:find("offspec upgrade. Waiting to see if the rest of the group greeds", 1, true) then
	error("offspec roll chat does not call the drop an offspec upgrade")
end

-- Do not ignore Native Vest, and do not map fire damage onto SpellPower for every spec.
local unmeasurable = assert(io.open(sourcePath.."TyGearUnmeasurableGear.lua", "r"))
local unmeasurableSource = unmeasurable:read("*a")
unmeasurable:close()
if unmeasurableSource:find("14096", 1, true) then
	error("Native Vest 14096 must not be ignored as unmeasurable")
end
if not source:find('spec=="Fire" or class=="MAGE" and spec=="None"', 1, true) then
	error("fire damage parse gate changed")
end
if source:find('ITEM_MOD_FIRE_DAMAGE_DONE = "SpellPower"', 1, true)
or source:find('ITEM_MOD_FIRE_DAMAGE_DONE_SHORT = "SpellPower"', 1, true) then
	error("fire damage must not be mapped onto SpellPower")
end
if not source:find('ITEM_MOD_FIRE_DAMAGE_DONE_SHORT = "FireDamage"', 1, true) then
	error("fire damage should map onto the FireDamage school field")
end

print("offspec_equipped_compare: ok")
