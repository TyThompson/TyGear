# TyGear

TyGear automatically rolls on and equips loot for **WoW Forever**. It rolls **need** on upgrades and **greed** otherwise, using class stat weights from [MythicSim](https://mythicsim.com/wow-forever/stat-priority) by default (Pawn, [Forever Leveling BiS](https://github.com/thunder426/ForeverLevelingBiS-API), or your own Personal Stat Weights optional).

Based on [AutoGear](https://github.com/BujuArena/AutoGear) by Synthetikaryote and BujuArena ([CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/)).

Install as `Interface/AddOns/TyGear`. Disable AutoGear while using TyGear — both would fight over loot and gear.

## Getting started

1. Type `/tg` to open options.
2. Under **Evaluation → Stat weights**, pick **MythicSim** (default), **Pawn**, **Forever Leveling BiS**, or **Personal Stat Weights**. MythicSim uses imported EP weights from mythicsim.com; if a specialization has no MythicSim row, TyGear falls back to Pawn when it is installed. Pawn and Forever Leveling BiS are optional dependencies: when either is not loaded, that choice appears faded as **(not loaded)** and cannot be selected. Override Pawn scale stays hidden unless Pawn is selected and loaded. Forever Leveling BiS supplies weights only through its API; TyGear still scores and equips gear itself. Personal Stat Weights starts from the MythicSim numbers for every spec of your class (built-in profiles where MythicSim has no row). The import/export box at the bottom of that tab uses a short `TG2` string of only the weights you changed. Tooltips label that score **TyGear: Personal score:**.
3. Under **Evaluation**, TyGear shows the active specialization: the talent tree with the most points. With no points spent, it uses the general profile (None). **Override specialization** is directly under that (main-spec gear weights). Optional **Secondary specialization (offspec)** lets you NEED upgrades for another spec after the rest of the group greeds, compared with worn gear that spec can use and with bags. Both dropdowns list only your class’s specs (no class picker). Auto-equip and soul-bind confirmation share one rarity × BoP/BoE grid under **Loot → Soul-binding**. Spec choices are saved per character.
4. Use `/tg toggle` anytime you want to turn automatic gearing off (clears the soul-binding grid; for example before a loot roll you want to control yourself).

## What to expect

- Main-spec rolling is unchanged: NEED on main-spec upgrades, GREED otherwise. BoP rares/epics stay checkboxes. Uncommon gear, BoE rares, and BoE epics each use one menu: **Need if upgrade**, **Always Need**, or **Don't roll**. For uncommon gear, Need if upgrade NEEDs upgrades and GREED otherwise; for BoE rares/epics it NEEDs upgrades and otherwise leaves the roll to you. Non-gear uncommons follow **Roll greed on non-gear loot**. Auto-equip and soul-binding confirmation share one rarity × BoP/BoE grid for uncommons, rares, and epics—checking a cell does both. An equip-bind prompt whose bind type is not BoP uses the BoE checkbox. Poor and common gear always auto-equip. Rare and epic items that are already soulbound and cannot be traded are equipped even when that cell is unchecked. Common gear vendor selling is one menu: **Don't sell**, **Unsuitable only**, or **All common gear**.
- With **Secondary specialization** enabled, if a drop is not a main-spec upgrade TyGear scores it with the secondary weights against equipped gear that spec can use and against gear in your bags. A bag piece counts when it is better than the worn piece. When the drop beats that gear for the slot, it waits until everyone else greeds (or the roll is almost over), then NEEDs; if anyone else NEEDs, it greeds instead.
- Upgrades found in combat are equipped when combat ends.
- Bag items TyGear considers upgrades are marked in Baganator when TyGear is chosen as the upgrade source there (same idea as choosing TyGear as the junk source for vendor-sell items).
- Gear TyGear cannot score, plus slot and item ignore controls, live on the **Ignored List** tab. Ignore-list items are not sold or evaluated.
- Keep-list items live on the **Keep List** tab. They are not sold; they can still fill an empty gear slot, but are not treated as upgrades over gear you already wear. **Keep unbound grey gear** is on that tab. The list starts with Forever crafting tools; add more near the top. Every fishing pole is kept when selling even if its item ID is removed. Gear with a permanent enchant is also kept; random suffixes and temporary weapon buffs do not count.
- Items you always want to **NEED** (for example a crafting uncommon in a dungeon) go on the **Need List** tab; add them near the top of that tab or with a key binding.
- Items you always want to **GREED** (for example a BoE you want for the auction house instead of needing) go on the **Greed List** tab. The Need List wins if an item is on both.
- **Roll Sanity Check** (WoW Forever Settings tab, or `/tg sanity`) shows sample dungeon-boss and raid-boss drops and what TyGear would roll on each one with your current settings. **Pick New Drops** redraws the samples; opening the tab again re-scores the same items against the gear you are wearing now.
- Weapons that are unusable because your class can never learn them are greeded, except BoE rares and BoE epics which stay a manual roll (Need List can still force NEED). Weapons the class can learn but you have not trained yet are still rolled on — need when they are an upgrade — and show a score with "(won't equip)" until the skill is learned. They are not equipped until then.
- Gear above your level is still rolled on when it is an upgrade, but auto-equip and equip prompts wait until you meet the item's required level.
- Mounts, crafting patterns, trinkets, and junk are never rolled on automatically.
- **Roll greed on non-gear loot** is off by default. If you turn it on, TyGear greeds non-gear loot (including crafting reagents). Need-list and greed-list items still roll even when that option is off.

## Commands

`/tygear` works the same as `/tg`:

```
/tg              options menu
/tg help         list commands
/tg scan         scan bags once for better gear
/tg spec         show current specialization
/tg toggle       turn automatic gearing on or off
/tg fakedrop <itemID>   simulate a group loot roll (also /tg fake); stays open until Need/Greed/Pass or clear
/tg sanity       open Roll Sanity Check (sample drops and what TyGear would roll)
```

## Key bindings

Esc → Key Bindings → TyGear: the **ignore list** key keeps the hovered item and skips evaluation. The **need list** key forces NEED. The **greed list** key forces GREED. Those keys also work while the gamepad cursor is on the item. Hold the left bumper while opening a vendor to skip selling that time, the same way Shift does on a keyboard.

## Note

TyGear is for leveling convenience. MythicSim weights are raid-reference EP values and a strong default for Forever; they are still a guide, not a substitute for your own sim.

## Bag scan benchmark

Run `lua5.1 tests/bag_scan_performance.lua` from the repository root. It scans 100 simulated slots with a warm item cache, checks gear selection and API call counts, and reports median CPU time per scan. Compare timings on the same machine. The benchmark uses mock WoW APIs and excludes tooltip parsing and scoring.
