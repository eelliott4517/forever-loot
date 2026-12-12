local ADDON, ns = ...

-- Wowhead's Forever data is still filling in. When you loot a
-- boss, any rare-or-better item it drops is remembered under that boss so the
-- loot tables fill in as you play. Stored per account in ForeverLootDB.learned.
-- Each boss kill is counted too (ForeverLootDB.kills), so a drop reads "2 in 5 kills", and
-- /fl export hands both over as text for the addon's loot tables.
-- The levels of the bosses Forever added are learned too, in ForeverLootDB.bossLevels.

local Learn = {}
ns.Learn = Learn

local MIN_QUALITY = 3          -- rare (blue) and up; skips random greens and trade goods
local ENCOUNTER_WINDOW = 180   -- seconds after a boss kill that unknown loot is credited to it
local KILL_WINDOW = 300        -- an encounter's end and its corpses' loot count as one kill

local QUALITY_BY_HEX = {}
for q, hex in pairs(ns.QUALITY_HEX) do QUALITY_BY_HEX[hex] = q end

local seen = {}

local function NPCFromGUID(guid)
	-- Forever can hand out secret GUIDs, which can't be read; skip those
	if type(guid) ~= "string" or (issecretvalue and issecretvalue(guid)) then return end
	local unitType, _, _, _, _, npcID = strsplit("-", guid)
	if unitType == "Creature" or unitType == "Vehicle" then
		return tonumber(npcID)
	end
end

local function QualityOf(link)
	local quality = select(3, ns.GetItemInfo(link))
	if quality then return quality end
	-- the link itself: Forever's name the quality ("|cnIQ4:"), older clients' carry its color
	local named = tonumber(link:match("|cnIQ(%d+):"))
	if named then return named end
	local hex = link:match("|c%x%x(%x%x%x%x%x%x)")
	return hex and QUALITY_BY_HEX[hex:lower()]
end

-- Bucket keys: "npc:<id>" for a boss we know, "enc:<name>" for one we only know from the encounter
function Learn.KeysForBoss(boss)
	local keys = { "enc:" .. ns.Normalize(boss.name) }
	for _, npcID in ipairs(boss.npc or {}) do
		keys[#keys + 1] = "npc:" .. npcID
	end
	return keys
end

local function Record(dungeon, key, bossName, itemID)
	local byDungeon = ns.db.learned[dungeon.key]
	if not byDungeon then
		byDungeon = {}
		ns.db.learned[dungeon.key] = byDungeon
	end
	local bucket = byDungeon[key]
	if not bucket then
		bucket = { name = bossName, items = {} }
		byDungeon[key] = bucket
	end
	bucket.items[itemID] = (bucket.items[itemID] or 0) + 1
end

local function BossByName(dungeon, name)
	local wanted = ns.Normalize(name)
	for _, b in ipairs(dungeon.bosses) do
		if not b.trash and ns.Normalize(b.name) == wanted then return b end
	end
end

----------------------------------------------------------------------
-- Kills: one per boss per KILL_WINDOW, from the encounter ending or its corpse being looted
----------------------------------------------------------------------
local lastKill = {}      -- [dungeon key .. ":" .. boss key] = GetTime() of the last kill counted
local lootedCorpses = {} -- boss corpses already counted this session, by GUID

-- The key a boss's kills are stored under: its name, as ns.Normalize has it
function Learn.KillKey(name)
	return ns.Normalize(name)
end

local function CountKill(dungeon, name)
	local key = Learn.KillKey(name)
	local stamp = dungeon.key .. ":" .. key
	local now = GetTime()
	if lastKill[stamp] and now - lastKill[stamp] < KILL_WINDOW then return false end
	lastKill[stamp] = now
	local byDungeon = ns.db.kills[dungeon.key]
	if not byDungeon then
		byDungeon = {}
		ns.db.kills[dungeon.key] = byDungeon
	end
	byDungeon[key] = (byDungeon[key] or 0) + 1
	return true
end

-- How many times you've killed a boss (a boss entry from Data.lua, or a name)
function Learn.Kills(dungeon, boss)
	local byDungeon = dungeon and ns.db and ns.db.kills and ns.db.kills[dungeon.key]
	if not byDungeon then return 0 end
	return byDungeon[Learn.KillKey(type(boss) == "table" and boss.name or boss)] or 0
end

-- How many times you've looted an item from a boss, across its NPC ids and encounter name
function Learn.Looted(dungeon, boss, itemID)
	local byDungeon = dungeon and ns.db and ns.db.learned and ns.db.learned[dungeon.key]
	if not byDungeon then return 0 end
	local keys = type(boss) == "table" and Learn.KeysForBoss(boss) or { "enc:" .. ns.Normalize(boss) }
	local n = 0
	for _, key in ipairs(keys) do
		local bucket = byDungeon[key]
		n = n + (bucket and bucket.items[itemID] or 0)
	end
	return n
end

-- "2 in 5 kills (1 in 2.5)" for an item's tooltip, or nil before your first kill
function Learn.DropText(dungeon, boss, itemID)
	local kills = Learn.Kills(dungeon, boss)
	if kills == 0 then return nil end
	local seen = Learn.Looted(dungeon, boss, itemID)
	local plural = kills == 1 and " kill" or " kills"
	if seen == 0 then return "You haven't seen it drop in your " .. kills .. plural .. "." end
	local ratio = (("%.1f"):format(kills / seen):gsub("%.0$", ""))
	return "You've seen it drop " .. seen .. (seen == 1 and " time" or " times") .. " in " .. kills .. plural ..
		" (1 in " .. ratio .. ")."
end

-- The boss units the encounter engaged (ENCOUNTER_END's encounterUnitStatus): only loot from
-- one of them is credited to the encounter, so trash looted afterwards isn't
function Learn:OnEncounterEnd(_, encounterName, _, _, success, units)
	if success ~= 1 and success ~= true then return end
	if encounterName and issecretvalue and issecretvalue(encounterName) then return end
	local dungeon = ns.CurrentDungeon()
	if dungeon and encounterName then
		local creatures = {}
		for _, u in ipairs(type(units) == "table" and units or {}) do
			local id = type(u) == "table" and u.creatureID
			if type(id) == "number" and not (issecretvalue and issecretvalue(id)) then creatures[id] = true end
		end
		self.last = { name = encounterName, dungeon = dungeon, time = GetTime(), creatures = creatures }
		local named = BossByName(dungeon, encounterName)
		ns.NoteWing(named)
		if CountKill(dungeon, named and named.name or encounterName) then ns.UI:Refresh() end
	end
end

-- The corpse a loot window belongs to, without GetLootSourceInfo (Forever has none): the dead
-- boss you're targeting, or the one under the mouse when you right-clicked it
local function LootedUnitGUID(dungeon)
	local fallback
	for _, unit in ipairs({ "target", "mouseover" }) do
		local guid = UnitGUID(unit)
		local npcID = NPCFromGUID(guid)
		if npcID then
			local boss = ns.BossByNPC[npcID]
			if boss and boss.dungeon == dungeon then return guid end
			fallback = fallback or guid
		end
	end
	return fallback
end

function Learn:OnLootOpened()
	local dungeon = ns.CurrentDungeon()
	if not dungeon then return end
	local changed = false
	local corpse = LootedUnitGUID(dungeon)

	-- A boss corpse opened for the first time is a kill, unless its encounter already counted it
	local corpses = {}
	if GetLootSourceInfo then
		for slot = 1, GetNumLootItems() do
			local sources = { GetLootSourceInfo(slot) }
			for i = 1, #sources, 2 do corpses[#corpses + 1] = sources[i] end
		end
	end
	if #corpses == 0 then corpses[1] = corpse end
	for _, guid in ipairs(corpses) do
		local npcID = NPCFromGUID(guid)
		local boss = npcID and ns.BossByNPC[npcID]
		if boss and boss.dungeon == dungeon and not lootedCorpses[guid] then
			lootedCorpses[guid] = true
			if CountKill(dungeon, boss.name) then changed = true end
		end
	end

	for slot = 1, GetNumLootItems() do
		local link = GetLootSlotLink(slot)
		if link and issecretvalue and issecretvalue(link) then link = nil end
		local itemID = link and tonumber(link:match("item:(%d+)"))
		if itemID and (QualityOf(link) or 0) >= MIN_QUALITY then
			local sources = GetLootSourceInfo and { GetLootSourceInfo(slot) } or {}
			if #sources == 0 then sources = { corpse, 1 } end
			for i = 1, #sources, 2 do
				local guid = sources[i]
				local npcID = NPCFromGUID(guid)
				local dedupe = npcID and (guid .. ":" .. itemID)
				if npcID and not seen[dedupe] then
					seen[dedupe] = true
					local boss = ns.BossByNPC[npcID]
					if boss and boss.dungeon == dungeon then
						Record(dungeon, "npc:" .. npcID, boss.name, itemID)
						changed = true
					elseif self.last and self.last.dungeon == dungeon and GetTime() - self.last.time <= ENCOUNTER_WINDOW
						and self.last.creatures[npcID] then
						local named = BossByName(dungeon, self.last.name)
						Record(dungeon, "enc:" .. ns.Normalize(self.last.name), named and named.name or self.last.name, itemID)
						changed = true
					end
				end
			end
		end
	end

	if changed then ns.UI:Refresh() end
end

-- A boss's level for the badge on its portrait: Art.lua's, from the Classic database, or the one
-- learned here for a boss Forever added. A number, "low-high", or -1 for "??"; nil if unknown.
function ns.BossLevelOf(name)
	local known = ns.BossLevel and ns.BossLevel[name]
	if known then return known end
	return ns.db and ns.db.bossLevels and ns.db.bossLevels[name]
end

local function Plain(v)
	if v ~= nil and issecretvalue and issecretvalue(v) then return nil end
	return v
end

-- A boss Art.lua has no level for: its level the first time you target it or mouse over it, by its
-- NPC id, or by its name for a boss Data.lua has no id for
function Learn:OnUnit(unit)
	if not (UnitExists(unit) and not UnitIsPlayer(unit)) then return end
	local dungeon = ns.CurrentDungeon()
	if not dungeon then return end
	local npcID = NPCFromGUID(UnitGUID(unit))
	local boss = npcID and ns.BossByNPC[npcID]
	if not (boss and boss.dungeon == dungeon) then
		local name = Plain(UnitName(unit))
		boss = type(name) == "string" and BossByName(dungeon, name) or nil
	end
	ns.NoteWing(boss)
	if not boss or (ns.BossLevel and ns.BossLevel[boss.name]) then return end
	local level = Plain(UnitLevel(unit))
	if type(level) ~= "number" or level == 0 then return end
	if level < 0 then level = -1 end
	if ns.db.bossLevels[boss.name] ~= level then
		ns.db.bossLevels[boss.name] = level
		ns.UI:Refresh()
	end
end

function Learn:Init()
	local f = CreateFrame("Frame")
	f:RegisterEvent("LOOT_OPENED")
	f:RegisterEvent("PLAYER_TARGET_CHANGED")
	f:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
	-- Registering an event the client doesn't know throws, so don't let this one break login
	pcall(f.RegisterEvent, f, "ENCOUNTER_END")
	f:SetScript("OnEvent", function(_, event, ...)
		if event == "LOOT_OPENED" then
			Learn:OnLootOpened()
		elseif event == "PLAYER_TARGET_CHANGED" then
			Learn:OnUnit("target")
		elseif event == "UPDATE_MOUSEOVER_UNIT" then
			Learn:OnUnit("mouseover")
		else
			Learn:OnEncounterEnd(...)
		end
	end)
end

----------------------------------------------------------------------
-- /fl export: your kills and the drops you saw, as one line of text to paste into an issue on
-- the addon's GitHub, so its loot tables can learn from everyone's runs.
--   FL1;<addon version>;<date>;<instance>:<boss>=<kills>:<item>x<times>,<item>x<times>;...
-- Instance keys are Data.lua's, boss keys ns.Normalize'd names. Items are rare or better,
-- counted once per corpse.
----------------------------------------------------------------------
local function Version()
	local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
	local v = get and get(ADDON, "Version")
	return type(v) == "string" and v or "?"
end

-- The export text, how many bosses it covers and how many kills
function Learn.Export()
	local byInstance = {}
	local function Boss(instance, key)
		local bosses = byInstance[instance]
		if not bosses then
			bosses = {}
			byInstance[instance] = bosses
		end
		local b = bosses[key]
		if not b then
			b = { kills = 0, items = {} }
			bosses[key] = b
		end
		return b
	end
	for instance, kills in pairs(ns.db.kills or {}) do
		for key, n in pairs(kills) do Boss(instance, key).kills = n end
	end
	for instance, buckets in pairs(ns.db.learned or {}) do
		for bucketKey, bucket in pairs(buckets) do
			local npcID = tonumber(bucketKey:match("^npc:(%d+)$"))
			local boss = npcID and ns.BossByNPC[npcID]
			local key = Learn.KillKey(boss and boss.name or bucket.name or bucketKey:gsub("^enc:", ""))
			local b = Boss(instance, key)
			for itemID, n in pairs(bucket.items) do b.items[itemID] = (b.items[itemID] or 0) + n end
		end
	end

	local parts = { "FL1", Version(), date and date("%Y-%m-%d") or "" }
	local bossCount, killCount = 0, 0
	local instances = {}
	for instance in pairs(byInstance) do instances[#instances + 1] = instance end
	table.sort(instances)
	for _, instance in ipairs(instances) do
		local keys = {}
		for key in pairs(byInstance[instance]) do keys[#keys + 1] = key end
		table.sort(keys)
		for _, key in ipairs(keys) do
			local b = byInstance[instance][key]
			local items = {}
			for itemID in pairs(b.items) do items[#items + 1] = itemID end
			table.sort(items)
			for i, itemID in ipairs(items) do items[i] = itemID .. "x" .. b.items[itemID] end
			parts[#parts + 1] = instance .. ":" .. key .. "=" .. b.kills .. (#items > 0 and (":" .. table.concat(items, ",")) or "")
			bossCount, killCount = bossCount + 1, killCount + b.kills
		end
	end
	return table.concat(parts, ";"), bossCount, killCount
end

-- The game's popup with the text selected, ready to copy
local EXPORT_DIALOG = "FOREVERLOOT_EXPORT"

local function DialogEditBox(dialog)
	return (dialog.GetEditBox and dialog:GetEditBox()) or dialog.editBox or dialog.EditBox
end

if StaticPopupDialogs then
	StaticPopupDialogs[EXPORT_DIALOG] = {
		text = "Your recorded loot: %s.|n|nPress Ctrl+C (Cmd+C on a Mac) to copy it, then paste it into an issue at " ..
			"github.com/eelliott4517/forever-loot to help fill in the loot tables.",
		button1 = CLOSE or "Close",
		hasEditBox = 1,
		editBoxWidth = 350,
		OnShow = function(dialog, data)
			local box = DialogEditBox(dialog)
			if box and data then
				-- the shared edit box holds 255 letters by default; this text can be longer
				if box.GetMaxLetters then data.maxLetters = box:GetMaxLetters() end
				box:SetMaxLetters(0)
				box:SetText(data.text)
				box:HighlightText()
				box:SetFocus()
			end
		end,
		OnHide = function(dialog, data)
			local box = DialogEditBox(dialog)
			if box and data and data.maxLetters then box:SetMaxLetters(data.maxLetters) end
		end,
		EditBoxOnTextChanged = function(box, data)
			if data and box:GetText() ~= data.text then
				box:SetText(data.text)
				box:HighlightText()
			end
		end,
		EditBoxOnEnterPressed = function(box) box:GetParent():Hide() end,
		EditBoxOnEscapePressed = function(box) box:GetParent():Hide() end,
		timeout = 0,
		whileDead = 1,
		hideOnEscape = 1,
	}
end

function Learn.ShowExport()
	local text, bosses, kills = Learn.Export()
	if bosses == 0 then
		ns:Print("nothing recorded yet. Kill and loot dungeon or raid bosses, then try again.")
		return
	end
	local summary = bosses .. (bosses == 1 and " boss, " or " bosses, ") .. kills .. (kills == 1 and " kill" or " kills")
	Learn.lastExport = text
	if StaticPopup_Show and StaticPopupDialogs and StaticPopupDialogs[EXPORT_DIALOG] then
		StaticPopup_Show(EXPORT_DIALOG, summary, nil, { text = text })
	else
		ns:Print(summary .. ": " .. text)
	end
end
