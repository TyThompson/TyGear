-- Item mixin constructors must no-op unless args are valid (CreateFromItemLink needs a string).
-- Run with: lua5.1 tests/create_from_item_link.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()
local body = assert(source:match("%-%- tygear%-item%-create:begin\n(.-)\n%-%- tygear%-item%-create:end"), "item-create block missing")

local env = {
	type = type,
	tonumber = tonumber,
}
setmetatable(env, { __index = _G })
local chunk = assert(loadstring(body))
setfenv(chunk, env)
chunk()

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

local function blizzardCreateFromItemLink(_, itemLink)
	if type(itemLink) ~= "string" then
		error("Usage: Item:CreateFromItemLink(itemLinkString)", 2)
	end
	return { kind = "link", link = itemLink }
end

local function blizzardCreateFromItemID(_, itemID)
	if type(itemID) ~= "number" then
		error("Usage: Item:CreateFromItemID(itemID)", 2)
	end
	return { kind = "id", id = itemID }
end

local function blizzardCreateFromBagAndSlot(_, bag, slot)
	if type(bag) ~= "number" or type(slot) ~= "number" then
		error("Usage: Item:CreateFromBagAndSlot(bagID, slotIndex)", 2)
	end
	return { kind = "bag", bag = bag, slot = slot }
end

local function blizzardCreateFromEquipmentSlot(_, inventoryID)
	if type(inventoryID) ~= "number" then
		error("Usage: Item:CreateFromEquipmentSlot(equipmentSlotIndex)", 2)
	end
	return { kind = "equip", slot = inventoryID }
end

local function blizzardCreateFromItemLocation(_, location)
	if type(location) ~= "table" then
		error("Usage: Item:CreateFromItemLocation(itemLocation)", 2)
	end
	return { kind = "location", location = location }
end

env.Item = {
	CreateFromItemLink = blizzardCreateFromItemLink,
	CreateFromItemID = blizzardCreateFromItemID,
	CreateFromBagAndSlot = blizzardCreateFromBagAndSlot,
	CreateFromEquipmentSlot = blizzardCreateFromEquipmentSlot,
	CreateFromItemLocation = blizzardCreateFromItemLocation,
}
env.ItemLocation = {
	CreateFromBagAndSlot = function(_, bag, slot)
		if type(bag) ~= "number" or type(slot) ~= "number" then
			error("Usage: ItemLocation:CreateFromBagAndSlot(bagID, slotIndex)", 2)
		end
		return { bag = bag, slot = slot }
	end,
}
env.PlayerLocation = {
	CreateFromUnit = function(_, unit)
		if type(unit) ~= "string" then
			error("Usage: PlayerLocation:CreateFromUnit(unit)", 2)
		end
		return { unit = unit }
	end,
}

eq(env.TyGearItemLinkString(nil), nil, "nil link is rejected")
eq(env.TyGearItemLinkString(""), nil, "empty link is rejected")
eq(env.TyGearItemLinkString(19019), nil, "numeric link is rejected")
eq(env.TyGearItemLinkString({}), nil, "table link is rejected")
eq(env.TyGearItemLinkString("item:19019"), "item:19019", "plain item colon form is kept")
eq(env.TyGearItemLinkString("|Hitem:19019|h[Thunderfury]|h"), "|Hitem:19019|h[Thunderfury]|h", "full hyperlink is kept when extract is missing")

-- Classic ExtractHyperlinkString: string.find-style (start, end, capture)
env.ExtractHyperlinkString = function(link)
	return string.find(link, "|H(.-)|h")
end
eq(env.TyGearItemLinkString("|Hitem:19019|h[Thunderfury]|h"), "item:19019", "select(3) capture is used when present")
eq(env.TyGearItemLinkString("item:19019"), "item:19019", "plain item colon form falls back when extract finds nothing")

-- Forever/modern ExtractHyperlinkString: a single stripped string
env.ExtractHyperlinkString = function(link)
	return link:match("|H(.-)|h")
end
eq(env.TyGearItemLinkString("|cffffffff|Hitem:19019|h[Thunderfury]|h|r"), "item:19019", "single extract result is used")
eq(env.TyGearItemLinkString("item:12345"), "item:12345", "single extract nil falls back to the original string")
env.ExtractHyperlinkString = nil

local function expectNil(fn, label)
	local ok, result = pcall(fn)
	if not ok then
		error(label.." raised: "..tostring(result))
	end
	if result ~= nil then
		error(label.." expected nil, got "..tostring(result))
	end
end

expectNil(function() return env.TyGearCreateFromItemLink(nil) end, "CreateFromItemLink nil")
expectNil(function() return env.TyGearCreateFromItemLink("") end, "CreateFromItemLink empty")
expectNil(function() return env.TyGearCreateFromItemLink(19019) end, "CreateFromItemLink number")
expectNil(function() return env.TyGearCreateFromItemLink({}) end, "CreateFromItemLink table")

local fromLink = env.TyGearCreateFromItemLink("item:19019")
eq(fromLink and fromLink.kind, "link", "CreateFromItemLink valid string creates")
eq(fromLink and fromLink.link, "item:19019", "CreateFromItemLink passes the string through")

env.ExtractHyperlinkString = function() return 1, 10, nil end
local fromFallback = env.TyGearCreateFromItemLink("|Hitem:99|h[x]|h")
eq(fromFallback and fromFallback.link, "|Hitem:99|h[x]|h", "CreateFromItemLink falls back when extract third value is nil")
env.ExtractHyperlinkString = nil

expectNil(function() return env.TyGearCreateFromItemID(nil) end, "CreateFromItemID nil")
expectNil(function() return env.TyGearCreateFromItemID("") end, "CreateFromItemID empty")
expectNil(function() return env.TyGearCreateFromItemID("nope") end, "CreateFromItemID junk")
local fromID = env.TyGearCreateFromItemID("19019")
eq(fromID and fromID.id, 19019, "CreateFromItemID numeric string becomes a number")

expectNil(function() return env.TyGearCreateFromBagAndSlot(nil, 1) end, "CreateFromBagAndSlot missing bag")
expectNil(function() return env.TyGearCreateFromBagAndSlot(0, nil) end, "CreateFromBagAndSlot missing slot")
local fromBag = env.TyGearCreateFromBagAndSlot(0, 1)
eq(fromBag and fromBag.bag, 0, "CreateFromBagAndSlot valid bag")
eq(fromBag and fromBag.slot, 1, "CreateFromBagAndSlot valid slot")

expectNil(function() return env.TyGearCreateFromEquipmentSlot(nil) end, "CreateFromEquipmentSlot nil")
eq(env.TyGearCreateFromEquipmentSlot(1) and env.TyGearCreateFromEquipmentSlot(1).slot, 1, "CreateFromEquipmentSlot valid slot")

expectNil(function() return env.TyGearCreateFromItemLocation(nil) end, "CreateFromItemLocation nil")
expectNil(function() return env.TyGearCreateFromItemLocation("nope") end, "CreateFromItemLocation string")
local loc = { HasAnyLocation = function() return true end }
eq(env.TyGearCreateFromItemLocation(loc) and env.TyGearCreateFromItemLocation(loc).kind, "location", "CreateFromItemLocation table")

expectNil(function() return env.TyGearItemLocationFromBagAndSlot(nil, 1) end, "ItemLocation missing bag")
eq(env.TyGearItemLocationFromBagAndSlot(1, 2) and env.TyGearItemLocationFromBagAndSlot(1, 2).slot, 2, "ItemLocation valid bag/slot")

expectNil(function() return env.TyGearPlayerLocationFromUnit(nil) end, "PlayerLocation nil unit")
expectNil(function() return env.TyGearPlayerLocationFromUnit("") end, "PlayerLocation empty unit")
eq(env.TyGearPlayerLocationFromUnit("player") and env.TyGearPlayerLocationFromUnit("player").unit, "player", "PlayerLocation player unit")

-- Missing mixin APIs no-op instead of erroring.
env.Item = {}
expectNil(function() return env.TyGearCreateFromItemLink("item:1") end, "CreateFromItemLink missing API")
expectNil(function() return env.TyGearCreateFromItemID(1) end, "CreateFromItemID missing API")

print("ok")
