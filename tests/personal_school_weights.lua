-- Personal Stat Weights score each spell school with its own weight.
-- Run with: lua5.1 tests/personal_school_weights.lua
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
	TyGearDB = { StatWeightSystem = "Personal" },
	TyGearScoreCache = {},
	TyGearItemInfoByLink = {},
	maxPlayerLevel = 60,
	UnitLevel = function() return 28 end,
	UnitClassBase = function() return "PRIEST" end,
	TyGearPrint = function() end,
	TyGearApplyWeaponsPreference = function() end,
	TyGearEnsureWeaponWeights = function() end,
	TyGearIsPawnReady = function() return false end,
	L = setmetatable({}, { __index = function(_, key) return key end }),
}, { __index = _G })
env._G = env

local function load(chunk)
	setfenv(chunk, env)
	chunk()
end

load(assert(loadstring(table.concat({
	tbl("TyGearPersonalStatFields"),
	tbl("TyGearPersonalSchoolStatKeys"),
	tbl("TyGearSchoolDamageLines"),
	tbl("TyGearScoredStats"),
	tbl("TyGearScorePartLabels"),
	fn("TyGearGetStatWeightSystem"),
	fn("TyGearUsingPawn"),
	fn("TyGearGetWeightSourceLabel"),
	fn("TyGearSchoolDamageFoldsIntoSpellPower"),
	fn("TyGearReadSchoolDamageLine"),
	fn("TyGearNormalizePersonalStatWeight"),
	fn("TyGearPersonalRowFromWeighting"),
	fn("TyGearCopyMissingPersonalStatWeights"),
	fn("TyGearFindPersonalStatKey"),
	fn("TyGearFormatPersonalStatWeight"),
	fn("TyGearPersonalStatWeightsDiffer"),
	fn("TyGearPersonalStatLabel"),
	fn("TyGearItemHasMeasurableStats"),
	fn("TyGearIsInvTypeRanged"),
	fn("TyGearRangedAttackPowerWeight"),
	fn("TyGearMeleeWeaponDamageBonusEP"),
	fn("TyGearGetWeaponSwingEP"),
	fn("TyGearDetermineItemScore"),
	fn("TyGearAddScorePart"),
	fn("TyGearScorePartLabel"),
	fn("TyGearFormatScorePartNumber"),
	fn("TyGearGetScoreBreakdown"),
}, "\n"))))

local class, spec = "PRIEST", "Shadow"
function env.TyGearGetClassAndSpec() return class, class, spec, 5 end
function env.TyGearInvalidatePerformanceCaches()
	env.TyGearScoreCache = {}
	env.TyGearWeightingCacheKey = nil
end

local personal = {
	Spirit = 1,
	SpellPower = 1,
	ShadowDamage = 2,
	FireDamage = 0,
	weapon = { mh_dps = 0, oh_dps = 0 },
}
local mythic = { Spirit = 0.5, SpellPower = 1, Armor = 0.001, weapon = { mh_dps = 0, oh_dps = 0 } }
function env.TyGearGetPersonalWeighting() return personal end
function env.TyGearGetInternalWeighting() return mythic, "MythicSim" end
function env.TyGearSetStatWeights()
	local system = env.TyGearGetStatWeightSystem()
	local weighting
	if system == "Personal" then
		weighting = env.TyGearGetPersonalWeighting()
		env.TyGearCurrentWeightSource = "Personal"
	else
		weighting = mythic
		env.TyGearCurrentWeightSource = "MythicSim"
	end
	env.TyGearCurrentWeighting = {}
	for k, v in pairs(weighting) do env.TyGearCurrentWeighting[k] = v end
	env.TyGearWeightingCacheKey = system
end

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

local codes = {}
local schools = {}
for _, field in ipairs(env.TyGearPersonalStatFields) do
	eq(codes[field.code], nil, "duplicate code "..tostring(field.code))
	codes[field.code] = field.key
	if field.school then schools[#schools + 1] = field.key end
end
eq(#schools, 6, "six school fields")
eq(codes.Arc, "ArcaneDamage", "arcane code")
eq(codes.Fir, "FireDamage", "fire code")
eq(codes.Fro, "FrostDamage", "frost code")
eq(codes.Hol, "HolyDamage", "holy code")
eq(codes.Nat, "NatureDamage", "nature code")
eq(codes.Sha, "ShadowDamage", "shadow code")
eq(env.TyGearFindPersonalStatKey("Sha"), "ShadowDamage", "import finds shadow code")
eq(env.TyGearFindPersonalStatKey("ShadowDamage"), "ShadowDamage", "import finds shadow key")

-- Existing saved rows gain each missing school at that row's Spell Power.
local saved = { SpellPower = 1.5, Spirit = 2 }
env.TyGearCopyMissingPersonalStatWeights(saved, { SpellPower = 0.2, ShadowDamage = 0.2 })
near(saved.ShadowDamage, 1.5, "saved shadow defaults to the row spell power")
near(saved.FireDamage, 1.5, "saved fire defaults to the row spell power")
near(saved.Spirit, 2, "saved spirit stays")
saved.ShadowDamage = 0
env.TyGearCopyMissingPersonalStatWeights(saved, { ShadowDamage = 1.5 })
near(saved.ShadowDamage, 0, "an explicit zero school weight stays zero")

local started = env.TyGearPersonalRowFromWeighting({ SpellPower = 1, Spirit = 0.5 })
near(started.ShadowDamage, 1, "new personal row starts shadow at spell power")
near(started.HolyDamage, 1, "new personal row starts holy at spell power")
local flbRow = env.TyGearPersonalRowFromWeighting({ SpellPower = 1, ShadowDamage = 0.4, HolyDamage = 0 })
near(flbRow.ShadowDamage, 0.4, "baseline school weight is kept")
near(flbRow.HolyDamage, 0, "baseline zero school weight is kept")

-- Tooltip school lines land on the school field. A priest does not fold shadow into Spell Power.
local priest = {}
env.TyGearReadSchoolDamageLine(priest, "equip: increases damage done by shadow spells and effects by up to 6.", 6, "PRIEST", "Shadow")
near(priest.ShadowDamage, 6, "priest shadow field")
eq(priest.SpellPower, nil, "priest shadow is not spell power")
eq(priest.SchoolSpellPower, nil, "priest shadow is not folded")

local warlock = {}
env.TyGearReadSchoolDamageLine(warlock, "equip: increases damage done by shadow spells and effects by up to 6.", 6, "WARLOCK", "Affliction")
near(warlock.ShadowDamage, 6, "warlock shadow field")
near(warlock.SchoolSpellPower, 6, "warlock shadow still folds for MythicSim")

local wand = {}
env.TyGearReadSchoolDamageLine(wand, "30 - 57 shadow damage speed 1.50", 30, "PRIEST", "Shadow")
eq(wand.ShadowDamage, nil, "wand shadow damage is not school spell damage")

local fire = {}
env.TyGearReadSchoolDamageLine(fire, "+12 fire spell damage", 12, "MAGE", "Fire")
near(fire.FireDamage, 12, "fire spell damage field")
near(fire.SchoolSpellPower, 12, "fire spell damage still folds")

-- Shadow priest Personal score rises when the item has shadow damage.
env.TyGearDB.StatWeightSystem = "Personal"
env.TyGearSetStatWeights()
local plain = { id = 1, link = "item:1", classID = 4, invType = 1, Spirit = 3 }
local shadow = { id = 2, link = "item:2", classID = 4, invType = 1, Spirit = 3, ShadowDamage = 6 }
near(env.TyGearDetermineItemScore(plain), 3, "plain spirit")
near(env.TyGearDetermineItemScore(shadow), 3 + 12, "shadow priest personal shadow score")
assert(env.TyGearDetermineItemScore(shadow) > env.TyGearDetermineItemScore(plain), "shadow damage raises the personal score")

-- Weight 0 ignores the school. It does not fall back to Spell Power.
personal.ShadowDamage = 0
env.TyGearScoreCache = {}
env.TyGearSetStatWeights()
near(env.TyGearDetermineItemScore(shadow), 3, "zero shadow weight ignores shadow damage")

-- Each school uses its own weight.
personal.ShadowDamage = 2
personal.FireDamage = 4
personal.HolyDamage = 0.5
env.TyGearScoreCache = {}
env.TyGearSetStatWeights()
near(env.TyGearDetermineItemScore({ id = 3, link = "item:3", classID = 4, FireDamage = 5 }), 20, "fire uses fire weight")
near(env.TyGearDetermineItemScore({ id = 4, link = "item:4", classID = 4, HolyDamage = 8 }), 4, "holy uses holy weight")
near(env.TyGearDetermineItemScore({ id = 5, link = "item:5", classID = 4, FrostDamage = 9 }), env.E, "unweighted frost scores nothing")

-- Folded warlock shadow is not counted twice under Personal weights.
class, spec = "WARLOCK", "Affliction"
personal.SpellPower = 1
personal.ShadowDamage = 2
env.TyGearDB.StatWeightSystem = "Personal"
env.TyGearScoreCache = {}
env.TyGearSetStatWeights()
local folded = { id = 6, link = "item:6", classID = 4, SpellPower = 6, ShadowDamage = 6, SchoolSpellPower = 6 }
near(env.TyGearDetermineItemScore(folded), 12, "personal warlock scores shadow once")

-- MythicSim still scores the folded Spell Power and ignores the new school fields.
env.TyGearDB.StatWeightSystem = "MythicSim"
env.TyGearScoreCache = {}
env.TyGearSetStatWeights()
near(env.TyGearDetermineItemScore(folded), 6, "mythic warlock keeps folded spell power")
class, spec = "PRIEST", "Shadow"
env.TyGearScoreCache = {}
near(env.TyGearDetermineItemScore(shadow), 1.5, "mythic priest still ignores shadow damage")

-- Breakdown shows the school stat under Personal weights.
env.TyGearDB.StatWeightSystem = "Personal"
personal.ShadowDamage = 2
env.TyGearScoreCache = {}
env.TyGearSetStatWeights()
local breakdown = env.TyGearGetScoreBreakdown(shadow)
local shadowPart
for _, part in ipairs(breakdown.parts) do
	if part.key == "ShadowDamage" then shadowPart = part end
end
near(shadowPart.value, 6, "breakdown shadow value")
near(shadowPart.weight, 2, "breakdown shadow weight")
near(shadowPart.points, 12, "breakdown shadow points")
eq(env.TyGearScorePartLabel("ShadowDamage"), "Shadow Damage", "breakdown shadow label")

eq(env.TyGearItemHasMeasurableStats({ ShadowDamage = 6 }), true, "personal school-only gear is measurable")
env.TyGearDB.StatWeightSystem = "MythicSim"
eq(env.TyGearItemHasMeasurableStats({ ShadowDamage = 6 }), nil, "mythic school-only gear stays unmeasured")

print("personal school weights: ok")
