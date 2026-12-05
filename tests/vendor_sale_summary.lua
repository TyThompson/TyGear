-- Vendor sale chat: one line per item, then a total as the last line.
-- Run with: lua5.1 tests/vendor_sale_summary.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()
local cash = assert(source:match("function TyGearCashToString%(cash%)\n(.-)\nend\n"), "cash formatter missing")
local summary = assert(source:match("%-%- tygear%-vendor%-sale%-summary:begin\n(.-)\n%-%- tygear%-vendor%-sale%-summary:end"), "vendor sale summary block missing")

local env = { type = type, string = string, ipairs = ipairs, tonumber = tonumber, math = math, floor = math.floor }
setmetatable(env, { __index = _G })
local chunk = assert(loadstring("function TyGearCashToString(cash)\n"..cash.."\nend\n"..summary))
setfenv(chunk, env)
chunk()

local function eq(actual, expected, label)
	if actual ~= expected then
		error(label.."\n  expected: "..tostring(expected).."\n  actual:   "..tostring(actual))
	end
end

local robe = "|cff9d9d9d|Hitem:123|h[Well-stitched Robe]|h|r"
local sword = "|cffffffff|Hitem:456|h[Worn Shortsword]|h|r"

eq(
	env.TyGearFormatVendorSaleSummary({ { link = robe, value = 55 } }),
	"TyGear: Sold "..robe.." for "..env.TyGearCashToString(55)..".",
	"one sold item is one chat line"
)
eq(
	env.TyGearFormatVendorSaleSummary({
		{ link = robe, value = 55 },
		{ link = sword, value = 120 },
	}),
	"TyGear: Sold "..robe.." for "..env.TyGearCashToString(55)..".\n"
		.."TyGear: Sold "..sword.." for "..env.TyGearCashToString(120)..".",
	"each sale stays on its own line"
)
eq(env.TyGearFormatVendorSaleSummary(nil), nil, "nothing sold has no item lines")
eq(env.TyGearFormatVendorSaleSummary({}), nil, "an empty sale list has no item lines")

eq(
	env.TyGearFormatVendorSaleTotal(1, 55),
	"TyGear: Total sold: 1 item for "..env.TyGearCashToString(55)..".",
	"a single sale uses the singular"
)
eq(
	env.TyGearFormatVendorSaleTotal(2, 175),
	"TyGear: Total sold: 2 items for "..env.TyGearCashToString(175)..".",
	"the total adds every sale"
)
eq(
	env.TyGearFormatVendorSaleTotal(3, 10050),
	"TyGear: Total sold: 3 items for "..env.TyGearCashToString(10050)..".",
	"gold, silver, and copper stay in the total"
)
eq(env.TyGearFormatVendorSaleTotal(0, 55), nil, "a zero count is not a total")
eq(env.TyGearFormatVendorSaleTotal(nil, 55), nil, "a missing count is not a total")
eq(
	env.TyGearFormatVendorSaleTotal(1, 0),
	"TyGear: Total sold: 1 item for |cffeeeeee0|r|cffeda55fc|r.",
	"a zero payout still prints a copper total"
)

local stop = assert(source:match("function TyGearStopSellingGreys%(reason%)\n(.-)\nend\n"), "stop selling function missing")
local totalCall = stop:find("TyGearFormatVendorSaleTotal", 1, true)
local reasonPrint = stop:find("Stopped selling", 1, true)
assert(totalCall and reasonPrint and totalCall > reasonPrint, "the sale total is printed after the stop reason")

print("vendor sale summary: ok")
