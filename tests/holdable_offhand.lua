-- Held In Off-hand (orbs/tomes) compare against the worn off-hand.
-- A dual-wield rogue can equip one; the worn weapon's score is the baseline, not 0.
-- Shield and ranged prefs still refuse the slot, but the tooltip uses the real off-hand score.
-- Run with: lua5.1 tests/holdable_offhand.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()

local function extractBlock(pattern)
	local startPos = source:find(pattern)
	if not startPos then
		error("missing block matching "..pattern)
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
				if word == "function" or word == "if" or word == "for" or word == "while" or word == "repeat" then
					depth = depth + 1
					i = i + #word
				elseif word == "end" or word == "until" then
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
	error("unterminated block matching "..pattern)
end

local env = {
	type = type,
	pairs = pairs,
	ipairs = ipairs,
	tostring = tostring,
	TOC_VERSION_CURRENT = 11500,
	TOC_VERSION_MOP = 50000,
	INVSLOT_HEAD = 1,
	INVSLOT_NECK = 2,
	INVSLOT_SHOULDER = 3,
	INVSLOT_CHEST = 5,
	INVSLOT_WAIST = 6,
	INVSLOT_LEGS = 7,
	INVSLOT_FEET = 8,
	INVSLOT_WRIST = 9,
	INVSLOT_HAND = 10,
	INVSLOT_FINGER1 = 11,
	INVSLOT_FINGER2 = 12,
	INVSLOT_TRINKET1 = 13,
	INVSLOT_TRINKET2 = 14,
	INVSLOT_BACK = 15,
	INVSLOT_MAINHAND = 16,
	INVSLOT_OFFHAND = 17,
	INVSLOT_RANGED = 18,
	INVSLOT_TABARD = 19,
	weapons = "dual wield",
	canDualWield = true,
	TyGearValidGearSlotsCache = {},
	TyGearReagentBagSlot = 0,
	TyGearEquippableBagSlots = {},
	EMPTY_SLOT_INFO = { name = "nothing", empty = 1 },
	Enum = {
		ItemClass = { Armor = 4, Weapon = 2 },
		ItemArmorSubclass = { Shield = 6 },
		ItemWeaponSubclass = { Staff = 10, Polearm = 7, Wand = 19, Dagger = 15 },
		InventoryType = {
			IndexNonEquipType = 0,
			IndexAmmoType = 24,
			IndexHeadType = 1,
			IndexNeckType = 2,
			IndexShoulderType = 3,
			IndexBodyType = 4,
			IndexChestType = 5,
			IndexRobeType = 20,
			IndexWaistType = 6,
			IndexLegsType = 7,
			IndexFeetType = 8,
			IndexWristType = 9,
			IndexHandType = 10,
			IndexFingerType = 11,
			IndexTrinketType = 12,
			IndexCloakType = 16,
			IndexWeaponType = 13,
			IndexShieldType = 14,
			Index2HweaponType = 17,
			IndexWeaponmainhandType = 21,
			IndexWeaponoffhandType = 22,
			IndexHoldableType = 23,
			IndexRangedType = 15,
			IndexThrownType = 25,
			IndexRangedrightType = 26,
			IndexRelicType = 28,
			IndexTabardType = 19,
			IndexBagType = 18,
			IndexQuiverType = 27,
		},
	},
}
function env.CanDualWield()
	return env.canDualWield
end
function env.IsPlayerSpell()
	return false
end
function env.TyGearIsReagentBag()
	return false
end
function env.TyGearUsesReagentBagSlot()
	return false
end
function env.TyGearBagSlotsForItem()
	return nil
end
function env.TyGearIsGearSlotProtected()
	return false
end
function env.TyGearPreferToDisplaceBag()
	return false
end
function env.TyGearDetermineItemScore(info)
	return info and info.candidateScore or 0
end
function env.TyGearIsTwoHandEquipped()
	return false
end
setmetatable(env, { __index = _G })

-- Shared slot lists used by TyGearGetValidGearSlots (globals in TyGear.lua).
WEAPON_HAND_SLOTS = { env.INVSLOT_MAINHAND, env.INVSLOT_OFFHAND }
SLOT_MAINHAND = { env.INVSLOT_MAINHAND }
SLOT_OFFHAND = { env.INVSLOT_OFFHAND }
SLOT_TABARD = { env.INVSLOT_TABARD }
SLOT_HEAD = { env.INVSLOT_HEAD }
SLOT_NECK = { env.INVSLOT_NECK }
SLOT_SHOULDER = { env.INVSLOT_SHOULDER }
SLOT_CHEST = { env.INVSLOT_CHEST }
SLOT_WAIST = { env.INVSLOT_WAIST }
SLOT_LEGS = { env.INVSLOT_LEGS }
SLOT_FEET = { env.INVSLOT_FEET }
SLOT_WRIST = { env.INVSLOT_WRIST }
SLOT_HAND = { env.INVSLOT_HAND }
SLOT_FINGER = { env.INVSLOT_FINGER1, env.INVSLOT_FINGER2 }
SLOT_TRINKET = { env.INVSLOT_TRINKET1, env.INVSLOT_TRINKET2 }
SLOT_BACK = { env.INVSLOT_BACK }
SLOT_RANGED = { env.INVSLOT_RANGED }
env.WEAPON_HAND_SLOTS = WEAPON_HAND_SLOTS
env.SLOT_MAINHAND = SLOT_MAINHAND
env.SLOT_OFFHAND = SLOT_OFFHAND
env.SLOT_TABARD = SLOT_TABARD
env.SLOT_HEAD = SLOT_HEAD
env.SLOT_NECK = SLOT_NECK
env.SLOT_SHOULDER = SLOT_SHOULDER
env.SLOT_CHEST = SLOT_CHEST
env.SLOT_WAIST = SLOT_WAIST
env.SLOT_LEGS = SLOT_LEGS
env.SLOT_FEET = SLOT_FEET
env.SLOT_WRIST = SLOT_WRIST
env.SLOT_HAND = SLOT_HAND
env.SLOT_FINGER = SLOT_FINGER
env.SLOT_TRINKET = SLOT_TRINKET
env.SLOT_BACK = SLOT_BACK
env.SLOT_RANGED = SLOT_RANGED

local chunk = assert(loadstring(
	extractBlock("function TyGearIsHoldableOffHand%s*%(").."\n"..
	extractBlock("function TyGearWeaponsAllowHoldableOffHand%s*%(").."\n"..
	extractBlock("function TyGearHoldableOffHandBlockedByWeapons%s*%(").."\n"..
	extractBlock("function TyGearGetValidGearSlots%s*%(").."\n"..
	extractBlock("function TyGearPickBestTargetGearSlot%s*%(").."\n"..
	extractBlock("function TyGearGetTooltipScoreComparisonInfo%s*%(").."\n"..
	"return TyGearIsHoldableOffHand, TyGearWeaponsAllowHoldableOffHand, TyGearHoldableOffHandBlockedByWeapons, TyGearGetValidGearSlots, TyGearGetTooltipScoreComparisonInfo\n",
	"holdable_offhand"
))
setfenv(chunk, env)
local isHoldable, allowHoldable, blocked, validSlots, comparisonInfo = chunk()

local failed = 0
local function check(name, cond)
	if cond then
		print("OK  "..name)
	else
		failed = failed + 1
		print("FAIL  "..name)
	end
end

local function slotsHave(slots, want)
	if not slots then return false end
	for _, slot in ipairs(slots) do
		if slot == want then return true end
	end
	return false
end

local function orb(invType)
	return {
		equipLoc = "INVTYPE_HOLDABLE",
		classID = 4,
		subclassID = 0,
		invType = invType or env.Enum.InventoryType.IndexHoldableType,
		is1hWeaponOrOffHand = 1,
		candidateScore = 0.9,
	}
end

local function wornOffhand(score)
	env.TyGearEquippedItems = {
		[env.INVSLOT_MAINHAND] = { info = { name = "main hand", empty = nil }, score = 20 },
		[env.INVSLOT_OFFHAND] = { info = { name = "off hand", empty = nil }, score = score },
	}
end

env.weapons = "dual wield"
local rogueOrb = orb()
local rogueSlots = validSlots(rogueOrb)
check("rogue dual wield: holdable fits the off-hand", slotsHave(rogueSlots, env.INVSLOT_OFFHAND) and #rogueSlots == 1)
check("rogue dual wield: holdable is not blocked", not blocked())

env.weapons = "dagger"
check("rogue dagger: holdable fits the off-hand", slotsHave(validSlots(orb()), env.INVSLOT_OFFHAND))
check("rogue dagger: holdable is not blocked", not blocked())

env.weapons = "dagger and any"
check("rogue dagger and any: holdable fits the off-hand", slotsHave(validSlots(orb()), env.INVSLOT_OFFHAND))

env.weapons = "dual wield"
local reportedAsWeapon = orb(env.Enum.InventoryType.IndexWeaponoffhandType)
check("client weapon-offhand inv type still counts as a holdable", isHoldable(reportedAsWeapon))
check("that holdable still fits only the off-hand", slotsHave(validSlots(reportedAsWeapon), env.INVSLOT_OFFHAND) and #validSlots(reportedAsWeapon) == 1)

local ohWeapon = {
	equipLoc = "INVTYPE_WEAPONOFFHAND",
	classID = 2,
	subclassID = 15,
	invType = env.Enum.InventoryType.IndexWeaponoffhandType,
}
check("a real off-hand weapon is not a holdable", not isHoldable(ohWeapon))
check("a real off-hand weapon still fits the off-hand", slotsHave(validSlots(ohWeapon), env.INVSLOT_OFFHAND))

env.weapons = "2h"
check("2h caster: holdable still fits the off-hand", slotsHave(validSlots(orb()), env.INVSLOT_OFFHAND))
check("2h caster: holdable is not blocked", not blocked())

env.weapons = "weapon and shield"
check("shield spec: holdable has no slot", validSlots(orb()) == nil)
check("shield spec: holdable stays blocked", blocked())

env.weapons = "ranged"
env.TOC_VERSION_CURRENT = 50000
check("ranged spec on MoP: holdable stays blocked", blocked())
env.TOC_VERSION_CURRENT = 11500
check("ranged spec before MoP: holdable is not blocked by that rule", not blocked())

env.weapons = "dual wield"
wornOffhand(14.2)
local compareOrb = orb()
compareOrb.validGearSlots = validSlots(compareOrb)
compareOrb.numValidGearSlots = compareOrb.validGearSlots and #compareOrb.validGearSlots or 0
local _, equippedScore, equippedSlot = comparisonInfo(compareOrb)
check("rogue tooltip compares the holdable to the worn off-hand score", equippedScore == 14.2)
check("rogue tooltip comparison slot is the off-hand", equippedSlot == env.INVSLOT_OFFHAND)

env.weapons = "weapon and shield"
wornOffhand(11)
local shieldOrb = orb()
shieldOrb.validGearSlots = validSlots(shieldOrb)
shieldOrb.numValidGearSlots = 0
local _, shieldEquippedScore, shieldSlot = comparisonInfo(shieldOrb)
check("shield spec tooltip still uses the worn off-hand score", shieldEquippedScore == 11)
check("shield spec tooltip comparison slot is the off-hand", shieldSlot == env.INVSLOT_OFFHAND)

if failed > 0 then
	print(failed.." failed")
	os.exit(1)
end
print("all holdable off-hand checks passed")
