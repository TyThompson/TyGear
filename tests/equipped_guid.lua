-- Equipped GUID lookup must not throw before the first gear scan.
-- Quest-log special item tooltips call this with a GUID while TyGearEquippedItems is still nil.
-- Run with: lua5.1 tests/equipped_guid.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()

local body = source:match("function TyGearGetEquippedSlotFromItemGUID%(guid%).-\nend")
assert(body, "TyGearGetEquippedSlotFromItemGUID missing")

local env = {}
setmetatable(env, { __index = _G })
local chunk = assert(loadstring(body))
setfenv(chunk, env)
chunk()

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

local guid = "Item-6931-0-400000009843012F"
env.TyGearEquippedItems = nil
eq(env.TyGearGetEquippedSlotFromItemGUID(guid), nil, "nil equipped table returns nil")
eq(env.TyGearGetEquippedSlotFromItemGUID(nil), nil, "nil guid returns nil")

env.TyGearEquippedItems = {}
eq(env.TyGearGetEquippedSlotFromItemGUID(guid), nil, "empty equipped table returns nil")

env.TyGearEquippedItems = {
	[16] = { info = {}, equipped = 1 },
}
eq(env.TyGearGetEquippedSlotFromItemGUID(guid), nil, "slot with no guid is not a match")

env.TyGearEquippedItems = {
	[16] = { info = { guid = guid }, equipped = nil },
}
eq(env.TyGearGetEquippedSlotFromItemGUID(guid), nil, "unequipped slot is not a match")

env.TyGearEquippedItems = {
	[16] = { info = { guid = "Item-1-0-1" }, equipped = 1 },
	[17] = { info = { guid = guid }, equipped = 1 },
}
eq(env.TyGearGetEquippedSlotFromItemGUID(guid), 17, "equipped guid returns its slot")

print("equipped guid: ok")
