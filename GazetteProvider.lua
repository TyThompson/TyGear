-- Addon Gazette generated provider v1.1 / SHA256 checked-in-justlevel-pattern
-- Checked-in provider (JustLevel pattern): short history, TOC-first load.
-- Forever TOC load treats a nil/false chunk return as "Error loading …/GazetteProvider.lua".
-- Stock adapter early-returns nil without Gazette and returns Register's false on failure.
-- TyGear keeps JustLevel's data shape but always returns true from this TOC chunk.
-- Forever may keep an on-disk folder case that differs from package-as (e.g. tygear vs TyGear).
-- Register must use C_AddOns' canonical folder name so /gazette check matches.
-- Addon Gazette's release validator runs this file without pcall/rawget/rawset.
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
                ["text"] = "Add an optional score breakdown to item tooltips.",
                ["type"] = "added",
            },
            {
                ["text"] = "Apply each Forever Leveling BiS weight to its matching stat.",
                ["type"] = "fixed",
            },
            {
                ["text"] = "Count permanent enchant stats in Forever Leveling BiS scoring.",
                ["type"] = "fixed",
            },
        },
        ["date"] = "2026-12-29",
        ["headline"] = "BiS scoring fixes and score breakdown",
        ["id"] = 56,
        ["version"] = "3-0-20-release",
    },
    {
        ["changes"] = {
            {
                ["text"] = "Keep permanently enchanted gear out of automatic vendor selling and junk marks.",
                ["type"] = "fixed",
            },
        },
        ["date"] = "2026-12-28",
        ["headline"] = "Keep enchanted gear out of auto-sell",
        ["id"] = 55,
        ["version"] = "3-0-19-release",
    },
    {
        ["changes"] = {
            {
                ["text"] = "Skip the equipped-gear comparison on bag item tooltips.",
                ["type"] = "fixed",
            },
            {
                ["text"] = "Compare offspec rolls with usable worn gear, then bags.",
                ["type"] = "fixed",
            },
            {
                ["text"] = "Update offspec option and chat text for the worn-gear comparison.",
                ["type"] = "fixed",
            },
        },
        ["date"] = "2026-12-26",
        ["headline"] = "Bag tooltips and offspec worn-gear rolls",
        ["id"] = 54,
        ["version"] = "3-0-18-release",
    },
    {
        ["changes"] = {
            {
                ["text"] = "Print each locked-slot upgrade suggestion at most once every 15 minutes.",
                ["type"] = "fixed",
            },
            {
                ["text"] = "Print the fishing-hold warning and Equipping reminder at most once every 15 minutes.",
                ["type"] = "fixed",
            },
            {
                ["text"] = "Skip upgrade scans unless loot or a purchase includes gear.",
                ["type"] = "fixed",
            },
        },
        ["date"] = "2026-12-25",
        ["headline"] = "Warning throttle and quieter loot scans",
        ["id"] = 53,
        ["version"] = "3-0-17-release",
    },
    {
        ["changes"] = {
            {
                ["text"] = "Start upgrade scans after out-of-combat loot.",
                ["type"] = "fixed",
            },
            {
                ["text"] = "Show (won't equip) only on the worse comparison tooltip, including two-handers.",
                ["type"] = "fixed",
            },
            {
                ["text"] = "Leave player soulbind dialogs alone when a bind cell is off.",
                ["type"] = "fixed",
            },
            {
                ["text"] = "Print each bind-cell upgrade suggestion at most once every 15 minutes.",
                ["type"] = "fixed",
            },
            {
                ["text"] = "Load GazetteProvider on Forever and register with the installed folder name.",
                ["type"] = "fixed",
            },
        },
        ["date"] = "2026-12-23",
        ["headline"] = "Loot, tooltip, and soulbind fixes",
        ["id"] = 52,
        ["version"] = "3-0-16-release",
    },
}

-- Addon Gazette API v1.1. The host addon also works without Gazette.
-- Structured changes follow Keep a Changelog 1.1.0 (https://keepachangelog.com/en/1.1.0/).
-- Use added, changed, deprecated, removed, fixed or security. Gazette also supports important.
--
-- Forever-safe adapter (JustLevel data + truthy TOC return):
-- 1) Always return true from this TOC chunk (nil/false is a Forever load failure).
-- 2) Use pcall when the client provides it; Gazette validate has no pcall.
local addonName = ...

local function safeCall(fn, ...)
    if type(fn) ~= "function" then
        return false
    end
    if type(pcall) == "function" then
        return pcall(fn, ...)
    end
    return true, fn(...)
end

local function globalGet(key)
    if type(rawget) == "function" then
        return rawget(_G, key)
    end
    return _G[key]
end

local function globalSet(key, value)
    if type(rawset) == "function" then
        rawset(_G, key, value)
    else
        _G[key] = value
    end
end

safeCall(function()
    if type(addonName) == "string" and addonName ~= "" and C_AddOns and C_AddOns.GetAddOnInfo then
        local canonical
        local okInfo, info = safeCall(C_AddOns.GetAddOnInfo, addonName)
        if okInfo and type(info) == "string" and info ~= "" then
            canonical = info
        elseif C_AddOns.GetNumAddOns then
            local okNum, total = safeCall(C_AddOns.GetNumAddOns)
            if okNum and type(total) == "number" then
                local needle = addonName:lower()
                for index = 1, total do
                    local okName, name = safeCall(C_AddOns.GetAddOnInfo, index)
                    if okName and type(name) == "string" and name:lower() == needle then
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

    local function gazettePresent()
        local ok, exists = safeCall(function()
            return C_AddOns and C_AddOns.DoesAddOnExist and C_AddOns.DoesAddOnExist("AddonGazette")
        end)
        if not ok or not exists then
            return false
        end
        local okState, state = safeCall(function()
            if not (C_AddOns and C_AddOns.GetAddOnEnableState) then
                return 2
            end
            return C_AddOns.GetAddOnEnableState("AddonGazette")
        end)
        if not okState then
            return true
        end
        local none = Enum and Enum.AddOnEnableState and Enum.AddOnEnableState.None
        if none ~= nil then
            return state ~= none
        end
        return state ~= 0
    end

    local api = globalGet("AddonGazette")
    if api == nil and not gazettePresent() then
        return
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
        safeCall(api.Register, addonName, provider)
    elseif api == nil then
        local pending = globalGet("AddonGazettePendingV1")
        if pending == nil then
            pending = {}
            globalSet("AddonGazettePendingV1", pending)
        end
        if type(pending) == "table" then
            pending[#pending + 1] = {addonName, provider}
        end
    end
end)

return true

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
