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

print("gamepad focus tests passed")
