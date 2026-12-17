-- Refused EQUIP_BIND_*: cancel Blizzard dialog only for TyGear-owned equips.
-- Run with: lua5.1 tests/equip_bind_refuse.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()

local function extractFunction(name)
	local body = source:match("\n(function "..name.."%s*%(.-%)\n.-)\nend\n")
	assert(body, name.." missing")
	return body.."\nend\n"
end

local refuse = assert(source:match("%-%- tygear%-equip%-bind%-refuse:begin\n(.-)\n%-%- tygear%-equip%-bind%-refuse:end"), "equip-bind-refuse block missing")

local env = {
	type = type,
	ipairs = ipairs,
	table = table,
}
setmetatable(env, { __index = _G })
local chunk = assert(loadstring(
	extractFunction("TyGearSpecMatchesBindItem")
	..extractFunction("TyGearMarkSpecBindSkipped")
	..extractFunction("TyGearSkipEquipBatchPiecesNeedingBind")
	.."\n"..refuse.."\n"
))
setfenv(chunk, env)
chunk()

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

local cancelled = {}
function env.TyGearCancelPendingEquipBind(event)
	cancelled[#cancelled + 1] = event
end

-- Player-initiated bind: empty queue → do not cancel the StaticPopup.
env.TyGearActionQueue = {}
cancelled = {}
eq(env.TyGearHandleRefusedEquipBind(200, "|Hitem:200|h[Blue]|h", 3, false, true, "EQUIP_BIND_CONFIRM"), false, "empty queue is not addon-owned")
eq(#cancelled, 0, "player bind does not call CancelPendingEquipBind")

env.TyGearActionQueue = nil
cancelled = {}
eq(env.TyGearHandleRefusedEquipBind(200, nil, 3, false, true, "EQUIP_BIND_CONFIRM"), false, "missing queue is not addon-owned")
eq(#cancelled, 0, "missing queue leaves the dialog alone")

-- Unrelated queued equip → still leave the player dialog alone.
env.TyGearActionQueue = {
	{ action = "equipbatch", t = 1, pieces = { { info = { id = 100, rarity = 2, bop = 1 }, replaceSlot = 5 } } },
}
cancelled = {}
eq(env.TyGearHandleRefusedEquipBind(200, nil, 3, false, true, "EQUIP_BIND_TRADEABLE_CONFIRM"), false, "unrelated queue piece is not a match")
eq(#cancelled, 0, "unrelated queue does not cancel")
eq(#env.TyGearActionQueue[1].pieces, 1, "unrelated green stays in the batch")

-- TyGear auto-equip owns the pending bind → skip the piece and cancel the dialog.
local blue = { info = { id = 200, rarity = 3, bop = 1, link = "|Hitem:200|h[Blue]|h" }, replaceSlot = 6, started = 1 }
local green = { info = { id = 100, rarity = 2, bop = 1 }, replaceSlot = 5 }
env.TyGearActionQueue = {
	{ action = "equipbatch", t = 1, pieces = { green, blue } },
}
cancelled = {}
eq(env.TyGearHandleRefusedEquipBind(200, blue.info.link, 3, false, true, "EQUIP_BIND_CONFIRM"), true, "matching equipbatch piece is addon-owned")
eq(#cancelled, 1, "addon-owned refuse cancels the pending bind")
eq(cancelled[1], "EQUIP_BIND_CONFIRM", "cancel receives the confirm event")
eq(#env.TyGearActionQueue[1].pieces, 1, "matched blue is dropped from the batch")
eq(env.TyGearActionQueue[1].pieces[1], green, "green remains for the rest of the batch")
eq(blue.skipped, 1, "matched blue is marked skipped")
eq(blue.skipReason, "binding", "skip reason is binding")
eq(blue.started, nil, "started is cleared on the skipped piece")

-- Solo equip action match also cancels.
local solo = { action = "equip", t = 1, info = { id = 201, rarity = 3, bop = 1 }, replaceSlot = 7 }
env.TyGearActionQueue = { solo }
cancelled = {}
eq(env.TyGearHandleRefusedEquipBind(201, nil, 3, false, true, "EQUIP_BIND_CONFIRM"), true, "matching solo equip is addon-owned")
eq(#cancelled, 1, "solo equip refuse cancels")
eq(solo.t, nil, "solo equip action is cleared")
eq(solo.skipped, 1, "solo equip is marked skipped")

print("equip bind refuse: ok")
