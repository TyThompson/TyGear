-- BoP / BoE roll, soulbind, and white-gear sell settings.
-- Run with: lua5.1 tests/bind_roll_options.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()
local bindroll = assert(source:match("%-%- tygear%-bindroll:begin\n(.-)\n%-%- tygear%-bindroll:end"), "bindroll block missing")
local whitesell = assert(source:match("%-%- tygear%-whitesell:begin\n(.-)\n%-%- tygear%-whitesell:end"), "whitesell block missing")

local env = { type = type, string = string, ipairs = ipairs }
setmetatable(env, { __index = _G })
local chunk = assert(loadstring(bindroll.."\n"..whitesell))
setfenv(chunk, env)
chunk()

-- Label helpers call L and TyGearWhiteGearSellModeChoices / TyGearBoERollModeChoices.
env.L = setmetatable({}, { __index = function(_, key) return key end })
function env.TyGearBoERollModeChoices()
	return {
		{ value = env.TyGearBoERollModeEvaluate, label = "Need if upgrade" },
		{ value = env.TyGearBoERollModeNeed, label = "Always Need" },
		{ value = env.TyGearBoERollModeOff, label = "Don't roll" },
	}
end
function env.TyGearWhiteGearSellModeChoices()
	return {
		{ value = env.TyGearWhiteGearSellOff, label = "Don't sell" },
		{ value = env.TyGearWhiteGearSellUnsuitable, label = "Unsuitable only" },
		{ value = env.TyGearWhiteGearSellAll, label = "All common gear" },
	}
end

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
	AutoConfirmBindingBoPGreens = true,
	AutoConfirmBindingBoEGreens = false,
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
eq(env.TyGearShouldLeaveNonUpgradeByRollMode({ rarity = 2, isGear = 1 }, db), false, "green Need if upgrade greeds non-upgrades")
eq(env.TyGearShouldLeaveNonUpgradeByRollMode({ rarity = 2, isGear = 1, boe = 1 }, db), false, "BoE green Need if upgrade greeds non-upgrades")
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

eq(env.TyGearShouldAutoConfirmBinding(2, nil, true, db), true, "BoP green soulbind")
eq(env.TyGearShouldAutoConfirmBinding(2, true, nil, db), false, "BoE green soulbind")
eq(env.TyGearShouldAutoConfirmBinding(2, nil, nil, db), false, "unknown bind on a green uses the BoE soulbind toggle")
eq(env.TyGearShouldAutoConfirmBinding(1, true, nil, db), false, "whites are not covered by the green soulbind toggles")
eq(env.TyGearShouldAutoConfirmBinding(0, true, nil, db), false, "greys are not covered by the green soulbind toggles")
eq(env.TyGearShouldAutoConfirmBinding(3, nil, true, db), false, "BoP blue soulbind")
eq(env.TyGearShouldAutoConfirmBinding(3, true, nil, db), true, "BoE blue soulbind")
eq(env.TyGearShouldAutoConfirmBinding(3, nil, nil, db), true, "unknown bind on a blue uses the BoE soulbind toggle")
eq(env.TyGearShouldAutoConfirmBinding(4, nil, true, db), true, "BoP epic soulbind")
eq(env.TyGearShouldAutoConfirmBinding(4, true, nil, db), false, "BoE epic soulbind")
eq(env.TyGearShouldAutoConfirmBinding(nil, true, nil, db), false, "missing rarity does not confirm")

eq(env.TyGearShouldAutoEquipItem({ rarity = 1 }, db), true, "white gear always auto-equips")
eq(env.TyGearShouldAutoEquipItem({ rarity = 0 }, db), true, "grey gear always auto-equips")
eq(env.TyGearShouldAutoEquipItem({ rarity = 2, bop = 1 }, db), true, "BoP green follows its soulbind cell")
eq(env.TyGearShouldAutoEquipItem({ rarity = 2, boe = 1 }, db), false, "BoE green follows its soulbind cell")
eq(env.TyGearShouldAutoEquipItem({ rarity = 3, boe = 1 }, db), true, "BoE blue follows its soulbind cell")
eq(env.TyGearShouldAutoEquipItem({ rarity = 4, bop = 1 }, db), true, "BoP epic follows its soulbind cell")
eq(env.TyGearShouldAutoEquipItem({ empty = 1, rarity = 2, bop = 1 }, db), false, "empty slots do not auto-equip")
eq(env.TyGearDescribeAutoEquipDecision({ rarity = 2, boe = 1 }, false, 10, db), "Would equip if automatic equipping for this rarity and bind type was enabled.", "disabled bind cell explains skipped equip")
eq(env.TyGearDescribeAutoEquipDecision({ rarity = 2, bop = 1 }, true, 10, db), "Would equip, but slot 10 is locked.", "locked slot message wins when auto-equip is allowed")
eq(env.TyGearDescribeAutoEquipDecision({ rarity = 2, bop = 1 }, false, 10, db), "Equipping.", "allowed bind cell equips")

env.TyGearDB = {
	Enabled = false,
	AutoConfirmBindingBoPGreens = true,
	AutoConfirmBindingBoEGreens = true,
	AutoConfirmBindingBoPBlues = true,
	AutoConfirmBindingBoEBlues = true,
	AutoConfirmBindingBoPEpics = true,
	AutoConfirmBindingBoEEpics = true,
}
env.TyGearMigrateEnabledIntoBindingGrid()
eq(env.TyGearDB.Enabled, nil, "old Enabled key is cleared")
eq(env.TyGearDB.AutoConfirmBindingBoPGreens, false, "Enabled false turns off BoP greens")
eq(env.TyGearDB.AutoConfirmBindingBoEEpics, false, "Enabled false turns off BoE epics")
eq(env.TyGearAnyAutoEquipBindingEnabled(env.TyGearDB), false, "Enabled false leaves no binding cells on")

env.TyGearDB = {
	Enabled = true,
	AutoConfirmBindingBoPGreens = true,
	AutoConfirmBindingBoEGreens = false,
}
env.TyGearMigrateEnabledIntoBindingGrid()
eq(env.TyGearDB.Enabled, nil, "Enabled true is cleared without changing cells")
eq(env.TyGearDB.AutoConfirmBindingBoPGreens, true, "Enabled true keeps BoP greens")
eq(env.TyGearDB.AutoConfirmBindingBoEGreens, false, "Enabled true keeps BoE greens off")

env.TyGearDB = { AutoConfirmBinding = true }
env.TyGearMigrateVendorAndBindingOptions()
eq(env.TyGearDB.AutoConfirmBinding, nil, "old lower-rarity soulbind key is cleared")
eq(env.TyGearDB.AutoConfirmBindingGreens, nil, "old greens soulbind key is cleared")
eq(env.TyGearDB.AutoConfirmBindingBoPGreens, true, "old lower-rarity soulbind becomes BoP greens")
eq(env.TyGearDB.AutoConfirmBindingBoEGreens, true, "old lower-rarity soulbind becomes BoE greens")

env.TyGearDB = { AutoConfirmBindingGreens = false }
env.TyGearMigrateVendorAndBindingOptions()
eq(env.TyGearDB.AutoConfirmBindingGreens, nil, "single greens soulbind key is cleared")
eq(env.TyGearDB.AutoConfirmBindingBoPGreens, false, "single greens soulbind becomes BoP greens")
eq(env.TyGearDB.AutoConfirmBindingBoEGreens, false, "single greens soulbind becomes BoE greens")

env.TyGearDB = { AutoSellUnsuitableWhites = true }
env.TyGearMigrateVendorAndBindingOptions()
eq(env.TyGearDB.AutoSellUnsuitableWhites, nil, "old unsuitable white sell key is cleared")
eq(env.TyGearDB.WhiteGearSellMode, "unsuitable", "unsuitable checkbox becomes Unsuitable only")

env.TyGearDB = { AutoSellAllWhiteGear = true, AutoSellUnsuitableWhites = true }
env.TyGearMigrateVendorAndBindingOptions()
eq(env.TyGearDB.AutoSellAllWhiteGear, nil, "old all-white sell key is cleared")
eq(env.TyGearDB.WhiteGearSellMode, "all", "all-white checkbox wins over unsuitable")

env.TyGearDB = { AutoSellAllWhiteGear = false, AutoSellUnsuitableWhites = false }
env.TyGearMigrateVendorAndBindingOptions()
eq(env.TyGearDB.WhiteGearSellMode, "off", "disabled white sell checkboxes become Don't sell")

eq(env.TyGearNormalizeWhiteGearSellMode("All common gear"), "all", "menu label All common gear maps to all")
eq(env.TyGearNormalizeWhiteGearSellMode("Unsuitable only"), "unsuitable", "menu label Unsuitable only maps to unsuitable")
eq(env.TyGearNormalizeWhiteGearSellMode("Don't sell"), "off", "menu label Don't sell maps to off")
eq(env.TyGearWhiteGearSellModeSells("unsuitable"), true, "Unsuitable only sells whites")
eq(env.TyGearWhiteGearSellModeSells("all"), true, "All common gear sells whites")
eq(env.TyGearWhiteGearSellModeSells("off"), false, "Don't sell does not sell whites")
eq(env.TyGearWhiteGearSellModeSellsAll("all"), true, "All common gear sells every white gear piece")
eq(env.TyGearWhiteGearSellModeSellsAll("unsuitable"), false, "Unsuitable only does not sell every white gear piece")
eq(env.TyGearWhiteGearSellModeIsSelected("All common gear", "all"), true, "label and value count as the same All common gear choice")

print("bind roll options: ok")
