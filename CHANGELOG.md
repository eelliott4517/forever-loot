# Changelog

## 2.0.1

- **For You's dungeons open on their own**, so the gear and quests for each show straight away. Close one and it stays closed while you're logged in.

## 2.0.0

- **Five tabs instead of seven: For You, Instances, Gear, Professions and Wishlist.**
- **For You** is the new first page. It lists the dungeons for your level, split into At your level, Next (the next 8 levels), Later, and Raids from level 50. Each dungeon shows the gear there for your class and spec (green or better, not outgrown), your wishlist items there (listed first), the quests you can work on with the next step for each, and a line to its page. Click an item to see it on its boss, or a quest to see how to get it.
- **Instances** puts dungeons and raids in one list, each under its heading. A row counts the quests you can do there. Each page now has everything for that place:
  - its bosses
  - its quests, with the same details the Quests tab gave (where each starts, the quests before it, the pin, the rewards)
  - **Item sets**: the sets with pieces there, how many, and the pieces
- Searches on Instances find quests by name, giver or zone, with the matching rewards under each quest.
- **Gear** holds PvP and Item sets, each under its heading. Sets have their chest piece's icon in the list.
- The Quests tab's pages moved: an instance's quests are on its page, and "Quests you can do" is now For You. The class icons in the quest list are gone.
- `/fl you` opens For You, `/fl instances` and `/fl gear` their tabs. `/fl dungeons`, `/fl raids`, `/fl sets` and `/fl pvp` still open their part, and `/fl quests` opens For You.
- A character saved on an old tab reopens on the tab that took it over.
- Fixed: Forever's own Horde quests showed for Alliance characters (and the other way around) in quest lists and searches.

## 1.17.0

- **Dungeon wings have pages of their own.** Scarlet Monastery, Dire Maul, Stratholme and Blackrock Spire are listed as their wings: Scarlet Monastery Graveyard, Library, Armory and Cathedral; Dire Maul East, West and North; Stratholme Main Gate and Service Entrance; Lower and Upper Blackrock Spire. Each sits in the list by its own levels and shows its own bosses, with the dungeon's trash and quests below them.
- Jumps land on the right wing: a search result, set piece or wishlist row from Baron Rivendare opens Stratholme Service Entrance. Search results are grouped by wing, and what drops anywhere in the dungeon (trash, quest rewards) is listed once under the dungeon's name. Tooltips, sets and the wishlist name the wing ("Dire Maul West").
- Inside one of these dungeons the window opens on the wing of the last boss you targeted or moused over, else the wing you last had open, else the one for your level. `/fl lbrs`, `/fl ubrs`, `/fl dme` and `/fl dire maul west` open a wing.
- The Scourge Invasion bosses are on their wings: Scorn in the Graveyard, Revanchion in Dire Maul West, Balzaphon at Stratholme's Service Entrance.
- The Quests tab keeps each of these dungeons whole, since quests aren't tied to one wing.

## 1.16.1

- **Search results, set pages and the wishlist open on their own.** Every result group, a set's bonuses and pieces, and every wishlist group show their items straight away. Close one and it stays closed while you're logged in (a search keeps it closed as you change the text, until you clear it). Bosses, quests, wings and profession groups still start collapsed.

## 1.16.0

- **Go to where an item comes from.** Click a search result, a set piece, a wishlist row or a PvP upgrade and the window jumps to its boss, quest, recipe or vendor, opens just that section and lights the row. Its tooltip says where a click goes. `/fl` with a shift-clicked item does the same.
- **Back.** After a jump, Back in the header returns you to where you were, search text, dropdowns and open groups included.
- **It remembers your place.** Each character reopens on its own tab and page, pages keep their scroll while you're logged in, and the list scrolls to the open entry. Inside a dungeon with its boss targeted, the window opens on that boss.
- **Search finds places.** Boss and dungeon names count: "vancleef" lists his drops, "strat" lists Stratholme's. `/fl deadmines` opens The Deadmines. Groups you opened stay open while you change the search, and Enter opens them all. Picking a slot or type while looking at a dungeon narrows to that dungeon.
- **Dungeons and their quests link up.** "Quests (7)" in a dungeon's header opens it on the Quests tab, and "Loot" there comes back. With no dungeon remembered, the Dungeons tab opens on the one nearest your level.
- **Who wants a drop, on the row.** Loot rows name the alts and group members who want them, in class colors, and each boss says how many of its drops are wanted while it's closed. The Wishlist tab no longer stars every row.
- **My class keeps pre-raid gear.** Lighter armor that needs level 40 or more now shows when its stats suit your spec: a level 58 Warrior sees Devilsaur, Savage Gladiator Chain and Truestrike Shoulders again, a Hunter sees Devilsaur. Outgrown leveling mail and caster mail stay hidden. My class and Hide Classic now filter the Professions tab too.
- **Quests say where they start.** A quest you can pick up names its zone (or "From an item") instead of "Available", sorted by zone so each town's pickups sit together. On "Quests you can do", dungeons more than 8 levels above you wait in a closed "Later" section. Quest searches list the matching rewards under each quest, and "wanted" finds quests with wishlist rewards.
- **Wishlist by slot.** The Everything page groups your wishlist by slot, Head to Ranged, each item with where it comes from.
- **PvP says each thing once.** Ranks and standings you haven't reached have grey titles, the rank vendor is listed once, the next standing says how much reputation it needs, and battleground pages show the copy of each reward for your level and the next one up, not every bracket's.
- **A tidier page.** Right-hand text lines up on one edge on every tab, "Classic" isn't repeated on every row of a Classic raid or set, Forever's bosses with no portrait get a ring with their level, a boss whose drops the filters all hide is greyed out, and quest details and rewards line up under the quest's name.
- **Professions.** Skill levels are smaller and grey outside your professions, gear-less groups drop their repeated slot text, and a recipe's tooltip says where each material comes from.

## 1.15.0

- **A PvP tab.** Forever's PvP gear for your side, with what each piece costs:
  - **Premier gear**: the blue Premier sets for every class and role, for Honor and Marks of Honor (9,000 Honor and 15 Alterac Valley marks for a helm, for example), no rank needed.
  - **Premier epic upgrades**: each epic piece with the blue piece and the Premier Emboldened Seal that make it, and the rank the Seal needs (8 to 13).
  - **Rank rewards**: what each honor rank lets you buy, from the rank 1 tabard to the rank 14 weapons, with the ranks you've reached marked.
  - **Battleground reputations**: Warsong Gulch, Arathi Basin, Darkspear Islands and Alterac Valley, each quartermaster's rewards by the standing they need, from Friendly to Exalted. Your standing is in the list and on the page, and rewards sold for each level bracket say their level.
  - Each vendor has a map pin button. `/fl pvp` opens the tab, and its search, My class and Hide Classic work as on the other tabs.
- The Premier sets and the Arathi Basin sets are on the Sets tab, with each piece's price. PvP items can go on your wishlist, which files them under their vendor.
- Item tooltips everywhere say which of your side's PvP vendors sells an item, and for what: the price, the rank or the standing.

## 1.14.0

- **My class knows your level and spec.** It keeps the armor you'd wear by an item's level: a level 60 Warrior sees plate and no mail, a level 25 one sees mail for now and the plate it gets at 40 (Hunters and Shamans the same with leather and mail). Pick your spec in the new dropdown beside it and it also hides gear whose stats only other specs want: Strength plate for a Holy paladin, +healing robes for a Shadow priest. Gear with no stats, or only Stamina, armor and resistances, always shows.
- **Compare with what you wear.** Press Shift over an item for the game's compare tooltips; items the server hasn't sent get a "You wear" line instead. With Pawn installed, its upgrades get the bags' green arrow on their icon.
- **A wishlist your alts share.** Each character's wishlist is copied account-wide: your alts' lists are on the Wishlist tab under your own, and item tooltips everywhere say when an alt wants an item, and when it has it.
- **Group sync.** In a party or raid, your wishlist goes to everyone with Forever Loot and theirs comes to you, so item tooltips, the loot window and rolls say who in the group wants a drop. It waits out encounters and combat. `/fl sync off` keeps yours private.
- **Your own drop rates.** Boss kills you're there for are counted, so a drop's tooltip says "You've seen it drop 2 times in 7 kills (1 in 3.5)". `/fl export` gives your kills and drops as one line to copy: paste it into an issue on GitHub to help fill in the loot tables.
- **Forever's raid loot.** The Barrow Deeps, Hyjal Summit and Onyxia's Lair (open since December 9) have their Forever loot from wowtbc.gg: 10 drops plus a shard for each of five Barrow Deeps bosses, 13 Hyjal bosses' loot with 34 more drops not yet tied to a boss, and Onyxia's new table in place of her Classic one. Deepscar Matriarch is now Chillhowl, the name wowtbc.gg and Wowhead give the boss.
- Every item's stats were checked against Wowhead's Forever database again (Dec 11).

## 1.13.0

- **Loot for every dungeon.** The Drowned City, Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold and Shaper's Terrace have their bosses, in the order you meet them with their rares marked, and their loot. The older dungeons get the drops found since the last update (19 more in Zul'Farrak, 12 in Stratholme, and more in Uldaman, Scholomance, Blackrock Depths and others), and 17 items under "Boss not confirmed" now have their boss.
- **Boss levels.** Each boss's portrait has its level in the corner, colored by how hard it is for you as the quest log colors quests, or a skull for a raid boss the game shows as "??". Classic bosses' levels come from cMaNGOS's Classic database, and 28 of Forever's own from warcraft.wiki.gg. For a boss neither has yet, the addon records its level the first time you target it or mouse over it in its dungeon.
- **Class quests on the Quests tab.** Next to each dungeon's or raid's name in the list are the icons of the classes with a quest of their own there (your faction's classes). Turn on My class to see only yours.
- **A new source: warcraft.wiki.gg**, for Forever's own dungeons and raids: their bosses in order, their levels and their loot tables. Every item was checked against Wowhead's Forever database again (Nov 21).
- Hyjal Summit's Nythus the Dreambound is spelled right.

## 1.12.1

- **81 more boss portraits.** Bosses the Encounter Journal has no picture of now get one the game draws from their own model, round, in the thin gold ring Blizzard puts around boss portraits on its kill banner: Miner Johnson, Sneed's Shredder, Archmage Arugal and the rest of Shadowfang Keep, the Stockade's bosses, Zul'Gurub's high priests, Lord Valthalak, Balzaphon and more. The models come from cMaNGOS's Classic database and Wowhead.
- Forever's own bosses (The Hall of Thanes, Ruins of Lordaeron, Excavation Site, Dalaran, the Drowned City, the Barrow Deeps and Hyjal Summit) still show the silhouette: no site lists their models yet.

## 1.12.0

- **Dungeon pictures.** Every dungeon and raid in the list has its picture: the Encounter Journal's art, or for the dungeons Forever added (The Hall of Thanes, Ruins of Lordaeron, Dalaran, The Drowned City and the rest) Forever's own loading screen. The open one gets a gold frame. Names are bigger, with their levels on a line under them. Professions show their icons.
- **Boss portraits.** Each boss shows its Encounter Journal portrait (212 of them). A boss the journal has none for, mostly Forever's own, gets its shadowed silhouette, and trash drops get a bag. A boss's loot lines up under its name.
- **A cleaner page.** The Wowhead button is gone, and so are the right-click Wowhead links on bosses and quests, the footer, the list's heading and the explanation under each name. A dungeon's heading is now its name, larger, over one line (levels and where it is); a note shows only when there's news, like a raid's unlock date. Hover the name for where the data comes from. Quests just say where they stand ("Available", "3 quests first").
- Everything that opens (sections, bosses, quests) has the same gold plus or minus at its right.
- Clicking an item still gives its Wowhead link.

## 1.11.0

- **The Rep Planner and Trainer Locator look.** The parchment is gone: the window now has the character window's dark wood backdrop that Rep Planner and Trainer Locator use, in the game's own fonts and colors (gold headings, white entries, grey details), so all three addons match.
- Wings, the Quests section and search groups sit on the Reputation tab's list plate, with their name in gold and a plus or minus at the right. Bosses and quests are white lines with the quest log's red plus or minus box at their left.
- The lists sit between the character window's scroll lines, rows get the Reputation tab's soft hover line, and the open dungeon, raid, set or profession in the list is lit the same way. A thin groove splits the list from the page.
- Item and recipe icons are trimmed like the spellbook's, and the item's quality shows in its name. The Classic, Owned, Seen and Changed tags are plain words in their colors.
- The right page is wider, so more of each list fits, and long recipe material lists fit on one line.

## 1.10.1

- **Calmer pages.** Bosses and quests are plain entries now, like the spells under a spellbook heading, in a smaller font with no ruled line under each. Only a section that's open (a wing, the Quests section, a group of search results) gets the spellbook's ruled heading line, so a page of closed sections reads as a simple list.
- Darker inks for gold and yellow text (your-level dungeons, "Available", quest names at your level) and for green and red level ranges, so each reads clearly on the parchment. Hints and Classic tags are a little darker too.

## 1.10.0

- **The spellbook look.** The window now looks like WoW: Forever's spellbook: the game's portrait frame around the spellbook's own two parchment pages. The list is on the left page, and the open dungeon, raid, set, profession or search is on the right.
- Text is in the spellbook's dark inks (its own SPELLBOOK_FONT_COLOR for body text) in its shadowless fonts. Item qualities, level and quest colors and the Classic, Owned, Seen and Changed tags keep their hues as darker inks, so they read on parchment. Tooltips stay the game's own.
- Bosses, wings, groups and quests are headings ruled with the spellbook's divider, and the dungeon's or set's name is as large as the spellbook's headings. Item and recipe icons sit in the spellbook's spell button frames. The open entry in the list gets the soft light the spellbook puts behind its headings.
- The search box, the Slot and Type menus and the My class and Hide Classic checkboxes are the game's own again, along the dark band at the top of the pages, and the tabs hang below the window like the spellbook's.
- The window is 960 by 640.

## 1.9.0

- **A modern look.** The window is flat and dark now, in the slate blues of WoW: Forever's own "uitools" art, with thin edges and one gold accent. The tabs moved from the right edge to the title bar, which you drag to move the window. The search box, the Slot and Type menus and the My class and Hide Classic filters sit on flat fields; the filters are chips that light up gold when they're on.
- Bosses, quests, wings and groups are cards with a chevron that points down when they're open, and an open card gets a gold edge. The open dungeon, raid, set or profession has a gold bar in the list.
- Item icons have a thin frame in the item's quality color, and the Classic, Owned, Seen and Changed tags sit on small pills.
- Slim scroll bars without arrows, a round Wowhead button with a link icon, and a close button that turns red under the mouse.
- **No more New tags.** Forever is live, so the list, the headers, item and recipe rows, quests and tooltips no longer mark what Forever added. The datamined drops no site has tied to a boss are in a section called "Boss not confirmed".
- The window is 20 points taller, for the title bar.

## 1.8.0

- **Works with the live WoW: Forever client** (1.60.1.70790). The Windows installer now puts the addon in `_forever_`, the live client's folder, instead of the old beta folder `_classic_beta_`. Every API and event the addon uses was checked against the live client's UI, and none of them changed.
- **City of Dalaran has its loot:** three drops each from Atrexis the Grave Knight, the Arcane Anomaly, the Arcanic Enigma, the Unstable Sentinel, the Mana Devourer, the Fel Ancient, Lyn the Ignored and the Shade of the Archmage.
- **More boss drops** from wowtbc.gg's November 4 tables, in Wailing Caverns, Shadowfang Keep, Gnomeregan, Scarlet Monastery, Uldaman, Maraudon, Zul'Farrak, Stratholme, the Sunken Temple, Blackrock Depths, Dire Maul and others, among them the blueprints bosses drop (Fermenter, Greenhouse, Rock Garden, Field Guide, Tanning Rack, Fishing Rack and more). Some drops moved to the boss that really has them (Dire Maul's Guard Fengus and Mizzle, Stratholme's Balnazzar).
- New quest: Destruction in Deadmines. Quests show the rewards Forever changed, such as The Crone of the Kraul's Quilboar Blaster and Solution to Doom's Doomcaller's Pants.
- Item stats, quality and icons were refreshed from Wowhead's live Forever database: 124 items changed quality, 46 Classic items are confirmed in Forever, and 123 Classic drops Wowhead no longer lists for Forever are tagged CLASSIC. Datamined Zul'Farrak and Razorfen Downs items that left the game are gone.
- The dungeons that opened at launch (The Drowned City, Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold and Shaper's Terrace) say no site has their loot yet. Kill their bosses and loot them to record drops.
- Left out: The Heart of the Void, a Season of Discovery quest left in Forever's data with no giver, objectives or rewards, and a wrong Doomcaller's Pants (Season of Discovery's level 60 epic) that wowtbc.gg listed.
- Quest rewards count as yours only when your faction, race and class can take the quest: in searches, the Wishlist, item tooltips, set pieces and each dungeon's Quests section, as on the Quests tab.
- With a quest's optional lead-in in your log, turning that in shows as the next step.
- Quest colors use the game's own grey range (Forever's `C_QuestLog.GetTrivialRange`) instead of Classic's rule.
- The Quests tab updates when your reputation or a profession skill changes, and sorts quests waiting on either with the other locked ones.
- Rare and epic loot you pick up is recorded even before the game has sent the item's data: Forever's item links carry their quality.
- The Raids tab has the Other filter (Recipe, Other) like the Dungeons tab.
- Filters that hide the open entry (a set your class can't wear) open the tab's first pick instead of leaving a blank page. A search of only punctuation isn't a search, and clearing a search on a tab first opened mid-search goes back to its first pick.
- The header shows what changed while the window was closed, and leaving a dungeon makes the window jump to it again on your next visit.
- Messages no longer mention the beta server.

## 1.7.0

- **Everything starts collapsed and opens on click.** Bosses are headers now: click one for its drops, and right-click it for its Wowhead link. The same goes for each quest on the Dungeons and Raids tabs (click for where it starts and its rewards), and for search results, the Wishlist's groups, a set's bonuses and pieces, a profession's groups and the Quests tab. Closed headers say how many items or quests they hold. Shift-click any header to open or close every section, including the bosses inside wings.
- **A Quests tab.** Every dungeon and raid quest, with where it stands for you and how to get it. Open a quest to see who starts it and where, where to turn it in, its optional lead-in, every quest that comes before it in order with your progress on each, and its rewards. The Defias Brotherhood shows its six earlier quests from Westfall to Stormwind and back; the longest, Return to Bodley in Blackrock Spire, has 24. 328 of the 626 dungeon and raid quests need earlier quests.
- **"Quests you can do"**, the tab's first page: the dungeon and raid quests you can pick up now, have in your log, or can work toward now, with the next quest to pick up under each and who gives it. Grey quests too easy for you are left out.
- **Map pins.** The pin button next to a quest giver puts the game's map pin, and its arrow in the world, on them. A TomTom arrow too, when TomTom is installed. 603 quest givers have a spot.
- Each quest shows the mark a quest giver would: a yellow "!" when you can pick it up, a grey one when it needs earlier quests, a higher level, more reputation or a profession skill, a "?" in your log (yellow when it's ready to turn in), a check when you've done it. It says what's missing: "3 quests first", "At level 30", "Honored with Argent Dawn" (the Naxxramas attunements, Zandalar Tribe quests, the Thorium Brotherhood's), "Blacksmithing 275". Lead-in quests close once you've taken what they lead to, taking one of two alternatives closes the other, and quests for another race or class are left out. The marks update as your quest log changes.
- Levels are Forever's own (A Fine Mess needs 20, not Classic's 24).
- On the Dungeons and Raids tabs, an open quest has a line saying who starts it, where, and how many quests come before it. Click it for the whole chain on the Quests tab. The quest's tooltip names the next quest to pick up, or the one in your log and who takes it in. Quests for another race or class are left out there too.
- Items that start a quest are no longer listed as quests, including the ones with a faction (Strange Water Globe, Small Scroll, Tattered Note, Head of Nefarian, An Unsent Letter, Shattered Necklace). Quests nobody can pick up in Forever are left out: Waking Naralex, When Dreams Turn to Nightmares, and old copies of Baron Aquanis, The Glowing Shard, The Last Element and Attunement to the Core. The live versions of The Glowing Shard and Attunement to the Core are listed now.
- Quests Forever added that start from an item say which: Crest of Lordaeron, Bloodied Insignia, the Abominable Head (Unending Torment) and others.
- New quests: Starving Arcane and Heart of Disruption in Dalaran, and Past Due in Scarlet Monastery.
- New drops: Golemsight Long Gun (Relic Guardian), Thermaplugg Medal of Honor (Crowd Pummeler 9-60), Quilrager Throwing Axe (Agathelos the Raging), Thorncursed Grips and Death Prophet Spine (Aggem Thorncurse), and Ebony Boneclub (Razorfen Downs trash). Six drops whose boss wasn't known are now on their bosses: Thornweaver Drape and Geomancer Headdress (Roogug), Quillord Mail Leggings (Overlord Ramtusk), Painwalker Buckler (Interrogator Vishas), Polished Skullcap (Bloodmage Thalnos) and Spellsever Crossbow (Arcanist Doan). Earthen Echo and Prehistoric Prism list their shared rewards.
- Data refreshed from Wowhead and wowtbc.gg (October 4). Quest chains come from cMaNGOS's Classic quest data and Wowhead's Forever quest pages. No site has loot for Dalaran, The Drowned City, The Barrow Deeps or Hyjal Summit's bosses yet.

## 1.6.4

- **Item tooltips use Forever's own wording.** Hit, critical strike, dodge, block, defense and attack power now read as the game shows them, such as "Equip: Improves your chance to get a critical strike by 1.0%." instead of "Increases your critical strike by 14." Set bonuses changed the same way. Wowhead's "Dropped by" and "Drop Chance" notes no longer show up in them.
- Excavation Site: Saltspine, Shadetooth and the Relic Guardian list their loot (8 items), and its 14 quests are listed with their rewards.
- City of Dalaran lists its quests (A Green Sample, Power Overwhelming, Source of Power, The Grave Knight and Opportunistic Education) and the Arcanic Enigma. The Drowned City lists Zun'Alai, Gill and Zin'aka. No loot is known for those bosses yet.
- Drops confirmed on their bosses: Demolition Girdle (Kam Deepfury), Boneslicer and Graverobber's Shovel (Dextren Ward) in The Stockade, Spiked Shell Band (Ghamoo-ra) in Blackfathom Deeps, and the Deadmines blueprints (Repair Bot from Sneed, Anvil from Gilnid, Cookie's Feast from Cookie).
- New quest rewards: Dreamer's Chestguard (Baron Aquanis), Boar Signet (Willix the Importer) and Nail Spitter (An Unholy Alliance).
- 33 Classic items Forever kept now show their Forever versions, among them Agamaggan's Clutch, Vibroblade and Forcestone Buckler. 15 items are rare now instead of uncommon. Rotmender's Robes is Rotmender's Garb, and Rotmender's Raiment has its Forever set bonuses.
- Items that start a quest are no longer listed as quests: Glowing Shard, Pendant of Myzrael, Heart of Hakkar, Eye of C'Thun, the Dire Maul class books and 8 others.
- A Season of Discovery quest that Wowhead files under Blackfathom Deeps (The Heart of the Void) is left out.
- Data refreshed from Wowhead and wowtbc.gg (October 2).

## 1.6.3

- **Crafted sets on the Sets tab.** Forever's Artisan's Tier sets (Battlegear of Glory, the Grovekeeper and Spiritcaller sets, Justice, Conviction and the rest) and the Classic crafted sets (Devilsaur Armor, Black Dragon Mail, Imperial Plate and more) are listed now: 32 more sets. A tier set shows its pieces and the crafted versions of them, with the profession that makes each.
- 68 new Forever recipes now show the item they make, with its stats, on the Professions tab and in item tooltips.
- 61 new patterns say where to get them: Vayn Moongaze on Zephras Isle, and Mishta and Vargus in Silithus.
- Excavation Site and Dalaran list their bosses, taken from the game client. No loot is known there yet.
- New drops confirmed by wowtbc.gg and Mobalytics: Cursed Murloc Eye (Gelihast) and Twilight Maul (Lorgus Jett) in Blackfathom Deeps, Death Prophet Spine (Agathelos the Raging) in Razorfen Kraul, and Nightskulker Ring (Targorr the Dread) and Repurposed Rack (Hamhock) in The Stockade.
- More quest rewards: Unending Torment (the Horde side of Abominable Creatures), A Frightened Request, The Wrath of Rath'mael and Remember That I Love You in Ruins of Lordaeron, Hidden Enemies in Ragefire Chasm, and The Test of Righteousness and The Orb of Soran'ruk in Shadowfang Keep.
- A quest chain whose steps share a name is listed once.
- Fenrus' Hide, Beetle Clasps and Prelacy Cape are no longer marked New. They're original items that Forever reworked.
- Data refreshed from Wowhead and wowtbc.gg (September 29).

## 1.6.2

- **A native look.** The window is now built from the game's own parts, so it matches WoW: Forever's interface: a portrait frame with the title and close button, the icon tabs down the right edge that the Character and Collections windows use, Blizzard's search box, dropdown menus, checkboxes and scroll bars, the recipe list's rows and section headers, item icons with quality borders, and the game's popup for Wowhead links. Text uses the game's gold, white and grey.
- Dungeon level ranges are colored by how hard the dungeon is for you, and quest names by how hard the quest is, as in the quest log. What's yours (dungeons at your level, your professions, sets your class can wear) has a gold name instead of a red bar, and wishlist items get the auction house's favorite star.
- Item levels are gone: the addon's item tooltips no longer show them, and neither does the Sets tab.

## 1.6.1

- **Your profession skills show up now.** The Professions tab's skill colors, the red bar on professions you know, "Your skill" and opening on your own profession never worked on Forever, which keeps the skills list in a different place than Classic. They do now, in any client language, and professions under a collapsed header in your skills panel count too.
- Shift-clicking an enchant now links it in chat. With the chat box closed it tells you to open it.
- Loot recorded from your own kills is credited only to the encounter's own bosses. Trash looted in the minutes after a boss fight no longer shows up as that boss's drop.
- A wishlist item several bosses drop is one row ("Lucifron +2"), counted once.
- Item tooltips, set pieces and the wishlist no longer list quest rewards from the other faction's quests.
- The Sets tab doesn't reopen a set your filters hide.
- The window now opens on the same layer as Blizzard's windows, so the dressing room (Ctrl-click) and other windows come up in front of it.

## 1.6.0

- **Where it drops, on every item tooltip.** Bags, chat links, the auction house and loot windows now show which bosses drop an item (with drop chances), which quest gives it, and which profession makes it. `/fl tooltip` turns it off.
- **My class** and **Hide Classic** filters on the Dungeons, Raids and Sets tabs. My class keeps the gear your class can use: your armor types, your weapon skills, shields and relics where they apply, and class-only items for your class. Hide Classic drops loot that isn't in Forever's game data. Both apply to searches too, and each character keeps its own.
- **Dungeon and raid quests**, with their rewards, in a Quests section at the bottom of each dungeon and raid. Quests for the other faction are left out. Quest rewards also show up in searches and on the wishlist.
- **Sets tab**: every item set with a piece in the dungeon, raid or quest loot, with its set bonuses and where each piece comes from. A red bar marks sets your class can wear.
- Item tooltips bundled with the addon now show set pieces, set bonuses and class restrictions on their own lines.
- Data refreshed from Wowhead and wowtbc.gg.

## 1.5.0

- Raids tab: Forever's new raids (The Barrow Deeps, Hyjal Summit), Onyxia's Lair, and the Classic raids with their Classic loot and drop chances.

## 1.4.0 and earlier

- Professions tab, search with Slot and Type filters, and a per-character wishlist with loot alerts.
- Classic loot in the original dungeons, new Forever drops from wowtbc.gg and Mobalytics, and bundled stats for items the beta server doesn't send.
- Dungeon loot tables and level ranges, the minimap button, and loot recorded from your own kills.
