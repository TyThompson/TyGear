-- Fake group-loot roll id helpers and item-arg parsing.
-- Run with: lua5.1 tests/fakedrop.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()
local body = assert(source:match("%-%- tygear%-fakedrop:begin\n(.-)\n%-%- tygear%-fakedrop:end"), "fakedrop block missing")

local env = {
	type = type,
	string = string,
	tonumber = tonumber,
	tostring = tostring,
	pairs = pairs,
	pcall = pcall,
	select = select,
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

eq(env.TyGearIsFakeLootRollID(-1), true, "negative roll ids are fake")
eq(env.TyGearIsFakeLootRollID(-99), true, "any negative roll id is fake")
eq(env.TyGearIsFakeLootRollID(1), false, "positive roll ids are real")
eq(env.TyGearIsFakeLootRollID(0), false, "zero is not a fake roll id")
eq(env.TyGearIsFakeLootRollID(nil), false, "missing roll id is not fake")
eq(env.TyGearIsFakeLootRollID("nope"), false, "non-numeric roll id is not fake")

eq(env.TyGearParseFakeDropItemArg("19019"), 19019, "plain item id parses")
eq(env.TyGearParseFakeDropItemArg(" 19019 "), 19019, "trimmed item id parses")
eq(env.TyGearParseFakeDropItemArg("item:19019"), 19019, "item colon form parses")
eq(env.TyGearParseFakeDropItemArg("|cff0070dd|Hitem:19019::::::::::::|h[Thunderfury]|h|r"), 19019, "full link parses")
eq(env.TyGearParseFakeDropItemArg(19019), 19019, "numeric arg parses")
eq(env.TyGearParseFakeDropItemArg(""), nil, "empty arg is rejected")
eq(env.TyGearParseFakeDropItemArg("clear"), nil, "words are not item ids")
eq(env.TyGearParseFakeDropItemArg("-5"), nil, "negative ids are rejected")
eq(env.TyGearParseFakeDropItemArg("0"), nil, "zero is rejected")

env.TyGearNextFakeLootRollID = -1
local first = env.TyGearAllocateFakeLootRollID()
local second = env.TyGearAllocateFakeLootRollID()
eq(first, -1, "first fake roll id is -1")
eq(second, -2, "fake roll ids count down")
eq(env.TyGearIsFakeLootRollID(first), true, "allocated id is fake")

env.GetTime = function() return 100 end
local rollID = env.TyGearAllocateFakeLootRollID()
env.TyGearRegisterFakeLootRoll(rollID, {
	itemID = 19019,
	link = "item:19019",
	name = "Thunderfury",
	texture = "Interface\\Icons\\INV_Sword_39",
	quality = 5,
	count = 1,
	bindOnPickUp = true,
	duration = 60,
	endsAt = 130,
})
eq(env.TyGearGetFakeLootRoll(rollID).name, "Thunderfury", "registered fake roll is readable")
eq(env.TyGearGetLootRollItemLinkSafe(rollID), "item:19019", "safe link returns the fake link")
local texture, name, count, quality, bop, canNeed, canGreed = env.TyGearGetLootRollItemInfoSafe(rollID)
eq(texture, "Interface\\Icons\\INV_Sword_39", "safe info returns texture")
eq(name, "Thunderfury", "safe info returns name")
eq(count, 1, "safe info returns count")
eq(quality, 5, "safe info returns quality")
eq(bop, true, "safe info returns bind on pickup")
eq(canNeed, 1, "fake rolls can need")
eq(canGreed, 1, "fake rolls can greed")
eq(env.TyGearGetLootRollTimeLeftSafe(rollID), 30000, "time left is milliseconds remaining")

env.GetLootRollItemLink = function(id)
	if id == 42 then return "item:42" end
end
eq(env.TyGearGetLootRollItemLinkSafe(42), "item:42", "safe link falls through to real rolls")
eq(env.TyGearGetLootRollItemLinkSafe(999), nil, "unknown real roll has no link")

env.TyGearUnregisterFakeLootRoll(rollID)
eq(env.TyGearGetFakeLootRoll(rollID), nil, "unregister clears the fake roll")

env.TyGearRegisterFakeLootRoll(-10, { link = "item:1", endsAt = 100 })
env.TyGearRegisterFakeLootRoll(-11, { link = "item:2", endsAt = 100 })
env.TyGearClearAllFakeLootRolls()
eq(env.TyGearGetFakeLootRoll(-10), nil, "clear removes first fake roll")
eq(env.TyGearGetFakeLootRoll(-11), nil, "clear removes second fake roll")

local hidden = false
local toast = {
	Hide = function()
		hidden = true
	end,
}
env.TyGearGuardFakeLootFrameHide(toast)
toast:Hide()
eq(hidden, false, "unguarded hide from Blizzard RemoveFrame is blocked")
toast.tyGearAllowHide = true
toast:Hide()
eq(hidden, true, "explicit close is still allowed")

print("fakedrop tests passed")
