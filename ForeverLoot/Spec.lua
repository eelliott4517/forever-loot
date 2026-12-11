local ADDON, ns = ...

-- Upgrade awareness: the stats on an item, which specs want them, the armor a class wears at a
-- level, what you wear in an item's slot, and Pawn's upgrade arrow when Pawn is installed.
-- The spec is picked per character in the dropdown beside "My class"; nothing is guessed from
-- talents.

local Spec = {}
ns.Spec = Spec

----------------------------------------------------------------------
-- Stats, read from the item's bundled tooltip lines (every item in Data.lua has them)
----------------------------------------------------------------------
-- Core stats ("+12 Strength") only decide when an item has none of the equip stats below: a
-- robe with Intellect, Spirit and +healing is a healer's robe, whatever its Intellect says.
local CORE = {
	{ "^%+%d+ Strength", "str" }, { "^%+%d+ Agility", "agi" },
	{ "^%+%d+ Intellect", "int" }, { "^%+%d+ Spirit", "spi" },
}
-- Equip stats, first match wins (so the healing-and-some-damage line is healing, not damage)
local EQUIP = {
	{ "^%+%d+ Ranged Attack Power", "rap" },
	{ "^%+%d+ Block Value", "block" },
	{ "healing done by up to %d+ and damage done", "heal" },
	{ "damage and healing done by magical spells", "sp" },
	{ "spell damage and healing", "sp" },
	{ "[Ss]pell power", "sp" },
	{ "healing done by", "heal" },
	{ "damage done by magical spells", "spdmg" },
	{ "damage done by Arcane spells", "arcane" }, { "damage done by Fire spells", "fire" },
	{ "damage done by Frost spells", "frost" }, { "damage done by Holy spells", "holy" },
	{ "damage done by Nature spells", "nature" }, { "damage done by Shadow spells", "shadow" },
	{ "mana per %d+ sec", "mp5" },
	{ "critical strike with spells", "scrit" }, { "spell critical", "scrit" },
	{ "hit with spells", "shit" }, { "spell hit", "shit" },
	{ "Your spells pierce", "spen" }, { "magical resistances of your spell targets", "spen" },
	{ "Attack Power in Cat", "feral" }, { "Increased Feral Combat", "feral" },
	{ "Equip: %+%d+ ranged Attack Power", "rap" }, { "ranged attack speed", "rap" },
	{ "Equip: %+%d+ Attack Power%.", "ap" }, { "Increases attack power by", "ap" },
	{ "critical strike", "crit" },
	{ "hit with ranged weapons", "hit" }, { "chance to hit", "hit" }, { "hit rating", "hit" },
	{ "Dodged or Parried", "hit" }, { "expertise", "hit" },
	{ "%+%d+ Weapon Damage", "wdmg" },
	{ "Increased Defense", "def" }, { "[Dd]efense rating", "def" },
	{ "[Dd]odge", "dodge" }, { "[Pp]arry", "parry" }, { "[Bb]lock", "block" },
	{ "Increased Axes", "wskill" }, { "Increased Swords", "wskill" }, { "Increased Maces", "wskill" },
	{ "Increased Daggers", "wskill" }, { "Increased Bows", "wskill" }, { "Increased Guns", "wskill" },
	{ "Increased Crossbows", "wskill" }, { "Increased Two%-handed", "wskill" }, { "Increased Fist", "wskill" },
	{ "Increased Polearms", "wskill" }, { "Increased Staves", "wskill" },
}

local statsCache = {}
local NONE = { core = {}, equip = {} }

-- { core = { str = true, ... }, equip = { heal = true, ... } } for an item; empty when it has
-- no bundled lines
function Spec.StatsOf(itemID)
	local known = statsCache[itemID]
	if known then return known end
	local entry = ns.Items and ns.Items[itemID]
	local lines = entry and entry[7]
	if not lines then return NONE end
	local out = { core = {}, equip = {} }
	for _, line in ipairs(lines) do
		local text = line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
		-- an Attack Power "against Undead" or spell damage "to Demons" doesn't make an item yours
		local found = text:find("Attack Power against") or text:find("when fighting") or text:find("to %a+ by magical")
			or text:find("against you")
		if not found then
			for _, p in ipairs(EQUIP) do
				if text:find(p[1]) then
					out.equip[p[2]] = true
					found = true
					break
				end
			end
		end
		if not found then
			for _, p in ipairs(CORE) do
				if text:find(p[1]) then out.core[p[2]] = true break end
			end
		end
	end
	statsCache[itemID] = out
	return out
end

----------------------------------------------------------------------
-- Specs, and the stats each one wants
----------------------------------------------------------------------
local PHYSICAL = "str agi ap crit hit wskill wdmg"
local TANK = "def dodge parry block"
local HEALER = "int spi heal sp mp5 scrit"
local CASTER = "int spi sp spdmg scrit shit spen"

-- In each class's talent tab order. `wants` is a list of stat keys.
local SPECS = {
	WARRIOR = { { "arms", "Arms", PHYSICAL }, { "fury", "Fury", PHYSICAL }, { "protection", "Protection", PHYSICAL .. " " .. TANK } },
	PALADIN = { { "holy", "Holy", HEALER .. " holy" }, { "protection", "Protection", TANK .. " str agi hit int sp spdmg holy" },
		{ "retribution", "Retribution", PHYSICAL } },
	HUNTER = { { "beastmastery", "Beast Mastery", "agi ap rap crit hit int wskill wdmg" },
		{ "marksmanship", "Marksmanship", "agi ap rap crit hit int wskill wdmg" },
		{ "survival", "Survival", "agi ap rap crit hit int wskill wdmg" } },
	ROGUE = { { "assassination", "Assassination", PHYSICAL }, { "combat", "Combat", PHYSICAL }, { "subtlety", "Subtlety", PHYSICAL } },
	PRIEST = { { "discipline", "Discipline", HEALER .. " holy" }, { "holy", "Holy", HEALER .. " holy" },
		{ "shadow", "Shadow", CASTER .. " shadow" } },
	SHAMAN = { { "elemental", "Elemental", CASTER .. " mp5 nature fire frost" }, { "enhancement", "Enhancement", PHYSICAL },
		{ "restoration", "Restoration", HEALER } },
	MAGE = { { "arcane", "Arcane", CASTER .. " arcane fire frost" }, { "fire", "Fire", CASTER .. " fire" },
		{ "frost", "Frost", CASTER .. " frost" } },
	WARLOCK = { { "affliction", "Affliction", CASTER .. " shadow fire" }, { "demonology", "Demonology", CASTER .. " shadow fire" },
		{ "destruction", "Destruction", CASTER .. " shadow fire" } },
	DRUID = { { "balance", "Balance", CASTER .. " mp5 nature arcane" },
		{ "feral", "Feral", "str agi ap crit hit feral wdmg def dodge" }, { "restoration", "Restoration", HEALER } },
}

local byClass = {}
for class, list in pairs(SPECS) do
	byClass[class] = {}
	for i, s in ipairs(list) do
		local wants = {}
		for key in s[3]:gmatch("%S+") do wants[key] = true end
		-- what makes it wear a lighter armor type: its wants, but Intellect and Spirit only for a
		-- spec that casts (a hunter's Intellect doesn't put it in a cloth belt)
		local lighter = {}
		for key in pairs(wants) do
			if (key ~= "int" and key ~= "spi") or wants.sp or wants.heal then lighter[key] = true end
		end
		local spec = { key = s[1], name = s[2], wants = wants, lighter = lighter, order = i }
		list[i] = spec
		byClass[class][spec.key] = spec
	end
end

-- A class's specs, in talent tab order (an empty list for a class we don't know)
function Spec.ForClass(class)
	return SPECS[class] or {}
end

-- The spec picked for this character, if it's one of its class's
function Spec.Current()
	local key = ns.char and ns.char.filters and ns.char.filters.spec
	local class = ns.UIKit and ns.UIKit.PlayerClass and ns.UIKit.PlayerClass()
	return key and class and byClass[class] and byClass[class][key] or nil
end

-- The stats that decide who an item is for: its equip stats when it has any, else its core stats
local function Deciding(itemID)
	local stats = Spec.StatsOf(itemID)
	return next(stats.equip) and stats.equip or stats.core
end

-- Whether an item's stats suit a spec. Its equip stats decide when it has any: one the spec
-- wants keeps it. Otherwise its core stats do. An item with neither (no stats, only Stamina,
-- armor or resistances) suits everyone.
function Spec.Fits(itemID, spec)
	if not spec then return true end
	local decide = Deciding(itemID)
	if not next(decide) then return true end
	for key in pairs(decide) do
		if spec.wants[key] then return true end
	end
	return false
end

-- What makes lighter armor someone's. Forever's tooltips say "chance to hit" and "critical
-- strike" for spells too, so on an item with a caster's stat those two don't count (a cloth belt
-- with Intellect and hit isn't a rogue's); elsewhere they do (Mask of the Unforgiven). Its equip
-- stats decide when any are left, else its core stats.
local SHARED = { crit = true, hit = true }
local CASTER = { int = true, spi = true, sp = true, heal = true, spdmg = true, arcane = true, fire = true, frost = true,
	holy = true, nature = true, shadow = true, mp5 = true, scrit = true, shit = true, spen = true }
local function MainStats(itemID)
	local stats, out, caster = Spec.StatsOf(itemID), {}, false
	for _, set in ipairs({ stats.equip, stats.core }) do
		for key in pairs(set) do
			if CASTER[key] then caster = true end
		end
	end
	for key in pairs(stats.equip) do
		if not (caster and SHARED[key]) then out[key] = true end
	end
	if next(out) then return out end
	return stats.core
end

-- Whether one of the specs would wear an item of a lighter armor type than its own for its
-- stats: Devilsaur's Attack Power for a warrior, not a cloth belt with Intellect. An item with no
-- stats at all is no one's pick here.
function Spec.Wanted(itemID, specs)
	for key in pairs(MainStats(itemID)) do
		for _, spec in ipairs(specs) do
			if spec.lighter[key] then return true end
		end
	end
	return false
end

----------------------------------------------------------------------
-- Levels and armor
----------------------------------------------------------------------
-- The armor a class wears, and for the four that switch at 40, what they wear before
local OWN_ARMOR = { ROGUE = "leather", DRUID = "leather", PRIEST = "cloth", MAGE = "cloth", WARLOCK = "cloth" }
local LATE_ARMOR = { WARRIOR = { "mail", "plate" }, PALADIN = { "mail", "plate" }, HUNTER = { "leather", "mail" }, SHAMAN = { "leather", "mail" } }

-- The armor type a class should wear at a level: plate for a level 40 warrior, mail before it
function Spec.ArmorAt(class, level)
	local late = LATE_ARMOR[class]
	if late then return (level or 1) >= 40 and late[2] or late[1] end
	return OWN_ARMOR[class]
end

-- The level an item needs: its bundled "Requires Level" line (false when it has none), or the
-- server's answer
local levelCache = {}
local function BundledLevel(itemID)
	local known = levelCache[itemID]
	if known == nil then
		known = false
		local entry = ns.Items and ns.Items[itemID]
		for _, line in ipairs(entry and entry[7] or {}) do
			local level = line:match("^Requires Level (%d+)")
			if level then
				known = tonumber(level)
				break
			end
		end
		levelCache[itemID] = known
	end
	return known
end

function Spec.RequiredLevel(itemID)
	local bundled = BundledLevel(itemID)
	if bundled then return bundled end
	local min = ns.GetItemInfo and select(5, ns.GetItemInfo(itemID))
	return type(min) == "number" and min or nil
end

local function PlayerLevel()
	local level = UnitLevel and UnitLevel("player")
	if type(level) ~= "number" or (issecretvalue and issecretvalue(level)) then return 1 end
	return level
end
Spec.PlayerLevel = PlayerLevel

local ARMOR_RANK = { cloth = 1, leather = 2, mail = 3, plate = 4 }

-- Whether a class should see armor of `kind`. The type it wears by the item's level (or yours,
-- if that's higher) always shows: a level 25 warrior sees the plate that needs 40. Heavier armor
-- never does. Lighter armor shows only when it needs level 40 or more and has a stat the picked
-- spec wants (any of the class's specs, with none picked): Devilsaur leather for a level 58 warrior, not the
-- mail he outgrew or a mail robe with Intellect.
function Spec.RightArmor(itemID, class, kind)
	local level = Spec.RequiredLevel(itemID) or 1
	local want = Spec.ArmorAt(class, math.max(PlayerLevel(), level))
	if want == nil or kind == want then return true end
	if (ARMOR_RANK[kind] or 0) > (ARMOR_RANK[want] or 0) or level < 40 then return false end
	local spec = Spec.Current()
	if spec and byClass[class] and byClass[class][spec.key] == spec then return Spec.Wanted(itemID, { spec }) end
	return Spec.Wanted(itemID, Spec.ForClass(class))
end

-- Whether a class has armor lighter than its own to show (cloth wearers don't)
function Spec.HasLighterArmor(class)
	local top = Spec.ArmorAt(class, 60)
	return top ~= nil and (ARMOR_RANK[top] or 0) > 1
end

----------------------------------------------------------------------
-- What you wear in an item's slot, for the compare lines
----------------------------------------------------------------------
-- Search slot keys (UI.lua's) -> inventory slot ids
local INVENTORY = {
	head = { 1 }, neck = { 2 }, shoulder = { 3 }, chest = { 5 }, waist = { 6 }, legs = { 7 }, feet = { 8 },
	wrist = { 9 }, hands = { 10 }, finger = { 11, 12 }, trinket = { 13, 14 }, back = { 15 },
	onehand = { 16, 17 }, twohand = { 16 }, offhand = { 17 }, shield = { 17 }, ranged = { 18 }, relic = { 18 },
}

-- The links of what you wear where an item would go (two for rings, trinkets and one-handers),
-- and whether it's an item you wear at all
function Spec.Worn(slot)
	local out = {}
	local ids = INVENTORY[slot]
	if not (ids and GetInventoryItemLink) then return out, false end
	for _, id in ipairs(ids) do
		local link = GetInventoryItemLink("player", id)
		if type(link) == "string" and not (issecretvalue and issecretvalue(link)) then out[#out + 1] = link end
	end
	return out, true
end

----------------------------------------------------------------------
-- Pawn
----------------------------------------------------------------------
-- Pawn's upgrade arrow for an item, when Pawn is installed and the item's data is in: true when
-- Pawn calls it an upgrade you can use now
function Spec.PawnUpgrade(link)
	local fn = PawnShouldItemLinkHaveUpgradeArrow
	if type(fn) ~= "function" or type(link) ~= "string" then return false end
	local ok, upgrade = pcall(fn, link, true)
	return ok and upgrade and true or false
end
