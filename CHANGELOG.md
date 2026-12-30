# Changelog

All notable changes to TyGear are documented in this file.

Release tags use the form `N-N-N-release` and match the packaged TOC `## Version`.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

Notes are taken from published GitHub Releases (BigWigs packager bodies).
The initial `1-0-0-release` body also listed upstream AutoGear commit history;
only the TyGear pull-request subjects from that release are kept here so the
list stays within Addon Gazette API limits.

## [Unreleased]

### Added

- Add Personal Stat Weight boxes for Arcane, Fire, Frost, Holy, Nature, and Shadow damage. Each school scores with its own weight. A school weight of 0 ignores that school and does not fall back to Spell Power. Existing saved Personal weights start each new school at that spec's Spell Power.

### Fixed

- Leave mounts, crafting recipes, trinkets, and junk for a manual loot roll. Gear rolls stay the same, including off-spec gear, weapons, and wands.

## [3-0-20-release] - 2026-12-29

headline: BiS scoring fixes and score breakdown

### Added

- Add an optional score breakdown on item tooltips that shows the active weight source and spec, and each stat's value, weight, and points. Turn it on under Tooltips or with `/tg breakdown on`. (#225)

### Fixed

- Score gear in Forever Leveling BiS mode with each of its weights applied to the matching stat. School damage, wand DPS, expertise, haste, crit, hit, dodge, parry, armor, block, attack power, and weapon DPS and speed now follow Forever Leveling BiS's units and rules. TyGear falls back to MythicSim when those weights are unavailable. (#223)
- Count permanent enchant stats, such as "Enchanted: Stamina +3", in Forever Leveling BiS mode. (#224)

## [3-0-19-release] - 2026-12-28

headline: Keep enchanted gear out of auto-sell

### Fixed

- Keep gear with a permanent enchant, such as Crusader on a dagger, out of automatic vendor selling and junk marks. Random suffixes such as "of Fiery Wrath" and temporary weapon buffs do not count as enchants. (#221)

## [3-0-18-release] - 2026-12-26

headline: Bag tooltips and offspec worn-gear rolls

### Fixed

- Stop adding an equipped-gear comparison on bag item tooltips. Bags replace bags, so a hovered bag keeps its score without a gear comparison. Gear comparison tooltips are unchanged. (#218)
- Compare offspec loot rolls with equipped gear the secondary spec can use, as well as bags. A worn Shadow priest chest now beats Native Vest of Fiery Wrath when Discipline is the backup spec. A better bag piece still wins. (#219)
- Update offspec toggle, status, and roll chat text so they no longer call the comparison a bag-only upgrade. (#219)

## [3-0-17-release] - 2026-12-25

headline: Warning throttle and quieter loot scans

### Fixed

- Print each unique locked-slot upgrade suggestion at most once every 15 minutes. Repeat scans no longer spam the same "Would equip, but slot N is locked" warning, including after combat when a later loot scan first fills in item ids. (#207, #208, #209)
- Print the fishing-equipment hold warning and the same Equipping reminder at most once every 15 minutes, including after fishing casts and fish loot. (#210, #211, #212)
- Skip the upgrade scan unless the player looted or bought gear. Known non-gear loot and purchases, including fish, reagents, and food, do not scan. Mixed gear loot, unclear loot or purchases, and taking fishing gear off still scan. Another player's loot chat does not scan. (#213, #214, #215)

## [3-0-16-release] - 2026-12-23

headline: Loot, tooltip, and soulbind fixes

### Fixed

- Print each unique rarity/bind auto-equip suggestion at most once every 15 minutes. Repeat scans no longer spam the same "Would equip if automatic equipping for this rarity and bind type was enabled" warning. (#201)
- Do not cancel player-initiated equip-bind / soulbind dialogs when a soul-binding cell is off; only refuse binds from TyGear's own auto-equip path. (#200)
- Show (won't equip) only on the worse comparison tooltip, including better equipped two-handers. (#199)
- Stop comparison tooltips from painting (won't equip) on the equipped piece. (#198)
- Forever TOC load no longer fails on GazetteProvider when Gazette is absent or Register returns false. (#197)
- Trigger the upgrade scan after out-of-combat loot via hardened CHAT_MSG_LOOT classification, LOOT_CLOSED backup, and combat-end deferred flush. (#196)
- Register Addon Gazette with Forever's exact installed folder name (case-accurate). (#195)
- Keep GazetteProvider loadable in Addon Gazette's release validator.

## [3-0-14-release] - 2026-12-16

headline: Wired for Addon Gazette patch notes

### Added

- Now wired for patch notes via Addon Gazette (optional; TyGear still loads without it).

## [3-0-13-release] - 2026-12-16

### Fixed

- Fix GazetteProvider Forever TOC load; follow JustLevel checked-in Gazette pattern (#192 follow-up).


## [3-0-10-release] - 2026-12-16
- Only run secondary bag scan when offspec decide path needs it. (#190)
- Fix ignored loot calling ConsiderAllItems before resolve. (#189)
- Fix poor/common upgrades printing Equipping without swapping. (#188)

## [3-0-9-release] - 2026-12-16
- Avoid redundant item lookups during bag scans and benchmark warm reads (#185)
- Fix Forever gamepad options focus and stick scroll safely. (#187)
- Apply Spec Name tooltip format for all weight modes. (#186)
- Enforce Crafted soulbind cell on EQUIP_BIND_*. (#184)
- Gate auto-equip on item min level vs UnitLevel. (#183)

## [3-0-8-release] - 2026-12-14
- Remove trash samples from Roll Sanity Check. (#182)
- Show Forever Leveling BiS tooltips as Spec: value +x%. (#181)
- Ignore level-requirement red text for auto-equip gates. (#180)
- Keep Roll Sanity Check reasons clear of the outcome column. (#179)
- Guard Item:CreateFrom* against nil and non-string links. (#178)
- Keep TyGear.lua under Lua 5.1's 200-local limit. (#177)
- Add Roll Sanity Check for sample loot-roll outcomes. (#176)

## [3-0-7-release] - 2026-12-11
- Skip bind-blocked BoP blues without failing equip batches. (#175)

## [3-0-6-release] - 2026-12-09
- Fix equipped cache wiping live slot info to nothing. (#174)
- Fix TyGearPrintItem nil-concat on sparse equipped info. (#173)
- Hide redundant equipped score on self tooltips. (#172)
- Reduce Lua 5.1 GC and widget thrash on bag/equip hot paths. (#171)

## [3-0-5-release] - 2026-12-09
- Remove the gamepad Y list menu. (#170)
- Open TyGear's own list on Y. (#169)
- Keep the Y menu on the gamepad cursor. (#168)
- Stop options scrolling from tainting smart navigation. (#167)
- Keep gamepad setup off the settings-load event. (#166)
- Keep the Y menu off the gamepad binding set. (#165)
- Make the fakedrop toast draggable. (#164)
- Stop Blizzard templates from instantly hiding fakedrop. (#163)
- Keep fakedrop toast open for inspection. (#162)
- Open the gamepad need, greed, and ignore menu from Y. (#161)
- Build fakedrop from Forever's MKBGroupLootFrameTemplate. (#160)
- Keep fakedrop off the gamepad focus manager. (#159)
- Make fakedrop use Forever's real GroupLootFrame UI. (#158)
- Add /tg fakedrop to simulate group loot rolls for testing. (#157)
- Restore gamepad controls on the crafted equip prompt. (#156)

## [3-0-4-release] - 2026-12-08
- Add gamepad controls for lists, options, and vendor selling. (#155)
- Avoid gamepad taint on crafted equip confirm. (#154)

## [3-0-3-release] - 2026-12-07
- Show TyGear as its own keybinding category. (#153)
- Guard equipped GUID lookup before the gear scan. (#152)

## [3-0-2-release] - 2026-12-05
- Ask before equipping crafted bind-on-equip upgrades. (#151)
- Print a vendor sale total as the last message. (#150)
- Color the word red and the quoted tooltip text in chat. (#149)

## [3-0-1-release] - 2026-12-02
- Compare held off-hands to the worn rogue off-hand. (#148)
- Stamp the source checkout date for 3.0.0. (#147)
- Batch gear upgrades into one equip pass. (#146)
- Fix main-chunk local limit by making the item-info cache global. (#145)
- Cache parsed gear info and skip duplicate bag tooltip scans. (#144)

## [3-0-0-release] - 2026-12-02
- Stamp the source checkout date for 3.0.0.
- Batch gear upgrades into one equip pass. (#146)
- Fix main-chunk local limit by making the item-info cache global. (#145)
- Cache parsed gear info and skip duplicate bag tooltip scans. (#144)

## [2-0-16-release] - 2026-12-01
- Match the settings version line to TooltipReclaimer. (#143)
- Ignore ranged weapon damage for rogues and warriors. (#142)
- Show the last-updated date on source checkouts. (#141)
- Prefer a rogue's +1 weapon damage over +12 ranged attack power. (#140)
- Show the addon version on the settings screen (#139)

## [2-0-15-release] - 2026-11-30
- Equip already-soulbound untradeable rares and epics. (#138)

## [2-0-14-release] - 2026-11-30
- Greed unlearnable weapons, but leave BoE rare and epic rolls. (#137)
- Drive auto-equip from the soul-binding grid cells. (#136)
- Move Automatically equip gear into the Soul-binding grid. (#135)
- Greed BoE uncommon gear when it is not an upgrade. (#134)

## [2-0-13-release] - 2026-11-30
- Use quality names for rarity labels and shorten tooltip options. (#133)
- Show soul-binding as a rarity x BoP/BoE checkbox grid. (#132)

## [2-0-12-release] - 2026-11-29
- Greed green Need if upgrade rolls that are not upgrades. (#131)

## [2-0-11-release] - 2026-11-29
- Clean up loot and vendor option labels and menus. (#130)
- Add the three-way roll menu for green gear. (#128)
- Leave BoE Need if upgrade rolls open when the item is not an upgrade. (#127)
- Replace BoE roll checkboxes with a three-way menu. (#126)
- Fix BoE roll menus so Always Need can be selected. (#125)
- Split epic rolls and soul-binding by bind type, and add a BoE Need menu. (#124)

## [2-0-10-release] - 2026-11-29
- Apply secondary spec changes from the options menu. (#123)
- Keep the chosen secondary specialization across sessions. (#122)
- Apply starting weights immediately and color the active spec. (#121)
- Let personal stat weights start from a chosen source. (#120)
- Roll on weapons the class can still learn before the skill is trained. (#119)
- Leave profession-skill gear for manual loot rolls. (#118)
- Split automatic rolling for greens and BoP blues. (#117)

## [2-0-9-release] - 2026-11-22
- Equip both weapon hands in one pass without staggered refresh. (#116)
- Swap worn weapons into the correct hands during scan. (#115)

## [2-0-8-release] - 2026-11-22
- Keep worn fishing gear from being replaced by higher-scoring gear. (#114)

## [2-0-7-release] - 2026-11-21
- Leave crafting patterns for manual rolls, the same as mounts.

## [2-0-6-release] - 2026-11-21
- Split Keep onto its own tab and add a Greed List. (#113)
- Reorder Ignored List so ignored items follow the add box. (#112)

## [2-0-5-release] - 2026-11-21
- Stop FLB wand rangedDps from marking caster frills invalid. (#111)

## [2-0-4-release] - 2026-11-21
- Treat caster off-hand frills as valid for Shadow Priest and other 1H+OH setups. (#110)

## [2-0-3-release] - 2026-11-21
- Stop adding Item ID lines to item tooltips. (#109)

## [2-0-2-release] - 2026-11-21
- Add option to hide key binding hint lines in tooltips. (#108)

## [2-0-1-release] - 2026-11-20
- Fix offspec loot-roll chat pattern building on Forever. (#107)

## [2-0-0-release] - 2026-11-20
- Show only the player's class specs in specialization dropdowns. (#106)
- Shorten secondary-spec option label to (offspec). (#105)
- Add optional secondary-spec offspec rolling. (#104)

## [1-0-19-release] - 2026-11-19
- Pick multi-slot gear by score improvement, not lowest absolute score. (#103)

## [1-0-18-release] - 2026-11-19
- Allow 2h specs to put a shield in an empty off-hand. (#102)
- Compare a lone 1H swap against the equipped 2H, not nothing. (#101)
- Allow 2h specs to equip a better one-hander over a junk two-hander. (#100)

## [1-0-17-release] - 2026-11-18
- Align options scrollbars into the content gutter. (#99)

## [1-0-16-release] - 2026-11-18
- Put upgrade-sound preview left of the info button. (#98)
- Style Ignored, Need, and Personal tabs like the main settings blocks. (#97)
- Move setting descriptions onto compact info hover buttons. (#96)
- Fix settings block row hover and truncated descriptions. (#95)
- Waypoint-style section blocks for settings (no sidebar) (#94)
- Revert Waypoint-style settings menu (PRs #90-#92) (#93)
- Build list settings tabs on first show with real sizes. (#92)
- Fix empty settings tabs, footer gap, and bottom clipping. (#91)
- Restyle the settings menu after Waypoint UI. (#90)
- Keep a soulbound bag equipped when an equal bag can be unequipped. (#89)

## [1-0-15-release] - 2026-11-17
- Play MapPing by file id from Blizzard's play icon. (#88)
- Play MagicClick.ogg from a triangle button (#87)
- Add a Play button next to the upgrade chime setting. (#86)

## [1-0-14-release] - 2026-11-17
- Add chat verbosity and an upgrade-chime toggle to the options menu. (#85)

## [1-0-13-release] - 2026-11-16
- Let keep-list gear fill empty slots. (#84)
- Keep Novice's Practice Wand from being sold. (#83)

## [1-0-12-release] - 2026-11-15
- Stop shield specs from ranking a slow weapon above higher DPS. (#82)
- Mark sellable white gear as junk even when GetItemInfo is empty. (#81)
- Mark bag upgrades in Baganator like vendor junk. (#80)
- Never score gear below zero; fix ranged speed handling (#79)

## [1-0-11-release] - 2026-11-15
- Fix tooltip crash on ammo and stop scoring non-gear slots. (#78)

## [1-0-10-release] - 2026-11-15
- Fix NEED rolls on gear that scores worse than what you are wearing. (#77)
- Keep profession tools out of the editable keep-list box. (#76)
- Always keep profession weapon tools from being sold. (#75)

## [1-0-9-release] - 2026-11-15
- Add Forever Leveling BiS as an optional stat weight engine. (#74)

## [1-0-8-release] - 2026-11-14
- Treat Pawn as optional in the stat weight UI. (#73)

## [1-0-7-release] - 2026-11-14
- Fix import box Enter misalignment and drop bogus spec count. (#72)
- Detect the Feral talent tree from trait points. (#71)
- Show the active talent spec and move equip gear under Loot. (#70)
- Show MythicSim values in personal weights and add a reset. (#69)
- Start personal weights from MythicSim and shorten import/export. (#68)
- Add Personal Stat Weights as a third scoring system. (#67)

## [1-0-6-release] - 2026-11-13
- Floor unused primary weights so jewelry scores above 0. (#66)
- Fix rings scoring as 0 from partial secret tooltips. (#65)
- Score weapons from tooltip damage/speed with offline swing EP. (#64)
- Weight weapon DPS for melee MythicSim profiles. (#63)

## [1-0-5-release] - 2026-11-13
- Collapse empty weapon pairing text to a single "nothing". (#62)
- Say "better than nothing" without a "(0 slots)" score. (#61)
- Allow shields into an empty off-hand on Forever None profiles. (#60)
- Only use weapon pairing scores against two-handers. (#59)
- Fix offhand shield scoring when armor/block are missing from tooltips. (#58)

## [1-0-4-release] - 2026-11-13
- Print bag scores as "6 slots" instead of bare numbers. (#57)
- Fix profession bag slot counts and print bag scores as integers. (#56)
- Detect reagent bags via item class APIs, not names or IDs. (#52)

## [1-0-3-release] - 2026-11-13
- Hide Pawn scale options unless Pawn is the selected system. (#55)
- Give MythicSim profiles a tiny Armor weight for low-level upgrades. (#54)
- Add MythicSim stat weights with selectable Pawn fallback. (#53)

## [1-0-2-release] - 2026-11-13
- Recognize every WoW Forever reagent bag. (#51)
- Equip reagent bags with PutItemInBag(35). (#50)
- Move a reagent bag into the reagent bag slot on /tg scan. (#49)
- Equip reagent bags into the reagent bag slot (#48)
- Equip reagent bags in the reagent bag slot. (#47)
- Limit TOC Interface to WoW Forever 16001. (#46)

## [1-0-1-release] - 2026-11-12
- One sale line per item; rebuild upgrades for junk marks. (#45)
- List each sold vendor item on its own line. (#44)
- Link sold items in the vendor sale summary. (#43)
- Fix Forever bag reads so white gear can be marked as junk. (#42)
- Fix junk marks for bag white gear after equipping better pieces. (#41)
- Drop enchanting rods from keep list; clarify white gear selling. (#40)
- Drop non-gear whites from the default keep list. (#39)
- Move the keep list onto the ignore list (#38)
- Show OOB ignored items without checkboxes again. (#37)
- Improve list tabs: names, no OOB checkboxes, name entry. (#36)
- Distinguish duplicate Finger and Trinket slot labels. (#35)
- Remove options panel section jump shortcuts. (#34)
- Remove duplicate Ignored gear add-by-ID box. (#33)
- Hide Forever override specs that are not talent trees. (#32)
- Drop unused fishing poles from the default keep list. (#31)
- Add need list and move Ignore / Keep unbound onto their tabs (#30)
- Equip Forever Warlock soul bags in the reagent bag slot. (#29)
- Stop evaluating shirts for upgrades and locks. (#28)
- Exclude tabard and bags from locked gear slots. (#27)
- Put Scan Bags above Evaluation and add Ignored gear items. (#26)
- Drop the master lock-slots toggle; checked slots are locked. (#25)
- Add Forever Keep list tab and drop non-Forever crafting tools. (#23)
- Show locked gear slots as a compact checkbox grid. (#24)
- Fix duplicate TYGEAR binding header warning. (#22)
- Stop Override Pawn scale from cycling on mouse wheel. (#21)
- Rewrite README for WoW Forever players (#20)

## [1-0-0-release] - 2026-11-12
- Wire CurseForge project ID 1799929 into the packager TOC. (#19)
- Set up BigWigs Packager for TyGear releases. (#18)
- Prevent options dropdowns from changing selection on mouse wheel. (#17)
- Skip Forever weapons the player's class can never learn. (#16)
- Mark items TyGear would vendor-sell as junk in bags. (#15)
- Improve TyGear hot-path performance around scans and tooltips. (#14)
- Add keybindings to toggle hovered items on keep and ignore lists (#13)
- Equip reagent bags in the reagent bag slot when they hold more slots. (#10)
- Play a confirmation chime when an upgrade finishes equipping. (#12)
- Move unmeasurable Forever gear to a read-only Ignored gear tab. (#11)
- Never auto-roll on mounts (#9)
- Group vendor selling options and use one keep list. (#8)
- Tighten Ignore gear-slot picks and give greys a Keep section. (#7)
- Remove Quests & Party auto-accept/complete options (#6)
- add an ignore tab so chosen equipment slots and items are left out of rolling, scoring, and equipping, and pre-ignore new wow forever gear that has no scored stats (#5)
- color override specs by identity and hide classes WoW Forever does not have (#4)
- add options to sell unsuitable whites and all white gear (#3)
- Show all options on one scrolling page and save spec overrides per character. (#2)
- Rename the addon from AutoGear to TyGear. (#1)
