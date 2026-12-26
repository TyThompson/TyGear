-- Bag hovers keep a score and skip the equipped-gear comparison. Gear still compares.
-- Run with: lua5.1 tests/tooltip_bag_comparison.lua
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
	Enum = {
		ItemClass = { Container = 1, Armor = 4, Weapon = 2 },
		InventoryType = { IndexBagType = 18, IndexHeadType = 1, IndexFingerType = 11 },
	},
}
setmetatable(env, { __index = _G })

local function loadFn(pattern)
	local body = extractBlock(pattern)
	local chunk = assert(loadstring(body))
	setfenv(chunk, env)
	chunk()
end

loadFn("function TyGearIsBagTooltipItem%(info%)")
loadFn("function TyGearShouldAddTooltipEquippedComparison%(info%)")

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual), 2)
	end
end

local bag = {
	classID = 1,
	equipLoc = "INVTYPE_BAG",
	invType = 18,
	numValidGearSlots = 4,
	validGearSlots = { 20, 21, 22, 23 },
}
local reagentBag = {
	classID = 1,
	isReagentBag = 1,
	equipLoc = "INVTYPE_REAGENTBAG",
	invType = 18,
	numValidGearSlots = 1,
	validGearSlots = { 35 },
}
local soulBag = {
	classID = 1,
	isSoulBag = 1,
	subclassID = 1,
	numValidGearSlots = 1,
	validGearSlots = { 35 },
}
local helm = {
	classID = 4,
	equipLoc = "INVTYPE_HEAD",
	invType = 1,
	numValidGearSlots = 1,
	validGearSlots = { 1 },
}
local ring = {
	classID = 4,
	equipLoc = "INVTYPE_FINGER",
	invType = 11,
	numValidGearSlots = 2,
	validGearSlots = { 11, 12 },
}

eq(env.TyGearIsBagTooltipItem(bag), true, "normal bag is a bag tooltip item")
eq(env.TyGearIsBagTooltipItem(reagentBag), true, "reagent bag is a bag tooltip item")
eq(env.TyGearIsBagTooltipItem(soulBag), true, "soul bag is a bag tooltip item")
eq(env.TyGearIsBagTooltipItem({ equipLoc = "INVTYPE_BAG" }), true, "INVTYPE_BAG without class is a bag")
eq(env.TyGearIsBagTooltipItem({ invType = 18 }), true, "IndexBagType without class is a bag")
eq(env.TyGearIsBagTooltipItem(helm), false, "helm is gear, not a bag")
eq(env.TyGearIsBagTooltipItem(ring), false, "ring is gear, not a bag")
eq(env.TyGearIsBagTooltipItem(nil), false, "missing info is not a bag")

eq(env.TyGearShouldAddTooltipEquippedComparison(bag), false, "bag hover skips equipped-gear comparison")
eq(env.TyGearShouldAddTooltipEquippedComparison(reagentBag), false, "reagent bag hover skips equipped-gear comparison")
eq(env.TyGearShouldAddTooltipEquippedComparison(helm), true, "helm still compares against equipped gear")
eq(env.TyGearShouldAddTooltipEquippedComparison(ring), true, "ring still compares against equipped gear")

local hook = extractBlock("function TyGearTooltipHook%(tooltip, tooltipData%)")
eq(hook:find("TyGearShouldAddTooltipEquippedComparison%(info%)", 1) ~= nil, true, "tooltip hook asks whether to compare")
eq(hook:find("local compareToEquipped = TyGearShouldAddTooltipEquippedComparison%(info%)") ~= nil, true, "tooltip hook stores the bag comparison gate")
eq(hook:find("local shouldShowComparisonLine = compareToEquipped and") ~= nil, true, "comparison line is gated for bags")
eq(hook:find("local showDelta = compareToEquipped and") ~= nil, true, "spec percent delta is gated for bags")
eq(hook:find("local multiSlotNonWeapon = compareToEquipped and") ~= nil, true, "multi-slot bag set comparison is gated")
eq(hook:find("shouldShowComparisonLine = %(not isAComparisonTooltip") ~= nil, false, "comparison line is no longer ungated")

-- Gear comparison flags still exist so helm/ring hovers keep today's behavior.
eq(hook:find("pairedAgainstTwoHand", 1, true) ~= nil, true, "weapon pairing comparison stays for gear")
eq(hook:find("TyGearGetSpecPercentTooltipCompareAgainst", 1, true) ~= nil, true, "gear spec percent still uses equipped baseline")

print("tooltip bag comparison: ok")
