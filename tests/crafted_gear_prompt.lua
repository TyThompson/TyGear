-- Crafted-gear prompt accept / leave helpers (no StaticPopup).
-- Run with: lua5.1 tests/crafted_gear_prompt.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()

local bindroll = assert(source:match("%-%- tygear%-bindroll:begin\n(.-)\n%-%- tygear%-bindroll:end"), "bindroll block missing")
local accept = assert(source:match("\n(function TyGearAcceptCraftedGearPrompt%(%)\n.-\nend)\n"), "accept helper missing")
local cancel = assert(source:match("\n(function TyGearCancelCraftedGearPrompt%(%)\n.-\nend)\n"), "cancel helper missing")
local shown = assert(source:match("\n(function TyGearCraftedGearPromptIsShown%(%)\n.-\nend)\n"), "shown helper missing")

local env = {
	type = type,
	string = string,
	ipairs = ipairs,
	tostring = tostring,
	print = print,
}
setmetatable(env, { __index = _G })
local chunk = assert(loadstring(bindroll.."\n"..accept.."\n"..cancel.."\n"..shown))
setfenv(chunk, env)
chunk()

env.L = setmetatable({}, { __index = function(_, key) return key end })
env.TyGearCraftedGearLeftInBags = {}
env.TyGearCraftedGearEquipAllowed = {}
env.TyGearCraftedGearAnnounced = {}
env.TyGearCraftedPromptFrame = nil

local printed = {}
function env.TyGearPrint(text)
	table.insert(printed, text)
end

local scanned = 0
function env.TyGearQueueScan()
	scanned = scanned + 1
end

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

local piece = { info = { id = 4242, rarity = 2, boe = 1, madeBy = "First Last", link = "[Crafted]" } }
env.TyGearCraftedGearPromptPiece = piece
env.TyGearCraftedGearPromptItemID = 4242
env.TyGearCraftedGearAnnounced[4242] = true

env.TyGearAcceptCraftedGearPrompt()
eq(env.TyGearCraftedGearEquipIsAllowed(piece.info), true, "Equip allows this item id")
eq(env.TyGearCraftedGearPromptPiece, nil, "accept clears the pending piece")
eq(env.TyGearCraftedGearPromptItemID, nil, "accept clears the pending item id")
eq(env.TyGearCraftedGearAnnounced[4242], nil, "accept clears the announced flag so later copies can ask again if needed")
eq(scanned, 1, "accept queues a bag scan")
eq(env.TyGearCraftedGearPromptIsShown(), false, "no prompt frame means not shown")

printed = {}
env.TyGearCraftedGearLeftInBags = {}
env.TyGearCraftedGearEquipAllowed = {}
env.TyGearCraftedGearAnnounced = {}
env.TyGearCraftedGearPromptPiece = piece
env.TyGearCraftedGearPromptItemID = 4242
env.TyGearCancelCraftedGearPrompt()
eq(env.TyGearCraftedGearWasLeftInBags(piece.info), true, "Leave in bags remembers the item id")
eq(env.TyGearCraftedGearPromptPiece, nil, "cancel clears the pending piece")
eq(#printed, 1, "cancel prints one stay-in-bags line")
eq(printed[1]:find("stay in your bags", 1, true) ~= nil, true, "cancel message mentions staying in bags")

env.TyGearCancelCraftedGearPrompt()
eq(#printed, 1, "a second cancel with nothing pending is a no-op")

print("crafted gear prompt: ok")
