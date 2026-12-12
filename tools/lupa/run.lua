-- Loads Forever Loot in TOC order against the mock and exercises every tab.
local DIR = ...
local passed, failed = 0, 0
local function check(cond, what, detail)
	if cond then
		passed = passed + 1
		print("PASS  " .. what)
	else
		failed = failed + 1
		print("FAIL  " .. what .. (detail ~= nil and ("  ->  " .. tostring(detail)) or ""))
	end
end

dofile(DIR .. "/wowmock.lua")
dofile(DIR .. "/../test/templates.lua")
-- Leatherworking is matched by name, Skinning by its skill line id, Tailoring (under a collapsed
-- header) only by id
MOCK.skills = { { "Professions", true }, { "Leatherworking", false, 125, 150 }, { "Skinning", false, 140, 150, 393 } }
MOCK.hiddenSkills = { { "Tailoring", false, 50, 75, 197 } }

local before = {}
for k in pairs(_G) do before[k] = true end

local ns = {}
-- The repo's ForeverLoot folder; FL_ADDON_DIR points the tests at another copy (the installed one, say)
local ADDON_DIR = os.getenv("FL_ADDON_DIR") or (DIR .. "/../../ForeverLoot/")
local toc = {}
for line in io.lines(ADDON_DIR .. "ForeverLoot.toc") do
	if line:match("%.lua$") then toc[#toc + 1] = line end
end
for _, file in ipairs(toc) do
	local fh = assert(io.open(ADDON_DIR .. file, "rb"))
	local src = fh:read("*a")
	fh:close()
	local chunk = assert(loadstring(src, "@" .. file))
	chunk("ForeverLoot", ns)
end
print("loaded " .. table.concat(toc, ", "))

MOCK.Fire("ADDON_LOADED", "ForeverLoot")
MOCK.Fire("PLAYER_LOGIN")
local UI = ns.UI
check(ns.db and ns.minimapButton, "boots and makes the minimap button")
check(table.concat(UI.modeOrder, ",") == "home,instances,gear,professions,wishlist", "all five tabs registered in order", table.concat(UI.modeOrder, ","))
local function tab(key)
	for _, t in ipairs(UI.tabs or {}) do if t.key == key then return t end end
end

---------------------------------------------------------------- helpers
-- Every row the Instances search can list: boss drops, then the quest rewards your faction, race
-- and class can get, in every dungeon and raid
local function rowsWhere(pred, list)
	local n = 0
	if not list then
		list = {}
		for _, d in ipairs(ns.Dungeons) do list[#list + 1] = d end
		for _, r in ipairs(ns.Raids) do list[#list + 1] = r end
	end
	for _, d in ipairs(list) do
		for _, b in ipairs(d.bosses) do
			for _, id in ipairs(b.loot) do
				if pred(ns.Items[id], id, b, d) then n = n + 1 end
			end
		end
		for _, q in ipairs(d.quests or {}) do
			if ns.QuestOpenToMe(q) then
				for _, id in ipairs(q.choices or {}) do if pred(ns.Items[id], id, nil, d) then n = n + 1 end end
				for _, id in ipairs(q.rewards or {}) do if pred(ns.Items[id], id, nil, d) then n = n + 1 end end
			end
		end
	end
	return n
end
local function recipesWhere(pred)
	local n = 0
	for _, p in ipairs(ns.Professions) do
		for _, rec in ipairs(p.recipes) do
			if pred(rec, p) then n = n + 1 end
		end
	end
	return n
end
local function entries(kind)
	local out = {}
	for _, e in ipairs(UI.entries or {}) do if e.kind == kind then out[#out + 1] = e end end
	return out
end
local function painted(kind)
	local out = {}
	for i = 1, UI.used[kind] or 0 do out[#out + 1] = UI.pools[kind][i] end
	return out
end
local function listRows()
	local out = {}
	for _, r in ipairs(UI.listRows) do if r:IsShown() then out[#out + 1] = r end end
	return out
end
-- Every section starts collapsed. This opens them level by level (a wing, then its bosses),
-- leaving an instance's quests and item sets closed unless `quests` is set.
local function openAll(quests)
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
-- Search results start collapsed too: the count is of the rows they hold once opened
local function search(text)
	UI.searchBox:Type(text)
	openAll()
	return #entries(UI.mode == "professions" and "recipe" or "item")
end

local gloves = rowsWhere(function(e) return e[3]:match(" Hands$") or e[1]:find("Gloves") end)
local hands = rowsWhere(function(e) return e[3]:match(" Hands$") end)
local leatherHands = rowsWhere(function(e) return e[3] == "Leather Hands" end)
local fingers = rowsWhere(function(e) return e[3] == "Finger" end)
local twoHandSwords = rowsWhere(function(e) return e[3] == "Two-Hand Sword" end)
local newItems = rowsWhere(function(e) return e[4] == 1 or e[4] == 3 or e[1]:find("%f[%a]New%f[%A]") end)

---------------------------------------------------------------- open (dungeons)
SlashCmdList.FOREVERLOOT("")
UI.loot._h = 422
check(UI.frame:IsShown() and UI.mode == "home" and tab("home").selected, "/fl opens on For You")
tab("instances"):Click()
-- (at 25: Shadowfang Keep, 22-30, is the one whose middle level is nearest)
check(UI.mode == "instances" and UI.current and UI.current.key == "SFK", "Instances opens on the dungeon at your level nearest its middle",
	UI.current and UI.current.key)
UI:Select(ns.DungeonByKey.RFC)
check(#listRows() == #ns.UIKit.DungeonPages() + #ns.Raids + 2, "list shows every dungeon, or each of its wings, then the raids", #listRows())
check(UI.header.wowhead == nil and not UI.header.clear:IsShown(), "no Wowhead button, and no Clear search outside a search")
check(#entries("item") == 0 and #entries("boss") == #UI.current.bosses, "RFC lists its bosses, collapsed", #entries("item"))
openAll()
-- (the ones in view, and a little past it, are painted)
local inView = 0
for _, e in ipairs(entries("item")) do if e.y <= UI.loot:GetHeight() + 60 then inView = inView + 1 end end
check(#entries("item") == 12 and inView > 0 and #painted("item") == inView, "opened, RFC shows its 12 drops", #entries("item") .. ", " .. inView)
check(tab("instances").selected and not tab("home").selected, "Instances tab is highlighted")
check(listRows()[1].style == "heading" and listRows()[1].name:GetText() == "Dungeons" and listRows()[2].style == "art"
	and listRows()[2].art:GetTexture() == ns.InstanceArt[listRows()[2].entry.key][1],
	"a Dungeons heading; each dungeon has its picture")

---------------------------------------------------------------- dungeon search
local n = search("gloves")
check(UI:IsSearching() and UI.listKey == "instances:search", "typing switches to search mode")
-- (the total counts quests named for gloves too)
check(n == gloves and UI.searchTotal >= gloves and UI.searchTotal < gloves + 5, "\"gloves\" finds every Hands drop plus glove patterns",
	n .. " vs " .. gloves)
local allRow = listRows()[1]
check(allRow.entry == nil and allRow.name:GetText() == "All instances" and allRow.count:GetText() == tostring(UI.searchTotal),
	"list starts with All instances and the total")
local sum = 0
for i, r in ipairs(listRows()) do if i > 1 then sum = sum + tonumber(r.count:GetText()) end end
check(sum == UI.searchTotal, "per-instance counts add up", sum)
check(UI.header.clear:IsShown(), "search results have the Clear search button")
local itemsPainted = painted("item")
check(#itemsPainted > 0 and #itemsPainted < 30, "only the rows in view get widgets", #itemsPainted)
for _, row in ipairs(itemsPainted) do
	-- (a quest's rewards are under its line, without one)
	if not (row.entry.place and row.entry.place.quest) then
		assert(row.sourceText and row.source:IsShown() and not row.pct:IsShown(), "rows show the boss column")
	end
end
check(search("glove") == gloves and search("GLOVES") == gloves and search("hands") == hands, "singular and caps agree; \"hands\" is the slot only")

search("gloves")
UI:SetFilter("kind", "leather")
-- (the groups opened for "gloves" stay open when a dropdown narrows it)
check(#entries("item") > 0 and #entries("wing") > 0, "a filtered search keeps the groups that were open")
openAll()
check(#entries("item") == leatherHands, "Type: Leather narrows gloves to leather", #entries("item") .. " vs " .. leatherHands)
check(search("leather gloves") == leatherHands, "\"leather gloves\" text matches too")
local slotMenu = UI.filterButtons.slot
local shownOptions, titles = 0, 0
for _, o in ipairs(slotMenu:MockOptions()) do
	if o.kind == "radio" then shownOptions = shownOptions + 1 elseif o.kind == "title" then titles = titles + 1 end
end
check(slotMenu:IsMenuOpen() and shownOptions == 21 and titles == 3, "dungeon slot menu has 21 choices under 3 titles", shownOptions)
slotMenu:MockPick("finger")
check(not slotMenu:IsMenuOpen() and UI.filter.slot == "finger" and UI.header.meta:GetText() == "No matches", "picking Finger with leather gloves finds nothing")
check(slotMenu.Text:GetText() == "Slot: Finger", "the dropdown shows what's picked", slotMenu.Text:GetText())
check(#entries("note") == 2, "no-match notes shown")
UI.filterButtons.kind:MockPick("All types")
check(UI.filterButtons.kind.Text:GetText() == "All types", "All types clears the Type filter")
UI.searchBox:Type("")
openAll()
check(UI:IsSearching() and #entries("item") == fingers, "Slot: Finger alone lists every ring", #entries("item") .. " vs " .. fingers)
UI:SetFilter("slot", nil)

search("gloves")
local second = listRows()[2]
second:Click()
local focus = second.entry
local expect
for _, g in ipairs(UI.searchGroups) do
	if g.entry == focus then
		expect = 0
		for _, r in ipairs(g.rows) do if r.itemID then expect = expect + 1 end end
	end
end
check(UI.filter.focus == focus and #entries("item") == expect, "clicking a dungeon narrows results to it", #entries("item") .. " vs " .. tostring(expect))
search("gloves")
listRows()[2]:Click()
UI.header.clear:Click()
check(not UI:IsSearching() and UI.listKey == "instances:entries" and UI.current == focus, "Clear search opens the dungeon you narrowed to")
check(UI.searchBox:GetText() == "" and UI.searchBox.Instructions:IsShown(), "search box reset with its hint back")

local a, b, c = search("two hand sword"), search("two-handed sword"), search("2h sword")
check(a == twoHandSwords and b == a and c == a, "two hand / two-handed / 2h sword agree", a .. " " .. b .. " " .. c)
check(search("rings") == fingers, "\"rings\" is exactly the Finger slot")
check(search("new") == newItems, "\"new\" lists everything new in Forever", UI.searchTotal .. " vs " .. newItems)

-- No more 300-row cap: everything is listed, but only what's in view is drawn
local wide = search("st")
-- (the total counts the quests found by name too)
check(wide > 300 and wide <= UI.searchTotal, "broad searches list every match", wide)
local firstPainted = painted("item")[1].entry.itemID
UI.loot:ScrollTo(UI.loot:GetVerticalScrollRange())
local lastEntry = entries("item")[#entries("item")]
local seenLast = false
for _, row in ipairs(painted("item")) do if row.entry == lastEntry.data then seenLast = true end end
check(seenLast and painted("item")[1].entry.itemID ~= firstPainted and #painted("item") < 30, "scrolling to the bottom draws the last rows")

-- Recorded loot still shows up
MOCK.itemInstant[900001] = { 900001, "Armor", "Leather", "INVTYPE_HAND", 133, 4, 2 }
MOCK.itemInfo[900001] = { "Test Recorded Handwraps", "|cff0070dd|Hitem:900001|h[Test]|h|r", 3 }
ns.db.learned.DM = { ["npc:646"] = { name = "Mr. Smite", items = { [900001] = 2, [5196] = 1 } } }
check(search("gloves") == gloves + 1, "recorded gloves add one row")
check(search("seen") == 1, "\"seen\" lists what you recorded")
wipe(ns.db.learned)

-- Tooltips and live item data
search("gloves")
local first = painted("item")[1]
first:GetScript("OnEnter")(first)
check(table.concat(GameTooltip.lines, "\n"):find("Drops from ", 1, true), "item tooltip says which boss drops it")
first:GetScript("OnLeave")(first)
MOCK.Fire("GET_ITEM_INFO_RECEIVED", first.itemID, true)
MOCK.RunTimers()
check(true, "item-data refresh runs over painted rows")
UI:ClearSearch()
local function sectionWidget(text)
	for _, w in ipairs(painted("wing")) do if w.text:GetText() == text then return w end end
end
-- Scarlet Monastery is a page per wing: each lists its own bosses and the dungeon's trash, collapsed,
-- with no wing headers (the one section left is its quests)
local smDungeon = ns.DungeonByKey.SM
UI:Select(smDungeon.pages[1])
local graveyard = 0
for _, b in ipairs(smDungeon.bosses) do if b.wing == "Graveyard" or b.trash then graveyard = graveyard + 1 end end
check(UI.current.name == "Scarlet Monastery Graveyard" and #entries("boss") == graveyard and #entries("item") == 0,
	"Scarlet Monastery Graveyard lists its own bosses and the trash, collapsed", #entries("boss") .. " vs " .. graveyard)
do
	local sections = {}
	for _, e in ipairs(entries("wing")) do sections[#sections + 1] = e.data.id end
	check(table.concat(sections, ",") == "d:SM:quests" or table.concat(sections, ",") == "d:SM:quests,d:SM:Graveyard:sets",
		"a wing page has no wing headers, only its quests (and its item sets)", table.concat(sections, ","))
end
check(UI.header.meta:GetText():find("Levels 26-36", 1, true) and UI.header.link:IsShown(),
	"its header has the wing's levels and the link to the dungeon's quests", UI.header.meta:GetText())
UI.header.link:Click()
check(UI.mode == "instances" and UI.current == smDungeon.pages[1] and UI.sections["d:SM:quests"] and #entries("quest") > 0,
	"the link opens the page's Quests section")
UI:GoBack()
check(UI.mode == "instances" and UI.current == smDungeon.pages[1], "Back returns to the Graveyard")
for _, d in ipairs(ns.UIKit.DungeonPages()) do UI:Select(d); openAll(true) end
check(true, "every dungeon view renders, every section open")
wipe(UI.sections)   -- back to everything collapsed

---------------------------------------------------------------- professions tab
tab("professions"):Click()
check(UI.mode == "professions" and tab("professions").selected and not tab("instances").selected, "Professions tab switches and highlights")
check(#listRows() == #ns.Professions and #ns.Professions == 11, "list shows the 11 professions", #listRows())
check(listRows()[1].style == "icon" and listRows()[1].art:GetTexture() == listRows()[1].entry.icon, "each profession has its icon")
check(UI.current and UI.current.name == "Leatherworking", "opens on your best crafting profession, not Skinning", UI.current and UI.current.name)
local lwRow
for _, r in ipairs(listRows()) do if r.entry and r.entry.name == "Leatherworking" then lwRow = r end end
check(lwRow and lwRow.isMarked and lwRow.levels:GetText() == tostring(#lwRow.entry.recipes), "known professions are marked (a gold name) with a recipe count")
lwRow:Click()
local lw = ns.ProfessionByKey.LW
check(UI.current == lw and UI.header.name:GetText() == "Leatherworking", "clicking a profession opens it")
print("  meta: " .. UI.header.meta:GetText())
check(UI.header.meta:GetText():find("Your skill 125/150", 1, true), "header shows your skill")
check(#entries("recipe") == 0 and #entries("wing") > 10, "groups start collapsed: only the headers show", #entries("recipe"))
local glovesHeader = sectionWidget("Gloves")
check(glovesHeader and glovesHeader.collapsed and glovesHeader.icon:GetAtlas() == "common-button-list-plus", "collapsed headers show a plus")
glovesHeader:GetScript("OnEnter")(glovesHeader)
check(GameTooltip.lines[2] and GameTooltip.lines[2]:find("Click to expand", 1, true), "header hint says what a click does")
glovesHeader:GetScript("OnLeave")(glovesHeader)
glovesHeader:Click()
local lwGloves = 0
for _, r in ipairs(lw.recipes) do
	local e = r.item and ns.Items[r.item]
	if e and e[3]:match("Hands$") then lwGloves = lwGloves + 1 end
end
check(#entries("recipe") == lwGloves, "clicking Gloves opens just that group", #entries("recipe") .. " vs " .. lwGloves)
glovesHeader = sectionWidget("Gloves")
check(not glovesHeader.collapsed and glovesHeader.icon:GetAtlas() == "common-button-list-minus", "open headers show a minus")
UI:Select(ns.ProfessionByKey.TAIL)
check(#entries("recipe") == 0, "another profession starts collapsed")
UI:Select(lw)
check(#entries("recipe") == lwGloves, "coming back keeps Gloves open")
MOCK.shift = true
sectionWidget("Head"):Click()
check(#entries("recipe") == 0, "shift-click collapses every group when any is open")
sectionWidget("Head"):Click()
MOCK.shift = false
check(#entries("recipe") == #lw.recipes and #lw.recipes > 500, "shift-click again opens them all", #entries("recipe"))
local function groupNames()
	local names, has = {}, {}
	for _, e in ipairs(entries("wing")) do
		names[#names + 1] = e.data.text
		has[e.data.text] = true
	end
	return names, has
end
local groups, has = groupNames()
print("  groups: " .. table.concat(groups, ", "))
check(groups[1] == "Head" and has.Chest and has.Legs and has.Gloves and not has.Apprentice, "grouped by type: Head first, with Chest, Legs, Gloves")
local counted, ordered, pure, current, last = 0, true, true, nil, nil
for _, e in ipairs(UI.entries) do
	if e.kind == "wing" then
		current, last = e.data.text, nil
	elseif e.kind == "recipe" then
		counted = counted + 1
		local sk = e.data.recipe.skill or 9999
		if last and sk < last then ordered = false end
		last = sk
		if current == "Gloves" then
			local it = ns.Items[e.data.recipe.item or 0]
			if not (it and it[3]:match("Hands$")) then pure = false end
		end
	end
end
check(counted == #lw.recipes, "every recipe appears exactly once", counted)
check(ordered, "recipes stay in skill order inside each group")
check(pure, "the Gloves group holds only hand items")
check(#painted("recipe") > 0 and #painted("recipe") < 20, "only visible recipe rows get widgets", #painted("recipe"))

-- A row: name, skill color, source, materials
local row = painted("recipe")[1]
local rec = row.entry.recipe
print(("  first row: %s | skill %s | %s | %s"):format(row.name:GetText(), row.skill:GetText(), row.src:GetText(), row.mats:GetText()))
check(row.mats:GetText():find(ns.Items[rec.mats[1]][1], 1, true), "materials line names the reagents")
check(row.skill:GetText() == tostring(rec.skill), "skill number shown")
-- skill colors at 125: a recipe above that is out of reach (red)
local far
for _, e in ipairs(entries("recipe")) do if e.data.recipe.skill and e.data.recipe.skill > 125 then far = e break end end
UI.loot:ScrollTo(far.y)
local farRow
for _, r in ipairs(painted("recipe")) do if r.entry == far.data then farRow = r end end
-- (the page draws each color as an ink of the same hue)
local red = ns.COLORS.red
check(farRow and farRow.skill._textColor[1] == red[1] and farRow.skill._textColor[2] == red[2], "recipes above your skill show red")
local grey
for _, e in ipairs(entries("recipe")) do
	local cl = e.data.recipe.colors
	if cl and cl[4] <= 125 and e.data.recipe.skill and e.data.recipe.skill <= 125 then grey = e break end
end
UI.loot:ScrollTo(grey.y)
local greyOk = false
for _, r in ipairs(painted("recipe")) do
	if r.entry == grey.data and r.skill._textColor[1] == 0.5 then greyOk = true end
end
check(greyOk, "recipes you've outgrown show grey")

-- Tooltip
UI.loot:ScrollTo(0)
row = painted("recipe")[2]
MOCK.bags[row.entry.recipe.mats[1]] = 7
row:GetScript("OnEnter")(row)
local tip = table.concat(GameTooltip.lines, "\n")
print("  tooltip:\n    " .. tip:gsub("\n", "\n    "))
check(tip:find("Materials", 1, true) and tip:find("you have 7", 1, true), "tooltip lists materials and what you carry")
check(tip:find("to learn", 1, true), "tooltip says the skill it needs")
row:GetScript("OnLeave")(row)

-- Clicks
row:Click()
check(MOCK.popup and MOCK.popup.which == "FOREVERLOOT_WOWHEAD_LINK" and MOCK.popup.data.url:find("spell=" .. row.entry.recipe.id, 1, true)
	and MOCK.popup:GetEditBox():GetText() == MOCK.popup.data.url, "click gives the recipe's Wowhead link in the game's popup")
MOCK.popup = nil

-- Enchants make no item
UI:Select(ns.ProfessionByKey.ALCH)
local alchGroups, alchHas = groupNames()
print("  alchemy: " .. table.concat(alchGroups, ", "))
check(alchHas.Potions and alchHas.Elixirs and alchHas.Flasks, "Alchemy groups potions, elixirs and flasks")
local ench = ns.ProfessionByKey.ENCH
UI:Select(ench)
local enchGroups, enchHas = groupNames()
print("  enchanting: " .. table.concat(enchGroups, ", "))
local bracerAt, chestAt
for i, g in ipairs(enchGroups) do
	if g == "Bracer Enchants" then bracerAt = i elseif g == "Chest Enchants" then chestAt = i end
end
check(bracerAt and chestAt and chestAt < bracerAt, "enchants group by the slot they go on, in sheet order")
MOCK.shift = true
painted("wing")[1]:Click()
MOCK.shift = false
local enchantEntry
for _, e in ipairs(entries("recipe")) do if not e.data.recipe.item and e.data.recipe.slot then enchantEntry = e break end end
UI.loot:ScrollTo(enchantEntry.y)
local enchantRow
for _, r in ipairs(painted("recipe")) do if r.entry == enchantEntry.data then enchantRow = r end end
check(enchantRow and enchantRow.type:GetText() == "" and enchantRow.name:GetText() == enchantEntry.data.recipe.name,
	"enchants show their own name (no Enchant under an enchants group: it would repeat it)")
MOCK.links = {}
MOCK.shift = true
enchantRow:Click()
MOCK.shift = false
check(MOCK.links[1] and MOCK.links[1]:find("Hspell:" .. enchantEntry.data.recipe.id, 1, true), "shift-click links an enchant as a spell")
enchantRow:GetScript("OnEnter")(enchantRow)
check(table.concat(GameTooltip.lines, "\n"):find(enchantEntry.data.recipe.desc or enchantEntry.data.recipe.name, 1, true), "enchant tooltip shows what it does")
enchantRow:GetScript("OnLeave")(enchantRow)

---------------------------------------------------------------- profession search
local function madeName(r) return r.item and ns.Items[r.item] and ns.Items[r.item][1] or "" end
local function usesMat(r, name)
	for i = 1, #r.mats, 2 do
		local e = ns.Items[r.mats[i]]
		if e and e[1] == name then return true end
	end
end
local copperBar = search("copper bar")
local usesCopper = recipesWhere(function(r) return usesMat(r, "Copper Bar") or madeName(r) == "Copper Bar" end)
print(("  \"copper bar\": %d results, %d use or make Copper Bar"):format(copperBar, usesCopper))
check(copperBar >= usesCopper and usesCopper > 10, "\"copper bar\" finds every recipe that uses or makes it")
local smelt = false
for _, g in ipairs(UI.searchGroups) do
	for _, r in ipairs(g.rows) do if r.recipe.name == "Smelt Copper" then smelt = true end end
end
check(smelt, "including Smelt Copper in Mining")
check(listRows()[1].name:GetText() == "All professions", "search list starts with All professions")
local openCount = #entries("recipe")
check(openCount == UI.searchTotal, "search results start open")
local hiddenRows = #UI.searchGroups[1].rows
painted("wing")[1]:Click()
check(#entries("recipe") == openCount - hiddenRows, "a search section collapses too")
search("copper")
search("copper bar")
check(#entries("recipe") == openCount, "a new search opens every section again")

UI.searchBox:Type("")
UI:SetFilter("slot", "hands")
local craftHands = recipesWhere(function(r)
	if r.item then local e = ns.Items[r.item]; return e and e[3]:match(" Hands$") and true end
	return r.slot == "hands"
end)
check(UI.searchTotal == craftHands and craftHands > 50, "Slot: Hands lists craftable gloves and glove enchants", UI.searchTotal .. " vs " .. craftHands)
UI:SetFilter("kind", "leather")
local leatherCraft = recipesWhere(function(r) local e = r.item and ns.Items[r.item]; return e and e[3] == "Leather Hands" end)
check(UI.searchTotal == leatherCraft, "plus Type: Leather lists leather gloves", UI.searchTotal .. " vs " .. leatherCraft)
UI:SetFilter("kind", nil)
UI:SetFilter("slot", nil)
local profOptions, consumableOption = 0, nil
for _, o in ipairs(UI.filterButtons.slot:MockOptions()) do
	if o.kind == "radio" then
		profOptions = profOptions + 1
		if o.data == "consumable" then consumableOption = o end
	end
end
check(consumableOption and profOptions == 23, "profession slot menu offers Consumable, Trade Goods and Bag", profOptions)
UI.filterButtons.slot:MockPick("consumable")
local consumables = recipesWhere(function(r)
	local e = r.item and ns.Items[r.item]
	return e and ({ Potion = 1, Elixir = 1, Flask = 1, Scroll = 1, ["Food & Drink"] = 1, Bandage = 1, Consumable = 1, ["Item Enhancement"] = 1 })[e[3]] and true
end)
check(UI.searchTotal == consumables and consumables > 100, "Slot: Consumable lists potions, food and bandages", UI.searchTotal .. " vs " .. consumables)

-- Switching tabs keeps the search words but drops a filter the other tab lacks
search("gloves")
tab("instances"):Click()
openAll()
check(UI:Part() == "dungeons" and UI.filter.slot == nil and UI.searchBox:GetText() == "gloves" and #entries("item") == gloves,
	"back on Dungeons the Consumable filter drops and gloves still search")
tab("professions"):Click()
openAll()
local craftGloves = #entries("recipe")
check(UI.mode == "professions" and craftGloves > 0, "and on Professions \"gloves\" lists craftable gloves", craftGloves)
local agiGloves = search("agility gloves")
check(agiGloves > 0 and agiGloves < craftGloves, "\"agility gloves\" narrows crafted gloves", agiGloves)
check(search("trainer") == recipesWhere(function(r) return r.src == "Trainer" end), "\"trainer\" lists trainer recipes")
check(search("new leatherworking") == recipesWhere(function(r, p) return p.key == "LW" and r.status == "new" end), "\"new leatherworking\" lists Forever's new patterns")

-- Narrow to one profession, then clear back into it
search("bracers")
local profRow = listRows()[2]
profRow:Click()
check(UI.filter.focus == profRow.entry, "clicking a profession narrows the results")
UI.header.clear:Click()
check(not UI:IsSearching() and UI.current == profRow.entry, "Clear search opens that profession")

-- Skill changes repaint
UI:Select(lw)
MOCK.skills[2][3] = 140
MOCK.Fire("SKILL_LINES_CHANGED")
check(UI.header.meta:GetText():find("Your skill 140/150", 1, true), "skill changes show up", UI.header.meta:GetText())

-- Live item data refresh over recipe rows
MOCK.Fire("GET_ITEM_INFO_RECEIVED", (painted("recipe")[1] or {}).itemID or 2318, true)
MOCK.RunTimers()
check(true, "item-data refresh runs over recipe rows")

-- A profession with a single group starts collapsed like the rest, and opens on click
UI:Select(ns.ProfessionByKey.SKIN)
check(#entries("wing") == 1 and #entries("recipe") == 0, "a profession with one group starts collapsed too")
openAll()
check(#entries("recipe") == #ns.ProfessionByKey.SKIN.recipes, "and opens to every recipe")

-- Every profession renders
for _, p in ipairs(ns.Professions) do UI:Select(p); openAll(true) end
check(true, "every profession view renders, every section open")
wipe(UI.sections)   -- back to everything collapsed

---------------------------------------------------------------- wishlist
local function chatHas(text) return (MOCK.chat[#MOCK.chat] or ""):find(text, 1, true) ~= nil end
check(#UI.tabs == 5 and tab("wishlist").tooltipText == "Wishlist", "there's a Wishlist tab")

-- Right-click a dungeon drop
tab("instances"):Click()
UI:ClearSearch()
UI:Select(ns.DungeonByKey.DM)
openAll()
local dmRow = painted("item")[1]
local wantedID = dmRow.itemID
dmRow:GetScript("OnEnter")(dmRow)
check(table.concat(GameTooltip.lines, "\n"):find("Right-click to add it to your wishlist", 1, true), "item tooltips say how to add it")
dmRow:GetScript("OnLeave")(dmRow)
dmRow:Click("RightButton")
check(ns.Wishlist.IsWanted(wantedID) and chatHas("is on your wishlist"), "right-click puts a drop on the wishlist")
local marked
for _, r in ipairs(painted("item")) do if r.itemID == wantedID then marked = r end end
check(marked and marked.wanted:IsShown() and marked.wanted:GetAtlas() == "auctionhouse-icon-favorite", "wanted rows get the favorite star")
check(ForeverLootCharDB.wishlist[wantedID] ~= nil, "the list is saved per character")
marked:GetScript("OnEnter")(marked)
check(table.concat(GameTooltip.lines, "\n"):find("On your wishlist", 1, true), "and their tooltip says so")
marked:GetScript("OnLeave")(marked)

-- Right-click a recipe: its item goes on the list
tab("professions"):Click()
UI:Select(lw)
openAll()
local recipeRow
for _, r in ipairs(painted("recipe")) do if r.entry.recipe.item then recipeRow = r break end end
local craftedID = recipeRow.entry.recipe.item
recipeRow:Click("RightButton")
local recipeMarked
for _, r in ipairs(painted("recipe")) do if r.entry.recipe.item == craftedID then recipeMarked = r end end
check(ns.Wishlist.IsWanted(craftedID) and recipeMarked.wanted:IsShown(), "right-click puts a recipe's item on it too")
UI:Select(ns.ProfessionByKey.ENCH)
openAll()
local enchantOnly
for _, r in ipairs(painted("recipe")) do if not r.entry.recipe.item then enchantOnly = r break end end
enchantOnly:Click("RightButton")
check(ns.Wishlist.Count() == 2 and chatHas("can't go on the wishlist"), "enchants make no item, so they can't be added")

-- The Wishlist tab
tab("wishlist"):Click()
check(UI.mode == "wishlist" and UI.current and UI.current.name == "Everything", "the Wishlist tab opens on everything")
print("  meta: " .. UI.header.meta:GetText())
check(UI.header.name:GetText() == "Wishlist" and UI.header.meta:GetText():find("2 items", 1, true), "header counts the list")
local wrows = listRows()
check(wrows[1].name:GetText() == "Everything" and wrows[1].sub:GetText() == "2 items", "list starts with Everything")
check(wrows[2].entry == ns.DungeonByKey.DM and wrows[3].entry == lw and #wrows == 3, "then each source, dungeons first")
-- Everything is grouped by slot, in character-sheet order
local slotOrder = { Head = 1, Neck = 2, Shoulder = 3, Back = 4, Chest = 5, Wrist = 6, Hands = 7, Waist = 8, Legs = 9, Feet = 10,
	Finger = 11, Trinket = 12, ["Main Hand"] = 13, ["Off Hand"] = 14, Ranged = 15, Other = 16 }
local wishWings, inOrder = entries("wing"), true
for i, e in ipairs(wishWings) do
	if not slotOrder[e.data.text] or (i > 1 and slotOrder[e.data.text] <= slotOrder[wishWings[i - 1].data.text]) then inOrder = false end
end
check(#entries("item") == 2 and #entries("recipe") == 0 and #wishWings >= 1 and inOrder, "its slot groups start open, in sheet order",
	#wishWings > 0 and wishWings[1].data.text)
openAll()
check(#entries("item") == 2 and #entries("recipe") == 0, "opened: a row per item, the crafted one too")
local function wishRow(id)
	for _, r in ipairs(painted("item")) do if r.itemID == id then return r end end
end
local wishItem = wishRow(wantedID)
check(wishItem and wishItem.sourceText and wishItem.source:IsShown(), "drops show which boss has them")
check(wishRow(craftedID) and wishRow(craftedID).sourceText == "Leatherworking", "a crafted one, which profession makes it")

MOCK.bags[wantedID] = 1
MOCK.Fire("BAG_UPDATE_DELAYED")
MOCK.RunTimers()
wishItem = wishRow(wantedID)
check(wishItem.badge:IsShown() and wishItem.badge:GetText() == "Owned", "items you carry show Owned")
check(UI.header.meta:GetText():find("1 owned", 1, true), "and the header counts them")
MOCK.bags[wantedID] = nil
MOCK.equipped[craftedID] = true
UI:Refresh()
check(wishRow(craftedID).badge:GetText() == "Owned", "so do items you're wearing")
MOCK.equipped[craftedID] = nil
listRows()[3]:Click()
openAll()
check(UI.current == lw and #entries("recipe") == 1 and painted("recipe")[1].mats:GetText() ~= "", "a profession's entry shows the recipe and its materials")
UI:Select(listRows()[1].entry)

listRows()[2]:Click()
openAll()
check(UI.current == ns.DungeonByKey.DM and #entries("item") == 1 and #entries("recipe") == 0,
	"clicking a source shows just its items")
UI.searchBox:Type(ns.Items[craftedID][1])
openAll()
check(UI.searchTotal == 1 and #entries("recipe") == 1, "the search box searches the wishlist")
UI:ClearSearch()

-- "wanted" finds wishlist items on the other tabs
tab("instances"):Click()
check(search("wanted") == 1, "\"wanted\" finds your wishlist drops on the Dungeons tab")
UI.searchBox:Type("")

-- Alerts
local lootLink = "|cff0070dd|Hitem:" .. wantedID .. "::::::::|h[Wanted]|h|r"
MOCK.loot = { "|cffffffff|Hitem:2589::::::::|h[Linen Cloth]|h|r", lootLink }
MOCK.sounds = {}
MOCK.Fire("LOOT_OPENED")
check(chatHas("is in the loot") and MOCK.sounds[1] == 8959, "a wanted drop in the loot window gets an alert and a sound")
local chats = #MOCK.chat
MOCK.Fire("LOOT_OPENED")
check(#MOCK.chat == chats, "reopening the same loot doesn't repeat it")
MOCK.rolls[7] = "|cff0070dd|Hitem:" .. craftedID .. "::::::::|h[Crafted]|h|r"
MOCK.Fire("START_LOOT_ROLL", 7)
check(chatHas("is up for a roll"), "and so does a roll")
MOCK.loot = { MOCK.Secret() }
check(pcall(MOCK.Fire, "LOOT_OPENED"), "a secret loot link is skipped, not an error")
MOCK.loot = {}

-- Take things off from the Wishlist tab
tab("wishlist"):Click()
UI:Select(listRows()[1].entry)
openAll()
wishRow(wantedID):Click("RightButton")
check(not ns.Wishlist.IsWanted(wantedID) and #entries("item") == 1 and chatHas("is off your wishlist"), "right-click in the list takes it off")
check(UI.header.meta:GetText():find("1 item", 1, true) and listRows()[1].sub:GetText() == "1 item", "the counts follow")
ns.Wishlist.Toggle(987654)
UI:Refresh()
UI:BuildList()
local elsewhere, other = false, false
for _, r in ipairs(listRows()) do if r.entry and r.entry.name == "No known source" then elsewhere = true end end
for _, e in ipairs(entries("wing")) do if e.data.text == "Other" then other = true end end
check(elsewhere and other, "an item nothing lists goes under No known source, and under Other on Everything")
wipe(ns.char.wishlist)
UI:Select(listRows()[1].entry)
check(#entries("note") == 1 and UI.header.meta:GetText() == "Nothing on it yet", "an empty wishlist says so once, and how to add things")
ns.minimapButton:GetScript("OnEnter")(ns.minimapButton)
check(table.concat(GameTooltip.lines, "\n"):find("Wishlist: 0 items", 1, true), "the minimap tooltip counts the wishlist")
SlashCmdList.FOREVERLOOT("dungeons")
SlashCmdList.FOREVERLOOT("wishlist")
check(UI.mode == "wishlist", "/fl wishlist opens the tab")

---------------------------------------------------------------- slash commands and show/hide
SlashCmdList.FOREVERLOOT("dungeons")
check(UI:Part() == "dungeons", "/fl dungeons")
SlashCmdList.FOREVERLOOT("professions")
check(UI.mode == "professions", "/fl professions")
SlashCmdList.FOREVERLOOT("copper")
check(UI.searchBox:GetText() == "copper" and UI.mode == "professions" and UI.searchTotal > 0, "/fl copper searches the open tab")
UI.frame:Hide()
UI:Show()
check(UI.mode == "professions" and UI.searchBox:GetText() == "copper", "reopening keeps the tab and the search")
MOCK.instance = { "The Deadmines", "party", 1, "", 5, 0, false, 36 }
UI.frame:Hide()
UI:Show()
check(UI:Part() == "dungeons" and UI.current.key == "DM" and not UI:IsSearching(), "walking into a dungeon jumps to it")
MOCK.instance = { "Elwynn Forest", "none", 0, "", 0, 0, false, 0 }
check(ns.db.mode == "instances", "the tab is remembered")
SlashCmdList.FOREVERLOOT("help")
check(MOCK.chat[#MOCK.chat]:find("forget", 1, true), "/fl help prints help")
UI.filterButtons.kind:OpenMenu()
UI.frame:Hide()
check(not UI.filterButtons.kind:IsMenuOpen(), "closing the window closes an open menu")

---------------------------------------------------------------- 1.6.0: raids
local function wipeFilters() ns.char.filters.myClass, ns.char.filters.hideClassic = false, false end
wipeFilters()
SlashCmdList.FOREVERLOOT("raids")
check(UI.frame:IsShown() and UI:Part() == "raids" and tab("instances").selected, "/fl raids opens a raid on the Instances tab")
do
	local raidRows = {}
	for _, r in ipairs(listRows()) do if r.entry.isRaid then raidRows[#raidRows + 1] = r end end
	check(#raidRows == #ns.Raids, "the list shows every raid", #raidRows)
	check(raidRows[1].sub:GetText():find(ns.Raids[1].size .. " players", 1, true), "raid rows show the raid size", raidRows[1].sub:GetText())
end
local classicRow
for _, r in ipairs(listRows()) do if r.entry.isRaid and r.entry.status == "classic" then classicRow = r break end end
check(classicRow and classicRow.sub:GetText():find(ns.Colorize(ns.COLORS.grey, "Classic"), 1, true), "Classic raids are tagged Classic in grey")
check(UI.current == ns.Raids[1], "below 60 it opens on the first raid", UI.current and UI.current.key)
check(UI.toggles.myClass:IsShown() and UI.toggles.hideClassic:IsShown(), "the loot filters show on the Raids tab")
local naxx = ns.DungeonByKey.NAXX
UI:Select(naxx)
check(#entries("boss") == 0 and #entries("wing") >= 6, "Naxxramas's quarters start collapsed", #entries("wing"))
local mc = ns.DungeonByKey.MC
UI:Select(mc)
check(#entries("boss") == #mc.bosses, "a raid without wings lists every boss", #entries("boss") .. " vs " .. #mc.bosses)
UI:Select(ns.DungeonByKey.HYJAL)
check(UI.header.meta:GetText():find("20 players", 1, true), "a new raid shows its size",
	UI.header.meta:GetText())
UI.searchBox:Type("")
UI:SetFilter("slot", "trinket")
local raidTrinkets = rowsWhere(function(e) return e[3] == "Trinket" end)
check(UI.searchTotal == raidTrinkets and raidTrinkets > 20, "Slot: Trinket lists every dungeon and raid trinket", UI.searchTotal .. " vs " .. raidTrinkets)
UI:SetFilter("slot", nil)
for _, r in ipairs(ns.Raids) do UI:Select(r); openAll(true) end
check(true, "every raid view renders, every section open")
wipe(UI.sections)   -- back to everything collapsed

---------------------------------------------------------------- 1.6.0: dungeon quests and your faction
local qd, sideCount
for _, d in ipairs(ns.Dungeons) do
	local n = { 0, 0, 0 }
	for _, q in ipairs(d.quests or {}) do n[q.side] = n[q.side] + 1 end
	if n[1] > 0 and n[2] > 0 then qd, sideCount = d, n break end
end
tab("instances"):Click()
UI:ClearSearch()
MOCK.faction = "Alliance"
UI:Select(qd)
local questSection = "d:" .. qd.key .. ":quests"
check(UI:IsCollapsed(questSection) and #entries("quest") == 0, "a dungeon's quests start collapsed under QUESTS")
UI:ToggleSection(questSection)
check(#entries("quest") == sideCount[1] + sideCount[3], "an Alliance character sees Alliance and shared quests",
	#entries("quest") .. " vs " .. (sideCount[1] + sideCount[3]))
local hordeNote = false
for _, e in ipairs(entries("note")) do
	if e.data.text == (sideCount[2] == 1 and "1 quest for the Horde isn't shown." or (sideCount[2] .. " quests for the Horde aren't shown.")) then hordeNote = true end
end
check(hordeNote, "and a note counts the Horde quests left out")
local qEntry = entries("quest")[1]
UI.loot:ScrollTo(qEntry.y)
local qRow
for _, w in ipairs(painted("quest")) do if w.entry == qEntry.data then qRow = w end end
qRow:GetScript("OnEnter")(qRow)
local qTip = MOCK.TooltipText()
check(qTip:find(qEntry.data.quest.name, 1, true) and (qTip:find("Alliance only", 1, true) or qTip:find("Alliance and Horde", 1, true)),
	"a quest's tooltip names it and its side")
qRow:GetScript("OnLeave")(qRow)
check(qTip:find("Click to see where it starts, the quests before it and its rewards.", 1, true) and not qTip:find("Wowhead", 1, true),
	"its tooltip says a click opens it, and nothing about Wowhead")
local qRewards = #(qEntry.data.quest.choices or {}) + #(qEntry.data.quest.rewards or {})
check(#entries("item") == 0, "each quest starts collapsed")
qRow:Click()
check(not UI:IsCollapsed(qEntry.data.id) and #entries("item") == qRewards and qRow.toggle:GetAtlas() == "common-button-list-minus",
	"clicking a quest opens it to its rewards", #entries("item") .. " vs " .. qRewards)
qRow:Click()
check(UI:IsCollapsed(qEntry.data.id) and #entries("item") == 0, "and clicking again closes it")
MOCK.faction = "Horde"
UI:Refresh()
check(#entries("quest") == sideCount[2] + sideCount[3], "a Horde character sees the Horde ones instead")
MOCK.faction = "Alliance"
UI:Refresh()

---------------------------------------------------------------- 1.6.0: My class and Hide Classic
-- Independent of the addon's own rules: a rogue can't wear cloth, mail or plate, or use a shield
local BODY = { Head = true, Shoulder = true, Chest = true, Wrist = true, Hands = true, Waist = true, Legs = true, Feet = true }
local function rogueCant(e)
	if not e then return false end
	local material, slot = e[3]:match("^(%a+) (%a+)$")
	return (BODY[slot] and (material == "Cloth" or material == "Mail" or material == "Plate")) or e[3] == "Shield"
end
local dm = ns.DungeonByKey.DM
UI:Select(dm)
openAll()
local allItems = #entries("item")
MOCK.classFile = "ROGUE"
UI.toggles.myClass:Click()
check(ns.char.filters.myClass and UI.toggles.myClass:GetChecked(), "My class turns on, and is saved per character")
local afterClass, bad = #entries("item"), 0
for _, e in ipairs(entries("item")) do
	local it = ns.Items[e.data.itemID]
	if rogueCant(it) and not (it and it[8]) then bad = bad + 1 end
end
check(afterClass < allItems and bad == 0, "My class hides the cloth, mail and plate a rogue can't wear", allItems .. " -> " .. afterClass)
-- A boss whose drops a rogue can use none of gets a note instead
local blocked
for _, d in ipairs(ns.Dungeons) do
	for _, b in ipairs(d.bosses) do
		if not d.bosses[1].wing and #b.loot > 0 and not b.trash then
			local all = true
			for _, id in ipairs(b.loot) do
				local it = ns.Items[id]
				if not rogueCant(it) or (it and it[8]) then all = false end
			end
			if all then blocked = blocked or { d = d, b = b } end
		end
	end
end
if blocked then
	UI:Select(blocked.d)
	openAll()
	-- (1.16.0: it's dimmed and doesn't open; its count says why)
	local dimmed
	for _, e in ipairs(entries("boss")) do if e.data.name == blocked.b.name then dimmed = e.data end end
	check(dimmed and dimmed.empty and dimmed.id == nil and dimmed.tag:find("^0 of " .. #blocked.b.loot),
		"a boss with nothing for your class says the filter hid its " .. #blocked.b.loot .. " drops", dimmed and dimmed.tag)
end
UI:Select(dm)
UI.toggles.hideClassic:Click()
local classicLeft = 0
for _, e in ipairs(entries("item")) do
	local it = ns.Items[e.data.itemID]
	if it and it[4] == 2 then classicLeft = classicLeft + 1 end
end
check(ns.char.filters.hideClassic and classicLeft == 0, "Hide Classic takes out the Classic-only loot")
search("gloves")
-- (cloth from level 40 with no caster stat is lighter armor a rogue may still want)
local function preRaidCloth(e)
	local need
	for _, l in ipairs(e[7] or {}) do need = need or tonumber(l:match("^Requires Level (%d+)")) end
	for _, l in ipairs(e[7] or {}) do
		if l:find("Intellect", 1, true) or l:find("Spirit", 1, true) or l:find("spells", 1, true) then return false end
	end
	return e[3]:match("^Cloth ") and need and need >= 40
end
local cantGloves = 0
for _, e in ipairs(entries("item")) do
	local it = ns.Items[e.data.itemID]
	if rogueCant(it) and not it[8] and not preRaidCloth(it) then cantGloves = cantGloves + 1 end
end
check(UI.searchTotal < gloves and cantGloves == 0, "searches follow the filters too", UI.searchTotal .. " of " .. gloves)
UI:ClearSearch()
tab("wishlist"):Click()
check(not UI.toggles.myClass:IsShown(), "the Wishlist tab has no loot filters")
tab("instances"):Click()
UI.toggles.myClass:Click()
UI.toggles.hideClassic:Click()
check(not ns.char.filters.myClass and not ns.char.filters.hideClassic and #entries("item") == allItems, "turning both off brings everything back")

---------------------------------------------------------------- 1.6.0: sets
SlashCmdList.FOREVERLOOT("sets")
do
	local setRows = {}
	for _, r in ipairs(listRows()) do if r.entry.pieces then setRows[#setRows + 1] = r end end
	check(UI:Part() == "sets" and #setRows == #ns.Sets and setRows[1].style == "icon", "/fl sets lists every set, with icons", #setRows)
end
local defias = ns.Sets[1]
check(UI.current == defias and UI.header.name:GetText() == defias.name, "a rogue opens on the first set it can wear", UI.current and UI.current.name)
local meta = UI.header.meta:GetText()
check(meta:find(#defias.pieces .. " pieces", 1, true) and meta:find("Level " .. defias.level, 1, true) and meta:find("Leather", 1, true),
	"the header gives pieces, level and armor", meta)
check(#entries("text") == #defias.bonuses and #entries("item") == #defias.pieces and #entries("wing") == 2,
	"a set's bonuses and pieces start open")
UI:ToggleSection("set:" .. defias.id .. ":pieces")
UI:Select(ns.Sets[2])
UI:Select(defias)
check(#entries("item") == 0 and #entries("text") == #defias.bonuses, "and one you close stays closed")
UI:ToggleSection("set:" .. defias.id .. ":pieces")
openAll()
check(#entries("text") == #defias.bonuses and #entries("item") == #defias.pieces, "set bonuses, then one row per piece")
local sourced = 0
for _, e in ipairs(entries("item")) do if e.data.source and e.data.source ~= "No known source" then sourced = sourced + 1 end end
check(sourced == #defias.pieces, "every Defias piece says where it drops", sourced)
local piece = painted("item")[1]
piece:GetScript("OnEnter")(piece)
check(MOCK.TooltipText():find("Drops from ", 1, true), "a piece's tooltip names the boss")
piece:GetScript("OnLeave")(piece)
piece:Click("RightButton")
check(ns.Wishlist.IsWanted(piece.itemID), "right-click puts a set piece on the wishlist")
piece:Click("RightButton")
check(search("defias") >= #defias.pieces and UI.searchGroups[1].entry == defias, "searching a set's name finds its pieces")
UI:ClearSearch()
local classicSet
for _, st in ipairs(ns.Sets) do
	local all = true
	for _, id in ipairs(st.pieces) do if not (ns.Items[id] and ns.Items[id][4] == 2) then all = false end end
	if all then classicSet = st break end
end
if classicSet then
	local tagged = false
	for _, r in ipairs(listRows()) do if r.entry == classicSet and r.tag:GetText() == "Classic" then tagged = true end end
	check(tagged, "a set Forever has none of is tagged CLASSIC")
	UI.toggles.hideClassic:Click()
	local listed = false
	for _, r in ipairs(listRows()) do if r.entry == classicSet then listed = true end end
	check(not listed, "and Hide Classic takes it off the list")
	UI.toggles.hideClassic:Click()
end
UI.toggles.myClass:Click()
local rogueSets = #listRows()
check(rogueSets < #ns.Sets and rogueSets > 0, "My class keeps only the sets a rogue can wear", rogueSets .. " of " .. #ns.Sets)
UI.toggles.myClass:Click()
for _, st in ipairs(ns.Sets) do UI:Select(st); openAll(true) end
check(true, "every set view renders, every section open")
wipe(UI.sections)   -- back to everything collapsed

---------------------------------------------------------------- 1.6.0: where-it-comes-from lines on item tooltips
local bossDrop = dm.bosses[1].loot[1]
local lines, namesBoss = ns.TooltipLines(bossDrop), false
for _, l in ipairs(lines or {}) do if l[1] == dm.bosses[1].name and l[2]:find(dm.name, 1, true) then namesBoss = true end end
check(namesBoss, "an item's lines name the boss and dungeon it drops in")
local busiest, busiestN = nil, 0
for id in pairs(ns.Items) do
	local l = ns.TooltipLines(id)
	local last = l and l[#l][1]
	if last and last:match("^and %d+ more places$") then
		local n = tonumber(last:match("%d+"))
		if n > busiestN then busiest, busiestN = id, n end
	end
end
check(busiest and #ns.TooltipLines(busiest) == 4, "an item from many places gets three lines and \"and N more places\"", busiestN)
local bagSlot = CreateFrame("Frame")
GameTooltip:SetOwner(bagSlot)
GameTooltip:SetItemByID(bossDrop)
local function countLine(text)
	local n = 0
	for _, l in ipairs(GameTooltip.lines) do if l == text then n = n + 1 end end
	return n
end
check(countLine("Forever Loot") == 1 and MOCK.TooltipText():find(dm.bosses[1].name, 1, true), "a bag item's tooltip says where it drops")
GameTooltip:SetItemByID(bossDrop)
check(countLine("Forever Loot") == 1, "a tooltip that reports the item twice gets the lines once")
GameTooltip:SetOwner(bagSlot)
GameTooltip:SetItemByID(bossDrop)
check(countLine("Forever Loot") == 1, "and after it's cleared, once again")
ItemRefTooltip:SetOwner(UIParent)
ItemRefTooltip:SetItemByID(bossDrop)
check(MOCK.TooltipText(ItemRefTooltip):find("Forever Loot", 1, true), "chat link tooltips get them too")
local crafted
for _, rec in ipairs(ns.ProfessionByKey.LW.recipes) do
	if rec.item and rec.skill and #ns.SourcesOf(rec.item) == 1 then crafted = rec break end
end
GameTooltip:SetOwner(bagSlot)
GameTooltip:SetItemByID(crafted.item)
check(MOCK.TooltipText():find("Made by Leatherworking (" .. crafted.skill .. ")", 1, true), "crafted items say which profession makes them")
local questItem = qd.quests[1].choices and qd.quests[1].choices[1] or qd.quests[1].rewards and qd.quests[1].rewards[1]
if questItem then
	GameTooltip:SetOwner(bagSlot)
	GameTooltip:SetItemByID(questItem)
	check(MOCK.TooltipText():find("Quest: ", 1, true), "quest rewards name the quest")
end
GameTooltip:SetOwner(bagSlot)
check(pcall(GameTooltip.SetItemByID, GameTooltip, bossDrop, MOCK.Secret()) and countLine("Forever Loot") == 0, "a secret item id is skipped, not an error")
GameTooltip:SetOwner(bagSlot)
GameTooltip:SetItemByID(987654)
check(countLine("Forever Loot") == 0, "items with no known source get nothing")
SlashCmdList.FOREVERLOOT("tooltip")
GameTooltip:SetOwner(bagSlot)
GameTooltip:SetItemByID(bossDrop)
check(not ns.db.tooltip and countLine("Forever Loot") == 0, "/fl tooltip turns the lines off")
SlashCmdList.FOREVERLOOT("tooltip")
check(ns.db.tooltip, "and back on")
SlashCmdList.FOREVERLOOT("dungeons")
UI:Select(dm)
openAll()
local ownRow = painted("item")[1]
GameTooltip:SetOwner(ownRow)
GameTooltip:SetItemByID(ownRow.itemID)
check(countLine("Forever Loot") == 0, "the addon's own rows don't get the lines twice")

---------------------------------------------------------------- 1.6.0: wishlist with raid drops and quest rewards
wipe(ns.char.wishlist)
local raidDrop = mc.bosses[1].loot[1]
local rewardQuest
for _, q in ipairs(qd.quests) do if ns.QuestForPlayer(q) and q.choices and q.choices[1] then rewardQuest = q break end end
ns.Wishlist.Toggle(raidDrop)
if rewardQuest then ns.Wishlist.Toggle(rewardQuest.choices[1]) end
SlashCmdList.FOREVERLOOT("wishlist")
UI:Select(listRows()[1].entry)
openAll()
local sources, rewardRow = {}, nil
for _, r in ipairs(listRows()) do if r.entry then sources[r.entry] = true end end
for _, e in ipairs(entries("item")) do if e.data.source == "Quest reward" then rewardRow = e end end
check(sources[mc], "a raid drop shows under its raid")
check(not rewardQuest or (sources[qd] and rewardRow), "a quest reward shows under its dungeon as a quest reward")
wipe(ns.char.wishlist)

---------------------------------------------------------------- 1.6.0: every tab, every entry, every filter, a few searches
local errors = {}
local tries = 0
local function try(what, fn, ...)
	tries = tries + 1
	local ok, err = pcall(fn, ...)
	if not ok then errors[#errors + 1] = what .. ": " .. tostring(err) end
end
for _, key in ipairs(UI.modeOrder) do
	try("tab " .. key, UI.SetMode, UI, key)
	for _, combo in ipairs({ { false, false }, { true, false }, { false, true }, { true, true } }) do
		ns.char.filters.myClass, ns.char.filters.hideClassic = combo[1], combo[2]
		for _, class in ipairs({ "ROGUE", "PRIEST", "WARRIOR", "DRUID", "PALADIN" }) do
			MOCK.classFile = class
			UI:ClearSearch()
			try(key .. " list", UI.BuildList, UI)
			-- every section open (they start collapsed), drawn at the top and the bottom
			local function openAndScroll()
				openAll(true)
				UI.loot:ScrollTo(UI.loot:GetVerticalScrollRange())
				UI:Paint()
			end
			for _, entry in ipairs(UI:Mode().Entries()) do
				try(key .. " " .. tostring(entry.name), function() UI:Select(entry); openAndScroll() end)
			end
			for _, q in ipairs({ "gloves", "new", "classic", "agility", "a", "zzzz", "leather", "2h sword" }) do
				try(key .. " search " .. q, function() UI.searchBox:Type(q); openAndScroll() end)
			end
			try(key .. " slot filter", UI.SetFilter, UI, "slot", "finger")
			try(key .. " kind filter", UI.SetFilter, UI, "kind", "leather")
			UI:SetFilter("slot", nil)
			UI:SetFilter("kind", nil)
			UI.searchBox:Type("")
		end
	end
end
wipeFilters()
wipe(UI.sections)
MOCK.classFile = "ROGUE"
check(#errors == 0 and tries > 2500, "every tab, entry, filter and search renders for five classes (" .. tries .. " tries)", errors[1])

---------------------------------------------------------------- 1.6.0: other commands
SlashCmdList.FOREVERLOOT("minimap")
check(ns.db.minimap.hide and not ns.minimapButton:IsShown(), "/fl minimap hides the button")
SlashCmdList.FOREVERLOOT("minimap")
check(not ns.db.minimap.hide and ns.minimapButton:IsShown(), "and shows it again")
ns.db.window = { "TOPLEFT", "TOPLEFT", 10, -10 }
SlashCmdList.FOREVERLOOT("reset")
check(ns.db.window == nil and select(1, UI.frame:GetPoint(1)) == "CENTER", "/fl reset recenters the window")
ns.db.learned.DM = { ["npc:646"] = { name = "Mr. Smite", items = { [900001] = 1 } } }
SlashCmdList.FOREVERLOOT("forget")
check(next(ns.db.learned) == nil, "/fl forget clears recorded drops")

---------------------------------------------------------------- 1.6.1 fixes
-- Skills come from C_SkillInfo: by name, by skill line id, and by id under a collapsed header
SlashCmdList.FOREVERLOOT("professions")
UI:ClearSearch()
local marked = {}
for _, r in ipairs(listRows()) do if r.entry and r.isMarked then marked[r.entry.key] = true end end
check(marked.LW and marked.SKIN and marked.TAIL, "your professions come from C_SkillInfo, even under a collapsed header")
UI:Select(ns.ProfessionByKey.TAIL)
check(UI.header.meta:GetText():find("Your skill 50/75", 1, true), "and a collapsed one still shows your skill", UI.header.meta:GetText())
MOCK.skills[3][1] = "Kürschnerei"
MOCK.Fire("SKILL_LINES_CHANGED")
UI:Select(ns.ProfessionByKey.SKIN)
check(UI.header.meta:GetText():find("Your skill 140/150", 1, true), "a profession is found by its id, so other client languages work too")
MOCK.skills[3][1] = "Skinning"
MOCK.Fire("SKILL_LINES_CHANGED")

-- Enchant links go through C_Spell.GetSpellLink and ChatFrameUtil.InsertLink
UI:Select(ns.ProfessionByKey.ENCH)
openAll()
local enchantE
for _, e in ipairs(entries("recipe")) do if not e.data.recipe.item and e.data.recipe.slot then enchantE = e break end end
UI.loot:ScrollTo(enchantE.y)
local enchantW
for _, r in ipairs(painted("recipe")) do if r.entry == enchantE.data then enchantW = r end end
MOCK.links = {}
MOCK.shift = true
enchantW:Click()
check(MOCK.links[1] and MOCK.links[1]:find("Hspell:" .. enchantE.data.recipe.id, 1, true), "shift-clicking an enchant links it through ChatFrameUtil")
MOCK.chatOpen = false
enchantW:Click()
MOCK.shift = false
MOCK.chatOpen = true
check(MOCK.chat[#MOCK.chat]:find("open the chat box first", 1, true), "with the chat box closed it says to open it", MOCK.chat[#MOCK.chat])

-- Unknown loot after a boss kill counts only when it came off one of the encounter's own bosses
MOCK.instance = { "The Deadmines", "party", 1, "", 5, 0, false, 36 }
MOCK.Fire("ENCOUNTER_END", 9001, "Captain Nobody", 1, 5, 1, { { creatureID = 999001, creatureName = "Captain Nobody", remainingHealthPercent = 0 } })
MOCK.loot = { "|cff0070dd|Hitem:900111::::::::|h[Trash Blue]|h|r" }
MOCK.lootSources = { { "Creature-0-0-0-0-1726-0000000001", 1 } }
MOCK.Fire("LOOT_OPENED")
local enc = ns.db.learned.DM and ns.db.learned.DM["enc:captainnobody"]
check(not (enc and enc.items[900111]), "a blue from trash after a boss kill isn't credited to the boss")
MOCK.loot = { "|cff0070dd|Hitem:900112::::::::|h[Boss Blue]|h|r" }
MOCK.lootSources = { { "Creature-0-0-0-0-999001-0000000002", 1 } }
MOCK.Fire("LOOT_OPENED")
enc = ns.db.learned.DM and ns.db.learned.DM["enc:captainnobody"]
check(enc and enc.items[900112] == 1, "one off the encounter's own boss is")
wipe(ns.db.learned)
MOCK.loot, MOCK.lootSources = {}, {}
MOCK.instance = { "Elwynn Forest", "none", 0, "", 0, 0, false, 0 }

-- A wanted item several bosses drop is one row, with the others on its line
local multi, multiIn, multiBosses
for _, list in ipairs({ ns.Dungeons, ns.Raids }) do
	for _, d in ipairs(list) do
		local count = {}
		for _, b in ipairs(d.bosses) do
			if not (b.trash or b.unconfirmed) then
				for _, id in ipairs(b.loot) do count[id] = (count[id] or 0) + 1 end
			end
		end
		for id, c in pairs(count) do
			if c >= 2 and not multi then multi, multiIn, multiBosses = id, d, c end
		end
	end
end
wipe(ns.char.wishlist)
ns.Wishlist.Toggle(multi)
SlashCmdList.FOREVERLOOT("wishlist")
UI:Select(listRows()[1].entry)
openAll()
local wrow
for _, r in ipairs(listRows()) do if r.entry == multiIn then wrow = r end end
check(#entries("item") == 1 and wrow and wrow.sub:GetText() == "1 item", "an item " .. multiBosses .. " bosses drop is one wishlist row, counted once")
check(entries("item")[1] and entries("item")[1].data.source:find(" +" .. (multiBosses - 1), 1, true),
	"and its line names the others: " .. tostring(entries("item")[1] and entries("item")[1].data.source))
wipe(ns.char.wishlist)

-- Quest rewards only count as a source for the faction that can take the quest
local allianceOnly
for _, d in ipairs(ns.Dungeons) do
	for _, q in ipairs(d.quests or {}) do
		if q.side == 1 then
			for _, id in ipairs(q.choices or {}) do
				local only = true
				for _, s in ipairs(ns.SourcesOf(id)) do if not (s.kind == "quest" and s.quest.side == 1) then only = false end end
				if only and not allianceOnly then allianceOnly = id end
			end
		end
	end
end
MOCK.faction = "Horde"
check(allianceOnly and ns.TooltipLines(allianceOnly) == nil, "a Horde character's tooltip doesn't list an Alliance quest's reward")
MOCK.faction = "Alliance"
check(ns.TooltipLines(allianceOnly) ~= nil, "an Alliance one's does")

-- The Sets tab doesn't reopen a set the filters now hide
local plateSet
for _, st in ipairs(ns.Sets) do
	local first = st.pieces[1] and ns.Items[st.pieces[1]]
	if not plateSet and first and first[3]:match("^Plate ") and not first[8] then plateSet = st end
end
MOCK.classFile = "MAGE"
ns.char.filters.myClass = true
ns.db.lastSet = plateSet.id
local pick = UI.modes.sets.Default()
check(pick ~= plateSet, "a mage with My class on doesn't reopen " .. plateSet.name)
ns.char.filters.myClass = false
MOCK.classFile = "ROGUE"

---------------------------------------------------------------- 1.6.3: crafted sets, quest chains
-- Forever's tier sets are partly crafted: the recipes' versions of the pieces are listed too
local glory
for _, st in ipairs(ns.Sets) do if st.name == "Battlegear of Glory" then glory = st end end
check(glory, "a Forever tier set with crafted pieces is on the Sets tab")
if glory then
	SlashCmdList.FOREVERLOOT("sets")
	UI:Select(glory)
	openAll()
	local made = 0
	for _, e in ipairs(entries("item")) do if (e.data.from or ""):find("Made by ", 1, true) then made = made + 1 end end
	check(made > 0, "and its crafted pieces say which profession makes them", made)
end
-- wowtbc.gg's "Abominable Creatures/Unending Torment" is one quest per faction; Unending Torment's
-- four steps share its name and are listed once
local rol, torment = nil, {}
for _, d in ipairs(ns.Dungeons) do if d.key == "ROL" then rol = d end end
for _, q in ipairs(rol and rol.quests or {}) do if q.name == "Unending Torment" then torment[#torment + 1] = q end end
check(#torment == 1 and torment[1].choices and #torment[1].choices > 0, "a chain whose steps share a name is one quest, with its rewards", #torment)
MOCK.faction = "Horde"
local hordeLines = torment[1] and torment[1].choices and ns.TooltipLines(torment[1].choices[1])
MOCK.faction = "Alliance"
check(hordeLines ~= nil, "and a Horde character's tooltip lists that reward")
check(ns.Items[6340] and ns.Items[6340][4] == 0, "an original item Forever reworked (Fenrus' Hide) isn't marked new")

-- The window shares Blizzard's panels' layer, so the dressing room opens in front of it. Since build
-- 70291 GetFrameStrata can return a secret, which can't be compared, so look before comparing.
local windowStrata = UI.frame:GetFrameStrata()
check(not issecretvalue(windowStrata) and windowStrata == "MEDIUM", "the window is on Blizzard's panel layer")

-- (in a function of its own: Lua 5.1 allows 200 locals in a function)
;(function()
---------------------------------------------------------------- 1.7.0: quest status, chains and quest givers
local QI = ns.QuestInfo
local function resetQuests()
	MOCK.questsDone, MOCK.questLog, MOCK.level, MOCK.faction, MOCK.classFile = {}, {}, 25, "Alliance", "ROGUE"
	MOCK.race, MOCK.noPins, MOCK.waypoint, MOCK.superTracked = { "Human", "Human", 1 }, {}, nil, nil
end
resetQuests()
-- The data: every listed quest has chain data, and every quest a chain names is in it too
local listedIDs, missingInfo, missingPrev = 0, {}, {}
for _, list in ipairs({ ns.Dungeons, ns.Raids }) do
	for _, d in ipairs(list) do
		for _, q in ipairs(d.quests or {}) do
			if q.id then
				listedIDs = listedIDs + 1
				if not QI[q.id] then missingInfo[#missingInfo + 1] = q.id end
			end
		end
	end
end
for id, info in pairs(QI) do
	for _, alt in ipairs(info.prev or {}) do
		for _, p in ipairs(type(alt) == "table" and alt or { alt }) do
			if not QI[math.abs(p)] then missingPrev[#missingPrev + 1] = id .. "->" .. p end
		end
	end
	for _, p in ipairs(info.lead or {}) do if not QI[p] then missingPrev[#missingPrev + 1] = id .. "->" .. p end end
end
check(listedIDs > 500 and #missingInfo == 0, "every dungeon and raid quest has chain data", table.concat(missingInfo, ", "))
check(#missingPrev == 0, "every earlier quest a chain names has its own entry", table.concat(missingPrev, ", "))
-- No quest is listed that's really an item that starts one (the Head of Nefarian), or a Classic
-- leftover no one can pick up (Waking Naralex)
local fake = {}
for _, list in ipairs({ ns.Dungeons, ns.Raids }) do
	for _, d in ipairs(list) do
		for _, q in ipairs(d.quests or {}) do
			if q.id == 19002 or q.id == 19003 or q.id == 16782 or q.id == 1500 or q.id == 999 or q.id == 909 then fake[#fake + 1] = q.id end
		end
	end
end
check(#fake == 0, "no quest-starting items or unobtainable leftovers among the quests", table.concat(fake, ", "))
check(QI[95204] and QI[95204].from and QI[95204].from[1] == "item" and QI[95204].from[2] == "Crest of Lordaeron",
	"a Forever quest started by an item says which (Crest of Lordaeron)")

-- The Defias Brotherhood: seven quests, from Westfall to Stormwind and back
local defias = ns.QuestChain(166)
check(table.concat(defias, ",") == "65,132,135,141,142,155", "The Defias Brotherhood's chain, earliest first", table.concat(defias, ","))
check(ns.QuestStatus(166) == "locked", "with none of it done the last quest is locked")
local nextSteps = ns.QuestNextSteps(166)
check(#nextSteps == 1 and nextSteps[1].id == 65 and nextSteps[1].status == "ready", "and the next step is the first quest")
for _, id in ipairs({ 65, 132, 135, 141, 142 }) do MOCK.questsDone[id] = true end
MOCK.questLog[155] = true
nextSteps = ns.QuestNextSteps(166)
check(ns.QuestStatus(155) == "active" and #nextSteps == 1 and nextSteps[1].id == 155 and nextSteps[1].status == "active",
	"a step in your log is the next step")
MOCK.questLog[155], MOCK.questsDone[155] = nil, true
check(ns.QuestStatus(166) == "ready", "with the chain done it's available")
MOCK.level = 10
check(ns.QuestStatus(166) == "level", "below its level it says so", ns.QuestStatus(166))
MOCK.level = 25
MOCK.questLog[166] = true
check(select(2, ns.QuestStatus(166)) == false, "in your log, not complete")
-- With a quest's optional lead-in in your log (Researching the Corruption's), turning that in is the next step
MOCK.questLog[3765] = true
local leadSteps = ns.QuestNextSteps(1275)
check(ns.QuestStatus(1275) == "locked" and #leadSteps == 1 and leadSteps[1].id == 3765 and leadSteps[1].status == "active",
	"with its lead-in in your log, the next step is turning that in", leadSteps[1] and leadSteps[1].id)
MOCK.questLog[3765] = nil
MOCK.questLog[166] = "complete"
local st, complete = ns.QuestStatus(166)
check(st == "active" and complete == true, "in your log and complete")
MOCK.questLog[166], MOCK.questsDone[166] = nil, true
check(ns.QuestStatus(166) == "done", "turned in")
MOCK.faction = "Horde"
MOCK.questsDone = {}
check(ns.QuestStatus(166) == "other", "an Alliance quest isn't for a Horde character")
resetQuests()
-- Races and classes: The Tome of Valor is for Human and Dwarf paladins
check(QI[1649].races == 5 and QI[1649].classes == 2, "the data keeps race and class limits")
check(ns.QuestStatus(1649) == "other", "a Human rogue can't take a paladin quest")
MOCK.classFile = "PALADIN"
check(ns.QuestStatus(1649) == "ready", "a Human paladin can", ns.QuestStatus(1649))
MOCK.race = { "Night Elf", "NightElf", 4 }
check(ns.QuestStatus(1649) == "other", "a Night Elf paladin can't (no such thing, but the mask says no)")
resetQuests()
-- Taking one quest of a group closes the others; either one opens the next quest
MOCK.level = 60
MOCK.questsDone[3481] = true
check(ns.QuestStatus(4022) == "ready" and ns.QuestStatus(4023) == "ready", "both A Taste of Flame quests are open")
MOCK.questLog[4023] = true
local closed, by = ns.QuestStatus(4022)
check(closed == "closed" and by == 4023, "taking one closes the other")
MOCK.questLog[4023], MOCK.questsDone[4023] = nil, true
check(ns.QuestStatus(4024) == "ready" and table.concat(ns.QuestChain(4024), ",") == "4023",
	"the next quest follows the one you did", table.concat(ns.QuestChain(4024), ","))
MOCK.questsDone[4023] = nil
local taste = ns.QuestChain(4024)
check(taste[#taste] == 4022 and taste[#taste - 1] == 3481 and #taste > 2, "with neither done it follows the first, and the quests before that",
	table.concat(taste, ","))
-- A list needs every quest in it; a negative id needs that quest in your log
check(ns.QuestStatus(5742) == "locked", "Redemption needs all three earlier quests")
MOCK.questsDone[5542], MOCK.questsDone[5543] = true, true
check(ns.QuestStatus(5742) == "locked", "two of three isn't enough")
MOCK.questsDone[5544] = true
check(ns.QuestStatus(5742) == "ready", "all three opens it")
MOCK.faction = "Horde"
check(ns.QuestStatus(2842) == "locked", "Chief Engineer Scooty needs the quest before it in your log")
MOCK.questLog[2841] = true
check(ns.QuestStatus(2842) == "ready", "and opens while it is")
MOCK.questLog[2841], MOCK.questsDone[2841] = nil, true
check(ns.QuestStatus(2842) == "closed", "turned in without it, it's gone for good", ns.QuestStatus(2842))
resetQuests()

-- Reputation: the three Naxxramas attunements are one per standing with the Argent Dawn
MOCK.level = 60
check(ns.QuestStatus(9121) == "rep" and select(2, ns.QuestStatus(9121))[1] == 529, "a stranger to the Argent Dawn needs Honored first")
MOCK.rep[529] = 10000
check(ns.QuestStatus(9121) == "ready" and ns.QuestStatus(9122) == "rep" and ns.QuestStatus(9123) == "rep",
	"Honored opens the Honored one only")
MOCK.rep[529] = 25000
check(ns.QuestStatus(9121) == "closed" and ns.QuestStatus(9122) == "ready", "Revered closes it and opens the next")
MOCK.questLog[9122] = true
check(table.concat(ns.QuestChain(9033), ",") == "9122", "Echoes of War follows the attunement in your log", table.concat(ns.QuestChain(9033), ","))
MOCK.questLog[9122] = nil
-- the status says which standing and faction
check(ns.UIKit.QuestStatusText(ns.QuestStatus(9208)) == "Honored with Zandalar Tribe", "and says which standing with whom",
	ns.UIKit.QuestStatusText(ns.QuestStatus(9208)))
-- Profession skill: Hot Fiery Death needs Blacksmithing 275
table.insert(MOCK.hiddenSkills, { "Blacksmithing", false, 200, 300, 164 })
check(ns.QuestStatus(5103) == "skill" and ns.UIKit.QuestStatusText(ns.QuestStatus(5103)) == "Blacksmithing 275",
	"a blacksmith at 200 can't take Hot Fiery Death", ns.UIKit.QuestStatusText(ns.QuestStatus(5103)))
MOCK.hiddenSkills[#MOCK.hiddenSkills][3] = 280
check(ns.QuestStatus(5103) == "ready", "at 280 they can")
table.remove(MOCK.hiddenSkills)
-- Conditions made of quests join the earlier quests: Ramstein needs both, the Librams either
MOCK.faction = "Horde"
MOCK.questsDone[6135] = true
check(ns.QuestStatus(6163) == "locked", "Ramstein needs The Corpulent One too")
MOCK.questsDone[6136] = true
check(ns.QuestStatus(6163) == "ready", "with both done it's open")
MOCK.questsDone[7481] = true
check(ns.QuestStatus(7483) == "ready", "a Libram opens with either Elven Legends")
check(ns.QuestStatus(1318) == "special", "a quest that needs a buff says it needs something else")
resetQuests()
-- Forever's own level requirement wins over the vanilla one: A Fine Mess needs 20 in Forever, 24 in Classic
MOCK.level = 22
local fineMess
for _, q in ipairs(ns.DungeonByKey.GNOMER.quests) do if q.id == 2904 then fineMess = q end end
check(fineMess and fineMess.req == 20 and QI[2904].req == 20 and ns.QuestStatus(2904, fineMess) == "ready",
	"Forever's level 20 counts, not Classic's 24", ns.QuestStatus(2904, fineMess))
resetQuests()
-- Of two earlier quests, the chain takes the one you can do now, or the one in your log
MOCK.level = 60
local taste = ns.QuestChain(4024)
check(#taste == 1 and taste[1] == 4023, "A Taste of Flame goes through the one you can take now", table.concat(taste, ","))
MOCK.questLog[4022] = true
check(ns.QuestChain(4024)[#ns.QuestChain(4024)] == 4022, "or the one in your log")
resetQuests()
-- Wildeyes alone opens the Dreadsteed reagents (cMaNGOS's branch rule)
MOCK.classFile, MOCK.level = "WARLOCK", 60
for _, id in ipairs({ 7562, 7563, 7564 }) do MOCK.questsDone[id] = true end
check(ns.QuestStatus(7626) == "ready", "Bell of Dethmoora opens after Wildeyes")
resetQuests()
-- The Valthalak chain: More Components needs its Components variant and I See Alcaz Island
MOCK.level = 60
MOCK.questsDone[8961], MOCK.questsDone[8965] = true, true
local valthalak = ns.QuestChain(8986)
check(valthalak[#valthalak] == 8970 and ns.QuestStatus(8986) == "locked", "More Components waits for I See Alcaz Island",
	table.concat(valthalak, ","))
resetQuests()
-- Breadcrumbs: a lead-in closes once its quest is taken; its quest waits while the lead-in is in your log
MOCK.level = 46
MOCK.questLog[2861] = true
local tiara, by = ns.QuestStatus(2846)
check(tiara == "locked" and by == 2861, "Tiara of the Deep waits for Tabetha's Task to be turned in")
MOCK.questLog[2861] = nil
MOCK.questsDone[2846] = true
check(ns.QuestStatus(2861) == "closed", "and Tabetha's Task closes once Tiara of the Deep is done")
resetQuests()
-- Quest givers: names from Wowhead's Forever data, zones from the client, map pins
local gryan = QI[166].from
check(gryan[1] == "npc" and gryan[2] == "Gryan Stoutmantle" and gryan[3] == 1436, "Gryan Stoutmantle starts it, in Westfall")
check(ns.QuestGiverText(gryan) == "Gryan Stoutmantle, Westfall", "giver text has the zone", ns.QuestGiverText(gryan))
MOCK.chat = {}
check(ns.PinQuestGiver(gryan, "The Defias Brotherhood") and MOCK.waypoint and MOCK.waypoint.uiMapID == 1436 and
	math.abs(MOCK.waypoint.position.x - gryan[4] / 100) < 1e-9 and math.abs(MOCK.waypoint.position.y - gryan[5] / 100) < 1e-9
	and MOCK.superTracked == true, "the pin goes on Westfall's map at his spot, tracked")
check((MOCK.chat[#MOCK.chat] or ""):find("Gryan Stoutmantle, Westfall " .. ("%.1f, %.1f"):format(gryan[4], gryan[5]), 1, true),
	"and chat says where", MOCK.chat[#MOCK.chat])
MOCK.waypoint, MOCK.noPins[1436] = nil, true
check(not ns.PinQuestGiver(gryan) and MOCK.waypoint == nil and (MOCK.chat[#MOCK.chat] or ""):find("doesn't take pins", 1, true),
	"a map that takes no pins gets none, and chat says where instead")
MOCK.noPins = {}

-- An instance's page: each quest's mark, status and where it starts, with a pin button
tab("instances"):Click()
UI:ClearSearch()
UI:Select(dm)
UI.sections["d:DM:quests"] = true
UI.sections["q:DM:166"] = true
UI:Refresh()
local defiasEntry, defiasLine
for i, e in ipairs(UI.entries) do
	if e.kind == "quest" and e.data.quest.id == 166 then
		defiasEntry = e
		local nxt = UI.entries[i + 1]
		if nxt and nxt.kind == "qline" then defiasLine = nxt end
	end
end
check(defiasEntry and defiasLine, "a quest bar has its start line under it")
UI.loot:ScrollTo(defiasEntry.y)
local bar, line
for _, w in ipairs(painted("quest")) do if w.entry == defiasEntry.data then bar = w end end
for _, w in ipairs(painted("qline")) do if w.entry == defiasLine.data then line = w end end
check(bar and bar.icon._texture == "Interface\\GossipFrame\\AvailableQuestIcon" and bar.icon._desaturated == true,
	"a locked quest's mark is a grey !")
check(bar and bar.tag:GetText():find("6 quests first", 1, true), "its tag says how many quests come first", bar and bar.tag:GetText())
check(line and line.text:GetText() == "Starts: Gryan Stoutmantle, Westfall" and line.pin:IsShown(),
	"the line says who starts it and where", line and tostring(line.text:GetText()))
do
	local chainLine
	for i, e in ipairs(UI.entries) do
		if e == defiasLine then chainLine = UI.entries[i + 1] end
	end
	check(chainLine and chainLine.kind == "qline" and chainLine.data.text == "Before it, in order: 6 quests",
		"then how many quests come before it", chainLine and chainLine.data.text)
end
bar:GetScript("OnEnter")(bar)
local tip = MOCK.TooltipText()
check(tip:find("Starts: Gryan Stoutmantle, Westfall", 1, true) and tip:find("6 quests before it.", 1, true)
	and tip:find("Next: The Defias Brotherhood from Gryan Stoutmantle, Westfall", 1, true), "the quest's tooltip says how to get it", tip)
bar:GetScript("OnLeave")(bar)
MOCK.waypoint = nil
line.pin:Click()
check(MOCK.waypoint and MOCK.waypoint.uiMapID == 1436, "the pin button puts a map pin on the quest giver")
for _, id in ipairs({ 65, 132, 135, 141, 142, 155 }) do MOCK.questsDone[id] = true end
UI:Refresh()
UI.loot:ScrollTo(defiasEntry.y)
for _, w in ipairs(painted("quest")) do if w.entry.quest and w.entry.quest.id == 166 then bar = w end end
check(bar.icon._texture == "Interface\\GossipFrame\\AvailableQuestIcon" and bar.icon._desaturated == false and bar.icon._crop == nil,
	"with the chain done the ! turns yellow")
MOCK.questsDone[166] = true
UI:Refresh()
for _, w in ipairs(painted("quest")) do if w.entry.quest and w.entry.quest.id == 166 then bar = w end end
check(bar.icon._atlas == "common-icon-checkmark" and bar.tag:GetText():find("Done", 1, true), "a quest you turned in gets a check")
MOCK.questsDone[166] = nil
UI:Refresh()
for _, w in ipairs(painted("quest")) do if w.entry.quest and w.entry.quest.id == 166 then bar = w end end
check(bar.icon._atlas == nil and bar.icon._crop == nil, "a mark that was a check doesn't keep the check's crop")
resetQuests()

-- A quest opened from another tab (For You, a search) opens on its instance's page, its Quests
-- section and the quest open and scrolled to
UI:SetMode("professions")
UI:OpenQuest(dm, 166)
check(UI.mode == "instances" and UI.current == dm and tab("instances").selected, "a quest opens on its dungeon's page")
check(not UI:IsCollapsed("d:DM:quests") and not UI:IsCollapsed("q:DM:166") and UI.loot:GetVerticalScroll() > 0,
	"with that quest open and scrolled to")
UI:GoBack()
check(UI.mode == "professions", "and Back returns")
tab("instances"):Click()
UI:Select(dm)

---------------------------------------------------------------- 2.0.0: an instance's quests, on its page
-- (the Quests tab's lists moved to each instance's page, and its to-do page to For You)
UI:Select(dm)
UI.sections["d:DM:quests"] = true
UI:Refresh()
for _, e in ipairs(entries("quest")) do UI.sections[e.data.id] = true end
UI:Refresh()
local heads = entries("quest")
local allianceQuests = 0
for _, q in ipairs(dm.quests) do if q.side ~= 2 then allianceQuests = allianceQuests + 1 end end
check(#heads == allianceQuests, "one bar per quest an Alliance rogue can take", #heads .. " vs " .. allianceQuests)
local defiasDetail = {}
local inDefias = false
for _, e in ipairs(UI.entries) do
	if e.kind == "quest" then inDefias = e.data.quest.id == 166 elseif inDefias then defiasDetail[#defiasDetail + 1] = e end
end
local stepLines, startLine, rewardsLine = 0, nil, nil
for _, e in ipairs(defiasDetail) do
	if e.kind == "qline" and e.data.questID and e.data.indent == 28 then stepLines = stepLines + 1 end
	if e.kind == "qline" and (e.data.text or ""):find("^Starts: ") then startLine = e end
	if e.kind == "qline" and (e.data.text or ""):find("^Rewards") then rewardsLine = e end
end
check(startLine and startLine.data.giver == gryan, "an open quest says where it starts, with the pin")
check(stepLines == 6, "and lists the six quests before it", stepLines)
local defiasQuest
for _, q in ipairs(dm.quests) do if q.id == 166 then defiasQuest = q end end
local rewardCount = #(defiasQuest.choices or {}) + #(defiasQuest.rewards or {})
local itemsAfter = 0
for _, e in ipairs(defiasDetail) do if e.kind == "item" then itemsAfter = itemsAfter + 1 end end
check(rewardsLine and itemsAfter == rewardCount, "and its rewards", itemsAfter .. " vs " .. rewardCount)
check(UI.header.link:IsShown() and UI.header.link.text:GetText() == "Quests (" .. allianceQuests .. ")",
	"the header's link counts the quests", UI.header.link.text:GetText())
local hordeOnly = 0
for _, q in ipairs(dm.quests) do if q.side == 2 then hordeOnly = hordeOnly + 1 end end
local otherNote = false
for _, e in ipairs(entries("note")) do if (e.data.text or ""):find("for the Horde", 1, true) then otherNote = true end end
check(hordeOnly == 0 or otherNote, "a note counts the quests for others")
-- A step row's tooltip and click
local stepEntry
for _, e in ipairs(defiasDetail) do if e.kind == "qline" and e.data.questID == 141 then stepEntry = e end end
UI.loot:ScrollTo(stepEntry.y)
local stepRow
for _, w in ipairs(painted("qline")) do if w.entry == stepEntry.data then stepRow = w end end
check(stepRow and stepRow.right:GetText() == "Master Mathias Shaw, Stormwind City" and stepRow.icon:IsShown(),
	"a step says who starts it and where", stepRow and stepRow.right:GetText())
stepRow:Click()
check(MOCK.popup and MOCK.popup.data.url == ns.WOWHEAD .. "quest=141", "clicking a step gives its Wowhead link")
MOCK.popup = nil
-- Quest log changes redraw the page (once the burst of events settles)
MOCK.questLog[65] = true
MOCK.Fire("QUEST_ACCEPTED", 65)
MOCK.Fire("QUEST_LOG_UPDATE")
MOCK.RunTimers()
local step65
for _, e in ipairs(UI.entries) do if e.kind == "qline" and e.data.questID == 65 then step65 = e end end
check(step65 and step65.data.status == "active", "taking a quest updates the page", step65 and step65.data.status)
check(step65 and step65.data.right == "Turn in: Wiley the Black, Redridge Mountains" and step65.data.giver == QI[65].to,
	"a step in your log points at who takes it in", step65 and step65.data.right)
resetQuests()

-- For You: what you can do now, in the dungeons at your level
SlashCmdList.FOREVERLOOT("you")
local nowBand = UI:Mode().Entries()[1]
UI:Select(nowBand)
check(UI.mode == "home" and nowBand.key == "now" and #entries("qline") > 0 and #entries("wing") > 0,
	"For You's dungeons start open")
do
	local closedId
	for _, e in ipairs(entries("wing")) do closedId = closedId or e.data.id end
	UI:ToggleSection(closedId)
	UI:Select(nowBand)
	check(UI:IsCollapsed(closedId), "and one closed stays closed", closedId)
	UI:ToggleSection(closedId)
end
openAll()
local todoLines = entries("qline")
local nextDefias = false
for i, e in ipairs(todoLines) do
	if e.data.questID == 166 and todoLines[i + 1] and todoLines[i + 1].data.questID == 65 and todoLines[i + 1].data.text == "Next: The Defias Brotherhood" then
		nextDefias = true
	end
end
check(nextDefias, "For You lists The Defias Brotherhood with its next step")
local step65Line
for _, e in ipairs(todoLines) do if e.data.questID == 65 then step65Line = e.data end end
check(step65Line and step65Line.right == "Gryan Stoutmantle, Westfall" and step65Line.giver == QI[65].from,
	"the next step says who starts it, with the pin", step65Line and step65Line.right)
-- A quest in your log that's ready to turn in points at who takes it in
for _, id in ipairs({ 65, 132, 135, 141, 142, 155 }) do MOCK.questsDone[id] = true end
MOCK.questLog[166] = "complete"
UI:Select(nowBand)
openAll()
local turnIn
for _, e in ipairs(entries("qline")) do if e.data.questID == 166 then turnIn = e.data end end
check(turnIn and turnIn.status == "active" and turnIn.right == "Turn in: Gryan Stoutmantle, Westfall" and turnIn.giver == (QI[166].to or QI[166].from)
	and type(turnIn.rightColor) == "table" and type(turnIn.rightColor[1]) == "number", "a quest ready to turn in says where", turnIn and turnIn.right)
MOCK.questLog[166] = true
UI:Select(nowBand)
openAll()
for _, e in ipairs(entries("qline")) do if e.data.questID == 166 then turnIn = e.data end end
check(turnIn and turnIn.right == "In your log" and type(turnIn.rightColor) == "table" and type(turnIn.rightColor[1]) == "number",
	"one still in progress says it's in your log", turnIn and tostring(turnIn.right))
turnIn = nil
for _, e in ipairs(entries("qline")) do if e.data.questID == 166 then turnIn = e end end
UI.loot:ScrollTo(turnIn.y)
for _, w in ipairs(painted("qline")) do
	if w.entry == turnIn.data then w:Click() break end
end
check(UI.mode == "instances" and UI.current == dm and not UI:IsCollapsed("q:DM:166"), "clicking a quest on For You opens it on its dungeon's page")
UI:GoBack()
check(UI.mode == "home" and UI.current == nowBand, "and Back returns to For You")
resetQuests()
UI:Select(nowBand)
check(UI.header.name:GetText() == "At your level" and UI.header.meta:GetText():find("quests", 1, true),
	"its header counts them", UI.header.meta:GetText())
MOCK.level = 60
UI:BuildList()
UI:Select(UI:Mode().Entries()[1])
openAll()
local rfcListed = false
for _, e in ipairs(entries("wing")) do if e.data.text == "Ragefire Chasm" then rfcListed = true end end
check(not rfcListed, "at 60 the low-level dungeons aren't For You's")
MOCK.level = 25
resetQuests()

-- Searching quests on the Instances tab: by quest giver, by zone, by reward slot
tab("instances"):Click()
UI.searchBox:Type("gryan")
openAll()
local found166 = false
for _, e in ipairs(entries("qline")) do if e.data.questID == 166 then found166 = true end end
check(UI:IsSearching() and found166 and UI.searchTotal > 0, "searching a quest giver's name finds his quests", UI.searchTotal)
UI.searchBox:Type("westfall defias")
openAll()
check(UI.searchTotal > 0, "zones are searchable too")
UI.searchBox:Type("")
ns.char.filters.myClass, ns.char.filters.hideClassic = false, false
UI:SetFilter("slot", "finger")
UI:SetFilter("focus", nil)   -- (picked on a page it looks there first; All instances)
-- the quests an Alliance Human rogue can take
local ringQuests = 0
for _, list in ipairs({ ns.Dungeons, ns.Raids }) do
	for _, d in ipairs(list) do
		for _, q in ipairs(d.quests or {}) do
			if ns.QuestStatus(q.id, q) ~= "other" and ns.QuestOpenToMe(q) then
				local has = false
				for _, r in ipairs({ q.choices or {}, q.rewards or {} }) do
					for _, id in ipairs(r) do if ns.Items[id] and ns.Items[id][3] == "Finger" then has = true end end
				end
				if has then ringQuests = ringQuests + 1 end
			end
		end
	end
end
openAll()
check(#entries("qline") == ringQuests and ringQuests > 0, "Slot: Finger finds the quests that reward a ring", #entries("qline") .. " vs " .. ringQuests)
UI:SetFilter("slot", nil)
UI:ClearSearch()
-- Every instance's page renders, with each quest open
for _, e in ipairs(UI.modes.instances.Entries()) do
	UI:Select(e)
	for _ = 1, 3 do
		for _, id in ipairs(UI.sectionIds) do UI.sections[id] = true end
		UI:Refresh()
	end
end
check(true, "every instance page renders with its quests open")
wipe(UI.sections)
-- In a dungeon, the window opens on it
UI:Hide()
MOCK.instance = { "The Deadmines", "party", 1, "Normal", 5, 0, false, 36 }
UI.lastAutoDungeon = nil
UI:SetMode("home")
UI:Show()
check(UI.mode == "instances" and UI.current == dm, "inside a dungeon the window opens on its page", UI.current and UI.current.key)
MOCK.instance = { "Elwynn Forest", "none", 0, "", 0, 0, false, 0 }
tab("instances"):Click()

---------------------------------------------------------------- 1.7.0: one frame's work, and quests two instances list
-- Within one frame the addon asks the game about each quest once: a level-40 character's to-do
-- page (with every instance's list) costs a few thousand quest-log calls, not tens of thousands
resetQuests()
MOCK.level = 40
SlashCmdList.FOREVERLOOT("you")
local todoEntry = UI.modes.home.Entries()[1]
MOCK.frozen = true
MOCK.clock = MOCK.clock + 1
MOCK.questCalls = 0
UI:Select(todoEntry)
UI:BuildList()
local calls = MOCK.questCalls
MOCK.frozen = false
check(calls > 0 and calls < 6000, "a For You refresh asks about each quest once a frame", calls)
-- The Thorium Brotherhood's Favor quests are in Blackrock Depths and Molten Core: listed once
MOCK.level, MOCK.rep[59] = 60, 100
UI:BuildList()
todoEntry = UI.modes.home.Entries()[1]
UI:Select(todoEntry)
openAll(true)
local favor = 0
for _, e in ipairs(entries("qline")) do if e.data.questID == 6642 then favor = favor + 1 end end
check(favor == 1, "a quest two instances list is on For You once", favor)
MOCK.level = 25
resetQuests()
MOCK.rep = {}
tab("instances"):Click()

---------------------------------------------------------------- 1.7.0: everything starts collapsed
-- Bosses are section headers now: a click opens one to its drops, a right-click gives its
-- Wowhead link, and shift-click opens every section, the bosses inside wings too
-- (Naxxramas's quarters: the dungeons with wings are a page per wing since 1.17)
UI:SetMode("raids")
UI:ClearSearch()
wipe(UI.sections)
local sm = ns.DungeonByKey.NAXX
UI:Select(sm)
check(#entries("boss") == 0 and #entries("item") == 0 and #entries("wing") >= 4, "Naxxramas shows only its closed quarters")
local wing = painted("wing")[1]
MOCK.shift = true
wing:Click()
MOCK.shift = false
local smBosses, smItems = 0, 0
for _, b in ipairs(sm.bosses) do smBosses, smItems = smBosses + 1, smItems + #b.loot end
local openBosses, closed = 0, 0
for _, e in ipairs(entries("boss")) do if not UI:IsCollapsed(e.data.id) then openBosses = openBosses + 1 end end
for _, id in ipairs(UI.sectionIds) do if UI:IsCollapsed(id) then closed = closed + 1 end end
check(#entries("boss") == smBosses and openBosses == smBosses and closed == 0 and #entries("item") >= smItems,
	"shift-click opens every section: the wings, every boss in them, the quests",
	#entries("boss") .. " of " .. smBosses .. " bosses (" .. openBosses .. " open), " .. closed .. " closed, " .. #entries("item") .. " items")
wing = painted("wing")[1]
MOCK.shift = true
wing:Click()
MOCK.shift = false
check(#entries("boss") == 0 and #entries("item") == 0, "and shift-click again closes them all")
wing = painted("wing")[1]
wing:Click()
local inWing = #entries("boss")
check(inWing > 0 and #entries("item") == 0, "a click opens one wing to its bosses, still closed", inWing)
local bossBar = painted("boss")[1]
check(bossBar.icon:GetAtlas() == "common-button-list-plus", "a closed boss shows a plus")
bossBar:GetScript("OnEnter")(bossBar)
local bossTip = MOCK.TooltipText()
check(bossTip:find("Click to see its loot.", 1, true) and not bossTip:find("Wowhead", 1, true),
	"its tooltip says what a click does", bossTip)
bossBar:GetScript("OnLeave")(bossBar)
local bossID = bossBar.sectionId
bossBar:Click()
local bossEntry
for _, e in ipairs(UI.entries) do if e.kind == "boss" and e.data.id == bossID then bossEntry = e end end
check(not UI:IsCollapsed(bossID) and #entries("item") > 0, "clicking a boss shows its drops")
for _, w in ipairs(painted("boss")) do if w.sectionId == bossID then bossBar = w end end
check(bossBar.icon:GetAtlas() == "common-button-list-minus", "with a minus")
bossBar:Click()
check(UI:IsCollapsed(bossID) and #entries("item") == 0, "clicking it again closes it")
-- Search results start open, each header counting its matches
UI.searchBox:Type("gloves")
local firstGroup = entries("wing")[1]
check(#entries("item") > 0 and firstGroup and firstGroup.data.right:find("item", 1, true), "search results start open, with counts",
	firstGroup and firstGroup.data.right)
UI:ToggleSection(firstGroup.data.id)
UI.searchBox:Type("glove")
check(UI:IsCollapsed(firstGroup.data.id), "a result group you close stays closed as the search changes")
UI:ClearSearch()
wipe(UI.sections)
end)()

---------------------------------------------------------------- build 70291: a frame's strata can be a secret
-- GetFrameStrata returns a secret for a frame whose strata Blizzard's code made secret, and for the
-- frames that take theirs from it. The addon never reads a strata, and sets its own frames' itself.
;(function()
local readers = {}
for _, file in ipairs(toc) do
	if MOCK.strataReads["@" .. file] then readers[#readers + 1] = file end
end
check(#readers == 0, "the addon never reads a frame's strata", table.concat(readers, ", "))
MOCK.SecretStrata(UIParent)
MOCK.SecretStrata(Minimap)
local probe = CreateFrame("Frame", nil, UIParent)
check(issecretvalue(probe:GetFrameStrata()), "(a frame under a parent with a secret strata gets a secret one)")
local secretStrataOK = pcall(function()
	if UI.frame:IsShown() then UI:Hide() end
	SlashCmdList.FOREVERLOOT("")
	for _, key in ipairs(UI.modeOrder) do tab(key):Click() end
	UI.searchBox:Type("gloves")
	UI:ClearSearch()
	ns.minimapButton:GetScript("OnEnter")(ns.minimapButton)
	ns.minimapButton:GetScript("OnLeave")(ns.minimapButton)
	UI:Hide()
end)
check(secretStrataOK, "with UIParent's and the minimap's strata secret, the window and its tabs still work")
local ownStrata, buttonStrata = UI.frame:GetFrameStrata(), ns.minimapButton:GetFrameStrata()
check(not issecretvalue(ownStrata) and ownStrata == "MEDIUM" and not issecretvalue(buttonStrata) and buttonStrata == "MEDIUM",
	"and the window and minimap button keep the strata they set themselves")
UIParent._strataSecret, Minimap._strataSecret = nil, nil
end)()

---------------------------------------------------------------- grey quests: the game's own range
-- Forever has no GetQuestGreenRange; its nameplates use C_QuestLog.GetTrivialRange, so the addon
-- does too, and Classic's rule is only the fallback
;(function()
local K, level = ns.UIKit, MOCK.level
MOCK.level, MOCK.trivialRange = 60, nil
check(K.DifficultyKey(48) == "standard", "at 60, a level 48 quest is green by Classic's rule (13 levels)")
MOCK.trivialRange = 10
check(K.DifficultyKey(48) == "trivial" and K.DifficultyKey(50) == "standard",
	"with the game's own range at 10 it's grey, and a level 50 quest still green", K.DifficultyKey(48))
MOCK.level, MOCK.trivialRange = level, nil
end)()

---------------------------------------------------------------- clearing a search on a tab opened mid-search
-- Searching, then opening a tab for the first time, then clearing the search (the button, or by
-- erasing the text) used to leave that search's results up, with nothing picked
;(function()
for _, case in ipairs({ { "gear", function() UI:ClearSearch() end, "the Clear search button" },
	{ "professions", function() UI.searchBox:Type("") end, "erasing the search" } }) do
	tab("instances"):Click()
	UI:ClearSearch()
	UI.selected[case[1]] = nil
	UI.searchBox:Type("gloves")
	tab(case[1]):Click()
	check(UI:IsSearching() and UI.header.name:GetText() == "Search results", "searching, then opening " .. case[1] .. " shows its results")
	case[2]()
	check(not UI:IsSearching() and UI.current ~= nil and UI.header.name:GetText() == UI.current.name and not UI.header.clear:IsShown(),
		case[3] .. " then opens the tab's own first pick", UI.header.name:GetText())
end
tab("instances"):Click()
end)()

---------------------------------------------------------------- the October 8 review
;(function()
local OUTSIDE = { "Elwynn Forest", "none", 0, "", 0, 0, false, 0 }
local DEADMINES = { "The Deadmines", "party", 1, "", 5, 0, false, 36 }
local function reset()
	MOCK.questsDone, MOCK.questLog, MOCK.level, MOCK.faction, MOCK.classFile = {}, {}, 25, "Alliance", "ROGUE"
	MOCK.race, MOCK.rep = { "Human", "Human", 1 }, {}
end
local function line(id)
	for _, e in ipairs(entries("qline")) do if e.data.questID == id then return e end end
end
local function questBars(d)
	UI:Select(d)
	UI.sections["d:" .. d.key .. ":quests"] = true
	UI:Refresh()
	return entries("quest")
end
local function headStatus(d, id)
	for _, e in ipairs(questBars(d)) do if e.data.quest.id == id then return (ns.QuestStatus(id, e.data.quest)) end end
end
-- the line for a quest on For You, whichever of its bands lists it
local function forYouLine(id)
	SlashCmdList.FOREVERLOOT("you")
	for _, band in ipairs(UI.modes.home.Entries()) do
		UI:Select(band)
		openAll(true)
		local found = line(id)
		if found then return found end
	end
end
reset()

-- Reopening the window brings its header up to date, not just the rows (a skill-up while it was shut)
local leatherworking = MOCK.skills[2]
local rank = leatherworking[3]
leatherworking[3] = 125
MOCK.Fire("SKILL_LINES_CHANGED")
SlashCmdList.FOREVERLOOT("professions")
UI:Select(ns.ProfessionByKey.LW)
check(UI.header.meta:GetText():find("Your skill 125/150", 1, true), "(the Professions header shows your skill)", UI.header.meta:GetText())
UI:Hide()
leatherworking[3] = 140
MOCK.Fire("SKILL_LINES_CHANGED")
UI:Show()
check(UI.header.meta:GetText():find("Your skill 140/150", 1, true), "reopening the window updates its header too", UI.header.meta:GetText())
leatherworking[3] = rank
MOCK.Fire("SKILL_LINES_CHANGED")

-- Taking a quest's optional lead-in keeps the quest on For You, the lead-in as its step
check(forYouLine(2040), "(Underground Assault is on For You)")
MOCK.questLog[2041] = true
local step = forYouLine(2041)
check(line(2040) and step and step.data.status == "active", "with its lead-in Speak with Shoni in your log it stays, the lead-in as the next step")
MOCK.questLog[2041] = nil
tab("instances"):Click()

-- What waits on reputation or a profession sorts after what you can take now
reset()
MOCK.level = 60
local waiting, inOrder, sawRep = false, true, false
for _, e in ipairs(questBars(ns.DungeonByKey.BRD)) do
	local s = ns.QuestStatus(e.data.quest.id, e.data.quest)
	if s == "rep" then sawRep = true end
	if s == "rep" or s == "skill" or s == "special" or s == "level" or s == "locked" then waiting = true
	elseif (s == "ready" or s == "active") and waiting then inOrder = false end
end
check(sawRep and inOrder, "Blackrock Depths lists what needs Thorium Brotherhood rep after what you can take now")

-- Reputation and skills open quests on the page that's open, without another quest event
local zg
for _, r in ipairs(ns.Raids) do for _, q in ipairs(r.quests or {}) do if q.id == 9208 then zg = r end end end
check(headStatus(zg, 9208) == "rep", "(The Savage Guard waits on Honored with the Zandalar Tribe)", headStatus(zg, 9208))
local bar
for _, e in ipairs(entries("quest")) do if e.data.quest.id == 9208 then bar = e end end
UI.loot:ScrollTo(bar.y)
local function barTag()
	for _, w in ipairs(painted("quest")) do if w.entry.quest and w.entry.quest.id == 9208 then return w.tag:GetText() or "" end end
	return ""
end
local before = barTag()
MOCK.rep[270] = 9000
MOCK.Fire("UPDATE_FACTION")
MOCK.RunTimers()
local after = barTag()
check(after ~= before and headStatus(zg, 9208) == "ready", "reaching Honored opens it on the open page", before .. " -> " .. after)
reset()

-- Rewards of another class's quests aren't yours: Verigan's Fist is a Paladin quest's
local function tipText(itemID)
	local out = {}
	for _, l in ipairs(ns.TooltipLines(itemID) or {}) do out[#out + 1] = l[1] end
	return table.concat(out, " | ")
end
check(not tipText(6953):find("Test of Righteousness", 1, true), "a Rogue's tooltip on Verigan's Fist doesn't credit the Paladin quest", tipText(6953))
tab("instances"):Click()
search("verigan")
local credited = 0
for _, e in ipairs(entries("item")) do if (e.data.from or ""):find("Test of Righteousness", 1, true) then credited = credited + 1 end end
check(credited == 0, "nor does a search", credited)
UI:ClearSearch()
ns.Wishlist.Toggle(6953)
local sfkGroup = false
for _, e in ipairs(UI.modes.wishlist.Entries()) do if e.key == "SFK" then sfkGroup = true end end
check(not sfkGroup, "nor the wishlist, which files it under no known source")
ns.Wishlist.Toggle(6953)
-- the Plagueheart Robe is a warlock quest's reward too
local plagueheart
for _, st in ipairs(ns.Sets) do if st.id == 529 then plagueheart = st end end
local function robeFrom()
	UI:SetMode("sets")
	UI:Select(plagueheart)
	openAll()
	for _, e in ipairs(entries("item")) do if e.data.itemID == 22504 then return e.data.from or "" end end
	return ""
end
check(not robeFrom():find("Reward from the quest", 1, true), "nor a set piece's source", robeFrom())
MOCK.classFile = "WARLOCK"
check(robeFrom():find("Reward from the quest", 1, true), "a Warlock's set piece does", robeFrom())
MOCK.classFile = "PALADIN"
check(tipText(6953):find("Test of Righteousness", 1, true), "a Paladin's tooltip does", tipText(6953))
reset()

-- A set the filters hide isn't kept open, or opened again
MOCK.classFile = "MAGE"
UI:SetMode("sets")
local plate
for _, st in ipairs(ns.Sets) do
	local all = #st.pieces > 0
	for _, id in ipairs(st.pieces) do if ns.UIKit.SearchInfo(id).kind ~= "plate" then all = false end end
	if all and not plate then plate = st end
end
UI:Select(plate)
UI.toggles.myClass:Click()
check(UI.current ~= plate and UI:IsListed(UI.current) and UI.header.name:GetText() == UI.current.name,
	"ticking My class on a plate set opens one a Mage can wear", UI.current and UI.current.name)
UI.toggles.myClass:Click()
UI:Select(plate)
tab("instances"):Click()
UI.toggles.myClass:Click()
UI:SetMode("sets")
check(UI.current ~= plate and UI:IsListed(UI.current), "and the Sets tab doesn't reopen it after My class went on elsewhere", UI.current and UI.current.name)
UI.toggles.myClass:Click()
reset()

-- The Raids tab's Slot menu has Recipe and Other, as the Dungeons tab's does
UI:SetMode("raids")
local recipe = false
for _, o in ipairs(UI.filterButtons.slot:MockOptions()) do if o.kind == "radio" and o.data == "recipe" then recipe = true end end
UI.filterButtons.slot:CloseMenu()
check(recipe, "the Raids tab's Slot menu offers Recipe and Other")
tab("instances"):Click()
UI.filterButtons.slot:MockPick("recipe")
UI:SetMode("raids")
check(UI.filter.slot == "recipe" and UI.searchTotal and UI.searchTotal > 0, "and Slot: Recipe carries over to it", UI.searchTotal)
UI:SetFilter("slot", nil)
UI:ClearSearch()

-- Only punctuation is nothing to search by, not a search for everything
tab("instances"):Click()
UI.searchBox:Type("-")
check(not UI:IsSearching() and UI.header.name:GetText() ~= "Search results", "a search of only punctuation isn't a search", UI.header.name:GetText())
UI.searchBox:Type("")

-- Each visit to a dungeon jumps to it once: browsing elsewhere sticks until you leave and come back
UI:Hide()
MOCK.instance, UI.lastAutoDungeon = DEADMINES, nil
MOCK.Fire("PLAYER_ENTERING_WORLD")
UI:Show()
check(UI.current.key == "DM", "(walking into the Deadmines jumps to it)")
UI:Select(ns.DungeonByKey.RFC)
UI:Hide()
UI:Show()
check(UI.current.key == "RFC", "(browsing elsewhere sticks during that visit)")
UI:Hide()
MOCK.instance = OUTSIDE
MOCK.Fire("PLAYER_ENTERING_WORLD")
MOCK.instance = DEADMINES
MOCK.Fire("PLAYER_ENTERING_WORLD")
UI:Show()
check(UI.current.key == "DM", "a second visit jumps to it again", UI.current.key)
MOCK.instance = OUTSIDE
MOCK.Fire("PLAYER_ENTERING_WORLD")

-- A blue drop is recorded from its link alone when its item data hasn't loaded: Forever's links name
-- the quality ("|cnIQ3:") instead of carrying its color
local boss
for _, b in ipairs(ns.DungeonByKey.DM.bosses) do if b.npc and b.npc[1] and not b.trash and not boss then boss = b end end
MOCK.instance = DEADMINES
MOCK.loot = { "|cnIQ3:|Hitem:900113::::::::|h[Named Blue]|h|r" }
MOCK.lootSources = { { "Creature-0-0-0-0-" .. boss.npc[1] .. "-0000000003", 1 } }
MOCK.Fire("LOOT_OPENED")
local learned = ns.db.learned.DM and ns.db.learned.DM["npc:" .. boss.npc[1]]
check(learned and learned.items[900113] == 1, "a drop with a named-quality link is recorded")
wipe(ns.db.learned)
MOCK.loot, MOCK.lootSources, MOCK.instance = {}, {}, OUTSIDE
UI:Hide()
end)()

---------------------------------------------------------------- 1.9.0: the New tags are gone
-- No list row, header, item or recipe row, quest bar or tooltip says New (or "added in Forever")
;(function()
local K = ns.UIKit
SlashCmdList.FOREVERLOOT("")
local found = {}
local function flag(where, text)
	if text and (text == "New" or text:find("New in Forever", 1, true) or text:find("added in Forever", 1, true)) then
		found[#found + 1] = where .. ": " .. text
	end
end
for _, key in ipairs(UI.modeOrder) do
	tab(key):Click()
	local mode = UI:Mode()
	for _, entry in ipairs(mode.Entries()) do
		local _, _, tag = mode.RowInfo(entry)
		flag(key .. " list " .. tostring(entry.name), tag)
		UI:Select(entry)
		flag(key .. " header " .. tostring(entry.name), UI.header.note:GetText())
		flag(key .. " header " .. tostring(entry.name), UI.header.meta:GetText())
	end
end
-- every item Forever added (flag 1) or hasn't tied to a boss (flag 3), drawn as a row and hovered
local row = K.kinds.item.create(UI.loot.content, UI.contentWidth)
local newItems = 0
for id, e in pairs(ns.Items) do
	if e[4] == 1 or e[4] == 3 then
		newItems = newItems + 1
		K.kinds.item.fill(row, { itemID = id })
		if row.badge:IsShown() then flag("item " .. id, row.badge:GetText()) end
		row:GetScript("OnEnter")(row)
		for _, line in ipairs(GameTooltip.lines) do flag("item tooltip " .. id, line) end
	end
end
-- recipes Forever added, and quests it added
local recipe, newRecipes = K.kinds.recipe.create(UI.loot.content, UI.contentWidth), 0
for _, p in ipairs(ns.Professions) do
	for _, rec in ipairs(p.recipes) do
		if rec.status == "new" then
			newRecipes = newRecipes + 1
			recipe.entry = { recipe = rec, prof = p }
			K.kinds.recipe.fill(recipe, recipe.entry)
			if recipe.badge:IsShown() then flag("recipe " .. rec.name, recipe.badge:GetText()) end
			recipe:GetScript("OnEnter")(recipe)
			for _, line in ipairs(GameTooltip.lines) do flag("recipe tooltip " .. rec.name, line) end
		end
	end
end
local newQuests = 0
for _, d in ipairs(ns.Dungeons) do
	for _, q in ipairs(d.quests or {}) do
		if q.new then
			newQuests = newQuests + 1
			flag("quest " .. q.name, K.QuestTag(q))
		end
	end
end
GameTooltip:Hide()
check(newItems > 100 and newRecipes > 0 and newQuests > 0, "there are new items, recipes and quests to check",
	newItems .. " items, " .. newRecipes .. " recipes, " .. newQuests .. " quests")
check(#found == 0, "no New tag on any list, header, item, recipe, quest or tooltip", found[1])
UI:Hide()
end)()

---------------------------------------------------------------- 1.12.0: pictures, a clean page
do
SlashCmdList.FOREVERLOOT("")
tab("instances"):Click()
UI:Select(ns.DungeonByKey.DM)
-- every dungeon and raid has a picture from the client's own files
local missing = {}
for _, list in ipairs({ ns.Dungeons, ns.Raids }) do
	for _, d in ipairs(list) do
		local art = ns.InstanceArt[d.key]
		if not (art and type(art[1]) == "number" and art[2] < art[3] and art[4] < art[5] and art[6] > 0) then missing[#missing + 1] = d.key end
	end
end
check(#missing == 0, "every dungeon and raid has a picture", table.concat(missing, ", "))
local dmRow
for _, r in ipairs(listRows()) do if r.entry == ns.DungeonByKey.DM then dmRow = r end end
local _, r, _, b = dmRow.art:GetTexCoord()
check(dmRow.art:GetTexture() == ns.InstanceArt.DM[1] and dmRow.frame:IsShown() and r <= ns.InstanceArt.DM[3] + 1e-6 and b <= ns.InstanceArt.DM[5] + 1e-6,
	"the open dungeon's row shows its picture, cut from the journal art")
check(dmRow.sub:GetText():find("Levels 15-25", 1, true) and dmRow.name:GetFontObject() == GameFontHighlightMed2, "a larger name, its levels under it")
-- the heading: a short line, no note, the sources in the name's tooltip
check(UI.header.note:GetText() == "" and UI.header:GetHeight() == 72 and UI.header.about:find("wowtbc.gg", 1, true)
	and not UI.header.meta:GetText():find("bosses", 1, true), "the Deadmines heading is short; where the loot comes from is in its tooltip")
UI.header.hover:GetScript("OnEnter")(UI.header.hover)
check(MOCK.TooltipText():find("Mobalytics", 1, true), "hovering the name shows it")
UI.header.hover:GetScript("OnLeave")(UI.header.hover)
-- bosses: the journal's portrait, its silhouette dimmed for one it has none for, a bag for trash
local known, unknown, trash
UI.loot:ScrollTo(0)   -- (the page comes back where it was left)
for _, w in ipairs(painted("boss")) do
	if w.boss.name == "Rhahk'Zor" then known = w elseif w.boss.name == "Miner Johnson" then unknown = w end
end
check(known and known.portrait:IsShown() and known.portrait:GetTexture() == ns.BossArt["Rhahk'Zor"] and known.portrait:GetAlpha() == 1,
	"Rhahk'Zor shows his portrait")
check(unknown and unknown.face:IsShown() and unknown.ring:IsShown() and not unknown.portrait:IsShown()
	and unknown.face._portrait == ns.BossModel["Miner Johnson"] and #unknown.face._masks == 1,
	"Miner Johnson, with no journal portrait, gets one drawn from his model, round, in a ring")
-- 1.13.0: each boss's level in its portrait's corner
check(known.levelPlate:IsShown() and known.level:IsShown() and known.level:GetText() == "19" and not known.skull:IsShown(),
	"Rhahk'Zor's portrait shows his level", known.level:GetText())
check(unknown.levelPlate:IsShown() and unknown.level:GetText() == "19", "so does a portrait drawn from a model")
-- (scrolling down repaints the rows: the trash row last)
UI.loot:ScrollTo(10000)
for _, w in ipairs(painted("boss")) do if w.boss.name == "Trash & zone drops" then trash = w end end
check(trash and trash.badgeIcon:IsShown() and not trash.portrait:IsShown(), "trash drops get a bag instead")
check(not trash.levelPlate:IsShown() and not trash.level:IsShown(), "trash drops have no level")
UI:Select(ns.DungeonByKey.HOT)
local faldrim
for _, w in ipairs(painted("boss")) do if w.boss.name == "Faldrim Anvilmar" then faldrim = w end end
check(faldrim and not faldrim.portrait:IsShown() and faldrim.face:IsShown() and faldrim.ring:IsShown() and faldrim.face._color
	and #faldrim.face._masks == 1, "a Forever boss with neither gets the ring around a round dark disc")
check(not faldrim.levelPlate:IsShown() and faldrim.level:GetText() == "14" and faldrim.level:GetPoint(1) == "CENTER"
	and select(2, faldrim.level:GetPoint(1)) == faldrim.face, "a Forever boss's level comes from the wiki, in the disc",
	faldrim.level:GetText())
UI:Select(ns.DungeonByKey.DM)
UI.loot:ScrollToTop()
-- a boss's loot lines up under its name
UI:ToggleSection(known.sectionId)
local item = painted("item")[1]
local _, x = item.icon:GetPoint(1)
local _, nameX = known.name:GetPoint(1)
check(item and x == nameX, "its loot's icons line up under the boss's name", tostring(x) .. " vs " .. tostring(nameX))
UI:ToggleSection(known.sectionId)
-- no Wowhead anywhere on the page
check(UI.header.wowhead == nil, "no Wowhead button")
-- the other tabs: icons for professions, pictures for the wishlist, a plain list of sets
tab("professions"):Click()
check(listRows()[1].style == "icon" and listRows()[1].art:IsShown(), "professions have their icons")
UI:SetMode("sets")
check(listRows()[1].style == "heading" and listRows()[2].style == "icon" and listRows()[2].art:IsShown(), "Gear has icons too, under headings")
tab("instances"):Click()
UI:Hide()
end

---------------------------------------------------------------- 1.13.0: boss levels, class quests
do
SlashCmdList.FOREVERLOOT("")
local function boss(name)
	for _, w in ipairs(painted("boss")) do if w.boss.name == name then return w end end
end
-- a raid boss the game shows as "??" gets the target frame's skull
UI:SetMode("raids")
-- (at its top: a page opens where it was left this session)
UI:Select(ns.DungeonByKey.MC, 0)
local lucifron = boss("Lucifron")
check(ns.BossLevel.Lucifron == -1 and lucifron and lucifron.skull:IsShown() and lucifron.levelPlate:IsShown()
	and not lucifron.level:IsShown(), "a raid boss shows a skull")
-- an encounter of creatures at different levels shows the range
tab("instances"):Click()
UI:Select(ns.DungeonByKey.BRD)
UI.loot:ScrollTo(10000)
check(ns.BossLevel["Ring of Law"] == "53-56", "Ring of Law's creatures run 53 to 56", tostring(ns.BossLevel["Ring of Law"]))
-- every Classic boss has a level; Forever's own bosses don't, until you meet them
local without = {}
for _, list in ipairs({ ns.Dungeons, ns.Raids }) do
	for _, d in ipairs(list) do
		for _, b in ipairs(d.bosses) do
			if not b.trash and b.name ~= "Boss not confirmed" and not d.isNew and not ns.BossLevel[b.name] then
				without[#without + 1] = b.name
			end
		end
	end
end
check(#without == 0, "every Classic boss has a level", table.concat(without, ", "))
-- warcraft.wiki.gg's levels for Forever's own bosses
check(ns.BossLevel["Zul'Alai"] == 37 and ns.BossLevel["Lordaeron Captain"] == 19, "Forever's bosses have the wiki's levels")
-- targeting a Forever boss the bundled data has no level for learns it, by its NPC id
wipe(ns.db.bossLevels)
local wikiLevel = ns.BossLevel["Faldrim Anvilmar"]
ns.BossLevel["Faldrim Anvilmar"] = nil
MOCK.instance = { ns.DungeonByKey.HOT.name, "party", 1, "", 5, 0, false, 0 }
MOCK.units.target = { guid = "Creature-0-1-2-3-261306-00004A1B2C", name = "Faldrim Anvilmar", level = 18 }
MOCK.Fire("PLAYER_TARGET_CHANGED")
check(ns.db.bossLevels["Faldrim Anvilmar"] == 18, "targeting Faldrim Anvilmar learns his level", tostring(ns.db.bossLevels["Faldrim Anvilmar"]))
UI:Select(ns.DungeonByKey.HOT)
UI.loot:ScrollToTop()
local faldrim = boss("Faldrim Anvilmar")
check(faldrim and faldrim.face:IsShown() and faldrim.level:IsShown() and faldrim.level:GetText() == "18", "and his portrait shows it")
-- a player or a Classic boss isn't recorded
MOCK.units.target = { guid = "Player-1-0ABC", name = "Faldrim Anvilmar", level = 3, player = true }
MOCK.Fire("PLAYER_TARGET_CHANGED")
check(ns.db.bossLevels["Faldrim Anvilmar"] == 18, "a player with a boss's name doesn't count")
ns.BossLevel["Faldrim Anvilmar"] = wikiLevel
MOCK.Fire("PLAYER_TARGET_CHANGED")
check(ns.BossLevelOf("Faldrim Anvilmar") == 14, "a bundled level wins over a learned one")
-- by name, for a boss with no NPC id, even when the game keeps its GUID secret; "??" is a skull
local nameOnly = ns.DungeonByKey.KROL.bosses[1].name
check(not ns.BossLevel[nameOnly] and not (ns.DungeonByKey.KROL.bosses[1].npc or {})[1], "a Krol'dok boss has neither a level nor an NPC id", nameOnly)
MOCK.instance = { ns.DungeonByKey.KROL.name, "party", 1, "", 5, 0, false, 0 }
MOCK.units.mouseover = { guid = MOCK.Secret(), name = nameOnly, level = -1 }
MOCK.Fire("UPDATE_MOUSEOVER_UNIT")
check(ns.db.bossLevels[nameOnly] == -1, "mousing over a boss Data.lua has no NPC id for learns it by name")
MOCK.units.mouseover = { guid = MOCK.Secret(), name = MOCK.Secret(), level = MOCK.Secret() }
check(pcall(MOCK.Fire, "UPDATE_MOUSEOVER_UNIT"), "a unit with a secret name and level is skipped, not an error")
-- outside a dungeon nothing is recorded
MOCK.instance = { "Elwynn Forest", "none", 0, "", 0, 0, false, 0 }
MOCK.units.target = { guid = "Creature-0-1-2-3-261311-00004A1B2C", name = "Plunder", level = 18 }
MOCK.Fire("PLAYER_TARGET_CHANGED")
check(ns.db.bossLevels.Plunder == nil, "outside the dungeon nothing is learned")
MOCK.units = {}
wipe(ns.db.bossLevels)

-- 2.0.0: the class icons left with the Quests tab; an instance's row counts its quests to do instead
MOCK.questsDone, MOCK.questLog, MOCK.level, MOCK.faction, MOCK.classFile = {}, {}, 25, "Alliance", "ROGUE"
tab("instances"):Click()
local function row(key)
	for _, r in ipairs(listRows()) do if r.entry and r.entry.key == key then return r end end
end
local todoDM = ns.UIKit.TodoCount(ns.DungeonByKey.DM)
check(todoDM > 0 and row("DM").sub:GetText():find("AvailableQuestIcon:0|t" .. todoDM, 1, true),
	"the Deadmines row counts its quests to do", row("DM").sub:GetText())
check(not row("MC").sub:GetText():find("AvailableQuestIcon", 1, true), "Molten Core, with none at 25, has no count")
check(#row("DM").marks == 0 or not row("DM").marks[1]:IsShown(), "and no class icons")
MOCK.questsDone, MOCK.questLog, MOCK.level, MOCK.faction, MOCK.classFile = {}, {}, 25, "Alliance", "ROGUE"
MOCK.race = { "Human", "Human", 1 }
UI:Hide()
end

---------------------------------------------------------------- 1.14.0: upgrades
;(function()
local K, Spec = ns.UIKit, ns.Spec
local function has(e, text)
	for _, l in ipairs(e[7] or {}) do if l:find(text, 1, true) then return true end end
	return false
end
local function req(e)
	for _, l in ipairs(e[7] or {}) do
		local n = l:match("^Requires Level (%d+)")
		if n then return tonumber(n) end
	end
end
-- the lowest item id that matches, so the picks don't depend on table order
local function find(pred)
	local best
	for id, e in pairs(ns.Items) do
		if (not best or id < best) and pred(e, id) then best = id end
	end
	return best
end

-- Stats come from the bundled lines
local strCrit = find(function(e) return e[3] == "Plate Waist" and has(e, "Strength") and has(e, "critical strike by") and not e[8] end)
local s = strCrit and Spec.StatsOf(strCrit)
check(s and s.equip.crit and s.core.str, "a Strength plate belt with crit reads as Strength and crit", strCrit)
local healRobe = find(function(e) return e[3] == "Cloth Chest" and has(e, "Intellect") and has(e, "healing done by")
	and not has(e, "damage and healing") end)
s = healRobe and Spec.StatsOf(healRobe)
check(s and s.equip.heal and not s.equip.sp and s.core.int, "a +healing robe reads as healing", healRobe)
local spRobe = find(function(e) return e[3] == "Cloth Chest" and has(e, "damage and healing done by magical") end)
check(spRobe and Spec.StatsOf(spRobe).equip.sp, "a robe with damage and healing reads as spell power", spRobe)
local mixedHeal = find(function(e) return has(e, "healing done by up to") and has(e, "and damage done by up to") end)
check(mixedHeal and Spec.StatsOf(mixedHeal).equip.heal and not Spec.StatsOf(mixedHeal).equip.sp,
	"healing with a little damage is a healer's stat", mixedHeal)
local undead = find(function(e) return has(e, "Attack Power against Undead") and not has(e, "Equip: +") end)
undead = undead or find(function(e) return has(e, "Attack Power against Undead") end)
check(undead and not Spec.StatsOf(undead).equip.ap, "Attack Power against Undead isn't Attack Power", undead)
local staOnly = find(function(e) return e[3]:match("^Plate ") and has(e, "Stamina") and not has(e, "Strength")
	and not has(e, "Agility") and not has(e, "Intellect") and not has(e, "Spirit") and not has(e, "Equip:") and not e[8] end)
check(staOnly and not next(Spec.StatsOf(staOnly).equip) and not next(Spec.StatsOf(staOnly).core), "Stamina alone is no one's stat", staOnly)

-- Which specs want what
local saved = { class = MOCK.classFile, level = MOCK.level, spec = ns.char.filters.spec, my = ns.char.filters.myClass }
MOCK.classFile = "PALADIN"
ns.char.filters.spec = "holy"
local holy = Spec.Current()
check(holy and holy.name == "Holy", "the picked spec is the class's own")
check(not Spec.Fits(strCrit, holy), "a Holy paladin skips Strength plate with crit")
local intPlate = find(function(e) return e[3]:match("^Plate ") and has(e, "Intellect") and not has(e, "Equip:") and not e[8] end)
check(intPlate and Spec.Fits(intPlate, holy), "and keeps plate with Intellect", intPlate)
check(Spec.Fits(staOnly, holy) and Spec.Fits(healRobe, holy), "Stamina-only gear and healing gear stay")
ns.char.filters.spec = "retribution"
check(Spec.Fits(strCrit, Spec.Current()) and not Spec.Fits(healRobe, Spec.Current()), "Retribution flips that")
MOCK.classFile = "PRIEST"
ns.char.filters.spec = "shadow"
check(not Spec.Fits(healRobe, Spec.Current()) and Spec.Fits(spRobe, Spec.Current()), "a Shadow priest skips +healing robes, keeps spell power")
MOCK.classFile = "MAGE"
check(Spec.Current() == nil, "another class's spec doesn't carry over")
local names = {}
for _, sp in ipairs(Spec.ForClass("DRUID")) do names[#names + 1] = sp.name end
check(table.concat(names, ",") == "Balance,Feral,Restoration", "each class has its three specs", table.concat(names, ","))

-- The armor you'd wear by the item's level, or yours
MOCK.classFile = "WARRIOR"
ns.char.filters.spec, ns.char.filters.myClass = nil, true
-- mail for after 40: one with only a caster's stats, and one with Strength
local mail45 = find(function(e) local r = req(e); return e[3]:match("^Mail ") and r and r >= 45 and not e[8] and e[4] ~= 2
	and has(e, "Intellect") and not has(e, "Strength") and not has(e, "Agility") and not has(e, "Attack Power") end)
local strMail45 = find(function(e) local r = req(e); return e[3]:match("^Mail ") and r and r >= 45 and not e[8] and e[4] ~= 2
	and has(e, "Strength") and not has(e, "Intellect") end)
local mail30 = find(function(e) local r = req(e); return e[3]:match("^Mail ") and r and r >= 25 and r < 38 and not e[8] end)
local plate40 = find(function(e) local r = req(e); return e[3]:match("^Plate ") and r and r >= 40 and r < 50 and not e[8] end)
local leather30 = find(function(e) local r = req(e); return e[3]:match("^Leather ") and r and r >= 25 and r < 38 and not e[8] end)
MOCK.level = 25
check(K.Visible(mail30) and K.Visible(plate40) and not K.Visible(mail45) and not K.Visible(leather30) and K.Visible(strMail45),
	"a level 25 warrior sees mail for now and plate for 40 on; mail for after 40 only with his stats",
	(mail30 or "?") .. " " .. (plate40 or "?") .. " " .. (mail45 or "?") .. " " .. (strMail45 or "?"))
MOCK.level = 60
check(not K.Visible(mail30) and K.Visible(plate40), "a level 60 warrior sees plate, not mail")
MOCK.classFile = "HUNTER"
MOCK.level = 30
check(K.Visible(leather30) and K.Visible(mail45) and not K.Visible(plate40), "a level 30 hunter sees leather now and mail for later")
ns.char.filters.myClass = false
check(K.Visible(mail30) and K.Visible(plate40), "with My class off, everything shows")
MOCK.level = 60
K.PlayerClass()
check(K.ClassFilterText():find("mail armor from level 40, leather before it", 1, true), "the filter's tooltip says when the armor changes",
	K.ClassFilterText())

-- The spec dropdown
MOCK.classFile = "WARRIOR"
SlashCmdList.FOREVERLOOT("raids")
local mc = ns.DungeonByKey.MC
UI:Select(mc)
check(UI.specButton:IsShown() and UI.specButton.Text:GetText() == "Any spec", "a spec dropdown sits with the loot filters")
local opts = {}
for _, e in ipairs(UI.specButton:MockOptions()) do if e.kind == "radio" then opts[#opts + 1] = e.text end end
check(table.concat(opts, ",") == "Any spec,Arms,Fury,Protection", "it offers your class's specs", table.concat(opts, ","))
openAll()
local all = #entries("item")
UI.specButton:MockPick("Fury")
check(ns.char.filters.spec == "fury" and ns.char.filters.myClass and UI.toggles.myClass:GetChecked() and UI.specButton.Text:GetText() == "Fury",
	"picking a spec turns My class on")
openAll()
local fury = #entries("item")
for _, e in ipairs(entries("item")) do
	if not Spec.Fits(e.data.itemID, Spec.Current()) then fury = -1 break end
end
check(fury > 0 and fury < all, "and the raid shows only Fury's gear", fury .. " of " .. all)
UI.specButton:MockPick("Any spec")
check(ns.char.filters.spec == nil and ns.char.filters.myClass, "Any spec keeps My class")
UI.toggles.myClass:Click()
tab("wishlist"):Click()
check(not UI.specButton:IsShown(), "no spec dropdown on the Wishlist")

-- Pawn's arrow, for an upgrade it vouches for
UI:SetMode("raids")
UI:Select(mc)
openAll()
local first = painted("item")[1]
local itemID = first.itemID
MOCK.itemInfo[itemID] = { "Pawn Pick", "|cffa335ee|Hitem:" .. itemID .. "::::::::|h[Pawn Pick]|h|r", 4 }
PawnShouldItemLinkHaveUpgradeArrow = function(link, checkLevel)
	MOCK.pawnCheckLevel = checkLevel
	return link:find("item:" .. itemID .. ":", 1, true) ~= nil
end
UI:Refresh()
local arrows = 0
for _, r in ipairs(painted("item")) do if r.upgrade:IsShown() then arrows = arrows + 1 end end
check(first.upgrade:IsShown() and arrows == 1 and MOCK.pawnCheckLevel == true, "Pawn's green arrow marks its upgrade", arrows)
check(first.upgrade:GetAtlas() == "bags-greenarrow", "drawn with the bags' arrow")
PawnShouldItemLinkHaveUpgradeArrow = function() error("Pawn broke") end
UI:Refresh()
check(not first.upgrade:IsShown(), "a Pawn error just leaves the arrow off")
PawnShouldItemLinkHaveUpgradeArrow = nil
MOCK.itemInfo[itemID] = nil
UI:Refresh()

-- Shift shows what you wear: the game compares for items it has, the lines say it for the rest
MOCK.worn = { [6] = "|cff0070dd|Hitem:1001::::::::|h[Old Belt]|h|r", [11] = "|cff1eff00|Hitem:1002::::::::|h[Ring A]|h|r",
	[12] = "|cff1eff00|Hitem:1003::::::::|h[Ring B]|h|r" }
MOCK.shift = false
check(#K.CompareNotes(strCrit) == 0, "without Shift, no compare lines")
MOCK.shift = true
local n = K.CompareNotes(strCrit)
check(n[1] and n[1][1]:find("[Old Belt]", 1, true), "with Shift, the belt you wear", n[1] and n[1][1])
local ring = find(function(e) return e[3] == "Finger" end)
n = K.CompareNotes(ring)
check(n[1] and n[1][1]:find("[Ring A]", 1, true) and n[1][1]:find("[Ring B]", 1, true), "both rings for a ring")
local cloak = find(function(e) return e[3]:match("Back$") end)
check(K.CompareNotes(cloak)[1][1] == "You wear nothing there.", "an empty slot says so")
local recipe = find(function(e) return e[3] == "" end)
check(#K.CompareNotes(recipe) == 0, "nothing to compare for what you don't wear")
MOCK.shift = false
-- pressing Shift over a row redraws its tooltip
local row = painted("item")[1]
row:GetScript("OnEnter")(row)
check(not MOCK.TooltipText():find("You wear", 1, true), "no compare line before Shift")
local w = MOCK.worn
local slot = K.SearchInfo(row.itemID).slot
local ids = { head = 1, neck = 2, shoulder = 3, chest = 5, waist = 6, legs = 7, feet = 8, wrist = 9, hands = 10, finger = 11,
	trinket = 13, back = 15, onehand = 16, twohand = 16, offhand = 17, shield = 17, ranged = 18, relic = 18 }
if ids[slot] then w[ids[slot]] = "|cff0070dd|Hitem:1004::::::::|h[Worn Thing]|h|r" end
MOCK.shift = true
MOCK.Fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
check(not ids[slot] or MOCK.TooltipText():find("[Worn Thing]", 1, true), "pressing Shift over a row shows what you wear", slot)
MOCK.shift = false
MOCK.Fire("MODIFIER_STATE_CHANGED", "LSHIFT", 0)
check(not MOCK.TooltipText():find("You wear", 1, true), "letting go takes it away")
row:GetScript("OnLeave")(row)
MOCK.worn = {}

MOCK.classFile, MOCK.level = saved.class, saved.level
ns.char.filters.spec, ns.char.filters.myClass = saved.spec, saved.my
UI:Hide()
end)()

---------------------------------------------------------------- 1.14.0: kills, drop rates and /fl export
;(function()
local dm = ns.DungeonByKey.DM
local boss
for _, b in ipairs(dm.bosses) do
	if b.npc and b.npc[1] and not b.trash and #b.loot > 0 then boss = b end
end
local itemID = boss.loot[1]
wipe(ns.db.kills)
wipe(ns.db.learned)
MOCK.instance = { dm.name, "party", 1, "", 5, 0, false, 36 }
MOCK.Fire("ENCOUNTER_END", 1, boss.name, 1, 5, 1)
check(ns.Learn.Kills(dm, boss) == 1, "a boss's encounter ending counts a kill")
check(ns.Learn.DropText(dm, boss, itemID) == "You haven't seen it drop in your 1 kill.", "a drop you haven't seen says so",
	ns.Learn.DropText(dm, boss, itemID))
-- looting the corpse right after: the same kill, and the drop is recorded
MOCK.lootSources = {}
MOCK.units.target = { guid = "Creature-0-1-2-3-" .. boss.npc[1] .. "-0000000101", name = boss.name, level = 20 }
MOCK.loot = { "|cff0070dd|Hitem:" .. itemID .. "::::::::|h[Drop]|h|r" }
MOCK.Fire("LOOT_OPENED")
check(ns.Learn.Kills(dm, boss) == 1 and ns.Learn.Looted(dm, boss, itemID) == 1, "looting its corpse isn't a second kill")
check(ns.Learn.DropText(dm, boss, itemID) == "You've seen it drop 1 time in 1 kill (1 in 1).", "1 in 1", ns.Learn.DropText(dm, boss, itemID))
MOCK.Fire("LOOT_OPENED")
check(ns.Learn.Kills(dm, boss) == 1 and ns.Learn.Looted(dm, boss, itemID) == 1, "opening the same corpse again counts nothing")
-- a later run, without an encounter event: the corpse alone counts, with nothing good on it
MOCK.clock = MOCK.clock + 3600
MOCK.units.target = nil
MOCK.units.mouseover = { guid = "Creature-0-1-2-3-" .. boss.npc[1] .. "-0000000102", name = boss.name, level = 20 }
MOCK.loot = {}
MOCK.Fire("LOOT_OPENED")
check(ns.Learn.Kills(dm, boss) == 2, "a corpse under the mouse counts when nothing is targeted")
MOCK.clock = MOCK.clock + 3600
MOCK.units.mouseover = { guid = "Creature-0-1-2-3-" .. boss.npc[1] .. "-0000000103", name = boss.name, level = 20 }
MOCK.Fire("LOOT_OPENED")
check(ns.Learn.DropText(dm, boss, itemID) == "You've seen it drop 1 time in 3 kills (1 in 3).", "1 in 3", ns.Learn.DropText(dm, boss, itemID))
MOCK.units.mouseover = nil
-- a secret encounter name is skipped
MOCK.Fire("ENCOUNTER_END", 1, MOCK.Secret(), 1, 5, 1)
check(ns.Learn.Kills(dm, boss) == 3, "a secret encounter name is skipped")
-- the item's tooltip says it
SlashCmdList.FOREVERLOOT("dungeons")
UI:Select(dm)
openAll()
local row
for _, e in ipairs(entries("item")) do if e.data.itemID == itemID and e.data.boss == boss then row = e end end
check(row ~= nil, "the drop's row knows its boss")
UI.loot:ScrollTo(row.y)
local w
for _, r in ipairs(painted("item")) do if r.entry == row.data then w = r end end
w:GetScript("OnEnter")(w)
check(MOCK.TooltipText():find("1 time in 3 kills (1 in 3)", 1, true), "its tooltip has your drop rate")
w:GetScript("OnLeave")(w)

-- /fl export
local text, bosses, kills = ns.Learn.Export()
local key = ns.Normalize(boss.name)
check(text:find("^FL1;") and text:find(";DM:" .. key .. "=3:" .. itemID .. "x1", 1, true) and bosses >= 1 and kills >= 3,
	"the export has the boss's kills and drops", text)
SlashCmdList.FOREVERLOOT("export")
local box = MOCK.popup and MOCK.popup:GetEditBox()
check(MOCK.popup.which == "FOREVERLOOT_EXPORT" and box:GetText() == text and box:GetMaxLetters() == 0, "/fl export opens it ready to copy")
check(MOCK.popup.text:find(bosses .. " boss", 1, true) and MOCK.popup.text:find("github.com/eelliott4517/forever-loot", 1, true),
	"and says what's in it and where it goes", MOCK.popup.text)
box._text = "oops"
StaticPopupDialogs.FOREVERLOOT_EXPORT.EditBoxOnTextChanged(box, MOCK.popup.data)
check(box:GetText() == text, "typing can't change it")
StaticPopupDialogs.FOREVERLOOT_EXPORT.OnHide(MOCK.popup, MOCK.popup.data)
check(box:GetMaxLetters() == 255, "closing it gives the shared edit box its limit back")
SlashCmdList.FOREVERLOOT("forget")
check(next(ns.db.kills) == nil and next(ns.db.learned) == nil, "/fl forget clears kills too")
SlashCmdList.FOREVERLOOT("export")
check(MOCK.chat[#MOCK.chat]:find("nothing recorded yet", 1, true), "with nothing recorded, export says so")
MOCK.instance = { "Elwynn Forest", "none", 0, "", 0, 0, false, 0 }
MOCK.loot = {}
UI:Hide()
end)()

---------------------------------------------------------------- 1.14.0: alts and group sync
;(function()
local Group = ns.Group
check(ns.CharKey() == "Tester-MockRealm", "a character is Name-Realm", ns.CharKey())
local a, b, c = ns.Dungeons[3].bosses[1].loot[1], ns.Dungeons[4].bosses[1].loot[1], ns.Dungeons[5].bosses[1].loot[1]
wipe(ns.char.wishlist)
ns.Wishlist.Toggle(a)
local me = ns.db.chars["Tester-MockRealm"]
check(me and me.wishlist[a] and me.class == "ROGUE" and me.level == 25, "the wishlist is copied account-wide")
ns.Wishlist.Toggle(a)
check(not next(me.wishlist), "and so is taking things off")
-- an alt's list
ns.db.chars["Altmage-MockRealm"] = { class = "MAGE", level = 60, wishlist = { [b] = true, [c] = true }, owned = { [c] = true } }
check(#ns.Wishlist.Alts() == 1 and ns.Wishlist.AltsWanting(b)[1].name == "Altmage" and ns.Wishlist.AltsWanting(c)[1].owned,
	"alts and what they want")
GameTooltip:SetOwner(UIParent)
GameTooltip:SetItemByID(b)
check(MOCK.TooltipText():find("Your alts want it | |cff3fc7ebAltmage|r", 1, true), "item tooltips name the alt who wants it", MOCK.TooltipText())
GameTooltip:SetItemByID(c)
check(MOCK.TooltipText():find("Altmage|r (has it)", 1, true), "and say when it has it")
GameTooltip:Hide()
SlashCmdList.FOREVERLOOT("wishlist")
local altRow
for _, r in ipairs(listRows()) do if r.entry and r.entry.alt then altRow = r end end
check(altRow and altRow.entry.name == "Altmage" and altRow.sub:GetText():find("Alt", 1, true), "the Wishlist tab lists the alt")
UI:Select(altRow.entry)
check(UI.header.name:GetText() == "Altmage's wishlist" and UI.header.meta:GetText():find("Level 60 Mage", 1, true)
	and UI.header.meta:GetText():find("1 owned", 1, true), "with its own heading", UI.header.meta:GetText())
openAll()
check(#entries("item") == 2, "and its items", #entries("item"))
local owned
for _, e in ipairs(entries("item")) do if e.data.itemID == c then owned = e.data end end
check(owned and owned.from:find("Altmage has it.", 1, true), "an item it has says so")
UI:Hide()

-- Group sync: joining asks for everyone's list and sends yours
MOCK.sent = {}
ns.char.wishlist[a] = { added = 1 }
MOCK.inGroup, MOCK.groupSize = true, 2
MOCK.units.party1 = { name = "Bob", guid = "Player-1-0B0B" }
MOCK.Fire("GROUP_ROSTER_UPDATE")
for _ = 1, 10 do MOCK.RunTimers() end
check(MOCK.sent[1] and MOCK.sent[1][1] == "ForeverLoot" and MOCK.sent[1][2] == "R1" and MOCK.sent[1][3] == "PARTY", "joining a group asks for lists")
local mine = MOCK.sent[2] and MOCK.sent[2][2] or ""
local ids = mine:match("^W1:ROGUE:1/1:(.*)$")
check(ids and tonumber(ids, 36) == a, "and sends yours", mine)
-- Bob's arrives
MOCK.Fire("CHAT_MSG_ADDON", "ForeverLoot", "W1:PALADIN:1/1:" .. ids .. "," .. "zz", "PARTY", "Bob-MockRealm")
local wb = Group.WantedBy(a)
check(#wb == 1 and wb[1].name == "Bob" and wb[1].class == "PALADIN" and Group.WantedBy(tonumber("zz", 36))[1], "Bob's list arrives")
GameTooltip:SetOwner(UIParent)
GameTooltip:SetItemByID(a)
check(MOCK.TooltipText():find("Your group wants it | |cfff48cbaBob|r", 1, true), "item tooltips say Bob wants it")
GameTooltip:Hide()
-- at a roll and in the loot window
MOCK.chat = {}
MOCK.rolls[7] = "|cff0070dd|Hitem:" .. a .. "::::::::|h[Wanted]|h|r"
MOCK.Fire("START_LOOT_ROLL", 7)
local said
for _, l in ipairs(MOCK.chat) do if l:find("is up for a roll. On the wishlist of |cfff48cbaBob|r.", 1, true) then said = true end end
check(said, "a roll for it names Bob", MOCK.chat[#MOCK.chat])
MOCK.chat = {}
MOCK.loot = { MOCK.rolls[7] }
MOCK.Fire("LOOT_OPENED")
said = nil
for _, l in ipairs(MOCK.chat) do if l:find("is in the loot. On the wishlist of", 1, true) then said = true end end
check(said, "so does the loot window")
MOCK.loot = {}
-- your own messages, other prefixes and secret payloads are ignored
Group.OnMessage("ForeverLoot", "W1:ROGUE:1/1:" .. ids, "PARTY", "Tester-MockRealm")
Group.OnMessage("Other", "W1:ROGUE:1/1:" .. ids, "PARTY", "Carl-MockRealm")
Group.OnMessage("ForeverLoot", MOCK.Secret(), "PARTY", "Dana-MockRealm")
Group.OnMessage("ForeverLoot", "W1:ROGUE:1/1:" .. ids, "PARTY", MOCK.Secret())
check(Group.members.Tester == nil and Group.members.Carl == nil and Group.members.Dana == nil, "own, foreign and secret messages are ignored")
-- a long list goes out in parts and comes back whole
local many = {}
for i = 1, 100 do many[i] = 200000 + i * 37 end
local parts = Group.Encode(many, "MAGE")
local fits = true
for _, p in ipairs(parts) do if #p > 255 then fits = false end end
check(#parts == 3 and fits and parts[3]:find("^W1:MAGE:3/3:"), "100 items go out in three messages", #parts)
Group.OnMessage("ForeverLoot", parts[2], "PARTY", "Erin-OtherRealm")
check(Group.members["Erin-OtherRealm"] == nil, "a list missing its first part waits")
for _, p in ipairs(parts) do Group.OnMessage("ForeverLoot", p, "PARTY", "Erin-OtherRealm") end
local got = Group.members["Erin-OtherRealm"]
local all = got ~= nil
for _, id in ipairs(many) do if not (got and got.items[id]) then all = false end end
check(all, "the parts make the whole list, from another realm too")
-- someone asks: we send ours again
MOCK.sent = {}
Group.OnMessage("ForeverLoot", "R1", "PARTY", "Bob-MockRealm")
for _ = 1, 10 do MOCK.RunTimers() end
check(MOCK.sent[1] and MOCK.sent[1][2]:find("^W1:ROGUE:"), "asked, we send ours")
-- changing the list sends it, once, after the changes settle
MOCK.sent = {}
ns.Wishlist.Toggle(b)
ns.Wishlist.Toggle(c)
for _ = 1, 10 do MOCK.RunTimers() end
check(#MOCK.sent == 1, "two quick changes go out as one update", #MOCK.sent)
-- chat lockdown holds sends until it lifts
MOCK.sent, MOCK.lockdown = {}, true
Group.Broadcast()
for _ = 1, 3 do MOCK.RunTimers() end
check(#MOCK.sent == 0, "nothing goes out in chat lockdown")
MOCK.lockdown = false
for _ = 1, 3 do MOCK.RunTimers() end
check(#MOCK.sent == 1, "and it goes once lockdown lifts", #MOCK.sent)
-- in a raid, to the raid
MOCK.sent, MOCK.inRaid = {}, true
Group.Broadcast()
check(MOCK.sent[1] and MOCK.sent[1][3] == "RAID", "in a raid it goes to the raid")
MOCK.inRaid = false
-- /fl sync off keeps it private
SlashCmdList.FOREVERLOOT("sync off")
MOCK.sent = {}
Group.Broadcast()
Group.OnMessage("ForeverLoot", "W1:PALADIN:1/1:" .. ids, "PARTY", "Bob-MockRealm")
check(not ns.db.sync and #MOCK.sent == 0 and #Group.WantedBy(a) == 0, "/fl sync off sends nothing and shows no one's")
SlashCmdList.FOREVERLOOT("sync on")
for _ = 1, 3 do MOCK.RunTimers() end
check(ns.db.sync and MOCK.sent[1], "/fl sync on sends it again")
-- someone leaving is forgotten (someone from another realm too, by Name-Realm); leaving the group forgets everyone
Group.OnMessage("ForeverLoot", "W1:PALADIN:1/1:" .. ids, "PARTY", "Bob-MockRealm")
Group.OnMessage("ForeverLoot", "W1:MAGE:1/1:" .. ids, "PARTY", "Erin-OtherRealm")
MOCK.groupSize = 3
MOCK.units.party2 = { name = "Erin", realm = "Other Realm", guid = "Player-2-0E" }
MOCK.Fire("GROUP_ROSTER_UPDATE")
check(Group.members.Bob and Group.members["Erin-OtherRealm"], "everyone still in the group stays, from any realm")
MOCK.units.party1 = { name = "Zed", guid = "Player-1-0Z" }
MOCK.Fire("GROUP_ROSTER_UPDATE")
check(Group.members.Bob == nil and Group.members["Erin-OtherRealm"], "someone who left is forgotten")
MOCK.units.party2 = nil
MOCK.inGroup = false
MOCK.Fire("GROUP_ROSTER_UPDATE")
check(next(Group.members) == nil, "leaving the group forgets everyone")
MOCK.sent = {}
Group.Broadcast(true)
check(#MOCK.sent == 0 and MOCK.chat[#MOCK.chat]:find("not in a group", 1, true), "out of a group, nothing is sent")
MOCK.units.party1 = nil
MOCK.groupSize = nil
ns.db.chars["Altmage-MockRealm"] = nil
wipe(ns.char.wishlist)
ns.Wishlist.Mirror()
end)()

---------------------------------------------------------------- 1.15.0: PvP
;(function()
wipeFilters()
wipe(UI.sections)
local level, faction = MOCK.level, MOCK.faction
MOCK.level, MOCK.faction, MOCK.classFile = 25, "Alliance", "ROGUE"
ns.db.lastPvP, UI.selected.pvp = nil, nil
SlashCmdList.FOREVERLOOT("pvp")
local pvpRows = {}
for _, r in ipairs(listRows()) do if r.entry and r.entry.sections then pvpRows[#pvpRows + 1] = r end end
check(UI:Part() == "pvp" and #pvpRows == 7 and #ns.PvP == 7 and listRows()[1].name:GetText() == "PvP",
	"/fl pvp lists Premier gear, upgrades, rank rewards and four battlegrounds, under PvP", #pvpRows)
check(UI.current and UI.current.key == "AB", "at 25 it opens on the newest battleground you can join", UI.current and UI.current.key)
check(pvpRows[1].art:GetTexture() ~= nil, "the list has icons")

-- the data: every item bundled and priced, every epic piece made from a blue piece and a Seal
local missing, unpriced, bad = {}, {}, {}
for _, e in ipairs(ns.PvP) do
	for _, s in ipairs(e.sections) do
		for _, id in ipairs(s.items) do
			if not ns.Items[id] then missing[#missing + 1] = id end
			if e.kind ~= "upgrade" and not ns.PvPPrice(id) then unpriced[#unpriced + 1] = id end
			local up = e.kind == "upgrade" and ns.PvPUpgrade[id]
			if e.kind == "upgrade" and not (up and ns.Items[up[1]] and ns.Items[up[1]][2] == 3 and ns.Items[up[2]]
				and ns.Items[up[2]][1]:find("Seal", 1, true)) then bad[#bad + 1] = id end
		end
	end
end
check(#missing == 0, "every PvP item is in the item table", table.concat(missing, ","))
check(#unpriced == 0, "every PvP item you buy has a price", table.concat(unpriced, ","))
check(#bad == 0, "every epic Premier piece names its blue piece and Seal", table.concat(bad, ","))
check(ns.PvPPrice(272457) == "9,000 Honor · 15 AV", "Premier heads cost Honor and Alterac Valley marks", ns.PvPPrice(272457))

-- Premier gear: your side's sets, yours in gold, each piece's price on its row
UI:Select(ns.PvP[1])
openAll()
local titles, horde = {}, 0
for _, w in ipairs(entries("wing")) do
	local t = w.data.text
	titles[#titles + 1] = t
	if t:find("Champion's", 1, true) then horde = horde + 1 end
end
check(#titles == 15 and horde == 0, "an Alliance player sees the 15 Alliance sets", #titles .. " sets, " .. horde .. " Horde")
local rogue
for _, w in ipairs(entries("wing")) do if w.data.right:find("Rogue", 1, true) then rogue = w.data.text end end
check(rogue == "Lieutenant Commander's Vestments", "each set says its class", rogue)
local first = entries("item")[1]
check(first and first.data.source:find("Honor", 1, true) and first.data.from:find("Captain Dirgehammer", 1, true),
	"rows say the price, tooltips who sells it", first and (first.data.source .. " / " .. first.data.from))
check(#entries("qline") == 1 and entries("qline")[1].data.giver[3] ~= nil, "the quartermaster's line has a map pin")
ns.char.filters.myClass = true
UI:Refresh()
openAll()
check(#entries("wing") == 1 and #entries("note") == 1, "My class keeps the rogue's set and says how many it hid", #entries("wing"))
wipeFilters()

-- the epic upgrades say the Seal and its rank
MOCK.faction = "Horde"
UI:Select(ns.PvP[2])
openAll()
local cowl
for _, e in ipairs(entries("item")) do if e.data.itemID == 272498 then cowl = e.data end end
check(cowl and cowl.source == "Seal · 2,650 Honor" and cowl.from:find("Premier Magus Hood", 1, true)
	and cowl.from:find("Rank 13 (Warlord)", 1, true), "the Warlord's cowl is the hood plus a rank 13 Seal", cowl and cowl.from)

-- rank rewards: the ranks you don't hold yet are grey (1.16.0: no "reached")
MOCK.faction, MOCK.pvpRank = "Alliance", 8
UI:Select(ns.PvP[3])
local reached, notYet
for _, w in ipairs(entries("wing")) do
	if w.data.text:find("^Rank 8:") then reached = w.data end
	if w.data.text:find("^Rank 9:") then notYet = w.data end
end
check(reached and reached.color == nil and not reached.right:find("reached", 1, true) and notYet and notYet.color == ns.COLORS.grey,
	"rank 8 reached, rank 9 not", tostring(reached and reached.right))
check(UI.header.meta:GetText():find("Rank 8 (Knight-Captain)", 1, true), "the header says your rank", UI.header.meta:GetText())
MOCK.pvpRank = 0

-- a battleground: your standing in the list and header, its standings as sections
MOCK.rep[890] = 10000
UI:BuildList()
local wsg
for _, r in ipairs(listRows()) do if r.entry and r.entry.key == "WSG" then wsg = r end end
check(wsg and wsg.levels:GetText() == "Honored", "Warsong Gulch's row says you're Honored", wsg and wsg.levels:GetText())
UI:Select(wsg.entry)
check(UI.header.meta:GetText():find("Silverwing Sentinels: Honored", 1, true) and not UI.header.meta:GetText():find("Outriders", 1, true),
	"its header says your standing with your side's faction", UI.header.meta:GetText())
local standings = {}
for _, w in ipairs(entries("wing")) do standings[#standings + 1] = w.data.text end
check(table.concat(standings, ",") == "Friendly,Honored,Revered,Exalted", "sections by standing", table.concat(standings, ","))
MOCK.rep[890] = nil

-- tooltips name your side's vendor and standing
local function tip(itemID)
	local out = {}
	for _, l in ipairs(ns.TooltipLines(itemID) or {}) do out[#out + 1] = l[1] .. " = " .. l[2] end
	return table.concat(out, " | ")
end
check(tip(19323):find("PvP: Stormpike Guard = Exalted", 1, true) and not tip(19323):find("Frostwolf", 1, true),
	"The Unstoppable Force: Exalted with the Stormpike Guard, for the Alliance", tip(19323))
MOCK.faction = "Horde"
check(tip(19323):find("PvP: Frostwolf Clan = Exalted", 1, true), "and the Frostwolf Clan for the Horde", tip(19323))
check(tip(272457):find("PvP: Lady Palanseer = 9,000 Honor · 15 AV", 1, true), "a Premier piece's tooltip says its price", tip(272457))

-- search: your side's pieces only (the Gear tab finds set pieces too: the PvP lists' only here)
local function pvpHits(text)
	search(text)
	local n = 0
	for _, g in ipairs(UI.searchGroups) do
		if g.entry.sections then
			for _, r in ipairs(g.rows) do if r.itemID then n = n + 1 end end
		end
	end
	return n
end
UI:SetMode("pvp")
check(pvpHits("magus") == 16, "a Horde search for magus finds the 8 blue and 8 epic mage pieces")
UI:ClearSearch()
MOCK.faction = "Alliance"
check(pvpHits("magus") == 0, "and an Alliance one finds none")
UI:ClearSearch()

-- the Premier sets are on the Sets tab, priced
MOCK.faction = "Horde"
local regalia
for _, st in ipairs(ns.Sets) do for _, id in ipairs(st.pieces) do if id == 272457 then regalia = st end end end
check(regalia and regalia.name == "Champion's Regalia", "Champion's Regalia is on the Sets tab", regalia and regalia.name)
UI:SetMode("sets")
UI:Select(regalia)
openAll()
local priced = 0
for _, e in ipairs(entries("item")) do if e.data.source:find("Honor", 1, true) then priced = priced + 1 end end
check(priced == #regalia.pieces, "and every piece says its price there", priced .. " of " .. #regalia.pieces)

-- the wishlist files PvP gear under its vendor list
ns.Wishlist.Toggle(272457)
local premier
for _, e in ipairs(UI.modes.wishlist.Entries()) do if e.key == "PREMIER" then premier = e end end
check(premier, "a wanted Premier piece is listed under Premier gear")
ns.Wishlist.Toggle(272457)

-- every view renders, every section open, for each side and for neither
for _, f in ipairs({ "Alliance", "Horde", false }) do
	MOCK.faction = f or nil
	UI:SetMode("pvp")
	for _, e in ipairs(ns.PvP) do UI:Select(e); openAll() end
end
check(true, "every PvP view renders for either side or none")
MOCK.level, MOCK.faction = level, faction
wipe(UI.sections)
tab("instances"):Click()
end)()

---------------------------------------------------------------- 1.16.0: navigation
;(function()
wipeFilters()
wipe(UI.sections)
wipe(UI.backStack)
local K = ns.UIKit
local level, faction, classFile = MOCK.level, MOCK.faction, MOCK.classFile
MOCK.level, MOCK.faction, MOCK.classFile = 25, "Alliance", "ROGUE"
SlashCmdList.FOREVERLOOT("dungeons")
UI.loot._h, UI.list._h = 422, 400
local function row(kind, pred)
	for _, w in ipairs(painted(kind)) do if w:IsShown() and pred(w) then return w end end
end
local function entryOf(kind, pred)
	for _, e in ipairs(UI.entries) do if e.kind == kind and pred(e) then return e end end
end
-- an item's row, scrolled into view if it's out of it
local function itemRow(id)
	local w = row("item", function(x) return x.itemID == id end)
	if w then return w end
	local e = entryOf("item", function(x) return x.data.itemID == id end)
	if e then UI.loot:ScrollTo(e.y) end
	return row("item", function(x) return x.itemID == id end)
end
local function hover(w)
	w:GetScript("OnEnter")(w)
	return MOCK.TooltipText()
end
local function inView(e)
	local top = UI.loot:GetVerticalScroll()
	return e.y >= top and e.y + e.h <= top + UI.loot:GetHeight()
end
local dm = ns.DungeonByKey.DM
local vancleef
for _, b in ipairs(dm.bosses) do if b.name == "Edwin VanCleef" then vancleef = b end end
local BOSS_ID = "d:DM:b:Edwin VanCleef"
local ARMOR = 10399   -- Blackened Defias Armor: VanCleef's, and a Defias Leather piece

-- no Back until there's somewhere to go back to
UI:Select(ns.DungeonByKey.RFC)
check(not UI.header.back:IsShown(), "no Back button before a jump")

-- a boss's and a dungeon's names find their drops
search("vancleef")
local all = true
for _, e in ipairs(entries("item")) do if not (e.data.place and e.data.place.boss == "Edwin VanCleef") then all = false end end
check(#entries("item") == #vancleef.loot and all, "\"vancleef\" lists his drops", #entries("item"))
search("strat")
local strat = 0
for _, g in ipairs(UI.searchGroups) do if g.entry.key == "STRAT" then strat = strat + 1 end end
check(strat == 3, "\"strat\" lists Stratholme's: each wing's, and what drops in either", strat)

-- a search result goes to where it comes from: its boss opened, the row in view and lit
search("vancleef")
local scroll = UI.loot:GetVerticalScroll()
local r = itemRow(ARMOR)
check(r and hover(r):find("Click: go to Edwin VanCleef", 1, true), "a search result's tooltip says where a click goes")
r:Click()
local e = entryOf("item", function(x) return x.data.itemID == ARMOR end)
check(UI:Part() == "dungeons" and UI.current == dm and not UI:IsSearching() and UI.sections[BOSS_ID] and e,
	"clicking it opens Edwin VanCleef on The Deadmines' page")
local opened = {}
for id, on in pairs(UI.sections) do if on then opened[#opened + 1] = id end end
check(#opened == 1, "only his section opens", table.concat(opened, ", "))
check(e and inView(e) and UI.flash:IsShown() and select(3, UI.flash:GetPoint(1)) == -e.y, "the row is in view and lit",
	e and (e.y .. " at " .. UI.loot:GetVerticalScroll()))
check(UI.header.back:IsShown() and hover(UI.header.back):find("Back to the search results", 1, true), "Back shows, and says where it goes")
check(not hover(itemRow(ARMOR)):find("Click: go to", 1, true), "on its own boss the row keeps its Wowhead link")
local depth = #UI.backStack
itemRow(ARMOR):Click()
check(#UI.backStack == depth and UI.lastURL and UI.lastURL.url:find("item=" .. ARMOR, 1, true), "and a click there gives it")
UI.header.back:Click()
check(UI:IsSearching() and UI.filter.text == "vancleef" and UI:Part() == "dungeons" and #entries("item") == #vancleef.loot
	and UI.loot:GetVerticalScroll() == scroll and not UI.header.back:IsShown(), "Back comes back to the same results, opened as they were")

-- a set's piece, and an item on the wishlist
UI:ClearSearch()
local defias
for _, st in ipairs(ns.Sets) do for _, id in ipairs(st.pieces) do if id == ARMOR then defias = st end end end
UI:SetMode("sets")
UI:Select(defias)
itemRow(ARMOR):Click()
check(UI:Part() == "dungeons" and UI.current == dm and UI.sections[BOSS_ID], "a set piece goes to its boss")
UI:GoBack()
check(UI:Part() == "sets" and UI.current == defias, "and Back to the set")
ns.Wishlist.Toggle(ARMOR)
tab("wishlist"):Click()
openAll()
check(hover(itemRow(ARMOR)):find("Click: go to Edwin VanCleef", 1, true), "a wishlist row says where it goes")
itemRow(ARMOR):Click()
check(UI:Part() == "dungeons" and UI.current == dm, "and goes there")
ns.Wishlist.Toggle(ARMOR)
wipe(UI.backStack)

-- a quest reward, a recipe's item
local questItem, quest, questD
for _, d in ipairs(ns.Dungeons) do
	for _, q in ipairs(d.quests or {}) do
		local id = q.choices and q.choices[1]
		local src = id and ns.SourcesOf(id)
		if not questItem and id and #src == 1 and ns.QuestOpenToMe(q) and K.Visible(id) and ns.QuestStatus(q.id, q) ~= "other" then
			questItem, quest, questD = id, q, d
		end
	end
end
check(UI:Reveal(questItem) and UI.current == questD and UI.sections["d:" .. questD.key .. ":quests"]
	and UI.sections["q:" .. questD.key .. ":" .. (quest.id or quest.name)] and itemRow(questItem), "a quest reward opens its quest", questItem)
local crafted, recipe, prof
for _, p in ipairs(ns.Professions) do
	for _, rec in ipairs(p.recipes) do
		if not crafted and rec.item and #ns.SourcesOf(rec.item) == 1 then crafted, recipe, prof = rec.item, rec, p end
	end
end
check(UI:Reveal(crafted) and UI.mode == "professions" and UI.current == prof
	and entryOf("recipe", function(x) return x.data.recipe == recipe end), "a crafted item opens its recipe", crafted)

-- filters that hide the item still open its boss, whose note says so
local plate, plateBoss
for _, d in ipairs(ns.Dungeons) do
	for _, b in ipairs(d.bosses) do
		for _, id in ipairs(b.loot) do
			if not plate and not (b.trash or b.unconfirmed) and #ns.SourcesOf(id) == 1 and ns.Items[id] and ns.Items[id][3]:find("^Plate")
				and not K.UsableBy(id, "ROGUE") then plate, plateBoss = id, b end
		end
	end
end
ns.char.filters.myClass = true
UI:LootFiltersChanged()
UI:Reveal(plate)
local bossID = "d:" .. plateBoss.dungeon.key .. ":b:" .. ((plateBoss.wing and (plateBoss.wing .. ":")) or "") .. plateBoss.name
local bar = entryOf("boss", function(x) return x.data.id == bossID end)
check(UI.current == plateBoss.dungeon and UI.sections[bossID] and bar and bar.data.right:find(" of ", 1, true)
	and not entryOf("item", function(x) return x.data.itemID == plate end), "a hidden item still opens its boss, whose bar counts it hidden", plate)
wipeFilters()
UI:LootFiltersChanged()

-- PvP: an epic upgrade goes to its Seal, a Seal to your class's upgrade
UI:SetMode("pvp")
UI:Select(ns.PvP[2])
openAll()
local vest
for _, s in ipairs(ns.PvP[2].sections) do if s.side == 1 and s.class == 8 then vest = s end end
local epic = vest.items[1]
local seal = ns.PvPUpgrade[epic][2]
check(hover(itemRow(epic)):find("Click: go to " .. ns.ItemDisplay(seal), 1, true), "an epic upgrade's tooltip names its Seal")
itemRow(epic):Click()
check(UI:Part() == "pvp" and UI.current == ns.PvP[3] and itemRow(seal), "clicking it goes to the Seal")
itemRow(seal):Click()
local here = entryOf("item", function(x) return ns.PvPUpgrade[x.data.itemID] and ns.PvPUpgrade[x.data.itemID][2] == seal end)
check(UI.current == ns.PvP[2] and here and UI.sections["pvp:UPGRADES:1:" .. vest.name], "and the Seal back to the rogue's upgrade")
wipe(UI.backStack)

-- a quest found by a search comes back to it
tab("instances"):Click()
search("stratholme")
local qline = row("qline", function(w) return w.entry.questID ~= nil end)
for _, e in ipairs(UI.entries) do
	if not qline and e.kind == "qline" and e.data.questID then UI.loot:ScrollTo(e.y); qline = row("qline", function(w) return w.entry == e.data end) end
end
check(qline ~= nil, "a search lists the quests it finds by name")
local qid = qline.entry.questID
qline:Click()
check(not UI:IsSearching() and UI.current and UI.header.back:IsShown()
	and UI.sections["q:" .. (UI.current.parent or UI.current).key .. ":" .. qid], "a quest opens on its page")
UI.header.back:Click()
check(UI:IsSearching() and UI.filter.text == "stratholme", "and Back comes back to the search")
UI:ClearSearch()

-- the header links an instance's loot and its quests
tab("instances"):Click()
UI:Select(dm)
local link = UI.header.link
local mine = 0
for _, q in ipairs(dm.quests) do if ns.QuestStatus(q.id, q) ~= "other" and ns.QuestOpenToMe(q) then mine = mine + 1 end end
check(link:IsShown() and link.text:GetText() == "Quests (" .. mine .. ")", "The Deadmines' header links its quests", link.text:GetText())
UI.loot:ScrollTo(0)
link:Click()
check(UI:Part() == "dungeons" and UI.current == dm and UI.sections["d:DM:quests"] and UI.loot:GetVerticalScroll() > 0,
	"which opens them on the page, scrolled to")
UI:GoBack()
check(UI:Part() == "dungeons" and UI.current == dm and not UI.header.back:IsShown(), "Back goes back")
UI:Select(ns.DungeonByKey.HOT)
search("gloves")
check(not UI.header.link:IsShown(), "search results have no link")
UI:ClearSearch()

-- a page opens where it was left this session
UI:Select(ns.DungeonByKey.BRD)
openAll()
UI.loot:ScrollTo(300)
UI:Select(ns.DungeonByKey.RFC)
check(UI.loot:GetVerticalScroll() == 0, "another page opens at its top")
UI:Select(ns.DungeonByKey.BRD)
check(UI.loot:GetVerticalScroll() == 300, "a page opens where it was left", UI.loot:GetVerticalScroll())
tab("professions"):Click()
tab("instances"):Click()
check(UI.current == ns.DungeonByKey.BRD and UI.loot:GetVerticalScroll() == 300, "a tab switch keeps it too")
search("gloves")
UI:ClearSearch()
check(UI.loot:GetVerticalScroll() == 300, "and a search", UI.loot:GetVerticalScroll())

-- the tab and each tab's page are this character's
check(ns.char.place.mode == "instances" and ns.char.place.lastInstance == "dungeons" and ns.char.place.lastDungeon == "BRD" and ns.char.place.seeded,
	"the character keeps its tab and page")

-- the list moves to the open entry when it isn't in view, and stays put when it is
UI.list:ScrollTo(0)
SlashCmdList.FOREVERLOOT("scholomance")
local sel
for _, lr in ipairs(listRows()) do if lr.isSelected then sel = lr end end
local top = UI.list:GetVerticalScroll()
check(UI.current == ns.DungeonByKey.SCHOLO and not UI:IsSearching() and sel and sel.listY >= top and sel.listY + sel:GetHeight() <= top + 400,
	"/fl scholomance opens it, its row scrolled into view", top)
-- (another row wholly in view)
local other
for _, lr in ipairs(listRows()) do
	if not other and lr ~= sel and lr.listY >= top and lr.listY + lr:GetHeight() <= top + 400 then other = lr end
end
other:Click()
check(UI.current == other.entry and top > 0 and UI.list:GetVerticalScroll() == top, "clicking a row in view leaves the list alone")
SlashCmdList.FOREVERLOOT("strat")
check(UI.current.parent == ns.DungeonByKey.STRAT and not UI:IsSearching(), "/fl strat opens Stratholme, on one of its wings")
SlashCmdList.FOREVERLOOT("ubrs")
check(UI.current == ns.DungeonByKey.BRS.pages[2] and not UI:IsSearching(), "/fl ubrs opens Upper Blackrock Spire")
SlashCmdList.FOREVERLOOT("lower blackrock spire")
check(UI.current == ns.DungeonByKey.BRS.pages[1], "/fl lower blackrock spire opens Lower Blackrock Spire")
SlashCmdList.FOREVERLOOT("dire maul w")
check(UI.current == ns.DungeonByKey.DIRE.pages[2], "/fl dire maul w opens Dire Maul West")
SlashCmdList.FOREVERLOOT("scarlet monastery")
check(UI.current.parent == ns.DungeonByKey.SM, "/fl scarlet monastery opens it, on one of its wings")
SlashCmdList.FOREVERLOOT("shadow")
check(UI:IsSearching() and UI.filter.text == "shadow", "/fl shadow is still a search (item names have the word)")
SlashCmdList.FOREVERLOOT("black")
check(UI:IsSearching() and UI.filter.text == "black", "/fl black, several places, is a search")
UI:ClearSearch()
SlashCmdList.FOREVERLOOT("|cff0070dd|Hitem:" .. ARMOR .. "::::::::|h[Blackened Defias Armor]|h|r")
check(UI.current == dm and UI.sections[BOSS_ID], "/fl with a linked item goes to where it comes from")
MOCK.printed = {}
SlashCmdList.FOREVERLOOT("|cffffffff|Hitem:6948::::::::|h[Hearthstone]|h|r")
check(UI.current == dm, "a linked item nothing lists changes nothing")
wipe(UI.backStack)

-- searching: groups start open, closed ones stay closed as the search changes, Clear forgets
-- them, Enter opens them all
UI.searchBox:Type("gloves")
check(#entries("item") == gloves, "search groups start open", #entries("item"))
UI:ToggleAllSections()
UI.searchBox:Type("glove")
check(#entries("item") == 0, "the closed groups stay closed as the text changes")
UI:ClearSearch()
UI.searchBox:Type("gloves")
check(#entries("item") == gloves, "Clear search forgot them")
UI:ToggleAllSections()
UI.searchBox:GetScript("OnEnterPressed")(UI.searchBox)
check(#entries("item") == gloves, "Enter opens every group", #entries("item"))
UI:ClearSearch()

-- a Slot or Type on an open dungeon looks there first
UI:Select(dm)
UI:SetFilter("slot", "hands")
check(UI.filter.focus == dm and listRows()[1].entry == nil, "a Slot picked on The Deadmines narrows to it, All dungeons a click away")
UI:ClearSearch()
check(UI.current == dm, "and Clear search goes back to it")

-- opening the window in a dungeon with one of its bosses targeted opens that boss
wipe(UI.sections)
UI:Hide()
UI.lastAutoDungeon = nil
MOCK.instance = { dm.name, "party", 1, "", 5, 0, false, 36 }
MOCK.units.target = { guid = "Creature-0-1-2-3-639-00004A1B2C", name = "Edwin VanCleef", level = 21 }
SlashCmdList.FOREVERLOOT("")
check(UI.current == dm and UI.sections[BOSS_ID] and not UI.header.back:IsShown(), "in The Deadmines with VanCleef targeted, his drops are open")
wipe(UI.sections)
UI:Hide()
MOCK.units.target = { guid = MOCK.Secret(), name = MOCK.Secret(), level = 21 }
SlashCmdList.FOREVERLOOT("")
check(UI.current == dm and not UI.sections[BOSS_ID], "a secret target is left alone")
UI:Hide()
MOCK.units.target = { guid = "Creature-0-1-2-3-639-00004A1B2C", name = "Edwin VanCleef", level = 21 }
local combat = InCombatLockdown
InCombatLockdown = function() return true end
SlashCmdList.FOREVERLOOT("")
InCombatLockdown = combat
check(not UI.sections[BOSS_ID], "and so is one in combat")
UI:Hide()
MOCK.units.target = nil
MOCK.instance = { "Elwynn Forest", "none", 0, "", 0, 0, false, 0 }

-- the minimap button names every tab
ns.minimapButton:GetScript("OnEnter")(ns.minimapButton)
local tip = MOCK.TooltipText()
check(tip:find("quests", 1, true) and tip:find("sets", 1, true) and tip:find("PvP", 1, true) and tip:find("professions", 1, true)
	and tip:find("wishlist", 1, true), "the minimap tooltip names every tab")

MOCK.level, MOCK.faction, MOCK.classFile = level, faction, classFile
wipe(UI.sections)
wipe(UI.backStack)
UI:Show()   -- the checks after this one expect the window open
end)()

---------------------------------------------------------------- 1.16.0: look
;(function()
local K, C, Group = ns.UIKit, ns.COLORS, ns.Group
local level, faction = MOCK.level, MOCK.faction
wipeFilters()
wipe(UI.sections)
-- each page opens at the top, as the checks below expect (pages otherwise reopen where they were left)
wipe(UI.scrolls)
wipe(UI.backStack)
wipe(ns.char.wishlist)
-- the x of a right-anchored point, SetPoint("RIGHT", x, y) or SetPoint("RIGHT", rel, "LEFT", x, y)
local function rightX(fs)
	local p, a, _, c = fs:GetPoint(1)
	if p ~= "RIGHT" then return nil end
	return type(a) == "number" and a or c
end
local function paintedFor(kind, data)
	for _, w in ipairs(painted(kind)) do if w.entry == data then return w end end
end
local function itemRow(itemID)
	for _, r in ipairs(painted("item")) do if r.itemID == itemID then return r end end
end
local RATE_COLUMN, WANTED_COLUMN = 40 + 6, 120 + 10

-- one right edge
check(K.TEXT_RIGHT == -28, "one right edge for every row's right text", K.TEXT_RIGHT)
tab("instances"):Click()
UI:Select(ns.DungeonByKey.SM)
local wing = painted("wing")[1]
check(wing and rightX(wing.levels) == K.TEXT_RIGHT, "a wing's levels end at it", wing and rightX(wing.levels))
UI:Select(ns.DungeonByKey.DM)
openAll(true)
local boss = painted("boss")[1]
local qline
for _, e in ipairs(entries("qline")) do
	if not qline then
		UI.loot:ScrollTo(e.y)
		qline = paintedFor("qline", e.data)
	end
end
UI.loot:ScrollTo(0)
check(boss and rightX(boss.tag) == K.TEXT_RIGHT, "so does a boss's count", boss and rightX(boss.tag))
check(qline and rightX(qline.right) == K.TEXT_RIGHT, "and a quest line's right text", qline and rightX(qline.right))
local plain
for _, r in ipairs(painted("item")) do
	if not r.pctValue and not r.rateColumn and not r.wantColumn and not r.sourceText then plain = r end
end
check(plain and rightX(plain.type) == K.TEXT_RIGHT and not plain.pct:IsShown(),
	"a boss with no drop rates keeps no column for them: its types end at the edge", plain and rightX(plain.type))
local typesFixed = true
for _, r in ipairs(painted("item")) do
	local want = math.max(96, math.ceil(#(r.type:GetText() or "") * 6))
	if r.type:GetWidth() ~= want then typesFixed = false end
end
check(typesFixed, "an item's type is 96 wide (more if it needs it), so the tags before it line up")

-- Molten Core: its rates in their column, Classic said once
UI:SetMode("raids")
UI:Select(ns.DungeonByKey.MC)
UI:SectionState()["d:MC:b:" .. ns.DungeonByKey.MC.bosses[1].name] = true
UI:Refresh()
local rated, classicTags, classicRows = 0, 0, 0
for _, r in ipairs(painted("item")) do
	if ns.Items[r.itemID][4] == 2 then classicRows = classicRows + 1 end
	if r.pctValue and r.pct:IsShown() and rightX(r.pct) == K.TEXT_RIGHT and rightX(r.type) == K.TEXT_RIGHT - RATE_COLUMN then
		rated = rated + 1
	end
	if r.badge:IsShown() and r.badge:GetText() == "Classic" then classicTags = classicTags + 1 end
end
local first = ns.DungeonByKey.MC.bosses[1]
check(rated > 0 and rated == #painted("item"), "a boss's drop rates end at the edge, its types just left of them",
	rated .. " of " .. #painted("item"))
check(classicTags == 0 and classicRows > 0, "a Classic raid's drops don't each say Classic", classicTags .. " of " .. classicRows)
UI.searchBox:Type("lawbringer")
openAll()
local tagged
for _, r in ipairs(painted("item")) do if r.badge:IsShown() and r.badge:GetText() == "Classic" then tagged = true end end
check(tagged, "search results still do")
UI:ClearSearch()

-- who wants it: names in class colors where the rate was, the rate in the tooltip
local x, y, z, mine = first.loot[1], first.loot[2], first.loot[3], first.loot[4]
local now = time()
Group.members.Bob = { class = "PALADIN", items = { [x] = true }, time = now }
Group.members.Carl = { class = "WARRIOR", items = { [x] = true }, time = now }
ns.db.chars["Altmage-MockRealm"] = { class = "MAGE", level = 60, wishlist = { [x] = true, [y] = true }, owned = {} }
ns.Wishlist.Toggle(mine)
UI:Refresh()
local rx, ry, rz, rmine = itemRow(x), itemRow(y), itemRow(z), itemRow(mine)
check(rx and rx.who:IsShown() and not rx.pct:IsShown() and rx.who:GetText():find("Bob", 1, true) and rx.who:GetText():find("Carl", 1, true)
	and rx.who:GetText():find(" %+1$") and rx.who:GetText():find("|c", 1, true), "an item three others want names two, in class colors, then +1",
	rx and rx.who:GetText())
check(ry and ry.who:GetText() == ns.ClassName("Altmage", "MAGE"), "one an alt wants names the alt", ry and ry.who:GetText())
check(rx and rightX(rx.who) == K.TEXT_RIGHT and rightX(rx.type) == K.TEXT_RIGHT - WANTED_COLUMN and rz
	and rightX(rz.type) == K.TEXT_RIGHT - WANTED_COLUMN and rz.pct:IsShown(),
	"the boss's other drops keep their rates and line up with the names", rz and rightX(rz.type))
check(rmine and rmine.wanted:IsShown() and not rmine.who:IsShown(), "your own want is the star, not a name")
local tips = K.LootTooltipLines and K.LootTooltipLines(rx) or nil
local bossBar
for _, b in ipairs(painted("boss")) do if b.entry.name == first.name then bossBar = b end end
check(bossBar and bossBar.entry.tag:find("   ·   3 wanted$"), "the boss's count says how many drops are wanted", bossBar and bossBar.entry.tag)
check(entries("boss")[2].data.tag:find("wanted", 1, true) == nil, "a boss nobody wants anything from doesn't say it")

-- the star: not on your own wishlist, yes on an alt's
ns.db.chars["Altmage-MockRealm"].wishlist[mine] = true
tab("wishlist"):Click()
UI:Select(UI.modes.wishlist.Entries()[1])
openAll()
local own = itemRow(mine)
check(own and not own.wanted:IsShown() and not own.who:IsShown() and own.source:IsShown(),
	"your own wishlist doesn't star its rows, and keeps where each comes from")
local altEntry
for _, e in ipairs(UI.modes.wishlist.Entries()) do if e.alt then altEntry = e end end
UI:Select(altEntry)
openAll()
local alts = itemRow(mine)
check(alts and alts.wanted:IsShown(), "an alt's wishlist stars what's on yours")
ns.Wishlist.Toggle(mine)
wipe(Group.members)
ns.db.chars["Altmage-MockRealm"] = nil

-- a boss the filters leave empty: dimmed, no plus, doesn't open
tab("instances"):Click()
ns.char.filters.myClass = true
local empty
for _, d in ipairs(ns.Dungeons) do
	UI:Select(d)
	for _, e in ipairs(UI.entries) do if e.kind == "boss" and e.data.empty then empty = empty or e end end
	if empty then break end
end
if empty then UI.loot:ScrollTo(empty.y) end
local eb = empty and paintedFor("boss", empty.data)
check(eb and eb.name._textColor[1] == C.grey[1] and eb._mouse == false and not eb.icon:IsShown() and eb.sectionId == nil,
	"a boss with nothing left after the filters is grey, has no plus and doesn't open", empty and empty.data.name)
UI.loot:ScrollTo(0)
wipeFilters()

-- the list: a search's counts under the names, Sets' right column as wide as its level
UI.searchBox:Type("gloves")
local counted
for _, r in ipairs(listRows()) do
	if r.count:IsShown() and r.entry then
		local p, rel = r.count:GetPoint(1)
		counted = p == "TOPRIGHT" and rel == r.sub and r.sub:GetWidth() == r.name:GetWidth() - 30
	end
end
check(counted, "a search's match count sits under the name, at the right, and the name keeps its width")
UI:ClearSearch()
UI:SetMode("sets")
local narrow = true
for _, r in ipairs(listRows()) do if r.levels:GetWidth() == 44 then narrow = false end end
check(narrow, "the Sets list's level column is only as wide as the level")

-- Sets: bonuses where the icons start, each row as tall as its text
local defias
for _, st in ipairs(ns.Sets) do if st.name == "Defias Leather" then defias = st end end
UI:Select(defias)
openAll()
local sized, at24 = true, true
for _, e in ipairs(entries("text")) do
	local lines = math.max(1, math.ceil(#e.data.text * 6 / (UI.contentWidth - 24 - 10)))
	if e.h ~= 12 * lines + 8 then sized = false end
end
for _, w in ipairs(painted("text")) do
	local _, a = w.text:GetPoint(1)
	if a ~= 24 then at24 = false end
end
check(#entries("text") == #defias.bonuses and sized, "a bonus row is as tall as its wrapped text")
check(at24 and #painted("text") > 0, "and starts where the pieces' icons do")
local allClassic
for _, st in ipairs(ns.Sets) do
	local all = #st.pieces > 0
	for _, id in ipairs(st.pieces) do if not (ns.Items[id] and ns.Items[id][4] == 2) then all = false end end
	if all then allClassic = allClassic or st end
end
UI:Select(allClassic)
openAll()
local said = 0
for _, r in ipairs(painted("item")) do if r.badge:IsShown() and r.badge:GetText() == "Classic" then said = said + 1 end end
check(allClassic and #painted("item") > 0 and said == 0, "an all-Classic set's pieces don't each say Classic", allClassic and allClassic.name)

-- PvP
MOCK.level, MOCK.faction, MOCK.classFile = 60, "Alliance", "ROGUE"
UI:SetMode("pvp")
UI:Select(ns.PvP[1])
check(UI.header.meta:GetText() == "Level 55   ·   Honor and Marks of Honor", "Premier gear's header", UI.header.meta:GetText())
local plates, gaps = entries("wing"), true
for i = 2, #plates do
	if plates[i].y - (plates[i - 1].y + plates[i - 1].h) ~= K.SECTION_GAP then gaps = false end
end
check(#plates > 1 and gaps, "closed plates have a gap between them")

-- rank rewards: who sells them once, at the top; the ranks you haven't reached grey
MOCK.pvpRank = 8
UI:Select(ns.PvP[3])
local lines, firstWing, said = {}, nil, false
for i, e in ipairs(UI.entries) do
	if e.kind == "qline" then lines[#lines + 1] = e end
	if e.kind == "wing" and not firstWing then firstWing = i end
	if (e.data.right or ""):find("reached", 1, true) then said = true end
end
local before = true
for _, l in ipairs(lines) do if l.y > UI.entries[firstWing].y then before = false end end
check(#lines == 4 and before and lines[2].data.right == "Ranks 8-10, 12-13", "the rank vendors are listed once, at the top, with their ranks",
	#lines .. " / " .. tostring(lines[2] and lines[2].data.right))
local grey, gold = 0, 0
for _, w in ipairs(entries("wing")) do
	local rank = tonumber(w.data.text:match("^Rank (%d+)"))
	if rank and rank > 8 and w.data.color == C.grey then grey = grey + 1 end
	if rank and rank <= 8 and w.data.color == nil then gold = gold + 1 end
end
check(not said and grey == 6 and gold == 8, "ranks above yours are grey, nothing says reached", grey .. " grey, " .. gold .. " gold")
MOCK.pvpRank = 0

-- a battleground: each reward's copy for your level and the next one up
MOCK.rep[890] = 10500
local wsg
for _, e in ipairs(ns.PvP) do if e.key == "WSG" then wsg = e end end
UI:Select(wsg)
local vendorLine = entries("qline")[1]
check(#entries("qline") == 1 and vendorLine.data.right == nil, "the quartermaster's line doesn't repeat your standing")
local sections = {}
for _, s in ipairs(wsg.sections) do if s.side == 1 then sections[s.name] = s end end
local byName = {}
for _, w in ipairs(entries("wing")) do byName[w.data.text] = w.data end
check(byName.Honored and byName.Honored.color == nil and byName.Revered.color == C.grey and byName.Exalted.color == C.grey,
	"standings you haven't reached are grey")
check(byName.Revered.right:find("   ·   10,500 to go$") and not byName.Exalted.right:find("to go", 1, true)
	and not byName.Honored.right:find("to go", 1, true), "the next standing up says how far off it is", byName.Revered.right)
UI:SectionState()[byName.Honored.id] = true
UI:Refresh()
local names, twice, shown = {}, false, 0
for _, e in ipairs(entries("item")) do
	local name = ns.Items[e.data.itemID][1]
	if names[name] then twice = true end
	names[name] = true
	shown = shown + 1
end
local left = #sections.Honored.items - shown
check(shown > 0 and not twice and left > 0 and byName.Honored.right:find("   ·   " .. left .. " at other levels", 1, true),
	"at 60 each Honored reward is listed once, the copies for other levels counted", byName.Honored.right)
MOCK.level = 25
UI:Refresh()
local copies = {}
for _, e in ipairs(entries("item")) do
	local name = ns.Items[e.data.itemID][1]
	copies[name] = copies[name] or {}
	table.insert(copies[name], ns.Spec.RequiredLevel(e.data.itemID) or 0)
end
local pairsOk, two = true, 0
for _, list in pairs(copies) do
	if #list > 2 then pairsOk = false end
	if #list == 2 then
		two = two + 1
		table.sort(list)
		if not (list[1] <= 25 and list[2] > 25) then pairsOk = false end
	end
end
check(pairsOk and two > 0, "at 25 it's the copy you can use now and the next one up", two)
MOCK.rep[890] = nil
UI:Refresh()
byName = {}
for _, w in ipairs(entries("wing")) do byName[w.data.text] = w.data end
check(byName.Friendly and not byName.Friendly.right:find("to go", 1, true), "no standing, no to go")
local real = C_Reputation.GetFactionDataByID
C_Reputation.GetFactionDataByID = function(id)
	return { factionID = id, reaction = MOCK.Secret(), currentStanding = MOCK.Secret(), nextReactionThreshold = MOCK.Secret() }
end
local ok = pcall(UI.Refresh, UI)
byName = {}
for _, w in ipairs(entries("wing")) do byName[w.data.text] = w.data end
check(ok and byName.Friendly and not byName.Friendly.right:find("to go", 1, true), "a secret standing is left out, not an error")
C_Reputation.GetFactionDataByID = real
wipe(UI.sections)

-- the PvP search knows what's on your wishlist
ns.Wishlist.Toggle(272457)
MOCK.faction = "Horde"
UI:SetMode("pvp")
check(search("wanted") == 1, "a PvP search for wanted finds your wishlisted piece", #entries("item"))
UI:ClearSearch()
ns.Wishlist.Toggle(272457)
MOCK.level, MOCK.faction = level, faction
wipe(UI.sections)
tab("instances"):Click()
end)()

---------------------------------------------------------------- 1.16.0: use
;(function()
wipe(UI.scrolls)
wipe(UI.backStack)
local K, Spec, QI = ns.UIKit, ns.Spec, ns.QuestInfo
local saved = { level = MOCK.level, class = MOCK.classFile, faction = MOCK.faction, filters = {} }
for k, v in pairs(ns.char.filters) do saved.filters[k] = v end
local function reset()
	MOCK.questsDone, MOCK.questLog, MOCK.level, MOCK.faction, MOCK.classFile = {}, {}, 25, "Alliance", "ROGUE"
	MOCK.race = { "Human", "Human", 1 }
	ns.char.filters.myClass, ns.char.filters.hideClassic, ns.char.filters.spec = false, false, nil
	wipe(UI.sections)
end
reset()

-- My class keeps pre-raid gear of a lighter armor type: a level 58 warrior's standard list
MOCK.classFile, MOCK.level = "WARRIOR", 58
ns.char.filters.myClass = true
local PRE_RAID = { 11726, 15063, 15062, 12927, 14637, 14641, 14616, 15051, 19146, 13404 }
local hidden = {}
for _, id in ipairs(PRE_RAID) do if not K.Visible(id) then hidden[#hidden + 1] = ns.Items[id][1] end end
check(#hidden == 0, "a level 58 warrior's pre-raid list shows: Savage Gladiator Chain, Devilsaur, Mask of the Unforgiven...",
	table.concat(hidden, ", "))
ns.char.filters.spec = "fury"
hidden = {}
for _, id in ipairs(PRE_RAID) do if not K.Visible(id) then hidden[#hidden + 1] = ns.Items[id][1] end end
check(#hidden == 0, "for a Fury warrior too", table.concat(hidden, ", "))
ns.char.filters.spec = nil
local function has(e, text)
	for _, l in ipairs(e[7] or {}) do if l:find(text, 1, true) then return true end end
	return false
end
local function need(e)
	for _, l in ipairs(e[7] or {}) do
		local n = l:match("^Requires Level (%d+)")
		if n then return tonumber(n) end
	end
end
local function lowest(pred)
	local best
	for id, e in pairs(ns.Items) do if (not best or id < best) and pred(e, id) then best = id end end
	return best
end
local casterMail = lowest(function(e) local r = need(e); return e[3]:match("^Mail ") and r and r >= 45 and not e[8]
	and has(e, "Intellect") and has(e, "healing") and not has(e, "Strength") and not has(e, "Agility") and not has(e, "Attack Power") end)
local casterCloth = lowest(function(e) local r = need(e); return e[3]:match("^Cloth ") and r and r >= 50 and not e[8]
	and has(e, "Intellect") and has(e, "chance to hit by") and not has(e, "Strength") and not has(e, "Agility") end)
local oldMail = lowest(function(e) local r = need(e); return e[3]:match("^Mail ") and r and r >= 20 and r < 40 and not e[8]
	and has(e, "Strength") end)
check(casterMail and not K.Visible(casterMail), "but not mail with only a healer's stats", casterMail)
check(casterCloth and not K.Visible(casterCloth), "nor a cloth belt with Intellect and hit", casterCloth)
check(oldMail and not K.Visible(oldMail), "nor the Strength mail he outgrew", oldMail)
MOCK.classFile = "HUNTER"
check(K.Visible(15063) and K.Visible(15062) and not K.Visible(casterCloth), "a hunter at 58 sees Devilsaur, and no Intellect cloth")
MOCK.classFile = "PALADIN"
ns.char.filters.spec = "retribution"
check(K.Visible(11726), "a Retribution paladin sees Savage Gladiator Chain")
ns.char.filters.spec = "holy"
check(K.Visible(casterMail) and not K.Visible(15063), "a Holy one, healer's mail and no Devilsaur")
ns.char.filters.spec = nil
MOCK.classFile = "WARRIOR"
local text = K.ClassFilterText()
check(text:find("Lighter armor that needs level 40 or more shows when it has stats a Warrior spec wants.", 1, true)
	and not text:find("\226\128\148", 1, true), "the My class tooltip says when lighter armor shows", text)
MOCK.classFile = "MAGE"
check(not K.ClassFilterText():find("Lighter armor", 1, true), "a mage has no lighter armor to mention")
reset()

-- A quest you can pick up says where it starts; the "!" already says you can
SlashCmdList.FOREVERLOOT("dungeons")
local dm = ns.DungeonByKey.DM
local byID = {}
for _, q in ipairs(dm.quests) do if q.id then byID[q.id] = q end end
check(K.QuestTag(byID[168]):find("Stormwind City", 1, true) and not K.QuestTag(byID[168]):find("Available", 1, true),
	"a quest to pick up names the zone it starts in", K.QuestTag(byID[168]))
check(K.QuestTag(byID[373]):find("From an item", 1, true), "or that an item starts it", K.QuestTag(byID[373]))
check(K.QuestTag(byID[166]):find("6 quests first", 1, true), "other statuses keep their words", K.QuestTag(byID[166]))
UI:Select(dm)
UI.sections["d:DM:quests"] = true
UI:Refresh()
local ready, readyOrder = {}, true
for _, e in ipairs(entries("quest")) do
	if ns.QuestStatus(e.data.quest.id, e.data.quest) == "ready" then ready[#ready + 1] = e.data end
end
local function zoneRank(d)
	local from = QI[d.quest.id] and QI[d.quest.id].from
	return from[1] == "item" and "\255" or ns.MapName(from[3])
end
for i = 2, #ready do
	local a, b = ready[i - 1], ready[i]
	if zoneRank(a) > zoneRank(b) or (zoneRank(a) == zoneRank(b) and (a.quest.level or 0) > (b.quest.level or 0)) then readyOrder = false end
end
check(#ready >= 4 and readyOrder and K.QuestTag(ready[1].quest):find("Stormwind City", 1, true)
	and K.QuestTag(ready[#ready].quest):find("From an item", 1, true),
	"ready quests sort by start zone, then level", #ready > 0 and K.QuestTag(ready[1].quest))
local head
for _, e in ipairs(entries("quest")) do if e.data.quest.id == 168 then UI.loot:ScrollTo(e.y) end end
for _, w in ipairs(painted("quest")) do if w.entry.quest and w.entry.quest.id == 168 then head = w end end
head:GetScript("OnEnter")(head)
check(MOCK.TooltipText():find("Available", 1, true), "its tooltip keeps the full status")
head:GetScript("OnLeave")(head)

-- Details line up under the quest's name: the quests before it a step in, reward icons with the details
UI.sections["q:DM:166"] = true
UI:Refresh()
local detailX, stepX, rewardX = {}, {}, {}
local inDefias = false
for _, e in ipairs(UI.entries) do
	if e.kind == "quest" then inDefias = e.data.quest.id == 166
	elseif inDefias and e.kind == "qline" and e.data.status then stepX[14 + e.data.indent] = true
	elseif inDefias and e.kind == "qline" then detailX[14 + (e.data.indent or 0)] = true
	elseif inDefias and e.kind == "item" then rewardX[e.data.indent] = true end
end
local function only(set, x) local n = 0; for k in pairs(set) do n = n + 1; if k ~= x then return false end end; return n > 0 end
check(K.QUEST_DETAIL_X == 28 and only(detailX, 28) and only(stepX, 42) and only(rewardX, 28),
	"details at 28, the quests before it a step in (42), reward icons at 28")
reset()

-- For You: the dungeons at your level, then the next few levels', then the rest
MOCK.level = 20
SlashCmdList.FOREVERLOOT("you")
local bands = UI.modes.home.Entries()
local keys = {}
for _, b in ipairs(bands) do keys[#keys + 1] = b.key end
check(table.concat(keys, ",") == "now,next,later" and #listRows() == 3, "at 20 For You lists Now, Next and Later, no raids", table.concat(keys, ","))
check(listRows()[1].sub:GetText():find("Level 20", 1, true) and listRows()[2].sub:GetText():find("Levels 21-28", 1, true),
	"each row gives its levels", listRows()[2].sub:GetText())
local function names(band)
	UI:Select(band)
	local out, fit = {}, true
	for _, e in ipairs(entries("wing")) do out[#out + 1] = e.data.text end
	return out
end
local now = names(bands[1])
local nowText = table.concat(now, ",")
check(#now > 0 and not nowText:find("Zul'Farrak", 1, true) and not nowText:find("Stratholme", 1, true),
	"Now has no Zul'Farrak or Stratholme", nowText)
local allFit = true
for _, d in ipairs(ns.UIKit.DungeonPages()) do
	local listed = false
	for _, n in ipairs(now) do if n == d.name then listed = true end end
	if listed ~= (d.minLevel <= 20 and d.maxLevel >= 20) then allFit = false end
end
check(allFit, "Now is every dungeon whose levels hold yours")
check(UI.header.name:GetText() == "At your level" and UI.header.meta:GetText():find("^Level 20   ·   %d+ dungeons"),
	"its header says your level and counts them", UI.header.meta:GetText())
local nextText = table.concat(names(bands[2]), ",")
check(nextText:find("Razorfen Downs", 1, true) == nil and nextText:find("Scarlet Monastery", 1, true), "Next is the next few levels'", nextText)
check(table.concat(names(bands[3]), ","):find("Zul'Farrak", 1, true), "Later has the rest")
-- inside, the gear for you: each kept by My class's rules, none you've outgrown
UI:Select(bands[1])
openAll()
local mine, notMine = 0, 0
for _, e in ipairs(entries("item")) do
	if K.ForYou(e.data.itemID) then mine = mine + 1 else notMine = notMine + 1 end
end
check(mine > 0 and notMine == 0, "each dungeon's gear is what's for you", mine .. " / " .. notMine)
-- a wishlist item shows wherever it drops, first in its dungeon, and in the count
local wantedID
for _, e in ipairs(entries("item")) do if not wantedID then wantedID = e.data.itemID end end
local lowWant
for _, b in ipairs(ns.DungeonByKey.DM.bosses) do
	for _, id in ipairs(b.loot) do if not lowWant and not K.ForYou(id) and K.Visible(id) then lowWant = id end end
end
UI:ToggleWanted(lowWant)
openAll()
local first = {}
for i, e in ipairs(UI.entries) do
	if e.kind == "item" and UI.entries[i - 1] and UI.entries[i - 1].kind == "wing" then first[UI.entries[i - 1].data.text] = e.data.itemID end
end
check(first["The Deadmines"] == lowWant and UI.header.meta:GetText():find("1 wanted", 1, true),
	"a wanted item is listed first where it drops, and counted", UI.header.meta:GetText())
UI:ToggleWanted(lowWant)
-- the item's row goes to its boss
UI:Refresh()
openAll()
local gearEntry = entries("item")[1]
UI.loot:ScrollTo(gearEntry.y)
local gearRow
for _, w in ipairs(painted("item")) do if w.entry == gearEntry.data then gearRow = w end end
local gearPlace = gearEntry.data.place
gearRow:Click()
check(UI.mode == "instances" and (UI.current == gearPlace.instance or UI.current.parent == gearPlace.instance),
	"clicking gear on For You opens it on its boss", UI.current and UI.current.name)
UI:GoBack()
check(UI.mode == "home", "and Back returns")
-- each dungeon ends with a line to its page
local open
for _, e in ipairs(entries("qline")) do if (e.data.text or ""):find("^Open ") and not open then open = e end end
check(open and open.data.click, "each dungeon has a line to its page")
open.data.click()
check(UI.mode == "instances" and UI.current and UI.current.name == open.data.tipTitle, "which opens it", UI.current and UI.current.name)
-- raids from 50
MOCK.level = 52
UI:SetMode("home")
UI:BuildList()
local last = UI.modes.home.Entries()[#UI.modes.home.Entries()]
check(last.key == "raids", "from 50 there's a Raids page")
UI:Select(last)
check(UI.header.name:GetText() == "Raids" and #entries("wing") == #ns.Raids, "with every raid", #entries("wing"))
-- the spec
ns.char.filters.spec = nil
UI:Select(UI.modes.home.Entries()[1])
check(UI.header.note:GetText():find("Pick your spec", 1, true), "with no spec picked, the header says to pick one")
reset()

-- A search shows a quest's rewards that matched, under the quest
SlashCmdList.FOREVERLOOT("dungeons")
UI.searchBox:Type("gloves")
openAll()
local underQuest, wrongSlot, rewards = 0, 0, 0
for _, e in ipairs(UI.entries) do
	if e.kind == "item" then
		if e.data.place and e.data.place.quest then
			rewards = rewards + 1
			if e.data.indent == 33 then underQuest = underQuest + 1 end
			if K.SearchInfo(e.data.itemID).slot ~= "hands" then wrongSlot = wrongSlot + 1 end
		end
	end
end
check(underQuest > 0 and wrongSlot == 0 and underQuest == rewards, "a reward search lists the gloves under each quest", underQuest)
UI.searchBox:Type("gryan")
openAll()
check(#entries("qline") > 0 and #entries("item") == 0, "a quest found by its giver lists no rewards", #entries("item"))
local reward = byID[166].choices[1]
ns.Wishlist.Toggle(reward)
UI.searchBox:Type("wanted")
openAll()
local wantedQuest, wantedRow = false, false
for _, e in ipairs(UI.entries) do
	if e.kind == "qline" and e.data.questID == 166 then wantedQuest = true end
	if e.kind == "item" and e.data.itemID == reward then wantedRow = true end
end
check(wantedQuest and wantedRow, "\"wanted\" finds the quest with your wishlist reward, and shows it")
ns.Wishlist.Toggle(reward)
UI:ClearSearch()
reset()

-- The wishlist's Everything page goes by slot
wipe(ns.char.wishlist)
local picks = { 15063, 15062, 11726, 19146, 12927 }
for _, id in ipairs(picks) do ns.Wishlist.Toggle(id) end
ns.Wishlist.Toggle(987654)
SlashCmdList.FOREVERLOOT("wishlist")
UI:Select(listRows()[1].entry)
local slots = {}
for _, e in ipairs(entries("wing")) do slots[#slots + 1] = e.data.text .. "=" .. e.data.right end
check(table.concat(slots, ",") == "Shoulder=1 item,Chest=1 item,Wrist=1 item,Hands=1 item,Legs=1 item,Other=1 item",
	"Everything groups the wishlist by slot, in sheet order", table.concat(slots, ","))
openAll()
local sourced = 0
for _, e in ipairs(entries("item")) do if e.data.source and e.data.source ~= "" then sourced = sourced + 1 end end
check(#entries("item") == 6 and sourced == 5, "each row keeps its source on the right", sourced)
local dropSource
for _, r in ipairs(listRows()) do
	if r.entry and r.entry.minLevel and not dropSource then dropSource = r end
end
dropSource:Click()
local plate = entries("wing")[1]
check(plate and plate.data.right:find("^%d+ items?   ·   Levels? "), "a source's plate puts the count first", plate and plate.data.right)
wipe(ns.char.wishlist)
UI:Select(listRows()[1].entry)
local notes = {}
for _, e in ipairs(entries("note")) do notes[#notes + 1] = e.data.text end
check(#notes == 1 and not notes[1]:find("empty", 1, true) and UI.header.meta:GetText() == "Nothing on it yet",
	"an empty wishlist says so once", table.concat(notes, " / "))
ns.db.chars["Altpal-MockRealm"] = { class = "PALADIN", level = 60, wishlist = { [11726] = true }, owned = {} }
UI:BuildList()
local altName
for _, r in ipairs(listRows()) do if r.entry and r.entry.alt and r.entry.name == "Altpal" then altName = r.name:GetText() end end
check(altName == "|cfff48cbaAltpal|r", "an alt's name is in its class color", altName)
ns.db.chars["Altpal-MockRealm"] = nil
reset()

-- Professions: My class and Hide Classic go by what a recipe makes
SlashCmdList.FOREVERLOOT("professions")
check(UI.toggles.myClass:IsShown() and UI.toggles.hideClassic:IsShown(), "the loot filters are on the Professions tab")
local bs = ns.ProfessionByKey.BS
UI:Select(bs)
openAll()
local allBS = #entries("recipe")
MOCK.classFile = "MAGE"
UI.toggles.myClass:Click()
openAll()
local plateLeft, kept = 0, 0
for _, e in ipairs(entries("recipe")) do
	local it = e.data.recipe.item and ns.Items[e.data.recipe.item]
	if it and it[3]:match("^Plate ") then plateLeft = plateLeft + 1 end
	if not it or not K.SearchInfo(e.data.recipe.item).kind then kept = kept + 1 end
end
local hiddenNote = false
for _, e in ipairs(entries("note")) do if e.data.text:find("hidden by the My class / Hide Classic filters", 1, true) then hiddenNote = true end end
check(#entries("recipe") < allBS and plateLeft == 0 and kept > 0 and hiddenNote,
	"a mage's Blacksmithing hides the plate, keeps what isn't gear, and says how many it hid", #entries("recipe") .. " of " .. allBS)
local ench = ns.ProfessionByKey.ENCH
UI:Select(ench)
openAll()
local enchants, shownEnchants = 0, 0
for _, rec in ipairs(ench.recipes) do if not rec.item then enchants = enchants + 1 end end
for _, e in ipairs(entries("recipe")) do if not e.data.recipe.item then shownEnchants = shownEnchants + 1 end end
check(enchants > 50 and shownEnchants == enchants, "enchants always show", shownEnchants .. " of " .. enchants)
UI.searchBox:Type("plate")
local plateHits = 0
for _, g in ipairs(UI.searchGroups or {}) do
	for _, r in ipairs(g.rows) do
		local it = r.recipe.item and ns.Items[r.recipe.item]
		if it and it[3]:match("^Plate ") then plateHits = plateHits + 1 end
	end
end
check(plateHits == 0, "and searches follow it")
UI:ClearSearch()
UI.toggles.myClass:Click()
MOCK.classFile = "ROGUE"

-- Recipe rows: the skill small, silver outside your professions; no type that repeats the group;
-- nothing for an unknown source; the right text on the shared edge
UI:Select(ns.ProfessionByKey.ALCH)
openAll()
local row = painted("recipe")[1]
local silver = ns.COLORS.silver
check(row.skill:GetFontObject() == GameFontHighlightSmall and row.skill._textColor[1] == silver[1],
	"a profession you don't have: the skill number small and silver")
local potionsRow
for _, w in ipairs(painted("recipe")) do
	if w.entry.recipe.item and ns.Items[w.entry.recipe.item][3] == "Potion" then potionsRow = w end
end
check(potionsRow and potionsRow.type:GetText() == "", "no \"Potion\" under Potions")
local _, _, _, srcX = row.src:GetPoint(1)
check(srcX == (K.TEXT_RIGHT or -28), "the right text sits on the shared edge", srcX)
local unknown
for _, p in ipairs(ns.Professions) do
	for _, rec in ipairs(p.recipes) do if rec.src == "Unknown" and not unknown then unknown = { recipe = rec, prof = p } end end
end
if unknown then
	K.kinds.recipe.fill(row, unknown)
	check(row.src:GetText() == "", "an Unknown source prints nothing")
end
local lw = ns.ProfessionByKey.LW
UI:Select(lw)
openAll()
row = painted("recipe")[1]
check(row.skill:GetFontObject() == GameFontHighlightSmall and row.skill._textColor[1] ~= silver[1], "your own: skill-up colors")
check(row.type:GetText() ~= "", "gear groups keep the slot")
UI.searchBox:Type("copper bar")
check(entries("wing")[1] and entries("wing")[1].data.text ~= entries("wing")[1].data.text:upper(), "search plates aren't in capitals",
	entries("wing")[1] and entries("wing")[1].data.text)
UI:ClearSearch()

-- A recipe's tooltip says where each material comes from
local withBar
for _, rec in ipairs(ns.ProfessionByKey.BS.recipes) do
	for i = 1, #rec.mats, 2 do if ns.Items[rec.mats[i]] and ns.Items[rec.mats[i]][1] == "Copper Bar" and not withBar then withBar = rec end end
end
K.kinds.recipe.fill(row, { recipe = withBar, prof = ns.ProfessionByKey.BS })
row.entry = { recipe = withBar, prof = ns.ProfessionByKey.BS }
row:GetScript("OnEnter")(row)
check(MOCK.TooltipText():find("Copper Bar | made by Mining", 1, true), "Copper Bar: made by Mining", MOCK.TooltipText())
row:GetScript("OnLeave")(row)
local dropMat
for _, p in ipairs(ns.Professions) do
	for _, rec in ipairs(p.recipes) do
		for i = 1, #rec.mats, 2 do
			local src = ns.SourcesOf(rec.mats[i])
			if not dropMat and #src == 1 and src[1].kind == "boss" then dropMat = rec.mats[i] end
		end
	end
end
local s = dropMat and ns.SourcesOf(dropMat)[1]
check(dropMat and K.MaterialSource(dropMat) == s.boss.name .. ", " .. s.instance.name, "a dropped one: its boss and instance",
	dropMat and K.MaterialSource(dropMat))

for k, v in pairs(saved.filters) do ns.char.filters[k] = v end
MOCK.level, MOCK.classFile, MOCK.faction = saved.level, saved.class, saved.faction
wipe(UI.sections)
tab("instances"):Click()
end)()

---------------------------------------------------------------- 1.17.0: a page per wing
-- Scarlet Monastery, Dire Maul, Stratholme and Blackrock Spire are a page per wing on the Dungeons
-- tab; jumps land on the boss's wing, and inside one the window opens on the wing you're in
;(function()
wipeFilters()
wipe(UI.sections)
wipe(UI.backStack)
local level = MOCK.level
MOCK.level = 40
local OUTSIDE = { "Elwynn Forest", "none", 0, "", 0, 0, false, 0 }
local sm, strat, brs = ns.DungeonByKey.SM, ns.DungeonByKey.STRAT, ns.DungeonByKey.BRS
SlashCmdList.FOREVERLOOT("dungeons")
UI:ClearSearch()
UI.loot._h, UI.list._h = 422, 400
local function hover(w)
	w:GetScript("OnEnter")(w)
	local text = MOCK.TooltipText()
	w:GetScript("OnLeave")(w)
	return text
end

-- the list names each wing, and lists it by its own levels
local names, at = {}, {}
for i, lr in ipairs(listRows()) do
	names[#names + 1] = lr.name:GetText()
	at[lr.entry] = i
end
local joined = "|" .. table.concat(names, "|") .. "|"
check(joined:find("|Scarlet Monastery Graveyard|", 1, true) and joined:find("|Dire Maul North|", 1, true)
	and joined:find("|Stratholme Service Entrance|", 1, true) and joined:find("|Upper Blackrock Spire|", 1, true)
	and not joined:find("|Scarlet Monastery|", 1, true) and not joined:find("|Blackrock Spire|", 1, true),
	"the list has a row per wing, by the wing's name", joined)
check(at[sm.pages[1]] < at[sm.pages[2]] and at[sm.pages[3]] < at[sm.pages[4]] and at[brs.pages[1]] < at[brs.pages[2]],
	"wings are listed by their levels")

-- an item of Baron Rivendare's opens on Stratholme Service Entrance, his section open
local baron
for _, b in ipairs(strat.bosses) do if b.name == "Baron Rivendare" then baron = b end end
local baronItem
for _, id in ipairs(baron.loot) do
	if not baronItem and #ns.SourcesOf(id) == 1 and ns.Items[id] then baronItem = id end
end
UI:Select(sm.pages[1])
UI:Reveal(baronItem)
check(UI.current == strat.pages[2] and UI.sections["d:STRAT:b:Service Entrance:Baron Rivendare"],
	"an item of Baron Rivendare's opens on Stratholme Service Entrance, his section open", UI.current and UI.current.name)
UI:GoBack()
check(UI.current == sm.pages[1], "and Back returns to the Graveyard")

-- searching for it: one group, named for the wing, and its source names the wing
search(ns.Items[baronItem][1])
local mine
for _, g in ipairs(UI.searchGroups) do
	for _, r in ipairs(g.rows) do if r.itemID == baronItem then mine = { g = g, r = r } end end
end
check(mine and mine.g.entry == strat.pages[2] and mine.r.from:find("in Stratholme Service Entrance.", 1, true),
	"its search result is under Stratholme Service Entrance, and says so", mine and mine.r.from)
local header
for _, e in ipairs(entries("wing")) do if e.data.text == "Stratholme Service Entrance" then header = e end end
check(header and header.data.right:find("Levels", 1, true), "the result group is headed by the wing's name and levels")
local w
for _, x in ipairs(painted("item")) do if x.itemID == baronItem then w = x end end
check(w and hover(w):find("Stratholme Service Entrance", 1, true), "its tooltip names the wing it drops in")
UI:ClearSearch()

-- what drops in any wing is one group of the dungeon's own, under the dungeon's name
local trash
for _, b in ipairs(sm.bosses) do if b.trash then trash = b end end
local trashItem
for _, id in ipairs(trash.loot) do
	if not trashItem and #ns.SourcesOf(id) == 1 and ns.Items[id] then trashItem = id end
end
search(ns.Items[trashItem][1])
local trashGroup
for _, g in ipairs(UI.searchGroups) do
	for _, r in ipairs(g.rows) do if r.itemID == trashItem then trashGroup = g end end
end
check(trashGroup and trashGroup.entry == sm, "Scarlet Monastery's trash is found once, in the dungeon's own group")
UI:ClearSearch()

-- the dungeon opens on the wing you last had open
UI:Select(sm.pages[2])
UI:Select(ns.DungeonByKey.RFC)
UI:OpenInstance(sm)
check(UI.current == sm.pages[2], "Scarlet Monastery opens on the wing you last had open (the Library)", UI.current.name)
-- a quest there (from For You, say) too, its quest open
local smQuest
for _, q in ipairs(sm.quests or {}) do
	if not smQuest and q.id and ns.QuestOpenToMe(q) and ns.QuestStatus(q.id, q) ~= "other" then smQuest = q end
end
UI:SetMode("home")
UI:OpenQuest(sm, smQuest.id)
check(UI:Part() == "dungeons" and UI.current == sm.pages[2] and not UI:IsCollapsed("q:SM:" .. smQuest.id),
	"a quest there opens on the wing you last had open, the quest open", UI.current.name)
UI:GoBack()
check(UI.mode == "home", "and Back returns")
wipe(UI.backStack)

-- inside, the window opens on the wing of the boss you last targeted or moused over
UI:Hide()
MOCK.instance, UI.lastAutoDungeon = { "Scarlet Monastery", "party", 1, "", 5, 0, false, 189 }, nil
MOCK.Fire("PLAYER_ENTERING_WORLD")
MOCK.units.mouseover = { guid = "Creature-0-1-2-3-3975-00004A1B2C", name = "Herod", level = 40 }
MOCK.Fire("UPDATE_MOUSEOVER_UNIT")
MOCK.units.mouseover = nil
UI:Show()
check(UI.current == sm.pages[3], "in Scarlet Monastery, having moused over Herod, it opens on the Armory", UI.current.name)
-- targeting a boss of another wing opens its wing, at that boss
UI:Hide()
UI.lastAutoDungeon = nil
MOCK.units.target = { guid = "Creature-0-1-2-3-3977-00004A1B2C", name = "High Inquisitor Whitemane", level = 42 }
UI:Show()
check(UI.current == sm.pages[4] and not UI:IsCollapsed("d:SM:b:Cathedral:High Inquisitor Whitemane"),
	"with Whitemane targeted, it opens on the Cathedral, her section open", UI.current.name)
MOCK.units.target = nil
UI:Hide()
-- a new visit forgets the wing
MOCK.Fire("PLAYER_ENTERING_WORLD")
check(ns.WingHere(sm) == nil, "a loading screen forgets which wing you were in")
MOCK.instance = OUTSIDE
MOCK.Fire("PLAYER_ENTERING_WORLD")

MOCK.level = level
wipe(UI.sections)
wipe(UI.backStack)
tab("instances"):Click()
end)()

---------------------------------------------------------------- globals
local allowed = { ForeverLootDB = true, ForeverLootCharDB = true, SLASH_FOREVERLOOT1 = true, SLASH_FOREVERLOOT2 = true }
local leaks = {}
for k in pairs(_G) do
	if not before[k] and not allowed[k] and not tostring(k):match("^ForeverLoot") then leaks[#leaks + 1] = tostring(k) end
end
check(#leaks == 0, "no stray globals", table.concat(leaks, ", "))

print(("\n%d passed, %d failed"):format(passed, failed))
return failed
