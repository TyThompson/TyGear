-- Persistence rules for per-character specialization settings.
-- Run with: lua5.1 tests/secondary_spec_persist.lua
local sourcePath = arg[0] and arg[0]:match("^(.*)tests/") or "./"
if sourcePath == "" then sourcePath = "./" end
local handle = assert(io.open(sourcePath.."TyGear.lua", "r"))
local source = handle:read("*a")
handle:close()
local body = assert(source:match("%-%- tygear%-persist:begin\n(.-)\n%-%- tygear%-persist:end"), "persist block missing")

local env = {
	string = string,
	type = type,
	pairs = pairs,
	ipairs = ipairs,
	IS_WOW_FOREVER = true,
	TyGearClassList = { PALADIN = "Paladin", DRUID = "Druid" },
	TyGearSpecsHiddenOnForever = { DRUID = { Feral = true, Guardian = true } },
}
function env.UnitClassBase()
	return env.playerClass
end
function env.TyGearGetWeightSpecNames(class)
	return env.weights[class] or {}
end
function env.TyGearGetDefaultOverrideSpec()
	return "Paladin: Retribution"
end
env.playerClass = "PALADIN"
env.weights = {
	PALADIN = { Holy = true, Protection = true, Retribution = true, ["Holy-prot"] = true },
	DRUID = { Balance = true, Feral = true, ["Feral Combat"] = true, Restoration = true },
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

eq(env.TyGearCanonicalPlayerSpecSetting("Paladin: Holy"), "Paladin: Holy", "plain class spec")
eq(env.TyGearCanonicalPlayerSpecSetting("|cffffffffPaladin|r: |cffF58CBAHoly|r"), "Paladin: Holy", "colored class spec")
eq(env.TyGearCanonicalPlayerSpecSetting("Holy"), "Paladin: Holy", "bare spec name")
eq(env.TyGearCanonicalPlayerSpecSetting("Priest: Holy"), "Paladin: Holy", "wrong class label keeps the spec")
eq(env.TyGearCanonicalPlayerSpecSetting("Paladin: holy"), "Paladin: Holy", "spec case")
eq(env.TyGearCanonicalPlayerSpecSetting("Paladin: Holy-prot"), "Paladin: Holy-prot", "hyphenated spec")
eq(env.TyGearCanonicalPlayerSpecSetting("Paladin: NotASpec"), nil, "unknown spec")

eq(env.TyGearEnsurePlayerClassSpecSetting("Paladin: Protection", "Paladin: Holy"), "Paladin: Protection", "saved spec beats the default")
eq(env.TyGearEnsurePlayerClassSpecSetting("|cffF58CBARetribution|r", "Paladin: Holy"), "Paladin: Retribution", "colored spec name beats the default")
eq(env.TyGearEnsurePlayerClassSpecSetting("Paladin: NotASpec", "Paladin: Holy"), "Paladin: Holy", "unknown spec uses the fallback")

env.playerClass = nil
eq(env.TyGearEnsurePlayerClassSpecSetting("Paladin: Protection", "Paladin: Holy"), "Paladin: Protection", "player not ready keeps the saved spec")
eq(env.TyGearEnsurePlayerClassSpecSetting(nil, "Paladin: Holy"), "Paladin: Holy", "player not ready with nothing saved uses the fallback")
env.playerClass = "PALADIN"

env.playerClass = "DRUID"
eq(env.TyGearCanonicalPlayerSpecSetting("Druid: Feral"), nil, "hidden forever spec is not canonical")
eq(env.TyGearEnsurePlayerClassSpecSetting("Druid: Feral Combat", "Druid: Balance"), "Druid: Feral Combat", "feral combat stays saved")
eq(env.TyGearEnsurePlayerClassSpecSetting("Druid: Feral", "Druid: Balance"), "Druid: Balance", "hidden spec falls back")
env.playerClass = "PALADIN"

local charDB = { Override = true }
local accountDB = {
	Override = false,
	OverrideSpec = "Paladin: Holy",
	SecondarySpec = true,
	SecondarySpecName = "Paladin: Protection",
	Enabled = true,
}
env.TyGearAdoptCharacterSpecSettings(charDB, accountDB)
eq(charDB.Override, true, "existing character override wins")
eq(charDB.SecondarySpec, true, "secondary enable flag moves onto the character")
eq(charDB.SecondarySpecName, "Paladin: Protection", "secondary spec moves onto the character")
eq(accountDB.SecondarySpec, nil, "shared secondary flag is dropped")
eq(accountDB.SecondarySpecName, nil, "shared secondary spec is dropped")
eq(accountDB.Enabled, true, "unrelated shared settings stay")

eq(env.TyGearSpecChoiceIsSelected("Paladin: Holy", "Paladin: Holy", "Holy"), true, "exact choice is selected")
eq(env.TyGearSpecChoiceIsSelected("|cffffffffPaladin|r: Holy", "Paladin: Holy", "Holy"), true, "colored saved choice is selected")
eq(env.TyGearSpecChoiceIsSelected("Paladin: Protection", "Paladin: Holy", "Holy"), false, "other spec is not selected")

local menuClick = { context = "mouse", buttonName = "LeftButton" }
eq(env.TyGearMenuSpecSelection("Paladin: Protection", "Paladin: Holy"), "Paladin: Protection", "radio data is the new spec")
eq(env.TyGearMenuSpecSelection(menuClick, "Paladin: Holy"), "Paladin: Holy", "click context does not replace the spec")
eq(env.TyGearMenuSpecSelection(nil, "Paladin: Holy"), "Paladin: Holy", "missing radio data keeps the closure spec")

print("secondary spec persistence: ok")
