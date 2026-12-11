local ADDON, ns = ...
local UI, K = ns.UI, ns.UIKit
local C = ns.COLORS
if not (UI and K and ns.PvP) then return end

-- The PvP tab: Forever's Premier PvP sets (Honor and Marks of Honor), the epic pieces the rank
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

-- Whether you've reached a section: your rank, your standing
local function Reached(e, s)
	if e.kind == "rank" then
		local rank = ns.MyRank()
		return rank ~= nil and rank >= s.rank
	elseif e.kind == "rep" then
		local standing = ns.Standing(s.faction)
		return standing ~= nil and standing >= s.standing
	end
	return false
end

-- The line under an entry's header with who sells it, and a map pin on them
local function AddVendor(ui, npcID, right, rightColor)
	local giver = ns.VendorGiver(npcID)
	if not giver then return end
	ui:AddEntry("qline", QLINE_H, { text = "Sold by " .. (ns.VendorText(npcID) or giver[2]), color = C.white,
		right = right, rightColor = rightColor, giver = giver, name = giver[2], tipTitle = giver[2],
		hint = "Click the pin for a map pin on them." })
end

----------------------------------------------------------------------
-- The tab
----------------------------------------------------------------------
local PvP = {
	key = "pvp",
	tab = "PvP",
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
		parts = { "Level 55", "Honor and Marks of Honor", "no rank needed", Sides(e) }
		note = "Blue sets from your side's armor quartermaster, for Honor and Marks of Honor from each battleground."
	elseif e.kind == "upgrade" then
		parts = { "Level 60", "Honor rank 8 to 13", Sides(e) }
		note = "Each epic piece is its blue Premier piece upgraded with that slot's Premier Emboldened Seal, bought with Honor once you reach its rank."
	elseif e.kind == "rank" then
		local rank = ns.MyRank()
		parts[#parts + 1] = (rank and rank > 0) and ("You: " .. ns.RankText(rank)) or "No honor rank yet"
		parts[#parts + 1] = Sides(e)
		note = "What each honor rank lets you buy. Ranks you hold say reached."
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

function PvP.Render(ui, e)
	local sections = MySections(e)
	local vendorShown = {}
	local hiddenSets = 0
	for _, s in ipairs(sections) do
		local vendor = s.vendor or (s.vendors and s.vendors[1])
		-- the quartermaster first (each side's, for a battleground before its standings)
		if e.kind ~= "rank" and vendor and not vendorShown[vendor] then
			vendorShown[vendor] = true
			local right, color
			if e.kind == "rep" and s.faction then
				local standing = ns.Standing(s.faction)
				right = standing and ns.STANDINGS[standing] or nil
				color = C.green
			end
			if ui.contentY > 0 then ui:AddGap(SECTION_GAP) end
			AddVendor(ui, vendor, right, color)
			ui:AddGap(4)
		end
		local shown, hidden = K.VisibleItems(s.items)
		if #shown == 0 and hidden > 0 then
			hiddenSets = hiddenSets + 1
		else
			local right = {}
			if s.class then right[#right + 1] = ClassText(s.class) end
			right[#right + 1] = hidden > 0 and (#shown .. " of " .. Count(#s.items, "item")) or Count(#s.items, "item")
			if Reached(e, s) then right[#right + 1] = ns.Colorize(C.green, "reached") end
			local title = s.name
			if e.kind == "rep" and ns.MySide() == nil then
				title = title .. " (" .. (e.factions[s.side] and e.factions[s.side][2] or ns.PVP_SIDES[s.side]) .. ")"
			end
			if not ui:AddSection("pvp:" .. e.key .. ":" .. s.side .. ":" .. s.name, title, table.concat(right, "   ·   ")) then
				if e.kind == "rank" and vendor then
					AddVendor(ui, vendor)
				end
				ui:AddGap(2)
				for _, itemID in ipairs(shown) do ui:AddEntry("item", ITEM_H, Row(e, s, itemID)) end
			end
			ui:AddGap(2)
		end
	end
	if hiddenSets > 0 then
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
				if not seen[itemID] and K.Visible(itemID) and K.Matches(K.SearchInfo(itemID), terms, filter, extra) then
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

UI:RegisterMode(PvP)
