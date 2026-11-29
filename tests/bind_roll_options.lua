-- BoP / BoE roll and soulbind settings.
-- Run with: lua5.1 tests/bind_roll_options.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()
local body = assert(source:match("%-%- tygear%-bindroll:begin\n(.-)\n%-%- tygear%-bindroll:end"), "bindroll block missing")

local env = { type = type, string = string, ipairs = ipairs }
setmetatable(env, { __index = _G })
local chunk = assert(loadstring(body))
setfenv(chunk, env)
chunk()

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

env.TyGearDB = {
	AutoRollOnEpics = true,
	AutoConfirmBindingBlues = false,
	AutoConfirmBindingEpics = true,
}
env.TyGearMigrateBindRollOptions()
eq(env.TyGearDB.AutoRollOnEpics, nil, "old epic roll key is cleared")
eq(env.TyGearDB.AutoRollOnBoPEpics, true, "BoP epics inherit the old epic roll")
eq(env.TyGearDB.AutoRollOnBoEEpics, nil, "BoE epic checkbox is folded into the mode")
eq(env.TyGearDB.BoEEpicRollMode, "evaluate", "enabled BoE epic checkbox becomes Need if upgrade")
eq(env.TyGearDB.AutoConfirmBindingBlues, nil, "old blue soulbind key is cleared")
eq(env.TyGearDB.AutoConfirmBindingBoPBlues, false, "BoP blue soulbind inherits")
eq(env.TyGearDB.AutoConfirmBindingBoEBlues, false, "BoE blue soulbind inherits")
eq(env.TyGearDB.AutoConfirmBindingBoPEpics, true, "BoP epic soulbind inherits")
eq(env.TyGearDB.AutoConfirmBindingBoEEpics, true, "BoE epic soulbind inherits")

env.TyGearDB = {
	AutoRollOnBoPEpics = false,
	AutoRollOnEpics = false,
}
env.TyGearMigrateBindRollOptions()
eq(env.TyGearDB.AutoRollOnBoPEpics, false, "migration does not overwrite a saved BoP epic choice")
eq(env.TyGearDB.BoEEpicRollMode, "off", "disabled BoE epic checkbox becomes Don't roll")

env.TyGearDB = {
	AutoRollOnBoEBlues = true,
	BoEBlueRollMode = "need",
}
env.TyGearMigrateBindRollOptions()
eq(env.TyGearDB.AutoRollOnBoEBlues, nil, "BoE blue checkbox key is cleared")
eq(env.TyGearDB.BoEBlueRollMode, "need", "enabled checkbox keeps Always Need")

env.TyGearDB = {
	AutoRollOnBoEBlues = false,
	BoEBlueRollMode = "need",
}
env.TyGearMigrateBindRollOptions()
eq(env.TyGearDB.BoEBlueRollMode, "off", "disabled checkbox wins over a stored Always Need mode")

env.TyGearDB = { AutoRollOnGreens = true }
env.TyGearMigrateBindRollOptions()
eq(env.TyGearDB.AutoRollOnGreens, nil, "green checkbox key is cleared")
eq(env.TyGearDB.GreenRollMode, "evaluate", "enabled green checkbox becomes Need if upgrade")

env.TyGearDB = { AutoRollOnGreens = false, GreenRollMode = "need" }
env.TyGearMigrateBindRollOptions()
eq(env.TyGearDB.GreenRollMode, "off", "disabled green checkbox becomes Don't roll")

local db = {
	GreenRollMode = "evaluate",
	BoEBlueRollMode = "need",
	BoEEpicRollMode = "evaluate",
	AutoConfirmBinding = true,
	AutoConfirmBindingBoPBlues = false,
	AutoConfirmBindingBoEBlues = true,
	AutoConfirmBindingBoPEpics = true,
	AutoConfirmBindingBoEEpics = false,
}
eq(env.TyGearGearRollModeForItem({ rarity = 2, isGear = 1 }, db), "evaluate", "green gear uses its roll menu")
eq(env.TyGearGearRollModeForItem({ rarity = 2 }, db), nil, "non-gear greens have no gear roll menu")
eq(env.TyGearBoERollModeForItem({ rarity = 3, boe = 1 }, db), "need", "BoE blue uses its roll menu")
eq(env.TyGearBoERollModeForItem({ rarity = 3, bop = 1 }, db), nil, "BoP blue has no roll menu")
eq(env.TyGearBoERollModeForItem({ rarity = 4, boe = 1 }, db), "evaluate", "BoE epic uses its roll menu")
eq(env.TyGearShouldAlwaysNeedByRollMode({ rarity = 3, boe = 1 }, db), true, "Always Need is only the need mode")
eq(env.TyGearShouldAlwaysNeedByRollMode({ rarity = 2, isGear = 1 }, db), false, "green Need if upgrade is not Always Need")
eq(env.TyGearShouldLeaveNonUpgradeByRollMode({ rarity = 2, isGear = 1 }, db), true, "green Need if upgrade leaves non-upgrades alone")
eq(env.TyGearShouldLeaveNonUpgradeByRollMode({ rarity = 4, boe = 1 }, db), true, "BoE Need if upgrade leaves non-upgrades alone")
eq(env.TyGearShouldLeaveNonUpgradeByRollMode({ rarity = 3, boe = 1 }, db), false, "Always Need does not leave non-upgrades alone")
eq(env.TyGearBoERollModeAutoRolls("evaluate"), true, "Need if upgrade still auto-rolls upgrades")
eq(env.TyGearBoERollModeAutoRolls("need"), true, "Always Need still auto-rolls")
eq(env.TyGearBoERollModeAutoRolls("off"), false, "Don't roll disables auto-roll")
eq(env.TyGearNormalizeBoERollMode("something-else"), "evaluate", "unknown roll mode evaluates")
eq(env.TyGearNormalizeBoERollMode("Always Need"), "need", "menu label Always Need maps to need")
eq(env.TyGearNormalizeBoERollMode("Need if upgrade"), "evaluate", "menu label Need if upgrade maps to evaluate")
eq(env.TyGearNormalizeBoERollMode("Don't roll"), "off", "menu label Don't roll maps to off")
eq(env.TyGearBoERollModeIsSelected("Always Need", "need"), true, "label and value count as the same Always Need choice")
eq(env.TyGearBoERollModeIsSelected("need", "evaluate"), false, "Always Need is not Need if upgrade")
eq(env.TyGearBoERollModeIsSelected("off", "off"), true, "Don't roll matches itself")

env.TyGearDB = { BoEBlueRollMode = "Always Need", BoEEpicRollMode = "Need if upgrade" }
env.TyGearMigrateBindRollOptions()
eq(env.TyGearDB.BoEBlueRollMode, "need", "migration rewrites a stored Always Need label")
eq(env.TyGearDB.BoEEpicRollMode, "evaluate", "migration rewrites a stored Need if upgrade label")

eq(env.TyGearShouldAutoConfirmBinding(2, true, nil, db), true, "lower rarities use the single soulbind toggle")
eq(env.TyGearShouldAutoConfirmBinding(3, nil, true, db), false, "BoP blue soulbind")
eq(env.TyGearShouldAutoConfirmBinding(3, true, nil, db), true, "BoE blue soulbind")
eq(env.TyGearShouldAutoConfirmBinding(3, nil, nil, db), true, "unknown bind on a blue uses the BoE soulbind toggle")
eq(env.TyGearShouldAutoConfirmBinding(4, nil, true, db), true, "BoP epic soulbind")
eq(env.TyGearShouldAutoConfirmBinding(4, true, nil, db), false, "BoE epic soulbind")
eq(env.TyGearShouldAutoConfirmBinding(nil, true, nil, db), false, "missing rarity does not confirm")

print("bind roll options: ok")
