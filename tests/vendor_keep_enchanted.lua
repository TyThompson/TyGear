-- Vendor auto-sell keeps gear with a permanent enchant.
-- Run with: lua5.1 tests/vendor_keep_enchanted.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()

local whitesell = assert(source:match("%-%- tygear%-whitesell:begin\n(.-)\n%-%- tygear%-whitesell:end"), "white sell block missing")
local startPos = assert(source:find("\nTyGearUnsellableGreyItemIDs = {", 1, true), "vendor sell section missing")
local endPos = assert(source:find("\nlocal function TyGearRegisterBagnonJunkMarks(", startPos, true), "vendor sell section end missing")
local vendor = source:sub(startPos, endPos)

local CRUSADER = 1900
local FIERY_WRATH = 12757 -- Forever random suffix bonus ID
local DAGGER = 2092
local VEST = 14096

-- item:itemID:enchantID:gem1:gem2:gem3:gem4:suffixID:uniqueID:linkLevel:specID:mask:context:numBonusIDs[:bonusID]
local function itemLink(itemID, name, enchantID, bonusID, suffixID)
	local fields = {
		tostring(itemID), enchantID and tostring(enchantID) or "",
		"", "", "", "",
		suffixID and tostring(suffixID) or "", "",
		"60", "", "", "",
		bonusID and "1" or "",
	}
	if bonusID then fields[#fields + 1] = tostring(bonusID) end
	return "|cffffffff|Hitem:"..table.concat(fields, ":").."|h["..name.."]|h|r"
end

local items = {
	[DAGGER] = { quality = 1, price = 7, classID = 2, subclassID = 15, equipLoc = "INVTYPE_WEAPON" },
	-- Native Vest is uncommon in game; common here so the sell decision is exercised.
	[VEST] = { quality = 1, price = 325, classID = 4, subclassID = 1, equipLoc = "INVTYPE_CHEST" },
}

local bags, sold = {}, {}
local junkPlugin

local env = {
	Enum = {
		ItemClass = { Weapon = 2, Armor = 4, Profession = 19 },
		ItemWeaponSubclass = { Fishingpole = 20 },
		ItemQuality = { Poor = 0, Common = 1 },
	},
	TyGearDB = { AutoSellGreys = true, WhiteGearSellMode = "all" },
	TyGearActionQueue = {},
	TyGearEquippedItems = { [16] = {} },
	TyGearBestItems = {},
	TyGearVendorKeepListCacheIDs = {},
	TyGearCraftingToolItemIDs = {},
	TyGearCraftingToolItemIDSet = {},
	NUM_TOTAL_EQUIPPED_BAG_SLOTS = 0,
	NUM_BAG_SLOTS = 0,
	MerchantFrame = { IsShown = function() return true end },
	TyGearFrame = { RegisterEvent = function() end, UnregisterEvent = function() end },
	Baganator = { API = {
		RegisterJunkPlugin = function(_, _, callback) junkPlugin = callback end,
		RequestItemButtonsRefresh = function() end,
	} },
	wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
	GetTime = function() return 0 end,
	IsShiftKeyDown = function() return false end,
	IsEquippableItem = function() return false end,
	GetContainerNumSlots = function() return #bags end,
	TyGearQueueAction = function() end,
	TyGearPrint = function() end,
	TyGearCashToString = function(cash) return tostring(cash).."c" end,
	TyGearParseItemIDList = function() return {} end,
	TyGearIsLeftOut = function() return false end,
	TyGearIsQuestItem = function() return false, false end,
	TyGearVendorSkipKind = function() return nil end,
	TyGearLeftBumperHeld = function() return false end,
	TyGearGamepadUIEnabled = function() return false end,
	TyGearCreateFromBagAndSlot = function() return nil end,
	TyGearItemLocationFromBagAndSlot = function() return nil end,
	TyGearItemContainsText = function() return false end,
	-- A temporary weapon buff is present on the equipped weapon; selling must ignore it.
	C_Item = { GetWeaponEnchantInfo = function() return { { hasEnchant = true, enchantType = 2, enchantID = 40 } } end },
	GetWeaponEnchantInfo = function() return true, 600000, 0, 40 end,
}
env.TyGearWipeTable = env.wipe
setmetatable(env, { __index = _G })

function env.TyGearGetContainerItemInfo(_, slot)
	local link = bags[slot]
	if not link then return end
	local itemID = tonumber(link:match("item:(%d+)"))
	return 1, false, link, items[itemID].quality, itemID
end

function env.GetItemInfo(item)
	local itemID = type(item) == "number" and item or tonumber(item:match("item:(%d+)"))
	local info = items[itemID]
	return "item", nil, info.quality, 1, 1, nil, nil, 1, info.equipLoc, nil, info.price, info.classID, info.subclassID
end

function env.GetItemInfoInstant(item)
	local itemID = type(item) == "number" and item or tonumber(item:match("item:(%d+)"))
	local info = items[itemID]
	return itemID, nil, nil, info.equipLoc, nil, info.classID, info.subclassID
end

function env.UseContainerItem(_, slot)
	sold[#sold + 1] = bags[slot]
	bags[slot] = false
end

local chunk = assert(loadstring(whitesell.."\n"..vendor.."\nTyGearTestRegisterBaganator = TyGearRegisterBaganatorJunkPlugin\n"))
setfenv(chunk, env)
chunk()

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

local enchanted = itemLink(DAGGER, "Worn Dagger", CRUSADER)
local plain = itemLink(DAGGER, "Worn Dagger")
local zeroEnchant = itemLink(DAGGER, "Worn Dagger", 0)
local suffix = itemLink(VEST, "Native Vest of Fiery Wrath", nil, FIERY_WRATH)
local legacySuffix = itemLink(VEST, "Native Vest of Fiery Wrath", 0, nil, 1875)
local enchantedSuffix = itemLink(VEST, "Native Vest of Fiery Wrath", CRUSADER, FIERY_WRATH)

eq(env.TyGearHasPermanentEnchant(enchanted), true, "Crusader is a permanent enchant")
eq(env.TyGearHasPermanentEnchant(enchantedSuffix), true, "an enchant on a random-suffix item still counts")
eq(env.TyGearHasPermanentEnchant(plain), false, "an empty enchant field is not an enchant")
eq(env.TyGearHasPermanentEnchant(zeroEnchant), false, "a zero enchant ID is not an enchant")
eq(env.TyGearHasPermanentEnchant(suffix), false, "a Forever random suffix bonus ID is not an enchant")
eq(env.TyGearHasPermanentEnchant(legacySuffix), false, "a suffix ID field is not an enchant")
eq(env.TyGearHasPermanentEnchant("|cffffffff|Hitem:2092|h[Worn Dagger]|h|r"), false, "a bare item link has no enchant")
eq(env.TyGearHasPermanentEnchant("item:2092:1900"), true, "a short enchanted item string counts")
eq(env.TyGearHasPermanentEnchant(nil), false, "a missing link has no enchant")

local function sellPass(links)
	bags, sold = {}, {}
	for i, link in ipairs(links) do bags[i] = link end
	env.TyGearStartSellingGreys()
	env.TyGearSellGreysTick()
	env.TyGearSellGreysTick()
	return sold
end

local function expectSold(label)
	local result = sellPass({ enchanted, plain, zeroEnchant, suffix, legacySuffix, enchantedSuffix })
	eq(#result, 4, label..": four unenchanted items sell")
	eq(result[1], plain, label..": unenchanted dagger sells")
	eq(result[2], zeroEnchant, label..": zero-enchant dagger sells")
	eq(result[3], suffix, label..": of Fiery Wrath item sells")
	eq(result[4], legacySuffix, label..": legacy suffix item sells")
	eq(bags[1], enchanted, label..": Crusader dagger stays in the bag")
	eq(bags[6], enchantedSuffix, label..": enchanted random-suffix item stays in the bag")
end

expectSold("all common gear")
env.TyGearDB.WhiteGearSellMode = "unsuitable"
expectSold("unsuitable only")

env.TyGearDB.WhiteGearSellMode = "off"
items[DAGGER].quality, items[VEST].quality = 0, 0
expectSold("greys")
items[DAGGER].quality, items[VEST].quality = 1, 1
env.TyGearDB.WhiteGearSellMode = "all"

-- Junk marks follow the same decision.
bags = { enchanted, plain, suffix }
env.TyGearTestRegisterBaganator()
eq(junkPlugin(0, 1), false, "Baganator does not mark the Crusader dagger before a refresh")
eq(junkPlugin(0, 2), true, "Baganator marks the unenchanted dagger before a refresh")
env.TyGearRefreshVendorJunkMarks()
eq(env.TyGearIsVendorJunk(0, 1), false, "Crusader dagger is not marked as junk")
eq(env.TyGearIsVendorJunk(0, 2), true, "unenchanted dagger is marked as junk")
eq(env.TyGearIsVendorJunk(0, 3), true, "of Fiery Wrath item is marked as junk")
eq(junkPlugin(0, 1), false, "Baganator does not mark the Crusader dagger")

print("vendor_keep_enchanted: ok")
