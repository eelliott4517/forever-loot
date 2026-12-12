local ADDON, ns = ...
local UI, K = ns.UI, ns.UIKit
local C = ns.COLORS
if not (UI and K) then return end

-- The Wishlist tab: the gear this character wants, grouped by where to get it, with a
-- chat alert when any of it drops or comes up for a roll. Items go on the list with a
-- right-click on the Dungeons, Raids, Sets and Professions tabs (Core.lua keeps the list).

local ITEM_H, RECIPE_H = K.ITEM_H, K.RECIPE_H
local NOTE_H, SECTION_GAP = K.NOTE_H, K.SECTION_GAP
local Count = K.Count

-- The list's first row, and the group for wanted items no dungeon or recipe lists
local EVERYTHING = { name = "Everything" }
local ELSEWHERE = { name = "No known source", key = "elsewhere" }

local function BossSource(d, boss)
	local where = ns.WingName(d, boss.wing) or (d.name .. (boss.wing and (" (" .. boss.wing .. ")") or ""))
	if boss.trash then return "Trash mobs", "Drops from trash in " .. where .. "." end
	if boss.unconfirmed then return "Boss unconfirmed", "Found in " .. where .. "." end
	return boss.name, "Drops from " .. boss.name .. " in " .. where .. "."
end

-- Every wanted item, grouped by where to get it: dungeons in level order, then raids,
-- then the professions that make it, then the PvP vendors, then anything none of them lists. An item that drops and can be
-- made shows up in both. `filter` is a search, or nil for the whole list.
local function Gather(filter)
	local wanted = ns.Wishlist.Items()
	local terms = filter and K.ParseQuery(filter.text)
	local function Keep(itemID)
		return not filter or K.Matches(K.SearchInfo(itemID), terms, filter, " wanted wishlist ")
	end
	local groups, total, placed = {}, 0, {}
	local function Group(entry, rows)
		if #rows > 0 then
			groups[#groups + 1] = { entry = entry, rows = rows }
			total = total + #rows
		end
	end

	local instances = K.SortedDungeons()
	for _, r in ipairs(K.SortedRaids()) do instances[#instances + 1] = r end
	for _, d in ipairs(instances) do
		local rows, here, rowOf = {}, {}, {}
		for _, boss in ipairs(d.bosses) do
			for _, itemID in ipairs(boss.loot) do
				if wanted[itemID] and here[itemID] then
					-- Another boss here drops it too: one row, "Lucifron +1", both in its tooltip
					local row = rowOf[itemID]
					if row then
						local _, from = BossSource(d, boss)
						row.others = (row.others or 0) + 1
						row.source = row.first .. " +" .. row.others
						row.from = row.from .. " " .. from
					end
				elseif wanted[itemID] then
					placed[itemID], here[itemID] = true, true
					if Keep(itemID) then
						local source, from = BossSource(d, boss)
						local row = { itemID = itemID, source = source, first = source, from = from,
							pct = boss.pct and boss.pct[itemID], hint = boss.hints and boss.hints[itemID],
							owned = ns.Wishlist.IsOwned(itemID) }
						rows[#rows + 1] = row
						rowOf[itemID] = row
					end
				end
			end
		end
		-- Quest rewards, for quests your faction can take
		for _, q in ipairs(d.quests or {}) do
			for _, list in ipairs(ns.QuestOpenToMe(q) and { q.choices or {}, q.rewards or {} } or {}) do
				for _, itemID in ipairs(list) do
					if wanted[itemID] and not here[itemID] then
						placed[itemID], here[itemID] = true, true
						if Keep(itemID) then
							rows[#rows + 1] = { itemID = itemID, source = "Quest reward",
								from = "Reward from the quest " .. q.name .. " in " .. d.name .. ".",
								owned = ns.Wishlist.IsOwned(itemID) }
						end
					end
				end
			end
		end
		-- Drops you recorded yourself that the bundled tables don't list
		for _, bucket in pairs(ns.db.learned[d.key] or {}) do
			for itemID, count in pairs(bucket.items) do
				if wanted[itemID] and not here[itemID] then
					placed[itemID], here[itemID] = true, true
					if Keep(itemID) then
						rows[#rows + 1] = { itemID = itemID, source = bucket.name, learnedCount = count,
							from = "You looted it from " .. (bucket.name or "a boss") .. " in " .. d.name .. ".",
							owned = ns.Wishlist.IsOwned(itemID) }
					end
				end
			end
		end
		Group(d, rows)
	end

	for _, p in ipairs(ns.Professions or {}) do
		local rows, mine = {}, K.MySkill and K.MySkill(p)
		for _, rec in ipairs(p.recipes) do
			if rec.item and wanted[rec.item] then
				placed[rec.item] = true
				if Keep(rec.item) then
					rows[#rows + 1] = { recipe = rec, prof = p, mine = mine, owned = ns.Wishlist.IsOwned(rec.item) }
				end
			end
		end
		Group(p, rows)
	end

	-- PvP vendors, as the Gear tab lists them: your side's
	for _, e in ipairs(ns.PvP or {}) do
		local rows, here = {}, {}
		for _, sec in ipairs(e.sections) do
			if ns.PvPForMe(sec) then
				for _, itemID in ipairs(sec.items) do
					if wanted[itemID] and not here[itemID] then
						placed[itemID], here[itemID] = true, true
						if Keep(itemID) then
							local source, from = ns.PvPDescribe({ entry = e, section = sec }, itemID)
							rows[#rows + 1] = { itemID = itemID, source = source, from = from, owned = ns.Wishlist.IsOwned(itemID) }
						end
					end
				end
			end
		end
		Group(e, rows)
	end

	local rest = {}
	for itemID in pairs(wanted) do
		if not placed[itemID] and Keep(itemID) then
			rest[#rest + 1] = { itemID = itemID, owned = ns.Wishlist.IsOwned(itemID) }
		end
	end
	table.sort(rest, function(a, b) return (ns.ItemDisplay(a.itemID)) < (ns.ItemDisplay(b.itemID)) end)
	Group(ELSEWHERE, rest)
	return groups, total
end

-- The Everything page's groups: each slot in character-sheet order, then the rest
local SLOT_GROUPS = {
	{ "head", "Head" }, { "neck", "Neck" }, { "shoulder", "Shoulder" }, { "back", "Back" }, { "chest", "Chest" },
	{ "wrist", "Wrist" }, { "hands", "Hands" }, { "waist", "Waist" }, { "legs", "Legs" }, { "feet", "Feet" },
	{ "finger", "Finger" }, { "trinket", "Trinket" }, { "mainhand", "Main Hand" }, { "offhand", "Off Hand" },
	{ "ranged", "Ranged" }, { "other", "Other" },
}
local SLOT_GROUP_OF = { onehand = "mainhand", twohand = "mainhand", shield = "offhand", relic = "ranged" }
for _, g in ipairs(SLOT_GROUPS) do SLOT_GROUP_OF[g[1]] = SLOT_GROUP_OF[g[1]] or g[1] end

local function SlotGroupOf(itemID)
	local slot = K.SearchInfo(itemID).slot
	local entry = ns.Items[itemID]
	-- an off-hand-only weapon goes with shields and held items
	if slot == "onehand" and entry and (entry[3] or ""):sub(1, 9) == "Off Hand " then return "offhand" end
	return SLOT_GROUP_OF[slot] or "other"
end

-- Every wanted item once, grouped by slot, each row with its first source on the right (a
-- crafted one says which profession makes it)
local function BySlot()
	local rows, seen = {}, {}
	for _, g in ipairs((Gather())) do
		for _, row in ipairs(g.rows) do
			local itemID = row.itemID or (row.recipe and row.recipe.item)
			if itemID and not seen[itemID] then
				seen[itemID] = true
				if row.recipe then
					row = { itemID = itemID, source = row.prof.name, from = "Made with " .. row.prof.name .. ".", owned = row.owned }
				end
				local key = SlotGroupOf(itemID)
				rows[key] = rows[key] or {}
				table.insert(rows[key], row)
			end
		end
	end
	local groups = {}
	for _, g in ipairs(SLOT_GROUPS) do
		if rows[g[1]] then groups[#groups + 1] = { key = g[1], name = g[2], rows = rows[g[1]] } end
	end
	return groups
end

-- One collapsible section per source, open until the player closes it: its count first,
-- then its levels
local function AddGroup(ui, g)
	local e = g.entry
	if ui.contentY > 0 then ui:AddGap(SECTION_GAP) end
	local right = Count(#g.rows, "item")
	if e.minLevel then right = right .. "   ·   " .. K.LevelText(e) end
	local kind = (e.minLevel and "d:") or (e.recipes and "p:") or (e.sections and "v:") or ""
	local id = (ui:IsSearching() and "s:w:" or "w:") .. kind .. e.key
	if ui:AddSection(id, e.name, right) then return end
	for _, row in ipairs(g.rows) do
		if row.recipe then
			ui:AddEntry("recipe", RECIPE_H, row)
		else
			ui:AddEntry("item", ITEM_H, row)
		end
	end
end

----------------------------------------------------------------------
-- The tab
----------------------------------------------------------------------
local Wishlist = {
	key = "wishlist",
	tab = "Wishlist",
	icon = "Interface\\Icons\\INV_Misc_Note_01",
	listStyle = "art",
	allLabel = "Everything",
	unit = "item",
	groupUnit = "source",
	searchHint = "Search your wishlist",
	searchAbout = "The search looks at the names, slots, types and stats of what's on your wishlist.",
	noMatch = {
		"Nothing on your wishlist matches that.",
		"Clear the search to see the whole list.",
	},
}

-- Counts for the list's right column, worked out with its entries
local counts = {}

-- Your alts' wishlists, one entry each under your own (kept, so the open one stays open)
local altEntries = {}
local function AltEntry(alt)
	local e = altEntries[alt.key]
	if not e then
		e = { key = "alt:" .. alt.key }
		altEntries[alt.key] = e
	end
	e.name, e.alt = alt.name, alt
	return e
end

function Wishlist.Entries()
	local groups = Gather()
	wipe(counts)
	counts[EVERYTHING] = ns.Wishlist.Count()
	local list = { EVERYTHING }
	for _, g in ipairs(groups) do
		list[#list + 1] = g.entry
		counts[g.entry] = #g.rows
	end
	for _, alt in ipairs(ns.Wishlist.Alts()) do
		local e = AltEntry(alt)
		list[#list + 1] = e
		local n = 0
		for _ in pairs(alt.wishlist) do n = n + 1 end
		counts[e] = n
	end
	return list
end

-- Where an alt's item comes from, for its row: a boss first, then trash, a quest or a craft
local function SourceOf(itemID)
	local best
	for _, s in ipairs(ns.SourcesOf(itemID)) do
		if s.kind == "boss" then return BossSource(s.instance, s.boss) end
		best = best or s
	end
	if not best then return nil, nil end
	if best.kind == "quest" then
		return "Quest reward", "Reward from the quest " .. best.quest.name .. " in " .. best.instance.name .. "."
	elseif best.kind == "pvp" then
		return ns.PvPDescribe(best, itemID)
	elseif best.kind == "craft" then
		return best.profession.name, "Made with " .. best.profession.name .. "."
	end
	return BossSource(best.instance, best.boss)
end

local function ClassText(alt)
	local class = alt.class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[alt.class]
		or (alt.class and (alt.class:sub(1, 1) .. alt.class:sub(2):lower())) or nil
	if alt.level and class then return "Level " .. alt.level .. " " .. class end
	return class or ""
end

local function RenderAlt(ui, e)
	local alt = e.alt
	local rows = {}
	for itemID in pairs(alt.wishlist) do
		local source, from = SourceOf(itemID)
		if alt.owned[itemID] then from = (from and (from .. " ") or "") .. alt.name .. " has it." end
		rows[#rows + 1] = { itemID = itemID, source = source or (alt.owned[itemID] and "Has it") or "", from = from }
	end
	table.sort(rows, function(a, b) return (ns.ItemDisplay(a.itemID)) < (ns.ItemDisplay(b.itemID)) end)
	if ui:AddSection("w:" .. e.key, alt.name .. "'s wishlist", Count(#rows, "item")) then return end
	for _, row in ipairs(rows) do ui:AddEntry("item", ITEM_H, row) end
end

-- The red bar marks dungeons for your level and professions you know, like the other tabs
function Wishlist.RowInfo(entry)
	if entry.alt then return ns.ClassName(entry.name, entry.alt.class), counts[entry] or 0, "", false end
	local marker = false
	if entry.minLevel then
		local level = UnitLevel("player") or 0
		marker = level >= entry.minLevel and level <= entry.maxLevel
	elseif entry.recipes then
		marker = K.MySkill ~= nil and K.MySkill(entry) ~= nil
	end
	return entry.name, counts[entry] or 0, "", marker
end

-- Under its name: how many wanted items come from there
function Wishlist.RowSub(entry)
	if entry.alt then return "Alt   ·   " .. Count(counts[entry] or 0, "item") end
	return Count(counts[entry] or 0, "item")
end

-- A dungeon's or raid's picture; the general one for the rest
function Wishlist.ListArt(entry)
	return entry and entry.minLevel and K.InstanceArt(entry) or ns.OtherArt
end

function Wishlist.Default()
	return EVERYTHING
end

function Wishlist.Remember()
end

function Wishlist.ShowHeader(ui, h, entry)
	if entry.alt then
		local alt, have, total = entry.alt, 0, 0
		for itemID in pairs(alt.wishlist) do
			total = total + 1
			if alt.owned[itemID] then have = have + 1 end
		end
		h.name:SetText(alt.name .. "'s wishlist")
		local parts = { Count(total, "item"), have .. " owned" }
		local class = ClassText(alt)
		if class ~= "" then table.insert(parts, 1, class) end
		h.meta:SetText(table.concat(parts, "   ·   "))
		h.about = "Your alt's wishlist, as it was when you last played " .. alt.name .. ". Right-click an item to " ..
			"put it on this character's wishlist too. Owned: in " .. alt.name .. "'s bags, bank or worn."
		return
	end
	local groups = Gather()
	if entry == EVERYTHING then
		h.name:SetText("Wishlist")
		local total, have = ns.Wishlist.Count(), 0
		for itemID in pairs(ns.Wishlist.Items()) do
			if ns.Wishlist.IsOwned(itemID) then have = have + 1 end
		end
		h.meta:SetText(total == 0 and "Nothing on it yet" or
			(Count(total, "item") .. "   ·   " .. have .. " owned   ·   from " .. Count(#groups, "source")))
	else
		h.name:SetText(entry.name)
		local rows = 0
		for _, g in ipairs(groups) do
			if g.entry == entry then rows = #g.rows end
		end
		local parts = { Count(rows, "wanted item") }
		if entry.minLevel then table.insert(parts, 1, K.LevelText(entry)) end
		h.meta:SetText(table.concat(parts, "   ·   "))
	end
	h.about = "Right-click an item on the For You, Instances or Gear tab, or a recipe on the Professions tab, to add it; " ..
		"right-click it here to take it off. You get a chat alert when one drops or comes up for a roll. " ..
		"Owned: in your bags, bank or worn."
end

function Wishlist.Render(ui, entry)
	if entry.alt then return RenderAlt(ui, entry) end
	local shown = 0
	if entry == EVERYTHING then
		for _, g in ipairs(BySlot()) do
			if ui.contentY > 0 then ui:AddGap(SECTION_GAP) end
			if not ui:AddSection("w:slot:" .. g.key, g.name, Count(#g.rows, "item")) then
				for _, row in ipairs(g.rows) do ui:AddEntry("item", ITEM_H, row) end
			end
			shown = shown + 1
		end
	else
		for _, g in ipairs(Gather()) do
			if g.entry == entry then
				AddGroup(ui, g)
				shown = shown + 1
			end
		end
	end
	if shown > 0 then return end
	if ns.Wishlist.Count() == 0 then
		-- the header already says it's empty
		ui:AddEntry("note", NOTE_H, { text = "Right-click any item on the For You, Instances or Gear tab, or any recipe on the Professions tab, to add it." })
	else
		ui:AddEntry("note", NOTE_H, { text = "Nothing from here is on your wishlist anymore." })
	end
end

function Wishlist.Find(filter)
	return Gather(filter)
end

Wishlist.AddResults = AddGroup

UI:RegisterMode(Wishlist)

----------------------------------------------------------------------
-- Alerts, and keeping Owned up to date
----------------------------------------------------------------------
local alerted = {}

-- A chat line and a sound when something on the wishlist shows up
local function Alert(link, what)
	if not link or (issecretvalue and issecretvalue(link)) then return end
	local itemID = tonumber(link:match("item:(%d+)"))
	if not (itemID and ns.Wishlist.IsWanted(itemID)) then return end
	-- Opening the same corpse again shouldn't repeat it
	local now = GetTime()
	if alerted[link] and now - alerted[link] < 60 then return end
	alerted[link] = now
	ns:Print(link .. " from your wishlist " .. what .. "!")
	if SOUNDKIT and SOUNDKIT.RAID_WARNING then PlaySound(SOUNDKIT.RAID_WARNING) end
end

local pending = false
local events = CreateFrame("Frame")
events:RegisterEvent("LOOT_OPENED")
for _, event in ipairs({ "START_LOOT_ROLL", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED" }) do
	pcall(events.RegisterEvent, events, event)
end
local mirrorPending = false
events:SetScript("OnEvent", function(_, event, arg1)
	if event == "LOOT_OPENED" then
		for slot = 1, GetNumLootItems() do Alert(GetLootSlotLink(slot), "is in the loot") end
		return
	elseif event == "START_LOOT_ROLL" then
		Alert(GetLootRollItemLink and GetLootRollItemLink(arg1), "is up for a roll")
		return
	end
	-- Bags or gear changed: what this character owns, for its alts to see
	if not mirrorPending then
		mirrorPending = true
		C_Timer.After(1, function()
			mirrorPending = false
			ns.Wishlist.Mirror()
		end)
	end
	if UI.mode == "wishlist" and UI.frame and UI.frame:IsShown() and not pending then
		-- Bags or gear changed: repaint Owned once things settle
		pending = true
		C_Timer.After(0.5, function()
			pending = false
			if UI.mode == "wishlist" and UI.frame:IsShown() then
				UI:Refresh()
				if not UI:IsSearching() and UI.current then Wishlist.ShowHeader(UI, UI.header, UI.current) end
			end
		end)
	end
end)
