local ADDON, ns = ...
local UI, K = ns.UI, ns.UIKit
local C = ns.COLORS
if not (UI and K and ns.Sets) then return end

-- Item sets, on the Gear tab: every item set with a piece in the dungeon or raid loot or the quest
-- rewards, with its set bonuses and where each piece comes from. An instance's page lists the sets
-- with pieces there too.

local ITEM_H, NOTE_H, SECTION_GAP = K.ITEM_H, K.NOTE_H, K.SECTION_GAP
local Count = K.Count
-- A set bonus starts where the pieces' icons do, and its row is as tall as its text plus this
local TEXT_X, TEXT_PAD = 24, 8

-- A wrapped line of text; the renderer sizes it by its measured height
local function CreateTextRow(parent, width)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, NOTE_H)
	f.text = K.Text(f, "GameFontHighlightSmall")
	f.text:SetPoint("TOPLEFT", TEXT_X, -3)
	f.text:SetPoint("RIGHT", -10, 0)
	f.text:SetWordWrap(true)
	return f
end

K.RegisterKind("text", CreateTextRow, function(f, d)
	f:SetHeight(d.height)
	f.text:SetText(d.text)
	K.SetTextColor(f.text, d.color or C.white)
end)

-- How tall a text row's text is, wrapped as its row wraps it: measured on a hidden line of the same
-- font and width
local measure
local function TextHeight(ui, text)
	if not measure then
		measure = K.Text(ui.loot.content, "GameFontHighlightSmall")
		measure:SetPoint("TOPLEFT", TEXT_X, 0)
		measure:SetWordWrap(true)
		measure:Hide()
	end
	measure:SetWidth(ui.contentWidth - TEXT_X - 10)
	measure:SetText(text)
	local h = measure:GetStringHeight()
	return (type(h) == "number" and h > 0) and math.ceil(h) or 12
end

local function AddText(ui, text, color)
	local height = TextHeight(ui, text) + TEXT_PAD
	ui:AddEntry("text", height, { text = text, color = color, height = height })
end

----------------------------------------------------------------------
-- Set facts
----------------------------------------------------------------------
-- Whether Forever's data has none of the set's pieces
local function AllClassic(st)
	for _, id in ipairs(st.pieces) do
		local e = ns.Items[id]
		if not (e and e[4] == 2) then return false end
	end
	return true
end

local function ForClass(st, class)
	for _, id in ipairs(st.pieces) do
		if not K.UsableBy(id, class) then return false end
	end
	return true
end

local function ForMe(st)
	local class = K.PlayerClass()
	return class ~= nil and ForClass(st, class)
end

-- The classes its pieces are made for, from their "Classes:" line
local CLASS_NAMES = { [1] = "Warrior", [2] = "Paladin", [3] = "Hunter", [4] = "Rogue", [5] = "Priest",
	[7] = "Shaman", [8] = "Mage", [9] = "Warlock", [11] = "Druid" }
local function ClassText(st)
	local e = ns.Items[st.pieces[1]]
	local ids = e and e[8]
	if not ids then return nil end
	local names = {}
	for _, id in ipairs(ids) do names[#names + 1] = CLASS_NAMES[id] or ("class " .. id) end
	return table.concat(names, ", ")
end

-- "Plate" when the pieces share an armor type
local function ArmorText(st)
	local kind
	for _, id in ipairs(st.pieces) do
		local k = K.SearchInfo(id).kind
		if k == "cloth" or k == "leather" or k == "mail" or k == "plate" then
			if kind and kind ~= k then return nil end
			kind = k
		end
	end
	return kind and (kind:sub(1, 1):upper() .. kind:sub(2))
end

local function Pct(p)
	return (("%.1f"):format(p):gsub("%.0$", "")) .. "%"
end

-- One source as a sentence, and as a short name for the row
local function Describe(s, itemID)
	if s.kind == "pvp" then
		local short, sentence = ns.PvPDescribe(s, itemID)
		return short, sentence
	end
	local d = s.instance
	local wing = s.boss and s.boss.wing
	local where = d and (ns.WingName(d, wing) or (d.name .. (wing and (" (" .. wing .. ")") or ""))) or ""
	if s.kind == "boss" then
		return s.boss.name, "Drops from " .. s.boss.name .. " in " .. where .. (s.pct and (", " .. Pct(s.pct)) or "") .. "."
	elseif s.kind == "trash" then
		return "Trash mobs", "Drops from trash in " .. where .. "."
	elseif s.kind == "unconfirmed" then
		return "Boss unconfirmed", "Found in " .. where .. "; no site has confirmed the boss yet."
	elseif s.kind == "quest" then
		return "Quest reward", "Reward from the quest " .. s.quest.name .. " (" .. where .. ")."
	end
	local skill = s.recipe.skill and (" (" .. s.recipe.skill .. ")") or ""
	return s.profession.name, "Made by " .. s.profession.name .. skill .. "."
end

local KIND_ORDER = { boss = 1, quest = 2, trash = 3, unconfirmed = 4, craft = 5, pvp = 6 }

-- Where a piece comes from: the best source's short name, and every source for its tooltip
local function PieceSource(itemID)
	local sources = {}
	for _, s in ipairs(ns.SourcesOf(itemID)) do
		if not (s.kind == "quest" and not ns.QuestOpenToMe(s.quest)) and not (s.kind == "pvp" and not ns.PvPForMe(s.section)) then
			sources[#sources + 1] = s
		end
	end
	if #sources == 0 then return "No known source", "No dungeon, raid, quest, recipe or vendor here lists this piece." end
	table.sort(sources, function(a, b)
		if a.kind ~= b.kind then return KIND_ORDER[a.kind] < KIND_ORDER[b.kind] end
		return (a.pct or 0) > (b.pct or 0)
	end)
	local first, sentences, seen = nil, {}, {}
	for _, s in ipairs(sources) do
		local short, sentence = Describe(s, itemID)
		first = first or short
		if not seen[sentence] then
			seen[sentence] = true
			sentences[#sentences + 1] = sentence
		end
	end
	if #sentences > 1 then first = first .. " +" .. (#sentences - 1) end
	return first, table.concat(sentences, " ")
end

local function Visible(st)
	local f = K.Filters()
	if f.myClass and not ForMe(st) then return false end
	if f.hideClassic and AllClassic(st) then return false end
	return true
end

----------------------------------------------------------------------
-- The sets' part of the Gear tab (PvP.lua makes the tab)
----------------------------------------------------------------------
local Sets = {
	key = "sets",
	tab = "Sets",
	heading = "Item sets",
	icon = "Interface\\Icons\\INV_Chest_Plate03",
	allLabel = "All sets",
	unit = "piece",
	groupUnit = "set",
	searchHint = "Search sets, e.g. valor",
	searchAbout = "The search looks at set names and each piece's name, slot, type and stats.",
	noMatch = {
		"No set piece matches that.",
		"Try a set name like valor, a slot like gloves, or a stat like agility.",
	},
	filters = true,
}

function Sets.Entries()
	local list = {}
	for _, st in ipairs(ns.Sets) do
		if Visible(st) then list[#list + 1] = st end
	end
	return list
end

-- Its chest piece's icon, else its first piece's
function Sets.ListIcon(st)
	local first
	for _, id in ipairs(st.pieces) do
		local e = ns.Items[id]
		if e and e[6] then
			first = first or e[6]
			if (e[3] or ""):find("Chest$") or (e[3] or ""):find("Robe$") then return e[6] end
		end
	end
	return first or Sets.icon
end

-- Classic when Forever's data has none of its pieces
function Sets.RowInfo(st)
	local tag, color = "", nil
	if AllClassic(st) then
		tag, color = "Classic", C.grey
	end
	return st.name, st.level and tostring(st.level) or "", tag, ForMe(st), color
end

function Sets.Default()
	local byID = {}
	for _, st in ipairs(ns.Sets) do byID[st.id] = st end
	-- The set you looked at last, unless the filters now hide it
	local last = ns.db.lastSet and byID[ns.db.lastSet]
	if last and Visible(last) then return last end
	local entries = Sets.Entries()
	for _, st in ipairs(entries) do
		if ForMe(st) then return st end
	end
	return entries[1] or ns.Sets[1]
end

function Sets.Remember(st)
	ns.db.lastSet = st.id
end

function Sets.ShowHeader(ui, h, st)
	h.name:SetText(st.name)
	local parts = { Count(#st.pieces, "piece") }
	if st.level then parts[#parts + 1] = "Level " .. st.level end
	parts[#parts + 1] = ArmorText(st)
	local classes = ClassText(st)
	if classes then parts[#parts + 1] = classes end
	h.meta:SetText(table.concat(parts, "   ·   "))
	if AllClassic(st) then h.note:SetText("Classic set: Forever may have replaced it.") end
	h.about = "Where each piece comes from, from the dungeon, raid and quest tables. Set bonuses are " ..
		"Forever's where Wowhead's Forever database has the set (" .. (ns.DATA_DATE or "") .. "). Gold set names: your class can wear it."
end

-- Two sections, open until the player closes them: the set bonuses, then the pieces with where each comes from
function Sets.Render(ui, st)
	local bonuses = #st.bonuses == 1 and "1 bonus" or (#st.bonuses .. " bonuses")
	if not ui:AddSection("set:" .. st.id .. ":bonuses", "Set bonuses", bonuses) then
		ui:AddGap(4)
		for _, b in ipairs(st.bonuses) do
			AddText(ui, "(" .. b[1] .. ") " .. b[2], C.white)
		end
		if #st.bonuses == 0 then ui:AddEntry("note", NOTE_H, { text = "Wowhead lists no bonuses for this set." }) end
	end
	ui:AddGap(SECTION_GAP)
	if not ui:AddSection("set:" .. st.id .. ":pieces", "Pieces", Count(#st.pieces, "piece")) then
		ui:AddGap(4)
		-- a Classic set says so in the list and the header, not on every piece
		local classic = AllClassic(st)
		for _, id in ipairs(st.pieces) do
			local source, from = PieceSource(id)
			ui:AddEntry("item", ITEM_H, { itemID = id, source = source, from = from, classicPage = classic })
		end
	end
end

function Sets.Find(filter)
	local terms = K.ParseQuery(filter.text)
	local groups, total = {}, 0
	for _, st in ipairs(Sets.Entries()) do
		local extra = K.Simplify(st.name)
		local rows = {}
		for _, id in ipairs(st.pieces) do
			if K.Matches(K.SearchInfo(id), terms, filter, extra) then
				local source, from = PieceSource(id)
				rows[#rows + 1] = { itemID = id, source = source, from = from }
			end
		end
		if #rows > 0 then
			groups[#groups + 1] = { entry = st, rows = rows }
			total = total + #rows
		end
	end
	return groups, total
end

function Sets.AddResults(ui, g)
	if ui.contentY > 0 then ui:AddGap(SECTION_GAP) end
	local st = g.entry
	if ui:AddSection("s:set:" .. st.id, st.name, Count(#g.rows, "piece") .. (st.level and ("   ·   Level " .. st.level) or "")) then
		return
	end
	for _, r in ipairs(g.rows) do ui:AddEntry("item", ITEM_H, r) end
end

K.SetsMode = Sets

----------------------------------------------------------------------
-- An instance's page: the item sets with pieces there
----------------------------------------------------------------------
-- Under its bosses and quests: each set with a piece dropping on the page (or a quest reward
-- there), as a line that opens the whole set on the Gear tab, with those pieces under it and who
-- drops each. The filters apply as on the Gear tab.
function K.AddInstanceSets(ui, d)
	local here, order = {}, {}
	local function Note(itemID, from)
		if not here[itemID] then
			here[itemID] = from
			order[#order + 1] = itemID
		end
	end
	for _, b in ipairs(d.bosses or {}) do
		local from = b.trash and "Trash mobs" or (b.unconfirmed and "Boss unconfirmed") or b.name
		for _, itemID in ipairs(b.loot) do Note(itemID, from) end
	end
	for _, q in ipairs(d.quests or {}) do
		if ns.QuestOpenToMe(q) then
			for _, list in ipairs({ q.choices or {}, q.rewards or {} }) do
				for _, itemID in ipairs(list) do Note(itemID, q.name) end
			end
		end
	end
	local sets = {}
	for _, st in ipairs(ns.Sets) do
		if Visible(st) then
			local pieces = {}
			for _, id in ipairs(st.pieces) do
				if here[id] and K.Visible(id) then pieces[#pieces + 1] = id end
			end
			if #pieces > 0 then sets[#sets + 1] = { st = st, pieces = pieces } end
		end
	end
	if #sets == 0 then return end
	if ui.contentY > 0 then ui:AddGap(SECTION_GAP) end
	if ui:AddSection("d:" .. (d.id or d.key) .. ":sets", "Item sets", Count(#sets, "set")) then return end
	ui:AddGap(4)
	for _, x in ipairs(sets) do
		local st = x.st
		ui:AddEntry("qline", K.QLINE_H, { text = st.name, color = ForMe(st) and C.gold or C.white, indent = K.QUEST_DETAIL_X - 14,
			right = #x.pieces .. " of " .. Count(#st.pieces, "piece") .. " here", tipTitle = st.name,
			click = function() UI:Jump({ mode = "sets", entry = st }) end,
			hint = "Click for the whole set, its bonuses and where every piece comes from, on the Gear tab." })
		for _, id in ipairs(x.pieces) do
			ui:AddEntry("item", ITEM_H, { itemID = id, source = here[id], indent = K.QUEST_DETAIL_X,
				place = { instance = d.parent or d, boss = here[id] } })
		end
		ui:AddGap(SECTION_GAP)
	end
end
