-- The tooltip score breakdown comes from the same scoring as the total.
-- Run with: lua5.1 tests/score_breakdown.lua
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
	tbl("TyGearScorePartLabels"),
	tbl("TyGearPersonalStatFields"),
	fn("TyGearAddScorePart"),
	fn("TyGearAddPawnScoreParts"),
	fn("TyGearScorePartLabel"),
	fn("TyGearFormatScorePartNumber"),
	fn("TyGearGetScoreBreakdown"),
	fn("TyGearAddScoreBreakdownTooltip"),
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

function env.TyGearPersonalStatLabel(field) return field.label end

local function part(b, key)
	for _, p in ipairs(b.parts) do
		if p.key == key then return p end
	end
end

local function check(info, slot, label)
	local b = env.TyGearGetScoreBreakdown(info, slot)
	near(b.total, score(info, slot), label.." total")
	local sum = 0
	for _, p in ipairs(b.parts) do sum = sum + p.points end
	near(sum, b.total, label.." parts add up")
	return b
end

eq(source:find("ScoreBreakdownInTooltips = false,", 1, true) ~= nil, true, "off by default")
eq(source:find('["option"] = "ScoreBreakdownInTooltips"', 1, true) ~= nil, true, "option is listed")
eq(source:find("if TyGearDB.ScoreBreakdownInTooltips then\n\t\t\tTyGearAddScoreBreakdownTooltip(tooltip, info, scoreGearSlot)", 1, true) ~= nil, true, "tooltip only builds it when on")

use({ spi = 0.2, splpwr = 1, shasplpwr = 1, rangedDps = 0.5 })
local grave = item({ ITEM_MOD_SPIRIT_SHORT = 3, ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT = 6, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 29 }, nil, wand(29, 1.5))
local b = check(grave, 18, "FLB")
eq(b.source, "Forever Leveling BiS", "FLB source")
eq(b.spec, "Shadow (shadow)", "FLB spec")
eq(b.parts[1].key, "rangedDps", "largest part first")
near(part(b, "shasplpwr").value, 6, "shadow value")
near(part(b, "shasplpwr").weight, 1, "shadow weight")
near(part(b, "shasplpwr").points, 6, "shadow points")

local lines = {}
env.TyGearAddScoreBreakdownTooltip({ AddDoubleLine = function(_, l, r) lines[#lines + 1] = l.."|"..r end }, grave, 18)
eq(lines[1], "TyGear breakdown:|Forever Leveling BiS / Shadow (shadow)", "header line")
eq(lines[2], "  Ranged DPS|29 x 0.5 = 14.5", "stat line")
eq(lines[#lines], "  Total|21.1", "total line")

use({ dps = 10, speed = -1, speedRef = 2.5, dagger = -5, str = 1 }, "ROGUE", "Combat")
check(item({ ITEM_MOD_STRENGTH_SHORT = 4, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 20 }, nil,
	{ classID = 2, subclassID = 15, invType = 13, WeaponSpeed = 2.0 }), 16, "FLB weapon")
use({ dps = 10, speedRef = 3.0, speedSlowA = 4 }, "WARRIOR", "Arms")
check(item({ ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 10 }, nil, { classID = 2, subclassID = 8, invType = 17, WeaponSpeed = 3.2 }), 16, "FLB curve")
use({ str = 1, agi = -1 }, "WARRIOR", "Arms")
local floored = env.TyGearGetScoreBreakdown(item({ ITEM_MOD_STRENGTH_SHORT = 1, ITEM_MOD_AGILITY_SHORT = 3 }))
near(part(floored, "scoreFloor").points, 2, "score floor")

class, spec = "PRIEST", "Shadow"
local plain = { id = 999, link = "item:999", classID = 2, subclassID = 19, invType = 26, Spirit = 3, SpellPower = 2, DPS = 29 }
env.TyGearDB.StatWeightSystem = "MythicSim"
env.TyGearSetStatWeights()
b = check(plain, 18, "MythicSim")
eq(b.source, "MythicSim", "MythicSim source")
eq(b.spec, "Shadow", "MythicSim spec")
near(part(b, "WandDPS").points, 0, "unscored wand DPS is shown")
env.TyGearDB.StatWeightSystem = "Personal"
env.TyGearSetStatWeights()
b = check(plain, 18, "Personal")
eq(b.source, "Personal", "Personal source")
near(part(b, "SpellPower").points, 6, "Personal points")

env.TyGearCurrentWeighting = { Strength = 2, weapon = { mh_dps = 5, oh_dps = 2, norm_speed = 3.0, speed_bonus = 10 } }
local twoHand = { id = 1000, link = "item:1000", classID = 2, subclassID = 8, invType = 17, is2hWeapon = 1, Strength = 5, DPS = 20, WeaponSpeed = 3.5 }
b = check(twoHand, 16, "legacy weapon")
near(part(b, "WeaponSpeed").points, 5, "legacy speed")
env.TyGearScoreCache = {}
env.TyGearCurrentWeighting = { Strength = 1, DPS = 2, Damage = 0.5 }
check(twoHand, 16, "legacy without weapon table")

check({ id = 1001, link = "item:1001", classID = 1, subclassID = 0, numBagSlots = 10 }, nil, "bag")

env.TyGearScoreCache = {}
env.TyGearUsingPawn = function() return true end
env.TyGearGetPawnScaleName = function() return "scale", "Scale" end
env.PawnCommon = { Scales = { scale = { Values = { Strength = 2, Agility = 1 } } } }
env.PawnGetItemData = function() return { Stats = { Strength = 5, Agility = 3 } } end
env.PawnGetSingleValueFromItem = function() return 15 end
b = check(twoHand, 16, "Pawn")
near(part(b, "Strength").points, 10, "Pawn stat")
near(part(b, "PawnOther").points, 2, "Pawn remainder")

print("score breakdown: ok")
