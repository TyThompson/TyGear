-- Equipped parse cache must not wipe live slot info when they alias the same table,
-- and must not mutate the shared EMPTY_SLOT_INFO sentinel.
-- Run with: lua5.1 tests/equipped_cache_alias.lua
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
	wipe = function(t)
		for k in pairs(t) do t[k] = nil end
		return t
	end,
}
setmetatable(env, { __index = _G })

local chunk = assert(loadstring(
	"function TyGearWipeTable(t) if type(t) ~= 'table' then return t end return wipe(t) end\n"..
	extractBlock("function TyGearCopyItemInfoInto%s*%(").."\n"..
	extractBlock("function TyGearCloneItemInfo%s*%(").."\n"..
	"return TyGearCopyItemInfoInto, TyGearCloneItemInfo\n",
	"equipped_cache_alias"
))
setfenv(chunk, env)
local copyInto, cloneInfo = chunk()

local failed = 0
local function check(name, cond)
	if cond then
		print("OK  "..name)
	else
		failed = failed + 1
		print("FAIL  "..name)
	end
end

-- Reproduce the pre-fix wipe: copy into the same table emptied the parse.
local shared = {
	link = "|Hitem:20831|h[Replica Crescent Necklace]|h",
	name = "Replica Crescent Necklace",
	id = 20831,
	Spirit = 3,
}
local wiped = copyInto(shared, shared)
check("copy into self is a no-op", wiped == shared)
check("alias copy keeps name", shared.name == "Replica Crescent Necklace")
check("alias copy keeps link", shared.link == "|Hitem:20831|h[Replica Crescent Necklace]|h")
check("alias copy keeps id", shared.id == 20831)

-- Mimic TyGearUpdateEquippedItem cache-hit ownership rules.
local EMPTY_SLOT_INFO = { name = "nothing", empty = 1 }
local function refreshFromCache(slotInfo, cached)
	local info = slotInfo.info
	if info == cached.info then
		-- keep
	elseif type(info) == "table" and info ~= EMPTY_SLOT_INFO then
		copyInto(info, cached.info)
	else
		info = cloneInfo(cached.info)
	end
	info.equipped = true
	slotInfo.info = info
	return info
end

local neck = {
	link = "|Hitem:20831|h[Replica Crescent Necklace]|h",
	name = "Replica Crescent Necklace",
	id = 20831,
}
local slot = { info = neck, score = 4.2, equipped = 1 }
local cached = { link = neck.link, info = neck }
local refreshed = refreshFromCache(slot, cached)
check("cache alias refresh keeps necklace name", refreshed.name == "Replica Crescent Necklace")
check("cache alias refresh sets equipped", refreshed.equipped == true)
check("cache alias refresh is not sparse", refreshed.link ~= nil and refreshed.id == 20831)
check("FormatItemWithScore would not say nothing",
	not ((not refreshed) or refreshed.empty) and refreshed.name ~= nil)

-- After SyncTwoHandTabardSlot, MH points at the shared empty sentinel while cache
-- still holds the 2H parse. Refresh must clone, not mutate EMPTY_SLOT_INFO.
local twoHand = {
	link = "|Hitem:19323|h[The Unstoppable Force]|h",
	name = "The Unstoppable Force",
	id = 19323,
	is2hWeapon = 1,
}
local mhSlot = { info = EMPTY_SLOT_INFO, score = 0 }
local mhCached = { link = twoHand.link, info = twoHand }
local mhInfo = refreshFromCache(mhSlot, mhCached)
check("empty sentinel refresh clones", mhInfo ~= EMPTY_SLOT_INFO)
check("empty sentinel still empty", EMPTY_SLOT_INFO.empty == 1 and EMPTY_SLOT_INFO.name == "nothing")
check("empty sentinel not given equipped flag", EMPTY_SLOT_INFO.equipped == nil)
check("cloned 2H keeps name", mhInfo.name == "The Unstoppable Force")
check("cloned 2H sets equipped", mhInfo.equipped == true)

-- Distinct owned tables still copy in place.
local owned = { leftover = true }
local src = { link = "|Hitem:1|h[x]|h", name = "x", id = 1 }
copyInto(owned, src)
check("distinct copy clears leftover", owned.leftover == nil)
check("distinct copy writes name", owned.name == "x")

if failed > 0 then
	os.exit(1)
end
print("equipped cache alias: ok")
