local ADDON, ns = ...
local UI, K = ns.UI, ns.UIKit
local C = ns.COLORS
if not (UI and K and K.TodoOf) then return end

-- The For You tab, the window's first: the dungeons for your level, what each has for you (the
-- gear your class and spec would wear, and what's on your wishlist) and the quests there you can
-- work on now. Its list is Now (your level), Next (the next few levels), Later, and Raids from 50.

local ITEM_H, NOTE_H, QLINE_H, SECTION_GAP = K.ITEM_H, K.NOTE_H, K.QLINE_H, K.SECTION_GAP
local Count = K.Count
local Spec = ns.Spec

-- Next is the dungeons that start within this many levels above yours; Later the rest
local NEXT_LEVELS = 8
-- Raids are listed from this level
local RAID_LEVEL = 50

local NOW = { key = "now", name = "Now" }
local NEXT = { key = "next", name = "Next" }
local LATER = { key = "later", name = "Later" }
local RAIDS = { key = "raids", name = "Raids" }

local function Mid(d)
	return (d.minLevel + d.maxLevel) / 2
end

-- A band's instances: at your level nearest first, the rest by level
local function Members(band)
	local level = Spec.PlayerLevel()
	local list = {}
	if band == RAIDS then
		for _, r in ipairs(K.SortedRaids()) do list[#list + 1] = r end
		return list
	end
	for _, d in ipairs(K.DungeonPages()) do
		local now = level >= d.minLevel and level <= d.maxLevel
		local next = d.minLevel > level and d.minLevel <= level + NEXT_LEVELS
		local later = d.minLevel > level + NEXT_LEVELS
		if (band == NOW and now) or (band == NEXT and next) or (band == LATER and later) then list[#list + 1] = d end
	end
	if band == NOW then
		table.sort(list, function(a, b)
			local ma, mb = math.abs(level - Mid(a)), math.abs(level - Mid(b))
			if ma ~= mb then return ma < mb end
			return a.name < b.name
		end)
	end
	return list
end

-- "Level 33", "Levels 34-41", "Levels 42 and up"
local function BandLevels(band)
	local level = Spec.PlayerLevel()
	if band == NOW then return "Level " .. level end
	if band == NEXT then return "Levels " .. (level + 1) .. "-" .. (level + NEXT_LEVELS) end
	if band == LATER then return "Levels " .. (level + NEXT_LEVELS + 1) .. " and up" end
	return "Level 60"
end

----------------------------------------------------------------------
-- What an instance has for you
----------------------------------------------------------------------
-- Its bosses' drops for you, and anything on your wishlist that drops there (trash too): wanted
-- first, then the best quality, then by the level each needs. Each with who drops it.
local function GearIn(d)
	local from, list = {}, {}
	local function Add(itemID, who)
		if from[itemID] then return end
		from[itemID] = who
		list[#list + 1] = itemID
	end
	for _, b in ipairs(d.bosses or {}) do
		local plain = b.trash or b.unconfirmed
		local who = b.trash and "Trash mobs" or (b.unconfirmed and "Boss unconfirmed") or b.name
		for _, itemID in ipairs(b.loot) do
			if ns.Wishlist.IsWanted(itemID) or (not plain and K.ForYou(itemID)) then Add(itemID, who) end
		end
	end
	local function Quality(id) return ns.Items[id] and ns.Items[id][2] or 0 end
	table.sort(list, function(a, b)
		local wa, wb = ns.Wishlist.IsWanted(a), ns.Wishlist.IsWanted(b)
		if wa ~= wb then return wa end
		if Quality(a) ~= Quality(b) then return Quality(a) > Quality(b) end
		local la, lb = Spec.RequiredLevel(a) or 0, Spec.RequiredLevel(b) or 0
		if la ~= lb then return la < lb end
		return a < b
	end)
	return list, from
end

-- The quests there you can work on now that an earlier instance on the page hasn't listed
local function QuestsIn(d, seen)
	local out = {}
	for _, e in ipairs((K.TodoOf(d.parent or d))) do
		local key = e.q.id or ((d.parent or d).key .. ":" .. e.q.name)
		if not seen[key] then
			seen[key] = true
			out[#out + 1] = e
		end
	end
	return out
end

-- Every instance on a band's page with what it has for you (worked out once a frame, again when
-- the spec, Hide Classic or the wishlist changes in it)
local function Page(band)
	local c = ns.QuestCache().extra
	local f = K.Filters()
	local key = ("foryou:%s:%s:%s:%d"):format(band.key, tostring(f.spec), tostring(f.hideClassic), ns.Wishlist.Count())
	if c[key] then return c[key] end
	local page, seen = { places = {}, gear = 0, quests = 0, wanted = 0 }, {}
	for _, d in ipairs(Members(band)) do
		local gear, from = GearIn(d)
		local quests = QuestsIn(d, seen)
		local wanted = 0
		for _, id in ipairs(gear) do
			if ns.Wishlist.IsWanted(id) then wanted = wanted + 1 end
		end
		page.places[#page.places + 1] = { d = d, gear = gear, from = from, quests = quests, wanted = wanted }
		page.gear, page.quests, page.wanted = page.gear + #gear - wanted, page.quests + #quests, page.wanted + wanted
	end
	c[key] = page
	return page
end

----------------------------------------------------------------------
-- The tab
----------------------------------------------------------------------
local ForYou = {
	key = "home",
	tab = "For You",
	icon = "Interface\\Icons\\INV_Misc_Map_01",
	listStyle = "art",
	allLabel = "All instances",
	unit = "result",
	groupUnit = "instance",
	searchHint = "Search instances, e.g. gloves",
	filters = true,
}

-- The search is the Instances tab's
local function Instances() return UI.modes.instances end
ForYou.searchAbout = Instances().searchAbout
ForYou.noMatch = Instances().noMatch
function ForYou.Find(filter) return Instances().Find(filter) end
function ForYou.AddResults(ui, g) return Instances().AddResults(ui, g) end

function ForYou.Entries()
	local list = {}
	for _, band in ipairs({ NOW, NEXT, LATER }) do
		if #Members(band) > 0 then list[#list + 1] = band end
	end
	if Spec.PlayerLevel() >= RAID_LEVEL then list[#list + 1] = RAIDS end
	return list
end

-- Gold while it's at your level
function ForYou.RowInfo(band)
	return band.name, "", "", band == NOW
end

-- Under its name: the levels it covers, and how many quests you can work on there
function ForYou.RowSub(band)
	local n = Page(band).quests
	local mark = n > 0 and ("   ·   " .. ns.Colorize(C.gold, "|TInterface\\GossipFrame\\AvailableQuestIcon:0|t" .. n)) or ""
	return ns.Colorize(band == NOW and C.gold or C.silver, BandLevels(band)) .. mark
end

-- Its first instance's picture
function ForYou.ListArt(band)
	local first = Members(band)[1]
	return K.InstanceArt(first and (first.parent or first))
end

function ForYou.Default()
	return ForYou.Entries()[1] or NOW
end

function ForYou.Remember() end

local TITLES = { now = "At your level", next = "Next", later = "Later", raids = "Raids" }

function ForYou.ShowHeader(ui, h, band)
	h.name:SetText(TITLES[band.key])
	local page = Page(band)
	local parts = { BandLevels(band), Count(#page.places, band == RAIDS and "raid" or "dungeon") }
	if page.gear > 0 then parts[#parts + 1] = page.gear .. " for you" end
	if page.wanted > 0 then parts[#parts + 1] = page.wanted .. " wanted" end
	if page.quests > 0 then parts[#parts + 1] = Count(page.quests, "quest") end
	h.meta:SetText(table.concat(parts, "   ·   "))
	local class, _, className = K.PlayerClass()
	local spec = Spec.Current()
	if not spec and #Spec.ForClass(class or "") > 0 then
		h.note:SetText("Pick your spec in the dropdown above for gear with the stats it wants.")
	end
	h.about = "For a " .. (spec and (spec.name .. " ") or "") .. (className or "character") .. ": the gear My class " ..
		"would keep for you that you haven't outgrown, green or better, and what's on your wishlist, with the " ..
		"dungeon and raid quests you can pick up or work toward now. Click an item to see it on its boss, a quest to see how to get it."
end

-- Each instance in a bar that says what it has for you; open it for that gear (wanted first), the
-- quests there, and a line to its page
function ForYou.Render(ui, band)
	local page = Page(band)
	for _, p in ipairs(page.places) do
		local d = p.d
		local right = {}
		local mine = #p.gear - p.wanted
		if mine > 0 then right[#right + 1] = mine .. " for you" end
		if p.wanted > 0 then right[#right + 1] = p.wanted .. " wanted" end
		if #p.quests > 0 then right[#right + 1] = Count(#p.quests, "quest") end
		right[#right + 1] = d.isRaid and (d.size and (d.size .. " players") or "Raid") or K.LevelText(d)
		if ui.contentY > 0 then ui:AddGap(SECTION_GAP) end
		if not ui:AddSection("y:" .. (d.id or d.key), d.name, table.concat(right, "   ·   ")) then
			ui:AddGap(2)
			local place = d.parent or d
			for _, id in ipairs(p.gear) do
				ui:AddEntry("item", ITEM_H, { itemID = id, source = p.from[id], indent = 24,
					place = { instance = place, boss = p.from[id] } })
			end
			if #p.gear == 0 then
				ui:AddEntry("note", NOTE_H, { text = "No gear here for you." })
			end
			if #p.quests > 0 then ui:AddGap(4) end
			for _, e in ipairs(p.quests) do
				ui:AddEntry("qline", QLINE_H, K.QuestLine(place, e.q, e.status, e.complete, 10))
				-- the quest itself is the step when you can take it or have it
				if not (e.status == "ready" or e.status == "active") then
					for _, step in ipairs(e.steps) do
						ui:AddEntry("qline", QLINE_H, K.StepLine(step.id, 28, "Next: "))
					end
				end
			end
			ui:AddGap(4)
			ui:AddEntry("qline", QLINE_H, { text = "Open " .. d.name, color = C.gold, indent = 10, tipTitle = d.name,
				click = function() UI:OpenInstance(d) end,
				hint = "Its page on the Instances tab: every boss and drop, its quests and its item sets." })
		end
	end
	if #page.places == 0 then
		ui:AddEntry("note", NOTE_H, { text = "No dungeon here for your level." })
	end
end

UI:RegisterMode(ForYou)
