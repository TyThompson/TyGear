-- Chat coloring for "(found red text: "...")".
-- Run with: lua5.1 tests/found_red_text.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()
local body = assert(source:match("function TyGearColorFoundRedTextReason%(reason%)\n(.-)\nend\n"), "found-red-text function missing")

local env = {
	type = type,
	string = string,
	RED_FONT_COLOR_CODE = "|cffff2020",
	FONT_COLOR_CODE_CLOSE = "|r",
}
setmetatable(env, { __index = _G })
local chunk = assert(loadstring("function TyGearColorFoundRedTextReason(reason)\n"..body.."\nend\n"))
setfenv(chunk, env)
chunk()

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

local red, close = env.RED_FONT_COLOR_CODE, env.FONT_COLOR_CODE_CLOSE
eq(
	env.TyGearColorFoundRedTextReason('(found red text: "Mail")'),
	'(found '..red..'red'..close..' text: "'..red..'Mail'..close..'")',
	"word red and quoted armor type"
)
eq(
	env.TyGearColorFoundRedTextReason('(found red text: "Requires Level 80[...]")'),
	'(found '..red..'red'..close..' text: "'..red..'Requires Level 80[...]'..close..'")',
	"truncated quoted line stays inside the color"
)
eq(env.TyGearColorFoundRedTextReason("(weapon skill not learned yet)"), "(weapon skill not learned yet)", "other reasons stay plain")
eq(env.TyGearColorFoundRedTextReason(nil), nil, "missing reason stays missing")

print("found red text: ok")
