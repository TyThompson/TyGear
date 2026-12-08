-- Crafted-gear prompt accept / leave helpers.
-- The dialog info must not carry OnAccept or OnCancel: Forever's gamepad
-- close calls SetPreferredGamepadInteractTarget on that same click.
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
local dialogInfo = assert(source:match("%-%- tygear%-crafted%-prompt:begin\n(.-)\n%-%- tygear%-crafted%-prompt:end"), "crafted prompt block missing")
local bind = assert(source:match("%-%- tygear%-crafted%-prompt%-bind:begin\n(.-)\n%-%- tygear%-crafted%-prompt%-bind:end"), "crafted prompt bind block missing")

local env = {
	type = type,
	string = string,
	ipairs = ipairs,
	tostring = tostring,
	print = print,
}
setmetatable(env, { __index = _G })
local chunk = assert(loadstring(bindroll.."\n"..accept.."\n"..cancel.."\n"..shown.."\n"..dialogInfo.."\n"..bind))
setfenv(chunk, env)
chunk()

env.L = setmetatable({}, { __index = function(_, key) return key end })
env.TyGearCraftedGearLeftInBags = {}
env.TyGearCraftedGearEquipAllowed = {}
env.TyGearCraftedGearAnnounced = {}
env.StaticPopup_Visible = nil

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
eq(env.TyGearCraftedGearPromptIsShown(), false, "popup is not shown without StaticPopup_Visible")

local info = env.TyGearCraftedGearPromptDialogInfo("Equip", "Leave in bags")
eq(info.OnAccept, nil, "dialog OnAccept stays empty so the gamepad close stays secure")
eq(info.OnCancel, nil, "dialog OnCancel stays empty so escape stays secure")
eq(info.OnHide, nil, "dialog OnHide stays empty so PopupClosed stays secure")
eq(info.hideOnEscape, true, "escape dismisses the prompt")
eq(info.button1, "Equip", "first button is Equip")
eq(info.button2, "Leave in bags", "second button leaves the item in bags")
eq(info.preferredIndex, 3, "prompt uses a later static popup slot")
eq(env.TyGearCraftedGearPromptChoiceFromButton(1), "equip", "button 1 equips")
eq(env.TyGearCraftedGearPromptChoiceFromButton(2), "leave", "button 2 leaves the item")
eq(env.TyGearCraftedGearPromptChoiceFromButton(3), nil, "any other button is not a choice")
eq(env.TyGearCraftedGearPromptChoiceFromButton(nil), nil, "missing button is not a choice")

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

-- Hide runs before the button post-hook. The hide fallback must not cancel
-- a choice the button records after that hide.
local timers = {}
env.C_Timer = {
	After = function(_, fn)
		table.insert(timers, fn)
	end,
}
env.TyGearCraftedPopup = "TYGEAR_CRAFTED_GEAR"

local function newButton()
	local button = {}
	function button:HookScript(_, fn)
		self.fn = fn
	end
	return button
end

local function newDialog()
	local button1 = newButton()
	local button2 = newButton()
	local dialog = {
		which = "TYGEAR_CRAFTED_GEAR",
		GetButton1 = function() return button1 end,
		GetButton2 = function() return button2 end,
	}
	function dialog:HookScript(event, fn)
		if event == "OnHide" then self.hide = fn end
	end
	dialog.button1 = button1
	dialog.button2 = button2
	return dialog
end

local function flushTimers()
	local pending = timers
	timers = {}
	for _, fn in ipairs(pending) do
		fn()
	end
end

local dialog = newDialog()
env.TyGearCraftedGearPromptGeneration = 1
env.TyGearCraftedGearLeftInBags = {}
env.TyGearCraftedGearEquipAllowed = {}
env.TyGearCraftedGearAnnounced = {}
env.TyGearCraftedGearPromptPiece = piece
env.TyGearCraftedGearPromptItemID = 4242
scanned = 0
env.TyGearBindCraftedGearPromptButtons(dialog)
dialog:hide()
dialog.button1:fn()
flushTimers()
eq(env.TyGearCraftedGearEquipIsAllowed(piece.info), true, "face button A equips after the popup hides")
eq(env.TyGearCraftedGearWasLeftInBags(piece.info), false, "the hide fallback does not also leave it in bags")
eq(scanned, 1, "equipping from the button queues one scan")

dialog = newDialog()
env.TyGearCraftedGearPromptGeneration = 1
env.TyGearCraftedGearLeftInBags = {}
env.TyGearCraftedGearEquipAllowed = {}
env.TyGearCraftedGearPromptPiece = piece
env.TyGearCraftedGearPromptItemID = 4242
printed = {}
env.TyGearBindCraftedGearPromptButtons(dialog)
dialog:hide()
flushTimers()
eq(env.TyGearCraftedGearWasLeftInBags(piece.info), true, "escape with no button leaves the item in bags")
eq(env.TyGearCraftedGearEquipIsAllowed(piece.info), false, "escape does not equip")

dialog = newDialog()
env.TyGearCraftedGearPromptGeneration = 1
env.TyGearCraftedGearLeftInBags = {}
env.TyGearCraftedGearEquipAllowed = {}
env.TyGearCraftedGearPromptPiece = piece
env.TyGearCraftedGearPromptItemID = 4242
printed = {}
env.TyGearBindCraftedGearPromptButtons(dialog)
dialog:hide()
dialog.button2:fn()
flushTimers()
eq(env.TyGearCraftedGearWasLeftInBags(piece.info), true, "face button B leaves the item in bags")
eq(#printed, 1, "face button B prints the stay-in-bags line once")

print("crafted gear prompt: ok")
