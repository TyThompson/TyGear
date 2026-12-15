-- Below item min level: equip / equipbatch blocked; loot rolls still allowed.
-- Level-requirement red text stays non-generic (no found-red-text); gate is itemMinLevel vs UnitLevel.
-- Run with: lua5.1 tests/level_equip_gate.lua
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

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

-- Load helpers that the equip gate depends on.
local env = {
	type = type,
	string = string,
	tonumber = tonumber,
	tostring = tostring,
	select = select,
	ITEM_MIN_LEVEL = "Requires Level %d",
	GetItemInfo = nil,
	UnitLevel = function() return 50 end,
}
setmetatable(env, { __index = _G })

for _, name in ipairs({
	"TyGearLineIsLevelRequirement",
	"TyGearLevelRequirementFromLine",
	"TyGearGetItemMinLevel",
	"TyGearApplyBelowRequiredLevelEquipGate",
}) do
	local body = extractFunction(name)
	local chunk = assert(loadstring(body))
	setfenv(chunk, env)
	chunk()
end

eq(env.TyGearLevelRequirementFromLine("requires level 60"), 60, "parse Requires Level 60")
eq(env.TyGearLevelRequirementFromLine("classes: mage"), nil, "class line is not a level req")

-- Tooltip-sourced requiredLevel below player → unusable + rollDespite, not found-red-text.
local info = { requiredLevel = 60 }
env.TyGearApplyBelowRequiredLevelEquipGate(info)
eq(info.unusable, 1, "below level marks unusable for equip")
eq(info.rollDespiteLevelRequirement, 1, "rolls still allowed via rollDespite")
eq(info.belowRequiredLevel, 1, "belowRequiredLevel flag set")
eq(info.Within5levels, nil, "60 vs 50 is more than 5 levels")
eq(info.reason, "(requires level 60)", "reason is dedicated level gate, not found red text")
eq(info.itemMinLevel, 60, "itemMinLevel stored")

-- Within 5 levels still sets Within5levels for already-own roll helpers.
info = { requiredLevel = 54 }
env.TyGearApplyBelowRequiredLevelEquipGate(info)
eq(info.Within5levels, 1, "within 5 levels flags Within5levels")
eq(info.rollDespiteLevelRequirement, 1, "within 5 still rollDespite for rolls")
eq(info.unusable, 1, "within 5 still blocks equip")

-- Already at or above required level: no gate.
info = { requiredLevel = 50 }
env.TyGearApplyBelowRequiredLevelEquipGate(info)
eq(info.unusable, nil, "at required level stays usable")
eq(info.rollDespiteLevelRequirement, nil, "at level no rollDespite")

-- GetItemInfo itemMinLevel path (no tooltip requiredLevel).
env.GetItemInfo = function()
	return "Boots", "link", 4, 60, 60
end
info = { id = 12345 }
env.TyGearApplyBelowRequiredLevelEquipGate(info)
eq(info.unusable, 1, "GetItemInfo min level gates equip")
eq(info.itemMinLevel, 60, "min level from GetItemInfo")
eq(info.reason, "(requires level 60)", "reason from GetItemInfo path")

-- Do not overwrite an existing unusable reason (e.g. weapon skill).
info = { requiredLevel = 60, unusable = 1, reason = "(weapon skill not learned yet)" }
env.TyGearApplyBelowRequiredLevelEquipGate(info)
eq(info.reason, "(weapon skill not learned yet)", "existing unusable reason kept")

-- ShouldAutoEquip / ConsiderItem / roll sanity must honor the gate and allow rolls.
assert(source:find("if info%.belowRequiredLevel or info%.rollDespiteLevelRequirement then return false end", 1, false),
	"TyGearShouldAutoEquipItem must refuse below-level gear")
assert(source:find("info%.rollDespiteLevelRequirement", 1, false),
	"rollDespiteLevelRequirement must appear for roll paths")
assert(source:find("rollDespiteMissingWeaponSkill or info%.rollDespiteLevelRequirement", 1, false)
	or source:find("info%.rollDespiteLevelRequirement%)%)%) then", 1, false),
	"TyGearConsiderItem must allow rolls despite level")
assert(source:find("TyGearApplyBelowRequiredLevelEquipGate%(info%)", 1, false),
	"ReadItemInfo must apply the level equip gate")
assert(source:find("requires a higher level, so rolling but not equipping yet", 1, false),
	"loot roll chat must mention level wait without blocking the roll")

-- #180 path: level red text still skipped for found-red-text.
assert(source:find("elseif TyGearLineIsLevelRequirement%(leftLower%) then", 1, false),
	"left red-text must still skip level requirements as found-red-text")

print("level equip gate: ok")
