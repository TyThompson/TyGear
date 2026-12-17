-- Self-equipped tooltips show only the (this) score line; bag/loot keep (equipped)+(this).
-- Run with: lua5.1 tests/tooltip_equipped_score.lua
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

local env = {}
setmetatable(env, { __index = _G })

local function loadFn(pattern)
	local body = extractBlock(pattern)
	local chunk = assert(loadstring(body))
	setfenv(chunk, env)
	chunk()
end

env.INVSLOT_TABARD = 19
env.INVSLOT_MAINHAND = 16

loadFn("function TyGearGetEquippedSlotFromItemGUID%(guid%)")
loadFn("function TyGearGetEquippedSlotFromItemIdentity%(guid, link%)")
loadFn("function TyGearIsTooltipViewingEquippedItem%(equippedSlot, guid, info, tooltip%)")
loadFn("function TyGearShouldShowEquippedTooltipScoreLine%(viewingEquippedItem, shouldShowComparisonLine, shouldShowBestSet%)")
loadFn("function TyGearGetTooltipScoreThisLabel%(viewingEquippedItem, shouldShowComparisonLine, shouldShowBestSet, numValidGearSlots%)")

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

local function eqTruthy(actual, label)
	if not actual then
		error(label.."\n  expected truthy\n  actual:   "..tostring(actual))
	end
end

local guid = "Item-6931-0-400000009843012F"
env.TyGearEquippedItems = {
	[5] = { info = { guid = guid }, equipped = 1 },
}

eq(env.TyGearIsTooltipViewingEquippedItem(5, nil, nil, nil), 5, "equipped slot short-circuits")
eq(env.TyGearIsTooltipViewingEquippedItem(nil, guid, nil, nil), 5, "guid matches worn slot")
eq(env.TyGearIsTooltipViewingEquippedItem(nil, nil, { guid = guid }, nil), 5, "info.guid matches worn slot")
eq(env.TyGearIsTooltipViewingEquippedItem(nil, "Item-other", nil, nil), nil, "other guid is not worn")

local tooltipEquipped = {
	IsEquippedItem = function() return true end,
}
eqTruthy(env.TyGearIsTooltipViewingEquippedItem(nil, nil, nil, tooltipEquipped), "IsEquippedItem marks viewing equipped")

local tooltipBag = {
	IsEquippedItem = function() return false end,
}
eq(env.TyGearIsTooltipViewingEquippedItem(nil, nil, nil, tooltipBag), nil, "bag tooltip is not viewing equipped")

-- 2H: SyncTwoHandTabardSlot parks the weapon on tabard and clears MH.equipped.
local greathammerLink = "|cffa335ee|Hitem:279895::::::::16:::::::|h[Ironforge Greathammer]|h|r"
local greathammerGuid = "Item-2H-GREATHAMMER"
env.TyGearEquippedItems = {
	[env.INVSLOT_MAINHAND] = { info = { empty = 1 }, equipped = nil, score = 0 },
	[env.INVSLOT_TABARD] = {
		info = { guid = greathammerGuid, link = greathammerLink, id = 279895 },
		equipped = 1,
		score = 195.68,
	},
}
eq(
	env.TyGearGetEquippedSlotFromItemGUID(greathammerGuid),
	env.INVSLOT_TABARD,
	"2H guid resolves via tabard slot"
)
eq(
	env.TyGearGetEquippedSlotFromItemIdentity(nil, greathammerLink),
	env.INVSLOT_TABARD,
	"2H ShoppingTooltip without guid matches worn link on tabard"
)
eqTruthy(
	env.TyGearIsTooltipViewingEquippedItem(nil, nil, { link = greathammerLink, id = 279895 }, tooltipBag),
	"2H hyperlink tooltip is viewing equipped via tabard link"
)
eq(
	env.TyGearIsTooltipViewingEquippedItem(nil, nil, { link = "|cffffffff|Hitem:15397|h[Oakthrush Staff]|h|r", id = 15397 }, tooltipBag),
	nil,
	"2H bag staff is not viewing equipped"
)

-- Self-equipped: never show the (equipped) line; always label (this).
eq(env.TyGearShouldShowEquippedTooltipScoreLine(true, true, false), false, "self: hide equipped even if comparison would show")
eq(env.TyGearShouldShowEquippedTooltipScoreLine(true, false, true), false, "self: hide equipped even for multi-slot best-set")
eq(env.TyGearGetTooltipScoreThisLabel(true, false, false, 1), " (this)", "self: (this) label")
eq(env.TyGearGetTooltipScoreThisLabel(true, true, true, 2), " (this)", "self: (this) not best-set label")

-- Bag/loot vs equipped: keep both lines as today.
eqTruthy(env.TyGearShouldShowEquippedTooltipScoreLine(nil, true, false), "bag: show equipped comparison line")
eqTruthy(env.TyGearShouldShowEquippedTooltipScoreLine(nil, false, true), "multi-slot bag: show equipped via best-set")
eq(env.TyGearShouldShowEquippedTooltipScoreLine(nil, false, false), false, "plain score only when no comparison")
eq(env.TyGearGetTooltipScoreThisLabel(nil, true, false, 1), " (this)", "bag single-slot: (this)")
eq(env.TyGearGetTooltipScoreThisLabel(nil, true, true, 2), " (this and best pairing)", "bag ring: this and best pairing")
eq(env.TyGearGetTooltipScoreThisLabel(nil, true, true, 3), " (this and best set)", "bag multi: this and best set")
eq(env.TyGearGetTooltipScoreThisLabel(nil, false, false, 1), "", "no comparison: no this label")

print("tooltip equipped score: ok")
