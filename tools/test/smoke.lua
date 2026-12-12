-- Smoke test: load ForeverLoot into the WoW mock and drive it like a player would.
dofile(arg_test_dir .. "/wowmock.lua")
dofile(arg_test_dir .. "/templates.lua")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. msg) end
end

-- Load files in TOC order, like the client does
local ns = {}
for file in arg_files:gmatch("[^,]+") do
	local chunk, err = loadfile(arg_addon_dir .. "/" .. file)
	assert(chunk, err)
	chunk("ForeverLoot", ns)
end

-- Like the Forever beta: the client knows most removed Classic item ids but the server never
-- sends their data, a few ids it has never heard of, and other items arrive from the server late
MOCK.itemsDB = ns.Items
local n = 0
for id, e in pairs(ns.Items) do
	n = n + 1
	if e[4] == 2 then
		MOCK.serverMissing[id] = true
		if n % 5 == 0 then MOCK.notInClient[id] = true end
	elseif n % 2 == 0 then
		MOCK.cached[id] = true
	end
end

MOCK.Fire("ADDON_LOADED", "SomeOtherAddon")
check(ns.db == nil, "ignores other addons' ADDON_LOADED")
MOCK.Fire("ADDON_LOADED", "ForeverLoot")
check(ns.db == ForeverLootDB and ns.char == ForeverLootCharDB, "saved variables initialised")
MOCK.Fire("PLAYER_LOGIN")
check(_G.ForeverLootMinimapButton ~= nil, "minimap button created")

----------------------------------------------------------------------
-- Data
----------------------------------------------------------------------
local keys = {}
local function CheckInstance(d)
	check(not keys[d.key], "unique key " .. d.key)
	keys[d.key] = true
	check(d.minLevel > 0 and d.maxLevel >= d.minLevel, "level range " .. d.name)
	for _, b in ipairs(d.bosses) do
		for _, id in ipairs(b.loot) do
			local e = ns.Items[id]
			check(e ~= nil and type(e[6]) == "string" and type(e[7]) == "table",
				"bundled item " .. id .. " (" .. d.name .. ": " .. b.name .. ")")
		end
	end
end
for _, d in ipairs(ns.Dungeons) do CheckInstance(d) end
for _, r in ipairs(ns.Raids) do CheckInstance(r) end

-- The addon shows no item levels: not in bundled tooltips (loot or crafted items), not on sets
local levelLines = 0
for id, e in pairs(ns.Items) do
	for _, line in ipairs(e[7] or {}) do
		if line:lower():find("item level", 1, true) then levelLines = levelLines + 1 end
	end
end
check(levelLines == 0, "no Item Level lines in bundled tooltips (" .. levelLines .. ")")
for _, st in ipairs(ns.Sets) do check(st.ilvl == nil, "no item level on set " .. st.name) end

local R = ns.DungeonByKey
check(#ns.Raids == 9, "9 raids (" .. #ns.Raids .. ")")
check(R.BARROW and R.BARROW.isNew and R.BARROW.size == 10 and #R.BARROW.bosses >= 8, "The Barrow Deeps")
local function RealBosses(d)
	local n = 0
	for _, b in ipairs(d.bosses) do if not (b.trash or b.unconfirmed) then n = n + 1 end end
	return n
end
check(R.HYJAL and R.HYJAL.isNew and R.HYJAL.size == 20 and RealBosses(R.HYJAL) == 13, "Hyjal Summit")
check(R.ONY and R.ONY.status == "forever" and R.ONY.size == 40 and not R.ONY.isNew, "Onyxia's Lair is in Forever")
for _, k in ipairs({ "MC", "BWL", "ZG", "AQ20", "AQ40", "NAXX" }) do
	check(R[k] and R[k].status == "classic" and R[k].isRaid, "Classic raid " .. k)
end
check(not R.DM.isRaid, "dungeons aren't raids")

local function BossOf(d, name)
	for _, b in ipairs(d.bosses) do if b.name == name then return b end end
end
local function Has(list, id)
	for _, x in ipairs(list) do if x == id then return true end end
end
local rag = BossOf(R.MC, "Ragnaros")
check(rag and Has(rag.loot, 17204), "Eye of Sulfuras drops from Ragnaros")
check(rag and rag.pct and (rag.pct[16901] or 0) > 10, "Ragnaros has drop chances")
local domo = BossOf(R.MC, "Majordomo Executus")
check(domo and Has(domo.loot, 18703), "Majordomo's chest loot (Ancient Petrified Leaf)")
local horse = BossOf(R.NAXX, "The Four Horsemen")
check(horse and Has(horse.loot, 22691), "Four Horsemen chest (Corrupted Ashbringer)")
local ony = BossOf(R.ONY, "Onyxia")
check(ony and Has(ony.loot, 17068), "Onyxia drops Deathbringer")
check(ony and Has(ony.loot, 279047) and not Has(ony.loot, 16921), "Onyxia has Forever's loot, not Classic's Tier 2 helms")
check(ns.BossByNPC[11502] == rag and rag.dungeon == R.MC, "raid bosses indexed for recorded loot")
local total = 0
for _, r in ipairs(ns.Raids) do
	for _, b in ipairs(r.bosses) do total = total + #b.loot end
end
check(total > 800, "raid loot entries (" .. total .. ")")

----------------------------------------------------------------------
-- The Raids tab
----------------------------------------------------------------------
local UI, K, C = ns.UI, ns.UIKit, ns.COLORS
UI:Toggle()
check(UI.frame:IsShown(), "window opens")
check(table.concat(UI.modeOrder, ",") == "home,instances,gear,professions,wishlist", "tabs: " .. table.concat(UI.modeOrder, ","))
local tabLabels = {}
for _, t in ipairs(UI.tabs) do tabLabels[#tabLabels + 1] = t.tooltipText end
check(table.concat(tabLabels, ",") == "For You,Instances,Gear,Professions,Wishlist", "tab names " .. table.concat(tabLabels, ","))
for _, t in ipairs(UI.tabs) do
	check(t.label.text == t.tooltipText, "tab " .. t.key .. " shows its name")
	check(t.selected == (t.key == UI.mode) and t.open[1]:IsShown() == t.selected and t.closed[1]:IsShown() ~= t.selected,
		"only the open tab is drawn open: " .. t.key)
end
-- Rep Planner's look: the game's portrait frame with the addon's title and icon, over the
-- character window's backdrop, and the search box template on the left pane
check(UI.frame.TitleContainer.TitleText.text == "Forever Loot" and UI.frame.PortraitContainer.portrait.texture == ns.ICON,
	"portrait frame title and icon")
check(UI.frame.backdrop.atlas == "UI-Character-Info-General-BG" and not UI.frame.Bg:IsShown() and
	UI.searchBox.Instructions ~= nil, "the character window's backdrop and the search box template")

local function Count(kind)
	local c = 0
	for _, e in ipairs(UI.entries) do if e.kind == kind then c = c + 1 end end
	return c
end
local function ShownRows()
	local rows = {}
	for _, row in ipairs(UI.listRows) do if row:IsShown() then rows[#rows + 1] = row end end
	return rows
end
local function RowFor(entry)
	for _, row in ipairs(ShownRows()) do if row.entry == entry then return row end end
end
-- Every section starts collapsed. This opens them level by level (a wing, then its bosses),
-- leaving the quests and item sets closed unless `quests` is set.
local function OpenAll(quests)
	for _ = 1, 5 do
		local n = #UI.sectionIds
		for _, id in ipairs(UI.sectionIds) do
			-- (an instance's Quests section is d:<key>:quests, each quest in it q:<key>:<id>; its item
			-- sets d:<page>:sets)
			if quests or not (id:find("^d:[^:]+:quests$") or id:find("^q:") or id:find(":sets$")) then UI:SectionState()[id] = true end
		end
		UI:Refresh()
		if #UI.sectionIds == n then break end
	end
end

UI:SetMode("raids")
check(UI.mode == "instances" and UI:Part() == "raids", "/fl raids opens the Instances tab on a raid")
local function Heading(text)
	for _, row in ipairs(ShownRows()) do
		if row.entry and row.entry.heading == text then return row end
	end
end
check(ShownRows()[1].style == "heading" and ShownRows()[1].name.text == "Dungeons" and Heading("Raids") ~= nil,
	"the list has a Dungeons heading, then a Raids heading")
check(Heading("Raids").style == "heading" and not Heading("Raids"):IsMouseEnabled(), "a heading isn't a row you can click")
local rows = {}
for _, row in ipairs(ShownRows()) do
	if row.entry and row.entry.isRaid then rows[#rows + 1] = row end
end
check(#rows == 9 and rows[1].style == "art", "one row per raid, with pictures (" .. #rows .. ")")
check(rows[1] and rows[1].entry == R.BARROW and not rows[1].sub.text:find("New", 1, true), "Barrow Deeps first, with no New tag")
check(rows[1] and rows[1].sub.text == "10 players", "raid size in the list")
local mcRow, onyRow = RowFor(R.MC), RowFor(R.ONY)
check(mcRow and mcRow.sub.text:find(ns.Colorize(C.grey, "Classic"), 1, true), "Classic raids tagged Classic, in grey")
local hyjalRow = RowFor(R.HYJAL)
check(hyjalRow and not hyjalRow.sub.text:find("New", 1, true), "no New tag on Hyjal Summit either")
check(onyRow and not onyRow.sub.text:find("Classic", 1, true), "Onyxia has no tag (it's in Forever)")
check(mcRow and not mcRow.isMarked and math.abs(mcRow.name.tc[3] - C.white[3]) < 0.01, "a level 16 character's raid names are white, not gold")

for _, r in ipairs(ns.Raids) do
	UI:Select(r)
	check(UI.current == r and UI.header.name.text == r.name, "select " .. r.name)
	local meta = UI.header.meta.text
	check(meta:find("Level 60", 1, true) and meta:find(r.size .. " players", 1, true), "raid header " .. r.name .. ": " .. meta)
	check((UI.header.about or "") ~= "", "raid header says where its loot comes from " .. r.name)
	-- Raids without wings: every boss is listed, collapsed; opened, each shows its loot (the Quests
	-- section stays closed)
	local wings = 0
	for _, e in ipairs(UI.entries) do
		if e.kind == "wing" and e.data.id ~= "d:" .. r.key .. ":quests" and e.data.id ~= "d:" .. r.key .. ":sets" then wings = wings + 1 end
	end
	if wings == 0 then
		check(Count("boss") == #r.bosses, ("boss rows %s: %d vs %d"):format(r.name, Count("boss"), #r.bosses))
		check(Count("item") == 0, "bosses start collapsed in " .. r.name)
		OpenAll()
		local items = 0
		for _, b in ipairs(r.bosses) do items = items + #b.loot end
		check(Count("item") == items, ("item rows %s: %d vs %d"):format(r.name, Count("item"), items))
	end
end

UI:Select(R.NAXX)
check(Count("wing") >= 5 and Count("boss") == 0, "Naxxramas quarters start collapsed")
UI:ToggleSection("d:NAXX:Arachnid Quarter")
check(Count("boss") == 3, "opening a quarter shows its 3 bosses (" .. Count("boss") .. ")")

UI:Select(R.HYJAL)
OpenAll()
check(Count("note") == 0, "every Hyjal boss has drops (" .. Count("note") .. " say none yet)")
check(UI.header.wowhead == nil, "no Wowhead button")

UI:Select(R.BARROW)
OpenAll()
check(Count("note") == 3, "the three Barrow Deeps bosses with no loot listed say so (" .. Count("note") .. ")")
local khalith = BossOf(R.BARROW, "Khalith the Dreadspinner")
check(khalith and Has(khalith.loot, 277174), "Barrow Deeps shard drops from its boss")

-- A painted Classic-only raid item shows its bundled stats
UI:Select(R.MC)
local row
for i = 1, (UI.used.item or 0) do
	local r = UI.pools.item[i]
	if r:IsShown() and ns.Items[r.itemID][4] == 2 then row = r break end
end
check(row ~= nil, "a Classic-only item painted in Molten Core")
if row then
	GameTooltip.item = nil
	row.scripts.OnEnter(row)
	check(GameTooltip.item == nil and GameTooltip.lines[1] == ns.Items[row.itemID][1], "bundled tooltip for a Classic raid item")
	check(#GameTooltip.lines >= #ns.Items[row.itemID][7] + 1, "with its stat lines")
	row.scripts.OnLeave(row)
end

-- Search the raids
UI:Search("sulfuras")
check(UI:IsSearching() and (UI.searchTotal or 0) > 0, "raid search finds Sulfuras (" .. tostring(UI.searchTotal) .. ")")
local inMC = false
for _, g in ipairs(UI.searchGroups or {}) do if g.entry == R.MC then inMC = true end end
check(inMC, "results grouped under Molten Core")
UI:ClearSearch()
check(not UI:IsSearching(), "search cleared")

-- Wishlist: a raid drop is listed under its raid
UI:ToggleWanted(17204)
check(ns.Wishlist.IsWanted(17204), "raid item goes on the wishlist")
UI:SetMode("wishlist")
check(RowFor(R.MC) ~= nil, "wishlist lists Molten Core as where to get it")
UI:ToggleWanted(17204)

----------------------------------------------------------------------
-- Recording your own loot in raids
----------------------------------------------------------------------
UI:Hide()
MOCK.instance = { "Molten Core", "raid", 9, "40 Player", 40, 0, false, 409 }
MOCK.itemsDB[299002] = { "Test Epic", 4, "Plate Chest" }
MOCK.cached[299002] = true
MOCK.loot = { { link = "|cffa335ee|Hitem:299002::::::::::::|h[Test Epic]|h|r", guid = "Creature-0-1-409-1-11502-00001" } }
MOCK.Fire("LOOT_OPENED")
local bucket = ns.db.learned.MC and ns.db.learned.MC["npc:11502"]
check(bucket and bucket.items[299002] == 1, "loot recorded under Ragnaros")
UI:SetMode("dungeons")
UI:Toggle()
check(UI.mode == "instances" and UI.current == R.MC, "opening inside Molten Core jumps to its raid page")
OpenAll()
local seen = false
for _, e in ipairs(UI.entries) do
	if e.kind == "item" and e.data.itemID == 299002 and e.data.learnedCount == 1 then seen = true end
end
check(seen, "recorded raid drop listed under its boss")

MOCK.instance = { "Hyjal Summit", "raid", 9, "20 Player", 20, 0, false, 9100 }
-- encounterUnitStatus lists the boss units the encounter engaged; only their loot is credited to it
MOCK.Fire("ENCOUNTER_END", 4001, "Bandalar", 9, 20, 1, { { creatureID = 299999, creatureName = "Bandalar", remainingHealthPercent = 0 } })
MOCK.time = MOCK.time + 10
MOCK.itemsDB[299004] = { "Test Trash Epic", 4, "Plate Legs" }
MOCK.cached[299004] = true
MOCK.loot = { { link = "|cffa335ee|Hitem:299004::::::::::::|h[Test Trash Epic]|h|r", guid = "Creature-0-1-9100-1-299888-00003" } }
MOCK.Fire("LOOT_OPENED")
local trash = ns.db.learned.HYJAL and ns.db.learned.HYJAL["enc:bandalar"]
check(not (trash and trash.items[299004]), "trash looted after an encounter isn't credited to its boss")
MOCK.itemsDB[299003] = { "Test Cloak", 4, "Back" }
MOCK.cached[299003] = true
MOCK.loot = { { link = "|cffa335ee|Hitem:299003::::::::::::|h[Test Cloak]|h|r", guid = "Creature-0-1-9100-1-299999-00002" } }
MOCK.Fire("LOOT_OPENED")
local hb = ns.db.learned.HYJAL and ns.db.learned.HYJAL["enc:bandalar"]
check(hb and hb.items[299003] == 1, "Hyjal loot recorded by encounter name")
UI:Select(R.HYJAL)
OpenAll()
local under = false
for _, e in ipairs(UI.entries) do
	if e.kind == "item" and e.data.itemID == 299003 then under = true end
end
check(under, "recorded Hyjal drop shows under Bandalar")

----------------------------------------------------------------------
-- 1.6: quests, sets, filters, tooltips
----------------------------------------------------------------------
local function Entries(kind)
	local out = {}
	for _, e in ipairs(UI.entries) do if e.kind == kind then out[#out + 1] = e end end
	return out
end
local function Section(id)
	for _, e in ipairs(UI.entries) do if e.kind == "wing" and e.data.id == id then return e end end
end

-- Quests in the data
local defias
for _, q in ipairs(R.DM.quests or {}) do if q.id == 166 then defias = q end end
check(defias and defias.name == "The Defias Brotherhood" and defias.side == 1, "Deadmines has The Defias Brotherhood")
check(defias and Has(defias.choices or {}, 6087), "with its reward choices")
local questCount, rewardItems = 0, 0
for _, list in ipairs({ ns.Dungeons, ns.Raids }) do
	for _, d in ipairs(list) do
		for _, q in ipairs(d.quests or {}) do
			questCount = questCount + 1
			check(type(q.name) == "string" and (q.side == 1 or q.side == 2 or q.side == 3), "quest fields " .. tostring(q.name))
			for _, id in ipairs(q.choices or {}) do
				rewardItems = rewardItems + 1
				check(ns.Items[id] ~= nil, "quest reward bundled " .. id)
			end
			for _, id in ipairs(q.rewards or {}) do
				rewardItems = rewardItems + 1
				check(ns.Items[id] ~= nil, "quest reward bundled " .. id)
			end
		end
	end
end
check(questCount > 100 and rewardItems > 200, ("quests %d, reward items %d"):format(questCount, rewardItems))

-- The Quests section: collapsed at first, then a bar per quest with its rewards
MOCK.faction = "Alliance"
UI:SetMode("dungeons")
UI:Select(R.DM)
local qs = Section("d:DM:quests")
check(qs ~= nil and #Entries("quest") == 0, "Deadmines has a Quests section, collapsed")
UI:ToggleSection("d:DM:quests")
local bars = Entries("quest")
check(#bars > 3, "opening it lists the quests (" .. #bars .. ")")
local sawDefias = false
for _, e in ipairs(bars) do if e.data.quest == defias then sawDefias = true end end
check(sawDefias, "The Defias Brotherhood is listed")
check(#Entries("item") == 0, "each quest starts collapsed")
UI:ToggleSection("q:DM:166")
local rewardRow = false
for _, e in ipairs(UI.entries) do
	if e.kind == "item" and e.data.itemID == 6087 then rewardRow = true end
end
check(rewardRow, "its reward is an item row")
-- the tag starts with where the quest stands for you; it leaves out the faction (only yours is listed)
check(K.QuestTag(defias):find("6 quests first", 1, true) and not K.QuestTag(defias):find("choose 1 of", 1, true)
	and not K.QuestTag(defias):find("Alliance", 1, true), "quest tag is just its status: " .. K.QuestTag(defias))
UI.loot:ScrollTo(bars[1].y) -- scroll the quests into view
local bar
for i = 1, (UI.used.quest or 0) do if UI.pools.quest[i]:IsShown() then bar = UI.pools.quest[i] break end end
check(bar ~= nil, "a quest bar is painted")
if bar then
	bar.scripts.OnEnter(bar)
	check(GameTooltip.lines[1] == bar.quest.name, "quest bar tooltip")
	bar.scripts.OnLeave(bar)
end
-- The other faction's quests are left out
MOCK.faction = "Horde"
UI:Refresh()
local hordeBars = #Entries("quest")
check(hordeBars < #bars, "a Horde character sees fewer Deadmines quests (" .. hordeBars .. ")")
MOCK.faction = "Alliance"
UI:Refresh()

-- Quest rewards are searchable
UI:Search("tunic of westfall")
local questHit = false
for _, g in ipairs(UI.searchGroups or {}) do
	for _, r in ipairs(g.rows) do if r.itemID == 2041 and r.wing == "Quests" then questHit = true end end
end
check(questHit, "search finds a quest reward under Quests")
UI:ClearSearch()

-- My class: a Mage doesn't see plate, a Warrior does
local plate, cloth
for id, e in pairs(ns.Items) do
	if e[3] == "Plate Chest" and not e[8] then plate = plate or id end
	if e[3] == "Cloth Chest" and not e[8] then cloth = cloth or id end
end
check(K.UsableBy(plate, "WARRIOR") and not K.UsableBy(plate, "MAGE"), "plate is for Warriors, not Mages")
check(K.UsableBy(cloth, "MAGE") and not K.UsableBy(cloth, "WARRIOR"), "cloth is for Mages (the filter hides it for Warriors)")
local wand, shield
for id, e in pairs(ns.Items) do
	if e[3] == "Wand" and not e[8] then wand = wand or id end
	if e[3] == "Shield" and not e[8] then shield = shield or id end
end
check(K.UsableBy(wand, "PRIEST") and not K.UsableBy(wand, "ROGUE"), "wands for casters only")
check(K.UsableBy(shield, "SHAMAN") and not K.UsableBy(shield, "DRUID"), "shields for Shamans, not Druids")
local restricted
for id, e in pairs(ns.Items) do
	if e[8] and #e[8] == 1 and e[8][1] == 8 then restricted = id break end
end
check(restricted and K.UsableBy(restricted, "MAGE") and not K.UsableBy(restricted, "PRIEST"), "Classes: Mage items are Mage-only")
check(K.UsableBy(ns.DungeonByKey.DM.bosses[1].loot[1], "WARRIOR") ~= nil, "UsableBy answers for any drop")

MOCK.class = { "Mage", "MAGE", 8 }
UI:SetMode("raids")
UI:Select(R.MC)
OpenAll()
local before = #Entries("item")
UI:ToggleFilter("myClass")
check(ns.char.filters.myClass == true and UI.toggles.myClass:GetChecked(), "My class turns on")
local after = #Entries("item")
check(after < before, ("My class hides gear a Mage can't use in Molten Core (%d -> %d)"):format(before, after))
for _, e in ipairs(Entries("item")) do
	check(K.UsableBy(e.data.itemID, "MAGE"), "only Mage gear left: " .. e.data.itemID)
end
local tagged = false
for _, e in ipairs(Entries("boss")) do if e.data.tag and e.data.tag:find(" of ", 1, true) then tagged = true end end
check(tagged, "boss bars say how many items the filter left")
UI:Search("chest")
for _, g in ipairs(UI.searchGroups or {}) do
	for _, r in ipairs(g.rows) do
		if r.itemID then check(K.UsableBy(r.itemID, "MAGE"), "search respects My class: " .. r.itemID) end
	end
end
UI:ClearSearch()
UI:ToggleFilter("myClass")
check(#Entries("item") == before, "turning it off brings them back")

-- Hide Classic
UI:Select(R.MC)
UI:ToggleFilter("hideClassic")
for _, e in ipairs(Entries("item")) do
	check(ns.Items[e.data.itemID][4] ~= 2, "Hide Classic leaves no Classic-only item: " .. e.data.itemID)
end
-- (1.16.0: a boss left empty by the filter is dimmed, doesn't open, and its count says why)
local empty = 0
for _, e in ipairs(Entries("boss")) do
	if e.data.empty and e.data.id == nil and e.data.tag:find("^0 of ") then empty = empty + 1 end
end
check(empty > 0 and #Entries("note") == 0, "bosses left empty by the filter say so")
UI:ToggleFilter("hideClassic")
MOCK.class = { "Warrior", "WARRIOR", 1 }

-- The toggles only show on tabs with gear (Professions too, for what a recipe makes)
UI:SetMode("wishlist")
check(not UI.toggles.myClass:IsShown(), "no loot filters on the Wishlist")
UI:SetMode("professions")
check(UI.toggles.myClass:IsShown(), "loot filters on Professions")
UI:SetMode("dungeons")
check(UI.toggles.myClass:IsShown() and UI.toggles.hideClassic:IsShown(), "loot filters on Instances")
UI:SetMode("home")
check(UI.toggles.myClass:IsShown(), "and on For You")

-- the list rows of one part of a tab
local function PartRows(test)
	local out = {}
	for _, row in ipairs(ShownRows()) do
		if row.entry and not row.entry.heading and test(row.entry) then out[#out + 1] = row end
	end
	return out
end
local function IsSet(e) return e.pieces ~= nil end
local function IsPvP(e) return e.pieces == nil end

-- Sets
check(#ns.Sets > 20, "item sets (" .. #ns.Sets .. ")")
local valor
for _, st in ipairs(ns.Sets) do
	for _, id in ipairs(st.pieces) do check(ns.Items[id] ~= nil, "set piece bundled " .. id .. " (" .. st.name .. ")") end
	if st.id == 189 then valor = st end
end
check(valor and valor.name == "Battlegear of Valor" and #valor.pieces == 8 and #valor.bonuses > 0, "Battlegear of Valor")
UI:SetMode("sets")
check(UI.mode == "gear" and UI:Part() == "sets", "/fl sets opens the Gear tab on a set")
check(ShownRows()[1].name.text == "PvP" and PartRows(IsSet)[1].style == "icon", "Gear: PvP, then the sets, with icons")
check(#PartRows(IsSet) == #ns.Sets, "one row per set (" .. #PartRows(IsSet) .. ")")
UI:Select(valor)
check(UI.header.name.text == "Battlegear of Valor" and UI.header.meta.text:find("8 pieces", 1, true), "set header: " .. UI.header.meta.text)
for _, st in ipairs(ns.Sets) do
	UI:Select(st)
	check(not UI.header.meta.text:lower():find("item level", 1, true), "no item level in the header of " .. st.name)
end
UI:Select(valor)
check(#Entries("text") == #valor.bonuses and #Entries("item") == 8 and #Entries("wing") == 2, "a set's bonuses and pieces start open")
OpenAll()
check(#Entries("text") == #valor.bonuses and #Entries("item") == 8, "set bonuses and pieces")
local sourced = 0
for _, e in ipairs(Entries("item")) do
	if e.data.source and e.data.source ~= "No known source" then sourced = sourced + 1 end
end
check(sourced >= 6, "most Valor pieces say where they drop (" .. sourced .. ")")
local valorRow = RowFor(valor)
check(valorRow and valorRow.isMarked, "gold name: a Warrior can wear Valor")
MOCK.class = { "Mage", "MAGE", 8 }
UI:BuildList()
check(valorRow and not RowFor(valor).isMarked, "but not a Mage")
UI:ToggleFilter("myClass")
check(RowFor(valor) == nil and #PartRows(IsSet) < #ns.Sets, "My class hides sets a Mage can't wear")
UI:ToggleFilter("myClass")
MOCK.class = { "Warrior", "WARRIOR", 1 }
UI:Search("valor")
check((UI.searchTotal or 0) >= 8, "set search finds the Valor pieces by set name (" .. tostring(UI.searchTotal) .. ")")
UI:ClearSearch()
SlashCmdList.FOREVERLOOT("sets")
check(UI.mode == "gear" and UI:Part() == "sets", "/fl sets")

-- PvP: Premier gear, its upgrades, rank rewards and the battleground quartermasters
SlashCmdList.FOREVERLOOT("pvp")
check(UI.mode == "gear" and UI:Part() == "pvp" and #PartRows(IsPvP) == #ns.PvP and PartRows(IsPvP)[1].style == "icon",
	"/fl pvp, a list with icons")
for _, e in ipairs(ns.PvP) do
	for _, s in ipairs(e.sections) do
		check(s.side == 1 or s.side == 2, "a PvP section has a side: " .. e.name .. " " .. s.name)
		for _, id in ipairs(s.items) do check(ns.Items[id] ~= nil, "PvP item bundled " .. id .. " (" .. e.name .. ")") end
	end
end
for _, faction in ipairs({ "Alliance", "Horde" }) do
	MOCK.faction = faction
	for _, e in ipairs(ns.PvP) do
		UI:Select(e)
		OpenAll()
		local other = 0
		for _, w in ipairs(Entries("item")) do
			local fromOther = w.data.from:find(faction == "Alliance" and "Lady Palanseer" or "Captain Dirgehammer", 1, true)
			if fromOther then other = other + 1 end
		end
		check(#Entries("item") > 0 and other == 0, faction .. " sees its own " .. e.name .. " (" .. #Entries("item") .. " items)")
	end
end
MOCK.faction = "Alliance"
local hood = ns.TooltipLines(272457) -- Premier Magus Hood: Horde only
check(hood == nil, "an Alliance tooltip on a Horde Premier piece adds nothing")

-- "Drops from" lines on the game's item tooltips
local barb = 5191 -- Cruel Barb, Edwin VanCleef
local sources = ns.SourcesOf(barb)
check(#sources > 0 and sources[1].instance == R.DM, "Cruel Barb's sources")
GameTooltip:SetOwner(UIParent, "ANCHOR_CURSOR")
GameTooltip:SetItemByID(barb)
local joined = table.concat(GameTooltip.lines, "\n")
check(joined:find("Forever Loot", 1, true) and joined:find("Edwin VanCleef", 1, true), "item tooltip says who drops it")
local before = #GameTooltip.lines
GameTooltip:SetItemByID(barb)
check(#GameTooltip.lines == before, "the lines aren't added twice")
GameTooltip:SetOwner(UIParent, "ANCHOR_CURSOR")
GameTooltip:SetItemByID(2041)
check(table.concat(GameTooltip.lines, "\n"):find("Quest: ", 1, true), "quest rewards say which quest")
ItemRefTooltip:SetOwner(UIParent, "ANCHOR_CURSOR")
ItemRefTooltip:SetHyperlink("item:" .. barb)
check(table.concat(ItemRefTooltip.lines, "\n"):find("Edwin VanCleef", 1, true), "chat link tooltips too")
SlashCmdList.FOREVERLOOT("tooltip")
check(ns.db.tooltip == false, "/fl tooltip turns it off")
GameTooltip:SetOwner(UIParent, "ANCHOR_CURSOR")
GameTooltip:SetItemByID(barb)
check(not table.concat(GameTooltip.lines, "\n"):find("Forever Loot", 1, true), "and the lines are gone")
SlashCmdList.FOREVERLOOT("tooltip")
check(ns.db.tooltip == true, "/fl tooltip turns it back on")
-- The addon's own rows don't get the extra lines
UI:SetMode("dungeons")
UI:Select(R.DM)
UI:Paint()
local own
for i = 1, (UI.used.item or 0) do
	local r = UI.pools.item[i]
	if r:IsShown() and MOCK.cached[r.itemID] then own = r break end
end
if own then
	own.scripts.OnEnter(own)
	check(not table.concat(GameTooltip.lines, "\n"):find("Forever Loot", 1, true), "own item rows skip the source lines")
	own.scripts.OnLeave(own)
end

----------------------------------------------------------------------
-- The other tabs still work
----------------------------------------------------------------------
UI:SetMode("dungeons")
local pages = K.DungeonPages()
check(#ShownRows() == #pages + #ns.Raids + 2, "Instances lists every dungeon, or each of its wings, then the raids")
for _, d in ipairs(pages) do
	UI:Select(d)
	check(UI.current == d and UI.header.name.text == d.name, "select dungeon " .. d.name)
	check(UI.header.meta.text:find(K.LevelText(d), 1, true) ~= nil, "dungeon levels " .. d.name)
end

-- 1.17: Scarlet Monastery, Dire Maul, Stratholme and Blackrock Spire are a page per wing
local wingPages = { SM = 4, DIRE = 3, STRAT = 2, BRS = 2 }
for key, n in pairs(wingPages) do
	local d = ns.DungeonByKey[key]
	check(d.pages and #d.pages == n and RowFor(d) == nil and RowFor(d.pages[1]) ~= nil,
		key .. " is " .. n .. " wing pages in the list, not one")
	local onPages = 0
	for _, page in ipairs(d.pages) do
		UI:Select(page)
		local wings, bosses, own = 0, 0, 0
		for _, e in ipairs(UI.entries) do
			if e.kind == "wing" and not e.data.id:find(":quests$") and not e.data.id:find(":recorded$") and not e.data.id:find(":sets$") then
				wings = wings + 1
			end
		end
		for _, b in ipairs(page.bosses) do
			if b.wing == page.wing then own = own + 1 elseif b.wing then bosses = bosses + 1 end
		end
		onPages = onPages + own
		check(wings == 0 and bosses == 0 and Count("boss") == #page.bosses, page.name .. ": its bosses and the trash, no wing headers")
	end
	local winged = 0
	for _, b in ipairs(d.bosses) do if b.wing then winged = winged + 1 end end
	check(onPages == winged, key .. ": every boss is on its wing's page, once")
	UI:Select(d)
	check(UI.current and UI.current.parent == d, key .. " opens on one of its wings")
end
check(ns.DungeonByKey.BRS.pages[1].name == "Lower Blackrock Spire" and ns.DungeonByKey.DIRE.pages[1].name == "Dire Maul East"
	and ns.DungeonByKey.SM.pages[1].name == "Scarlet Monastery Graveyard", "wing pages go by their wing's name")
local eventWings = {}
for _, d in ipairs(ns.Dungeons) do
	for _, b in ipairs(d.bosses) do
		if b.tag == "Scourge Invasion event" and b.wing then eventWings[b.name] = b.wing end
	end
end
check(eventWings.Scorn == "Graveyard" and eventWings.Revanchion == "West" and eventWings.Balzaphon == "Service Entrance",
	"Scourge Invasion bosses are on the wing they walk in")

UI:Search("gloves")
check((UI.searchTotal or 0) > 0, "dungeon search still works")
local seen, twice = {}, nil
for _, g in ipairs(UI.searchGroups) do
	for _, r in ipairs(g.rows) do
		-- (Dire Maul has two quests with one name and the same rewards)
		if r.itemID then
			local k = r.itemID .. "|" .. tostring(r.from) .. "|" .. tostring(r.place and (r.place.quest and r.place.quest.id or r.place.boss))
			if seen[k] then twice = k end
			seen[k] = true
		end
	end
end
check(twice == nil, "a wing's search results aren't listed twice " .. tostring(twice))
UI:ClearSearch()

UI:SetMode("professions")
check(UI.mode == "professions" and #ShownRows() > 0 and #UI.entries > 0, "Professions tab")
UI:SetMode("wishlist")
check(UI.mode == "wishlist", "Wishlist tab")

-- 2.0: an instance's quests are on its page. Every page renders with every section open.
SlashCmdList.FOREVERLOOT("dungeons")
for _, e in ipairs(UI:Mode().Entries()) do
	if not e.heading then
		UI:Select(e)
		for _ = 1, 3 do
			for _, id in ipairs(UI.sectionIds) do UI.sections[id] = true end
			UI:Refresh()
		end
		check(UI.current == e and UI.header.name.text == e.name, "page with every section open: " .. e.name)
	end
end
MOCK.questsDone[65], MOCK.questLog[132] = true, "complete"
UI:Select(ns.DungeonByKey.DM)
local marks = {}
for _, e in ipairs(UI.entries) do if e.kind == "qline" and e.data.questID then marks[e.data.questID] = e.data.status end end
check(marks[65] == "done" and marks[132] == "active", "chain steps show your progress")
MOCK.questsDone, MOCK.questLog = {}, {}
local pinned = 0
for _, info in pairs(ns.QuestInfo) do if info.from and info.from[5] then pinned = pinned + 1 end end
check(pinned > 500, "quest givers have map spots (" .. pinned .. ")")

SlashCmdList.FOREVERLOOT("raids")
check(UI.mode == "instances" and UI:Part() == "raids", "/fl raids")
SlashCmdList.FOREVERLOOT("dungeons")
check(UI.mode == "instances" and UI:Part() == "dungeons", "/fl dungeons")
SlashCmdList.FOREVERLOOT("you")
check(UI.mode == "home", "/fl you")
SlashCmdList.FOREVERLOOT("help")
local helped = false
for _, m in ipairs(MOCK.printed) do if m:find("/fl raids", 1, true) then helped = true end end
check(helped, "help mentions /fl raids")
SlashCmdList.FOREVERLOOT("forget")
check(next(ns.db.learned) == nil, "/fl forget")

-- 1.14.0: the spec filter, armor by level, /fl export and the group sync's messages
do
local K, Spec = ns.UIKit, ns.Spec
local savedClass, savedLevel = MOCK.class, MOCK.level
MOCK.class, MOCK.level = { "Paladin", "PALADIN", 2 }, 60
ns.char.filters.myClass, ns.char.filters.spec = true, "holy"
check(Spec.Current() and Spec.Current().name == "Holy", "a Holy paladin's spec")
check(not K.Visible(19137) and K.Visible(18824), "a Holy paladin sees healing plate, not Strength plate")
ns.char.filters.spec = "retribution"
check(K.Visible(19137) and not K.Visible(18824), "Retribution the other way round")
ns.char.filters.spec = nil
check(K.Visible(19137) and K.Visible(18824), "any spec shows both")
check(Spec.RightArmor(19137, "WARRIOR", "plate"), "a level 60 warrior wears plate")
-- lighter armor: pre-raid pieces with stats he wants stay (Devilsaur Gauntlets, Savage Gladiator
-- Chain), outgrown leveling mail doesn't
check(Spec.RightArmor(15063, "WARRIOR", "leather") and Spec.RightArmor(11726, "WARRIOR", "mail"),
	"and still sees Devilsaur Gauntlets and Savage Gladiator Chain")
local levelingMail
for id, e in pairs(ns.Items) do
	local req
	for _, line in ipairs(e[7] or {}) do req = req or tonumber(line:match("^Requires Level (%d+)")) end
	if e[3] == "Mail Chest" and req and req < 40 and not e[8] and (not levelingMail or id < levelingMail) then levelingMail = id end
end
check(levelingMail and not Spec.RightArmor(levelingMail, "WARRIOR", "mail"), "but not mail he outgrew", levelingMail)
MOCK.level = 20
check(Spec.RightArmor(1, "WARRIOR", "mail") and Spec.ArmorAt("HUNTER", 20) == "leather" and Spec.ArmorAt("HUNTER", 40) == "mail",
	"and mail before 40, as hunters wear leather")
ns.char.filters.myClass = false
MOCK.class, MOCK.level = savedClass, savedLevel
ns.db.kills.DM = { edwinvancleef = 2 }
ns.db.learned.DM = { ["enc:edwinvancleef"] = { name = "Edwin VanCleef", items = { [5193] = 1 } } }
check(ns.Learn.Export():find(";DM:edwinvancleef=2:5193x1", 1, true), "/fl export writes kills and drops", ns.Learn.Export())
wipe(ns.db.kills)
wipe(ns.db.learned)
local parts = ns.Group.Encode({ 279047, 5193 }, "WARRIOR")
check(#parts == 1 and parts[1] == "W1:WARRIOR:1/1:409,5zbb", "a wishlist goes out in base 36", parts[1])
end

print(("smoke: %d passed, %d failed"):format(passed, failed))
if failed > 0 then error("smoke test failed") end
