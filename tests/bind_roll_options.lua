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

local off = {
	AutoConfirmBindingBoPGreens = false,
	AutoConfirmBindingBoEGreens = false,
	AutoConfirmBindingBoPBlues = false,
	AutoConfirmBindingBoEBlues = false,
	AutoConfirmBindingBoPEpics = false,
	AutoConfirmBindingBoEEpics = false,
}
eq(env.TyGearShouldAutoEquipItem({ rarity = 3, soulbound = 1, bop = 1 }, off), true, "soulbound untradeable blue equips with the cell off")
eq(env.TyGearShouldAutoEquipItem({ rarity = 4, soulbound = 1, bop = 1 }, off), true, "soulbound untradeable epic equips with the cell off")
eq(env.TyGearShouldAutoEquipItem({ rarity = 3, soulbound = 1, bop = 1, tradeable = 1 }, off), false, "tradeable soulbound blue stays on the cell")
eq(env.TyGearShouldAutoEquipItem({ rarity = 4, soulbound = 1, tradeable = 1 }, off), false, "tradeable soulbound epic stays on the cell")
eq(env.TyGearShouldAutoEquipItem({ rarity = 3, soulbound = 1, tradeableUnknown = 1 }, off), false, "unreadable trade timer stays on the cell")
eq(env.TyGearShouldAutoEquipItem({ rarity = 2, soulbound = 1, bop = 1 }, off), false, "soulbound greens still follow the cell")
eq(env.TyGearShouldAutoEquipItem({ rarity = 3, bop = 1 }, off), false, "BoP blue that is not yet soulbound follows the cell")
eq(env.TyGearShouldAutoEquipItem({ rarity = 3, boe = 1 }, off), false, "BoE blue follows the cell")
eq(env.TyGearShouldAutoEquipItem({ rarity = 3, soulbound = 1, bop = 1, tradeable = 1 }, { AutoConfirmBindingBoPBlues = true }), true, "tradeable soulbound blue still equips when the cell is on")
eq(env.TyGearDescribeAutoEquipDecision({ rarity = 3, soulbound = 1 }, false, 16, off), "Equipping.", "soulbound untradeable blue says Equipping")
eq(env.TyGearDescribePairAutoEquipDecision({ rarity = 3, soulbound = 1 }, { rarity = 3, boe = 1 }, false, 16, off), "Equipping.", "one soulbound weapon in a pair is enough to equip")
eq(env.TyGearDescribePairAutoEquipDecision({ rarity = 3, boe = 1 }, { rarity = 4, boe = 1 }, false, 16, off), "Would equip if automatic equipping for this rarity and bind type was enabled.", "a pair with no allowed item keeps the bind-cell message")
eq(env.TyGearDescribePairAutoEquipDecision({ rarity = 3, soulbound = 1 }, { rarity = 3, soulbound = 1 }, true, 16, off), "Would equip, but slot 16 is locked.", "locked weapon slot still wins for a soulbound pair")

-- Mixed equipbatch: BoP blue cell off must skip the blue and keep the green.
local mixedDb = {
	AutoConfirmBindingBoPGreens = true,
	AutoConfirmBindingBoEGreens = true,
	AutoConfirmBindingBoPBlues = false,
	AutoConfirmBindingBoEBlues = false,
	AutoConfirmBindingBoPEpics = false,
	AutoConfirmBindingBoEEpics = false,
}
eq(env.TyGearItemWouldNeedEquipBindConfirm({ rarity = 3, bop = 1 }), true, "unbound BoP blue needs an equip-bind confirm")
eq(env.TyGearItemWouldNeedEquipBindConfirm({ rarity = 3, soulbound = 1, bop = 1, tradeable = 1 }), true, "tradeable soulbound blue needs a tradeable-bind confirm")
eq(env.TyGearItemWouldNeedEquipBindConfirm({ rarity = 3, soulbound = 1, bop = 1 }), false, "soulbound untradeable blue does not need a bind confirm")
eq(env.TyGearMayAutoEquipWithoutBlockedBind({ rarity = 2, bop = 1 }, mixedDb), true, "BoP green still auto-equips when its cell is on")
eq(env.TyGearMayAutoEquipWithoutBlockedBind({ rarity = 3, bop = 1 }, mixedDb), false, "BoP blue is blocked when its soulbind cell is off")
eq(env.TyGearMayAutoEquipWithoutBlockedBind({ rarity = 3, soulbound = 1, bop = 1, tradeable = 1 }, mixedDb), false, "tradeable BoP blue stays blocked when its cell is off")
eq(env.TyGearMayAutoEquipWithoutBlockedBind({ rarity = 3, soulbound = 1, bop = 1 }, mixedDb), true, "soulbound untradeable blue still equips without a bind dialog")
-- Poor/common always auto-equip (no soulbind cell). BoE greys must not be dropped by the
-- bind-batch gate, or chat says "Equipping." while the piece never enters equipbatch.
eq(env.TyGearItemWouldNeedEquipBindConfirm({ rarity = 0, boe = 1 }), true, "BoE grey needs an equip-bind confirm")
eq(env.TyGearMayAutoEquipWithoutBlockedBind({ rarity = 0, boe = 1 }, mixedDb), true, "BoE grey still auto-equips with no soulbind cell")
eq(env.TyGearMayAutoEquipWithoutBlockedBind({ rarity = 1, boe = 1 }, mixedDb), true, "BoE white still auto-equips with no soulbind cell")
eq(env.TyGearMayAutoEquipWithoutBlockedBind({ rarity = 0, bop = 1 }, off), true, "BoP grey equips even when every bind cell is off")
eq(env.TyGearDescribeAutoEquipDecision({ rarity = 0, boe = 1 }, false, 3, mixedDb), "Equipping.", "BoE grey chat matches the equipbatch gate")
eq(env.TyGearShouldAutoConfirmEquipBind(0, true, false, false, 1744, mixedDb), true, "EQUIP_BIND_* confirms for BoE greys")
eq(env.TyGearShouldAutoConfirmEquipBind(1, true, false, false, 8, mixedDb), true, "EQUIP_BIND_* confirms for BoE whites")
eq(env.TyGearShouldAutoConfirmBinding(0, true, nil, mixedDb), false, "soulbind grid still has no grey cell")
local greyPiece = { info = { id = 1744, rarity = 0, boe = 1 }, replaceSlot = 3 }
local keptGrey = env.TyGearSelectAutoEquipBatchPieces({ greyPiece }, mixedDb)
eq(#keptGrey, 1, "equipbatch keeps a BoE grey upgrade")
eq(keptGrey[1], greyPiece, "kept piece is the BoE grey")
local greenPiece = { info = { id = 100, rarity = 2, bop = 1 }, replaceSlot = 5 }
local bluePiece = { info = { id = 200, rarity = 3, bop = 1 }, replaceSlot = 6 }
local tradeableBlue = { info = { id = 201, rarity = 3, soulbound = 1, bop = 1, tradeable = 1 }, replaceSlot = 7 }
local kept, skipped = env.TyGearSelectAutoEquipBatchPieces({ greenPiece, bluePiece, tradeableBlue }, mixedDb)
eq(#kept, 1, "mixed batch keeps only the green")
eq(kept[1], greenPiece, "kept piece is the green upgrade")
eq(#skipped, 2, "mixed batch skips both blocked blues")
eq(bluePiece.skipped, 1, "unbound BoP blue is marked skipped")
eq(tradeableBlue.skipped, 1, "tradeable BoP blue is marked skipped")
eq(bluePiece.skipReason, "binding", "skip reason is binding")
local onlyGreen = env.TyGearSelectAutoEquipBatchPieces({ greenPiece }, mixedDb)
eq(#onlyGreen, 1, "a green-only batch still equips")

env.ITEM_SOULBOUND = "Soulbound"
env.BIND_TRADE_TIME_REMAINING = "You may trade this item with players that were also eligible to loot this item for the next %s (including time offline)."
eq(env.TyGearTextIsSoulbound("Soulbound"), true, "Soulbound line")
eq(env.TyGearTextIsSoulbound("Binds when picked up"), false, "BoP wording is not already soulbound")
eq(env.TyGearTextIsTradeableBind("You may trade this item with players that were also eligible to loot this item for the next 2 hrs (including time offline)."), true, "trade timer matches the global prefix")
eq(env.TyGearTextIsTradeableBind("Main Hand"), false, "weapon slot is not a trade timer")

local function readTooltip(lines)
	local info = { rarity = 3 }
	for _, line in ipairs(lines) do
		if line == false then
			env.TyGearNoteOwnedBindLine(info, nil, true)
		else
			env.TyGearNoteOwnedBindLine(info, line, false)
		end
	end
	env.TyGearFinishOwnedBindFlags(info)
	return info
end

local bound = readTooltip({ "Butcher's Cleaver", "Soulbound", "Main Hand", "Sword" })
eq(bound.soulbound, 1, "tooltip Soulbound sets the flag")
eq(bound.tradeable, nil, "no trade line leaves tradeable unset")
eq(env.TyGearShouldAutoEquipItem(bound, off), true, "parsed soulbound blue equips")

local tradeableItem = readTooltip({
	"Butcher's Cleaver",
	"Soulbound",
	"You may trade this item with players that were also eligible to loot this item for the next 1 hour 30 min (including time offline).",
	"Main Hand",
})
eq(tradeableItem.tradeable, 1, "trade timer sets tradeable")
eq(env.TyGearShouldAutoEquipItem(tradeableItem, off), false, "parsed tradeable blue does not equip")

local hidden = readTooltip({ "Butcher's Cleaver", "Soulbound", false, "Sword" })
eq(hidden.tradeableUnknown, 1, "secret line after Soulbound hides the trade timer")
eq(env.TyGearShouldAutoEquipItem(hidden, off), false, "hidden trade timer does not equip")

local laterSecret = readTooltip({ "Butcher's Cleaver", "Soulbound", "Main Hand", "Sword", false })
eq(laterSecret.tradeableUnknown, nil, "a secret stat line after the bind window is not a trade timer")
eq(env.TyGearShouldAutoEquipItem(laterSecret, off), true, "secret stats still allow a soulbound blue")

env.C_Item = { IsBound = function() return true end }
local fromApi = { rarity = 4, itemLocation = {} }
env.TyGearFinishOwnedBindFlags(fromApi)
eq(fromApi.soulbound, 1, "IsBound marks the item soulbound")
eq(fromApi.tradeableUnknown, 1, "IsBound without a tooltip does not prove it is untradeable")
eq(env.TyGearShouldAutoEquipItem(fromApi, off), false, "API-only soulbound epic stays gated")

local readable = { rarity = 4, itemLocation = {} }
env.TyGearNoteOwnedBindLine(readable, "Cleaver", false)
env.TyGearNoteOwnedBindLine(readable, "Item Level 45", false)
env.TyGearNoteOwnedBindLine(readable, "Main Hand", false)
env.TyGearFinishOwnedBindFlags(readable)
eq(readable.soulbound, 1, "readable tooltip plus IsBound is soulbound")
eq(readable.tradeableUnknown, nil, "readable tooltip with no trade line is untradeable")
eq(env.TyGearShouldAutoEquipItem(readable, off), true, "IsBound epic with a readable tooltip equips")

env.BIND_TRADE_TIME_REMAINING = "You may trade this item for the next %1$s."
eq(env.TyGearTextIsTradeableBind("You may trade this item for the next 2 hours."), true, "positional format prefix still matches")

env.ITEM_CREATED_BY = "|cff00ff00<Made by %s>|r"
eq(env.TyGearMadeByNameFromText("|cff00ff00<Made by First Last>|r"), "First Last", "maker name keeps both words")
eq(env.TyGearMadeByNameFromText("<Made by Ty>"), "Ty", "plain maker line")
eq(env.TyGearMadeByNameFromText("Binds when equipped"), nil, "bind line is not a maker")
env.ITEM_CREATED_BY = "<Hergestellt von %1$s>"
eq(env.TyGearMadeByNameFromText("<Hergestellt von First Last>"), "First Last", "localized positional maker line")
env.ITEM_CREATED_BY = "<Made by %s>"

local function resetCraftedSession()
	env.TyGearCraftedGearLeftInBags = {}
	env.TyGearCraftedGearEquipAllowed = {}
	env.TyGearCraftedGearAnnounced = {}
end
resetCraftedSession()

local craftedOff = {
	AutoConfirmBindingBoEGreens = true,
	AutoConfirmBindingCraftedGreens = false,
	AutoConfirmBindingCraftedBlues = false,
	AutoConfirmBindingCraftedEpics = false,
}
local craftedGreen = { id = 4242, rarity = 2, boe = 1, madeBy = "First Last" }
eq(env.TyGearItemIsUnboundCraftedGear(craftedGreen), true, "unbound BoE with a maker is crafted gear")
eq(env.TyGearItemIsUnboundCraftedGear({ id = 1, rarity = 2, boe = 1 }), false, "BoE without a maker is not crafted")
eq(env.TyGearItemIsUnboundCraftedGear({ id = 1, rarity = 2, boe = 1, madeBy = "First Last", soulbound = 1 }), false, "soulbound crafted gear is not the crafted column")
eq(env.TyGearShouldAutoEquipItem(craftedGreen, craftedOff), false, "unchecked crafted green does not auto-equip")
eq(env.TyGearShouldPromptForCraftedGear(craftedGreen, craftedOff), true, "unchecked crafted green asks first")
eq(env.TyGearShouldAutoEquipItem({ id = 7, rarity = 2, boe = 1 }, craftedOff), true, "a normal BoE green still follows the BoE cell")
eq(env.TyGearShouldAutoEquipItem({ id = 8, rarity = 1, boe = 1, madeBy = "First Last" }, craftedOff), true, "crafted whites still auto-equip")
eq(env.TyGearShouldAutoEquipItem(craftedGreen, { AutoConfirmBindingBoEGreens = false, AutoConfirmBindingCraftedGreens = true }), true, "checked crafted cell equips even when the BoE cell is off")
eq(env.TyGearDescribeAutoEquipDecision(craftedGreen, false, 5, craftedOff), "Asking before equipping this crafted bind-on-equip item.", "unchecked crafted cell asks")
eq(env.TyGearShouldAutoEquipItem({ id = 9, rarity = 3, soulbound = 1, bop = 1, boe = 1, madeBy = "First Last" }, craftedOff), true, "soulbound crafted blue still equips")

env.TyGearRememberCraftedGearLeftInBags(craftedGreen)
eq(env.TyGearCraftedGearWasLeftInBags(craftedGreen), true, "leave in bags is remembered by item id")
eq(env.TyGearCraftedGearWasLeftInBags({ id = 4242, rarity = 2, boe = 1, madeBy = "First Last" }), true, "another copy of that item id stays remembered")
eq(env.TyGearShouldPromptForCraftedGear({ id = 4242, rarity = 2, boe = 1, madeBy = "First Last" }, craftedOff), false, "remembered item id is not asked again")
eq(env.TyGearShouldAutoEquipItem({ id = 4242, rarity = 2, boe = 1, madeBy = "First Last" }, craftedOff), false, "remembered item id stays in bags")
eq(env.TyGearDescribeAutoEquipDecision({ id = 4242, rarity = 2, boe = 1, madeBy = "First Last" }, false, 5, craftedOff), "Staying in your bags for this login.", "remembered item explains the skip")
eq(env.TyGearShouldPromptForCraftedGear({ id = 99, rarity = 2, boe = 1, madeBy = "First Last" }, craftedOff), true, "a different item id still asks")

resetCraftedSession()
env.TyGearAllowCraftedGearEquip(craftedGreen)
eq(env.TyGearShouldAutoEquipItem(craftedGreen, craftedOff), true, "Equip confirms this item id")
eq(env.TyGearShouldPromptForCraftedGear(craftedGreen, craftedOff), false, "a confirmed equip does not ask again")
env.TyGearClearCraftedGearEquipAllow(craftedGreen)
eq(env.TyGearShouldAutoEquipItem(craftedGreen, craftedOff), false, "clearing the confirm returns to asking")

-- EQUIP_BIND_* must not OR the BoE cell with Crafted. Unchecked Crafted refuses even when BoE is on.
resetCraftedSession()
eq(env.TyGearIsUnboundCraftedBindCandidate(2, true, "First Last"), true, "BoE green with a maker is a crafted bind candidate")
eq(env.TyGearIsUnboundCraftedBindCandidate(2, true, nil), false, "BoE without a maker is not crafted for bind")
eq(env.TyGearShouldAutoConfirmEquipBind(2, true, false, true, 4242, craftedOff), false, "unchecked Crafted refuses bind even when BoE greens is on")
eq(env.TyGearShouldAutoConfirmEquipBind(2, true, false, false, 4242, craftedOff), true, "non-crafted BoE green still follows the BoE cell")
eq(env.TyGearShouldAutoConfirmEquipBind(2, true, false, true, 4242, {
	AutoConfirmBindingBoEGreens = false,
	AutoConfirmBindingCraftedGreens = true,
}), true, "checked Crafted confirms bind even when BoE is off")
eq(env.TyGearShouldAutoConfirmEquipBind(2, true, false, false, 4242, {
	AutoConfirmBindingBoEGreens = false,
	AutoConfirmBindingCraftedGreens = true,
}), false, "Crafted on does not confirm non-crafted BoE when BoE is off")
env.TyGearAllowCraftedGearEquip(4242)
eq(env.TyGearShouldAutoConfirmEquipBind(2, true, false, true, 4242, craftedOff), true, "prompt Equip still confirms bind with Crafted off")
eq(env.TyGearItemIDKnownAsCraftedSession(4242), true, "allowed item id is known as crafted this login")
resetCraftedSession()
env.TyGearCraftedGearAnnounced[4242] = true
eq(env.TyGearItemIDKnownAsCraftedSession(4242), true, "announced item id is known as crafted this login")
eq(env.TyGearShouldAutoConfirmEquipBind(2, true, false, true, 4242, craftedOff), false, "announced crafted still refuses bind when Crafted is off")

local noted = { rarity = 4, boe = 1 }
env.TyGearNoteMadeByLine(noted, "<Made by First Last>")
eq(noted.madeBy, "First Last", "tooltip maker line is stored")
env.TyGearNoteMadeByLine(noted, "<Made by Someone Else>")
eq(noted.madeBy, "First Last", "the first maker line wins")

print("bind roll options: ok")
