-- Addon Gazette generated provider v1.1 / SHA256 2c0f702cb82968f5d011a9698f545b79179f921e499ffe26ae78419c6112dfd6
local profile = {
    ["locale"] = "enUS",
}
local releases = {
    {
        ["date"] = "2026-11-12",
        ["id"] = 1,
        ["lines"] = {
            "Wire CurseForge project ID 1799929 into the packager TOC. (#19)",
            "Set up BigWigs Packager for TyGear releases. (#18)",
            "Prevent options dropdowns from changing selection on mouse wheel. (#17)",
            "Skip Forever weapons the player's class can never learn. (#16)",
            "Mark items TyGear would vendor-sell as junk in bags. (#15)",
            "Improve TyGear hot-path performance around scans and tooltips. (#14)",
            "Add keybindings to toggle hovered items on keep and ignore lists (#13)",
            "Equip reagent bags in the reagent bag slot when they hold more slots. (#10)",
            "Play a confirmation chime when an upgrade finishes equipping. (#12)",
            "Move unmeasurable Forever gear to a read-only Ignored gear tab. (#11)",
            "Never auto-roll on mounts (#9)",
            "Group vendor selling options and use one keep list. (#8)",
            "Tighten Ignore gear-slot picks and give greys a Keep section. (#7)",
            "Remove Quests & Party auto-accept/complete options (#6)",
            "add an ignore tab so chosen equipment slots and items are left out of rolling, scoring, and equipping, and pre-ignore new wow forever gear that has no scored stats (#5)",
            "color override specs by identity and hide classes WoW Forever does not have (#4)",
            "add options to sell unsuitable whites and all white gear (#3)",
            "Show all options on one scrolling page and save spec overrides per character. (#2)",
            "Rename the addon from AutoGear to TyGear. (#1)",
        },
        ["version"] = "1-0-0-release",
    },
    {
        ["date"] = "2026-11-12",
        ["id"] = 2,
        ["lines"] = {
            "One sale line per item; rebuild upgrades for junk marks. (#45)",
            "List each sold vendor item on its own line. (#44)",
            "Link sold items in the vendor sale summary. (#43)",
            "Fix Forever bag reads so white gear can be marked as junk. (#42)",
            "Fix junk marks for bag white gear after equipping better pieces. (#41)",
            "Drop enchanting rods from keep list; clarify white gear selling. (#40)",
            "Drop non-gear whites from the default keep list. (#39)",
            "Move the keep list onto the ignore list (#38)",
            "Show OOB ignored items without checkboxes again. (#37)",
            "Improve list tabs: names, no OOB checkboxes, name entry. (#36)",
            "Distinguish duplicate Finger and Trinket slot labels. (#35)",
            "Remove options panel section jump shortcuts. (#34)",
            "Remove duplicate Ignored gear add-by-ID box. (#33)",
            "Hide Forever override specs that are not talent trees. (#32)",
            "Drop unused fishing poles from the default keep list. (#31)",
            "Add need list and move Ignore / Keep unbound onto their tabs (#30)",
            "Equip Forever Warlock soul bags in the reagent bag slot. (#29)",
            "Stop evaluating shirts for upgrades and locks. (#28)",
            "Exclude tabard and bags from locked gear slots. (#27)",
            "Put Scan Bags above Evaluation and add Ignored gear items. (#26)",
            "Drop the master lock-slots toggle; checked slots are locked. (#25)",
            "Add Forever Keep list tab and drop non-Forever crafting tools. (#23)",
            "Show locked gear slots as a compact checkbox grid. (#24)",
            "Fix duplicate TYGEAR binding header warning. (#22)",
            "Stop Override Pawn scale from cycling on mouse wheel. (#21)",
            "Rewrite README for WoW Forever players (#20)",
        },
        ["version"] = "1-0-1-release",
    },
    {
        ["date"] = "2026-11-13",
        ["id"] = 3,
        ["lines"] = {
            "Recognize every WoW Forever reagent bag. (#51)",
            "Equip reagent bags with PutItemInBag(35). (#50)",
            "Move a reagent bag into the reagent bag slot on /tg scan. (#49)",
            "Equip reagent bags into the reagent bag slot (#48)",
            "Equip reagent bags in the reagent bag slot. (#47)",
            "Limit TOC Interface to WoW Forever 16001. (#46)",
        },
        ["version"] = "1-0-2-release",
    },
    {
        ["date"] = "2026-11-13",
        ["id"] = 4,
        ["lines"] = {
            "Hide Pawn scale options unless Pawn is the selected system. (#55)",
            "Give MythicSim profiles a tiny Armor weight for low-level upgrades. (#54)",
            "Add MythicSim stat weights with selectable Pawn fallback. (#53)",
        },
        ["version"] = "1-0-3-release",
    },
    {
        ["date"] = "2026-11-13",
        ["id"] = 5,
        ["lines"] = {
            "Print bag scores as \"6 slots\" instead of bare numbers. (#57)",
            "Fix profession bag slot counts and print bag scores as integers. (#56)",
            "Detect reagent bags via item class APIs, not names or IDs. (#52)",
        },
        ["version"] = "1-0-4-release",
    },
    {
        ["date"] = "2026-11-13",
        ["id"] = 6,
        ["lines"] = {
            "Collapse empty weapon pairing text to a single \"nothing\". (#62)",
            "Say \"better than nothing\" without a \"(0 slots)\" score. (#61)",
            "Allow shields into an empty off-hand on Forever None profiles. (#60)",
            "Only use weapon pairing scores against two-handers. (#59)",
            "Fix offhand shield scoring when armor/block are missing from tooltips. (#58)",
        },
        ["version"] = "1-0-5-release",
    },
    {
        ["date"] = "2026-11-13",
        ["id"] = 7,
        ["lines"] = {
            "Floor unused primary weights so jewelry scores above 0. (#66)",
            "Fix rings scoring as 0 from partial secret tooltips. (#65)",
            "Score weapons from tooltip damage/speed with offline swing EP. (#64)",
            "Weight weapon DPS for melee MythicSim profiles. (#63)",
        },
        ["version"] = "1-0-6-release",
    },
    {
        ["date"] = "2026-11-14",
        ["id"] = 8,
        ["lines"] = {
            "Fix import box Enter misalignment and drop bogus spec count. (#72)",
            "Detect the Feral talent tree from trait points. (#71)",
            "Show the active talent spec and move equip gear under Loot. (#70)",
            "Show MythicSim values in personal weights and add a reset. (#69)",
            "Start personal weights from MythicSim and shorten import/export. (#68)",
            "Add Personal Stat Weights as a third scoring system. (#67)",
        },
        ["version"] = "1-0-7-release",
    },
    {
        ["date"] = "2026-11-14",
        ["id"] = 9,
        ["lines"] = {
            "Treat Pawn as optional in the stat weight UI. (#73)",
        },
        ["version"] = "1-0-8-release",
    },
    {
        ["date"] = "2026-11-15",
        ["id"] = 10,
        ["lines"] = {
            "Add Forever Leveling BiS as an optional stat weight engine. (#74)",
        },
        ["version"] = "1-0-9-release",
    },
    {
        ["date"] = "2026-11-15",
        ["id"] = 11,
        ["lines"] = {
            "Fix NEED rolls on gear that scores worse than what you are wearing. (#77)",
            "Keep profession tools out of the editable keep-list box. (#76)",
            "Always keep profession weapon tools from being sold. (#75)",
        },
        ["version"] = "1-0-10-release",
    },
    {
        ["date"] = "2026-11-15",
        ["id"] = 12,
        ["lines"] = {
            "Fix tooltip crash on ammo and stop scoring non-gear slots. (#78)",
        },
        ["version"] = "1-0-11-release",
    },
    {
        ["date"] = "2026-11-15",
        ["id"] = 13,
        ["lines"] = {
            "Stop shield specs from ranking a slow weapon above higher DPS. (#82)",
            "Mark sellable white gear as junk even when GetItemInfo is empty. (#81)",
            "Mark bag upgrades in Baganator like vendor junk. (#80)",
            "Never score gear below zero; fix ranged speed handling (#79)",
        },
        ["version"] = "1-0-12-release",
    },
    {
        ["date"] = "2026-11-16",
        ["id"] = 14,
        ["lines"] = {
            "Let keep-list gear fill empty slots. (#84)",
            "Keep Novice's Practice Wand from being sold. (#83)",
        },
        ["version"] = "1-0-13-release",
    },
    {
        ["date"] = "2026-11-17",
        ["id"] = 15,
        ["lines"] = {
            "Add chat verbosity and an upgrade-chime toggle to the options menu. (#85)",
        },
        ["version"] = "1-0-14-release",
    },
    {
        ["date"] = "2026-11-17",
        ["id"] = 16,
        ["lines"] = {
            "Play MapPing by file id from Blizzard's play icon. (#88)",
            "Play MagicClick.ogg from a triangle button (#87)",
            "Add a Play button next to the upgrade chime setting. (#86)",
        },
        ["version"] = "1-0-15-release",
    },
    {
        ["date"] = "2026-11-18",
        ["id"] = 17,
        ["lines"] = {
            "Put upgrade-sound preview left of the info button. (#98)",
            "Style Ignored, Need, and Personal tabs like the main settings blocks. (#97)",
            "Move setting descriptions onto compact info hover buttons. (#96)",
            "Fix settings block row hover and truncated descriptions. (#95)",
            "Waypoint-style section blocks for settings (no sidebar) (#94)",
            "Revert Waypoint-style settings menu (PRs #90-#92) (#93)",
            "Build list settings tabs on first show with real sizes. (#92)",
            "Fix empty settings tabs, footer gap, and bottom clipping. (#91)",
            "Restyle the settings menu after Waypoint UI. (#90)",
            "Keep a soulbound bag equipped when an equal bag can be unequipped. (#89)",
        },
        ["version"] = "1-0-16-release",
    },
    {
        ["date"] = "2026-11-18",
        ["id"] = 18,
        ["lines"] = {
            "Align options scrollbars into the content gutter. (#99)",
        },
        ["version"] = "1-0-17-release",
    },
    {
        ["date"] = "2026-11-19",
        ["id"] = 19,
        ["lines"] = {
            "Allow 2h specs to put a shield in an empty off-hand. (#102)",
            "Compare a lone 1H swap against the equipped 2H, not nothing. (#101)",
            "Allow 2h specs to equip a better one-hander over a junk two-hander. (#100)",
        },
        ["version"] = "1-0-18-release",
    },
    {
        ["date"] = "2026-11-19",
        ["id"] = 20,
        ["lines"] = {
            "Pick multi-slot gear by score improvement, not lowest absolute score. (#103)",
        },
        ["version"] = "1-0-19-release",
    },
    {
        ["date"] = "2026-11-20",
        ["id"] = 21,
        ["lines"] = {
            "Show only the player's class specs in specialization dropdowns. (#106)",
            "Shorten secondary-spec option label to (offspec). (#105)",
            "Add optional secondary-spec offspec rolling. (#104)",
        },
        ["version"] = "2-0-0-release",
    },
    {
        ["date"] = "2026-11-20",
        ["id"] = 22,
        ["lines"] = {
            "Fix offspec loot-roll chat pattern building on Forever. (#107)",
        },
        ["version"] = "2-0-1-release",
    },
    {
        ["date"] = "2026-11-21",
        ["id"] = 23,
        ["lines"] = {
            "Add option to hide key binding hint lines in tooltips. (#108)",
        },
        ["version"] = "2-0-2-release",
    },
    {
        ["date"] = "2026-11-21",
        ["id"] = 24,
        ["lines"] = {
            "Stop adding Item ID lines to item tooltips. (#109)",
        },
        ["version"] = "2-0-3-release",
    },
    {
        ["date"] = "2026-11-21",
        ["id"] = 25,
        ["lines"] = {
            "Treat caster off-hand frills as valid for Shadow Priest and other 1H+OH setups. (#110)",
        },
        ["version"] = "2-0-4-release",
    },
    {
        ["date"] = "2026-11-21",
        ["id"] = 26,
        ["lines"] = {
            "Stop FLB wand rangedDps from marking caster frills invalid. (#111)",
        },
        ["version"] = "2-0-5-release",
    },
    {
        ["date"] = "2026-11-21",
        ["id"] = 27,
        ["lines"] = {
            "Split Keep onto its own tab and add a Greed List. (#113)",
            "Reorder Ignored List so ignored items follow the add box. (#112)",
        },
        ["version"] = "2-0-6-release",
    },
    {
        ["date"] = "2026-11-21",
        ["id"] = 28,
        ["lines"] = {
            "Leave crafting patterns for manual rolls, the same as mounts.",
        },
        ["version"] = "2-0-7-release",
    },
    {
        ["date"] = "2026-11-22",
        ["id"] = 29,
        ["lines"] = {
            "Keep worn fishing gear from being replaced by higher-scoring gear. (#114)",
        },
        ["version"] = "2-0-8-release",
    },
    {
        ["date"] = "2026-11-22",
        ["id"] = 30,
        ["lines"] = {
            "Equip both weapon hands in one pass without staggered refresh. (#116)",
            "Swap worn weapons into the correct hands during scan. (#115)",
        },
        ["version"] = "2-0-9-release",
    },
    {
        ["date"] = "2026-11-29",
        ["id"] = 31,
        ["lines"] = {
            "Apply secondary spec changes from the options menu. (#123)",
            "Keep the chosen secondary specialization across sessions. (#122)",
            "Apply starting weights immediately and color the active spec. (#121)",
            "Let personal stat weights start from a chosen source. (#120)",
            "Roll on weapons the class can still learn before the skill is trained. (#119)",
            "Leave profession-skill gear for manual loot rolls. (#118)",
            "Split automatic rolling for greens and BoP blues. (#117)",
        },
        ["version"] = "2-0-10-release",
    },
    {
        ["date"] = "2026-11-29",
        ["id"] = 32,
        ["lines"] = {
            "Clean up loot and vendor option labels and menus. (#130)",
            "Add the three-way roll menu for green gear. (#128)",
            "Leave BoE Need if upgrade rolls open when the item is not an upgrade. (#127)",
            "Replace BoE roll checkboxes with a three-way menu. (#126)",
            "Fix BoE roll menus so Always Need can be selected. (#125)",
            "Split epic rolls and soul-binding by bind type, and add a BoE Need menu. (#124)",
        },
        ["version"] = "2-0-11-release",
    },
    {
        ["date"] = "2026-11-29",
        ["id"] = 33,
        ["lines"] = {
            "Greed green Need if upgrade rolls that are not upgrades. (#131)",
        },
        ["version"] = "2-0-12-release",
    },
    {
        ["date"] = "2026-11-30",
        ["id"] = 34,
        ["lines"] = {
            "Use quality names for rarity labels and shorten tooltip options. (#133)",
            "Show soul-binding as a rarity x BoP/BoE checkbox grid. (#132)",
        },
        ["version"] = "2-0-13-release",
    },
    {
        ["date"] = "2026-11-30",
        ["id"] = 35,
        ["lines"] = {
            "Greed unlearnable weapons, but leave BoE rare and epic rolls. (#137)",
            "Drive auto-equip from the soul-binding grid cells. (#136)",
            "Move Automatically equip gear into the Soul-binding grid. (#135)",
            "Greed BoE uncommon gear when it is not an upgrade. (#134)",
        },
        ["version"] = "2-0-14-release",
    },
    {
        ["date"] = "2026-11-30",
        ["id"] = 36,
        ["lines"] = {
            "Equip already-soulbound untradeable rares and epics. (#138)",
        },
        ["version"] = "2-0-15-release",
    },
    {
        ["date"] = "2026-12-01",
        ["id"] = 37,
        ["lines"] = {
            "Match the settings version line to TooltipReclaimer. (#143)",
            "Ignore ranged weapon damage for rogues and warriors. (#142)",
            "Show the last-updated date on source checkouts. (#141)",
            "Prefer a rogue's +1 weapon damage over +12 ranged attack power. (#140)",
            "Show the addon version on the settings screen (#139)",
        },
        ["version"] = "2-0-16-release",
    },
    {
        ["date"] = "2026-12-02",
        ["id"] = 38,
        ["lines"] = {
            "Stamp the source checkout date for 3.0.0.",
            "Batch gear upgrades into one equip pass. (#146)",
            "Fix main-chunk local limit by making the item-info cache global. (#145)",
            "Cache parsed gear info and skip duplicate bag tooltip scans. (#144)",
        },
        ["version"] = "3-0-0-release",
    },
    {
        ["date"] = "2026-12-02",
        ["id"] = 39,
        ["lines"] = {
            "Compare held off-hands to the worn rogue off-hand. (#148)",
            "Stamp the source checkout date for 3.0.0. (#147)",
            "Batch gear upgrades into one equip pass. (#146)",
            "Fix main-chunk local limit by making the item-info cache global. (#145)",
            "Cache parsed gear info and skip duplicate bag tooltip scans. (#144)",
        },
        ["version"] = "3-0-1-release",
    },
    {
        ["date"] = "2026-12-05",
        ["id"] = 40,
        ["lines"] = {
            "Ask before equipping crafted bind-on-equip upgrades. (#151)",
            "Print a vendor sale total as the last message. (#150)",
            "Color the word red and the quoted tooltip text in chat. (#149)",
        },
        ["version"] = "3-0-2-release",
    },
    {
        ["date"] = "2026-12-07",
        ["id"] = 41,
        ["lines"] = {
            "Show TyGear as its own keybinding category. (#153)",
            "Guard equipped GUID lookup before the gear scan. (#152)",
        },
        ["version"] = "3-0-3-release",
    },
    {
        ["date"] = "2026-12-08",
        ["id"] = 42,
        ["lines"] = {
            "Add gamepad controls for lists, options, and vendor selling. (#155)",
            "Avoid gamepad taint on crafted equip confirm. (#154)",
        },
        ["version"] = "3-0-4-release",
    },
    {
        ["date"] = "2026-12-09",
        ["id"] = 43,
        ["lines"] = {
            "Remove the gamepad Y list menu. (#170)",
            "Open TyGear's own list on Y. (#169)",
            "Keep the Y menu on the gamepad cursor. (#168)",
            "Stop options scrolling from tainting smart navigation. (#167)",
            "Keep gamepad setup off the settings-load event. (#166)",
            "Keep the Y menu off the gamepad binding set. (#165)",
            "Make the fakedrop toast draggable. (#164)",
            "Stop Blizzard templates from instantly hiding fakedrop. (#163)",
            "Keep fakedrop toast open for inspection. (#162)",
            "Open the gamepad need, greed, and ignore menu from Y. (#161)",
            "Build fakedrop from Forever's MKBGroupLootFrameTemplate. (#160)",
            "Keep fakedrop off the gamepad focus manager. (#159)",
            "Make fakedrop use Forever's real GroupLootFrame UI. (#158)",
            "Add /tg fakedrop to simulate group loot rolls for testing. (#157)",
            "Restore gamepad controls on the crafted equip prompt. (#156)",
        },
        ["version"] = "3-0-5-release",
    },
    {
        ["date"] = "2026-12-09",
        ["id"] = 44,
        ["lines"] = {
            "Fix equipped cache wiping live slot info to nothing. (#174)",
            "Fix TyGearPrintItem nil-concat on sparse equipped info. (#173)",
            "Hide redundant equipped score on self tooltips. (#172)",
            "Reduce Lua 5.1 GC and widget thrash on bag/equip hot paths. (#171)",
        },
        ["version"] = "3-0-6-release",
    },
    {
        ["date"] = "2026-12-11",
        ["id"] = 45,
        ["lines"] = {
            "Skip bind-blocked BoP blues without failing equip batches. (#175)",
        },
        ["version"] = "3-0-7-release",
    },
    {
        ["date"] = "2026-12-14",
        ["id"] = 46,
        ["lines"] = {
            "Remove trash samples from Roll Sanity Check. (#182)",
            "Show Forever Leveling BiS tooltips as Spec: value +x%. (#181)",
            "Ignore level-requirement red text for auto-equip gates. (#180)",
            "Keep Roll Sanity Check reasons clear of the outcome column. (#179)",
            "Guard Item:CreateFrom* against nil and non-string links. (#178)",
            "Keep TyGear.lua under Lua 5.1's 200-local limit. (#177)",
            "Add Roll Sanity Check for sample loot-roll outcomes. (#176)",
        },
        ["version"] = "3-0-8-release",
    },
    {
        ["date"] = "2026-12-16",
        ["id"] = 47,
        ["lines"] = {
            "Avoid redundant item lookups during bag scans and benchmark warm reads (#185)",
            "Fix Forever gamepad options focus and stick scroll safely. (#187)",
            "Apply Spec Name tooltip format for all weight modes. (#186)",
            "Enforce Crafted soulbind cell on EQUIP_BIND_*. (#184)",
            "Gate auto-equip on item min level vs UnitLevel. (#183)",
        },
        ["version"] = "3-0-9-release",
    },
    {
        ["date"] = "2026-12-16",
        ["id"] = 48,
        ["lines"] = {
            "Only run secondary bag scan when offspec decide path needs it. (#190)",
            "Fix ignored loot calling ConsiderAllItems before resolve. (#189)",
            "Fix poor/common upgrades printing Equipping without swapping. (#188)",
        },
        ["version"] = "3-0-10-release",
    },
}

-- Addon Gazette API v1.1. The host addon also works without Gazette.
-- Structured changes follow Keep a Changelog 1.1.0 (https://keepachangelog.com/en/1.1.0/).
-- Use added, changed, deprecated, removed, fixed or security. Gazette also supports important.
--
-- TyGear hardens the stock adapter:
-- 1) Always return true from this TOC chunk (a falsey return must not look like a load failure).
-- 2) pcall Gazette presence checks and Register/queue so optional Gazette cannot abort TyGear.
local addonName = ...

pcall(function()
    local function gazettePresent()
        local ok, exists = pcall(function()
            return C_AddOns and C_AddOns.DoesAddOnExist and C_AddOns.DoesAddOnExist("AddonGazette")
        end)
        if not ok or not exists then
            return false
        end
        local okState, state = pcall(function()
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

    local api = rawget(_G, "AddonGazette")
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
        pcall(api.Register, addonName, provider)
    elseif api == nil then
        local pending = rawget(_G, "AddonGazettePendingV1")
        if pending == nil then
            pending = {}
            rawset(_G, "AddonGazettePendingV1", pending)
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
