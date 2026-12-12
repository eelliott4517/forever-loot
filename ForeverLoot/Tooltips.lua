local ADDON, ns = ...
local C = ns.COLORS

-- Where an item comes from, on every item tooltip in the game: bags, chat links, the
-- auction house, loot windows. Which bosses drop it, which quest gives it, which
-- profession makes it, which PvP vendor sells it. /fl tooltip turns it off. The addon's own item rows are skipped:
-- they already say where their item comes from.

local MAX_LINES = 4
local KIND_ORDER = { boss = 1, quest = 2, trash = 3, unconfirmed = 4, craft = 5, pvp = 6 }

local function Pct(p)
	return (("%.1f"):format(p):gsub("%.0$", "")) .. "%"
end

-- { left, right } for one source
local function Describe(s, itemID)
	if s.kind == "pvp" then
		local _, _, left, right = ns.PvPDescribe(s, itemID)
		return left, right
	end
	local d = s.instance
	local wing = s.boss and s.boss.wing
	local where = d and (ns.WingName(d, wing) or (d.name .. (wing and (": " .. wing) or ""))) or ""
	if s.kind == "boss" then
		return s.boss.name, where .. (s.pct and ("  " .. Pct(s.pct)) or "")
	elseif s.kind == "trash" then
		return "Trash mobs", where
	elseif s.kind == "unconfirmed" then
		return "Boss not confirmed", where
	elseif s.kind == "quest" then
		return "Quest: " .. s.quest.name, where
	elseif s.kind == "craft" then
		local skill = s.recipe.skill and (" (" .. s.recipe.skill .. ")") or ""
		return "Made by " .. s.profession.name .. skill, ""
	end
end

-- The lines to add for an item, best sources first
function ns.TooltipLines(itemID)
	local sources = ns.SourcesOf(itemID)
	if #sources == 0 then return nil end
	-- Quests for the other faction, or another race or class, aren't a source for you, as on the Instances tab
	local sorted = {}
	for _, s in ipairs(sources) do
		if not (s.kind == "quest" and not ns.QuestOpenToMe(s.quest)) and not (s.kind == "pvp" and not ns.PvPForMe(s.section)) then
			sorted[#sorted + 1] = s
		end
	end
	if #sorted == 0 then return nil end
	table.sort(sorted, function(a, b)
		if a.kind ~= b.kind then return KIND_ORDER[a.kind] < KIND_ORDER[b.kind] end
		if (a.pct or 0) ~= (b.pct or 0) then return (a.pct or 0) > (b.pct or 0) end
		local la, lb = a.instance and a.instance.minLevel or 0, b.instance and b.instance.minLevel or 0
		return la < lb
	end)
	local lines, seen = {}, {}
	for _, s in ipairs(sorted) do
		local left, right = Describe(s, itemID)
		local key = left .. "\0" .. right
		if not seen[key] then
			seen[key] = true
			lines[#lines + 1] = { left, right }
		end
	end
	if #lines > MAX_LINES then
		local more = #lines - (MAX_LINES - 1)
		for i = #lines, MAX_LINES, -1 do lines[i] = nil end
		lines[MAX_LINES] = { "and " .. more .. " more places", "" }
	end
	return lines
end

local function IsSecret(v)
	return issecretvalue ~= nil and issecretvalue(v)
end

local function AddSources(tooltip, itemID)
	if not (ns.db and ns.db.tooltip) or not itemID or IsSecret(itemID) then return false end
	local owner = tooltip.GetOwner and tooltip:GetOwner()
	if owner and owner.isForeverLootItem then return false end
	-- Some tooltips report the same item twice; add the lines once
	if tooltip.foreverLootItem == itemID then return false end
	local lines = ns.TooltipLines(itemID) or {}
	local wanted = ns.WantedLines(itemID)
	if #lines == 0 and #wanted == 0 then return false end
	tooltip.foreverLootItem = itemID
	tooltip:AddLine(ns.name, C.gold[1], C.gold[2], C.gold[3])
	for _, l in ipairs(lines) do
		if l[2] ~= "" then
			tooltip:AddDoubleLine(l[1], l[2], C.white[1], C.white[2], C.white[3], C.silver[1], C.silver[2], C.silver[3])
		else
			tooltip:AddLine(l[1], C.white[1], C.white[2], C.white[3])
		end
	end
	for _, l in ipairs(wanted) do
		tooltip:AddDoubleLine(l[1], l[2], C.gold[1], C.gold[2], C.gold[3], C.white[1], C.white[2], C.white[3])
	end
	return true
end

-- "Wishlist: Phemick" for your alts and "Group: Alice, Bob" for your group, when they want it
function ns.WantedLines(itemID)
	local out = {}
	local alts = ns.Wishlist.AltsWanting(itemID)
	if #alts > 0 then
		local names = {}
		for i, a in ipairs(alts) do names[i] = ns.ClassName(a.name, a.class) .. (a.owned and " (has it)" or "") end
		out[#out + 1] = { "Your alts want it", table.concat(names, ", ") }
	end
	local group = ns.Group and ns.Group.WantedBy(itemID) or {}
	if #group > 0 then out[#out + 1] = { "Your group wants it", ns.Group.Names(group) } end
	return out
end

local function ItemIDFromLink(link)
	if not link or IsSecret(link) then return nil end
	return tonumber(link:match("item:(%d+)"))
end

local function Hook(tooltip)
	if not tooltip or tooltip.foreverLootHooked or not tooltip.HookScript then return end
	tooltip.foreverLootHooked = true
	pcall(tooltip.HookScript, tooltip, "OnTooltipCleared", function(self) self.foreverLootItem = nil end)
	-- Clients without TooltipDataProcessor tell us about items this way
	if not (TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall) then
		pcall(tooltip.HookScript, tooltip, "OnTooltipSetItem", function(self)
			local _, link = self:GetItem()
			if AddSources(self, ItemIDFromLink(link)) then self:Show() end
		end)
	end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function()
	Hook(GameTooltip)
	Hook(ItemRefTooltip)
	if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
		TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
			if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
			local itemID = data and data.id
			if IsSecret(itemID) then return end
			if not itemID and tooltip.GetItem then
				itemID = ItemIDFromLink(select(2, tooltip:GetItem()))
			end
			AddSources(tooltip, itemID)
		end)
	end
end)
