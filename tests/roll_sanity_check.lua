-- Shared loot-roll decision for live rolls and Roll Sanity Check.
-- Run with: lua5.1 tests/roll_sanity_check.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()
local body = assert(source:match("%-%- tygear%-roll%-sanity:begin\n(.-)\n%-%- tygear%-roll%-sanity:end"), "roll-sanity block missing")

local env = {
	type = type,
	string = string,
	tonumber = tonumber,
	tostring = tostring,
	ipairs = ipairs,
	pairs = pairs,
	math = math,
	select = select,
	L = setmetatable({}, { __index = function(_, key) return key end }),
	GREEN_FONT_COLOR_CODE = "|cff00ff00",
	RED_FONT_COLOR_CODE = "|cffff2020",
	FONT_COLOR_CODE_CLOSE = "|r",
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

local function explain(facts)
	return env.TyGearExplainRollDecision(facts)
end

eq(env.TyGearRollTypeNeed, 1, "NEED is roll type 1")
eq(env.TyGearRollTypeGreed, 2, "GREED is roll type 2")
eq(env.TyGearRollSanityDrawCount, 10, "each section draws 10 samples")
eq(env.TyGearRollSanityPools.trash == nil, true, "trash pool is removed")
eq(#env.TyGearRollSanityPools.dungeon > 0, true, "dungeon pool is populated")
eq(#env.TyGearRollSanityPools.raid > 0, true, "raid pool is populated")

eq(env.TyGearRollSanityMaxCopies(nil), 1, "missing info allows one copy")
eq(env.TyGearRollSanityMaxCopies({ unique = true }), 1, "unique items allow one copy")
eq(env.TyGearRollSanityMaxCopies({ numEquippable = 2 }), 2, "numEquippable wins")
eq(env.TyGearRollSanityMaxCopies({ validGearSlots = { 1, 2 } }), 2, "slot count is the fallback")

eq(env.TyGearRollSanityWillAutoRoll(nil, {}), false, "no roll type never auto-rolls")
eq(env.TyGearRollSanityWillAutoRoll(1, { autoRollEnabled = true }), true, "NEED auto-rolls when enabled")
eq(env.TyGearRollSanityWillAutoRoll(1, { autoRollEnabled = true, neverAutoNeed = true }), false, "Never auto-need blocks NEED")
eq(env.TyGearRollSanityWillAutoRoll(1, { autoRollEnabled = false, neverAutoNeed = true, onNeedList = true }), true, "Need List still NEEDs")
eq(env.TyGearRollSanityWillAutoRoll(2, { autoRollEnabled = false }), false, "GREED stays manual when rolling is off")
eq(env.TyGearRollSanityWillAutoRoll(2, { autoRollEnabled = false, onGreedList = true }), true, "Greed List still GREEDs")
eq(env.TyGearRollSanityWillAutoRoll(2, { autoRollEnabled = true, neverAutoNeed = true }), true, "Never auto-need still GREEDs")

local none = explain({ info = nil })
eq(none.rollType, nil, "no info does not roll")
eq(none.reason, "no_info", "no info reason")
eq(none.willRoll, false, "no info is not automatic")

eq(explain({ info = {}, noWeights = true }).reason, "no_weights", "missing weights")
eq(explain({ info = { isGear = true }, ignored = true }).reason, "ignored", "ignored list")
eq(explain({ info = { isMount = true } }).reason, "mount", "mounts stay manual")
eq(explain({ info = { isPattern = true } }).reason, "pattern", "patterns stay manual")
eq(explain({ info = { isTrinket = true, isGear = true }, wouldNeed = true, canNeed = true, autoRollEnabled = true }).reason, "trinket", "trinkets stay manual")
eq(explain({ info = { isTrinket = true, isGear = true }, wouldNeed = true, canNeed = true, autoRollEnabled = true }).willRoll, false, "trinkets do not auto-roll")
eq(explain({ info = { isJunk = true }, rollOnNonGearLoot = true, autoRollEnabled = true }).reason, "junk", "junk stays manual")
eq(explain({ info = { isJunk = true }, onNeedList = true, autoRollEnabled = true }).willRoll, false, "junk stays manual even on the Need List")

local classGreed = explain({
	info = { classCannotUseWeapon = true, unusable = true, rarity = 2 },
	autoRollEnabled = true,
})
eq(classGreed.rollType, 2, "unusable weapon type GREEDs")
eq(classGreed.reason, "class_cannot_use", "unusable weapon reason")
eq(classGreed.willRoll, true, "unusable weapon auto-GREEDs when rolling is on")

local classGreedOff = explain({
	info = { classCannotUseWeapon = true, unusable = true, rarity = 2 },
	autoRollEnabled = false,
})
eq(classGreedOff.rollType, 2, "unusable weapon still evaluates GREED when rolling is off")
eq(classGreedOff.willRoll, false, "unusable weapon stays manual when rolling is off")
eq(classGreedOff.reason, "auto_roll_off", "page shows the gate when rolling is off")
eq(classGreedOff.decisionReason, "class_cannot_use", "chat still uses class-cannot-use")

local classManual = explain({
	info = { classCannotUseWeapon = true, unusable = true, boe = true, rarity = 4 },
})
eq(classManual.rollType, nil, "unusable BoE epic stays manual")
eq(classManual.reason, "class_cannot_use", "unusable BoE epic reason")

eq(explain({ info = { professionSkillBonus = true } }).reason, "profession", "profession bonus stays manual")
eq(explain({ info = { isGear = true }, slotsProtected = true }).reason, "protected_slots", "ignored slots stay manual")
eq(explain({ info = { isGear = false }, rollOnNonGearLoot = false }).reason, "non_gear", "non-gear with option off")
eq(explain({
	info = { isGear = false },
	rollOnNonGearLoot = true,
	onGreedList = true,
	autoRollEnabled = true,
}).reason, "greed_list", "non-gear on the Greed List still GREEDs")

local greedList = explain({
	info = { isGear = true },
	onGreedList = true,
	wouldNeed = true,
	autoRollEnabled = true,
})
eq(greedList.rollType, 2, "Greed List GREEDs even on an upgrade")
eq(greedList.reason, "greed_list", "Greed List reason")
eq(greedList.willRoll, true, "Greed List auto-rolls")

local needList = explain({
	info = { isGear = true },
	onNeedList = true,
	wouldNeed = true,
	canNeed = true,
	autoRollEnabled = false,
})
eq(needList.rollType, 1, "Need List NEEDs")
eq(needList.reason, "need_list", "Need List reason")
eq(needList.willRoll, true, "Need List auto-rolls even when rarity rolling is off")

local alwaysNeed = explain({
	info = { isGear = true, rarity = 2 },
	alwaysNeedByMode = true,
	wouldNeed = false,
	canNeed = true,
	autoRollEnabled = true,
})
eq(alwaysNeed.rollType, 1, "Always Need NEEDs non-upgrades")
eq(alwaysNeed.reason, "always_need", "Always Need reason")

local alreadyOwn = explain({
	info = { isGear = true, unique = true },
	wouldNeed = true,
	canNeed = true,
	copiesOwned = 1,
	autoRollEnabled = true,
})
eq(alreadyOwn.rollType, 2, "already owned unique GREEDs")
eq(alreadyOwn.reason, "already_own", "already owned reason")

local upgrade = explain({
	info = { isGear = true },
	wouldNeed = true,
	canNeed = true,
	autoRollEnabled = true,
})
eq(upgrade.rollType, 1, "upgrade NEEDs")
eq(upgrade.reason, "upgrade", "upgrade reason")
eq(upgrade.willRoll, true, "upgrade auto-rolls")
eq(upgrade.decisionReason, "upgrade", "decisionReason matches when gates allow")

local offspec = explain({
	info = { isGear = true },
	wouldNeed = false,
	canNeed = true,
	autoRollEnabled = true,
	secondarySpecActive = true,
	offspecBagUpgrade = true,
})
eq(offspec.rollType, nil, "offspec does not roll immediately")
eq(offspec.waitForOffspec, true, "offspec waits for others to greed")
eq(offspec.willRoll, false, "offspec wait is not an automatic roll yet")
eq(offspec.reason, "offspec", "offspec reason")

eq(explain({
	info = { isGear = true, boe = true, rarity = 3 },
	wouldNeed = false,
	leaveNonUpgrade = true,
}).reason, "leave_non_upgrade", "Need if upgrade leaves BoE non-upgrades")

eq(explain({
	info = { isGear = true },
	wouldNeed = true,
	canNeed = false,
	autoRollEnabled = true,
}).reason, "cannot_need", "NEED unavailable GREEDs")

local notUpgrade = explain({
	info = { isGear = true },
	wouldNeed = false,
	autoRollEnabled = true,
})
eq(notUpgrade.willRoll, true, "non-upgrade auto-GREEDs when rolling is on")
eq(notUpgrade.rollType, 2, "non-upgrade GREEDs")
eq(notUpgrade.reason, "not_upgrade", "non-upgrade reason")

local neverNeed = explain({
	info = { isGear = true },
	wouldNeed = true,
	canNeed = true,
	autoRollEnabled = true,
	neverAutoNeed = true,
})
eq(neverNeed.rollType, 1, "Never auto-need still evaluates NEED")
eq(neverNeed.willRoll, false, "Never auto-need does not send NEED")
eq(neverNeed.reason, "never_auto_need", "queue gate reason is never_auto_need")
eq(neverNeed.decisionReason, "upgrade", "chat still uses the decision reason")

local rollOff = explain({
	info = { isGear = true, rarity = 4, bop = true },
	wouldNeed = true,
	canNeed = true,
	autoRollEnabled = false,
})
eq(rollOff.rollType, 1, "disabled rarity still evaluates NEED")
eq(rollOff.willRoll, false, "disabled rarity does not send the roll")
eq(rollOff.reason, "auto_roll_off", "queue gate reason is auto_roll_off")
eq(rollOff.decisionReason, "upgrade", "chat still uses the decision reason")

eq(env.TyGearRollSanityOutcomeText(upgrade), "|cff00ff00Automatic NEED|r", "automatic NEED label")
eq(env.TyGearRollSanityOutcomeText(notUpgrade), "|cffff2020Automatic GREED|r", "automatic GREED label")
eq(env.TyGearRollSanityOutcomeText(rollOff), "Manual Roll", "gated NEED is Manual Roll")
eq(env.TyGearRollSanityOutcomeText(offspec), "Offspec NEED after others greed", "offspec label")
eq(env.TyGearRollSanityReasonText(upgrade), "Main-spec upgrade", "upgrade reason text")
eq(env.TyGearRollSanityReasonText(neverNeed), "Never auto-need; only greed", "never-need reason text")
eq(env.TyGearRollSanityBindLabel({ bop = true }), "Bind on Pickup", "BoP tag")
eq(env.TyGearRollSanityBindLabel({ boe = true }), "Bind on Equip", "BoE tag")
eq(env.TyGearRollSanityBindLabel({}), "", "unbound has no tag")

eq(#env.TyGearRollSanityDrawFrom({}, 10), 0, "empty pool draws nothing")
eq(#env.TyGearRollSanityDrawFrom({ 1, 2, 3 }, 10), 3, "draw cannot exceed the pool")
eq(#env.TyGearRollSanityDrawFrom({ 1, 2, 3, 4, 5 }, 2), 2, "draw honors count")
eq(#env.TyGearRollSanityDrawFrom({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 }), 10, "default draw is 10")

local sequential = 0
local picks = env.TyGearRollSanityDrawFrom({ 10, 20, 30 }, 3, function(n)
	sequential = sequential + 1
	if sequential > n then return n end
	return sequential
end)
eq(#picks, 3, "injected random still returns the whole pool")
local seen = {}
for i = 1, #picks do
	seen[picks[i]] = true
end
eq(seen[10] and seen[20] and seen[30], true, "draw keeps every pool item")

print("ok")
