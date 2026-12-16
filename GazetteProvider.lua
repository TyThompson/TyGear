-- Addon Gazette generated provider v1.1 / SHA256 checked-in-justlevel-pattern
-- Checked-in provider (JustLevel pattern): stock adapter, short history, TOC-first load.
-- Forever may keep an on-disk folder case that differs from package-as (e.g. tygear vs TyGear).
-- Register must use C_AddOns' canonical folder name so /gazette check matches.
local profile = {
    ["title"] = "TyGear",
    ["category"] = "utility",
    ["description"] = "Automatically chooses loot and equips gear for WoW Forever.",
    ["author"] = "Ty",
    ["locale"] = "enUS",
}
local releases = {
    {
        ["changes"] = {
            {
                ["text"] = "Register Addon Gazette with Forever's exact installed folder name (case-accurate).",
                ["type"] = "fixed",
            },
        },
        ["date"] = "2026-12-16",
        ["headline"] = "Gazette register folder name",
        ["id"] = 52,
        ["version"] = "3-0-15-release",
    },
    {
        ["changes"] = {
            {
                ["text"] = "Now wired for patch notes via Addon Gazette (optional; TyGear still loads without it).",
                ["type"] = "added",
            },
        },
        ["date"] = "2026-12-16",
        ["headline"] = "Wired for Addon Gazette patch notes",
        ["id"] = 51,
        ["version"] = "3-0-14-release",
    },
    {
        ["changes"] = {
            {
                ["text"] = "Fix GazetteProvider Forever TOC load when Gazette is optional (#192).",
                ["type"] = "fixed",
            },
        },
        ["date"] = "2026-12-16",
        ["headline"] = "Gazette provider load fix",
        ["id"] = 50,
        ["version"] = "3-0-13-release",
    },
    {
        ["changes"] = {
            {
                ["text"] = "Add Addon Gazette API v1.1 patch notes provider (#191).",
                ["type"] = "added",
            },
        },
        ["date"] = "2026-12-16",
        ["headline"] = "Patch notes in Addon Gazette",
        ["id"] = 49,
        ["version"] = "3-0-11-release",
    },
}

-- Addon Gazette API v1.1. The host addon also works without Gazette.
-- Structured changes follow Keep a Changelog 1.1.0 (https://keepachangelog.com/en/1.1.0/).
-- Use added, changed, deprecated, removed, fixed or security. Gazette also supports important.
local addonName = ...
-- Resolve the installed AddOns folder name Forever actually uses (case-sensitive).
if type(addonName) == "string" and addonName ~= "" and C_AddOns and C_AddOns.GetAddOnInfo then
    local canonical = C_AddOns.GetAddOnInfo(addonName)
    if type(canonical) ~= "string" or canonical == "" then
        if C_AddOns.GetNumAddOns then
            local needle = addonName:lower()
            for index = 1, C_AddOns.GetNumAddOns() do
                local name = C_AddOns.GetAddOnInfo(index)
                if type(name) == "string" and name:lower() == needle then
                    canonical = name
                    break
                end
            end
        end
    end
    if type(canonical) == "string" and canonical ~= "" then
        addonName = canonical
    end
end
local api = _G.AddonGazette
if api == nil and C_AddOns and C_AddOns.DoesAddOnExist then
    if not C_AddOns.DoesAddOnExist("AddonGazette") then return end
    if C_AddOns.GetAddOnEnableState and C_AddOns.GetAddOnEnableState("AddonGazette") == 0 then return end
end

local installed
-- A generator can prefill IDs of withdrawn releases outside the bundled history.
local yankedIds = {}
local count, last = 0, 0
for index, release in pairs(releases) do
    count = count + 1
    if type(index) ~= "number" or index < 1 or index % 1 ~= 0 then
        last = math.huge
    elseif index > last then
        last = index
    end
    if type(release) ~= "table" or type(release.id) ~= "number" then
        installed = nil
        break
    end
    if release.yanked then yankedIds[#yankedIds + 1] = release.id end
    if not installed or release.id > installed.id then installed = release end
end

-- Derive a plain text fallback only when the author did not supply one.
local function addFallback(release)
    if release.lines ~= nil then return end
    local items = release.changes or release.blocks
    local lines = {}
    if type(items) == "table" then
        for i, item in ipairs(items) do
            if type(item) == "table" then lines[i] = item.text end
        end
    elseif type(release.markdown) == "string" then
        for raw in release.markdown:gmatch("[^\r\n]+") do
            local line = raw:gsub("\t", " "):gsub("^#+ +", ""):gsub("%*%*([^*]+)%*%*", "%1")
            if line:find("%S") then lines[#lines+1] = line end
        end
    end
    release.lines = lines
end

local provider = {
    profile = profile,
    yankedIds = yankedIds,
    schemaVersion = 1.1,
    currentReleaseId = installed and installed.id,
    currentVersion = installed and installed.version,
    getReleases = function(after)
        -- Let Gazette report invalid array keys instead of truncating at a gap.
        if count ~= last then return releases end
        local result = {}
        for _, release in ipairs(releases) do
            if after == nil or release.id > after then
                addFallback(release)
                result[#result + 1] = release
            end
        end
        return result
    end,
}

if type(api) == "table" and api.apiVersion == 1 and (api.apiMinorVersion or 0) >= 1
    and type(api.Register) == "function" then
    return api.Register(addonName, provider)
elseif api == nil then
    local queue = _G.AddonGazettePendingV1
    if queue == nil then
        queue = {}
        _G.AddonGazettePendingV1 = queue
    end
    if type(queue) == "table" then queue[#queue + 1] = {addonName, provider} end
end

--[[
MIT License

Copyright (c) 2026 SimonJackNine

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
]]
