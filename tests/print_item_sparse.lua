-- TyGearPrintItem must not nil-concat on sparse equipped info ({ equipped = true }).
-- Run with: lua5.1 tests/print_item_sparse.lua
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

local printed = {}
local env = {
	type = type,
	pairs = pairs,
	math = math,
	string = string,
	TyGearPrint = function(msg, level)
		printed[#printed + 1] = { msg = msg, level = level }
	end,
	TyGearUsingPawn = function() return false end,
	TyGearCurrentWeighting = nil,
	TyGearDetermineItemScore = function() return 0 end,
	TyGearGetWeightSourceLabel = function() return "TyGear" end,
}
setmetatable(env, { __index = _G })

local chunk = assert(loadstring(extractBlock("function TyGearPrintItem%(")))
setfenv(chunk, env)
chunk()

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

local function clearPrinted()
	for i = #printed, 1, -1 do
		printed[i] = nil
	end
end

-- Crash repro from in-game locals: info={ equipped=true }
clearPrinted()
env.TyGearPrintItem({ equipped = true })
eq(#printed, 1, "sparse equipped info prints one line and returns")
eq(printed[1].msg, "TyGear:     (incomplete item info):", "sparse info uses incomplete label")
eq(printed[1].level, 2, "sparse info uses debug print level")

clearPrinted()
env.TyGearPrintItem(nil)
eq(#printed, 1, "nil info prints one line")
eq(printed[1].msg, "TyGear:     nothing:", "nil info prints nothing")

clearPrinted()
env.TyGearPrintItem({ empty = 1, name = "nothing" })
eq(#printed, 1, "empty slot prints one line")
eq(printed[1].msg, "TyGear:     nothing:", "empty slot prints nothing")

clearPrinted()
env.TyGearPrintItem({ name = "Test Necklace", Strength = 5 })
eq(printed[1].msg, "TyGear:     Test Necklace:", "named item still prints name")
eq(printed[2].msg, "TyGear:         (error: Stats aren't ready to be printed.)", "named item continues into stats path")

clearPrinted()
env.TyGearPrintItem({ link = "|cffffffff|Hitem:12345::::::::|h[Linked]|h|r", name = "Linked" })
eq(printed[1].msg, "TyGear:     |cffffffff|Hitem:12345::::::::|h[Linked]|h|r:", "link preferred over name")

print("ok")
