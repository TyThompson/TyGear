-- Forever Leveling BiS scoring for TyGear.
-- Weights come live from ForeverLevelingBiS_API.GetWeights. Each weight key is applied
-- to the matching item stat, in that key's units. No FLB data is stored here.

local pairs, ipairs, type, tonumber, next = pairs, ipairs, type, tonumber, next
local find, match, gsub, lower, sub = string.find, string.match, string.gsub, string.lower, string.sub
local max, abs = math.max, math.abs

-- C_Item.GetItemStats keys -> FLB weight keys.
local API_STATS = {
	ITEM_MOD_STRENGTH_SHORT = "str",
	ITEM_MOD_AGILITY_SHORT = "agi",
	ITEM_MOD_STAMINA_SHORT = "sta",
	ITEM_MOD_INTELLECT_SHORT = "int",
	ITEM_MOD_SPIRIT_SHORT = "spi",
	ITEM_MOD_ATTACK_POWER_SHORT = "atkpwr",
	ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "rgdatkpwr",
	ITEM_MOD_FERAL_ATTACK_POWER_SHORT = "feratkpwr",
	ITEM_MOD_MELEE_ATTACK_POWER_SHORT = "feratkpwr",
	ITEM_MOD_SPELL_POWER_SHORT = "splpwr",
	ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "spldmg",
	ITEM_MOD_SPELL_HEALING_DONE_SHORT = "splheal",
	ITEM_MOD_ARCANE_DAMAGE_DONE_SHORT = "arcsplpwr",
	ITEM_MOD_FIRE_DAMAGE_DONE_SHORT = "firsplpwr",
	ITEM_MOD_FROST_DAMAGE_DONE_SHORT = "frosplpwr",
	ITEM_MOD_HOLY_DAMAGE_DONE_SHORT = "holsplpwr",
	ITEM_MOD_NATURE_DAMAGE_DONE_SHORT = "natsplpwr",
	ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT = "shasplpwr",
	ITEM_MOD_SPELL_PENETRATION_SHORT = "splpen",
	ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "defrtng",
	ITEM_MOD_BLOCK_VALUE_SHORT = "block",
	ITEM_MOD_MANA_REGENERATION_SHORT = "manargn",
	ITEM_MOD_POWER_REGEN0_SHORT = "manargn",
	ITEM_MOD_HEALTH_REGEN_SHORT = "healthrgn",
	ITEM_MOD_HEALTH_REGENERATION_SHORT = "healthrgn",
	ITEM_MOD_PHYSICAL_DAMAGE_DONE_SHORT = "wpndmg",
	ITEM_MOD_WEAPON_DAMAGE_SHORT = "wpndmg",
}

-- Forever reports these as rating points. FLB weights them per 1%.
local RATING_PER_PCT = {
	hitPct = 10, rhitPct = 10, critPct = 14, physCritPct = 14, spellCritPct = 14, expPct = 10, hastePct = 10,
	dodgePct = 12, parryPct = 15, blockPct = 5,
}
local API_RATINGS = {
	ITEM_MOD_HIT_RATING_SHORT = "hitPct",
	ITEM_MOD_HIT_MELEE_RATING_SHORT = "hitPct",
	ITEM_MOD_HIT_SPELL_RATING_SHORT = "hitPct",
	ITEM_MOD_HIT_RANGED_RATING_SHORT = "rhitPct",
	ITEM_MOD_CRIT_RATING_SHORT = "critPct",
	ITEM_MOD_CRIT_MELEE_RATING_SHORT = "physCritPct",
	ITEM_MOD_CRIT_RANGED_RATING_SHORT = "physCritPct",
	ITEM_MOD_CRIT_SPELL_RATING_SHORT = "spellCritPct",
	ITEM_MOD_EXPERTISE_RATING_SHORT = "expPct",
	ITEM_MOD_HASTE_RATING_SHORT = "hastePct",
	ITEM_MOD_HASTE_MELEE_RATING_SHORT = "hastePct",
	ITEM_MOD_HASTE_RANGED_RATING_SHORT = "hastePct",
	ITEM_MOD_HASTE_SPELL_RATING_SHORT = "hastePct",
	ITEM_MOD_DODGE_RATING_SHORT = "dodgePct",
	ITEM_MOD_PARRY_RATING_SHORT = "parryPct",
	ITEM_MOD_BLOCK_RATING_SHORT = "blockPct",
}

-- Weight keys that are not plain item stats.
local NON_STAT_KEYS = {
	dps = true, ohDps = true, rangedDps = true,
	speed = true, ohSpeed = true, rangedSpeed = true,
	hitPctOver = true, expPctOver = true,
	dagger = true, ohDagger = true, ohAxeSword = true, thSword = true, thAxe = true,
}

-- The client's own tooltip stat lines: global string name, FLB key, English text.
local STAT_LINES = {
	{ "ATTACK_POWER", "atkpwr", "Equip: +%1$d Attack Power.", "Equip: -%1$d Attack Power." },
	{ "RANGED_ATTACK_POWER", "rgdatkpwr", "Equip: +%1$d Ranged Attack Power.", "Equip: -%1$d Ranged Attack Power." },
	{ "WEAPON_DAMAGE", "wpndmg", "Equip: +%1$d Weapon Damage.", "Equip: -%1$d Weapon Damage." },
	{ "HIT_PERCENT", "hitPct", "Equip: Improves your chance to hit by %1$.1f%%.", "Equip: Decreases your chance to hit by %1$.1f%%." },
	{ "CRIT_PERCENT", "critPct", "Equip: Improves your chance to get a critical strike by %1$.1f%%.", "Equip: Decreases your chance to get a critical strike by %1$.1f%%." },
	{ "EXPERTISE_PCT", "expPct", "Equip: Reduces chance to be Dodged or Parried by %1$.1f%%.", "Equip: Increases chance to be Dodged or Parried by %1$.1f%%." },
	{ "HASTE_PCT", "hastePct", "Equip: Increases your attack speed and casting speed by %1$.1f%%.", "Equip: Decreases your attack speed and casting speed by %1$.1f%%." },
	{ "DODGE_PCT", "dodgePct", "Equip: Increases your chance to Dodge an attack by %1$.1f%%.", "Equip: Decreases your chance to Dodge an attack by %1$.1f%%." },
	{ "PARRY_PCT", "parryPct", "Equip: Increases your chance to Parry an attack by %1$.1f%%.", "Equip: Decreases your chance to Parry an attack by %1$.1f%%." },
	{ "BLOCK_CHANCE", "blockPct", "Equip: Increases your chance to Block attacks with a shield by %1$.1f%%.", "Equip: Decreases your chance to Block attacks with a shield by %1$.1f%%." },
	{ "BLOCK_VALUE", "block", "Equip: Increases the Block Value of your shield by %1$d.", "Equip: Decreases the Block Value of your shield by %1$d." },
	{ "DEFENSE", "defrtng", "Equip: Increased Defense +%1$d.", "Equip: Decreased Defense -%1$d." },
	{ "MANA_REGEN", "manargn", "Equip: Restores %1$d Mana per 5 sec.", "Equip: Reduces Mana Regen by %1$d Mana per 5 sec." },
	{ "HEALTH_REGEN", "healthrgn", "Equip: Restores %1$d Health per 5 sec.", "Equip: Reduces Health Regen by %1$d Health per 5 sec." },
	{ "SPELL_POWER", "splpwr", "Equip: Increases damage and healing done by magical spells and effects by up to %1$d.", "Equip: Decreases damage and healing done by magical spells and effects by up to %1$d." },
	{ "SPELL_DAMAGE", "spldmg", "Equip: Increases damage done by magical spells and effects by up to %1$d.", "Equip: Decreases damage done by magical spells and effects by up to %1$d." },
	{ "SPELL_HEALING", "splheal", "Equip: Increases healing done by magical spells and effects by up to %1$d.", "Equip: Decreases healing done by magical spells and effects by up to %1$d." },
	{ "SPELL_PENETRATION", "splpen", "Equip: Your spells pierce %1$d Magical Resistance.", "Equip: Your spells pierce %1$d less Magical Resistance." },
}
local SCHOOLS = {
	{ "ARCANE", "Arcane", "arcsplpwr" }, { "FIRE", "Fire", "firsplpwr" }, { "FROST", "Frost", "frosplpwr" },
	{ "HOLY", "Holy", "holsplpwr" }, { "NATURE", "Nature", "natsplpwr" }, { "SHADOW", "Shadow", "shasplpwr" },
}
for i = 1, #SCHOOLS do
	local s = SCHOOLS[i]
	STAT_LINES[#STAT_LINES + 1] = {
		s[1].."_DAMAGE", s[3],
		"Equip: Increases damage done by "..s[2].." spells and effects by up to %1$d.",
		"Equip: Decreases damage done by "..s[2].." spells and effects by up to %1$d.",
	}
end

local PRIMARIES = {
	{ "ITEM_MOD_STRENGTH", "str", "%c%s Strength" },
	{ "ITEM_MOD_AGILITY", "agi", "%c%s Agility" },
	{ "ITEM_MOD_STAMINA", "sta", "%c%s Stamina" },
	{ "ITEM_MOD_INTELLECT", "int", "%c%s Intellect" },
	{ "ITEM_MOD_SPIRIT", "spi", "%c%s Spirit" },
}

-- Equip effects that are spells rather than client stat lines.
local EFFECT_LINES = {
	{ "^equip: improves your chance to hit with ranged weapons by ([%d%.]+)%%%.?$", "rhitPct" },
	{ "^equip: improves your chance to get a critical strike with spells by ([%d%.]+)%%%.?$", "spellCritPct" },
	{ "^equip: improves your chance to get a critical strike with melee and ranged attacks by ([%d%.]+)%%%.?$", "physCritPct" },
}

local function Normalize(text)
	return (gsub(lower(text), ",", ""))
end

local function ClientString(name, fallback)
	local value = _G[name]
	if type(value) == "string" and value ~= "" then return value end
	return fallback
end

-- Turn a client format string into an anchored Lua pattern capturing its numbers.
local function Compile(template)
	local text = Normalize(template)
	local first, second = find(text, "%1$", 1, true), find(text, "%2$", 1, true)
	text = gsub(text, "%%%%", "\2")
	text = gsub(text, "%%c%%%d*%$?s", "\3")
	text = gsub(text, "%%%d%$%.?%d*[dfs]", "\1")
	text = gsub(text, "%%%.?%d*[dfs]", "\1")
	text = gsub(text, "[%^%$%(%)%.%[%]%*%+%-%?%%]", "%%%0")
	text = gsub(text, "\1", "([%%d%%.]+)")
	text = gsub(text, "\3", "([%%+%%-]?[%%d%%.]+)")
	text = gsub(text, "\2", "%%%%")
	return "^"..text.."$", first ~= nil and second ~= nil and second < first
end

local equipLines, plainLines, equipPrefix, plainStartsWithNumber

local function AddLine(list, template, key, sign, key2, sign2)
	local pattern, swapped = Compile(template)
	if swapped and key2 then
		key, sign, key2, sign2 = key2, sign2, key, sign
	end
	list[#list + 1] = { pattern = pattern, key = key, sign = sign, key2 = key2, sign2 = sign2 }
end

local function BuildLines()
	equipLines, plainLines = {}, {}
	equipPrefix = Normalize(ClientString("ITEM_SPELL_TRIGGER_ONEQUIP", "Equip:"))
	for i = 1, #STAT_LINES do
		local l = STAT_LINES[i]
		AddLine(equipLines, ClientString("TOOLTIP_ITEM_STAT_"..l[1].."_INCREASE", l[3]), l[2], 1)
		AddLine(equipLines, ClientString("TOOLTIP_ITEM_STAT_"..l[1].."_DECREASE", l[4]), l[2], -1)
	end
	local tail = " for all magical spells and effects."
	AddLine(equipLines, ClientString("TOOLTIP_ITEM_STAT_SPELL_HEALING_INCREASE_DAMAGE_INCREASE",
		"Equip: Increases healing done by up to %1$d and damage done by up to %2$d"..tail), "splheal", 1, "spldmg", 1)
	AddLine(equipLines, ClientString("TOOLTIP_ITEM_STAT_SPELL_HEALING_INCREASE_DAMAGE_DECREASE",
		"Equip: Increases healing done by up to %1$d and decreases damage done by up to %2$d"..tail), "splheal", 1, "spldmg", -1)
	AddLine(equipLines, ClientString("TOOLTIP_ITEM_STAT_SPELL_HEALING_DECREASE_DAMAGE_INCREASE",
		"Equip: Decreases healing done by up to %1$d and increases damage done by up to %2$d"..tail), "splheal", -1, "spldmg", 1)
	AddLine(equipLines, ClientString("TOOLTIP_ITEM_STAT_SPELL_HEALING_DECREASE_DAMAGE_DECREASE",
		"Equip: Decreases healing done by up to %1$d and damage done by up to %2$d"..tail), "splheal", -1, "spldmg", -1)
	for i = 1, #EFFECT_LINES do
		equipLines[#equipLines + 1] = { pattern = EFFECT_LINES[i][1], key = EFFECT_LINES[i][2], sign = 1 }
	end
	for i = 1, #PRIMARIES do
		local p = PRIMARIES[i]
		AddLine(plainLines, ClientString(p[1], p[3]), p[2], 1)
	end
	AddLine(plainLines, ClientString("ARMOR_TEMPLATE", "%s Armor"), "armor", 1)
	AddLine(plainLines, ClientString("TOOLTIP_ITEM_STAT_ARMOR_INCREASE", "+%1$d Armor"), "armorbonus", 1)
	AddLine(plainLines, ClientString("TOOLTIP_ITEM_STAT_ARMOR_DECREASE", "-%1$d Armor"), "armorbonus", -1)
	AddLine(plainLines, ClientString("SHIELD_BLOCK_TEMPLATE", "%s Block"), "shieldBlock", 1)
	plainStartsWithNumber = true
	for i = 1, #plainLines do
		local head = sub(plainLines[i].pattern, 2, 3)
		if sub(head, 1, 1) ~= "(" and head ~= "%+" and head ~= "%-" then
			plainStartsWithNumber = false
		end
	end
end

local function Add(stats, key, value)
	stats[key] = (stats[key] or 0) + value
end

-- Permanent enchants ("Enchanted: Stamina +3 and Armor +24"). GetItemStats leaves them out.
local ENCHANT_NAMES = {
	["strength"] = "str", ["agility"] = "agi", ["stamina"] = "sta", ["intellect"] = "int", ["spirit"] = "spi",
	["all stats"] = "allStats", ["stats"] = "allStats",
	["armor"] = "armorbonus", ["defense"] = "defrtng", ["defense skill"] = "defrtng",
	["attack power"] = "atkpwr", ["ranged attack power"] = "rgdatkpwr", ["feral attack power"] = "feratkpwr",
	["spell power"] = "splpwr", ["healing and spell damage"] = "splpwr", ["spell damage and healing"] = "splpwr",
	["spell damage"] = "spldmg", ["damage spells"] = "spldmg",
	["healing"] = "splheal", ["healing spells"] = "splheal", ["healing power"] = "splheal",
	["spell penetration"] = "splpen",
	["block value"] = "block", ["block"] = "block", ["blocking"] = "blockPct",
	["hit"] = "hitPct", ["spell hit"] = "hitPct", ["ranged hit"] = "rhitPct",
	["crit"] = "critPct", ["critical strike"] = "critPct", ["critical strike chance"] = "critPct",
	["spell critical strike"] = "spellCritPct", ["spell crit"] = "spellCritPct",
	["haste"] = "hastePct", ["attack speed"] = "meleeSpeedPct",
	["expertise"] = "expPct", ["dodge"] = "dodgePct", ["parry"] = "parryPct",
	["weapon damage"] = "enchantDmg", ["damage"] = "enchantDmg",
	["mana per 5 sec"] = "manargn", ["mana every 5 sec"] = "manargn", ["mana regen"] = "manargn",
	["health per 5 sec"] = "healthrgn", ["health every 5 sec"] = "healthrgn", ["health regen"] = "healthrgn",
}
for i = 1, #SCHOOLS do
	local s = SCHOOLS[i]
	local school = lower(s[2])
	ENCHANT_NAMES[school.." damage"] = s[3]
	ENCHANT_NAMES[school.." spell damage"] = s[3]
end

local enchantPattern

local function BuildEnchantNames()
	for apiKey, key in pairs(API_STATS) do
		local label = _G[apiKey]
		if type(label) == "string" and label ~= "" and key ~= "wpndmg" and key ~= "feratkpwr" then
			label = Normalize(label)
			if not ENCHANT_NAMES[label] then ENCHANT_NAMES[label] = key end
		end
	end
	for apiKey, key in pairs(API_RATINGS) do
		local label = _G[apiKey]
		if type(label) == "string" and label ~= "" then
			label = Normalize(label)
			if not ENCHANT_NAMES[label] then ENCHANT_NAMES[label] = key end
		end
	end
	if type(ARMOR) == "string" and ARMOR ~= "" then ENCHANT_NAMES[Normalize(ARMOR)] = "armorbonus" end
	local template = Normalize(ClientString("ENCHANTED_TOOLTIP_LINE", "Enchanted: %s"))
	template = gsub(template, "%%%d*%$?s", "\1")
	template = gsub(template, "[%^%$%(%)%.%[%]%*%+%-%?%%]", "%%%0")
	enchantPattern = "^"..gsub(template, "\1", "(.+)").."$"
end

local function Trim(text)
	return (gsub(gsub(text, "^%s+", ""), "[%s%.]+$", ""))
end

local function AddEnchant(enchant, name, number, percent)
	local key = ENCHANT_NAMES[Trim(name)]
	local value = tonumber(number)
	if not key or not value then return false end
	if key == "block" and percent ~= "" then key = "blockPct" end
	local perPct = RATING_PER_PCT[key]
	if perPct and percent == "" then value = value / perPct end
	if key == "allStats" then
		for i = 1, #PRIMARIES do Add(enchant, PRIMARIES[i][2], value) end
	else
		Add(enchant, key, value)
	end
	return true
end

-- Read "name +N" and "+N name" pieces. Commas are already gone, so pieces may run together.
local function ReadEnchant(body)
	local enchant = {}
	local regen = match(body, "^mana regen (%d+) per 5 sec")
	if regen then
		enchant.manargn = tonumber(regen)
		return enchant
	end
	body = gsub(body, "counterweight%s*", "")
	local inner = match(body, "^[^%+%(]*%((.-)%)$")
	if inner then body = inner end
	body = gsub(body, "/", " ")
	body = gsub(body, "%s+", " ")
	body = Trim(body)
	if sub(body, 1, 1) == "+" then
		for number, percent, name in string.gmatch(body, "%+([%d%.]+)(%%?)%s*([^%+]+)") do
			AddEnchant(enchant, (gsub(Trim(name), "%s+and$", "")), number, percent)
		end
	else
		for name, number, percent in string.gmatch(body, "([^%+]+)%+([%d%.]+)(%%?)") do
			AddEnchant(enchant, (gsub(Trim(name), "^and%s+", "")), number, percent)
		end
	end
	if not next(enchant) then return nil end
	-- Healing enchants also raise spell damage, by a third when the line names no damage.
	if enchant.splheal then
		local damage = enchant.spldmg or math.ceil(enchant.splheal / 3)
		Add(enchant, "splpwr", damage)
		enchant.splheal = enchant.splheal - damage
		if enchant.splheal <= 0 then enchant.splheal = nil end
		enchant.spldmg = nil
	end
	return enchant
end

-- Record one lowered, comma-free tooltip line for FLB scoring.
function TyGearFLBReadTooltipLine(info, text, rightText, lineType)
	if not find(text, "%d") then return end
	if not enchantPattern then BuildEnchantNames() end
	local lineTypes = Enum.TooltipDataLineType
	local permanent = lineTypes and type(lineType) == "number" and not (issecretvalue and issecretvalue(lineType))
		and lineType == lineTypes.ItemEnchantmentPermanent
	local enchantBody = match(text, enchantPattern)
	if not enchantBody and permanent then enchantBody = text end
	if enchantBody then
		if not info.flbEnchant then info.flbEnchant = ReadEnchant(Trim(enchantBody)) end
		return
	end
	-- Weapon speed in any locale ("Tempo 1,60" right of the damage line).
	if rightText and info.classID == Enum.ItemClass.Weapon and not info.flbSpeed and type(rightText) == "string" then
		local whole, frac = match(rightText, "(%d+)[%.,](%d+)%s*$")
		local speed = whole and tonumber(whole.."."..frac)
		if speed and speed > 0 and speed < 10 then info.flbSpeed = speed end
	end
	if not equipLines then BuildLines() end
	local list = plainLines
	if sub(text, 1, #equipPrefix) == equipPrefix then
		list = equipLines
	elseif plainStartsWithNumber then
		local c = text:byte(1)
		-- Plain stat lines start with a digit or a sign.
		if c ~= 43 and c ~= 45 and (c < 48 or c > 57) then return end
	end
	for i = 1, #list do
		local line = list[i]
		local a, b = match(text, line.pattern)
		if a then
			local value = tonumber(a)
			if not value then return end
			local tip = info.flbTip
			if not tip then
				tip = {}
				info.flbTip = tip
			end
			Add(tip, line.key, value * line.sign)
			if line.key2 then
				local value2 = tonumber(b)
				if value2 then Add(tip, line.key2, value2 * line.sign2) end
			end
			return
		end
	end
end

local function Number(value)
	if type(value) ~= "number" then return nil end
	if issecretvalue and issecretvalue(value) then return nil end
	return value
end

-- Build the item's FLB stat table once per parse. The result is never changed afterwards,
-- so item info clones can share it.
function TyGearFLBBuildItemStats(info, raw)
	if info.flbStats then return info.flbStats end
	info.flbRead = nil
	local stats = {}
	local tip = info.flbTip
	info.flbTip = nil
	local apiArmor, apiBonusArmor, apiDps
	if type(raw) == "table" then
		for apiKey, rawValue in pairs(raw) do
			local value = Number(rawValue)
			if value and value ~= 0 and type(apiKey) == "string" then
				local key = API_STATS[apiKey]
				if key then
					Add(stats, key, value)
				else
					key = API_RATINGS[apiKey]
					if key then
						Add(stats, key, value / RATING_PER_PCT[key])
					elseif apiKey == "RESISTANCE0_NAME" then
						apiArmor = value
					elseif apiKey == "ITEM_MOD_EXTRA_ARMOR_SHORT" then
						apiBonusArmor = value
					elseif apiKey == "ITEM_MOD_DAMAGE_PER_SECOND_SHORT" then
						apiDps = value
					end
				end
			end
		end
	end
	-- Equal healing and damage is generic spell power.
	if not stats.splpwr and stats.spldmg and stats.spldmg == stats.splheal then
		stats.splpwr = stats.spldmg
		stats.spldmg, stats.splheal = nil, nil
	end

	local bonusArmor = apiBonusArmor
	local shieldBlock
	if tip then
		shieldBlock = tip.shieldBlock
		if not bonusArmor then bonusArmor = tip.armorbonus end
		-- The API may report a narrower hit or crit effect under the generic key.
		if tip.rhitPct and not tip.hitPct and stats.hitPct and not stats.rhitPct then stats.hitPct = nil end
		if (tip.physCritPct or tip.spellCritPct) and not tip.critPct and stats.critPct then stats.critPct = nil end
		local apiPower = stats.splpwr
		local apiPair = stats.spldmg or stats.splheal
		for key, value in pairs(tip) do
			if key ~= "armor" and key ~= "armorbonus" and key ~= "shieldBlock" and stats[key] == nil
			and not (apiPower and (key == "spldmg" or key == "splheal"))
			and not (apiPair and key == "splpwr") then
				stats[key] = value
			end
		end
	end
	if shieldBlock then
		stats.block = shieldBlock + (stats.block or 0)
	end

	local tipArmor = tip and tip.armor
	if apiArmor then
		local base = apiArmor
		if bonusArmor and not (tipArmor and tipArmor == apiArmor) then
			base = apiArmor - bonusArmor
		end
		if base > 0 then stats.armor = base end
	elseif tipArmor then
		stats.armor = tipArmor
	end
	if bonusArmor then stats.armorbonus = bonusArmor end

	if not apiDps and info.classID == Enum.ItemClass.Weapon then
		apiDps = info.DPS
		local bonus = info.WeaponDamageBonus or 0
		if bonus > 0 and info.MinDamage and info.MaxDamage and info.WeaponSpeed and info.WeaponSpeed > 0 then
			apiDps = (info.MinDamage + info.MaxDamage) / 2 / info.WeaponSpeed
		end
	end
	info.flbSpeed = info.WeaponSpeed or info.flbSpeed
	info.flbDps = apiDps

	local enchant = info.flbEnchant
	if enchant then
		info.flbEnchant = nil
		local ranged = info.isRangedWeapon
		for key, value in pairs(enchant) do
			if key == "enchantDmg" then
				if info.classID == Enum.ItemClass.Weapon then info.flbEnchantDmg = value end
			elseif key == "critPct" and ranged then
				Add(stats, "rangedCritPct", value)
			else
				Add(stats, key, value)
			end
		end
	end
	info.flbStats = stats
	return stats
end

-- Items parsed before FLB weights were active have no FLB stats yet.
local function ItemStats(info)
	local stats = info.flbStats
	if stats then return stats end
	local raw = TyGearGetItemStatsTable and TyGearGetItemStatsTable(info.link, info.id)
	stats = TyGearFLBBuildItemStats(info, raw)
	if not raw or next(raw) == nil then
		stats.str = stats.str or info.Strength
		stats.agi = stats.agi or info.Agility
		stats.sta = stats.sta or info.Stamina
		stats.int = stats.int or info.Intellect
		stats.spi = stats.spi or info.Spirit
		stats.armor = stats.armor or info.Armor
		stats.atkpwr = stats.atkpwr or info.AttackPower
		stats.rgdatkpwr = stats.rgdatkpwr or info.RangedAttackPower
		stats.splpwr = stats.splpwr or info.SpellPower
		stats.manargn = stats.manargn or info.Mp5
		stats.defrtng = stats.defrtng or info.Defense
		stats.splpen = stats.splpen or info.SpellPenetration
		stats.critPct = stats.critPct or info.Crit
		stats.hitPct = stats.hitPct or info.Hit
		stats.dodgePct = stats.dodgePct or info.Dodge
		stats.parryPct = stats.parryPct or info.Parry
		stats.expPct = stats.expPct or info.Expertise
		stats.hastePct = stats.hastePct or info.Haste
		stats.block = stats.block or info.Block
	end
	return stats
end
TyGearFLBItemStats = ItemStats

local SPEED_REF_TWO_HAND, SPEED_REF_RANGED, SPEED_REF_OTHER = 3.3, 2.8, 2.4
local CURVE_STEP = 0.4

local function SpeedRule(weights, key)
	local rule = {
		weight = weights[key] or 0,
		ref = weights[key.."Ref"],
	}
	for _, side in ipairs({ "Fast", "Slow" }) do
		local points = {}
		for i, letter in ipairs({ "A", "B", "C" }) do
			local point = weights[key..side..letter]
			if not point then break end
			points[i] = point
		end
		if #points > 0 then rule[side] = points end
	end
	return rule
end

local function SpeedScore(rule, speed, defaultRef)
	if not speed or speed <= 0 then return 0 end
	local delta = speed - (rule.ref or defaultRef)
	local curve = delta < 0 and rule.Fast or rule.Slow
	if delta == 0 then return 0 end
	if curve then
		local distance = abs(delta)
		local index = math.ceil(distance / CURVE_STEP)
		if index > #curve then index = #curve end
		local before = index > 1 and curve[index - 1] or 0
		local slope = (curve[index] - before) / CURVE_STEP
		return before + slope * (distance - (index - 1) * CURVE_STEP)
	end
	return delta * 10 * rule.weight
end

-- Prepare the live FLB weights for scoring.
function TyGearFLBCreateScoring(weights, class, flbSpec)
	local w = {}
	for key, value in pairs(weights) do
		value = tonumber(value)
		if value then w[key] = value end
	end
	-- Older FLB releases weighed expertise and haste per rating point.
	if not w.expPct and w.exprtng then w.expPct = w.exprtng * RATING_PER_PCT.expPct end
	if not w.hastePct and w.hastertng then w.hastePct = w.hastertng * RATING_PER_PCT.hastePct end

	local statWeights = {}
	for key, value in pairs(w) do
		if value ~= 0 and not NON_STAT_KEYS[key] and not find(key, "Ref$")
		and not find(key, "peed[FS][al][so][tw]") and key ~= "exprtng" and key ~= "hastertng" then
			statWeights[key] = value
		end
	end

	local dps = w.dps or 0
	local rangedDps = w.rangedDps or 0
	local formSpeed = class == "DRUID" and ((flbSpec == "feral" and 1.0) or (flbSpec == "bear" and 2.5)) or nil
	local weaponDamage = dps / (formSpeed or w.speedRef or SPEED_REF_OTHER)
	if w.ohDps then weaponDamage = weaponDamage + w.ohDps / (w.ohSpeedRef or SPEED_REF_OTHER) end
	if w.rangedDps and class ~= "PRIEST" and class ~= "MAGE" and class ~= "WARLOCK" then
		weaponDamage = weaponDamage + rangedDps / (w.rangedSpeedRef or SPEED_REF_RANGED)
	end
	statWeights.wpndmg = weaponDamage ~= 0 and weaponDamage or nil

	-- Crit with weapons or spells alone shares the crit weight. FLB's per-spec share
	-- is not in the API, so estimate it from the live spell and attack power weights.
	local crit = w.critPct or 0
	if crit ~= 0 then
		local spell = max(w.splpwr or 0, w.spldmg or 0, w.splheal or 0)
		local physical = max(w.atkpwr or 0, w.rgdatkpwr or 0, w.feratkpwr or 0)
		local spellShare = 0
		if spell > 0 then
			spellShare = physical > 0 and 0.5 or 1
		end
		statWeights.spellCritPct = spellShare > 0 and crit * spellShare or nil
		statWeights.physCritPct = spellShare < 1 and crit * (1 - spellShare) or nil
	end

	local haste = w.hastePct or 0
	if haste ~= 0 and class ~= "PRIEST" and class ~= "MAGE" and class ~= "WARLOCK" then
		local ap, rap = w.atkpwr or 0, w.rgdatkpwr or 0
		local share = (class == "HUNTER" and ap > 0) and max(0, ap - rap) / ap or 1
		if share > 0 then statWeights.meleeSpeedPct = haste * share end
	end
	if crit ~= 0 and class == "HUNTER" and rangedDps > dps then statWeights.rangedCritPct = crit end

	-- Keep TyGear's small floors so otherwise-unscored gear still compares.
	if not statWeights.armor then statWeights.armor = 0.001 end
	if not statWeights.armorbonus then statWeights.armorbonus = 0.001 end
	for i = 1, #PRIMARIES do
		local key = PRIMARIES[i][2]
		if not statWeights[key] then statWeights[key] = 0.01 end
	end

	return {
		stats = statWeights,
		dps = dps,
		ohDps = w.ohDps or dps * 0.5,
		rangedDps = rangedDps,
		speed = SpeedRule(w, "speed"),
		ohSpeed = SpeedRule(w, "ohSpeed"),
		rangedSpeed = SpeedRule(w, "rangedSpeed"),
		form = formSpeed ~= nil,
		types = {
			dagger = w.dagger, daggerRef = w.daggerRef, ohDagger = w.ohDagger,
			ohAxeSword = w.ohAxeSword, thSword = w.thSword, thAxe = w.thAxe,
		},
	}
end

local function TypeScore(types, info, offHand)
	local subclass = info.subclassID
	if subclass == 15 then
		if offHand then return types.ohDagger or 0 end
		local value = types.dagger or 0
		local ref = types.daggerRef
		if value ~= 0 and ref and ref > 0 and info.MinDamage and info.MaxDamage then
			return value * (info.MinDamage + info.MaxDamage) / 2 / ref
		end
		return value
	end
	if offHand then
		if subclass == 0 or subclass == 7 then return types.ohAxeSword or 0 end
	elseif subclass == 8 then
		return types.thSword or 0
	elseif subclass == 1 or subclass == 6 then
		return types.thAxe or 0
	end
	return 0
end

-- breakdown: optional list that receives each contribution (see TyGearAddScorePart).
function TyGearFLBWeaponScore(flb, info, gearSlot, breakdown)
	if info.classID ~= Enum.ItemClass.Weapon then return 0 end
	ItemStats(info)
	local dps = info.flbDps
	if not dps or dps <= 0 then return 0 end
	local speed = info.flbSpeed or info.WeaponSpeed
	local inv = Enum.InventoryType
	local invType = info.invType
	local enchantDmg = not flb.form and info.flbEnchantDmg or 0
	if enchantDmg ~= 0 then
		dps = dps + enchantDmg / ((speed and speed > 0) and speed or SPEED_REF_OTHER)
	end
	local dpsWeight, rule, ref, typeScore, dpsKey, speedKey
	if info.isRangedWeapon or invType == inv.IndexRangedType or invType == inv.IndexThrownType
	or invType == inv.IndexRangedrightType then
		dpsWeight, rule, ref, typeScore = flb.rangedDps, flb.rangedSpeed, SPEED_REF_RANGED, 0
		dpsKey, speedKey = "rangedDps", "rangedSpeed"
	else
		local offHand = gearSlot == INVSLOT_OFFHAND or (gearSlot == nil and invType == inv.IndexWeaponoffhandType)
		ref = invType == inv.Index2HweaponType and SPEED_REF_TWO_HAND or SPEED_REF_OTHER
		typeScore = TypeScore(flb.types, info, offHand)
		if offHand then
			dpsWeight, rule, dpsKey, speedKey = flb.ohDps, flb.ohSpeed, "ohDps", "ohSpeed"
		else
			dpsWeight, rule, dpsKey, speedKey = flb.dps, flb.speed, "dps", "speed"
		end
	end
	local speedScore = SpeedScore(rule, speed, ref)
	local score = dps * dpsWeight + speedScore + typeScore
	if breakdown then
		TyGearAddScorePart(breakdown, dpsKey, dps, dpsWeight)
		if speedScore ~= 0 then
			local delta = speed - (rule.ref or ref)
			local curve = delta < 0 and rule.Fast or rule.Slow
			if curve then
				TyGearAddScorePart(breakdown, speedKey.."Curve", delta, nil, speedScore)
			else
				TyGearAddScorePart(breakdown, speedKey, delta * 10, rule.weight, speedScore)
			end
		end
		if typeScore ~= 0 then TyGearAddScorePart(breakdown, "weaponType", nil, nil, typeScore) end
		if score < 0 then TyGearAddScorePart(breakdown, "weaponFloor", nil, nil, -score) end
	end
	return max(0, score)
end

function TyGearFLBScoreItem(flb, info, gearSlot, breakdown)
	local stats = ItemStats(info)
	local weights = flb.stats
	local score = 0
	for key, value in pairs(stats) do
		local weight = weights[key]
		if weight then score = score + value * weight end
		if breakdown then TyGearAddScorePart(breakdown, key, value, weight or 0) end
	end
	return score + TyGearFLBWeaponScore(flb, info, gearSlot, breakdown)
end
