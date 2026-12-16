-- Gamepad focus snapshots, binding text, and the vendor-skip modifier.
-- Run with: lua5.1 tests/gamepad_focus.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()
local body = assert(source:match("%-%- tygear%-gamepad:begin\n(.-)\n%-%- tygear%-gamepad:end"), "gamepad block missing")

local env = { type = type, string = string, tonumber = tonumber }
setmetatable(env, { __index = _G })
local chunk = assert(loadstring(body))
setfenv(chunk, env)
chunk()

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

eq(env.TyGearItemIDFromLink("item:12345:0:0"), 12345, "item id comes from the link")
eq(env.TyGearItemIDFromLink(nil), nil, "missing link has no item id")
eq(env.TyGearItemIDFromLink("not an item"), nil, "plain text has no item id")

local itemID, link, name = env.TyGearItemFromFocusedSnapshot({ itemID = "99", name = "Runecloth" })
eq(itemID, 99, "snapshot item id is numeric")
eq(link, "item:99", "snapshot without a link builds one")
eq(name, "Runecloth", "snapshot keeps the name")

itemID, link, name = env.TyGearItemFromFocusedSnapshot({ link = "|cff0070dd|Hitem:19019::::::::::::|h[Thunderfury]|h|r" })
eq(itemID, 19019, "snapshot link supplies the item id")
eq(link, "|cff0070dd|Hitem:19019::::::::::::|h[Thunderfury]|h|r", "snapshot keeps the original link")
eq(name, nil, "snapshot name stays empty when the link has it")

eq(env.TyGearItemFromFocusedSnapshot(nil), nil, "missing snapshot is not an item")
eq(env.TyGearItemFromFocusedSnapshot({}), nil, "empty snapshot is not an item")
eq(env.TyGearItemFromFocusedSnapshot({ link = "spell:123" }), nil, "non-item link is not an item")

eq(env.TyGearFormatBindingKeyText("PAD4", "|A:Gamepad_Gen_Y:0:0|"), "|A:Gamepad_Gen_Y:0:0|", "binding text replaces the raw key")
eq(env.TyGearFormatBindingKeyText("SHIFT-N", ""), "SHIFT-N", "empty binding text keeps the key")
eq(env.TyGearFormatBindingKeyText("", "A"), nil, "blank key is not a hint")
eq(env.TyGearFormatBindingKeyText(nil, "A"), nil, "missing key is not a hint")

eq(env.TyGearGamepadButtonDown({ [4] = true }, 4), true, "held button is down")
eq(env.TyGearGamepadButtonDown({ [4] = false }, 4), false, "released button is up")
eq(env.TyGearGamepadButtonDown({ [4] = true }, 5), false, "a different index is not this button")
eq(env.TyGearGamepadButtonDown(nil, 4), false, "missing state is up")
eq(env.TyGearGamepadButtonDown({}, nil), false, "missing index is up")

eq(env.TyGearVendorSkipKind(true, true, true), "shift", "shift wins when both modifiers are held")
eq(env.TyGearVendorSkipKind(true, false, false), "shift", "shift skips without gamepad ui")
eq(env.TyGearVendorSkipKind(false, true, true), "bumper", "left bumper skips while gamepad ui is on")
eq(env.TyGearVendorSkipKind(false, true, false), nil, "a held bumper does not skip keyboard play")
eq(env.TyGearVendorSkipKind(false, false, true), nil, "gamepad ui alone does not skip")

eq(env.TyGearIsUIObject({}), true, "a prompted binding is a ui object")
eq(env.TyGearIsUIObject("PAD4"), false, "a key name is not a ui object")
eq(env.TyGearIsUIObject(nil), false, "nothing is not a ui object")
if newproxy then
	eq(env.TyGearIsUIObject(newproxy(false)), true, "a frame is a ui object")
end

eq(env.TyGearIsSecret("secret"), false, "no secret checker means nothing is secret")
env.issecretvalue = function(value) return value == "secret" end
eq(env.TyGearIsSecret("secret"), true, "the client secret checker is honored")
eq(env.TyGearReadableItemID("secret"), nil, "a secret value is not an item id")
eq(env.TyGearReadableItemID(19019), 19019, "a numeric item id stays numeric")
eq(env.TyGearReadableItemID("19019"), 19019, "a string item id becomes a number")
eq(env.TyGearCallItemAPI(nil), nil, "a missing item api returns nil")
eq(env.TyGearCallItemAPI(function() error("nope") end), nil, "a failing item api returns nil")
eq(env.TyGearCallItemAPI(function() return "secret" end), nil, "a secret item api result is dropped")
eq(env.TyGearCallItemAPI(function(bag, slot) return bag + slot end, 2, 3), 5, "an item api returns its value")
env.issecretvalue = nil

local moreActions = { debugName = "MoreActionsPromptedBinding", AddMoreActionsEntry = function() end }
eq(env.TyGearIsMoreActionsBinding(moreActions), true, "the more actions binding is recognized")
eq(env.TyGearIsMoreActionsBinding({ debugName = "PromptedBinding", AddMoreActionsEntry = function() end }), false, "select and back are not more actions")
eq(env.TyGearIsMoreActionsBinding(nil), false, "a missing binding is not more actions")

local binding = {}
eq(env.TyGearFooterIncludesBinding({ PAD4 = { binding } }, "PAD4", binding), true, "a finalized footer already contains the binding")
eq(env.TyGearFooterIncludesBinding({ PAD4 = { binding } }, "PAD4", {}), false, "a binding added later is not in the footer yet")
eq(env.TyGearFooterIncludesBinding(nil, "PAD4", binding), false, "a footer that has not finalized has no key map")

eq(env.TyGearOptionsGamepadFocusableKind("Button"), true, "buttons are marked focusable")
eq(env.TyGearOptionsGamepadFocusableKind("CheckButton"), true, "check buttons are marked focusable")
eq(env.TyGearOptionsGamepadFocusableKind("EditBox"), true, "edit boxes are marked focusable")
eq(env.TyGearOptionsGamepadFocusableKind("DropdownButton"), true, "dropdown buttons are marked focusable")
eq(env.TyGearOptionsGamepadFocusableKind("Slider"), true, "sliders are marked focusable")
eq(env.TyGearOptionsGamepadFocusableKind("Frame"), false, "plain frames are not marked focusable")
eq(env.TyGearOptionsGamepadFocusableKind(nil), false, "missing kinds are not marked focusable")

eq(env.TyGearOptionsGamepadIsRightStick("Camera"), true, "Forever names the right stick Camera")
eq(env.TyGearOptionsGamepadIsRightStick("Movement"), false, "the left stick is not used for options scroll")
eq(env.TyGearOptionsGamepadIsRightStick(nil), false, "a missing stick is not the right stick")

eq(env.TyGearOptionsGamepadStickScrollSpeed(0.05, 600), 0, "a resting stick stays inside the deadzone")
eq(env.TyGearOptionsGamepadStickScrollSpeed(-0.05, 600), 0, "a resting stick down stays inside the deadzone")
eq(env.TyGearOptionsGamepadStickScrollSpeed(1, 600), 600, "full up stick uses max speed")
eq(env.TyGearOptionsGamepadStickScrollSpeed(-0.5, 600), -300, "half down stick uses half speed")
eq(env.TyGearOptionsGamepadStickScrollSpeed(1, 600, 0), 600, "a zero deadzone still scrolls")

eq(env.TyGearOptionsGamepadScrollOffset(100, 600, 0.1, 500), 40, "up stick decreases the scroll offset")
eq(env.TyGearOptionsGamepadScrollOffset(10, 600, 0.1, 500), 0, "scroll clamps at the top")
eq(env.TyGearOptionsGamepadScrollOffset(480, -600, 0.1, 500), 500, "scroll clamps at the bottom")
eq(env.TyGearOptionsGamepadScrollOffset(100, 0, 0.1, 500), 100, "a zero stick speed keeps the offset")
eq(env.TyGearOptionsGamepadScrollOffset(100, 600, 0, 500), 100, "a zero elapsed keeps the offset")

assert(not source:find("function TyGearShowGamepadListMenu"), "the y list menu is gone")
assert(not source:find("TyGearGamepadListMenu"), "the y list menu is gone")
assert(not source:find("ContainerFrameItemButton%.EnterButton"), "watching bag focus through the event registry taints focus changes")
assert(not source:find("ModifyMenu"), "editing the more-actions menu taints the Y press")
assert(not source:find("menu:Hide"), "hiding the blizzard menu unfocuses smart navigation")
assert(not source:find("menu%.Hide"), "hiding the blizzard menu unfocuses smart navigation")
assert(not source:find(":AddMoreActionsEntry"), "writing more-actions entries taints the Y press")
assert(not source:find("AddMoreActionsEntry%("), "writing more-actions entries taints the Y press")
assert(not source:find("tyGearListActions"), "a flag on the binding taints the Y press")
assert(not source:find("CreateMoreActionsPromptedBinding%("), "a new More actions binding taints the shared binding set")
assert(not source:find(":Finalize%("), "addon code must not rebuild a prompted footer")
assert(not source:find("AddPromptedBinding%("), "addon code must not register a prompted binding")
assert(not source:find("SetupGamepad\""), "hooking SetupGamepad taints the interface transition registry")
assert(not source:find("MerchantFrame_SetupGamepad"), "hooking merchant setup taints the interface transition registry")
assert(not source:find("GamepadGroupLootFrame_SetupGamepad"), "hooking loot setup taints the interface transition registry")
assert(not source:find(":SetScrollFrameForFrame"), "setting the smart-nav scroll frame taints bag close")
assert(not source:find("SetScrollFrameForFrame%("), "setting the smart-nav scroll frame taints bag close")
assert(not source:find("FrameControlsManager:FrameShown"), "addon FrameShown on TyGear frames risks combat taint")
assert(not source:find("FrameControlsManager:HandlePopupShown"), "StaticPopup already calls HandlePopupShown")
assert(source:find("OnGamepadStick"), "options pages scroll from OnGamepadStick without SmartNavigation")
assert(source:find("skipGamepadAutoFocus = true"), "fake loot stays off auto focus")
assert(source:find("TyGearOptionsGamepadFocusableKind"), "focusable kinds stay centralized")

print("gamepad focus tests passed")
