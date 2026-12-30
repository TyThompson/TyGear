-- Run from the repository root: lua5.1 tests/bag_scan_performance.lua
-- Time the actual bag walk and warm item reads, not scoring or tooltip parsing.
local handle = assert(io.open("TyGear.lua", "r"))
local source = handle:read("*a"):gsub("\r\n", "\n")
handle:close()

local function fn(name)
	local body = source:match("(function "..name.."%b().-\nend)\n")
	assert(body, name.." missing")
	return body
end

local env = setmetatable({
	IS_WOW_FOREVER = true,
	Enum = { ItemClass = { Container = 1, Weapon = 2, Armor = 4, Miscellaneous = 15 } },
	TyGearItemInfoByLink = {},
	TyGearScratchItemInfo = {},
	TyGearGetLastBagToScan = function() return 4 end,
	GetContainerNumSlots = function() return 20 end,
	TyGearReagentBagSlot = 35,
	TyGearRefreshReagentBagSlot = function() end,
	TyGearIsItemIgnored = function(info) return info.id == 2 end,
	TyGearAllValidGearSlotsProtected = function() return false end,
}, { __index = _G })

local chunk = assert(loadstring(table.concat({
	fn("TyGearWipeTable"),
	fn("TyGearCreateFromBagAndSlot"),
	assert(source:match("(function TyGearCopyItemInfoInto.-)\nfunction TyGearInvalidatePerformanceCaches")),
	assert(source:match("(local REAGENT_BAG_SUBCLASS_ID.-)\nfunction TyGearIsManagedGearSlot")),
	fn("TyGearAssignReagentBagSlots"),
	fn("TyGearIsFishingPole"),
	fn("TyGearIsHoldableOffHand"),
	fn("TyGearItemIdentity"),
	fn("TyGearFillItemLink"),
	fn("TyGearItemTeachesMount"),
	fn("TyGearApplyManualRollFlags"),
	fn("TyGearWalkBagGear"),
	assert(source:match("(TyGearSchoolDamageLines = %b{})"), "TyGearSchoolDamageLines missing"),
	fn("TyGearSchoolDamageFoldsIntoSpellPower"),
	fn("TyGearReadSchoolDamageLine"),
	fn("TyGearReadItemInfo"),
}, "\n")))
setfenv(chunk, env)
chunk()

-- Each bag has six armor pieces, two special bags with no inventory type,
-- ten non-gear items and two empty slots. Copies share links, not locations.
local items = {}
for slot = 1, 18 do
	local item = {
		id = slot, name = "Item "..slot, link = "item:"..slot,
		classID = slot <= 6 and 4 or 7, subclassID = 0,
		invType = slot <= 6 and 5 or 0, validGearSlots = { 5 },
		isGear = slot <= 8, Strength = slot, rarity = 2,
	}
	if slot == 7 then item.classID, item.equipLoc = 1, "INVTYPE_REAGENTBAG" end
	if slot == 8 then item.classID, item.subclassID = 1, 3 end
	items[slot] = item
	if item.isGear then env.TyGearCacheStoreItemInfo(item) end
end

local ids, types, identities, names, qualities = 0, 0, 0, 0, 0
function env.GetContainerItemID(bag, slot)
	ids = ids + 1
	return items[slot] and items[slot].id
end
function env.GetContainerItemLink(bag, slot) return items[slot].link end
function env.GetItemInfoInstant(id)
	identities = identities + 1
	local item = items[id]
	return id, nil, nil, item.equipLoc, nil, item.classID, item.subclassID
end
env.C_Item = {}
function env.C_Item.GetItemInventoryTypeByID(id)
	types = types + 1
	return items[id].invType
end
function env.C_Item.GetItemNameByID(id)
	names = names + 1
	return items[id].name
end
function env.C_Item.IsBound(location) return location.bag == 0 end

local item = {}
function item:GetItemQuality() qualities = qualities + 1; return 2 end
function item:GetItemQualityColor() return "green" end
function item:GetItemGUID() return self.bag * 20 + self.slot end
function item:HasItemLocation() return true end
function item:GetItemLocation() return self end
function item:IsValid() return true end
function item:HasAnyLocation() return true end
local mt = { __index = item }
env.Item = {}
function env.Item:CreateFromBagAndSlot(bag, slot)
	return setmetatable({ bag = bag, slot = slot }, mt)
end

-- Report timing even on older revisions that exceed the call budgets below.
local function visit() end
local samples = {}
for i = 1, 5 do
	collectgarbage("collect")
	local start = os.clock()
	for n = 1, 500 do env.TyGearWalkBagGear(visit) end
	samples[i] = (os.clock() - start) * 1000000 / 500
end
table.sort(samples)
print(("100-slot warm scan: %.1f us (median of 5 batches of 500)"):format(samples[3]))

ids, types, identities, names, qualities = 0, 0, 0, 0, 0
local visited = 0
env.TyGearWalkBagGear(function(info, bag, slot)
	assert(bag == math.floor(visited / 8) and slot == 1 + visited % 8)
	assert(info.Strength == slot and info.guid == bag * 20 + slot)
	assert((info.soulbound == 1) == (bag == 0))
	assert((info.ignored == 1) == (slot == 2))
	if slot == 7 then assert(info.validGearSlots[1] == 35) end
	visited = visited + 1
end)
assert(visited == 40)
print(("Calls per scan: IDs %d, inventory types %d, identities %d, names %d, qualities %d")
	:format(ids, types, identities, names, qualities))

-- Use call budgets rather than a machine-dependent timing threshold.
assert(ids <= 100 and types <= 90, "expected at most one ID and inventory type per slot")
assert(identities <= 60, "only items with no inventory type need a class lookup")
assert(names == 0 and qualities == 0, "warm scans should not fetch names or quality")

-- Reads outside a scan don't supply an ID and must not share the scratch buffer.
local first = env.TyGearReadItemInfo(nil, nil, 0, 1)
local second = env.TyGearReadItemInfo(nil, nil, 1, 1)
assert(first.guid == 1 and second.guid == 21 and first.validGearSlots ~= second.validGearSlots)
local uncached = env.TyGearReadItemInfo(nil, nil, 0, 9)
assert(uncached.id == 9 and uncached.name == "Item 9" and not uncached.isGear)
