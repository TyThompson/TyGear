-- Mounts, recipes, trinkets, and junk stay manual. Gear still rolls.
-- Run with: lua5.1 tests/manual_loot_rolls.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()

local classify = assert(source:match("%-%- tygear%-manual%-roll%-item:begin\n(.-)\n%-%- tygear%-manual%-roll%-item:end"), "manual-roll block missing")
local sanity = assert(source:match("%-%- tygear%-roll%-sanity:begin\n(.-)\n%-%- tygear%-roll%-sanity:end"), "roll-sanity block missing")
local preview = assert(source:match("\n(function TyGearPreviewRollDecision%(info, extras%)\n.-\nend)\n"), "TyGearPreviewRollDecision missing")
local autoRoll = assert(source:match("\n(function TyGearAutoRollEnabledForItem%(rollItemInfo, db%)\n.-\nend)\n"), "TyGearAutoRollEnabledForItem missing")

local env = {
	type = type,
	string = string,
	tonumber = tonumber,
	tostring = tostring,
	ipairs = ipairs,
	pairs = pairs,
	math = math,
	select = select,
	pcall = pcall,
	Enum = {
		ItemClass = { Recipe = 9, Miscellaneous = 15, Armor = 4, Weapon = 2 },
		ItemMiscellaneousSubclass = { Junk = 0, Mount = 5 },
		InventoryType = { IndexTrinketType = 12, IndexChestType = 5 },
	},
	L = setmetatable({}, { __index = function(_, key) return key end }),
	GREEN_FONT_COLOR_CODE = "|cff00ff00",
	RED_FONT_COLOR_CODE = "|cffff2020",
	FONT_COLOR_CODE_CLOSE = "|r",
	TyGearDB = {
		GreenRollMode = "evaluate",
		AutoRollOnBoPBlues = true,
		RollOnNonGearLoot = true,
	},
	TyGearCurrentWeighting = { Strength = 1 },
	TyGearIsOnNeedList = function() return false end,
	TyGearIsOnGreedList = function() return false end,
	TyGearAllValidGearSlotsProtected = function() return false end,
	TyGearShouldAlwaysNeedByRollMode = function() return false end,
	TyGearShouldLeaveNonUpgradeByRollMode = function() return false end,
	TyGearIsItemIgnored = function() return false end,
	GetItemCount = function() return 0 end,
	C_MountJournal = {
		GetMountFromItem = function(itemID)
			if itemID == 5874 then return 17 end
		end,
	},
}
setmetatable(env, { __index = _G })

local chunk = assert(loadstring(classify.."\n"..sanity.."\n"..preview.."\n"..autoRoll))
setfenv(chunk, env)
chunk()

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

local function decide(info)
	env.TyGearApplyManualRollFlags(info)
	return env.TyGearPreviewRollDecision(info)
end

-- Rare mount classed as Miscellaneous / Mount.
local mount = {
	id = 13335,
	link = "item:13335",
	classID = 15,
	subclassID = 5,
	invType = 0,
	rarity = 3,
	bop = 1,
	isGear = nil,
}
eq(env.TyGearApplyManualRollFlags(mount), true, "mount subclass is a manual-roll item")
eq(mount.isMount, 1, "mount subclass sets isMount")
eq(mount.isGear, nil, "mount is not treated as gear")
local mountRoll = env.TyGearPreviewRollDecision(mount)
eq(mountRoll.rollType, nil, "mount does not choose NEED or GREED")
eq(mountRoll.willRoll, false, "mount does not auto-roll")
eq(mountRoll.reason, "mount", "mount reason")
eq(env.TyGearAutoRollEnabledForItem(mount, env.TyGearDB), false, "blue mount rolling stays off")

-- Forever also classes some mounts as Junk. The mount journal still identifies them.
local junkMount = {
	id = 5874,
	link = "item:5874",
	classID = 15,
	subclassID = 0,
	invType = 0,
	rarity = 1,
}
eq(env.TyGearApplyManualRollFlags(junkMount), true, "junk-classed mount is a manual-roll item")
eq(junkMount.isMount, 1, "mount journal marks a junk-classed mount")
eq(junkMount.isJunk, nil, "junk-classed mount is not plain junk")
eq(env.TyGearPreviewRollDecision(junkMount).willRoll, false, "junk-classed mount does not auto-roll")

-- Crafting recipe, including a missing item object so link fill cannot error.
local recipe = {
	id = 12825,
	classID = 9,
	subclassID = 4,
	invType = 0,
	rarity = 2,
	item = nil,
}
local recipeOk, recipeErr = pcall(function()
	env.TyGearApplyManualRollFlags(recipe)
	env.TyGearFillItemLink(recipe)
end)
eq(recipeOk, true, "recipe skip does not error when the item object is missing: "..tostring(recipeErr))
eq(recipe.isPattern, 1, "recipe class sets isPattern")
local recipeRoll = env.TyGearPreviewRollDecision(recipe)
eq(recipeRoll.rollType, nil, "recipe does not choose NEED or GREED")
eq(recipeRoll.willRoll, false, "recipe does not auto-roll")
eq(recipeRoll.reason, "pattern", "recipe reason")

-- Equipment trinket with a scored stat still stays a manual roll.
local trinket = {
	id = 13965,
	link = "item:13965",
	classID = 4,
	subclassID = 0,
	invType = 12,
	equipLoc = "INVTYPE_TRINKET",
	isGear = 1,
	rarity = 3,
	bop = 1,
	Crit = 1,
}
eq(env.TyGearApplyManualRollFlags(trinket), false, "trinket stays in the gear read")
eq(trinket.isTrinket, 1, "trinket inventory type sets isTrinket")
eq(trinket.isGear, 1, "trinket remains gear for scoring")
local considerCalls = 0
env.TyGearConsiderAllItems = function()
	considerCalls = considerCalls + 1
	return true
end
local trinketRoll = env.TyGearPreviewRollDecision(trinket)
eq(considerCalls, 0, "trinket roll does not score an upgrade")
eq(trinketRoll.rollType, nil, "trinket does not choose NEED or GREED")
eq(trinketRoll.willRoll, false, "stat trinket does not auto-roll")
eq(trinketRoll.reason, "trinket", "trinket reason")
eq(env.TyGearAutoRollEnabledForItem(trinket, env.TyGearDB), false, "trinket rolling stays off")

-- Junk with no gear stats stays manual even when non-gear greed is on.
local junk = {
	id = 11939,
	link = "item:11939",
	classID = 15,
	subclassID = 0,
	invType = 0,
	rarity = 0,
}
eq(env.TyGearApplyManualRollFlags(junk), true, "junk subclass is a manual-roll item")
eq(junk.isJunk, 1, "junk subclass sets isJunk")
eq(env.TyGearPreviewRollDecision(junk).willRoll, false, "junk does not auto-roll")

-- Chest armor is still scored and rolled.
considerCalls = 0
local chest = {
	id = 12631,
	link = "item:12631",
	classID = 4,
	subclassID = 4,
	invType = 5,
	equipLoc = "INVTYPE_CHEST",
	isGear = 1,
	rarity = 3,
	bop = 1,
	Strength = 10,
}
eq(env.TyGearApplyManualRollFlags(chest), false, "chest is not a manual-roll skip")
eq(chest.isTrinket, nil, "chest is not a trinket")
local chestRoll = decide(chest)
eq(considerCalls, 1, "gear still scores the upgrade")
eq(chestRoll.rollType, 1, "gear upgrade still NEEDs")
eq(chestRoll.willRoll, true, "gear upgrade still auto-rolls")
eq(chestRoll.reason, "upgrade", "gear upgrade reason")

print("manual loot rolls: ok")
