-- Spec tooltips for all weight modes: Spec: value +x%; rings vs worse equipped.
-- Run with: lua5.1 tests/tooltip_spec_percent.lua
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
	INVSLOT_FINGER1 = 11,
	INVSLOT_FINGER2 = 12,
	INVSLOT_TRINKET1 = 13,
	INVSLOT_TRINKET2 = 14,
	INVSLOT_MAINHAND = 16,
	INVSLOT_HEAD = 1,
	GREEN_FONT_COLOR_CODE = "|cff00ff00",
	RED_FONT_COLOR_CODE = "|cffff0000",
	FONT_COLOR_CODE_CLOSE = "|r",
	TyGearStatWeightSystemForeverLevelingBIS = "ForeverLevelingBIS",
	TyGearStatWeightSystemMythicSim = "MythicSim",
	TyGearEquippedItems = {},
}
setmetatable(env, { __index = _G })

local function loadFn(pattern)
	local body = extractBlock(pattern)
	local chunk = assert(loadstring(body))
	setfenv(chunk, env)
	chunk()
end

loadFn("function TyGearUsesSpecPercentTooltipFormat%(%)")
loadFn("function TyGearIsRingOrTrinketTooltipItem%(info%)")
loadFn("function TyGearGetWorseEquippedDualSlotScore%(info%)")
loadFn("function TyGearGetSpecPercentTooltipCompareAgainst%(info, lowestScoringEquippedItemScore%)")
loadFn("function TyGearRoundTooltipPercent%(pct%)")
loadFn("function TyGearFormatSpecPercentTooltipValue%(thisScore, compareAgainst, showDelta%)")
loadFn("function TyGearGetSpecPercentTooltipSpecLabel%(%)")
loadFn("function TyGearShouldShowWontEquipTooltipLabel%(info, viewingEquipped, isShoppingTooltip, thisScore, compareAgainst, showComparisonOutcome%)")

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

env.TyGearGetStatWeightSystem = function()
	return "ForeverLevelingBIS"
end
eq(env.TyGearUsesSpecPercentTooltipFormat(), true, "FLB uses spec percent format")
env.TyGearGetStatWeightSystem = function()
	return "MythicSim"
end
eq(env.TyGearUsesSpecPercentTooltipFormat(), true, "MythicSim uses spec percent format")
env.TyGearGetStatWeightSystem = function()
	return "Pawn"
end
eq(env.TyGearUsesSpecPercentTooltipFormat(), true, "Pawn uses spec percent format")
env.TyGearGetStatWeightSystem = function()
	return "Personal"
end
eq(env.TyGearUsesSpecPercentTooltipFormat(), true, "Personal uses spec percent format")

local ring = {
	numValidGearSlots = 2,
	validGearSlots = { 11, 12 },
}
eq(env.TyGearIsRingOrTrinketTooltipItem(ring), true, "finger is ring/trinket")
local trinket = {
	numValidGearSlots = 2,
	validGearSlots = { 13, 14 },
}
eq(env.TyGearIsRingOrTrinketTooltipItem(trinket), true, "trinket is ring/trinket")
local oneHand = {
	is1hWeaponOrOffHand = true,
	numValidGearSlots = 2,
	validGearSlots = { 16, 17 },
}
eq(env.TyGearIsRingOrTrinketTooltipItem(oneHand), false, "1H dual slots are not ring/trinket")
local helm = {
	numValidGearSlots = 1,
	validGearSlots = { 1 },
}
eq(env.TyGearIsRingOrTrinketTooltipItem(helm), false, "single slot is not ring/trinket")

env.TyGearEquippedItems = {
	[11] = { score = 40, info = { empty = false } },
	[12] = { score = 25, info = { empty = false } },
}
eq(env.TyGearGetWorseEquippedDualSlotScore(ring), 25, "worse ring is the lower score")
eq(env.TyGearGetSpecPercentTooltipCompareAgainst(ring, 40), 25, "ring compare uses worse, not pick-target")
eq(env.TyGearGetSpecPercentTooltipCompareAgainst(helm, 18), 18, "1H/single uses replacement target score")
eq(env.TyGearGetSpecPercentTooltipCompareAgainst(oneHand, 55), 55, "1H uses replacement target score")

env.TyGearEquippedItems = {
	[11] = { score = 40, info = { empty = false } },
	[12] = { info = { empty = true } },
}
eq(env.TyGearGetWorseEquippedDualSlotScore(ring), 0, "empty ring slot counts as 0")

eq(env.TyGearRoundTooltipPercent(7.4), 7, "pct round down")
eq(env.TyGearRoundTooltipPercent(7.5), 8, "pct round half up")
eq(env.TyGearRoundTooltipPercent(-7.5), -8, "pct round half away for negative")

local text, _ = env.TyGearFormatSpecPercentTooltipValue(110, 100, true)
eq(text, "110 |cff00ff00+10%|r", "upgrade shows green +pct")
text = env.TyGearFormatSpecPercentTooltipValue(90, 100, true)
eq(text, "90 |cffff0000-10%|r", "downgrade shows red -pct")
text = env.TyGearFormatSpecPercentTooltipValue(100, 100, true)
eq(text, "100 +0%", "equal shows +0%")
text = env.TyGearFormatSpecPercentTooltipValue(42, 0, true)
eq(text, "42", "empty baseline omits percent")
text = env.TyGearFormatSpecPercentTooltipValue(42, 100, false)
eq(text, "42", "no delta when showDelta false")

env.TyGearGetClassAndSpec = function()
	return "Paladin", "PALADIN", "Retribution", 2
end
env.TyGearSpecColoredText = function(class, spec)
	return "|"..class.."|"..spec.."|"
end
eq(env.TyGearGetSpecPercentTooltipSpecLabel(), "|PALADIN|Retribution|", "spec label uses TyGearSpecColoredText")

-- Equipped / ShoppingTooltip side must never show "(won't equip)" even if unusable was
-- falsely set from comparison-colored red stats (Skeletal Gauntlets vs Shucking Gloves).
eq(
	env.TyGearShouldShowWontEquipTooltipLabel({ unusable = 1 }, true, false, 10.95, 3.37, false),
	false,
	"equipped better piece never gets won't-equip"
)
eq(
	env.TyGearShouldShowWontEquipTooltipLabel({ unusable = 1 }, true, true, 10.95, 3.37, false),
	false,
	"shopping tooltip for equipped never gets won't-equip"
)
eq(
	env.TyGearShouldShowWontEquipTooltipLabel({ unusable = 1 }, false, true, 10.95, 3.37, false),
	false,
	"shopping tooltip alone never gets won't-equip"
)
-- Worse / non-upgrade candidate gets the label from comparison outcome.
eq(
	env.TyGearShouldShowWontEquipTooltipLabel({}, false, false, 3.37, 10.95, true),
	true,
	"worse candidate gets won't-equip from score compare"
)
eq(
	env.TyGearShouldShowWontEquipTooltipLabel({}, false, false, 12, 10.95, true),
	false,
	"upgrade candidate without unusable has no won't-equip"
)
eq(
	env.TyGearShouldShowWontEquipTooltipLabel({ unusable = 1 }, false, false, 12, 10.95, true),
	true,
	"unusable upgrade candidate still gets won't-equip"
)
eq(
	env.TyGearShouldShowWontEquipTooltipLabel({}, false, false, 3.37, 10.95, false),
	false,
	"no comparison outcome: worse alone is not won't-equip"
)
-- 2H weapon compare: better equipped side (Greathammer 195 vs staff 90) must not get the
-- label when equipped/shopping detection misses but score still wins/ties the baseline.
eq(
	env.TyGearShouldShowWontEquipTooltipLabel({ unusable = 1 }, false, false, 195.68, 195.68, false),
	false,
	"2H better side with false unusable and no candidate compare: no won't-equip"
)
eq(
	env.TyGearShouldShowWontEquipTooltipLabel({ unusable = 1 }, false, false, 195.68, 90.037, false),
	false,
	"2H better score than baseline without candidate compare: no won't-equip"
)
eq(
	env.TyGearShouldShowWontEquipTooltipLabel({}, false, false, 90.037, 195.68, true),
	true,
	"2H worse staff candidate gets won't-equip from score compare"
)
eq(
	env.TyGearShouldShowWontEquipTooltipLabel({ unusable = 1 }, false, false, 90.037, 195.68, true),
	true,
	"2H worse unusable staff candidate gets won't-equip"
)

print("tooltip spec percent: ok")
