local ADDON, ns = ...

-- Group sync: your wishlist goes to your party or raid as addon messages and theirs come back,
-- so item tooltips, the loot window and rolls say who in the group wants what. /fl sync sends
-- yours again. Nothing is sent outside a group.
--
-- Messages (prefix "ForeverLoot"):
--   W1:<class>:<part>/<parts>:<item ids in base 36, comma separated>   your wishlist
--   R1                                                                 send me yours
-- Sends wait out chat lockdown (an encounter, say) and go out once it lifts.

local Group = {}
ns.Group = Group

local PREFIX = "ForeverLoot"
local PER_MESSAGE = 40      -- item ids per message: 40 of up to 4 digits stay far under 255 bytes
local SEND_GAP = 0.6        -- seconds between our messages
local DEBOUNCE = 2          -- a burst of wishlist changes goes out as one update
local FORGET_AFTER = 6 * 3600

-- [name] = { class, items = { [itemID] = true }, time }, from the addon messages
Group.members = {}
local incoming = {}         -- [name] = the item set being put together from a multi-part message

----------------------------------------------------------------------
-- Encoding
----------------------------------------------------------------------
local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local function Base36(n)
	local s = ""
	repeat
		local d = n % 36
		s = DIGITS:sub(d + 1, d + 1) .. s
		n = math.floor(n / 36)
	until n == 0
	return s
end

-- The messages that carry a wishlist: always at least one, so an empty list clears it for the others
function Group.Encode(itemIDs, class)
	table.sort(itemIDs)
	local chunks = {}
	for i = 1, math.max(1, #itemIDs), PER_MESSAGE do
		local ids = {}
		for j = i, math.min(i + PER_MESSAGE - 1, #itemIDs) do ids[#ids + 1] = Base36(itemIDs[j]) end
		chunks[#chunks + 1] = table.concat(ids, ",")
	end
	for i, ids in ipairs(chunks) do
		chunks[i] = "W1:" .. (class or "") .. ":" .. i .. "/" .. #chunks .. ":" .. ids
	end
	return chunks
end

----------------------------------------------------------------------
-- Sending
----------------------------------------------------------------------
local function IsSecret(v) return issecretvalue ~= nil and issecretvalue(v) end

-- The group's addon channel, or nil when you're on your own
local function Channel()
	if not (IsInGroup and IsInGroup()) then return nil end
	local instance = LE_PARTY_CATEGORY_INSTANCE
	local home = LE_PARTY_CATEGORY_HOME
	if instance and home and IsInGroup(instance) and not IsInGroup(home) then return "INSTANCE_CHAT" end
	return (IsInRaid and IsInRaid()) and "RAID" or "PARTY"
end
Group.Channel = Channel

local function Lockdown()
	return C_ChatInfo ~= nil and C_ChatInfo.InChatMessagingLockdown ~= nil and C_ChatInfo.InChatMessagingLockdown() == true
end

-- Results worth trying again (Enum.SendAddonMessageResult): throttled, channel throttled, lockdown
local RETRY = { [3] = true, [8] = true, [11] = true }

local queue, sending = {}, false
local Pump

local function Later(seconds)
	if sending then return end
	sending = true
	C_Timer.After(seconds, function()
		sending = false
		Pump()
	end)
end

Pump = function()
	if sending or #queue == 0 then return end
	local channel = Channel()
	if not channel then
		wipe(queue)
		return
	end
	if Lockdown() then return Later(5) end
	local send = C_ChatInfo and C_ChatInfo.SendAddonMessage
	if not send then
		wipe(queue)
		return
	end
	local ok, result = pcall(send, PREFIX, queue[1], channel)
	if ok and RETRY[result] then return Later(5) end
	table.remove(queue, 1)
	if #queue > 0 then Later(SEND_GAP) end
end

local function Queue(messages)
	for _, m in ipairs(messages) do queue[#queue + 1] = m end
	Pump()
end

local function MyClass()
	local class = UnitClass and select(2, UnitClass("player"))
	return type(class) == "string" and not IsSecret(class) and class or nil
end

-- Sends your wishlist to the group. With `say`, a chat line says so (for /fl sync).
function Group.Broadcast(say)
	if not (ns.db and ns.db.sync) then
		if say then ns:Print("group sync is off. Type /fl sync on to turn it on.") end
		return
	end
	if not Channel() then
		if say then ns:Print("you're not in a group, so there's no one to send your wishlist to.") end
		return
	end
	local ids = {}
	for itemID in pairs(ns.Wishlist.Items()) do ids[#ids + 1] = itemID end
	-- a newer list replaces one still waiting to go out
	for i = #queue, 1, -1 do
		if queue[i]:sub(1, 3) == "W1:" then table.remove(queue, i) end
	end
	Queue(Group.Encode(ids, MyClass()))
	if say then ns:Print("sent your wishlist (" .. #ids .. (#ids == 1 and " item" or " items") .. ") to your group.") end
end

local pendingBroadcast = false
local function SoonBroadcast()
	if pendingBroadcast then return end
	pendingBroadcast = true
	C_Timer.After(DEBOUNCE, function()
		pendingBroadcast = false
		Group.Broadcast()
	end)
end

-- Your wishlist changed: tell the group, once the changes settle
function Group.ListChanged()
	if Channel() then SoonBroadcast() end
end

----------------------------------------------------------------------
-- Receiving
----------------------------------------------------------------------
local function Short(name)
	if Ambiguate then return Ambiguate(name, "none") end
	return (name:match("^([^-]+)")) or name
end

function Group.OnMessage(prefix, text, channel, sender)
	if IsSecret(prefix) or IsSecret(text) or IsSecret(sender) then return end
	if prefix ~= PREFIX or type(text) ~= "string" or type(sender) ~= "string" then return end
	if not (ns.db and ns.db.sync) then return end
	local name = Short(sender)
	if name == ns.charName or sender == ns.CharKey() then return end
	if text == "R1" then
		SoonBroadcast()
		return
	end
	local class, part, parts, ids = text:match("^W1:(%u*):(%d+)/(%d+):([%w,]*)$")
	part, parts = tonumber(part), tonumber(parts)
	if not (part and parts) or part < 1 or part > parts then return end
	if part == 1 then incoming[name] = {} end
	local set = incoming[name]
	if not set then return end -- missed the first part; the next full list will do
	for id in ids:gmatch("[^,]+") do
		local itemID = tonumber(id, 36)
		if itemID then set[itemID] = true end
	end
	if part == parts then
		incoming[name] = nil
		Group.members[name] = { class = class ~= "" and class or nil, items = set, time = time() }
		if ns.UI and ns.UI.Refresh then ns.UI:Refresh() end
	end
end

-- Who in your group wants an item, A to Z: { { name, class }, ... }
function Group.WantedBy(itemID)
	local out = {}
	if not itemID then return out end
	local now = time()
	for name, m in pairs(Group.members) do
		if m.items[itemID] and now - m.time < FORGET_AFTER then out[#out + 1] = { name = name, class = m.class } end
	end
	table.sort(out, function(a, b) return a.name < b.name end)
	return out
end

-- "Alice, Bob" in class colors
function Group.Names(list)
	local names = {}
	for i, w in ipairs(list) do names[i] = ns.ClassName(w.name, w.class) end
	return table.concat(names, ", ")
end

-- The names of the people in your group, or nil when the game keeps them from us
local function Roster()
	local names = {}
	local raid = IsInRaid and IsInRaid()
	local count = GetNumGroupMembers and GetNumGroupMembers() or 0
	if IsSecret(count) then return nil end
	for i = 1, count do
		local unit = raid and ("raid" .. i) or (i == 1 and "player" or ("party" .. (i - 1)))
		local name, realm = UnitName(unit)
		if name == nil then
			-- a slot the client hasn't filled in yet
		elseif IsSecret(name) or IsSecret(realm) then
			return nil
		else
			-- someone from another realm is "Name-Realm" in their messages too
			if type(realm) == "string" and realm ~= "" then name = name .. "-" .. realm:gsub("[%s%-]", "") end
			names[name] = true
		end
	end
	return names
end

-- Joining a group asks everyone for theirs and sends yours; people who left are forgotten
local wasInGroup = false
function Group.OnRosterChanged()
	local channel = Channel()
	if not channel then
		wipe(Group.members)
		wipe(incoming)
		wipe(queue)
		wasInGroup = false
		return
	end
	if not wasInGroup then
		wasInGroup = true
		if ns.db and ns.db.sync then
			Queue({ "R1" })
			SoonBroadcast()
		end
	end
	local roster = Roster()
	if roster then
		for name in pairs(Group.members) do
			if not roster[name] then Group.members[name] = nil end
		end
	end
end

----------------------------------------------------------------------
-- At the loot window and rolls: who wants it
----------------------------------------------------------------------
local noted = {}

local function NoteWanted(link, what)
	if not link or IsSecret(link) then return end
	local itemID = tonumber(link:match("item:(%d+)"))
	local wanted = Group.WantedBy(itemID)
	if #wanted == 0 then return end
	local now = GetTime()
	if noted[link .. what] and now - noted[link .. what] < 60 then return end
	noted[link .. what] = now
	ns:Print(link .. " " .. what .. ". On the wishlist of " .. Group.Names(wanted) .. ".")
end

function Group.OnLootOpened()
	if not Channel() then return end
	for slot = 1, GetNumLootItems() do NoteWanted(GetLootSlotLink(slot), "is in the loot") end
end

function Group.OnRoll(rollID)
	NoteWanted(GetLootRollItemLink and GetLootRollItemLink(rollID), "is up for a roll")
end

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, ...)
	if event == "PLAYER_LOGIN" then
		ns.CharKey()
		if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(PREFIX) end
		for _, e in ipairs({ "CHAT_MSG_ADDON", "GROUP_ROSTER_UPDATE", "LOOT_OPENED", "START_LOOT_ROLL",
			"PLAYER_REGEN_ENABLED", "ENCOUNTER_END", "ADDON_RESTRICTION_STATE_CHANGED" }) do
			pcall(self.RegisterEvent, self, e)
		end
		Group.OnRosterChanged()
	elseif event == "CHAT_MSG_ADDON" then
		Group.OnMessage(...)
	elseif event == "GROUP_ROSTER_UPDATE" then
		Group.OnRosterChanged()
	elseif event == "LOOT_OPENED" then
		Group.OnLootOpened()
	elseif event == "START_LOOT_ROLL" then
		Group.OnRoll(...)
	else
		-- out of combat, past an encounter, or restrictions lifted: send what waited
		Pump()
	end
end)
