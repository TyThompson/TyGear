-- Forever Leveling BiS mode applies each live weight key to its matching item stat.
-- Run with: lua5.1 tests/flb_scoring.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a"):gsub("\r\n", "\n")
handle:close()

local function fn(name)
	return (assert(source:match("(function "..name.."%b().-\nend)\n"), name.." missing"))
end

local function tbl(name)
	return assert(source:match("("..name.." = %b{})"), name.." missing")
end

local env = setmetatable({
	E = 0.000001,
	IS_WOW_FOREVER = true,
	TOC_VERSION_CURRENT = 16001,
	TOC_VERSION_MOP = 50000,
	TOC_VERSION_WOTLK = 30000,
	INVSLOT_MAINHAND = 16,
	INVSLOT_OFFHAND = 17,
	INVSLOT_RANGED = 18,
	INVSLOT_TABARD = 19,
	Enum = {
		ItemClass = { Container = 1, Weapon = 2, Armor = 4 },
		ItemWeaponSubclass = { Wand = 19 },
		InventoryType = {
			IndexWeaponType = 13, IndexRangedType = 15, Index2HweaponType = 17,
			IndexWeaponoffhandType = 22, IndexThrownType = 25, IndexRangedrightType = 26,
		},
	},
	TyGearStatWeightSystemMythicSim = "MythicSim",
	TyGearStatWeightSystemPawn = "Pawn",
	TyGearStatWeightSystemForeverLevelingBIS = "ForeverLevelingBIS",
	TyGearStatWeightSystemPersonal = "Personal",
	TyGearDB = { StatWeightSystem = "ForeverLevelingBIS" },
	TyGearScoreCache = {},
	TyGearItemInfoByLink = {},
	maxPlayerLevel = 60,
	UnitLevel = function() return 28 end,
	UnitClassBase = function() return "PRIEST" end,
	TyGearPrint = function() end,
	TyGearApplyWeaponsPreference = function() end,
	TyGearEnsureWeaponWeights = function() end,
	TyGearIsPawnReady = function() return false end,
}, { __index = _G })
env._G = env

local function load(chunk)
	setfenv(chunk, env)
	chunk()
end

load(assert(loadfile(sourcePath.."TyGearFLBScoring.lua")))
load(assert(loadstring(table.concat({
	tbl("TyGearFLBStatKeyMap"),
	tbl("TyGearFLBSpecKeyByClass"),
	tbl("TyGearFLBWeaponsBySetup"),
	tbl("TyGearScoredStats"),
	fn("TyGearIsForeverLevelingBISReady"),
	fn("TyGearGetStatWeightSystem"),
	fn("TyGearMapSpecToForeverLevelingBIS"),
	fn("TyGearConvertForeverLevelingBISWeights"),
	fn("TyGearIsForeverLevelingBISBuildOf"),
	fn("TyGearGetForeverLevelingBISWeighting"),
	fn("TyGearUsingPawn"),
	fn("TyGearGetWeightSourceLabel"),
	fn("TyGearSetStatWeights"),
	fn("TyGearItemHasMeasurableStats"),
	fn("TyGearIsInvTypeRanged"),
	fn("TyGearRangedAttackPowerWeight"),
	fn("TyGearMeleeWeaponDamageBonusEP"),
	fn("TyGearGetWeaponSwingEP"),
	fn("TyGearDetermineItemScore"),
}, "\n"))))

local class, spec = "PRIEST", "Shadow"
function env.TyGearGetClassAndSpec() return class, class, spec, 5 end
function env.TyGearInvalidatePerformanceCaches()
	env.TyGearScoreCache = {}
	env.TyGearWeightingCacheKey = nil
end
local mythic = { Spirit = 0.5, SpellPower = 1, Armor = 0.001, weapon = { mh_dps = 0, oh_dps = 0 } }
function env.TyGearGetInternalWeighting() return mythic, "MythicSim" end
function env.TyGearGetPersonalWeighting() return { Spirit = 2, SpellPower = 3, weapon = { mh_dps = 0, oh_dps = 0 } } end

local apiStats = {}
function env.TyGearGetItemStatsTable(link) return apiStats[link] end

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end
local function near(actual, expected, label)
	if type(actual) ~= "number" or math.abs(actual - expected) > 0.0001 then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

local flbWeights, flbMain, flbAsked
env.ForeverLevelingBiS_API = {
	version = 9,
	GetSpec = function() return flbMain or "shadow", "held", class end,
	GetBuild = function(_, key)
		if key == "shadowpvp" then return { parent = "shadow" } end
	end,
	GetWeights = function(c, s)
		flbAsked = s
		return flbWeights
	end,
}

local function use(weights, c, s)
	class, spec = c or "PRIEST", s or "Shadow"
	flbWeights = weights
	env.TyGearWeightingCacheKey = nil
	env.TyGearSetStatWeights()
end

local nextId = 0
local function item(raw, lines, extra)
	nextId = nextId + 1
	local info = { id = nextId, link = "item:"..nextId, classID = 4, invType = 1, isGear = 1 }
	for k, v in pairs(extra or {}) do info[k] = v end
	apiStats[info.link] = raw
	for _, line in ipairs(lines or {}) do
		env.TyGearFLBReadTooltipLine(info, (line:lower():gsub(",", "")))
	end
	env.TyGearFLBBuildItemStats(info, raw)
	return info
end

local function score(info, slot)
	return env.TyGearDetermineItemScore(info, slot)
end

local function wand(dps, speed)
	return { classID = 2, subclassID = 19, invType = 26, isRangedWeapon = 1, DPS = dps, WeaponSpeed = speed }
end

-- Gravestone Scepter beats Sizzle Stick for a Shadow priest.
use({ sta = 0.2, int = 0.3, spi = 0.2, splpwr = 1, spldmg = 1, shasplpwr = 1, rangedDps = 0.5 })
local sizzle = item({ ITEM_MOD_SPELL_POWER_SHORT = 2, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 17.6 }, nil, wand(17.6, 1.7))
local grave = item({ ITEM_MOD_SPIRIT_SHORT = 3, ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT = 6, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 29 }, nil, wand(29, 1.5))
near(score(sizzle, 18), 2 + 17.6 * 0.5, "sizzle stick")
near(score(grave, 18), 6 + 3 * 0.2 + 29 * 0.5, "gravestone scepter")
assert(score(grave, 18) > score(sizzle, 18), "gravestone scepter beats sizzle stick")

-- The same wands read from tooltip lines alone.
local tipGrave = item(nil, {
	"Gravestone Scepter", "30 - 57 Shadow Damage Speed 1.50", "(29.0 damage per second)", "+3 Spirit",
	"Equip: Increases damage done by Shadow spells and effects by up to 6.",
}, wand(29, 1.5))
near(score(tipGrave, 18), score(grave, 18), "tooltip-only gravestone scepter")

-- Each school uses its own weight.
use({ splpwr = 1, spldmg = 1, shasplpwr = 0.6, firsplpwr = 0.4 }, "WARLOCK", "Destruction")
near(score(item({ ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT = 10 })), 6, "shadow share")
near(score(item({ ITEM_MOD_FIRE_DAMAGE_DONE_SHORT = 10 })), 4, "fire share")
near(score(item({ ITEM_MOD_FROST_DAMAGE_DONE_SHORT = 10 })), env.E, "unweighted school")
use({ splpwr = 1, spldmg = 1, holsplpwr = 1 }, "PALADIN", "Protection")
near(score(item(nil, { "Equip: Increases damage done by Holy spells and effects by up to 8." })), 8, "holy from tooltip")
use({ splpwr = 1, splheal = 1 }, "PRIEST", "Holy")
near(score(item({ ITEM_MOD_SPELL_HEALING_DONE_SHORT = 30, ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 10 })), 30, "healer healing only")
near(score(item(nil, { "Equip: Increases healing done by up to 30 and damage done by up to 10 for all magical spells and effects." })), 30, "healer tooltip pair")
near(score(item({ ITEM_MOD_SPELL_HEALING_DONE_SHORT = 5, ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 5 })), 5, "equal pair is spell power")
eq(item(nil, { "Equip: Increases healing done by up to 18 and damage done by up to 6 for all magical spells and effects while in Mountainous areas." }).flbStats.splheal, nil, "conditional effect skipped")

-- Ratings become percent; expertise and haste are weighted.
use({ critPct = 10, hitPct = 8, expPct = 6, hastePct = 4, dodgePct = 3, parryPct = 2, blockPct = 1, block = 0.5, rhitPct = 7 }, "WARRIOR", "Protection")
near(score(item({ ITEM_MOD_CRIT_RATING_SHORT = 14 })), 10, "crit rating")
near(score(item({ ITEM_MOD_HIT_RATING_SHORT = 15 })), 12, "hit rating")
near(score(item({ ITEM_MOD_EXPERTISE_RATING_SHORT = 10 })), 6, "expertise rating")
near(score(item({ ITEM_MOD_HASTE_RATING_SHORT = 20 })), 8, "haste rating")
near(score(item({ ITEM_MOD_DODGE_RATING_SHORT = 12 })), 3, "dodge rating")
near(score(item({ ITEM_MOD_PARRY_RATING_SHORT = 15 })), 2, "parry rating")
near(score(item({ ITEM_MOD_BLOCK_RATING_SHORT = 5 })), 1, "block chance rating")
near(score(item(nil, { "Equip: Improves your chance to get a critical strike by 1.0%." })), 10, "tooltip crit percent")
near(score(item({ ITEM_MOD_CRIT_RATING_SHORT = 14 }, { "Equip: Improves your chance to get a critical strike by 1.0%." })), 10, "crit counted once")
near(score(item(nil, { "Equip: Reduces chance to be Dodged or Parried by 1.0%." })), 6, "tooltip expertise")
near(score(item(nil, { "Equip: Increases your attack speed and casting speed by 2.0%." })), 8, "tooltip haste")
near(score(item(nil, { "Equip: Improves your chance to hit with ranged weapons by 1%." })), 7, "ranged hit")
near(score(item({ ITEM_MOD_HIT_RATING_SHORT = 10 }, { "Equip: Improves your chance to hit with ranged weapons by 1%." })), 7, "ranged hit reported as hit rating")
use({ critPct = 10, splpwr = 1 })
near(score(item(nil, { "Equip: Improves your chance to get a Critical Strike with Spells by 1%." })), 10, "spell-only crit for a caster")
near(score(item(nil, { "Equip: Improves your chance to get a Critical Strike with Melee and Ranged attacks by 1%." })), env.E, "weapon-only crit for a caster")
use({ block = 0.5 }, "WARRIOR", "Protection")
near(score(item({ ITEM_MOD_BLOCK_VALUE_SHORT = 10 }, { "30 Block", "Equip: Increases the Block Value of your shield by 10." })), 20, "shield block plus bonus")
use({ exprtng = 0.5 }, "WARRIOR", "Arms")
near(score(item({ ITEM_MOD_EXPERTISE_RATING_SHORT = 10 })), 5, "legacy expertise key")

-- Armor and bonus armor are separate.
use({ armor = 0.1, armorbonus = 0.2 }, "WARRIOR", "Protection")
near(score(item({ RESISTANCE0_NAME = 200 })), 20, "base armor")
near(score(item({ RESISTANCE0_NAME = 300 }, { "200 Armor", "+100 Armor" })), 40, "base plus bonus armor")
near(score(item({ RESISTANCE0_NAME = 120 }, { "+120 Armor" })), 24, "bonus armor only")

-- Attack power kinds stay separate.
use({ atkpwr = 1.2, rgdatkpwr = 1 }, "HUNTER", "Marksmanship")
near(score(item({ ITEM_MOD_ATTACK_POWER_SHORT = 10 })), 12, "attack power")
near(score(item({ ITEM_MOD_RANGED_ATTACK_POWER_SHORT = 10 })), 10, "ranged attack power")
use({ atkpwr = 1, feratkpwr = 0.5 }, "DRUID", "Feral")
near(score(item({ ITEM_MOD_MELEE_ATTACK_POWER_SHORT = 10 })), 5, "feral attack power")
use({ str = 1, agi = 1 }, "WARRIOR", "Arms")
near(score(item({ ITEM_MOD_STRENGTH_SHORT = 10, ITEM_MOD_AGILITY_SHORT = -4 })), 6, "negative stat")

-- Weapon DPS and speed.
local function weapon(dps, speed, invType, subclass)
	return item({ ITEM_MOD_DAMAGE_PER_SECOND_SHORT = dps }, nil,
		{ classID = 2, subclassID = subclass or 4, invType = invType or 13, DPS = dps, WeaponSpeed = speed })
end
use({ dps = 10, speed = -1, speedRef = 2.5, ohSpeed = 2, ohSpeedRef = 2.0 }, "ROGUE", "Combat")
near(score(weapon(20, 2.7), 16), 200 - 2, "negative speed weight on a one-hander")
near(score(weapon(20, 2.2), 17), 100 + 4, "off-hand defaults to half dps with its own speed")
near(score(weapon(20, 2.5, 15, 2), 18), env.E, "ranged weapon without rangedDps")
use({ dps = 1, speed = -10, speedRef = 2.0 }, "ROGUE", "Combat")
near(score(weapon(1, 3.0), 16), env.E, "weapon score floors at 0")
use({ dps = 10, speed = 1 }, "WARRIOR", "Arms")
near(score(weapon(10, 3.4, 17, 8), 19), 101, "two-hand default reference")
use({ rangedDps = 10, rangedSpeed = 0.5, rangedSpeedRef = 2.8 }, "HUNTER", "Marksmanship")
near(score(weapon(10, 3.0, 15, 2), 18), 101, "ranged speed")
use({ dps = 10, speedRef = 3.0, speedSlowA = 4, speedSlowB = 12, speedFastA = -2 }, "WARRIOR", "Arms")
near(score(weapon(10, 3.2), 16), 102, "curve first segment")
near(score(weapon(10, 3.6), 16), 108, "curve second segment")
near(score(weapon(10, 4.0), 16), 116, "curve past last point")
near(score(weapon(10, 2.6), 16), 98, "fast curve")
use({ dps = 12, speedRef = 2.4, ohDps = 6, ohSpeedRef = 2.0 }, "ROGUE", "Combat")
near(score(item(nil, { "Equip: +2 Weapon Damage." })), 16, "flat weapon damage")
use({ dps = 10, speed = 1, speedRef = 2.0 }, "ROGUE", "Combat")
local localized = { id = 5000, link = "item:5000", classID = 2, subclassID = 4, invType = 13 }
env.TyGearFLBReadTooltipLine(localized, "10 - 20 schaden tempo 220", "Tempo 2,20")
env.TyGearFLBBuildItemStats(localized, { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 10 })
near(score(localized, 16), 102, "localized weapon speed")
use({ dps = 10, dagger = -5 }, "ROGUE", "Combat")
near(score(weapon(10, 1.8, 13, 15), 16), 95, "dagger adjustment")

-- Permanent enchants add to the item's own stats.
use({ sta = 1, armorbonus = 0.1, str = 1, agi = 1, int = 1, spi = 1, splpwr = 2, splheal = 1, critPct = 10, manargn = 1, dps = 10 }, "WARRIOR", "Protection")
near(score(item({ ITEM_MOD_STAMINA_SHORT = 5 }, { "+5 Stamina", "Enchanted: Stamina +3" })), 8, "enchant adds to the same stat")
near(score(item(nil, { "Enchanted: Stamina +3 and Armor +24" })), 5.4, "two-stat enchant")
near(score(item(nil, { "Enchanted: +4 Intellect and +2 Spirit" })), 6, "number-first enchant")
near(score(item(nil, { "Enchanted: All Stats +1" })), 5, "all stats enchant")
near(score(item(nil, { "Enchanted: Healing Spells +16, Damage Spells +6" })), 22, "healing and damage enchant")
near(score(item(nil, { "Enchanted: Healing Spells +24" })), 32, "healing enchant")
near(score(item(nil, { "Enchanted: +1% Critical Strike Chance" })), 10, "percent enchant")
near(score(item(nil, { "Enchanted: Mana Regen 4 per 5 sec." })), 4, "mana regen enchant")
near(score(item({ ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 10 }, { "Enchanted: Weapon Damage +4" },
	{ classID = 2, subclassID = 8, invType = 17, WeaponSpeed = 2.0 }), 16), 120, "weapon damage enchant")
near(score(item(nil, { "Enchanted: Crusader" })), env.E, "named enchant adds no stats")
near(score(item(nil, { "Sharpened +3 (30 min)" })), env.E, "temporary enchant skipped")

-- School-only gear counts as measurable.
eq(env.TyGearItemHasMeasurableStats(item({ ITEM_MOD_HOLY_DAMAGE_DONE_SHORT = 5 })), true, "school damage is measurable")

-- A build picked in FLB is followed.
flbMain = "shadowpvp"
use({ splpwr = 1 })
eq(flbAsked, "shadowpvp", "follows the picked build")
local baseline = env.TyGearGetForeverLevelingBISWeighting("PRIEST", "Shadow")
eq(flbAsked, "shadow", "Personal baseline keeps the mapped spec")
eq(baseline.flb, nil, "Personal baseline has no FLB scorer")
flbMain = nil

-- Runtime fallback to MythicSim, then back to FLB.
use(nil)
eq(env.TyGearCurrentWeightSource, "MythicSim", "falls back to MythicSim")
eq(env.TyGearGetWeightSourceLabel(), "MythicSim", "fallback label")
eq(env.TyGearDB.StatWeightSystem, "ForeverLevelingBIS", "saved choice kept")
flbWeights = { spi = 1 }
env.TyGearSetStatWeights()
eq(env.TyGearCurrentWeightSource, "ForeverLevelingBIS", "returns to FLB")
near(score(grave, 18), 3, "FLB score after recovery")

-- MythicSim and Personal keep TyGear's own scorer.
local plain = { id = 999, link = "item:999", classID = 2, subclassID = 19, invType = 26, Spirit = 3, SpellPower = 2, DPS = 29 }
env.TyGearDB.StatWeightSystem = "MythicSim"
env.TyGearSetStatWeights()
near(score(plain, 18), 3.5, "MythicSim unchanged")
env.TyGearDB.StatWeightSystem = "Personal"
env.TyGearSetStatWeights()
near(score(plain, 18), 12, "Personal unchanged")

print("flb scoring: ok")
