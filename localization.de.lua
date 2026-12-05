---@type TyGearAddon
local _, T = ...;
if GetLocale() == "deDE" then
	-- options window: tabs and sections
	T.Localization["Evaluation"] = "Bewertung"
	T.Localization["Loot"] = "Beute"
	T.Localization["Rolling"] = "Würfeln"
	T.Localization["Soul-binding"] = "Seelenbindung"
	T.Localization["Tooltips"] = "Tooltips"
	T.Localization["Vendor"] = "Händler"
	T.Localization["Selling"] = "Verkaufen"
	T.Localization["Chat"] = "Chat"
	T.Localization["Other"] = "Sonstiges"

	-- options window: general texts
	T.Localization["This is a shortcut for the \"%s\" CVar provided by Blizzard.  Toggling this will toggle that CVar."] = "Dies ist eine Abkürzung für die CVar \"%s\" von Blizzard.  Das Umschalten dieser Option schaltet auch diese CVar um."
	T.Localization["Fork of AutoGear by Synthetikaryote and BujuArena."] = "Fork von AutoGear von Synthetikaryote und BujuArena."
	T.Localization["Scan Bags"] = "Taschen scannen"
	T.Localization["Click this button to force a bag scan, the same way that TyGear scans for gear upgrades in your bags whenever new gear is looted.\n\nTip: By equipping your old item, you can use this to help determine how TyGear decided an item was an upgrade."] = "Klicke auf diese Schaltfläche, um einen Taschen-Scan zu erzwingen – genauso, wie TyGear deine Taschen nach Ausrüstungsverbesserungen durchsucht, sobald neue Ausrüstung erbeutet wird.\n\nTipp: Wenn du deinen alten Gegenstand wieder anlegst, kannst du damit nachvollziehen, warum TyGear einen Gegenstand als Verbesserung eingestuft hat."

	-- option: Enabled
	T.Localization["Automatically equip gear"] = "Ausrüstung automatisch anlegen"
	T.Localization["Automatically equip gear upgrades, depending on internal stat weights.  These stat weights are currently only configurable by editing the values in the TyGearDefaultWeights table in TyGear.lua.  If this is disabled, TyGear will still scan for gear when receiving new items and viewing loot rolls, but will never equip an item automatically.\n\nBag items TyGear considers upgrades are marked in Baganator when TyGear is chosen as the upgrade source there."] = "Ausrüstungsverbesserungen anhand der internen Wertegewichtung automatisch anlegen.  Diese Gewichtung lässt sich derzeit nur über die Tabelle TyGearDefaultWeights in TyGear.lua ändern.  Ist dies deaktiviert, sucht TyGear beim Erhalt neuer Gegenstände und bei Beutewürfen weiterhin nach Ausrüstung, legt aber nie automatisch etwas an.\n\nTaschengegenstände, die TyGear als Verbesserungen einstuft, werden in Baganator markiert, wenn dort TyGear als Verbesserungsquelle gewählt ist."
	T.Localization["Automatic gearing is now enabled."] = "Automatisches Anlegen von Ausrüstung ist jetzt aktiviert."
	T.Localization["Automatic gearing is now disabled.  You can still manually scan bags for upgrades with the options menu button or \"/tg scan\"."] = "Automatisches Anlegen von Ausrüstung ist jetzt deaktiviert.  Du kannst deine Taschen weiterhin mit der Schaltfläche im Optionsmenü oder mit \"/tg scan\" nach Verbesserungen durchsuchen."

	-- option: PlayUpgradeChime
	T.Localization["Play a sound when an upgrade is equipped"] = "Ton abspielen, wenn eine Verbesserung angelegt wird"
	T.Localization["Play a short sound when TyGear finishes equipping an upgrade.  The triangle next to this option plays %s so you can hear it."] = "Einen kurzen Ton abspielen, wenn TyGear eine Verbesserung fertig angelegt hat.  Das Dreieck daneben spielt %s ab, damit du ihn hören kannst."
	T.Localization["The upgrade equipped sound is now enabled."] = "Der Ton beim Anlegen einer Verbesserung ist jetzt aktiviert."
	T.Localization["The upgrade equipped sound is now disabled."] = "Der Ton beim Anlegen einer Verbesserung ist jetzt deaktiviert."
	T.Localization["Play this sound. This works even when the option is off."] = "Diesen Ton abspielen. Das funktioniert auch, wenn die Option aus ist."

	-- option: GreenRollMode
	T.Localization["Uncommon gear roll"] = "Wurf auf ungewöhnliche Ausrüstung"
	T.Localization["How to handle group loot of uncommon gear.  Need if upgrade rolls NEED when the item is an upgrade, and otherwise rolls GREED.  Always Need rolls NEED even when it is not an upgrade.  Don't roll leaves every uncommon gear roll to you.  Non-gear uncommons follow Roll greed on non-gear loot.  TyGear still evaluates these rolls and prints its evaluation if verbosity is set to 1 (%s) or higher.  The Greed List, Need List, and Never auto-need still win."] = "Wie mit ungewöhnlicher Ausrüstungs-Gruppenbeute umgegangen wird.  Bedarf bei Verbesserung würfelt BEDARF, wenn der Gegenstand eine Verbesserung ist, und sonst GIER.  Immer Bedarf würfelt BEDARF, auch wenn er keine Verbesserung ist.  Nicht würfeln lässt jeden Wurf auf ungewöhnliche Ausrüstung dir.  Ungewöhnliche Gegenstände, die keine Ausrüstung sind, folgen Gier auf Beute würfeln, die keine Ausrüstung ist.  TyGear bewertet diese Würfe weiterhin und gibt die Bewertung aus, wenn die Ausführlichkeit auf 1 (%s) oder höher steht.  Die Gier-Liste, die Bedarf-Liste und Nie automatisch Bedarf gelten weiterhin."

	-- option: AutoRollOnBoPBlues
	T.Localization["Automatically roll on BoP rares"] = "Automatisch auf beim Aufheben gebundene rare Gegenstände würfeln"
	T.Localization["Automatically roll on group loot of rare quality which binds when picked up, depending on internal stat weights.  If this is disabled, TyGear will still evaluate these loot rolls and print its evaluation if verbosity is set to 1 (%s) or higher."] = "Bei Gruppenbeute automatisch auf rare, beim Aufheben gebundene Gegenstände würfeln, abhängig von der internen Wertegewichtung.  Ist dies deaktiviert, bewertet TyGear diese Beutewürfe weiterhin und gibt die Bewertung aus, wenn die Ausführlichkeit auf 1 (%s) oder höher steht."
	T.Localization["Automatically rolling on group loot of rare quality which binds when picked up is now enabled."] = "Automatisches Würfeln auf rare, beim Aufheben gebundene Gruppenbeute ist jetzt aktiviert."
	T.Localization["Automatically rolling on group loot of rare quality which binds when picked up is now disabled.  TyGear will still try to equip gear received through other means, but you will have to roll on this loot manually."] = "Automatisches Würfeln auf rare, beim Aufheben gebundene Gruppenbeute ist jetzt deaktiviert.  TyGear versucht weiterhin, auf anderem Weg erhaltene Ausrüstung anzulegen, aber auf diese Beute musst du selbst würfeln."

	-- option: BoEBlueRollMode / BoEEpicRollMode
	T.Localization["Need if upgrade"] = "Bedarf bei Verbesserung"
	T.Localization["Always Need"] = "Immer Bedarf"
	T.Localization["Don't roll"] = "Nicht würfeln"
	T.Localization["BoE rare roll"] = "Wurf auf rare BoE"
	T.Localization["BoE epic roll"] = "Wurf auf epische BoE"
	T.Localization["How to handle group loot of rare quality which binds when equipped.  Need if upgrade rolls NEED when the item is an upgrade, and otherwise leaves the roll to you.  Always Need rolls NEED even when it is not an upgrade.  Don't roll leaves every roll to you.  TyGear still evaluates these rolls and prints its evaluation if verbosity is set to 1 (%s) or higher.  The Greed List, Need List, and Never auto-need still win."] = "Wie mit rarer, beim Anlegen gebundener Gruppenbeute umgegangen wird.  Bedarf bei Verbesserung würfelt BEDARF, wenn der Gegenstand eine Verbesserung ist, und lässt den Wurf sonst dir.  Immer Bedarf würfelt BEDARF, auch wenn er keine Verbesserung ist.  Nicht würfeln lässt jeden Wurf dir.  TyGear bewertet diese Würfe weiterhin und gibt die Bewertung aus, wenn die Ausführlichkeit auf 1 (%s) oder höher steht.  Die Gier-Liste, die Bedarf-Liste und Nie automatisch Bedarf gelten weiterhin."
	T.Localization["How to handle group loot of epic quality which binds when equipped.  Need if upgrade rolls NEED when the item is an upgrade, and otherwise leaves the roll to you.  Always Need rolls NEED even when it is not an upgrade.  Don't roll leaves every roll to you.  TyGear still evaluates these rolls and prints its evaluation if verbosity is set to 1 (%s) or higher.  The Greed List, Need List, and Never auto-need still win."] = "Wie mit epischer, beim Anlegen gebundener Gruppenbeute umgegangen wird.  Bedarf bei Verbesserung würfelt BEDARF, wenn der Gegenstand eine Verbesserung ist, und lässt den Wurf sonst dir.  Immer Bedarf würfelt BEDARF, auch wenn er keine Verbesserung ist.  Nicht würfeln lässt jeden Wurf dir.  TyGear bewertet diese Würfe weiterhin und gibt die Bewertung aus, wenn die Ausführlichkeit auf 1 (%s) oder höher steht.  Die Gier-Liste, die Bedarf-Liste und Nie automatisch Bedarf gelten weiterhin."

	-- option: AutoRollOnBoPEpics
	T.Localization["Automatically roll on BoP epics"] = "Automatisch auf beim Aufheben gebundene epische Gegenstände würfeln"
	T.Localization["Automatically roll on group loot of epic quality which binds when picked up, depending on internal stat weights.  If this is disabled, TyGear will still evaluate these loot rolls and print its evaluation if verbosity is set to 1 (%s) or higher."] = "Bei Gruppenbeute automatisch auf epische, beim Aufheben gebundene Gegenstände würfeln, abhängig von der internen Wertegewichtung.  Ist dies deaktiviert, bewertet TyGear diese Beutewürfe weiterhin und gibt die Bewertung aus, wenn die Ausführlichkeit auf 1 (%s) oder höher steht."
	T.Localization["Automatically rolling on group loot of epic quality which binds when picked up is now enabled."] = "Automatisches Würfeln auf epische, beim Aufheben gebundene Gruppenbeute ist jetzt aktiviert."
	T.Localization["Automatically rolling on group loot of epic quality which binds when picked up is now disabled.  TyGear will still try to equip gear received through other means, but you will have to roll on this loot manually."] = "Automatisches Würfeln auf epische, beim Aufheben gebundene Gruppenbeute ist jetzt deaktiviert.  TyGear versucht weiterhin, auf anderem Weg erhaltene Ausrüstung anzulegen, aber auf diese Beute musst du selbst würfeln."

	-- option: RollOnNonGearLoot
	T.Localization["Roll greed on non-gear loot"] = "Gier auf Beute würfeln, die keine Ausrüstung ist"
	T.Localization["Roll GREED on group loot that is not gear.  Mounts and crafting patterns are never rolled on automatically."] = "GIER auf Gruppenbeute würfeln, die keine Ausrüstung ist.  Auf Reittiere und Handwerksrezepte wird nie automatisch gewürfelt."
	T.Localization["Rolling greed on non-gear loot is now enabled.  TyGear will roll GREED on non-gear loot.  Mounts and crafting patterns are never rolled on automatically."] = "Gier auf Beute würfeln, die keine Ausrüstung ist, ist jetzt aktiviert.  TyGear würfelt GIER auf Beute, die keine Ausrüstung ist.  Auf Reittiere und Handwerksrezepte wird nie automatisch gewürfelt."
	T.Localization["Rolling greed on non-gear loot is now disabled."] = "Gier auf Beute würfeln, die keine Ausrüstung ist, ist jetzt deaktiviert."

	-- option: NeverAutoNeed
	T.Localization["Never auto-need; only greed"] = "Nie automatisch Bedarf, nur Gier"
	T.Localization["Never automatically roll NEED.  If this is enabled, TyGear will be prevented from automatically rolling NEED when it detects an upgrade, leaving the loot roll interactive to allow manual control of that roll.  It will still be allowed to roll GREED when an upgrade is not detected and automatic rolling is enabled for the detected rarity."] = "Nie automatisch BEDARF würfeln.  Ist dies aktiviert, würfelt TyGear bei einer erkannten Verbesserung nicht automatisch BEDARF, sondern lässt den Beutewurf offen, damit du selbst entscheiden kannst.  GIER darf TyGear weiterhin würfeln, wenn keine Verbesserung erkannt wird und automatisches Würfeln für diese Qualität aktiviert ist."
	T.Localization["Rolling only GREED automatically is now enabled.  TyGear will be unable to roll NEED automatically."] = "Automatisch nur GIER würfeln ist jetzt aktiviert.  TyGear kann nicht mehr automatisch BEDARF würfeln."
	T.Localization["Rolling only GREED automatically is now disabled.  TyGear will be able to roll NEED on detected upgrades automatically."] = "Automatisch nur GIER würfeln ist jetzt deaktiviert.  TyGear kann bei erkannten Verbesserungen wieder automatisch BEDARF würfeln."

	-- option: soul-binding matrix (also gates auto-equip)
	T.Localization["Automatic equipping and soul-binding for uncommons is now enabled."] = "Automatisches Anlegen und Seelenbindung für ungewöhnliche Gegenstände ist jetzt aktiviert."
	T.Localization["Automatic equipping and soul-binding for uncommons is now disabled."] = "Automatisches Anlegen und Seelenbindung für ungewöhnliche Gegenstände ist jetzt deaktiviert."
	T.Localization["Automatically equip and confirm soul-binding"] = "Automatisch anlegen und Seelenbindung bestätigen"
	T.Localization["Automatically equip upgrades and confirm soul-binding for each rarity and bind type.  A checked cell equips that gear and accepts the bind dialog.  An unchecked cell leaves both the equip and the bind confirmation to you.  The Crafted column is bind-on-equip gear with a maker name in the tooltip.  An unchecked crafted cell asks before equipping, and Leave in bags is remembered for that item until you log in again.  Already soulbound gear ignores the Crafted column.  Poor and common gear always auto-equip.  Rare and epic items that are already soulbound and cannot be traded are equipped even when their cell is unchecked."] = "Verbesserungen automatisch anlegen und die Seelenbindung je Seltenheit und Bindungsart bestätigen.  Eine markierte Zelle legt diese Ausrüstung an und akzeptiert den Bindungsdialog.  Eine unmarkierte Zelle lässt Anlegen und Bindungsbestätigung dir.  Die Spalte Hergestellt gilt für beim Anlegen gebundene Ausrüstung mit einem Herstellernamen im Tooltip.  Eine unmarkierte Zelle fragt vor dem Anlegen, und In den Taschen lassen gilt für diesen Gegenstand bis zum nächsten Einloggen.  Bereits seelengebundene Ausrüstung ignoriert die Spalte Hergestellt.  Schlechte und gewöhnliche Ausrüstung wird weiterhin immer automatisch angelegt.  Seltene und epische Gegenstände, die bereits seelengebunden sind und nicht gehandelt werden können, werden auch bei deaktivierter Zelle angelegt."
	T.Localization["Bind on Pickup"] = "Beim Aufheben gebunden"
	T.Localization["Bind on Equip"] = "Beim Anlegen gebunden"
	T.Localization["Crafted"] = "Hergestellt"
	T.Localization["%s was made by %s and binds when equipped. Equip it?"] = "%s wurde von %s hergestellt und wird beim Anlegen gebunden. Anlegen?"
	T.Localization["Equip"] = "Anlegen"
	T.Localization["Leave in bags"] = "In den Taschen lassen"
	T.Localization["%s will stay in your bags until you log in again."] = "%s bleibt bis zum nächsten Einloggen in deinen Taschen."
	T.Localization["Automatically equip uncommon crafted upgrades which bind when equipped, and confirm soul-binding.  If this is disabled, TyGear asks before equipping.  Leave in bags is remembered for that item until you log in again.  Already soulbound gear is not affected."] = "Ungewöhnliche hergestellte, beim Anlegen gebundene Verbesserungen automatisch anlegen und die Seelenbindung bestätigen.  Ist dies deaktiviert, fragt TyGear vor dem Anlegen.  In den Taschen lassen gilt für diesen Gegenstand bis zum nächsten Einloggen.  Bereits seelengebundene Ausrüstung ist nicht betroffen."
	T.Localization["Automatic equipping and soul-binding for uncommon crafted items is now enabled."] = "Automatisches Anlegen und Seelenbindung für ungewöhnliche hergestellte Gegenstände ist jetzt aktiviert."
	T.Localization["Automatic equipping and soul-binding for uncommon crafted items is now disabled.  TyGear will ask before equipping them."] = "Automatisches Anlegen und Seelenbindung für ungewöhnliche hergestellte Gegenstände ist jetzt deaktiviert.  TyGear fragt vor dem Anlegen."
	T.Localization["Automatically equip rare crafted upgrades which bind when equipped, and confirm soul-binding.  If this is disabled, TyGear asks before equipping.  Leave in bags is remembered for that item until you log in again.  Already soulbound gear is not affected."] = "Seltene hergestellte, beim Anlegen gebundene Verbesserungen automatisch anlegen und die Seelenbindung bestätigen.  Ist dies deaktiviert, fragt TyGear vor dem Anlegen.  In den Taschen lassen gilt für diesen Gegenstand bis zum nächsten Einloggen.  Bereits seelengebundene Ausrüstung ist nicht betroffen."
	T.Localization["Automatic equipping and soul-binding for rare crafted items is now enabled."] = "Automatisches Anlegen und Seelenbindung für seltene hergestellte Gegenstände ist jetzt aktiviert."
	T.Localization["Automatic equipping and soul-binding for rare crafted items is now disabled.  TyGear will ask before equipping them."] = "Automatisches Anlegen und Seelenbindung für seltene hergestellte Gegenstände ist jetzt deaktiviert.  TyGear fragt vor dem Anlegen."
	T.Localization["Automatically equip epic crafted upgrades which bind when equipped, and confirm soul-binding.  If this is disabled, TyGear asks before equipping.  Leave in bags is remembered for that item until you log in again.  Already soulbound gear is not affected."] = "Epische hergestellte, beim Anlegen gebundene Verbesserungen automatisch anlegen und die Seelenbindung bestätigen.  Ist dies deaktiviert, fragt TyGear vor dem Anlegen.  In den Taschen lassen gilt für diesen Gegenstand bis zum nächsten Einloggen.  Bereits seelengebundene Ausrüstung ist nicht betroffen."
	T.Localization["Automatic equipping and soul-binding for epic crafted items is now enabled."] = "Automatisches Anlegen und Seelenbindung für epische hergestellte Gegenstände ist jetzt aktiviert."
	T.Localization["Automatic equipping and soul-binding for epic crafted items is now disabled.  TyGear will ask before equipping them."] = "Automatisches Anlegen und Seelenbindung für epische hergestellte Gegenstände ist jetzt deaktiviert.  TyGear fragt vor dem Anlegen."
	T.Localization["Uncommon"] = "Ungewöhnlich"
	T.Localization["Rare"] = "Selten"
	T.Localization["Epic"] = "Episch"

	T.Localization["Automatically equip uncommon upgrades which bind when picked up, and confirm soul-binding.  If this is disabled, TyGear will not auto-equip that gear."] = "Ungewöhnliche, beim Aufheben gebundene Verbesserungen automatisch anlegen und die Seelenbindung bestätigen.  Ist dies deaktiviert, legt TyGear diese Ausrüstung nicht automatisch an."
	T.Localization["Automatic equipping and soul-binding for uncommon items which bind when picked up is now enabled."] = "Automatisches Anlegen und Seelenbindung für ungewöhnliche, beim Aufheben gebundene Gegenstände ist jetzt aktiviert."
	T.Localization["Automatic equipping and soul-binding for uncommon items which bind when picked up is now disabled."] = "Automatisches Anlegen und Seelenbindung für ungewöhnliche, beim Aufheben gebundene Gegenstände ist jetzt deaktiviert."

	T.Localization["Automatically equip uncommon upgrades which bind when equipped, and confirm soul-binding.  If this is disabled, TyGear will not auto-equip that gear."] = "Ungewöhnliche, beim Anlegen gebundene Verbesserungen automatisch anlegen und die Seelenbindung bestätigen.  Ist dies deaktiviert, legt TyGear diese Ausrüstung nicht automatisch an."
	T.Localization["Automatic equipping and soul-binding for uncommon items which bind when equipped is now enabled."] = "Automatisches Anlegen und Seelenbindung für ungewöhnliche, beim Anlegen gebundene Gegenstände ist jetzt aktiviert."
	T.Localization["Automatic equipping and soul-binding for uncommon items which bind when equipped is now disabled."] = "Automatisches Anlegen und Seelenbindung für ungewöhnliche, beim Anlegen gebundene Gegenstände ist jetzt deaktiviert."

	T.Localization["Automatically equip rare upgrades which bind when picked up, and confirm soul-binding.  If this is disabled, TyGear will not auto-equip that gear unless it is already soulbound and cannot be traded."] = "Rare, beim Aufheben gebundene Verbesserungen automatisch anlegen und die Seelenbindung bestätigen.  Ist dies deaktiviert, legt TyGear diese Ausrüstung nicht automatisch an, außer sie ist bereits seelengebunden und kann nicht gehandelt werden."
	T.Localization["Automatic equipping and soul-binding for rare items which bind when picked up is now enabled."] = "Automatisches Anlegen und Seelenbindung für rare, beim Aufheben gebundene Gegenstände ist jetzt aktiviert."
	T.Localization["Automatic equipping and soul-binding for rare items which bind when picked up is now disabled."] = "Automatisches Anlegen und Seelenbindung für rare, beim Aufheben gebundene Gegenstände ist jetzt deaktiviert."

	T.Localization["Automatically equip rare upgrades which bind when equipped, and confirm soul-binding.  If this is disabled, TyGear will not auto-equip that gear."] = "Rare, beim Anlegen gebundene Verbesserungen automatisch anlegen und die Seelenbindung bestätigen.  Ist dies deaktiviert, legt TyGear diese Ausrüstung nicht automatisch an."
	T.Localization["Automatic equipping and soul-binding for rare items which bind when equipped is now enabled."] = "Automatisches Anlegen und Seelenbindung für rare, beim Anlegen gebundene Gegenstände ist jetzt aktiviert."
	T.Localization["Automatic equipping and soul-binding for rare items which bind when equipped is now disabled."] = "Automatisches Anlegen und Seelenbindung für rare, beim Anlegen gebundene Gegenstände ist jetzt deaktiviert."

	T.Localization["Automatically equip epic upgrades which bind when picked up, and confirm soul-binding.  If this is disabled, TyGear will not auto-equip that gear unless it is already soulbound and cannot be traded."] = "Epische, beim Aufheben gebundene Verbesserungen automatisch anlegen und die Seelenbindung bestätigen.  Ist dies deaktiviert, legt TyGear diese Ausrüstung nicht automatisch an, außer sie ist bereits seelengebunden und kann nicht gehandelt werden."
	T.Localization["Automatic equipping and soul-binding for epic items which bind when picked up is now enabled."] = "Automatisches Anlegen und Seelenbindung für epische, beim Aufheben gebundene Gegenstände ist jetzt aktiviert."
	T.Localization["Automatic equipping and soul-binding for epic items which bind when picked up is now disabled."] = "Automatisches Anlegen und Seelenbindung für epische, beim Aufheben gebundene Gegenstände ist jetzt deaktiviert."

	T.Localization["Automatically equip epic upgrades which bind when equipped, and confirm soul-binding.  If this is disabled, TyGear will not auto-equip that gear."] = "Epische, beim Anlegen gebundene Verbesserungen automatisch anlegen und die Seelenbindung bestätigen.  Ist dies deaktiviert, legt TyGear diese Ausrüstung nicht automatisch an."
	T.Localization["Automatic equipping and soul-binding for epic items which bind when equipped is now enabled."] = "Automatisches Anlegen und Seelenbindung für epische, beim Anlegen gebundene Gegenstände ist jetzt aktiviert."
	T.Localization["Automatic equipping and soul-binding for epic items which bind when equipped is now disabled."] = "Automatisches Anlegen und Seelenbindung für epische, beim Anlegen gebundene Gegenstände ist jetzt deaktiviert."

	-- option: ScoreInTooltips
	T.Localization["Show TyGear score"] = "TyGear-Wertung anzeigen"
	T.Localization["Show total TyGear item score from internal TyGear stat weights."] = "Die gesamte TyGear-Wertung eines Gegenstands (aus der internen Wertegewichtung) anzeigen."
	T.Localization["Showing score is now enabled."] = "Anzeige der Wertung ist jetzt aktiviert."
	T.Localization["Showing score is now disabled."] = "Anzeige der Wertung ist jetzt deaktiviert."

	-- option: ReasonsInTooltips
	T.Localization["Show won't-equip reasons"] = "Gründe gegen das Anlegen anzeigen"
	T.Localization["Show reasons TyGear won't automatically equip items, except when the score is lower than the equipped item's score."] = "Anzeigen, warum TyGear einen Gegenstand nicht automatisch anlegt – außer wenn die Wertung nur niedriger ist als die des angelegten Gegenstands."
	T.Localization["Showing won't-auto-equip reasons is now enabled."] = "Anzeige der Gründe gegen automatisches Anlegen ist jetzt aktiviert."
	T.Localization["Showing won't-auto-equip reasons is now disabled."] = "Anzeige der Gründe gegen automatisches Anlegen ist jetzt deaktiviert."

	-- option: AlwaysCompareGear
	T.Localization["Always show equipped gear comparison"] = "Vergleich mit angelegter Ausrüstung immer anzeigen"
	T.Localization["Always show equipped gear comparison when viewing gear that's not equipped.  If this is disabled, you can still show the comparison while holding the Shift key."] = "Beim Betrachten nicht angelegter Ausrüstung immer den Vergleich mit der angelegten Ausrüstung anzeigen.  Ist dies deaktiviert, kannst du den Vergleich weiterhin mit gedrückter Umschalttaste anzeigen."
	T.Localization["Always showing equipped gear comparison is now enabled."] = "Vergleich mit angelegter Ausrüstung immer anzeigen ist jetzt aktiviert."
	T.Localization["Always showing equipped gear comparison is now disabled.  You can still show the comparison while holding the Shift key."] = "Vergleich mit angelegter Ausrüstung immer anzeigen ist jetzt deaktiviert.  Mit gedrückter Umschalttaste kannst du ihn weiterhin anzeigen."

	-- option: AlwaysShowScoreComparisons
	T.Localization["Always show score comparisons"] = "Wertungsvergleiche immer anzeigen"
	T.Localization["Always show score comparisons, even when also showing the comparison tooltip.  If this is enabled, only the score for the current item will be shown."] = "Wertungsvergleiche immer im Gegenstands-Tooltip anzeigen, auch wenn zusätzlich der Vergleichs-Tooltip angezeigt wird.  Ist dies aktiviert, wird im Tooltip nur die Wertung des aktuellen Gegenstands angezeigt."
	T.Localization["Always showing score comparisons is now enabled."] = "Wertungsvergleiche immer anzeigen ist jetzt aktiviert."
	T.Localization["Always showing score comparisons is now disabled."] = "Wertungsvergleiche immer anzeigen ist jetzt deaktiviert."

	-- option: ShowBindingHintsInTooltips
	T.Localization["Show key binding hints"] = "Tastaturbelegungs-Hinweise anzeigen"
	T.Localization["When TyGear key bindings are assigned, show a short hint line for keep/ignore, need list, and greed list. Turn this off to hide those lines; the key bindings still work."] = "Wenn TyGear-Tastaturbelegungen zugewiesen sind, eine kurze Hinweiszeile in Gegenstands-Tooltips für Behalten/Ignorieren, Bedarf-Liste und Gier-Liste anzeigen. Schalte dies aus, um diese Zeilen zu verbergen; die Tastaturbelegungen funktionieren weiterhin."
	T.Localization["Showing key binding hints is now enabled."] = "Anzeige der Tastaturbelegungs-Hinweise ist jetzt aktiviert."
	T.Localization["Showing key binding hints is now disabled."] = "Anzeige der Tastaturbelegungs-Hinweise ist jetzt deaktiviert."

	-- option: AutoSellGreys
	T.Localization["Automatically sell greys"] = "Graue Gegenstände automatisch verkaufen"
	T.Localization["Automatically sell all grey items when interacting with a vendor.  Hold Shift while opening the vendor to skip selling that time.\n\nTyGear keeps greys it would equip as upgrades, quest items, greys the current vendor accepts as payment, greys vendors refuse to buy, and item IDs on the ignore list or the keep list.  It stops selling when the vendor doesn't buy items or you can't hold more gold.\n\nItems TyGear would sell are marked as junk for bag addons such as Baganator (choose TyGear as the junk source there) and for the default bags."] = "Beim Ansprechen eines Händlers automatisch alle grauen Gegenstände verkaufen.  Halte beim Öffnen des Händlers die Umschalttaste gedrückt, um das Verkaufen dieses Mal auszulassen.\n\nTyGear behält graue Gegenstände, die es als Verbesserung anlegen würde, Questgegenstände, graue Gegenstände, die der aktuelle Händler als Bezahlung annimmt, graue Gegenstände, die Händler nicht ankaufen, und Gegenstands-IDs auf der Ignorieren-Liste oder der Behalten-Liste.  Es hört auf zu verkaufen, wenn der Händler nichts ankauft oder du kein weiteres Gold tragen kannst.\n\nGegenstände, die TyGear verkaufen würde, werden für Taschen-Addons wie Baganator als Plunder markiert (wähle dort TyGear als Plunder-Quelle) und auch in den Standardtaschen."
	T.Localization["Automatic selling of grey items is now enabled."] = "Automatisches Verkaufen grauer Gegenstände ist jetzt aktiviert."
	T.Localization["Automatic selling of grey items is now disabled."] = "Automatisches Verkaufen grauer Gegenstände ist jetzt deaktiviert."
	T.Localization["Keep"] = "Behalten"
	T.Localization["Keep List"] = "Behalten-Liste"
	T.Localization["Kept items"] = "Behaltene Gegenstände"
	T.Localization["No items are on the keep list."] = "Keine Gegenstände auf der Behalten-Liste."
	T.Localization["Uncheck to remove this item from the keep list."] = "Haken entfernen, um diesen Gegenstand von der Behalten-Liste zu nehmen."
	T.Localization["Greys and common items listed here are not sold. They can still fill an empty gear slot, but they are not treated as upgrades over gear you already wear. Common selling only covers weapons and armor, so non-gear common items do not need to be listed. Profession weapons that exist on WoW Forever, such as Skinning Knife, Mining Pick, Blacksmith Hammer, and Arclight Spanner, are always kept and do not need to be listed. Every fishing pole is kept even if it is not listed here."] = "Hier aufgeführte graue und gewöhnliche Gegenstände werden nicht verkauft. Sie können weiterhin einen leeren Ausrüstungsplatz füllen, gelten aber nicht als Verbesserung gegenüber bereits getragener Ausrüstung. Gewöhnliches Verkaufen betrifft nur Waffen und Rüstung, daher müssen gewöhnliche Gegenstände ohne Ausrüstung nicht aufgeführt werden. Berufswaffen, die es auf WoW Forever gibt, wie Kürschnermesser, Spitzhacke, Schmiedehammer und Arclight-Schraubenschlüssel, werden immer behalten und müssen nicht aufgeführt werden. Jede Angelrute wird behalten, auch wenn sie hier nicht aufgeführt ist."
	T.Localization["Item names or IDs separated by commas.  Greys and common items listed here are not sold. They can still fill an empty gear slot, but they are not treated as upgrades over gear you already wear.\n\nCommon selling only covers weapons and armor, so non-gear common items do not need to be listed. Profession weapons such as Skinning Knife, Mining Pick, Blacksmith Hammer, Arclight Spanner, and Herbalist's Spade are always kept and do not need to be listed. Every fishing pole is kept even if it is not listed here.\n\nShift-click an item while this box has focus to add it, or assign \"Toggle hovered item on ignore list\" in Key Bindings and press it while hovering an item. New items are added near the top of the list."] = "Gegenstandsnamen oder -IDs, durch Kommas getrennt.  Hier aufgeführte graue und gewöhnliche Gegenstände werden nicht verkauft. Sie können weiterhin einen leeren Ausrüstungsplatz füllen, gelten aber nicht als Verbesserung gegenüber bereits getragener Ausrüstung.\n\nGewöhnliches Verkaufen betrifft nur Waffen und Rüstung, daher müssen gewöhnliche Gegenstände ohne Ausrüstung nicht aufgeführt werden. Berufswaffen wie Kürschnermesser, Spitzhacke, Schmiedehammer, Arclight-Schraubenschlüssel und Kräuterkundeschaufel werden immer behalten und müssen nicht aufgeführt werden. Jede Angelrute wird behalten, auch wenn sie hier nicht aufgeführt ist.\n\nKlicke mit gedrückter Umschalttaste auf einen Gegenstand, während dieses Feld den Fokus hat, um ihn hinzuzufügen, oder weise unter Tastaturbelegung \"Toggle hovered item on ignore list\" eine Taste zu und drücke sie, während du über einem Gegenstand schwebst. Neue Gegenstände werden oben in der Liste eingefügt."
	T.Localization["Included with TyGear's default keep list."] = "Teil von TyGears Standard-Behalten-Liste."
	T.Localization["Item names or IDs separated by commas. Shift-click an item while this box has focus to add it, or assign \"Toggle hovered item on ignore list\" in Key Bindings and press it while hovering an item. That keeps the item from being sold; it can still fill an empty gear slot. New items are added near the top of the list."] = "Gegenstandsnamen oder -IDs, durch Kommas getrennt. Umschalt-Klick auf einen Gegenstand fügt ihn hinzu, solange dieses Feld den Fokus hat, oder weise unter Tastaturbelegung \"Toggle hovered item on ignore list\" eine Taste zu und drücke sie, während du über einem Gegenstand schwebst. Das behält den Gegenstand vor dem Verkauf; er kann weiterhin einen leeren Ausrüstungsplatz füllen. Neue Gegenstände werden oben in der Liste eingefügt."
	T.Localization["Toggle hovered item on keep list"] = "Gegenstand unter dem Mauszeiger auf Behalten-Liste umschalten"
	T.Localization["Toggle hovered item on ignore list"] = "Gegenstand unter dem Mauszeiger auf Ignorieren-Liste umschalten"
	T.Localization["Hover an item, then press this key to keep it and skip evaluation."] = "Bewege den Mauszeiger über einen Gegenstand und drücke diese Taste, um ihn zu behalten und nicht zu bewerten."
	T.Localization["Added %s to the ignore list. It will be kept and not evaluated."] = "%s zur Ignorieren-Liste hinzugefügt. Wird behalten und nicht bewertet."
	T.Localization["keep and ignore"] = "behalten und ignorieren"
	T.Localization["Item IDs separated by commas. Shift-click an item while this box has focus to add it, or assign \"Toggle hovered item on ignore list\" in Key Bindings and press it while hovering an item. That keeps the item and skips evaluation."] = "Gegenstands-IDs, durch Kommas getrennt. Umschalt-Klick auf einen Gegenstand fügt ihn hinzu, solange dieses Feld den Fokus hat, oder weise unter Tastaturbelegung \"Toggle hovered item on ignore list\" eine Taste zu und drücke sie, während du über einem Gegenstand schwebst. Das behält den Gegenstand und lässt die Bewertung aus."
	T.Localization["Hover an item, then press this key to toggle it on the keep list."] = "Bewege den Mauszeiger über einen Gegenstand und drücke diese Taste, um ihn auf der Behalten-Liste umzuschalten."
	T.Localization["Hover an item, then press this key to toggle it on the ignore list."] = "Bewege den Mauszeiger über einen Gegenstand und drücke diese Taste, um ihn auf der Ignorieren-Liste umzuschalten."
	T.Localization["Only armor and weapons can be added to the ignore list."] = "Nur Rüstung und Waffen können zur Ignorieren-Liste hinzugefügt werden."
	T.Localization["Added %s to the keep list."] = "%s zur Behalten-Liste hinzugefügt."
	T.Localization["Removed %s from the keep list."] = "%s von der Behalten-Liste entfernt."
	T.Localization["Added %s to the ignore list."] = "%s zur Ignorieren-Liste hinzugefügt."
	T.Localization["Removed %s from the ignore list."] = "%s von der Ignorieren-Liste entfernt."
	T.Localization["keep list"] = "Behalten-Liste"
	T.Localization["need list"] = "Bedarf-Liste"
	T.Localization["greed list"] = "Gier-Liste"
	T.Localization["ignore list"] = "Ignorieren-Liste"
	T.Localization["Need List"] = "Bedarf-Liste"
	T.Localization["Greed List"] = "Gier-Liste"
	T.Localization["Toggle hovered item on need list"] = "Gegenstand unter dem Mauszeiger auf Bedarf-Liste umschalten"
	T.Localization["Toggle hovered item on greed list"] = "Gegenstand unter dem Mauszeiger auf Gier-Liste umschalten"
	T.Localization["Hover an item, then press this key to toggle it on the need list."] = "Bewege den Mauszeiger über einen Gegenstand und drücke diese Taste, um ihn auf der Bedarf-Liste umzuschalten."
	T.Localization["Hover an item, then press this key to toggle it on the greed list."] = "Bewege den Mauszeiger über einen Gegenstand und drücke diese Taste, um ihn auf der Gier-Liste umzuschalten."
	T.Localization["Added %s to the need list."] = "%s zur Bedarf-Liste hinzugefügt."
	T.Localization["Removed %s from the need list."] = "%s von der Bedarf-Liste entfernt."
	T.Localization["Added %s to the greed list."] = "%s zur Gier-Liste hinzugefügt."
	T.Localization["Removed %s from the greed list."] = "%s von der Gier-Liste entfernt."
	T.Localization["Needed items"] = "Benötigte Gegenstände"
	T.Localization["Greeded items"] = "Gier-Gegenstände"
	T.Localization["No items are on the need list."] = "Keine Gegenstände auf der Bedarf-Liste."
	T.Localization["No items are on the greed list."] = "Keine Gegenstände auf der Gier-Liste."
	T.Localization["Uncheck to remove this item from the need list."] = "Haken entfernen, um diesen Gegenstand von der Bedarf-Liste zu nehmen."
	T.Localization["Uncheck to remove this item from the greed list."] = "Haken entfernen, um diesen Gegenstand von der Gier-Liste zu nehmen."
	T.Localization["Items listed here are always rolled NEED when they appear as group loot, even if they are not gear upgrades. Useful for crafting uncommons you keep needing in a dungeon. Mounts, crafting patterns, and ignored items are still skipped."] = "Hier aufgeführte Gegenstände werden bei Gruppenbeute immer mit BEDARF gewürfelt, auch wenn sie keine Ausrüstungsverbesserung sind. Nützlich für Handwerks-Ungewöhnliche, die du in einem Dungeon immer brauchst. Reittiere, Handwerksrezepte und ignorierte Gegenstände werden weiterhin übersprungen."
	T.Localization["Items listed here are always rolled GREED when they appear as group loot, even if TyGear would otherwise NEED them as upgrades. Useful when you want a drop for the auction house or an alt instead of needing it. Mounts, crafting patterns, and ignored items are still skipped. The Need List wins if an item is on both lists."] = "Hier aufgeführte Gegenstände werden bei Gruppenbeute immer mit GIER gewürfelt, auch wenn TyGear sie sonst als Verbesserung mit BEDARF würfeln würde. Nützlich, wenn du einen Drop fürs Auktionshaus oder einen Alt willst statt ihn zu brauchen. Reittiere, Handwerksrezepte und ignorierte Gegenstände werden weiterhin übersprungen. Die Bedarf-Liste hat Vorrang, wenn ein Gegenstand auf beiden Listen steht."
	T.Localization["Item names or IDs separated by commas. Shift-click an item while this box has focus to add it, or assign \"Toggle hovered item on need list\" in Key Bindings and press it while hovering an item. New items are added near the top of the list."] = "Gegenstandsnamen oder -IDs, durch Kommas getrennt. Umschalt-Klick auf einen Gegenstand fügt ihn hinzu, solange dieses Feld den Fokus hat, oder weise unter Tastaturbelegung \"Toggle hovered item on need list\" eine Taste zu und drücke sie, während du über einem Gegenstand schwebst. Neue Gegenstände werden oben in der Liste eingefügt."
	T.Localization["Item names or IDs separated by commas. Shift-click an item while this box has focus to add it, or assign \"Toggle hovered item on greed list\" in Key Bindings and press it while hovering an item. New items are added near the top of the list."] = "Gegenstandsnamen oder -IDs, durch Kommas getrennt. Umschalt-Klick auf einen Gegenstand fügt ihn hinzu, solange dieses Feld den Fokus hat, oder weise unter Tastaturbelegung \"Toggle hovered item on greed list\" eine Taste zu und drücke sie, während du über einem Gegenstand schwebst. Neue Gegenstände werden oben in der Liste eingefügt."
	T.Localization["Item names or IDs separated by commas. Items listed here are always rolled NEED when they appear as group loot, even if they are not gear upgrades. Useful for crafting uncommons you keep needing in a dungeon.\n\nShift-click an item while this box has focus to add it, or assign \"Toggle hovered item on need list\" in Key Bindings and press it while hovering an item. New items are added near the top of the list."] = "Gegenstandsnamen oder -IDs, durch Kommas getrennt. Hier aufgeführte Gegenstände werden bei Gruppenbeute immer mit BEDARF gewürfelt, auch wenn sie keine Ausrüstungsverbesserung sind. Nützlich für Handwerks-Ungewöhnliche, die du in einem Dungeon immer brauchst.\n\nUmschalt-Klick auf einen Gegenstand fügt ihn hinzu, solange dieses Feld den Fokus hat, oder weise unter Tastaturbelegung \"Toggle hovered item on need list\" eine Taste zu und drücke sie, während du über einem Gegenstand schwebst. Neue Gegenstände werden oben in der Liste eingefügt."
	T.Localization["Item names or IDs separated by commas. Items listed here are always rolled GREED when they appear as group loot, even if TyGear would otherwise NEED them as upgrades. Useful when you want a drop for the auction house or an alt instead of needing it.\n\nShift-click an item while this box has focus to add it, or assign \"Toggle hovered item on greed list\" in Key Bindings and press it while hovering an item. New items are added near the top of the list. The Need List wins if an item is on both lists."] = "Gegenstandsnamen oder -IDs, durch Kommas getrennt. Hier aufgeführte Gegenstände werden bei Gruppenbeute immer mit GIER gewürfelt, auch wenn TyGear sie sonst als Verbesserung mit BEDARF würfeln würde. Nützlich, wenn du einen Drop fürs Auktionshaus oder einen Alt willst statt ihn zu brauchen.\n\nUmschalt-Klick auf einen Gegenstand fügt ihn hinzu, solange dieses Feld den Fokus hat, oder weise unter Tastaturbelegung \"Toggle hovered item on greed list\" eine Taste zu und drücke sie, während du über einem Gegenstand schwebst. Neue Gegenstände werden oben in der Liste eingefügt. Die Bedarf-Liste hat Vorrang, wenn ein Gegenstand auf beiden Listen steht."

	-- option: KeepKeeperTahultPetItems
	T.Localization["Keep greys needed for Keeper Ta'hult's pets"] = "Graue Gegenstände für Hüter Ta'hults Haustiere behalten"
	T.Localization["Don't sell the grey items that Keeper Ta'hult in Oribos takes as payment for the Baubleworm pets."] = "Die grauen Gegenstände nicht verkaufen, die Hüter Ta'hult in Oribos als Bezahlung für die Glitzerwurm-Haustiere annimmt."
	T.Localization["Keeping greys needed for Keeper Ta'hult's pets is now enabled."] = "Behalten grauer Gegenstände für Hüter Ta'hults Haustiere ist jetzt aktiviert."
	T.Localization["Keeping greys needed for Keeper Ta'hult's pets is now disabled."] = "Behalten grauer Gegenstände für Hüter Ta'hults Haustiere ist jetzt deaktiviert."

	-- option: KeepUnboundGreyGear
	T.Localization["Keep unbound grey gear"] = "Ungebundene graue Ausrüstung behalten"
	T.Localization["Don't sell grey weapons and armor which aren't soulbound, for example to sell them on the auction house instead."] = "Graue Waffen und Rüstungen, die nicht seelengebunden sind, nicht verkaufen, zum Beispiel um sie stattdessen im Auktionshaus zu verkaufen."
	T.Localization["Keeping unbound grey gear is now enabled."] = "Behalten ungebundener grauer Ausrüstung ist jetzt aktiviert."
	T.Localization["Keeping unbound grey gear is now disabled."] = "Behalten ungebundener grauer Ausrüstung ist jetzt deaktiviert."

	-- option: WhiteGearSellMode
	T.Localization["Common gear sell"] = "Gewöhnliche Ausrüstung verkaufen"
	T.Localization["Don't sell"] = "Nicht verkaufen"
	T.Localization["Unsuitable only"] = "Nur ungeeignete"
	T.Localization["All common gear"] = "Alle gewöhnliche Ausrüstung"
	T.Localization["Only sells common gear (weapons and armor). Choose Don't sell, Unsuitable only (common weapons and armor your class can't equip), or All common gear (including pieces you can equip).  Other common items such as trade goods and enchanting rods are never sold.  Hold Shift while opening the vendor to skip selling that time.\n\nTyGear keeps quest items, items the current vendor accepts as payment, items it would equip as upgrades, tabards, the ignore list, and the keep list.  Fishing poles and profession equipment are always kept.  A level requirement alone does not count as unsuitable, since you will be able to wear the item later.  It stops selling when the vendor doesn't buy items or you can't hold more gold.\n\nItems TyGear would sell are marked as junk for bag addons such as Baganator (choose TyGear as the junk source there) and for the default bags."] = "Verkauft nur gewöhnliche Ausrüstung (Waffen und Rüstung). Wähle Nicht verkaufen, Nur ungeeignete (gewöhnliche Waffen und Rüstungen, die deine Klasse nicht anlegen kann) oder Alle gewöhnliche Ausrüstung (auch Stücke, die du anlegen kannst).  Andere gewöhnliche Gegenstände wie Handelswaren und Verzauberungsruten werden nie verkauft.  Halte beim Öffnen des Händlers die Umschalttaste gedrückt, um das Verkaufen dieses Mal auszulassen.\n\nTyGear behält Questgegenstände, Gegenstände, die der aktuelle Händler als Bezahlung annimmt, Gegenstände, die es als Verbesserung anlegen würde, Wappenröcke, die Ignorieren-Liste und die Behalten-Liste.  Angelruten und Berufsausrüstung werden immer behalten.  Eine reine Stufenanforderung gilt nicht als ungeeignet, weil du den Gegenstand später anlegen kannst.  Es hört auf zu verkaufen, wenn der Händler nichts ankauft oder du kein weiteres Gold tragen kannst.\n\nGegenstände, die TyGear verkaufen würde, werden für Taschen-Addons wie Baganator als Plunder markiert (wähle dort TyGear als Plunder-Quelle) und auch in den Standardtaschen."

	-- option: Override
	T.Localization["Override specialization"] = "Spezialisierung überschreiben"
	T.Localization["Active specialization"] = "Aktive Spezialisierung"
	T.Localization["Active specialization: "] = "Aktive Spezialisierung: "
	T.Localization["The talent tree with the most points. TyGear uses this unless Override specialization is on. With no points spent, this is None, the general profile."] = "Der Talentbaum mit den meisten Punkten. TyGear nutzt ihn, solange Spezialisierung überschreiben aus ist. Ohne verteilte Punkte ist das None, das allgemeine Profil."
	T.Localization["No talent points spent, so TyGear uses the general class profile.  Spend points in a talent tree, or enable \"Override specialization\", to use a healer, tank, or focused damage profile."] = "Keine Talentpunkte verteilt, daher nutzt TyGear das allgemeine Klassenprofil. Verteile Punkte in einem Talentbaum oder aktiviere \"Spezialisierung überschreiben\", um ein Heiler-, Tank- oder Schadensprofil zu verwenden."
	T.Localization["Override specialization with the specialization chosen in this dropdown.  If this is enabled, TyGear will evaluate gear by multiplying stats by the stat weights for the chosen specialization instead of the spec detected automatically.  This choice is saved for this character, so alts keep their own spec."] = "Die Spezialisierung durch die in dieser Auswahlliste gewählte ersetzen.  Ist dies aktiviert, bewertet TyGear Ausrüstung mit der Wertegewichtung der gewählten Spezialisierung statt der automatisch erkannten.  Diese Auswahl wird für diesen Charakter gespeichert, damit Nebencharaktere ihre eigene Spezialisierung behalten."
	T.Localization["Specialization overriding is now enabled.  TyGear will use the specialization selected in the dropdown for evaluating gear."] = "Überschreiben der Spezialisierung ist jetzt aktiviert.  TyGear bewertet Ausrüstung mit der in der Auswahlliste gewählten Spezialisierung."
	T.Localization["Specialization overriding is now disabled.  TyGear will use your class and its detected specialization for evaluating gear.  Type \"/tg spec\" to check what specialization TyGear detects for your character."] = "Überschreiben der Spezialisierung ist jetzt deaktiviert.  TyGear bewertet Ausrüstung mit deiner Klasse und der erkannten Spezialisierung.  Mit \"/tg spec\" siehst du, welche Spezialisierung TyGear für deinen Charakter erkennt."

	-- option: StatWeightSystem
	T.Localization["Stat weights"] = "Wertegewichtung"
	T.Localization["Stat weight system"] = "Wertegewichtungssystem"
	T.Localization["MythicSim"] = "MythicSim"
	T.Localization["Pawn"] = "Pawn"
	T.Localization["Pawn (not loaded)"] = "Pawn (nicht geladen)"
	T.Localization["Pawn is not installed."] = "Pawn ist nicht installiert."
	T.Localization["Forever Leveling BiS"] = "Forever Leveling BiS"
	T.Localization["Forever Leveling BiS (not loaded)"] = "Forever Leveling BiS (nicht geladen)"
	T.Localization["Forever Leveling BiS is not installed."] = "Forever Leveling BiS ist nicht installiert."
	T.Localization["Choose which stat weight system TyGear uses to score gear.\n\nMythicSim (default): EP weights from mythicsim.com for WoW Forever specs. Healers and specs MythicSim does not publish still use TyGear's built-in profiles, then fall back to Pawn when those are missing and Pawn is installed.\n\nPawn: use a Pawn scale when Pawn is installed. TyGear looks for a scale named \"[class]: [spec]\" (example \"Paladin: Retribution\"); with \"Override specialization\" enabled, that class and spec are used instead. Visible Pawn scales are preferred. When Pawn is not loaded, that choice appears faded and cannot be selected, and Override Pawn scale stays hidden.\n\nForever Leveling BiS: use stat weights from the Forever Leveling BiS addon API (GetWeights only). TyGear still scores and equips with its own logic. When Forever Leveling BiS is not loaded, that choice appears faded and cannot be selected.\n\nPersonal Stat Weights: the numbers you enter on the Personal Stat Weights tab, for each spec of your class. Tooltips call that score \"TyGear: Personal score:\"."] = "Wähle, welches Wertegewichtungssystem TyGear zur Bewertung von Ausrüstung verwendet.\n\nMythicSim (Standard): EP-Gewichte von mythicsim.com für WoW-Forever-Spezialisierungen. Heiler und Spezialisierungen ohne MythicSim-Daten nutzen weiterhin die eingebauten Profile und fallen auf Pawn zurück, wenn diese fehlen und Pawn installiert ist.\n\nPawn: eine Pawn-Skala verwenden, wenn Pawn installiert ist. TyGear sucht eine Skala namens \"[Klasse]: [Spezialisierung]\" (z. B. \"Paladin: Retribution\"); bei aktiviertem \"Spezialisierung überschreiben\" gelten diese Klasse und Spezialisierung. Sichtbare Pawn-Skalen haben Vorrang. Ist Pawn nicht geladen, erscheint diese Wahl ausgegraut und ist nicht wählbar, und \"Pawn-Skala überschreiben\" bleibt ausgeblendet.\n\nForever Leveling BiS: Wertegewichte aus der Forever-Leveling-BiS-Addon-API (nur GetWeights). TyGear bewertet und rüstet weiterhin mit eigener Logik. Ist Forever Leveling BiS nicht geladen, erscheint diese Wahl ausgegraut und ist nicht wählbar.\n\nPersönliche Wertegewichtung: die Zahlen, die du im Reiter Persönliche Wertegewichtung für jede Spezialisierung deiner Klasse einträgst. Tooltips nennen diese Bewertung \"TyGear: Personal score:\"."
	T.Localization["Using Pawn for evaluating gear upgrades is now enabled."] = "Bewertung von Verbesserungen mit Pawn ist jetzt aktiviert."
	T.Localization["Using Forever Leveling BiS for evaluating gear upgrades is now enabled."] = "Bewertung von Verbesserungen mit Forever Leveling BiS ist jetzt aktiviert."
	T.Localization["Using MythicSim for evaluating gear upgrades is now enabled."] = "Bewertung von Verbesserungen mit MythicSim ist jetzt aktiviert."
	T.Localization["Using Personal Stat Weights for evaluating gear upgrades is now enabled."] = "Bewertung von Verbesserungen mit persönlicher Wertegewichtung ist jetzt aktiviert."
	T.Localization["Personal Stat Weights"] = "Persönliche Wertegewichtung"
	T.Localization["Import"] = "Importieren"
	T.Localization["Export"] = "Exportieren"
	T.Localization["Import and export"] = "Import und Export"
	T.Localization["Exported personal stat weights. The box lists only weights that differ from MythicSim."] = "Persönliche Wertegewichtung exportiert. Das Feld enthält nur Werte, die von MythicSim abweichen."
	T.Localization["Imported personal stat weights."] = "Persönliche Wertegewichtung importiert."
	T.Localization["Reset to default"] = "Auf Standard zurücksetzen"
	T.Localization["Starting weights"] = "Startgewichte"
	T.Localization["Reset to starting weights"] = "Auf Startgewichte zurücksetzen"
	T.Localization["Reset personal stat weights to %s."] = "Persönliche Wertegewichtung auf %s zurückgesetzt."
	T.Localization["Replace every spec on this tab with its MythicSim weights. Specs MythicSim does not publish go back to TyGear's built-in profile."] = "Setzt jede Spezialisierung in diesem Reiter auf ihre MythicSim-Werte zurück. Spezialisierungen ohne MythicSim-Daten nutzen wieder das eingebaute Profil."
	T.Localization["Replace every spec on this tab with the starting weights selected above. MythicSim is used for a spec that source does not cover, and for Pawn or Forever Leveling BiS when that addon is not loaded."] = "Setzt jede Spezialisierung in diesem Reiter auf die oben gewählten Startgewichte zurück. MythicSim wird genutzt, wenn die Quelle eine Spezialisierung nicht abdeckt oder Pawn bzw. Forever Leveling BiS nicht geladen ist."
	T.Localization["Choosing a source fills the boxes below. Reset does that again after you change the numbers.\n\nMythicSim: weights from mythicsim.com. Specs it does not publish use TyGear's built-in profile.\n\nPawn: each spec is filled from a Pawn scale named like \"Class: Spec\" (example \"Paladin: Retribution\"). Specs with no matching scale use MythicSim. Weapon type (2H, dual wield, and so on) still comes from MythicSim.\n\nForever Leveling BiS: weights from that addon's GetWeights for each spec. Weapon swing weights are kept for scoring and are not listed in the stat boxes."] = "Die Wahl einer Quelle füllt die Felder darunter. Zurücksetzen macht das erneut, nachdem du Zahlen geändert hast.\n\nMythicSim: Gewichte von mythicsim.com. Spezialisierungen ohne MythicSim-Daten nutzen das eingebaute Profil.\n\nPawn: jede Spezialisierung wird aus einer Pawn-Skala im Format \"Klasse: Spezialisierung\" gefüllt (z. B. \"Paladin: Retribution\"). Ohne passende Skala gilt MythicSim. Die Waffenart (2H, beidhändig und so weiter) kommt weiterhin von MythicSim.\n\nForever Leveling BiS: Gewichte aus GetWeights dieses Addons für jede Spezialisierung. Waffenschlag-Gewichte bleiben für die Bewertung erhalten und stehen nicht in den Wertefeldern."
	T.Localization["Choose the starting weights below. That fills every spec on this tab. Reset does the same again after you edit the numbers. Specs the chosen source does not cover use MythicSim, or TyGear's built-in profile when MythicSim has no row. Change any number to make it yours. 0 means that stat adds nothing to the score. On WoW Forever, Hit and Spell Hit share the higher weight, and Crit and Spell Crit do the same. None is the general profile, used when no talent tree has points and Override specialization is off.\n\nWhen Stat weight system is Personal Stat Weights, item tooltips show TyGear: Personal score:"] = "Wähle unten die Startgewichte. Das füllt jede Spezialisierung in diesem Reiter. Zurücksetzen macht das erneut, nachdem du die Zahlen geändert hast. Spezialisierungen, die die Quelle nicht abdeckt, nutzen MythicSim oder das eingebaute Profil, wenn MythicSim keine Zeile hat. Ändere eine Zahl, um sie zu deiner zu machen. 0 bedeutet, dass der Wert nichts zur Bewertung beiträgt. Auf WoW Forever teilen sich Treffer und Zaubertreffer das höhere Gewicht, und Kritisch und Zauberkritisch ebenso. None ist das allgemeine Profil, wenn kein Talentbaum Punkte hat und Spezialisierung überschreiben aus ist.\n\nWenn das Wertegewichtungssystem auf Persönliche Wertegewichtung steht, zeigen Gegenstands-Tooltips TyGear: Personal score:"
	T.Localization["Reset personal stat weights to MythicSim."] = "Persönliche Wertegewichtung auf MythicSim zurückgesetzt."
	T.Localization["Those changes were applied on top of the current MythicSim weights. The MythicSim baseline in that string is older."] = "Diese Änderungen wurden auf die aktuellen MythicSim-Werte gelegt. Die MythicSim-Basis in diesem Text ist älter."

	-- option: OverridePawnScale
	T.Localization["Override Pawn scale"] = "Pawn-Skala überschreiben"
	T.Localization["Override the Pawn scale that would normally be automatically detected in \"[class]: [spec]\" format with the Pawn scale chosen in this dropdown.\n\nOnly shown when the stat weight system is set to Pawn."] = "Die normalerweise im Format \"[Klasse]: [Spezialisierung]\" automatisch erkannte Pawn-Skala durch die in dieser Auswahlliste gewählte ersetzen.\n\nWird nur angezeigt, wenn das Wertegewichtungssystem auf Pawn steht."
	T.Localization["Overriding Pawn scale with the selected scale is now enabled."] = "Überschreiben der Pawn-Skala mit der gewählten Skala ist jetzt aktiviert."
	T.Localization["Overriding Pawn scale with the selected scale is now disabled."] = "Überschreiben der Pawn-Skala mit der gewählten Skala ist jetzt deaktiviert."

	-- option: LockedGearSlots
	T.Localization["Locked gear slots"] = "Gesperrte Ausrüstungsplätze"
	T.Localization["Checked slots are left alone: TyGear will not remove or equip items there. Scores are still evaluated for all slots."] = "Markierte Plätze bleiben unangetastet: TyGear legt dort nichts ab oder an. Bewertungen werden weiterhin für alle Plätze berechnet."

	-- tab: Ignore
	T.Localization["Ignore"] = "Ignorieren"
	T.Localization["Gear slots"] = "Ausrüstungsplätze"
	T.Localization["Ignored slots are left out of rolling, scoring, and equipping."] = "Ignorierte Plätze werden beim Würfeln, Bewerten und Anlegen ausgelassen."
	T.Localization["Equipped items"] = "Angelegte Gegenstände"
	T.Localization["Check an equipped item to leave that item out of selling, rolling, scoring, and equipping."] = "Markiere einen angelegten Gegenstand, damit er beim Verkaufen, Würfeln, Bewerten und Anlegen ausgelassen wird."
	T.Localization["Nothing is equipped."] = "Nichts ist angelegt."
	T.Localization["Item IDs"] = "Gegenstands-IDs"
	T.Localization["Item names or IDs separated by commas. Items on this list are kept and not evaluated. Shift-click an item while this box is focused to add it, or assign \"Toggle hovered item on ignore list\" in Key Bindings and press it while hovering an item. New items are added near the top of the list."] = "Gegenstandsnamen oder -IDs, durch Kommas getrennt. Gegenstände auf dieser Liste werden behalten und nicht bewertet. Umschalt-Klick auf einen Gegenstand fügt ihn hinzu, solange dieses Feld den Fokus hat, oder weise unter Tastaturbelegung \"Toggle hovered item on ignore list\" eine Taste zu und drücke sie, während du über einem Gegenstand schwebst. Neue Gegenstände werden oben in der Liste eingefügt."
	T.Localization["Ignored List"] = "Ignorier-Liste"
	T.Localization["Disclaimer: items TyGear cannot score (for example a 4% chance for Fear to miss) are listed below without checkboxes and stay ignored automatically. Gear that also has a scored stat stays in normal evaluation. Use Add ignored items above for anything else you want ignored; those appear at the top with checkboxes."] = "Hinweis: Gegenstände, die TyGear nicht bewerten kann (etwa 4% Chance, dass Furcht verfehlt), stehen unten ohne Häkchen und bleiben automatisch ignoriert. Ausrüstung mit einem zusätzlich bewertbaren Wert bleibt in der normalen Bewertung. Nutze oben \"Ignorierte Gegenstände hinzufügen\" für alles andere; diese erscheinen oben mit Häkchen."
	T.Localization["Add items"] = "Gegenstände hinzufügen"
	T.Localization["Add ignored items"] = "Ignorierte Gegenstände hinzufügen"
	T.Localization["Ignored items"] = "Ignorierte Gegenstände"
	T.Localization["No items are on the ignored list."] = "Keine Gegenstände auf der Ignorier-Liste."
	T.Localization["TyGear cannot score this item, so it stays ignored."] = "TyGear kann diesen Gegenstand nicht bewerten, daher bleibt er ignoriert."
	T.Localization["Uncheck to remove this item from the ignored list."] = "Haken entfernen, um diesen Gegenstand von der Ignorier-Liste zu nehmen."
	T.Localization["ignored"] = "ignoriert"
	T.Localization["every slot this item can use is ignored"] = "jeder Platz, den dieser Gegenstand nutzen kann, ist ignoriert"

	-- option: DebugInfoInTooltips
	T.Localization["Show debug info (%swarning%s: laggy!)"] = "Debug-Infos anzeigen (%sWarnung%s: verursacht Ruckler!)"
	T.Localization["This is a test mode to show debug info, such as the real roll outcome if the item viewed dropped as a loot roll.  This is to help the developers find and fix bugs in TyGear.  You can use it to help too and report issues.\n\n%sWarning%s: laggy!"] = "Ein Testmodus, der Debug-Infos in Tooltips anzeigt, etwa wie TyGear würfeln würde, wenn der betrachtete Gegenstand als Beutewurf fiele.  Er hilft den Entwicklern, Fehler in TyGear zu finden und zu beheben.  Du kannst damit ebenfalls helfen und Probleme melden.\n\n%sWarnung%s: verursacht Ruckler!"
	T.Localization["Debug info is now enabled. Info such as whether TyGear would \"%sNEED%s\" or \"%sGREED%s\" on an item will be shown.  (%swarning%s: laggy!)"] = "Debug-Infos sind jetzt aktiviert.  Es wird z. B. angezeigt, ob TyGear \"%sBEDARF%s\" oder \"%sGIER%s\" würfeln würde.  (%sWarnung%s: verursacht Ruckler!)"
	T.Localization["Debug info is now disabled."] = "Debug-Infos sind jetzt deaktiviert."

	-- option: AllowedVerbosity
	T.Localization["Chat verbosity"] = "Chat-Ausführlichkeit"
	T.Localization["How much TyGear prints in chat.  0 (errors) prints only problems.  1 (info) also prints equip and roll decisions.  2 (details) adds spec changes and extra detail.  3 (debug) prints everything, including a line for every setting change."] = "Wie viel TyGear im Chat ausgibt.  0 (Fehler) zeigt nur Probleme.  1 (Info) zeigt zusätzlich Anlege- und Würfelentscheidungen.  2 (Details) ergänzt Spezialisierungswechsel und weitere Einzelheiten.  3 (Debug) gibt alles aus, auch eine Zeile bei jeder Einstellungsänderung."
	T.Localization["0: errors"] = "0: Fehler"
	T.Localization["1: info"] = "1: Info"
	T.Localization["2: details"] = "2: Details"
	T.Localization["3: debug"] = "3: Debug"
end
