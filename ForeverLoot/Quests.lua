local ADDON, ns = ...
local UI, K = ns.UI, ns.UIKit
local C = ns.COLORS
if not (UI and K and K.QuestStartLine and ns.QuestInfo) then return end

-- Dungeon and raid quests: each instance's page lists its quests with where each stands for you,
-- where it starts and ends, the quests before it (each with a map pin button for its quest giver)
-- and its rewards. The Instances tab's search finds quests too, and For You lists the ones you can
-- work on now.

local ITEM_H, NOTE_H, SECTION_GAP, QLINE_H = K.ITEM_H, K.NOTE_H, K.SECTION_GAP, K.QLINE_H
local Count = K.Count
-- Where a quest line's name starts (its status mark is at 14): a search's matching rewards line up there
local LINE_NAME_X = 33

local function SectionID(d, q)
	return "q:" .. d.key .. ":" .. (q.id or q.name)
end

-- A quest the quest log would show grey: too easy to be worth much
local function Trivial(q)
	if not q.level then return false end
	local player = UnitLevel("player") or 1
	return K.DifficultyKey(q.level) == "trivial" and q.level < player
end

-- Order on a page: what you can do first, then what's coming, then what's behind you
local ORDER = { active = 1, ready = 2, locked = 3, level = 4, rep = 4, skill = 4, special = 4, done = 5, closed = 6 }

-- What ready quests sort by: where they start, so each hub's pickups sit together; quests an
-- item starts come after the zones, and the ones nobody knows the start of last
local function ZoneKey(q)
	local zone = K.QuestStartZone(q.id)
	if not zone then return "\255\255" end
	local info = ns.QuestInfo[q.id]
	if info.from[1] == "item" then return "\255" end
	return zone
end

-- An instance's quests for your faction, race and class, with each one's status
local function QuestsOf(d)
	local out, other = {}, 0
	for _, q in ipairs(d.quests or {}) do
		local status, complete = ns.QuestStatus(q.id, q)
		-- (Forever's own quests aren't in the quest data the status reads their faction from)
		if status == "other" or not ns.QuestOpenToMe(q) then
			other = other + 1
		else
			-- (everything ranked with ready quests gets a zone, so the order stays consistent)
			out[#out + 1] = { q = q, status = status, complete = complete, zone = (ORDER[status] or 2) == 2 and ZoneKey(q) or nil }
		end
	end
	table.sort(out, function(a, b)
		local oa, ob = ORDER[a.status] or 2, ORDER[b.status] or 2
		if oa ~= ob then return oa < ob end
		if a.zone and b.zone and a.zone ~= b.zone then return a.zone < b.zone end
		if (a.q.level or 0) ~= (b.q.level or 0) then return (a.q.level or 0) < (b.q.level or 0) end
		return a.q.name < b.q.name
	end)
	return out, other
end

-- What you can work on now: the quest itself (to pick up or in your log), or the quests before it
-- you can pick up now. Grey quests are left out, and counted. Worked out once a frame.
local function TodoOf(d)
	local c = ns.QuestCache().extra
	local key = "todo:" .. d.key
	if c[key] then return c[key][1], c[key][2] end
	local out, easy = {}, 0
	for _, e in ipairs((QuestsOf(d))) do
		local steps = (e.status == "ready" or e.status == "active" or e.status == "locked") and e.q.id
			and ns.QuestNextSteps(e.q.id, e.q) or {}
		if #steps > 0 then
			if Trivial(e.q) and e.status ~= "active" then
				easy = easy + 1
			else
				out[#out + 1] = { q = e.q, status = e.status, complete = e.complete, steps = steps }
			end
		end
	end
	c[key] = { out, easy }
	return out, easy
end

----------------------------------------------------------------------
-- Rows
----------------------------------------------------------------------
-- Where to go for a quest: who starts it when you can pick it up, who takes it in when it's in
-- your log. Text for the line's right side, its color, and the giver for the pin button.
local function GoTo(q, status, complete)
	local info = q.id and ns.QuestInfo[q.id]
	if status == "active" then
		local to = info and (info.to or info.from)
		if to and to[1] == "item" then to = nil end
		if complete and to then return "Turn in: " .. ns.QuestGiverText(to), C.green, to end
		local text, color = K.QuestStatusText(status, complete, q.id, q)
		return text, color, to
	end
	local from = info and info.from
	if status == "ready" and from then
		return from[1] == "item" and ("from an item: " .. from[2]) or ns.QuestGiverText(from), C.silver, from
	end
	local text, color = K.QuestStatusText(status, complete, q.id, q)
	return text, color, status ~= "locked" and from or nil
end

-- A quest's own line on the "can do" page and in search results: opens it on its instance's page
local function QuestLine(d, q, status, complete, indent)
	local right, rightColor, giver = GoTo(q, status, complete)
	return { text = q.name, color = q.level and K.DifficultyColor(q.level) or C.gold, status = status or "ready",
		complete = complete, indent = indent, right = right, rightColor = rightColor, giver = giver, name = q.name,
		questID = q.id, click = function() UI:OpenQuest(d, q.id or q.name) end,
		hint = "Click to see it on " .. d.name .. "'s page." }
end

-- One of the quests before it: its status, name, and who starts it (who takes it in, once it's
-- in your log)
local function StepLine(id, indent, label)
	local info = ns.QuestInfo[id]
	local status, complete = ns.QuestStatus(id)
	local giver, right, rightColor = info and info.from, nil, nil
	if status == "active" then
		giver = info and (info.to or info.from)
		if giver and giver[1] == "item" then giver = nil end
		right = giver and ("Turn in: " .. ns.QuestGiverText(giver)) or "In your log"
		rightColor = complete and C.green or C.blue
	elseif giver then
		right = giver[1] == "item" and ("from an item: " .. giver[2]) or ns.QuestGiverText(giver)
	end
	local name = info and info.name or ("Quest " .. id)
	return { text = (label or "") .. name, color = info and info.level and K.DifficultyColor(info.level) or C.gold,
		status = status or "ready", complete = complete, indent = indent, right = right, rightColor = rightColor,
		giver = giver, name = name, questID = id, hint = "Click for its Wowhead link." }
end

----------------------------------------------------------------------
-- An instance's page
----------------------------------------------------------------------
-- Under a quest's header everything lines up under its name: the detail lines' text (a qline
-- starts its text 14 in from its indent), the reward rows' icons; the quests before it sit one
-- step further in, their status marks under the detail text
local DETAIL = K.QUEST_DETAIL_X - 14
local STEP = DETAIL + 14

-- How to get one quest: where it starts and ends, any lead-in, the quests before it, its rewards
local function AddQuestDetails(ui, d, e)
	local q, info = e.q, e.q.id and ns.QuestInfo[e.q.id]
	ui:AddGap(2)
	local start = K.QuestStartLine(q)
	if start then
		start.right, start.indent = nil, DETAIL
		ui:AddEntry("qline", QLINE_H, start)
	else
		ui:AddEntry("qline", QLINE_H, { text = "Where it starts isn't on Wowhead yet.", color = C.grey, indent = DETAIL })
	end
	if info and info.to then
		ui:AddEntry("qline", QLINE_H, { text = "Turn in: " .. ns.QuestGiverText(info.to), color = C.white, indent = DETAIL,
			giver = info.to, name = q.name, tipTitle = q.name })
	end
	if e.status ~= "done" then
		for _, lead in ipairs(info and info.lead or {}) do
			local status = ns.QuestStatus(lead)
			if status ~= "done" and status ~= "other" then
				ui:AddEntry("qline", QLINE_H, StepLine(lead, DETAIL, "Lead-in (optional): "))
			end
		end
	end
	local chain = q.id and ns.QuestChain(q.id) or {}
	if #chain > 0 then
		local done = 0
		for _, id in ipairs(chain) do
			if ns.QuestStatus(id) == "done" then done = done + 1 end
		end
		ui:AddEntry("qline", QLINE_H, { text = "Before it, in order: " .. Count(#chain, "quest") ..
			(done > 0 and (", " .. done .. " done") or ""), color = C.gold, indent = DETAIL })
		for _, id in ipairs(chain) do ui:AddEntry("qline", QLINE_H, StepLine(id, STEP)) end
	end
	local choices = K.VisibleItems(q.choices or {})
	local rewards = K.VisibleItems(q.rewards or {})
	if #choices + #rewards > 0 then
		ui:AddEntry("qline", QLINE_H, { text = #choices > 1 and ("Rewards: choose 1 of " .. #choices ..
			(#rewards > 0 and (", plus " .. #rewards) or "")) or "Rewards", color = C.gold, indent = DETAIL })
		for _, itemID in ipairs(choices) do ui:AddEntry("item", ITEM_H, { itemID = itemID, indent = K.QUEST_DETAIL_X }) end
		for _, itemID in ipairs(rewards) do ui:AddEntry("item", ITEM_H, { itemID = itemID, indent = K.QUEST_DETAIL_X }) end
	end
	ui:AddGap(SECTION_GAP)
end

-- How many of an instance's quests you can work on now (its list row's "!" count)
function K.TodoCount(d)
	return #(TodoOf(d))
end
K.TodoOf, K.QuestLine, K.StepLine, K.LINE_NAME_X = TodoOf, QuestLine, StepLine, LINE_NAME_X

-- The Quests section under an instance's bosses: a bar per quest for your faction, race and class,
-- what you can do first, then what's coming, then what's behind you. Open one for how to get it.
-- A quest whose rewards the My class / Hide Classic filters all hide (another class's tier token)
-- is left out, and said so.
function K.AddInstanceQuests(ui, d)
	local list, other = QuestsOf(d)
	-- (of the ones left out, how many are the other faction's)
	local otherSide = 0
	for _, q in ipairs(d.quests or {}) do
		if not ns.QuestForPlayer(q) then otherSide = otherSide + 1 end
	end
	other = other - otherSide
	local shown, filtered = {}, 0
	for _, e in ipairs(list) do
		local q = e.q
		local rewards = #(q.choices or {}) + #(q.rewards or {})
		if rewards > 0 and #(K.VisibleItems(q.choices or {})) + #(K.VisibleItems(q.rewards or {})) == 0 then
			filtered = filtered + 1
		else
			shown[#shown + 1] = e
		end
	end
	if #shown + filtered + other + otherSide == 0 then return end
	if ui.contentY > 0 then ui:AddGap(SECTION_GAP) end
	local todo = #(TodoOf(d))
	local right = Count(#shown, "quest") .. (todo > 0 and ("   ·   " .. todo .. " to do") or "")
	if ui:AddSection("d:" .. d.key .. ":quests", "Quests", right) then return end
	ui:AddGap(4)
	for _, e in ipairs(shown) do
		if ui:AddSection(SectionID(d, e.q), e.q.name, nil, "quest", { quest = e.q }) then
			ui:AddGap(2)
		else
			AddQuestDetails(ui, d, e)
		end
	end
	if otherSide > 0 then
		local faction = UnitFactionGroup and UnitFactionGroup("player")
		ui:AddEntry("note", NOTE_H, { text = Count(otherSide, "quest") .. " for the " .. (faction == "Alliance" and "Horde" or "Alliance") ..
			(otherSide == 1 and " isn't" or " aren't") .. " shown." })
	end
	if other > 0 then
		ui:AddEntry("note", NOTE_H, { text = Count(other, "quest") .. " for another race or class " ..
			(other == 1 and "isn't" or "aren't") .. " shown." })
	end
	if filtered > 0 then
		ui:AddEntry("note", NOTE_H, { text = Count(filtered, "quest") .. " with only rewards the My class / Hide Classic filters hide " ..
			(filtered == 1 and "isn't" or "aren't") .. " shown." })
	end
end

-- Each quest's dungeon or raid, for its search words
local questPlace
local function PlaceOf(q)
	if not questPlace then
		questPlace = {}
		for _, list in ipairs({ ns.Dungeons, ns.Raids or {} }) do
			for _, d in ipairs(list) do
				for _, e in ipairs(d.quests or {}) do questPlace[e] = d end
			end
		end
	end
	return questPlace[q]
end

-- What a quest's search looks at: its name, who starts and ends it, their zones, and its dungeon's
-- or raid's names ("strat" lists Stratholme's quests)
local function QuestWords(q)
	local info = q.id and ns.QuestInfo[q.id]
	local words = { q.name }
	for _, giver in ipairs({ info and info.from, info and info.to }) do
		if giver then words[#words + 1] = ns.QuestGiverText(giver) end
	end
	local d = PlaceOf(q)
	return K.Simplify(table.concat(words, " ")) .. (d and K.PlaceWords(d) or "")
end

-- An instance's quests the search finds, for the Instances tab's results: each one found by its
-- name, giver or zone ("defias"), or by a reward that matches by itself (its name, slot, stats, or
-- "wanted" for one on your wishlist) or with the quest's words ("defias gloves"), as a quest line
-- with those rewards under it. A quest found by its own name lists only the rewards that match by
-- themselves. Returns the rows, and how many matches they are (a quest found by name, and each reward).
function K.FindInstanceQuests(d, terms, filter)
	local byItem = filter.slot or filter.kind
	local rows, n = {}, 0
	for _, e in ipairs((QuestsOf(d))) do
		local q, named = e.q, false
		local words = QuestWords(q)
		if not byItem and #terms > 0 then
			named = true
			for _, t in ipairs(terms) do
				if not words:find(t, 1, true) then named = false end
			end
		end
		local items = {}
		for _, list in ipairs({ q.choices or {}, q.rewards or {} }) do
			for _, itemID in ipairs(list) do
				local wish = ns.Wishlist.IsWanted(itemID) and " wanted wishlist " or ""
				if K.Visible(itemID) and K.Matches(K.SearchInfo(itemID), terms, filter, named and wish or (words .. wish)) then
					items[#items + 1] = itemID
				end
			end
		end
		if named or #items > 0 then
			local row = QuestLine(d, q, e.status, e.complete, 0)
			row.kind = "qline"
			rows[#rows + 1] = row
			n = n + (named and 1 or 0) + #items
			local place = { instance = d, quest = q }
			for _, itemID in ipairs(items) do
				rows[#rows + 1] = { itemID = itemID, indent = LINE_NAME_X, place = place }
			end
		end
	end
	return rows, n
end

-- Opens a quest on its instance's page, its section open and at the top (Back returns)
function UI:OpenQuest(d, key)
	d = d.parent or d
	return self:Jump({ mode = d.isRaid and "raids" or "dungeons", entry = d, id = "q:" .. d.key .. ":" .. key,
		open = { "d:" .. d.key .. ":quests" } })
end

-- Quest progress changes what each quest's status is: redraw the open page (once, when the burst
-- of quest log events settles)
local pending = false
local events = CreateFrame("Frame")
for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "PLAYER_LEVEL_UP" }) do
	events:RegisterEvent(event)
end
-- reputation and profession skill open quests too ("Honored with Argent Dawn", "Blacksmithing 275")
for _, event in ipairs({ "UPDATE_FACTION", "SKILL_LINES_CHANGED" }) do
	pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function()
	if pending or not (UI.frame and UI.frame:IsShown()) then return end
	local mode = UI.mode
	if mode ~= "instances" and mode ~= "home" then return end
	pending = true
	C_Timer.After(0.5, function()
		pending = false
		if not (UI.frame and UI.frame:IsShown()) then return end
		UI:Refresh()
		if not UI:IsSearching() and UI.current then UI:Mode().ShowHeader(UI, UI.header, UI.current) end
		UI:BuildList()
	end)
end)
