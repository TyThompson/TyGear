#!/usr/bin/env python3
"""Replace the stock Addon Gazette adapter with TyGear's load-safe adapter.

Gazette `generate` rewrites GazetteProvider.lua on every release. Run this after
generate (and on the committed seed) so TOC load never fails when Gazette is
absent, disabled, or Register errors.
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

MARKER = "-- Addon Gazette API v1.1."
LICENSE_START = "--[[\nMIT License"

HARDENED_ADAPTER = '-- Addon Gazette API v1.1. The host addon also works without Gazette.\n-- Structured changes follow Keep a Changelog 1.1.0 (https://keepachangelog.com/en/1.1.0/).\n-- Use added, changed, deprecated, removed, fixed or security. Gazette also supports important.\n--\n-- TyGear hardens the stock adapter:\n-- 1) Always return true from this TOC chunk (a falsey return must not look like a load failure).\n-- 2) pcall Gazette presence checks and Register/queue so optional Gazette cannot abort TyGear.\nlocal addonName = ...\n\npcall(function()\n    local function gazettePresent()\n        local ok, exists = pcall(function()\n            return C_AddOns and C_AddOns.DoesAddOnExist and C_AddOns.DoesAddOnExist("AddonGazette")\n        end)\n        if not ok or not exists then\n            return false\n        end\n        local okState, state = pcall(function()\n            if not (C_AddOns and C_AddOns.GetAddOnEnableState) then\n                return 2\n            end\n            return C_AddOns.GetAddOnEnableState("AddonGazette")\n        end)\n        if not okState then\n            return true\n        end\n        local none = Enum and Enum.AddOnEnableState and Enum.AddOnEnableState.None\n        if none ~= nil then\n            return state ~= none\n        end\n        return state ~= 0\n    end\n\n    local api = rawget(_G, "AddonGazette")\n    if api == nil and not gazettePresent() then\n        return\n    end\n\n    local installed\n    -- A generator can prefill IDs of withdrawn releases outside the bundled history.\n    local yankedIds = {}\n    local count, last = 0, 0\n    for index, release in pairs(releases) do\n        count = count + 1\n        if type(index) ~= "number" or index < 1 or index % 1 ~= 0 then\n            last = math.huge\n        elseif index > last then\n            last = index\n        end\n        if type(release) ~= "table" or type(release.id) ~= "number" then\n            installed = nil\n            break\n        end\n        if release.yanked then yankedIds[#yankedIds + 1] = release.id end\n        if not installed or release.id > installed.id then installed = release end\n    end\n\n    -- Derive a plain text fallback only when the author did not supply one.\n    local function addFallback(release)\n        if release.lines ~= nil then return end\n        local items = release.changes or release.blocks\n        local lines = {}\n        if type(items) == "table" then\n            for i, item in ipairs(items) do\n                if type(item) == "table" then lines[i] = item.text end\n            end\n        elseif type(release.markdown) == "string" then\n            for raw in release.markdown:gmatch("[^\\r\\n]+") do\n                local line = raw:gsub("\\t", " "):gsub("^#+ +", ""):gsub("%*%*([^*]+)%*%*", "%1")\n                if line:find("%S") then lines[#lines+1] = line end\n            end\n        end\n        release.lines = lines\n    end\n\n    local provider = {\n        profile = profile,\n        yankedIds = yankedIds,\n        schemaVersion = 1.1,\n        currentReleaseId = installed and installed.id,\n        currentVersion = installed and installed.version,\n        getReleases = function(after)\n            -- Let Gazette report invalid array keys instead of truncating at a gap.\n            if count ~= last then return releases end\n            local result = {}\n            for _, release in ipairs(releases) do\n                if after == nil or release.id > after then\n                    addFallback(release)\n                    result[#result + 1] = release\n                end\n            end\n            return result\n        end,\n    }\n\n    if type(api) == "table" and api.apiVersion == 1 and (api.apiMinorVersion or 0) >= 1\n        and type(api.Register) == "function" then\n        pcall(api.Register, addonName, provider)\n    elseif api == nil then\n        local pending = rawget(_G, "AddonGazettePendingV1")\n        if pending == nil then\n            pending = {}\n            rawset(_G, "AddonGazettePendingV1", pending)\n        end\n        if type(pending) == "table" then\n            pending[#pending + 1] = {addonName, provider}\n        end\n    end\nend)\n\nreturn true\n\n\n\n'

UNICODE_FIXES = str.maketrans({"\u2013": "-", "\u00d7": "x"})


def harden(text: str) -> str:
    text = text.translate(UNICODE_FIXES)
    if MARKER not in text:
        raise ValueError(f"missing {MARKER!r} marker")
    if LICENSE_START not in text:
        raise ValueError("missing MIT license footer")
    head, _ = text.split(MARKER, 1)
    _, license_body = text.split(LICENSE_START, 1)
    return head + HARDENED_ADAPTER.rstrip("\n") + "\n\n" + LICENSE_START + license_body


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "provider",
        nargs="?",
        type=Path,
        default=Path("GazetteProvider.lua"),
        help="path to GazetteProvider.lua (default: ./GazetteProvider.lua)",
    )
    parser.add_argument("--check", action="store_true", help="exit 1 if hardening is needed")
    args = parser.parse_args()
    original = args.provider.read_text(encoding="utf-8")
    updated = harden(original)
    if args.check:
        if original != updated:
            print(f"ERROR · {args.provider} needs hardening", file=sys.stderr)
            return 1
        print(f"OK · {args.provider} already hardened")
        return 0
    if original != updated:
        args.provider.write_text(updated, encoding="utf-8")
        print(f"OK · hardened {args.provider}")
    else:
        print(f"OK · {args.provider} already hardened")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
