-- Parsed item-info cache: incomplete reads stay out; clones do not share validGearSlots.
-- Run with: lua5.1 tests/item_info_cache.lua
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

local TyGearItemInfoByLink = {}
local env = {
	type = type,
	pairs = pairs,
	pcall = pcall,
	C_Item = nil,
	TyGearItemInfoByLink = TyGearItemInfoByLink,
	TyGearIsItemIgnored = function() return false end,
	TyGearAllValidGearSlotsProtected = function() return false end,
	TyGearAssignReagentBagSlots = function() end,
	L = { ignored = "ignored", ["every slot this item can use is ignored"] = "every slot this item can use is ignored" },
}
setmetatable(env, { __index = _G })

env.wipe = function(t)
	for k in pairs(t) do t[k] = nil end
	return t
end
local chunk = assert(loadstring(
	-- TyGearWipeTable is local in TyGear.lua; provide a stand-in for CopyItemInfoInto.
	"function TyGearWipeTable(t) if type(t) ~= 'table' then return t end return wipe(t) end\n"..
	extractBlock("function TyGearCopyItemInfoInto%s*%(").."\n"..
	extractBlock("function TyGearItemInfoIsIncomplete%s*%(").."\n"..
	extractBlock("function TyGearCloneItemInfo%s*%(").."\n"..
	extractBlock("function TyGearCacheStoreItemInfo%s*%(").."\n"..
	extractBlock("function TyGearCacheGetItemInfo%s*%(").."\n"..
	extractBlock("function TyGearApplyIgnoreAndProtectedFlags%s*%(").."\n"..
	"return TyGearItemInfoIsIncomplete, TyGearCloneItemInfo, TyGearCacheStoreItemInfo, TyGearCacheGetItemInfo, TyGearApplyIgnoreAndProtectedFlags\n",
	"item_info_cache"
))
setfenv(chunk, env)
local isIncomplete, cloneInfo, storeInfo, getInfo, applyFlags = chunk()

local failed = 0
local function check(name, cond)
	if cond then
		print("OK  "..name)
	else
		failed = failed + 1
		print("FAIL  "..name)
	end
end

check("incomplete: missing tooltip", isIncomplete({ reason = "(this item's tooltip is not yet available)", link = "x" }))
check("incomplete: restricted", isIncomplete({ reason = "(item data is restricted right now)", link = "x" }))
check("complete gear is not incomplete", not isIncomplete({ link = "|Hitem:1|h|h", Strength = 5 }))
check("empty is incomplete", isIncomplete({ empty = 1 }))

local original = {
	link = "|Hitem:19019:0:0:0:0:0:0:0|h[Thunderfury]|h",
	Strength = 12,
	validGearSlots = { 16, 17 },
	usable = 1,
	ignored = 1,
}
storeInfo(original)
local cached = getInfo(original.link)
check("store/get round-trip", cached ~= nil and cached.Strength == 12)
check("clone does not share validGearSlots", cached.validGearSlots ~= original.validGearSlots)
cached.validGearSlots[1] = 99
check("mutating clone leaves source alone", original.validGearSlots[1] == 16)
check("stored copy dropped ignored flag", TyGearItemInfoByLink[original.link].ignored == nil)

storeInfo({ link = "|Hitem:2|h|h", reason = "(this item's tooltip is not yet available)", Strength = 1 })
check("incomplete reads are not stored", getInfo("|Hitem:2|h|h") == nil)

local flagged = applyFlags({ link = "|Hitem:3|h|h", isGear = 1, usable = 1 })
check("apply flags keeps usable when not ignored", flagged.usable == 1 and not flagged.ignored)

env.TyGearIsItemIgnored = function() return true end
flagged = applyFlags({ link = "|Hitem:3|h|h", isGear = 1, usable = 1 })
check("apply flags marks ignored", flagged.ignored == 1 and flagged.usable == nil)

-- silence unused locals from extract
cloneInfo = cloneInfo

if failed > 0 then
	os.exit(1)
end
print("All item info cache checks passed.")
