-- Rogue and warrior ranged weapons: the listed damage is a pull and does not score.
-- +1 Weapon Damage adds to each melee swing. +12 Ranged Attack Power does not.
-- Sharpened Cutlery should outscore Concealed Hand Crossbow by that bonus, not by 15 DPS.
-- Hunters still score the ranged swing and ranged attack power.
-- Run with: lua5.1 tests/ranged_weapon_stats.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()

local function extractFunction(name)
	local startPos = source:find("function "..name.."%s*%(")
	if not startPos then
		error("missing function "..name)
	end
	local i = startPos
	local n = #source
	local depth = 0
	while i <= n do
		local ch = source:sub(i, i)
		local two = source:sub(i, i + 1)
		if two == "--" then
			local nl = source:find("\n", i, true)
			i = nl and (nl + 1) or (n + 1)
		elseif ch == '"' or ch == "'" then
			i = i + 1
			while i <= n do
				local c = source:sub(i, i)
				if c == "\\" then
					i = i + 2
				elseif c == ch then
					i = i + 1
					break
				else
					i = i + 1
				end
			end
		else
			local word = source:match("^([%a_][%w_]*)", i)
			local prev = i > 1 and source:sub(i - 1, i - 1) or ""
			local atBoundary = prev == "" or prev:match("%W")
			if word and atBoundary then
				if word == "function" or word == "if" then
					depth = depth + 1
					i = i + #word
				elseif word == "end" then
					depth = depth - 1
					i = i + #word
					if depth == 0 then
						return source:sub(startPos, i - 1)
					end
				else
					i = i + #word
				end
			else
				i = i + 1
			end
		end
	end
	error("unterminated function "..name)
end

local env = {
	type = type,
	string = string,
	math = math,
	tonumber = tonumber,
	E = 0.000001,
	INVSLOT_MAINHAND = 16,
	INVSLOT_OFFHAND = 17,
	Enum = { ItemClass = { Weapon = 2 } },
}
function env.TyGearIsInvTypeRanged()
	return nil
end
setmetatable(env, { __index = _G })
local chunk = assert(loadstring(
	extractFunction("TyGearNormalizeWeaponDamageStats").."\n"..
	extractFunction("TyGearParseWeaponTooltipLine").."\n"..
	extractFunction("TyGearRangedAttackPowerWeight").."\n"..
	extractFunction("TyGearReadAttackPowerLine").."\n"..
	extractFunction("TyGearPreferRangedAttackPowerOverDuplicate").."\n"..
	extractFunction("TyGearMeleeWeaponDamageBonusEP").."\n"..
	extractFunction("TyGearGetWeaponSwingEP")
))
setfenv(chunk, env)
chunk()

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

local function near(actual, expected, label)
	if math.abs(actual - expected) > 0.0001 then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

local function weapon()
	return { classID = env.Enum.ItemClass.Weapon }
end

local function feed(info, line)
	env.TyGearParseWeaponTooltipLine(info, line)
	local value = tonumber(string.match(line, "-?[0-9]+%.?[0-9]*")) or 0
	env.TyGearReadAttackPowerLine(info, line, value, "ROGUE")
end

local cutlery = weapon()
feed(cutlery, "18 - 35 damage speed 1.80")
feed(cutlery, "(14.7 damage per second)")
feed(cutlery, "equip: +1 weapon damage.")
env.TyGearNormalizeWeaponDamageStats(cutlery)
env.TyGearNormalizeWeaponDamageStats(cutlery)

local crossbow = weapon()
feed(crossbow, "24 - 37 damage speed 2.00")
feed(crossbow, "(15.2 damage per second)")
feed(crossbow, "equip: +12 ranged attack power.")
env.TyGearNormalizeWeaponDamageStats(crossbow)

-- (18+1 + 35+1) / 2 / 1.80. The printed 14.7 does not include the +1.
near(cutlery.DPS, 27.5 / 1.80, "sharpened cutlery dps includes +1 weapon damage")
near(cutlery.Damage, 27.5, "sharpened cutlery average damage includes +1")
eq(cutlery.WeaponDamageBonus, 1, "weapon damage bonus is kept")
eq(cutlery.AttackPower, nil, "weapon damage is not attack power")
eq(cutlery.RangedAttackPower, nil, "cutlery has no ranged attack power")

-- Printed 15.2 stays. Rebuilding from 24-37 would be 15.25 and would change every other weapon.
near(crossbow.DPS, 15.2, "crossbow keeps its printed dps")
eq(crossbow.RangedAttackPower, 12, "crossbow ranged attack power is stored on its own")
eq(crossbow.AttackPower, nil, "ranged attack power is not melee attack power")
crossbow.AttackPower = 12
env.TyGearPreferRangedAttackPowerOverDuplicate(crossbow)
eq(crossbow.AttackPower, nil, "duplicate attack power from item stats stays ranged")
eq(crossbow.RangedAttackPower, 12, "ranged attack power is kept after the duplicate is dropped")

cutlery.isRangedWeapon = 1
crossbow.isRangedWeapon = 1

-- Combat rogue: 7.48 EP per main-hand DPS, half of that off-hand, normalized 2.4s swing.
env.TyGearCurrentWeighting = {
	AttackPower = 1,
	weapon = { mh_dps = 7.48, oh_dps = 3.74, norm_speed = 2.4, speed_bonus = 0 },
}
function env.TyGearGetClassAndSpec()
	return "Rogue", "ROGUE", "Combat", 4
end
eq(env.TyGearRangedAttackPowerWeight(), 0, "rogues do not score ranged attack power")
local rogueCutlery = env.TyGearGetWeaponSwingEP(cutlery, env.INVSLOT_MAINHAND)
local rogueCrossbow = env.TyGearGetWeaponSwingEP(crossbow, env.INVSLOT_MAINHAND)
near(rogueCutlery, (1 / 2.4) * (7.48 + 3.74), "cutlery +1 weapon damage adds to both melee swings")
eq(rogueCrossbow, 0, "crossbow ranged damage and ranged attack power add nothing for a rogue")

local heavyThrown = weapon()
heavyThrown.isRangedWeapon = 1
heavyThrown.DPS = 40
heavyThrown.WeaponSpeed = 2.8
eq(env.TyGearGetWeaponSwingEP(heavyThrown, env.INVSLOT_MAINHAND), 0, "a higher ranged DPS does not score for a rogue")

local sword = weapon()
sword.DPS = 20
sword.WeaponSpeed = 2.4
near(env.TyGearGetWeaponSwingEP(sword, env.INVSLOT_MAINHAND), 20 * 7.48, "melee weapon DPS still scores")

function env.TyGearGetClassAndSpec()
	return "Warrior", "WARRIOR", "Arms", 1
end
env.TyGearCurrentWeighting = {
	AttackPower = 0.45,
	weapon = { mh_dps = 5.625, oh_dps = 0, norm_speed = 3.3, speed_bonus = 0 },
}
eq(env.TyGearRangedAttackPowerWeight(), 0, "warriors do not score ranged attack power")
eq(env.TyGearGetWeaponSwingEP(crossbow, env.INVSLOT_MAINHAND), 0, "warrior ranged damage does not score")
near(env.TyGearGetWeaponSwingEP(cutlery, env.INVSLOT_MAINHAND), (1 / 3.3) * 5.625, "warrior +1 weapon damage adds to the two-hander")

env.TyGearCurrentWeighting = {
	AttackPower = 0.29,
	weapon = { mh_dps = 1.2, oh_dps = 0, norm_speed = 2.8, speed_bonus = 0, ranged = true },
}
function env.TyGearGetClassAndSpec()
	return "Hunter", "HUNTER", "Beast Mastery", 3
end
near(env.TyGearRangedAttackPowerWeight(), 0.29, "hunters score ranged attack power as attack power")
local hunterCutlery = env.TyGearGetWeaponSwingEP(cutlery, env.INVSLOT_MAINHAND)
local hunterCrossbow = env.TyGearGetWeaponSwingEP(crossbow, env.INVSLOT_MAINHAND)
	+ (crossbow.RangedAttackPower or 0) * env.TyGearRangedAttackPowerWeight()
near(hunterCutlery, cutlery.DPS * 1.2, "hunters score thrown weapon DPS")
if hunterCrossbow <= hunterCutlery then
	error("hunter crossbow should outscore cutlery\n  cutlery: "..hunterCutlery.."\n  crossbow: "..hunterCrossbow)
end

local melee = {}
env.TyGearReadAttackPowerLine(melee, "equip: +8 attack power.", 8, "ROGUE")
eq(melee.AttackPower, 8, "melee attack power still counts for a rogue")
eq(melee.RangedAttackPower, nil, "melee attack power is not ranged")
env.TyGearReadAttackPowerLine(melee, "equip: +8 ranged attack power.", 8, "ROGUE")
melee.AttackPower = 8
env.TyGearPreferRangedAttackPowerOverDuplicate(melee)
eq(melee.AttackPower, 8, "real melee attack power is kept beside ranged attack power")

local situational = {}
env.TyGearReadAttackPowerLine(situational, "equip: +9 attack power when fighting humanoids.", 9, "ROGUE")
eq(situational.AttackPower, nil, "creature-specific attack power stays unscored")

local feral = {}
env.TyGearReadAttackPowerLine(feral, "increases attack power by 14 in cat, bear, and dire bear forms only.", 14, "ROGUE")
eq(feral.AttackPower, nil, "feral attack power is not rogue attack power")
env.TyGearReadAttackPowerLine(feral, "increases attack power by 14 in cat, bear, and dire bear forms only.", 14, "DRUID")
eq(feral.AttackPower, 14, "feral attack power counts for a druid")

local plain = weapon()
feed(plain, "10 - 20 damage speed 2.00")
feed(plain, "(7.5 damage per second)")
env.TyGearNormalizeWeaponDamageStats(plain)
near(plain.DPS, 7.5, "weapons without a weapon-damage bonus keep printed dps")
near(plain.Damage, 15, "average damage is still filled from the range")

print("ranged weapon stats ok")
