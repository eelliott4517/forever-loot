local ADDON, ns = ...

ns.name = "Forever Loot"
ns.ICON = "Interface\\Icons\\INV_Box_01"
ns.WOWHEAD = "https://www.wowhead.com/forever/"
ns.WOWHEAD_CLASSIC = "https://www.wowhead.com/classic/"

-- The game's own text colors, for the window, tooltips and chat (NORMAL_FONT_COLOR,
-- HIGHLIGHT_FONT_COLOR and friends)
local function rgb(hex)
	return {
		tonumber(hex:sub(1, 2), 16) / 255,
		tonumber(hex:sub(3, 4), 16) / 255,
		tonumber(hex:sub(5, 6), 16) / 255,
		hex = hex,
	}
end

ns.COLORS = {
	gold   = rgb("FFD100"), -- tooltip headings and labels
	white  = rgb("FFFFFF"), -- body text
	silver = rgb("C0C0C0"), -- secondary text
	muted  = rgb("6E7790"), -- labels, hints, the footer
	grey   = rgb("808080"), -- disabled, Classic-only
	accent = rgb("F4BE4F"), -- the open tab and entry, and what's yours
	green  = rgb("19FF19"), -- ready to turn in, wishlist hints
	red    = rgb("FF1919"), -- warnings
	blue   = rgb("88AAFF"), -- owned, recorded by you
	black  = rgb("000000"),
}

-- Standard in-game item quality colors, so rarity reads the same as everywhere else in WoW
ns.QUALITY_HEX = {
	[0] = "9d9d9d", [1] = "ffffff", [2] = "1eff00", [3] = "0070dd",
	[4] = "a335ee", [5] = "ff8000", [6] = "e6cc80", [7] = "00ccff",
}

-- Text in a color: one of ns.COLORS, or any { r, g, b }
function ns.Colorize(c, text)
	local hex = c.hex or ("%02x%02x%02x"):format(math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
	return "|cff" .. hex .. text .. "|r"
end

function ns:Print(msg)
	DEFAULT_CHAT_FRAME:AddMessage(ns.Colorize(ns.COLORS.gold, ns.name) .. ": " .. msg)
end

-- API shims: prefer the C_Item namespace, fall back to the classic globals
local C_Item = C_Item
ns.GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
ns.GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
ns.GetItemIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
ns.RequestItem = (C_Item and C_Item.RequestLoadItemDataByID) or function() end
ns.GetItemCount = (C_Item and C_Item.GetItemCount) or GetItemCount
ns.IsEquippedItem = (C_Item and C_Item.IsEquippedItem) or IsEquippedItem

function ns.Normalize(s)
	s = (s or ""):lower():gsub("^the%s+", ""):gsub("[^%w]", "")
	return s
end

----------------------------------------------------------------------
-- Lookup tables built from Data.lua
----------------------------------------------------------------------
ns.DungeonByKey, ns.DungeonByMap, ns.DungeonByName, ns.BossByNPC = {}, {}, {}, {}
ns.ProfessionByKey = {}

local function IndexInstance(d)
	ns.DungeonByKey[d.key] = d
	if d.mapID then ns.DungeonByMap[d.mapID] = d end
	ns.DungeonByName[ns.Normalize(d.name)] = d
	for _, alias in ipairs(d.aliases or {}) do
		ns.DungeonByName[ns.Normalize(alias)] = d
	end
	for _, b in ipairs(d.bosses) do
		b.dungeon = d
		for _, npcID in ipairs(b.npc or {}) do
			ns.BossByNPC[npcID] = b
		end
	end
end

----------------------------------------------------------------------
-- Wing pages. A dungeon whose wings are runs of their own (Scarlet Monastery, Dire Maul,
-- Stratholme, Blackrock Spire) is a page per wing on the Instances tab, listed by the wing's levels.
-- A page reads like a dungeon of its own: its name, levels and bosses, plus the dungeon's trash,
-- quests and your own recorded drops. Everything else (key, location, art, quests) is the dungeon's,
-- so your loot, kills and section states stay filed under the dungeon. Raids keep one page.
----------------------------------------------------------------------
-- Names a wing goes by when "<dungeon> <wing>" isn't it, and other names and short names it answers to
local WING_NAMES = {
	BRS = { ["Lower Spire"] = "Lower Blackrock Spire", ["Upper Spire"] = "Upper Blackrock Spire" },
}
local WING_ALIASES = {
	SM = { Graveyard = { "SMGY", "SM Graveyard" }, Library = { "SMLib", "SM Library" }, Armory = { "SMArm", "SM Armory" },
		Cathedral = { "SMCath", "SM Cathedral" } },
	DIRE = { East = { "DME", "DM East" }, West = { "DMW", "DM West" }, North = { "DMN", "DM North" } },
	STRAT = { ["Main Gate"] = { "Strat Live", "Stratholme Live" }, ["Service Entrance"] = { "Strat UD", "Stratholme Undead" } },
	BRS = { ["Lower Spire"] = { "LBRS" }, ["Upper Spire"] = { "UBRS" } },
}
ns.PageByID = {}

local function BuildWingPages(d)
	local order, seen = {}, {}
	for _, b in ipairs(d.bosses) do
		if b.wing and not seen[b.wing] then
			seen[b.wing] = true
			order[#order + 1] = b.wing
		end
	end
	if #order < 2 then return end
	d.pages = {}
	for _, wing in ipairs(order) do
		local levels = d.wings and d.wings[wing] or { d.minLevel, d.maxLevel }
		local page = {
			parent = d, wing = wing, id = d.key .. ":" .. wing,
			name = (WING_NAMES[d.key] and WING_NAMES[d.key][wing]) or (d.name .. " " .. wing),
			aliases = WING_ALIASES[d.key] and WING_ALIASES[d.key][wing] or {},
			minLevel = levels[1], maxLevel = levels[2], bosses = {},
		}
		-- its own bosses, and what drops anywhere in the dungeon (trash), in the dungeon's order
		for _, b in ipairs(d.bosses) do
			if b.wing == wing or not b.wing then page.bosses[#page.bosses + 1] = b end
		end
		d.pages[#d.pages + 1] = setmetatable(page, { __index = d })
		ns.PageByID[page.id] = d.pages[#d.pages]
	end
end

-- The wing page a dungeon's boss is on; nil for a dungeon with one page, or a boss of no one wing
function ns.WingPageOf(d, wing)
	for _, page in ipairs(d and wing and d.pages or {}) do
		if page.wing == wing then return page end
	end
end

-- What a place in a dungeon is called: its wing page's name ("Dire Maul East"), else nil
function ns.WingName(d, wing)
	local page = ns.WingPageOf(d, wing)
	return page and page.name
end

-- Raids share the dungeon lookups, so your own loot and "open where you are" work in both
local function BuildIndexes()
	for _, d in ipairs(ns.Dungeons) do
		IndexInstance(d)
		BuildWingPages(d)
	end
	for _, r in ipairs(ns.Raids or {}) do
		r.isRaid = true
		IndexInstance(r)
	end
	for _, p in ipairs(ns.Professions or {}) do
		ns.ProfessionByKey[p.key] = p
	end
end

-- Everywhere an item comes from: boss drops, trash, datamined drops, quest rewards, crafts and
-- PvP vendors. Each source is { kind = "boss" | "trash" | "unconfirmed" | "quest" | "craft" | "pvp",
-- instance, boss, pct, quest, profession, recipe, entry, section }. Built the first time it's asked for.
local sourcesByItem
local NO_SOURCES = {}

local function BuildSources()
	sourcesByItem = {}
	local function Add(itemID, source)
		local list = sourcesByItem[itemID]
		if not list then
			list = {}
			sourcesByItem[itemID] = list
		end
		list[#list + 1] = source
	end
	for _, list in ipairs({ ns.Dungeons, ns.Raids or {} }) do
		for _, d in ipairs(list) do
			for _, b in ipairs(d.bosses) do
				local kind = (b.trash and "trash") or (b.unconfirmed and "unconfirmed") or "boss"
				for _, itemID in ipairs(b.loot) do
					Add(itemID, { kind = kind, instance = d, boss = b, pct = b.pct and b.pct[itemID] })
				end
			end
			for _, q in ipairs(d.quests or {}) do
				for _, itemID in ipairs(q.choices or {}) do Add(itemID, { kind = "quest", instance = d, quest = q }) end
				for _, itemID in ipairs(q.rewards or {}) do Add(itemID, { kind = "quest", instance = d, quest = q }) end
			end
		end
	end
	for _, p in ipairs(ns.Professions or {}) do
		for _, rec in ipairs(p.recipes) do
			if rec.item then Add(rec.item, { kind = "craft", profession = p, recipe = rec }) end
		end
	end
	for _, e in ipairs(ns.PvP or {}) do
		for _, s in ipairs(e.sections) do
			for _, itemID in ipairs(s.items) do Add(itemID, { kind = "pvp", entry = e, section = s }) end
		end
	end
end

function ns.SourcesOf(itemID)
	if not sourcesByItem then BuildSources() end
	return sourcesByItem[itemID] or NO_SOURCES
end

-- Quest sides in Data.lua: 1 Alliance, 2 Horde, 3 both
ns.QUEST_SIDES = { [1] = "Alliance", [2] = "Horde" }

-- Whether the player's faction can take a quest (unknown factions see them all)
function ns.QuestForPlayer(q)
	local faction = UnitFactionGroup and UnitFactionGroup("player")
	local side = ns.QUEST_SIDES[q.side]
	return not side or not faction or (faction ~= "Alliance" and faction ~= "Horde") or side == faction
end

----------------------------------------------------------------------
-- Quests: where each one stands for you, the quests before it, and where they start.
-- ns.QuestInfo (Data.lua) has each quest's earlier quests, from cMaNGOS's vanilla quest data
-- and Wowhead's Forever pages, and who starts it. The rules follow cMaNGOS's Player::CanTakeQuest.
----------------------------------------------------------------------
-- Answers last for one frame (GetTime() is the frame's time): a page asks about the same quests
-- many times while it draws, and nothing about them changes until the next frame
local cache = { time = nil, status = {}, chain = {}, me = nil, extra = {} }
local function Fresh()
	local now = GetTime and GetTime() or 0
	if now ~= cache.time then
		cache.time, cache.me = now, nil
		wipe(cache.status)
		wipe(cache.chain)
		wipe(cache.extra)   -- Quests.lua's and For You's own lists
	end
	return cache
end
ns.QuestCache = Fresh

local function Done(id)
	return C_QuestLog ~= nil and C_QuestLog.IsQuestFlaggedCompleted ~= nil and C_QuestLog.IsQuestFlaggedCompleted(id) == true
end

local function InLog(id)
	return C_QuestLog ~= nil and C_QuestLog.IsOnQuest ~= nil and C_QuestLog.IsOnQuest(id) == true
end

-- Data.lua's race and class masks: bit (id - 1) for each one (Lua 5.1 has no bit operators)
local function HasBit(mask, id)
	return math.floor(mask / 2 ^ (id - 1)) % 2 == 1
end

local function Plain(v)
	if v ~= nil and issecretvalue and issecretvalue(v) then return nil end
	return v
end

-- Your faction (1 Alliance, 2 Horde), race id and class id; nil where the game doesn't say
local function Me()
	local c = Fresh()
	if not c.me then
		local faction = UnitFactionGroup and Plain(UnitFactionGroup("player"))
		local race = UnitRace and Plain(select(3, UnitRace("player")))
		local class = UnitClass and Plain(select(3, UnitClass("player")))
		c.me = { faction == "Alliance" and 1 or (faction == "Horde" and 2 or nil), race, class }
	end
	return c.me[1], c.me[2], c.me[3]
end

-- Whether your faction, race and class can take it
local function ForMe(info)
	if not info then return true end
	local side, race, class = Me()
	if (info.side == 1 or info.side == 2) and side and info.side ~= side then return false end
	if info.races and race and not HasBit(info.races, race) then return false end
	if info.classes and class and not HasBit(info.classes, class) then return false end
	return true
end
ns.QuestForMe = function(id) return ForMe(ns.QuestInfo and ns.QuestInfo[id]) end

-- A dungeon's quest entry your faction (the entry's own side), race and class can take, so its
-- rewards count as yours: in searches, the wishlist, item tooltips and set pieces, as on the tabs
function ns.QuestOpenToMe(q)
	return ns.QuestForPlayer(q) and (q.id == nil or ns.QuestForMe(q.id))
end

-- Your reputation with a faction (absolute: 0 is the start of Neutral), or nil if you've never met it
function ns.Reputation(factionID)
	local d = C_Reputation and C_Reputation.GetFactionDataByID and C_Reputation.GetFactionDataByID(factionID)
	return d and Plain(d.currentStanding)
end

----------------------------------------------------------------------
-- PvP gear (Data.lua's ns.PvP): who sells it and for what
----------------------------------------------------------------------
-- ns.PvP sides: 1 Alliance, 2 Horde
ns.PVP_SIDES = { [1] = "Alliance", [2] = "Horde" }
ns.STANDINGS = { [4] = "Neutral", [5] = "Friendly", [6] = "Honored", [7] = "Revered", [8] = "Exalted" }
local RANK_TITLES = {
	{ "Private", "Corporal", "Sergeant", "Master Sergeant", "Sergeant Major", "Knight", "Knight-Lieutenant",
		"Knight-Captain", "Knight-Champion", "Lieutenant Commander", "Commander", "Marshal", "Field Marshal", "Grand Marshal" },
	{ "Scout", "Grunt", "Sergeant", "Senior Sergeant", "First Sergeant", "Stone Guard", "Blood Guard", "Legionnaire",
		"Centurion", "Champion", "Lieutenant General", "General", "Warlord", "High Warlord" },
}

-- Your side: 1 Alliance, 2 Horde, nil when the game doesn't say
function ns.MySide()
	local faction = UnitFactionGroup and Plain(UnitFactionGroup("player"))
	return (faction == "Alliance" and 1) or (faction == "Horde" and 2) or nil
end

-- A vendor section your side can buy from (both sides' count when the game doesn't say)
function ns.PvPForMe(section)
	local side = ns.MySide()
	return side == nil or section.side == side
end

-- "Rank 13 (Field Marshal)" on your side, or the side given
function ns.RankText(rank, side)
	local titles = RANK_TITLES[side or ns.MySide() or 1]
	return "Rank " .. rank .. (titles[rank] and (" (" .. titles[rank] .. ")") or "")
end

-- Your honor rank (1 to 14), 0 with none, nil when the game doesn't say
function ns.MyRank()
	local id = UnitPVPRank and Plain(UnitPVPRank("player"))
	if type(id) ~= "number" then return nil end
	return id >= 5 and (id - 4) or 0
end

-- Your standing with a faction (5 Friendly .. 8 Exalted), or nil if you've never met it
function ns.Standing(factionID)
	local d = C_Reputation and C_Reputation.GetFactionDataByID and C_Reputation.GetFactionDataByID(factionID)
	return d and Plain(d.reaction)
end

local function Money(copper)
	local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
	local parts = {}
	if g > 0 then parts[#parts + 1] = g .. "g" end
	if s > 0 then parts[#parts + 1] = s .. "s" end
	if c > 0 and g == 0 then parts[#parts + 1] = c .. "c" end
	return table.concat(parts, " ")
end

local function Thousands(n)
	local s = tostring(n)
	while true do
		local k
		s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
		if k == 0 then return s end
	end
end

ns.Thousands = Thousands

-- A Mark of Honor's battleground: its PvP entry (key "AV", name "Alterac Valley")
local function MarkEntry(markID)
	for _, e in ipairs(ns.PvP or {}) do
		if e.mark == markID then return e end
	end
end

-- What an item costs: short ("9,000 Honor · 15 AV") and long ("9,000 Honor and 15 Alterac Valley
-- Marks of Honor"), the rank it needs (0 for none) and the Honor. nil when it isn't sold for anything known.
function ns.PvPPrice(itemID)
	local c = ns.PvPCost and ns.PvPCost[itemID]
	if not c then return nil end
	local copper, honor, mark, marks, rank = c[1] or 0, c[2] or 0, c[3] or 0, c[4] or 0, c[5] or 0
	local short, long = {}, {}
	if honor > 0 then
		short[#short + 1] = Thousands(honor) .. " Honor"
		long[#long + 1] = Thousands(honor) .. " Honor"
	end
	if marks > 0 then
		local e = MarkEntry(mark)
		short[#short + 1] = marks .. " " .. (e and e.key or "marks")
		long[#long + 1] = marks .. " " .. (e and (e.name .. " ") or "") .. "Marks of Honor"
	end
	if copper > 0 then
		short[#short + 1] = Money(copper)
		long[#long + 1] = Money(copper)
	end
	return table.concat(short, " · "), table.concat(long, " and "), rank, honor
end

-- "Captain Dirgehammer (Stormwind City)"
function ns.VendorText(npcID)
	local v = ns.PvPVendors and ns.PvPVendors[npcID]
	if not v then return nil end
	local zone = v[3] and ns.MapName(v[3])
	return zone and (v[1] .. " (" .. zone .. ")") or v[1]
end

-- A vendor as a quest giver, for the map pin: { "npc", name, uiMapID, x, y }
function ns.VendorGiver(npcID)
	local v = ns.PvPVendors and ns.PvPVendors[npcID]
	if not v then return nil end
	return { "npc", v[1], v[3], v[4], v[5] }
end

-- One PvP source of an item: a short label for an item row ("Honored · WSG"), a sentence for its
-- tooltip, and a left and right line for item tooltips
function ns.PvPDescribe(s, itemID)
	local e, sec = s.entry, s.section
	local short, long, rank, honor = ns.PvPPrice(itemID)
	if e.kind == "rep" then
		local standing = ns.STANDINGS[sec.standing] or ""
		local faction = e.factions[sec.side] and e.factions[sec.side][2] or e.name
		local vendor = ns.VendorText(sec.vendor) or "the quartermaster"
		return standing .. " · " .. e.key,
			"Sold by " .. vendor .. " at " .. standing .. " with " .. faction .. (long and long ~= "" and (" for " .. long) or "") .. ".",
			"PvP: " .. faction, standing
	elseif e.kind == "upgrade" then
		local up = ns.PvPUpgrade and ns.PvPUpgrade[itemID]
		local blue, seal = up and up[1], up and up[2]
		local _, sealLong, sealRank = ns.PvPPrice(seal or 0)
		local sealName = seal and ns.Items[seal] and ns.Items[seal][1] or "a Premier Emboldened Seal"
		local blueName = blue and ns.Items[blue] and ns.Items[blue][1] or "its blue piece"
		local r = sealRank and sealRank > 0 and sealRank or nil
		return (r and ("Rank " .. r .. " upgrade") or "Seal upgrade"),
			"Made from " .. blueName .. " and a " .. sealName .. (sealLong and (" (" .. sealLong .. ")") or "") ..
			(r and (", which needs " .. ns.RankText(r, sec.side)) or "") .. ", from " .. (ns.VendorText(sec.vendor) or "the honor vendor") .. ".",
			"PvP: Premier Seal upgrade", r and ("Rank " .. r) or ""
	end
	local vendor = sec.vendor or (sec.vendors and sec.vendors[1])
	local vendorText = ns.VendorText(vendor) or "the honor vendor"
	local needs = rank and rank > 0 and (" Needs " .. ns.RankText(rank, sec.side) .. ".") or ""
	local label = short or ""
	if rank and rank > 0 then label = "Rank " .. rank .. (honor and honor > 0 and (" · " .. Thousands(honor) .. " Honor") or "") end
	return label, "Sold by " .. vendorText .. (long and long ~= "" and (" for " .. long) or "") .. "." .. needs,
		"PvP: " .. ((ns.PvPVendors[vendor] or {})[1] or "honor vendor"), short or ""
end

-- Your rank in a skill line (Blacksmithing is 164), or 0
function ns.SkillRank(skillID)
	local s = C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID and C_SkillInfo.GetSkillLineInfoByID(skillID)
	return (s and Plain(s.rank)) or 0
end

-- An earlier-quest choice is met when its quest is done (all of them, for a list), or, for a
-- negative id, when that quest is in your log
local function Met(alt)
	if type(alt) == "table" then
		for _, id in ipairs(alt) do
			if not Done(id) then return false end
		end
		return true
	end
	if alt < 0 then return InLog(-alt) end
	return Done(alt)
end

local function PrevMet(info)
	if not (info and info.prev) or #info.prev == 0 then return true end
	for _, alt in ipairs(info.prev) do
		if Met(alt) then return true end
	end
	return false
end

-- A quest that has to be in your log for this one, turned in without it: this one is gone
local function Missed(info)
	for _, alt in ipairs(info.prev) do
		if type(alt) ~= "number" or alt > 0 or not Done(-alt) then return false end
	end
	return true
end

-- The quest of a group you took, which rules this one out
local function TakenInstead(info)
	for _, other in ipairs(info and info.group or {}) do
		if Done(other) or InLog(other) then return other end
	end
end

-- How a quest stands for you, and a detail:
--   "done"    turned in                     "active"  in your log (detail: ready to turn in)
--   "ready"   you can pick it up now        "level"   you're too low
--   "locked"  earlier quests come first     "closed"  gone for you (detail: the quest you took instead)
--   "rep"     needs more reputation (detail: { factionID, reputation })
--   "skill"   needs a profession skill (detail: { skillLineID, rank })
--   "special" needs something more the addon can't check (a buff, an item)
--   "other"   not for your faction, race or class
-- `q` is the dungeon's quest entry (its level is Forever's). A quest without an id (one only
-- wowtbc.gg lists) has no status.
local Status
function ns.QuestStatus(id, q)
	if not id then return nil end
	local c = Fresh()
	local known = c.status[id]
	if known and (q == nil or known.q == q) then return known[1], known[2] end
	local status, detail = Status(id, q)
	c.status[id] = { status, detail, q = q }
	return status, detail
end

Status = function(id, q)
	local info = ns.QuestInfo and ns.QuestInfo[id]
	if Done(id) then return "done" end
	if InLog(id) then
		return "active", C_QuestLog.IsComplete ~= nil and C_QuestLog.IsComplete(id) == true
	end
	if q and not ns.QuestForPlayer(q) then return "other" end
	if not ForMe(info) then return "other" end
	local other = TakenInstead(info)
	if other then return "closed", other end
	if info and info.crumb then
		-- a lead-in only while the quest it leads to is still to take
		local target = ns.QuestStatus(info.crumb)
		if target == "done" or target == "active" or target == "closed" or target == "other" then return "closed", info.crumb end
		if target == "locked" then return "locked" end
	end
	if not PrevMet(info) then
		if Missed(info) then return "closed" end
		return "locked"
	end
	for _, lead in ipairs(info and info.lead or {}) do
		-- with one of its lead-ins in your log, turn that in first
		if InLog(lead) then return "locked", lead end
	end
	local req = (q and q.req) or (info and info.req)
	if req and (UnitLevel("player") or 1) < req then return "level" end
	if info and info.rep then
		local rep = ns.Reputation(info.rep[1])
		if (rep or 0) < info.rep[2] then return "rep", info.rep end
	end
	if info and info.repMax then
		local rep = ns.Reputation(info.repMax[1])
		if rep and rep >= info.repMax[2] then return "closed" end
	end
	if info and info.skill and ns.SkillRank(info.skill[1]) < info.skill[2] then return "skill", info.skill end
	if info and info.special then return "special" end
	return "ready"
end

local function Ids(alt)
	if type(alt) == "table" then return alt end
	return { math.abs(alt) }
end

-- Which of several earlier quests (any one will do) a chain follows: the one you did, the one in
-- your log, one you can take now, one you could take later, and only then the first listed
local PICK = { ready = 1, active = 1, level = 2, rep = 2, skill = 2, special = 2, locked = 3 }
local function PickPrev(info)
	local best, bestRank
	for _, alt in ipairs(info.prev) do
		if Met(alt) then return Ids(alt) end
		local rank = 0
		for _, id in ipairs(Ids(alt)) do
			local status = ns.QuestStatus(id)
			if status == "active" then rank = math.max(rank, 0)
			elseif status == "done" then rank = math.max(rank, 0)
			else rank = math.max(rank, PICK[status] or 4) end
		end
		if not bestRank or rank < bestRank then best, bestRank = alt, rank end
	end
	return Ids(best or info.prev[1])
end

-- The quests that come before one, earliest first, each once
function ns.QuestChain(id)
	local c = Fresh()
	if c.chain[id] then return c.chain[id] end
	local out, seen = {}, { [id] = true }
	local function Walk(qid, depth)
		local info = ns.QuestInfo and ns.QuestInfo[qid]
		if not (info and info.prev) or #info.prev == 0 or depth > 40 then return end
		for _, need in ipairs(PickPrev(info)) do
			if not seen[need] then
				seen[need] = true
				Walk(need, depth + 1)
				out[#out + 1] = need
			end
		end
	end
	Walk(id, 0)
	c.chain[id] = out
	return out
end

-- What you can do now toward a quest: the earliest quests of its chain (or the quest itself) you
-- can pick up or have in your log, as { id, status } pairs
function ns.QuestNextSteps(id, q)
	local steps = {}
	for i, step in ipairs(ns.QuestChain(id)) do steps[i] = step end
	steps[#steps + 1] = id
	local out = {}
	for i, step in ipairs(steps) do
		local status, complete = ns.QuestStatus(step, i == #steps and q or nil)
		if status == "ready" or status == "active" then
			out[#out + 1] = { id = step, status = status, complete = complete }
		elseif status == "locked" and type(complete) == "number" then
			-- its optional lead-in is in your log: turning that in is the step
			local leadStatus, leadComplete = ns.QuestStatus(complete)
			if leadStatus == "active" then
				out[#out + 1] = { id = complete, status = leadStatus, complete = leadComplete }
			end
		end
	end
	return out
end

-- Map, x and y of a quest giver ({ kind, name, uiMapID, x, y } in Data.lua), when known
local function Spot(giver)
	if giver and giver[3] and giver[4] and giver[5] then return giver[3], giver[4], giver[5] end
end
ns.QuestGiverSpot = Spot

-- Zone names from the client, so they're in your language
function ns.MapName(mapID)
	local info = mapID and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
	return info and info.name ~= "" and info.name or nil
end

-- "Gryan Stoutmantle, Westfall"; an item's name
function ns.QuestGiverText(giver)
	if not giver then return nil end
	local zone = giver[1] ~= "item" and ns.MapName(giver[3])
	return zone and (giver[2] .. ", " .. zone) or giver[2]
end

-- Puts the game's map pin (and its arrow in the world) on a quest giver, and TomTom's too
-- when it's installed. Returns false when it can't (no spot known, or a map that takes no pins).
function ns.PinQuestGiver(giver, questName)
	local mapID, x, y = Spot(giver)
	if not mapID then return false end
	local placed = false
	if C_Map and C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(mapID) and UiMapPoint then
		C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(mapID, x / 100, y / 100))
		if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
		placed = true
	end
	if TomTom and TomTom.AddWaypoint then
		TomTom:AddWaypoint(mapID, x / 100, y / 100, { title = giver[2], from = ns.name })
		placed = true
	end
	local where = (ns.MapName(mapID) or "") .. (" %.1f, %.1f"):format(x, y)
	if placed then
		if PlaySound and SOUNDKIT and SOUNDKIT.UI_MAP_WAYPOINT_CLICK_TO_PLACE then PlaySound(SOUNDKIT.UI_MAP_WAYPOINT_CLICK_TO_PLACE) end
		ns:Print("map pin on " .. giver[2] .. ", " .. where .. (questName and (" (" .. questName .. ")") or "") .. ".")
	else
		ns:Print(giver[2] .. " is at " .. where .. ". This map doesn't take pins.")
	end
	return placed
end

-- Returns the dungeon or raid the player is standing in, if it is one we know
function ns.CurrentDungeon()
	local name, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
	if instanceType ~= "party" and instanceType ~= "raid" then return end
	return ns.DungeonByMap[instanceID] or ns.DungeonByName[ns.Normalize(name)]
end

-- The wing you're in, in a dungeon with wing pages: the wing of the last of its bosses you targeted,
-- moused over or killed since you came in (Learn.lua tells it). The game names the dungeon, not the wing.
local wingHere
function ns.NoteWing(boss)
	local d = boss and boss.dungeon
	if d and d.pages and boss.wing and ns.CurrentDungeon() == d then wingHere = { dungeon = d, wing = boss.wing } end
end

function ns.WingHere(d)
	if wingHere and wingHere.dungeon == d and ns.CurrentDungeon() == d then return wingHere.wing end
end

-- any loading screen is a new visit
local entering = CreateFrame("Frame")
entering:RegisterEvent("PLAYER_ENTERING_WORLD")
entering:SetScript("OnEvent", function() wingHere = nil end)

----------------------------------------------------------------------
-- Saved variables
----------------------------------------------------------------------
local defaults = {
	minimap = { angle = 215, hide = false },
	learned = {},
	kills = {}, -- [instance key][boss key] = how many times you've killed it (Learn.lua)
	bossLevels = {}, -- [boss name] = level, for bosses Art.lua has no level for (Learn.lua)
	tooltip = true, -- "Drops from" lines on item tooltips
	-- Every character's wishlist, so alts see each other's: [Name-Realm] = { class, level,
	-- wishlist = { [itemID] = true }, owned = { [itemID] = true } (of those), updated }
	chars = {},
	sync = true, -- send your wishlist to your group, and show theirs (Group.lua)
}

-- Per character (SavedVariablesPerCharacter), since each character chases its own gear
local charDefaults = {
	wishlist = {}, -- [itemID] = { added = time() }
	-- The loot view filters: only gear this class can use, and no Classic-only loot
	filters = { myClass = false, hideClassic = false },
	-- The window's open tab and each tab's last page (ns.db keeps a working copy, see KeepPlace)
	place = {},
}

-- What the window reopens on: its tab, and the page last open on each tab
local PLACE_KEYS = { "mode", "lastDungeon", "lastRaid", "lastInstance", "lastSet", "lastPvP", "lastGear", "lastProfession" }

-- Each character keeps its own. A character's first login with this reads the account-wide ones
-- once, so it opens where it did before.
local function LoadPlace()
	local place = ns.char.place
	if not place.seeded then
		for _, k in ipairs(PLACE_KEYS) do
			if place[k] == nil then place[k] = ns.db[k] end
		end
		place.seeded = true
	end
	for _, k in ipairs(PLACE_KEYS) do ns.db[k] = place[k] end
end

-- The tabs write where they are to ns.db as before; this copies it to the character's own
function ns.KeepPlace()
	local place = ns.char and ns.char.place
	if not place then return end
	for _, k in ipairs(PLACE_KEYS) do place[k] = ns.db[k] end
end

local function ApplyDefaults(db, def)
	for k, v in pairs(def) do
		if type(v) == "table" then
			if type(db[k]) ~= "table" then db[k] = {} end
			ApplyDefaults(db[k], v)
		elseif db[k] == nil then
			db[k] = v
		end
	end
end

----------------------------------------------------------------------
-- Wishlist: gear this character wants, added by right-clicking any item or recipe
----------------------------------------------------------------------
local Wishlist = {}
ns.Wishlist = Wishlist

function Wishlist.Items()
	return ns.char and ns.char.wishlist or {}
end

function Wishlist.IsWanted(itemID)
	return itemID ~= nil and Wishlist.Items()[itemID] ~= nil
end

-- Adds or removes an item; returns true when it's now on the list
function Wishlist.Toggle(itemID)
	local items = Wishlist.Items()
	local wanted = not items[itemID]
	items[itemID] = wanted and { added = time() } or nil
	Wishlist.Mirror()
	if ns.Group then ns.Group.ListChanged() end
	return wanted
end

function Wishlist.Count()
	local n = 0
	for _ in pairs(Wishlist.Items()) do n = n + 1 end
	return n
end

-- In your bags, your bank (once you've opened it this session) or worn
function Wishlist.IsOwned(itemID)
	if ns.GetItemCount and (ns.GetItemCount(itemID, true) or 0) > 0 then return true end
	return ns.IsEquippedItem and ns.IsEquippedItem(itemID) and true or false
end

-- This character's key in ForeverLootDB.chars ("Name-Realm"), once the game says who you are
function ns.CharKey()
	if ns.charKey then return ns.charKey end
	local name = UnitName and Plain(UnitName("player"))
	local realm = GetRealmName and Plain(GetRealmName())
	if type(name) == "string" and name ~= "" then
		ns.charKey = name .. "-" .. (type(realm) == "string" and realm:gsub("%s", "") or "")
		ns.charName = name
	end
	return ns.charKey
end

-- Copies this character's wishlist (and which of it it owns) to the account-wide list
function Wishlist.Mirror()
	local key = ns.db and ns.CharKey()
	if not key then return end
	local me = ns.db.chars[key]
	if not me then
		me = {}
		ns.db.chars[key] = me
	end
	me.class = UnitClass and Plain(select(2, UnitClass("player"))) or me.class
	me.level = UnitLevel and Plain(UnitLevel("player")) or me.level
	me.wishlist, me.owned = {}, {}
	for itemID in pairs(Wishlist.Items()) do
		me.wishlist[itemID] = true
		if Wishlist.IsOwned(itemID) then me.owned[itemID] = true end
	end
	me.updated = time()
end

-- Your other characters, A to Z, as { key, name, class, level, wishlist, owned }; only the ones
-- with something on their wishlist
function Wishlist.Alts()
	local out, mine = {}, ns.CharKey()
	for key, c in pairs(ns.db and ns.db.chars or {}) do
		if key ~= mine and type(c.wishlist) == "table" and next(c.wishlist) then
			out[#out + 1] = { key = key, name = key:match("^([^-]+)") or key, class = c.class, level = c.level,
				wishlist = c.wishlist, owned = c.owned or {} }
		end
	end
	table.sort(out, function(a, b) return a.key < b.key end)
	return out
end

-- Your other characters that want an item: { { name, class, owned }, ... }
function Wishlist.AltsWanting(itemID)
	local out = {}
	for _, alt in ipairs(Wishlist.Alts()) do
		if alt.wishlist[itemID] then out[#out + 1] = { name = alt.name, class = alt.class, owned = alt.owned[itemID] } end
	end
	return out
end

-- A name in its class color, for tooltips and chat
function ns.ClassName(name, class)
	local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	if color and color.colorStr then return "|c" .. color.colorStr .. name .. "|r" end
	return name
end

----------------------------------------------------------------------
-- Minimap button
----------------------------------------------------------------------
local function UpdateMinimapPosition()
	local b = ns.minimapButton
	if not b then return end
	local angle = math.rad(ns.db.minimap.angle or 215)
	local radius = (Minimap:GetWidth() / 2) + 5
	b:ClearAllPoints()
	b:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function OnMinimapDragUpdate()
	local mx, my = Minimap:GetCenter()
	local px, py = GetCursorPosition()
	local scale = Minimap:GetEffectiveScale()
	px, py = px / scale, py / scale
	ns.db.minimap.angle = math.deg(math.atan2(py - my, px - mx)) % 360
	UpdateMinimapPosition()
end

local function CreateMinimapButton()
	if ns.minimapButton then return end
	local C = ns.COLORS
	local b = CreateFrame("Button", "ForeverLootMinimapButton", Minimap)
	b:SetSize(31, 31)
	b:SetFrameStrata("MEDIUM")
	b:SetFrameLevel(8)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:RegisterForDrag("LeftButton")
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

	local overlay = b:CreateTexture(nil, "OVERLAY")
	overlay:SetSize(53, 53)
	overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	overlay:SetPoint("TOPLEFT")

	local background = b:CreateTexture(nil, "BACKGROUND")
	background:SetSize(20, 20)
	background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	background:SetPoint("TOPLEFT", 7, -5)

	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetSize(17, 17)
	icon:SetTexture(ns.ICON)
	icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
	icon:SetPoint("TOPLEFT", 7, -6)

	b:SetScript("OnClick", function(self, button)
		if button == "RightButton" then
			ns:PrintHelp()
		else
			ns.UI:Toggle()
		end
	end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText(ns.name, C.white[1], C.white[2], C.white[3])
		GameTooltip:AddLine("Left-click: dungeon and raid loot, quests, sets, PvP gear, professions and your wishlist", C.gold[1], C.gold[2], C.gold[3], true)
		local wanted = ns.Wishlist.Count()
		GameTooltip:AddLine("Wishlist: " .. wanted .. (wanted == 1 and " item" or " items"), C.gold[1], C.gold[2], C.gold[3])
		GameTooltip:AddLine("Right-click: commands", C.gold[1], C.gold[2], C.gold[3])
		GameTooltip:AddLine("Drag: move this button", C.gold[1], C.gold[2], C.gold[3])
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	b:SetScript("OnDragStart", function(self)
		self:LockHighlight()
		self:SetScript("OnUpdate", OnMinimapDragUpdate)
	end)
	b:SetScript("OnDragStop", function(self)
		self:UnlockHighlight()
		self:SetScript("OnUpdate", nil)
	end)

	ns.minimapButton = b
	UpdateMinimapPosition()
	if ns.db.minimap.hide then b:Hide() end
end

----------------------------------------------------------------------
-- Slash commands
----------------------------------------------------------------------
function ns:PrintHelp()
	local C = ns.COLORS
	self:Print("commands")
	DEFAULT_CHAT_FRAME:AddMessage("  " .. ns.Colorize(C.white, "/fl") .. "  open or close the loot window")
	DEFAULT_CHAT_FRAME:AddMessage("  " .. ns.Colorize(C.white, "/fl you") .. ", " .. ns.Colorize(C.white, "/fl dungeons") .. ", " .. ns.Colorize(C.white, "/fl raids") .. ", " .. ns.Colorize(C.white, "/fl sets") .. ", " .. ns.Colorize(C.white, "/fl pvp") .. ", " .. ns.Colorize(C.white, "/fl professions") .. " or " .. ns.Colorize(C.white, "/fl wishlist") .. "  open that tab or list")
	DEFAULT_CHAT_FRAME:AddMessage("  " .. ns.Colorize(C.white, "/fl gloves") .. "  search the open tab for an item, slot, type, stat or material")
	DEFAULT_CHAT_FRAME:AddMessage("  " .. ns.Colorize(C.white, "/fl strat") .. "  open a dungeon or raid by name")
	DEFAULT_CHAT_FRAME:AddMessage("  " .. ns.Colorize(C.white, "/fl") .. " and a shift-clicked item  go to where it comes from")
	DEFAULT_CHAT_FRAME:AddMessage("  " .. ns.Colorize(C.white, "/fl tooltip") .. "  turn the \"drops from\" lines on item tooltips on or off")
	DEFAULT_CHAT_FRAME:AddMessage("  " .. ns.Colorize(C.white, "/fl minimap") .. "  show or hide the minimap button")
	DEFAULT_CHAT_FRAME:AddMessage("  " .. ns.Colorize(C.white, "/fl reset") .. "  reset window and button positions")
	DEFAULT_CHAT_FRAME:AddMessage("  " .. ns.Colorize(C.white, "/fl export") .. "  copy the kills and drops you've recorded, to share them")
	DEFAULT_CHAT_FRAME:AddMessage("  " .. ns.Colorize(C.white, "/fl sync") .. "  send your wishlist to your group again; " .. ns.Colorize(C.white, "/fl sync off") .. " keeps it private")
	DEFAULT_CHAT_FRAME:AddMessage("  " .. ns.Colorize(C.white, "/fl forget") .. "  clear the drops and kills recorded from your own loot")
end

SLASH_FOREVERLOOT1 = "/fl"
SLASH_FOREVERLOOT2 = "/foreverloot"
SlashCmdList.FOREVERLOOT = function(msg)
	msg = strtrim((msg or ""):lower())
	if msg == "" or msg == "show" or msg == "toggle" then
		ns.UI:Toggle()
	elseif msg == "minimap" then
		ns.db.minimap.hide = not ns.db.minimap.hide
		if ns.db.minimap.hide then
			ns.minimapButton:Hide()
			ns:Print("minimap button hidden. Type /fl minimap to bring it back.")
		else
			ns.minimapButton:Show()
		end
	elseif msg == "reset" then
		ns.db.window = nil
		ns.db.minimap.angle = defaults.minimap.angle
		UpdateMinimapPosition()
		ns.UI:ResetPosition()
		ns:Print("positions reset.")
	elseif msg == "forget" then
		wipe(ns.db.learned)
		wipe(ns.db.kills)
		ns.UI:Refresh()
		ns:Print("recorded drops and kills cleared.")
	elseif msg == "export" then
		ns.Learn.ShowExport()
	elseif msg == "sync" or msg == "sync on" then
		ns.db.sync = true
		ns.Group.Broadcast(true)
	elseif msg == "sync off" then
		ns.db.sync = false
		wipe(ns.Group.members)
		ns.UI:Refresh()
		ns:Print("group sync is off: your wishlist stays private, and the group's isn't shown. Type /fl sync on to turn it back on.")
	elseif msg == "you" or msg == "for you" or msg == "foryou" or msg == "home" or msg == "quests" or msg == "quest" then
		ns.UI:ShowMode("home")
	elseif msg == "instances" or msg == "instance" then
		ns.UI:ShowMode("instances")
	elseif msg == "gear" then
		ns.UI:ShowMode("gear")
	elseif msg == "dungeons" or msg == "dungeon" then
		ns.UI:ShowMode("dungeons")
	elseif msg == "raids" or msg == "raid" then
		ns.UI:ShowMode("raids")
	elseif msg == "sets" or msg == "set" then
		ns.UI:ShowMode("sets")
	elseif msg == "pvp" or msg == "honor" then
		ns.UI:ShowMode("pvp")
	elseif msg == "tooltip" or msg == "tooltips" then
		ns.db.tooltip = not ns.db.tooltip
		ns:Print(ns.db.tooltip and "item tooltips show where each item comes from." or
			"item tooltips no longer show where items come from. Type /fl tooltip to turn it back on.")
	elseif msg == "professions" or msg == "profession" or msg == "prof" or msg == "crafting" then
		ns.UI:ShowMode("professions")
	elseif msg == "wishlist" or msg == "wish" or msg == "list" then
		ns.UI:ShowMode("wishlist")
	elseif msg == "help" or msg == "?" then
		ns:PrintHelp()
	elseif msg:match("|hitem:(%d+)") then
		-- a linked item: where it comes from
		local itemID = tonumber(msg:match("|hitem:(%d+)"))
		if not ns.UI:Reveal(itemID) then ns:Print("no known source for that item.") end
	else
		-- a dungeon's or raid's name opens it; anything else is a search
		local d = ns.UI:InstanceNamed(msg)
		if d then ns.UI:OpenInstance(d) else ns.UI:Search(msg) end
	end
end

----------------------------------------------------------------------
-- Boot
----------------------------------------------------------------------
local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function(self, event, arg1)
	if event == "ADDON_LOADED" and arg1 == ADDON then
		ForeverLootDB = ForeverLootDB or {}
		ApplyDefaults(ForeverLootDB, defaults)
		ns.db = ForeverLootDB
		ForeverLootCharDB = ForeverLootCharDB or {}
		ApplyDefaults(ForeverLootCharDB, charDefaults)
		ns.char = ForeverLootCharDB
		LoadPlace()
		BuildIndexes()
		self:UnregisterEvent("ADDON_LOADED")
	elseif event == "PLAYER_LOGIN" then
		CreateMinimapButton()
		ns.Learn:Init()
		Wishlist.Mirror()
	end
end)
