local ADDON, ns = ...
local UI, K = ns.UI, ns.UIKit
local C = ns.COLORS
if not (UI and K and ns.PvP) then return end

-- PvP gear, on the Gear tab: Forever's Premier PvP sets (Honor and Marks of Honor), the epic pieces the rank
-- Seals turn them into, what each honor rank lets you buy, and what each battleground's
-- quartermaster sells once you're Friendly or better with its faction. Your side's only, when the
-- game says which. Data.lua's ns.PvP, from Wowhead's Forever vendor lists (tools/pvp.py).

local ITEM_H, NOTE_H, QLINE_H, SECTION_GAP = K.ITEM_H, K.NOTE_H, K.QLINE_H, K.SECTION_GAP
local Count = K.Count

-- ns.PvP's class masks: ItemSparse's class bits
local CLASS_BITS = { [1] = "WARRIOR", [2] = "PALADIN", [4] = "HUNTER", [8] = "ROGUE", [16] = "PRIEST",
	[64] = "SHAMAN", [128] = "MAGE", [256] = "WARLOCK", [1024] = "DRUID" }

-- A set's class, in its class color
local function ClassText(mask)
	local file = CLASS_BITS[mask]
	if not file then return nil end
	local name = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[file]) or (file:sub(1, 1) .. file:sub(2):lower())
	local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[file]
	return c and c.colorStr and ("|c" .. c.colorStr .. name .. "|r") or name
end

-- The sections your side buys from
local function MySections(e)
	local list = {}
	for _, s in ipairs(e.sections) do
		if ns.PvPForMe(s) then list[#list + 1] = s end
	end
	return list
end

-- The right column of an item row: what it costs, or for an upgrade what its Seal costs. A
-- quartermaster sells a copy of some rewards for each level bracket, so theirs say the level too.
local function RowSource(e, itemID)
	if e.kind == "rep" then
		local level = ns.Spec.RequiredLevel(itemID)
		local price = (ns.PvPPrice(itemID)) or ""
		return (level and level > 1) and ("Level " .. level .. (price ~= "" and (" · " .. price) or "")) or price
	end
	if e.kind == "upgrade" then
		local up = ns.PvPUpgrade[itemID]
		local _, _, _, honor = ns.PvPPrice(up and up[2] or 0)
		return (honor and honor > 0) and ("Seal · " .. ns.Thousands(honor) .. " Honor") or "Seal"
	end
	return (ns.PvPPrice(itemID)) or ""
end

local function Row(e, s, itemID)
	local _, from = ns.PvPDescribe({ entry = e, section = s }, itemID)
	return { itemID = itemID, source = RowSource(e, itemID), from = from }
end

local function Plain(v)
	if v ~= nil and issecretvalue and issecretvalue(v) then return nil end
	return v
end

-- Whether you've reached a section: your rank, your standing. nil when there's nothing to reach
-- (Premier gear) or the game doesn't say your rank.
local function Reached(e, s)
	if e.kind == "rank" then
		local rank = ns.MyRank()
		if rank == nil then return nil end
		return rank >= s.rank
	elseif e.kind == "rep" then
		local standing = ns.Standing(s.faction)
		return standing ~= nil and standing >= s.standing
	end
	return nil
end

-- How far off a standing is when it's the next one up: "2,450 to go", from the game's reputation
-- bar. nil when it isn't the next one, or the game doesn't say.
local function ToGo(s)
	local d = C_Reputation and C_Reputation.GetFactionDataByID and C_Reputation.GetFactionDataByID(s.faction)
	if type(d) ~= "table" then return nil end
	local reaction, current, nextAt = Plain(d.reaction), Plain(d.currentStanding), Plain(d.nextReactionThreshold)
	if type(reaction) ~= "number" or type(current) ~= "number" or type(nextAt) ~= "number" then return nil end
	if reaction + 1 ~= s.standing or nextAt <= current then return nil end
	return ns.Thousands(nextAt - current) .. " to go"
end

-- A quartermaster sells a copy of most rewards for each level bracket (Caretaker's Cape at 28, 38, 48
-- and 58). Of each, only the copy for your level (the highest you can use) and the next one up are
-- listed. Returns those, in the list's order, and how many it left out.
local function ForMyLevel(items)
	local level = ns.Spec.PlayerLevel()
	local copies, order = {}, {}
	for _, id in ipairs(items) do
		local name = ns.Items[id] and ns.Items[id][1] or id
		if not copies[name] then
			copies[name] = {}
			order[#order + 1] = name
		end
		table.insert(copies[name], { id = id, level = ns.Spec.RequiredLevel(id) })
	end
	local out = {}
	for _, name in ipairs(order) do
		local list, all = copies[name], #copies[name] == 1
		for _, c in ipairs(list) do if not c.level then all = true end end
		if all then
			for _, c in ipairs(list) do out[#out + 1] = c.id end
		else
			local mine, nextUp
			for _, c in ipairs(list) do
				if c.level <= level and (not mine or c.level > mine.level) then mine = c end
				if c.level > level and (not nextUp or c.level < nextUp.level) then nextUp = c end
			end
			if mine then out[#out + 1] = mine.id end
			if nextUp then out[#out + 1] = nextUp.id end
		end
	end
	return out, #items - #out
end

-- "Ranks 8-10, 12-13": the ranks a vendor sells for
local function RanksText(ranks)
	table.sort(ranks)
	local runs, i = {}, 1
	while i <= #ranks do
		local j = i
		while ranks[j + 1] == ranks[j] + 1 do j = j + 1 end
		runs[#runs + 1] = ranks[i] .. (j > i and ("-" .. ranks[j]) or "")
		i = j + 1
	end
	return (#ranks == 1 and "Rank " or "Ranks ") .. table.concat(runs, ", ")
end

-- A line with who sells it, and a map pin on them
local function AddVendor(ui, npcID, right)
	local giver = ns.VendorGiver(npcID)
	if not giver then return end
	ui:AddEntry("qline", QLINE_H, { text = "Sold by " .. (ns.VendorText(npcID) or giver[2]), color = C.white,
		right = right, giver = giver, name = giver[2], tipTitle = giver[2],
		hint = "Click the pin for a map pin on them." })
end

----------------------------------------------------------------------
-- The PvP part of the Gear tab
----------------------------------------------------------------------
local PvP = {
	key = "pvp",
	tab = "PvP",
	heading = "PvP",
	icon = "Interface\\Icons\\INV_BannerPVP_02",
	listStyle = "icon",
	allLabel = "All PvP gear",
	unit = "item",
	groupUnit = "list",
	searchHint = "Search PvP gear, e.g. legs",
	searchAbout = "The search looks at item names, slots, types and stats, set names, ranks and standings.",
	noMatch = {
		"No PvP item matches that.",
		"Try a slot like legs, a set like regalia, a standing like exalted, or a stat like stamina.",
	},
	filters = true,
}

function PvP.Entries()
	return ns.PvP
end

function PvP.ListIcon(e)
	return e.icon or PvP.icon
end

-- The level it's for; a battleground shows your standing with your side's faction once you have one
function PvP.RowInfo(e)
	local level = UnitLevel("player") or 0
	if e.kind == "rep" then
		local side = ns.MySide()
		local f = side and e.factions[side]
		local standing = f and ns.Standing(f[1])
		if standing and standing > 4 then
			return e.name, ns.STANDINGS[standing] or "", "", level >= e.level, nil, C.green
		end
		return e.name, e.level .. "+", "", level >= e.level
	elseif e.kind == "rank" then
		local rank = ns.MyRank()
		if rank and rank > 0 then return e.name, "Rank " .. rank, "", true, nil, C.green end
		return e.name, "", "", false
	end
	local need = e.kind == "upgrade" and 60 or 55
	return e.name, tostring(need), "", level >= need
end

function PvP.Default()
	local last = ns.db.lastPvP
	for _, e in ipairs(ns.PvP) do
		if e.key == last then return e end
	end
	-- the newest battleground you can queue for; the Premier gear at 55
	local level = UnitLevel("player") or 1
	if level >= 55 then return ns.PvP[1] end
	local best
	for _, e in ipairs(ns.PvP) do
		if e.kind == "rep" and level >= e.level then best = e end
	end
	return best or ns.PvP[1]
end

function PvP.Remember(e)
	ns.db.lastPvP = e.key
end

local function Sides(e)
	local side = ns.MySide()
	return side and ns.PVP_SIDES[side] or "Alliance and Horde"
end

function PvP.ShowHeader(ui, h, e)
	h.name:SetText(e.name)
	local parts = {}
	local note
	if e.kind == "honor" then
		parts = { "Level 55", "Honor and Marks of Honor" }
		note = "Blue sets from your side's armor quartermaster. No rank needed."
	elseif e.kind == "upgrade" then
		parts = { "Level 60", "Honor rank 8 to 13", Sides(e) }
		note = "Each epic piece is its blue Premier piece upgraded with that slot's Premier Emboldened Seal, bought with Honor once you reach its rank."
	elseif e.kind == "rank" then
		local rank = ns.MyRank()
		parts[#parts + 1] = (rank and rank > 0) and ("You: " .. ns.RankText(rank)) or "No honor rank yet"
		parts[#parts + 1] = Sides(e)
		note = "What each honor rank lets you buy."
	else
		parts[#parts + 1] = "Level " .. e.level .. "+"
		for side, f in pairs(e.factions) do
			if ns.PvPForMe({ side = side }) then
				local standing = ns.Standing(f[1])
				parts[#parts + 1] = f[2] .. (standing and (": " .. (ns.STANDINGS[standing] or "Unfriendly")) or "")
			end
		end
		note = "The quartermaster's stock opens up as your standing rises. Marks of Honor and wins in " .. e.name .. " raise it."
	end
	h.meta:SetText(table.concat(parts, "   ·   "))
	h.note:SetText(note or "")
	h.about = "From Wowhead's Forever vendor lists and Forever's item data (" .. (ns.DATA_DATE or "") .. ")."
end

-- Who sells it first, once at the top (each side's before its sections when the game doesn't say
-- yours; the rank vendors with the ranks each sells for), then a plate per set, rank or standing.
-- Ranks and standings you haven't reached have grey names; the next standing says how far off it is.
function PvP.Render(ui, e)
	local sections = MySections(e)
	local vendors, ranksOf = {}, {}
	for _, s in ipairs(sections) do
		for _, npcID in ipairs(s.vendors or { s.vendor }) do
			if not ranksOf[npcID] then
				ranksOf[npcID] = {}
				vendors[#vendors + 1] = { npc = npcID, side = s.side }
			end
			if s.rank then table.insert(ranksOf[npcID], s.rank) end
		end
	end
	local sideShown, hiddenSets = {}, 0
	for _, s in ipairs(sections) do
		if not sideShown[s.side] then
			sideShown[s.side] = true
			if ui.contentY > 0 then ui:AddGap(SECTION_GAP) end
			for _, v in ipairs(vendors) do
				if v.side == s.side then AddVendor(ui, v.npc, e.kind == "rank" and RanksText(ranksOf[v.npc]) or nil) end
			end
		end
		local items, otherLevels = s.items, 0
		if e.kind == "rep" then items, otherLevels = ForMyLevel(s.items) end
		local shown, hidden = K.VisibleItems(items)
		if #shown == 0 and hidden > 0 then
			hiddenSets = hiddenSets + 1
		else
			local right = {}
			if s.class then right[#right + 1] = ClassText(s.class) end
			right[#right + 1] = hidden > 0 and (#shown .. " of " .. Count(#items, "item")) or Count(#items, "item")
			if otherLevels > 0 then right[#right + 1] = otherLevels .. " at other levels" end
			local reached = Reached(e, s)
			if e.kind == "rep" and not reached then right[#right + 1] = ToGo(s) end
			local title = s.name
			if e.kind == "rep" and ns.MySide() == nil then
				title = title .. " (" .. (e.factions[s.side] and e.factions[s.side][2] or ns.PVP_SIDES[s.side]) .. ")"
			end
			if ui.contentY > 0 then ui:AddGap(SECTION_GAP) end
			if not ui:AddSection("pvp:" .. e.key .. ":" .. s.side .. ":" .. s.name, title, table.concat(right, "   ·   "), nil,
				reached == false and { color = C.grey } or nil) then
				ui:AddGap(2)
				for _, itemID in ipairs(shown) do ui:AddEntry("item", ITEM_H, Row(e, s, itemID)) end
			end
		end
	end
	if hiddenSets > 0 then
		ui:AddGap(SECTION_GAP)
		ui:AddEntry("note", NOTE_H, { text = Count(hiddenSets, e.kind == "rep" and "list" or "set") ..
			" hidden by the My class / Hide Classic filters." })
	end
end

-- Every matching item, grouped by entry in list order
function PvP.Find(filter)
	local terms = K.ParseQuery(filter.text)
	local groups, total = {}, 0
	for _, e in ipairs(ns.PvP) do
		local rows, seen = {}, {}
		for _, s in ipairs(MySections(e)) do
			local extra = " pvp " .. K.Simplify(e.name .. " " .. s.name) .. " "
			for _, itemID in ipairs(s.items) do
				local words = extra .. (ns.Wishlist.IsWanted(itemID) and " wanted wishlist " or "")
				if not seen[itemID] and K.Visible(itemID) and K.Matches(K.SearchInfo(itemID), terms, filter, words) then
					seen[itemID] = true
					local row = Row(e, s, itemID)
					row.section = s.name
					rows[#rows + 1] = row
				end
			end
		end
		if #rows > 0 then
			groups[#groups + 1] = { entry = e, rows = rows }
			total = total + #rows
		end
	end
	return groups, total
end

function PvP.AddResults(ui, g)
	if ui.contentY > 0 then ui:AddGap(SECTION_GAP) end
	if ui:AddSection("s:pvp:" .. g.entry.key, g.entry.name, Count(#g.rows, "item")) then return end
	for _, r in ipairs(g.rows) do ui:AddEntry("item", ITEM_H, r) end
end

-- The Gear tab: PvP's lists (a few), then the item sets (many). It opens on a set the first time.
local Sets = K.SetsMode
local parts = Sets and { PvP, Sets } or { PvP }
UI:RegisterMode(K.Combined({
	key = "gear",
	tab = "Gear",
	icon = "Interface\\Icons\\INV_Chest_Plate03",
	listStyle = "icon",
	allLabel = "All gear",
	unit = "item",
	groupUnit = "list",
	searchHint = "Search gear, e.g. valor",
	searchAbout = "The search looks at set names, PvP ranks and standings, and each item's name, slot, type and stats.",
	noMatch = {
		"No set piece or PvP item matches that.",
		"Try a set name like valor, a slot like gloves, a standing like exalted, or a stat like agility.",
	},
	parts = parts,
	partOf = function(e) return (Sets and e.pieces) and Sets or PvP end,
	remember = "lastGear",
	opens = Sets,
}))
