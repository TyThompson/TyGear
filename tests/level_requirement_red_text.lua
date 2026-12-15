-- Level-requirement red text must not set generic found-red-text / unusable.
-- Equip is gated separately via item min level vs UnitLevel (see level_equip_gate.lua).
-- Class and other requirement lines still count as blocking red text.
-- Run with: lua5.1 tests/level_requirement_red_text.lua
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

local body = extractFunction("TyGearLineIsLevelRequirement")
local env = {
	type = type,
	string = string,
	ITEM_MIN_LEVEL = "Requires Level %d",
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

eq(env.TyGearLineIsLevelRequirement("requires level 60"), true, "English Requires Level 60")
eq(env.TyGearLineIsLevelRequirement("requires level 80[...]"), true, "truncated Requires Level still matches")
eq(env.TyGearLineIsLevelRequirement("requires level 80 or below"), true, "set-bonus style level line")
eq(env.TyGearLineIsLevelRequirement("classes: mage"), false, "class restriction is not a level line")
eq(env.TyGearLineIsLevelRequirement("requires skinning (75)"), false, "profession skill is not a level line")
eq(env.TyGearLineIsLevelRequirement("mail"), false, "armor type is not a level line")
eq(env.TyGearLineIsLevelRequirement(""), false, "empty string")
eq(env.TyGearLineIsLevelRequirement(nil), false, "nil")

env.ITEM_MIN_LEVEL = "Benötigt Stufe %d"
eq(env.TyGearLineIsLevelRequirement("benötigt stufe 60"), true, "localized ITEM_MIN_LEVEL prefix")
eq(env.TyGearLineIsLevelRequirement("requires skinning (75)"), false, "skill line still ignored with DE format")
-- English phrase still works when the client format is localized.
eq(env.TyGearLineIsLevelRequirement("requires level 60"), true, "English fallback with DE ITEM_MIN_LEVEL")

-- Red-text gate must branch on TyGearLineIsLevelRequirement before marking unusable.
assert(source:find("elseif TyGearLineIsLevelRequirement%(leftLower%) then", 1, false),
	"left red-text gate must skip level requirements")
assert(source:find("elseif TyGearLineIsLevelRequirement%(rightLower%) then", 1, false),
	"right red-text gate must skip level requirements (record requiredLevel, not found-red-text)")
assert(not source:find('if %(not info%.unusable and strfind%(text, "requires level"', 1, false),
	"old inline requires-level unusable branch must be gone")

print("level requirement red text: ok")
