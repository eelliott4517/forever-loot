local ADDON, ns = ...
local C = ns.COLORS

local UI = {}
ns.UI = UI

-- Building blocks the tab files share (Professions.lua uses them)
local K = {}
ns.UIKit = K

-- Each tab under the window is a mode with its own list, detail view and search. A tab can be
-- made of parts, other modes listed one after the other (Instances: the dungeons, then the raids);
-- a part has no tab of its own, and opening it (a jump, /fl raids) opens its tab. The dungeon and
-- raid parts and the Instances tab are at the bottom of this file; ForYou.lua, Sets.lua, PvP.lua
-- (the Gear tab), Professions.lua and Wishlist.lua add the others.
UI.modes, UI.modeOrder, UI.parentOf = {}, {}, {}
-- The tabs' order, left to right (a tab not named here goes after them, in the order it's added)
UI.TAB_ORDER = { "home", "instances", "gear", "professions", "wishlist" }
local function TabRank(key)
	for i, k in ipairs(UI.TAB_ORDER) do
		if k == key then return i end
	end
	return #UI.TAB_ORDER + 1
end
function UI:RegisterMode(mode)
	self.modes[mode.key] = mode
	local at = #self.modeOrder + 1
	while at > 1 and TabRank(self.modeOrder[at - 1]) > TabRank(mode.key) do at = at - 1 end
	table.insert(self.modeOrder, at, mode.key)
end
function UI:RegisterPart(mode, tabKey)
	self.modes[mode.key] = mode
	self.parentOf[mode.key] = tabKey
end
-- What an older version's saved tab is now
local OLD_TABS = { dungeons = "home", raids = "home", quests = "home", sets = "gear", pvp = "gear" }

-- What the search box and the Slot / Type filters ask for. Both tabs share it;
-- `focus` narrows the results to one entry of the list (a dungeon or a profession).
UI.filter = { text = "" }
-- The entry each tab last had open
UI.selected = {}
-- Sections the player opened or closed (id -> true open, false closed). Search results, a set's
-- page and the wishlist start open; every other section (bosses, quests, wings, groups) starts
-- collapsed and opens on click. What's open or closed lasts the session; the search results'
-- groups keep their state as the search changes, until it's cleared.
UI.sections, UI.searchSections = {}, {}

-- The window looks like Rep Planner and Trainer Locator, which take theirs from Forever's character
-- window: the game's portrait frame over the character window's dark wood backdrop, the list on
-- the left and the open entry on the right, each between the character window's scroll lines.
-- Sections sit on the Reputation tab's list plate with their name in gold and a plus or minus;
-- the entries in them are white, with the Reputation tab's soft line under the mouse. The text
-- is the game's own fonts and colors.
local WIDTH, HEIGHT = 960, 640
local INSET_TOP, INSET_SIDE, INSET_BOTTOM = 21, 2, 2 -- the backdrop inside the portrait frame
local STRIP_H = 46 -- the controls along the top: the search box, the dropdowns, the checkboxes
local FOOTER_H = 14 -- under the bottom scroll line
local LIST_W = 300 -- the left pane
local LIST_ROW_H = 28 -- a plain row in the list; one with a picture or an icon is taller
local ART_ROW_H = 56
local ICON_ROW_H = 36
local HEADING_ROW_H = 30 -- a heading over a part of a list ("Raids")
local ART_W, ART_H = 84, 46 -- a dungeon's picture in the list
local HEADER_H = 72 -- the heading: its name and one line; a note under them makes it taller
local NOTE_HEADER_H = 98
local WING_H = 28
local BOSS_H = 44
local PORTRAIT_W, PORTRAIT_H = 76, 38 -- a boss's portrait (the journal's are 128 x 64)
local BOSS_TEXT_X = 86 -- where a boss's name starts, and its loot's icons
local ITEM_H = 28
local NOTE_H = 22
local SECTION_GAP = 6
local SEARCH_H = 20
local QUEST_H = 28
local SOURCE_W = 150
local PAINT_PAD = 60
local SCROLLBAR_W = 18
local STATUS_X = 6 -- where a quest's status mark sits
-- Every row's right-hand text ends at one edge; right of it are only the plus or minus and the map pins
local TEXT_RIGHT = -28
local RATE_W = 40 -- an item's drop rate
local WANTED_W = 120 -- the names of who else wants an item
local TYPE_W = 96 -- an item's type ("Leather Shoulder"), so the tags left of it line up; a longer one gets what it needs
local COUNT_W = 30 -- a search's match count, under a pictured list row's name
K.WING_H, K.ITEM_H, K.NOTE_H, K.SECTION_GAP = WING_H, ITEM_H, NOTE_H, SECTION_GAP
K.STATUS_X, K.TEXT_RIGHT = STATUS_X, TEXT_RIGHT

----------------------------------------------------------------------
-- Small widget helpers
----------------------------------------------------------------------
local function Tex(parent, layer, color, alpha)
	local t = parent:CreateTexture(nil, layer or "BACKGROUND")
	t:SetColorTexture(color[1], color[2], color[3], alpha or 1)
	return t
end

-- A texture from the game's atlases: the same pieces Blizzard's lists and headers use
local function Atlas(parent, layer, atlas, alpha)
	local t = parent:CreateTexture(nil, layer or "ARTWORK")
	t:SetAtlas(atlas)
	if alpha then t:SetAlpha(alpha) end
	return t
end

-- The game's font objects by name
local function Font(name)
	return _G[name] or GameFontHighlight
end

-- A line of text in one of the game's fonts, in that font's color (GameFontNormal gold,
-- GameFontHighlight white) until it's given another
local function Text(parent, font, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	fs:SetFontObject(type(font) == "string" and Font(font) or font)
	fs:SetJustifyH(justify or "LEFT")
	fs:SetWordWrap(false)
	return fs
end

local function SetTextColor(fs, color)
	fs:SetTextColor(color[1], color[2], color[3])
end

local function HexToRGB(hex)
	return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end

local function Count(n, word)
	return n .. " " .. word .. (n == 1 and "" or "s")
end

local function Money(copper)
	local parts = {}
	local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
	if g > 0 then parts[#parts + 1] = g .. "g" end
	if s > 0 then parts[#parts + 1] = s .. "s" end
	if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
	return table.concat(parts, " ")
end

-- A texture filling its frame with a flat color
local function Fill(parent, color, layer)
	local t = parent:CreateTexture(nil, layer or "BACKGROUND")
	t:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
	t:SetAllPoints()
	return t
end

-- An atlas icon at a size, tinted if given a color
local function Icon(parent, atlas, size, color, layer)
	local t = parent:CreateTexture(nil, layer or "ARTWORK")
	t:SetAtlas(atlas)
	t:SetSize(size, size)
	if color then t:SetVertexColor(color[1], color[2], color[3]) end
	return t
end

-- The character window's scroll line: the thin line above and below its lists
local function Divider(parent, layer)
	local t = parent:CreateTexture(nil, layer or "ARTWORK")
	t:SetAtlas("UI-Character-Info-ScrollLine-Long")
	t:SetHeight(8)
	return t
end

-- The standard red panel button
local function PanelButton(parent, label, width)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, 22)
	b:SetText(label)
	return b
end

-- A tooltip in the game's style: a white title, gold text under it
local function ShowHint(owner, title, line)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetText(title, C.white[1], C.white[2], C.white[3])
	if line then GameTooltip:AddLine(line, C.gold[1], C.gold[2], C.gold[3], true) end
	GameTooltip:Show()
end

-- The Reputation tab's line behind a row: soft white with rounded ends, in three pieces.
-- Returns the middle piece, with the ends as its .ends.
local function LineGlow(row, layer, alpha)
	local left = Atlas(row, layer, "charactercreate-customize-dropdown-linemouseover-side", alpha)
	left:SetWidth(6)
	left:SetPoint("TOPLEFT")
	left:SetPoint("BOTTOMLEFT")
	local right = Atlas(row, layer, "charactercreate-customize-dropdown-linemouseover-side", alpha)
	right:SetWidth(6)
	right:SetTexCoord(1, 0, 0, 1)
	right:SetPoint("TOPRIGHT")
	right:SetPoint("BOTTOMRIGHT")
	local middle = Atlas(row, layer, "charactercreate-customize-dropdown-linemouseover-middle", alpha)
	middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
	middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
	middle.ends = { left, right }
	return middle
end

-- A row under the mouse: the Reputation tab's hover line
local function RowHighlight(row)
	return LineGlow(row, "HIGHLIGHT", 0.1)
end

-- Difficulty colors for a level, as the quest log colors quests (and falls back to its
-- rules where the client doesn't expose them)
local DIFFICULTY = {
	impossible = { 1.00, 0.10, 0.10 }, verydifficult = { 1.00, 0.50, 0.25 }, difficult = { 1.00, 0.82, 0.00 },
	standard = { 0.25, 0.75, 0.25 }, trivial = { 0.50, 0.50, 0.50 },
}
-- How far below you a level can be before it's grey: the game's own range (Forever's nameplates
-- use C_QuestLog.GetTrivialRange; Classic clients have GetQuestGreenRange), else Classic's rule
local function GreenRange(level)
	local range = (C_QuestLog and C_QuestLog.GetTrivialRange and C_QuestLog.GetTrivialRange())
		or (GetQuestGreenRange and GetQuestGreenRange())
	if type(range) == "number" and not (issecretvalue and issecretvalue(range)) and range > 0 then return range end
	if level <= 5 then return 5 elseif level <= 39 then return math.floor(level / 10) + 5 end
	return math.floor(level / 5) + 1
end
local function DifficultyKey(level)
	local player = UnitLevel("player") or 1
	local diff = level - player
	if diff >= 5 then return "impossible"
	elseif diff >= 3 then return "verydifficult"
	elseif diff >= -2 then return "difficult"
	elseif -diff <= GreenRange(player) then return "standard" end
	return "trivial"
end
local function DifficultyColor(level)
	local key = DifficultyKey(level)
	local c = QuestDifficultyColors and QuestDifficultyColors[key]
	if c then return { c.r, c.g, c.b } end
	return DIFFICULTY[key]
end

K.Tex, K.Atlas, K.Font, K.Text, K.SetTextColor, K.HexToRGB = Tex, Atlas, Font, Text, SetTextColor, HexToRGB
K.Count, K.Money, K.ShowHint, K.PanelButton, K.RowHighlight = Count, Money, ShowHint, PanelButton, RowHighlight
K.Fill, K.Icon, K.Divider = Fill, Icon, Divider
K.DifficultyColor, K.DifficultyKey = DifficultyColor, DifficultyKey

-- A ScrollFrame with the game's minimal scroll bar (ScrollFrameTemplate wires the bar and the
-- mouse wheel); the bar sits just right of it
local function CreateScrollArea(parent, contentWidth)
	local sf = CreateFrame("ScrollFrame", nil, parent, "ScrollFrameTemplate")
	if sf.ScrollBar and sf.ScrollBar.SetHideIfUnscrollable then sf.ScrollBar:SetHideIfUnscrollable(true) end
	local content = CreateFrame("Frame", nil, sf)
	content:SetSize(contentWidth, 1)
	sf:SetScrollChild(content)
	sf.content = content

	function sf:SetContentHeight(h)
		content:SetHeight(math.max(h, 1))
		self:UpdateScrollChildRect()
		local range = self:GetVerticalScrollRange()
		if self:GetVerticalScroll() > range then self:SetVerticalScroll(range) end
	end

	-- Scrolls to an offset, kept inside the content
	function sf:ScrollTo(offset)
		self:SetVerticalScroll(math.max(0, math.min(offset, self:GetVerticalScrollRange())))
	end

	function sf:ScrollToTop()
		self:SetVerticalScroll(0)
	end

	sf:HookScript("OnVerticalScroll", function(self)
		if self.onScrolled then self:onScrolled() end
	end)
	return sf
end

----------------------------------------------------------------------
-- Item helpers
----------------------------------------------------------------------
local WEAPON_TYPES = {
	INVTYPE_WEAPON = "One-Hand", INVTYPE_2HWEAPON = "Two-Hand",
	INVTYPE_WEAPONMAINHAND = "Main Hand", INVTYPE_WEAPONOFFHAND = "Off Hand",
}

local function TypeTextFromClient(itemID)
	local _, itemType, subType, equipLoc = ns.GetItemInfoInstant(itemID)
	if not itemType then return "" end
	local slot = equipLoc and equipLoc ~= "" and _G[equipLoc]
	if WEAPON_TYPES[equipLoc] and subType then
		return subType
	elseif slot and subType and (subType == "Cloth" or subType == "Leather" or subType == "Mail" or subType == "Plate") then
		return subType .. " " .. slot
	end
	return slot or subType or itemType or ""
end

-- Items the server has answered "no data" for (Classic items Forever removed).
-- The client can still know the item id, but the server will never send its stats.
local noServerData = {}

function ns.MarkNoServerData(itemID)
	noServerData[itemID] = true
end

function ns.HasNoServerData(itemID)
	return noServerData[itemID] == true
end

-- Returns display info plus `live`: true when the server has sent real item data.
-- Classic items Forever removed never get live data, so they use the name, icon and
-- tooltip text bundled in Data.lua.
function ns.ItemDisplay(itemID)
	local entry = ns.Items[itemID]
	local classicOnly = entry and entry[4] == 2
	local name, link, quality
	if not noServerData[itemID] then
		name, link, quality = ns.GetItemInfo(itemID)
		if not name then ns.RequestItem(itemID) end
	end
	local live = name ~= nil
	local icon
	if live or not classicOnly then
		icon = (ns.GetItemIcon and ns.GetItemIcon(itemID)) or select(5, ns.GetItemInfoInstant(itemID))
	end
	icon = icon or (entry and entry[6])
	name = name or (entry and entry[1]) or ("Item #" .. itemID)
	quality = quality or (entry and entry[2]) or 1
	local typeText = (entry and entry[3]) or TypeTextFromClient(itemID)
	return name, quality, typeText, icon or "Interface\\Icons\\INV_Misc_QuestionMark", link, live
end

local function FormatPct(p)
	return (("%.1f"):format(p):gsub("%.0$", "")) .. "%"
end

-- Item flags from Data.lua: 1 new in Forever, 2 Classic only, 3 new with no confirmed boss.
-- A tag next to the item's name: a small word in its color.
local BADGES = {
	owned = { "Owned", C.blue },
	seen = { "Seen", C.blue },
	classic = { "Classic", C.grey },
}
K.BADGES = BADGES

-- The tag a row shows (or nil for none)
local function CreateBadge(row)
	local fs = Text(row, "GameFontHighlightSmall", "RIGHT")
	fs:Hide()
	return fs
end
local function SetBadge(fs, badge)
	if not badge then
		fs:Hide()
		return false
	end
	fs:SetText(badge[1])
	SetTextColor(fs, badge[2])
	fs:Show()
	return true
end
K.CreateBadge, K.SetBadge = CreateBadge, SetBadge

-- The tooltip line under any item that can go on the wishlist
function K.WishlistNote(itemID)
	if ns.Wishlist.IsWanted(itemID) then
		return { "On your wishlist. Right-click to take it off.", C.white }
	end
	return { "Right-click to add it to your wishlist.", C.green }
end

-- The item part of a row's tooltip: the game's own once the server has sent the item,
-- otherwise the lines bundled with the addon (the game's would sit on "Retrieving item
-- information", sometimes for good). Returns true when it used the bundled lines.
function K.ItemTooltip(itemID)
	local entry = ns.Items[itemID]
	local name, quality, _, _, _, live = ns.ItemDisplay(itemID)
	local bundled = not live and entry ~= nil and entry[7] ~= nil
	if not bundled then
		if GameTooltip.SetItemByID then
			GameTooltip:SetItemByID(itemID)
		else
			GameTooltip:SetHyperlink("item:" .. itemID)
		end
	else
		GameTooltip:AddLine(name, HexToRGB(ns.QUALITY_HEX[quality] or "ffffff"))
		for _, line in ipairs(entry[7]) do
			local left, right = line:match("^(.-)\t(.*)$")
			if left then
				GameTooltip:AddDoubleLine(left, right, 1, 1, 1, 1, 1, 1)
			else
				GameTooltip:AddLine(line, 1, 1, 1, true)
			end
		end
	end
	return bundled
end

-- A spaced block of { text, color } notes under a tooltip
function K.AddNotes(notes)
	if #notes == 0 then return end
	GameTooltip:AddLine(" ")
	for _, n in ipairs(notes) do GameTooltip:AddLine(n[1], n[2][1], n[2][2], n[2][3], true) end
end

-- Shift-click links an item, Ctrl-click previews it. Returns true when a modifier was held.
function K.ItemModifiedClick(itemID)
	if not IsModifierKeyDown() then return false end
	local name, _, _, _, link = ns.ItemDisplay(itemID)
	local entry = ns.Items[itemID]
	if link then
		HandleModifiedItemClick(link)
	elseif entry and entry[4] == 2 then
		ns:Print(name .. " isn't in Forever's game data, so it can't be linked.")
	elseif ns.HasNoServerData(itemID) then
		ns:Print("the server has no data for " .. name .. " yet, so it can't be linked.")
	else
		ns:Print("item data is still loading. Try again in a moment.")
	end
	return true
end

----------------------------------------------------------------------
-- Wowhead link dialog (WoW can't open a browser, so give a copyable URL). It's the
-- game's own popup with an edit box, like the ones for sharing a link or naming a set.
----------------------------------------------------------------------
local URL_DIALOG = "FOREVERLOOT_WOWHEAD_LINK"

local function DialogEditBox(dialog)
	return (dialog.GetEditBox and dialog:GetEditBox()) or dialog.editBox or dialog.EditBox
end

if StaticPopupDialogs then
	StaticPopupDialogs[URL_DIALOG] = {
		text = "%s|n|nPress Ctrl+C (Cmd+C on a Mac) to copy the link, then paste it into your browser.",
		button1 = CLOSE or "Close",
		hasEditBox = 1,
		editBoxWidth = 350,
		OnShow = function(dialog, data)
			local box = DialogEditBox(dialog)
			if box and data then
				box:SetText(data.url)
				box:HighlightText()
				box:SetFocus()
			end
		end,
		-- The link can't be edited away: typing puts it back
		EditBoxOnTextChanged = function(box, data)
			if data and box:GetText() ~= data.url then
				box:SetText(data.url)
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

function UI:ShowURL(title, url)
	self.lastURL = { title = title, url = url }
	if StaticPopup_Show and StaticPopupDialogs and StaticPopupDialogs[URL_DIALOG] then
		StaticPopup_Show(URL_DIALOG, title, nil, { url = url })
	else
		ns:Print(title .. ": " .. url)
	end
end

----------------------------------------------------------------------
-- Search box and the Slot / Type filter menus
----------------------------------------------------------------------
-- Menu entries. Each key matches what the search index works out for an item.
-- The Other group differs per tab: crafting makes consumables and trade goods.
local FILTER_MENUS = {
	slot = {
		label = "Slot", all = "All slots",
		{ "Armor", { "head", "Head" }, { "neck", "Neck" }, { "shoulder", "Shoulder" }, { "back", "Back" },
			{ "chest", "Chest" }, { "wrist", "Wrist" }, { "hands", "Hands" }, { "waist", "Waist" },
			{ "legs", "Legs" }, { "feet", "Feet" }, { "finger", "Finger" }, { "trinket", "Trinket" } },
		{ "Weapons", { "onehand", "One-Hand" }, { "twohand", "Two-Hand" }, { "ranged", "Ranged" },
			{ "offhand", "Off-hand" }, { "shield", "Shield" }, { "relic", "Relic" } },
		other = {
			home = { "Other", { "recipe", "Recipe" }, { "other", "Other" } },
			instances = { "Other", { "recipe", "Recipe" }, { "other", "Other" } },
			professions = { "Other", { "consumable", "Consumable" }, { "tradegoods", "Trade Goods" },
				{ "bag", "Bag" }, { "other", "Other" } },
		},
	},
	kind = {
		label = "Type", all = "All types",
		{ "Armor", { "cloth", "Cloth" }, { "leather", "Leather" }, { "mail", "Mail" }, { "plate", "Plate" } },
		{ "Weapons", { "axe", "Axe" }, { "bow", "Bow" }, { "crossbow", "Crossbow" }, { "dagger", "Dagger" },
			{ "fist", "Fist Weapon" }, { "gun", "Gun" }, { "mace", "Mace" }, { "polearm", "Polearm" },
			{ "staff", "Staff" }, { "sword", "Sword" }, { "thrown", "Thrown" }, { "wand", "Wand" } },
		other = {},
	},
}

-- The groups a menu shows in one tab
local function MenuGroups(which, modeKey)
	local menu, groups = FILTER_MENUS[which], {}
	for _, group in ipairs(menu) do groups[#groups + 1] = group end
	groups[#groups + 1] = menu.other[modeKey]
	return groups
end

local function MenuOffers(which, modeKey, key)
	for _, group in ipairs(MenuGroups(which, modeKey)) do
		for i = 2, #group do
			if group[i][1] == key then return true end
		end
	end
	return false
end

-- key -> display name, for the button labels and the results header
for _, menu in pairs(FILTER_MENUS) do
	menu.names = {}
	local groups = {}
	for _, group in ipairs(menu) do groups[#groups + 1] = group end
	for _, group in pairs(menu.other) do groups[#groups + 1] = group end
	for _, group in ipairs(groups) do
		for i = 2, #group do menu.names[group[i][1]] = group[i][2] end
	end
end

-- The game's search box: magnifier, grey hint text and the clear button
-- come with it
local function CreateSearchBox(parent)
	local eb = CreateFrame("EditBox", "ForeverLootSearchBox", parent, "SearchBoxTemplate")
	eb:SetHeight(SEARCH_H)
	eb:SetMaxLetters(60)
	-- Typing and the clear button both land here (the clear button sets the text to "")
	eb:HookScript("OnTextChanged", function(self)
		UI:SetSearchText(self:GetText())
	end)
	-- Enter opens every group of results
	eb:HookScript("OnEnterPressed", function()
		UI:OpenAllResults()
	end)
	return eb
end

-- A Slot or Type dropdown on Blizzard's menu system, with its choices grouped under titles
local function CreateDropdown(parent, which, width)
	local spec = FILTER_MENUS[which]
	local d = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
	d:SetWidth(width)
	d.which = which
	d:SetDefaultText(spec.all)
	local function IsSelected(key) return UI.filter[which] == key end
	local function SetSelected(key) UI:SetFilter(which, key, true) end
	d:SetupMenu(function(_, root)
		root:CreateRadio(spec.all, function() return UI.filter[which] == nil end, function() UI:SetFilter(which, nil, true) end)
		for _, group in ipairs(MenuGroups(which, UI.mode)) do
			root:CreateTitle(group[1])
			for i = 2, #group do root:CreateRadio(group[i][2], IsSelected, SetSelected, group[i][1]) end
		end
	end)
	-- "Slot: Hands" on the button once something is picked
	d:SetSelectionTranslator(function(selection)
		if selection.data == nil then return spec.all end
		return spec.label .. ": " .. (spec.names[selection.data] or selection.text or "")
	end)
	return d
end

-- A checkbox for the loot filters (My class, Hide Classic)
local function CreateToggle(parent, key, label)
	local b = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	b:SetSize(24, 24)
	b.key = key
	b.Text:SetText(label)
	b:SetScript("OnEnter", function(self)
		ShowHint(self, label, self.Hint and self.Hint())
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	b:SetScript("OnClick", function(self)
		if SOUNDKIT then
			PlaySound(self:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
		end
		UI:ClearSearchFocus()
		UI:ToggleFilter(self.key)
	end)
	return b
end

-- The spec dropdown beside the loot filters: "Any spec", or one of your class's. Picking a spec
-- turns My class on, since a spec only makes sense for your own class.
local function CreateSpecDropdown(parent, width)
	local d = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
	d:SetWidth(width)
	d:SetDefaultText("Any spec")
	d:SetupMenu(function(_, root)
		root:CreateRadio("Any spec", function() return K.Filters().spec == nil end, function() UI:SetSpec(nil) end)
		local specs = ns.Spec.ForClass((K.PlayerClass()))
		if #specs > 0 then root:CreateTitle("Your spec") end
		for _, spec in ipairs(specs) do
			root:CreateRadio(spec.name, function(key) return K.Filters().spec == key end, function(key) UI:SetSpec(key) end, spec.key)
		end
	end)
	d:HookScript("OnEnter", function(self)
		local spec = ns.Spec.Current()
		ShowHint(self, "Spec", (spec and ("Showing gear for " .. spec.name .. ". ") or "") ..
			"With a spec picked, My class also hides gear whose stats only other specs want: Strength plate " ..
			"for a Holy paladin, +healing robes for a Shadow priest. Gear with no stats, or only Stamina, " ..
			"armor and resistances, always shows.")
	end)
	d:HookScript("OnLeave", function() GameTooltip:Hide() end)
	return d
end

-- Closes a dropdown menu that's open (the menu system closes it anyway when the window hides)
function UI:CloseMenu()
	for _, d in pairs(self.filterButtons or {}) do
		if d.IsMenuOpen and d:IsMenuOpen() then d:CloseMenu() end
	end
	if self.specButton and self.specButton.IsMenuOpen and self.specButton:IsMenuOpen() then self.specButton:CloseMenu() end
end

-- The dropdowns show whatever the filter is now (after a search reset or a tab switch)
function UI:UpdateFilterButtons()
	for _, d in pairs(self.filterButtons or {}) do
		if d.GenerateMenu then d:GenerateMenu() end
	end
end

function UI:UpdateToggles()
	local f = K.Filters()
	for key, t in pairs(self.toggles or {}) do
		t:SetChecked(f[key] and true or false)
	end
	if self.specButton and self.specButton.GenerateMenu then self.specButton:GenerateMenu() end
end

-- Picks the spec for My class (nil for any spec) and redraws like the toggles do
function UI:SetSpec(key)
	local f = K.Filters()
	f.spec = key
	if key then f.myClass = true end
	self:LootFiltersChanged()
end

-- My class / Hide Classic: redraw the open entry (or the search) with the new filter
function UI:ToggleFilter(key)
	local f = K.Filters()
	f[key] = not f[key]
	self:LootFiltersChanged()
end

function UI:LootFiltersChanged()
	self:UpdateToggles()
	if not (self.frame and self.frame:IsShown()) then return end
	if self:IsSearching() then
		self:Refresh()
	else
		self:BuildList()
		if self.current and not self:IsListed(self.current) then
			-- the filters hide what was open (a set your class can't wear): open the tab's own pick
			self:Select(self:Mode().Default())
		elseif self.current then
			self:ShowHeader(self.current)
			self:Refresh()
		end
	end
end

-- Whether the tab's list has an entry (the Gear tab's sets follow the filters)
function UI:IsListed(entry)
	for _, e in ipairs(self:Mode().Entries()) do
		if e == entry then return true end
	end
	return false
end

function UI:ClearSearchFocus()
	if self.searchBox then self.searchBox:ClearFocus() end
end

----------------------------------------------------------------------
-- Main window
----------------------------------------------------------------------
function UI:Mode()
	return self.modes[self.mode]
end

-- The key of the mode drawing the open page: on a tab made of parts, the part (Instances'
-- "dungeons" or "raids"); else the tab's own
function UI:Part(entry)
	local mode = self:Mode()
	entry = entry or self.current
	local part = mode and mode.PartOf and entry and mode.PartOf(entry)
	return part and part.key or self.mode
end

-- A tab hanging below the window, as under the character window: the game's tab art (the open tab
-- taller and lit), its name in gold, white once it's open
local TAB_ART = {
	open = { "uiframe-activetab-left", "_uiframe-activetab-center", "uiframe-activetab-right" },
	closed = { "uiframe-tab-left", "_uiframe-tab-center", "uiframe-tab-right" },
}
local function TabPieces(t, set, layer)
	local left = t:CreateTexture(nil, layer)
	left:SetAtlas(set[1], true)
	left:SetPoint("TOPLEFT")
	local right = t:CreateTexture(nil, layer)
	right:SetAtlas(set[3], true)
	right:SetPoint("TOPRIGHT", 7, 0)
	local middle = t:CreateTexture(nil, layer)
	middle:SetAtlas(set[2], true)
	middle:SetPoint("LEFT", left, "RIGHT")
	middle:SetPoint("RIGHT", right, "LEFT")
	return { left, middle, right }
end
local function CreateTab(parent, mode)
	local t = CreateFrame("Button", nil, parent)
	t.key = mode.key
	t.tooltipText = mode.tab
	t.open = TabPieces(t, TAB_ART.open, "BACKGROUND")
	t.closed = TabPieces(t, TAB_ART.closed, "BACKGROUND")
	t.glow = TabPieces(t, TAB_ART.closed, "HIGHLIGHT")
	for _, g in ipairs(t.glow) do
		g:SetBlendMode("ADD")
		g:SetAlpha(0.4)
	end
	t.label = t:CreateFontString(nil, "OVERLAY")
	t.label:SetFontObject(GameFontNormalSmall)
	t.label:SetText(mode.tab)
	t:SetSize(math.max(100, math.floor(t.label:GetStringWidth() + 40)), 32)
	function t:SetSelected(on)
		self.selected = on and true or false
		for _, piece in ipairs(self.open) do piece:SetShown(self.selected) end
		for _, piece in ipairs(self.closed) do piece:SetShown(not self.selected) end
		for _, piece in ipairs(self.glow) do piece:SetShown(not self.selected) end
		self.label:SetFontObject(self.selected and GameFontHighlightSmall or GameFontNormalSmall)
		self.label:SetPoint("CENTER", 0, self.selected and -3 or 2)
	end
	t:SetScript("OnClick", function(self)
		if self.selected then return end
		if SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB then PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB) end
		UI:ClearSearchFocus()
		UI:SetMode(self.key)
	end)
	t:SetSelected(false)
	return t
end

-- A pane of the window: a frame its controls and list hang from (the backdrop is the window's)
local function CreatePane(parent)
	return CreateFrame("Frame", nil, parent)
end

function UI:Create()
	if self.frame then return self.frame end
	if OLD_TABS[ns.db.mode] then ns.db.mode = OLD_TABS[ns.db.mode] end
	self.mode = (ns.db.mode and self.modes[ns.db.mode] and not self.parentOf[ns.db.mode]) and ns.db.mode or self.modeOrder[1]

	-- The game's portrait frame, with its title and close button
	local f = CreateFrame("Frame", "ForeverLootFrame", UIParent, "PortraitFrameTemplate")
	f:SetSize(WIDTH, HEIGHT)
	-- Blizzard's panels' layer, so the dressing room from Ctrl-click (and any other window you
	-- open) comes up in front instead of under it; clicking brings this back to the front
	f:SetFrameStrata("MEDIUM")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:Hide()
	self.frame = f
	self:ResetPosition(true)
	tinsert(UISpecialFrames, "ForeverLootFrame")
	if f.SetTitle then f:SetTitle(ns.name) end
	if f.SetPortraitToAsset then f:SetPortraitToAsset(ns.ICON) end
	-- The close button goes through UI:Hide, for its sound
	f.onCloseCallback = function()
		UI:Hide()
		return false
	end

	-- The character window's own backdrop, as Rep Planner and Trainer Locator have
	if f.Bg then f.Bg:Hide() end
	if f.TopTileStreaks then f.TopTileStreaks:Hide() end
	f.backdrop = f:CreateTexture(nil, "BACKGROUND")
	f.backdrop:SetAtlas("UI-Character-Info-General-BG")
	f.backdrop:SetPoint("TOPLEFT", INSET_SIDE, -INSET_TOP)
	f.backdrop:SetPoint("BOTTOMRIGHT", -INSET_SIDE, INSET_BOTTOM)

	-- Drag the window by its title bar
	local drag = CreateFrame("Frame", nil, f)
	drag:SetPoint("TOPLEFT", 60, 0)
	drag:SetPoint("TOPRIGHT", -28, 0)
	drag:SetHeight(22)
	drag:EnableMouse(true)
	drag:RegisterForDrag("LeftButton")
	drag:SetScript("OnDragStart", function() f:StartMoving() end)
	drag:SetScript("OnDragStop", function() f:StopMovingOrSizing(); UI:SavePosition() end)

	-- The tabs hang below the window, left to right
	self.tabs = {}
	local previous
	for _, key in ipairs(self.modeOrder) do
		local t = CreateTab(f, self.modes[key])
		if previous then
			t:SetPoint("TOPLEFT", previous, "TOPRIGHT", 2, 0)
		else
			t:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 22, 2)
		end
		previous = t
		self.tabs[#self.tabs + 1] = t
	end

	-- The left pane: the search box, then the list between the scroll lines
	local left = CreatePane(f)
	left:SetPoint("TOPLEFT", INSET_SIDE, -INSET_TOP)
	left:SetPoint("BOTTOMLEFT", INSET_SIDE, INSET_BOTTOM)
	left:SetWidth(LIST_W)
	self.left = left

	-- clear of the portrait, level with the dropdowns on the right
	local search = CreateSearchBox(left)
	search:SetPoint("TOPLEFT", 66, -14)
	search:SetPoint("TOPRIGHT", -14, -14)
	self.searchBox = search

	local topLine = Divider(left)
	topLine:SetPoint("TOPLEFT", 6, -(STRIP_H + 2))
	topLine:SetPoint("TOPRIGHT", -6, -(STRIP_H + 2))
	local bottomLine = Divider(left)
	bottomLine:SetPoint("BOTTOMLEFT", 6, FOOTER_H - 4)
	bottomLine:SetPoint("BOTTOMRIGHT", -6, FOOTER_H - 4)

	local listWidth = LIST_W - 12 - SCROLLBAR_W - 12
	local list = CreateScrollArea(left, listWidth)
	list:SetPoint("TOPLEFT", 12, -(STRIP_H + 10))
	list:SetPoint("BOTTOMRIGHT", -(SCROLLBAR_W + 12), FOOTER_H + 4)
	self.list = list

	-- Between the panes: a dark groove with a faint light edge
	local groove = f:CreateTexture(nil, "BORDER")
	groove:SetColorTexture(0, 0, 0, 0.6)
	groove:SetPoint("TOPLEFT", left, "TOPRIGHT", 0, 0)
	groove:SetPoint("BOTTOMLEFT", left, "BOTTOMRIGHT", 0, 0)
	groove:SetWidth(1)
	local edge = f:CreateTexture(nil, "BORDER")
	edge:SetColorTexture(1, 0.86, 0.6, 0.08)
	edge:SetPoint("TOPLEFT", groove, "TOPRIGHT", 0, 0)
	edge:SetPoint("BOTTOMLEFT", groove, "BOTTOMRIGHT", 0, 0)
	edge:SetWidth(1)

	-- The right pane: the Slot and Type dropdowns and the loot filters, then the open entry
	-- (or search results)
	local right = CreatePane(f)
	right:SetPoint("TOPLEFT", left, "TOPRIGHT", 2, 0)
	right:SetPoint("BOTTOMRIGHT", -INSET_SIDE, INSET_BOTTOM)
	self.right = right

	local slotFilter = CreateDropdown(right, "slot", 150)
	slotFilter:SetPoint("TOPLEFT", 16, -11)
	local kindFilter = CreateDropdown(right, "kind", 150)
	kindFilter:SetPoint("LEFT", slotFilter, "RIGHT", 10, 0)
	self.filterButtons = { slot = slotFilter, kind = kindFilter }

	local classToggle = CreateToggle(right, "myClass", "My class")
	classToggle:SetPoint("LEFT", kindFilter, "RIGHT", 16, 1)
	classToggle.Hint = function()
		return K.ClassFilterText()
	end
	local classicToggle = CreateToggle(right, "hideClassic", "Hide Classic")
	classicToggle:SetPoint("LEFT", classToggle.Text, "RIGHT", 12, 0)
	classicToggle.Hint = function()
		return "Hide Classic loot: items Wowhead's Forever database doesn't have, so Forever may have replaced them."
	end
	self.toggles = { myClass = classToggle, hideClassic = classicToggle }
	local specButton = CreateSpecDropdown(right, 128)
	specButton:SetPoint("LEFT", classicToggle.Text, "RIGHT", 14, -1)
	self.specButton = specButton

	-- The heading: the entry's name, large and white, one gold line about it, and a short grey
	-- note only when there's something to say, over the list's scroll line. Hovering the name
	-- says where the data comes from.
	local header = CreateFrame("Frame", nil, right)
	header:SetPoint("TOPLEFT", 0, -STRIP_H)
	header:SetPoint("TOPRIGHT", 0, -STRIP_H)
	header:SetHeight(HEADER_H)
	local divider = Divider(header)
	divider:SetPoint("BOTTOMLEFT", 6, -4)
	divider:SetPoint("BOTTOMRIGHT", -6, -4)

	header.name = Text(header, "GameFontNormalHuge3")
	header.name:SetPoint("TOPLEFT", 22, -10)
	header.name:SetPoint("RIGHT", -140, 0)
	SetTextColor(header.name, C.white)
	header.hover = CreateFrame("Frame", nil, header)
	header.hover:SetPoint("TOPLEFT", header.name, "TOPLEFT", -4, 4)
	header.hover:SetPoint("BOTTOMRIGHT", header.name, "BOTTOMRIGHT", 4, -4)
	header.hover:EnableMouse(true)
	header.hover:SetScript("OnEnter", function(self)
		if header.about then ShowHint(self, header.name:GetText(), header.about) end
	end)
	header.hover:SetScript("OnLeave", function() GameTooltip:Hide() end)

	header.meta = Text(header, "GameFontNormal")
	header.meta:SetPoint("TOPLEFT", header.name, "BOTTOMLEFT", 0, -8)

	header.note = Text(header, "GameFontHighlightSmall")
	header.note:SetPoint("TOPLEFT", header.meta, "BOTTOMLEFT", 0, -7)
	header.note:SetPoint("RIGHT", -24, 0)
	header.note:SetWordWrap(true)
	header.note:SetSpacing(2)
	SetTextColor(header.note, C.silver)

	-- Shows while search results are
	header.clear = PanelButton(header, "Clear search", 110)
	header.clear:SetPoint("TOPRIGHT", -22, -12)
	header.clear:SetScript("OnClick", function() UI:ClearSearch() end)
	header.clear:Hide()
	-- Back to where you were before a jump (to an item's source, a quest, the other tab's page);
	-- only there while there's somewhere to go back to
	header.back = PanelButton(header, "Back", 64)
	header.back:SetPoint("TOPRIGHT", -22, -12)
	header.back:SetScript("OnClick", function() UI:GoBack() end)
	header.back:SetScript("OnEnter", function(self) ShowHint(self, "Back to " .. UI:BackLabel()) end)
	header.back:SetScript("OnLeave", function() GameTooltip:Hide() end)
	header.back:Hide()
	-- After the line under the name, a small link down to an instance's quests ("Quests (7)")
	header.link = CreateFrame("Button", nil, header)
	header.link:SetHeight(16)
	header.link:SetPoint("LEFT", header.meta, "RIGHT", 16, 0)
	header.link.text = Text(header.link, "GameFontHighlightSmall")
	header.link.text:SetPoint("LEFT", 0, 0)
	SetTextColor(header.link.text, C.silver)
	header.link:SetScript("OnEnter", function(self)
		SetTextColor(self.text, C.white)
		ShowHint(self, self.text:GetText(), self.hint)
	end)
	header.link:SetScript("OnLeave", function(self)
		SetTextColor(self.text, C.silver)
		GameTooltip:Hide()
	end)
	header.link:SetScript("OnClick", function(self)
		if self.target then UI:Jump(self.target) end
	end)
	header.link:Hide()
	self.header = header

	local rightW = WIDTH - 2 * INSET_SIDE - LIST_W - 2
	local contentWidth = rightW - 16 - (SCROLLBAR_W + 12)
	local loot = CreateScrollArea(right, contentWidth)
	loot:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 16, -8)
	loot:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -(SCROLLBAR_W + 12), FOOTER_H + 4)
	loot.onScrolled = function() UI:Paint() end
	self.loot = loot
	self.contentWidth = contentWidth
	local footLine = Divider(right)
	footLine:SetPoint("BOTTOMLEFT", 6, FOOTER_H - 4)
	footLine:SetPoint("BOTTOMRIGHT", -6, FOOTER_H - 4)

	self.listRows = {}
	self.pools, self.used = {}, {}
	self:UpdateChrome()

	f:SetScript("OnShow", function() UI:BuildList(); UI:RegisterItemEvents(true) end)
	f:SetScript("OnHide", function()
		UI:CloseMenu()
		UI:ClearSearchFocus()
		UI:RegisterItemEvents(false)
	end)
	return f
end

-- Tabs, filters and search hint for the current mode
function UI:UpdateChrome()
	local mode = self:Mode()
	self:UpdateTabs()
	-- The loot filters are only on the tabs that list loot
	for _, t in pairs(self.toggles) do t:SetShown(mode.filters and true or false) end
	if self.specButton then self.specButton:SetShown(mode.filters and true or false) end
	self:UpdateToggles()
	self.searchBox.Instructions:SetText(mode.searchHint)
	self:UpdateFilterButtons()
end

function UI:UpdateTabs()
	for _, t in ipairs(self.tabs) do t:SetSelected(t.key == self.mode) end
end

function UI:SavePosition()
	local point, _, relPoint, x, y = self.frame:GetPoint(1)
	ns.db.window = { point, relPoint, x, y }
end

function UI:ResetPosition(fromCreate)
	local f = self.frame
	if not f then return end
	f:ClearAllPoints()
	local w = (fromCreate and ns.db and ns.db.window) or nil
	if w then
		f:SetPoint(w[1], UIParent, w[2], w[3], w[4])
	else
		f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
	end
end

----------------------------------------------------------------------
-- The list on the left
----------------------------------------------------------------------
-- A picture from Art.lua ({ file ID, left, right, top, bottom, width / height }) on a texture
-- of w x h, cut from its middle to that shape
local function SetArt(tex, art, w, h)
	tex:SetTexture(art[1])
	local l, r, t, b, aspect = art[2], art[3], art[4], art[5], art[6]
	local want = w / h
	if aspect > want then
		local cut = (r - l) * (1 - want / aspect) / 2
		l, r = l + cut, r - cut
	else
		local cut = (b - t) * (1 - aspect / want) / 2
		t, b = t + cut, b - cut
	end
	tex:SetTexCoord(l, r, t, b)
end
K.SetArt = SetArt

-- A dungeon's or raid's picture, or the general one for anything else in a list of them
function K.InstanceArt(entry)
	return (entry and entry.key and ns.InstanceArt and ns.InstanceArt[entry.key]) or ns.OtherArt
end

local function CreateListRow(parent, width)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, LIST_ROW_H)
	-- the open entry: the Reputation tab's line, brighter than the hover's
	b.selected = LineGlow(b, "BACKGROUND", 0.2)
	b.selected:Hide()
	for _, e in ipairs(b.selected.ends) do e:Hide() end
	RowHighlight(b)
	-- a dungeon's picture in a thin dark frame (gold while it's open), or a profession's icon
	b.art = b:CreateTexture(nil, "ARTWORK")
	b.art:SetPoint("LEFT", 6, 0)
	b.frame = b:CreateTexture(nil, "BORDER")
	b.frame:SetPoint("TOPLEFT", b.art, "TOPLEFT", -1, 1)
	b.frame:SetPoint("BOTTOMRIGHT", b.art, "BOTTOMRIGHT", 1, -1)
	-- small icons to the right of the name, made as needed
	b.marks = {}
	-- the right column, as wide as what it says (a level, a count, a standing)
	b.levels = Text(b, "GameFontHighlightSmall", "RIGHT")
	b.levels:SetPoint("RIGHT", -6, 0)
	b.tag = Text(b, "GameFontHighlightSmall", "RIGHT")
	b.tag:SetPoint("RIGHT", b.levels, "LEFT", -4, 0)
	-- Match count, shown while searching (under the name of a row with a picture)
	b.count = Text(b, "GameFontHighlightSmall", "RIGHT")
	b.count:SetPoint("RIGHT", -6, 0)
	b.count:Hide()
	b.name = Text(b, "GameFontHighlightMed2")
	b.sub = Text(b, "GameFontHighlightSmall")
	b:SetScript("OnClick", function(self)
		if self.entry and self.entry.heading then return end
		UI:ClearSearchFocus()
		if UI:IsSearching() then
			UI:FocusEntry(self.entry)
		else
			UI:Select(self.entry)
		end
	end)
	return b
end

-- A picture row's marks: up to three in a line, up to three lines, so a full grid is about as
-- tall as the picture and leaves the line under the name room for its levels and quest count
local MARK_SIZE, MARK_GAP, MARKS_PER_LINE = 13, 2, 3

-- A row's shape for its list: "art" (a picture, the name, a line under it, and any marks right
-- of the name), "icon" (an icon and the name) or plain (the name)
local function LayoutListRow(row, style, right, marks)
	row.style = style
	for _, mark in ipairs(row.marks) do mark:Hide() end
	row.name:ClearAllPoints()
	row.sub:ClearAllPoints()
	row.count:ClearAllPoints()
	row.art:SetShown(style ~= nil and style ~= "heading")
	row.frame:SetShown(style == "art")
	row.sub:SetShown(style == "art")
	row.name:SetWordWrap(style == "art")
	row.name:SetWidth(0)
	if style == "art" then
		row:SetHeight(ART_ROW_H)
		row.art:SetSize(ART_W, ART_H)
		-- the marks' grid at the right, its first line beside the name's
		local n = marks and #marks or 0
		local cols = math.min(n, MARKS_PER_LINE)
		local gridW = cols * (MARK_SIZE + MARK_GAP) - MARK_GAP
		local marksW = n > 0 and (gridW + 4) or 0
		-- a long name takes two lines, so the pair starts higher. A search's match count sits at the
		-- right of the line under it, so the name keeps the row's width.
		local counting = row.count:IsShown()
		local width = row:GetWidth() - (6 + ART_W + 10) - 6 - marksW
		row.name:SetWidth(width)
		row.sub:SetWidth(counting and (width - COUNT_W) or width)
		local nameY = row.name:GetStringHeight() > 20 and -1 or -7
		row.name:SetPoint("TOPLEFT", row.art, "TOPRIGHT", 10, nameY)
		row.sub:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -5)
		row.count:SetPoint("TOPRIGHT", row.sub, "TOPRIGHT", COUNT_W, 0)
		-- a grid of several lines starts level with the picture; one line sits beside the name
		local top = n > MARKS_PER_LINE and 0 or nameY
		local left = row:GetWidth() - 6 - 6 - gridW
		for i = 1, n do
			local mark = row.marks[i]
			if not mark then
				mark = row:CreateTexture(nil, "OVERLAY")
				mark:SetSize(MARK_SIZE, MARK_SIZE)
				row.marks[i] = mark
			end
			local col, line = (i - 1) % MARKS_PER_LINE, math.floor((i - 1) / MARKS_PER_LINE)
			mark:ClearAllPoints()
			mark:SetPoint("TOPLEFT", row.art, "TOPLEFT", left + col * (MARK_SIZE + MARK_GAP), top - line * (MARK_SIZE + MARK_GAP))
			mark:SetTexture(marks[i][1])
			mark:SetTexCoord(marks[i][2], marks[i][3], marks[i][4], marks[i][5])
			mark:Show()
		end
	elseif style == "icon" then
		row:SetHeight(ICON_ROW_H)
		row.art:SetSize(26, 26)
		row.art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		row.count:SetPoint("RIGHT", -6, 0)
		row.name:SetPoint("LEFT", row.art, "RIGHT", 10, 0)
		row.name:SetPoint("RIGHT", right, "LEFT", -6, 0)
	elseif style == "heading" then
		row:SetHeight(HEADING_ROW_H)
		row.name:SetPoint("BOTTOMLEFT", 8, 5)
		row.name:SetPoint("RIGHT", -8, 0)
	else
		row:SetHeight(LIST_ROW_H)
		row.count:SetPoint("RIGHT", -6, 0)
		row.name:SetPoint("LEFT", 10, 0)
		row.name:SetPoint("RIGHT", right, "LEFT", -6, 0)
	end
end

-- Normally lists every entry of the tab. While searching it lists "All ..." and then
-- only the entries with matches, each with its match count.
-- RowInfo gives name, right column, tag, marker (the entry is yours: your level range, your
-- profession, your class), tag color and right column color. Marked names are gold, as the
-- game marks what's yours; the rest are white. A tab with pictures (listStyle "art") shows
-- RowSub's line under the name instead of the right column and tag, and ListMarks' small icons
-- ({ file, left, right, top, bottom } each) right of the name; one with icons ("icon") shows
-- ListIcon's icon.
function UI:BuildList()
	local mode = self:Mode()
	local searching = self:IsSearching()
	local listKey = self.mode .. (searching and ":search" or ":entries")
	-- A new list (another tab, or the search's list) starts at its top, moved down to the open
	-- entry if that's further down; a list rebuilt in place stays where the player left it
	local newList = listKey ~= self.listKey
	if newList then
		self.listKey = listKey
		self.list:ScrollToTop()
	end
	local entries = {}
	if searching then
		entries[1] = { count = self.searchTotal or 0 }
		for _, g in ipairs(self.searchGroups or {}) do
			entries[#entries + 1] = { entry = g.entry, count = g.count or #g.rows }
		end
	else
		for _, e in ipairs((mode.ListEntries or mode.Entries)()) do entries[#entries + 1] = { entry = e } end
	end

	local width = self.list.content:GetWidth()
	local style = mode.listStyle
	local y = 0
	for i, e in ipairs(entries) do
		local row = self.listRows[i]
		if not row then
			row = CreateListRow(self.list.content, width)
			self.listRows[i] = row
		end
		row.entry = e.entry
		local heading = e.entry and e.entry.heading
		row:EnableMouse(not heading)
		row.name:SetFontObject(Font(heading and "GameFontNormal" or "GameFontHighlightMed2"))
		local name, right, tag, marker, tagColor, rightColor = mode.allLabel, "", "", false, nil, nil
		if heading then
			name, marker = heading, true
		elseif e.entry then
			name, right, tag, marker, tagColor, rightColor = mode.RowInfo(e.entry)
		end
		row.isMarked = marker and true or false
		row.name:SetText(name)
		SetTextColor(row.name, row.isMarked and C.gold or C.white)
		local rightSide
		if heading then
			row.count:Hide()
			row.levels:Hide()
			row.tag:Hide()
			rightSide = row.count
		elseif e.count then
			row.levels:Hide()
			row.tag:Hide()
			row.count:SetText(e.count)
			SetTextColor(row.count, C.silver)
			row.count:Show()
			rightSide = row.count
		elseif style == "art" then
			row.count:Hide()
			row.levels:Hide()
			row.tag:Hide()
			rightSide = row.count
		else
			row.count:Hide()
			row.levels:SetText(right)
			SetTextColor(row.levels, rightColor or C.silver)
			row.levels:Show()
			row.tag:SetText(tag or "")
			SetTextColor(row.tag, tagColor or C.silver)
			row.tag:Show()
			rightSide = row.tag
		end
		local marks = style == "art" and not e.count and e.entry and not heading and mode.ListMarks and mode.ListMarks(e.entry) or nil
		LayoutListRow(row, heading and "heading" or style, rightSide, marks)
		if heading then
			-- (no picture or icon)
		elseif style == "art" then
			SetArt(row.art, (mode.ListArt or K.InstanceArt)(e.entry), ART_W, ART_H)
			row.sub:SetText(e.entry and mode.RowSub and mode.RowSub(e.entry) or "")
		elseif style == "icon" then
			row.art:SetTexture(e.entry and mode.ListIcon(e.entry) or mode.icon)
		end
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 0, -y)
		row.listY = y
		y = y + row:GetHeight()
		row:Show()
	end
	for i = #entries + 1, #self.listRows do self.listRows[i]:Hide() end
	self.list:SetContentHeight(y)
	self:UpdateListSelection()
	if newList then self:ShowSelectedRow() end
end

function UI:UpdateListSelection()
	-- While searching, the highlighted row is the entry the results are narrowed to
	-- (none means the "All ..." row)
	local selected
	if self:IsSearching() then selected = self.filter.focus else selected = self.current end
	for _, row in ipairs(self.listRows) do
		local on = row:IsShown() and row.entry == selected
		row.isSelected = on
		row.selected:SetShown(on)
		for _, e in ipairs(row.selected.ends) do e:SetShown(on) end
		-- an open entry's picture gets a gold frame
		local c = on and C.gold or { 0, 0, 0 }
		row.frame:SetColorTexture(c[1], c[2], c[3], on and 0.9 or 0.85)
	end
end

-- Scrolls the list to its highlighted row when none of that row is in view (after a jump, a tab
-- switch, or the window going to the dungeon you're in); a row the player can see stays put
function UI:ShowSelectedRow()
	local view = self.list:GetHeight()
	if not view or view <= 0 then return end
	for _, row in ipairs(self.listRows) do
		if row.isSelected and row.listY then
			local top, h = row.listY, row:GetHeight()
			local scroll = self.list:GetVerticalScroll()
			if top + h <= scroll or top >= scroll + view then
				self.list:ScrollTo(top - math.floor((view - h) / 2))
			end
			return
		end
	end
end

----------------------------------------------------------------------
-- The right panel. Renderers add entries (kind, height, data); only the ones in view
-- get a widget, taken from a pool per kind, so long lists stay light.
----------------------------------------------------------------------
K.kinds = {}
-- `live` kinds get refilled when item data arrives from the server
function K.RegisterKind(kind, create, fill, live)
	K.kinds[kind] = { create = create, fill = fill, live = live }
end

function UI:BeginContent()
	self.entries = {}
	self.contentY = 0
	self.sectionIds = {}
end

function UI:AddEntry(kind, height, data)
	self.entries[#self.entries + 1] = { kind = kind, y = self.contentY, h = height, data = data }
	self.contentY = self.contentY + height
end

function UI:AddGap(height)
	self.contentY = self.contentY + height
end

function UI:EndContent()
	self.loot:SetContentHeight(self.contentY)
	self:Paint()
end

----------------------------------------------------------------------
-- Collapsible sections. A renderer adds a header with AddSection and leaves out the
-- section's rows when it comes back collapsed. Sections can hold sections (a wing's bosses).
----------------------------------------------------------------------
function UI:SectionState()
	return self:IsSearching() and self.searchSections or self.sections
end

-- Search results, a set's page, the wishlist and For You's instances open on their own; every
-- other section starts collapsed until it's clicked. The state holds true for a section the player
-- opened and false for one they closed, so a closed result group or wishlist group stays closed.
local OPEN_BY_DEFAULT = { "^s:", "^set:", "^w:", "^y:" }
local function OpensByDefault(id)
	if type(id) ~= "string" then return false end
	for _, pattern in ipairs(OPEN_BY_DEFAULT) do
		if id:find(pattern) then return true end
	end
	return false
end
K.OpensByDefault = OpensByDefault

function UI:IsCollapsed(id)
	local open = self:SectionState()[id]
	if open == nil then return not OpensByDefault(id) end
	return not open
end

-- `kind` and `extra` make the header another row kind with its own data: a boss or quest bar,
-- a quest's bar
local SECTION_H = { boss = BOSS_H, quest = QUEST_H }
function UI:AddSection(id, text, right, kind, extra)
	self.sectionIds[#self.sectionIds + 1] = id
	local data = extra or {}
	data.id, data.text, data.right = id, text, right
	self:AddEntry(kind or "wing", SECTION_H[kind] or WING_H, data)
	return self:IsCollapsed(id)
end

function UI:ToggleSection(id)
	self:SectionState()[id] = self:IsCollapsed(id)
	self:Refresh()
end

-- Shift-click: collapse every section if any is open, otherwise open them all, the sections
-- inside them too (those only show up once the one around them is open)
function UI:ToggleAllSections()
	local anyOpen = false
	for _, id in ipairs(self.sectionIds) do
		if not self:IsCollapsed(id) then anyOpen = true end
	end
	local state = self:SectionState()
	for _ = 1, 5 do
		local before = #self.sectionIds
		for _, id in ipairs(self.sectionIds) do state[id] = not anyOpen end
		self:Refresh()
		if anyOpen or #self.sectionIds == before then break end
	end
end

local function Acquire(self, kind)
	local pool = self.pools[kind]
	if not pool then
		pool = {}
		self.pools[kind] = pool
	end
	local n = (self.used[kind] or 0) + 1
	self.used[kind] = n
	local w = pool[n]
	if not w then
		w = K.kinds[kind].create(self.loot.content, self.contentWidth)
		pool[n] = w
	end
	w:ClearAllPoints()
	w:Show()
	return w
end

function UI:Paint()
	local entries = self.entries
	if not entries then return end
	for kind in pairs(self.used) do self.used[kind] = 0 end
	local top = self.loot:GetVerticalScroll()
	local view = self.loot:GetHeight()
	if not view or view < 50 then view = HEIGHT end
	local lo, hi = top - PAINT_PAD, top + view + PAINT_PAD

	-- The first entry that reaches into view (entries are in order of y)
	local a, b = 1, #entries
	while a < b do
		local m = math.floor((a + b) / 2)
		if entries[m].y + entries[m].h < lo then a = m + 1 else b = m end
	end
	for i = a, #entries do
		local e = entries[i]
		if e.y > hi then break end
		local w = Acquire(self, e.kind)
		w:SetPoint("TOPLEFT", 0, -e.y)
		w.entry = e.data
		K.kinds[e.kind].fill(w, e.data)
	end
	for kind, pool in pairs(self.pools) do
		for i = (self.used[kind] or 0) + 1, #pool do pool[i]:Hide() end
	end

	-- A row that scrolled under a still mouse would keep the last row's tooltip
	local owner = GameTooltip:IsShown() and GameTooltip:GetOwner()
	if owner and owner.isForeverLootRow and owner:IsShown() and owner:IsMouseOver() then
		owner:GetScript("OnEnter")(owner)
	end
end

----------------------------------------------------------------------
-- Rows both tabs use: section headers, item rows and notes
----------------------------------------------------------------------
-- A section (a wing, the Quests section, a group of results) sits on the Reputation tab's list
-- plate: its name in gold, its count or levels in grey. The entries in a section that open too
-- (bosses, quests) are lines on the backdrop. Everything that opens has the gold plus or minus at
-- its right, and lights up under the mouse.
local PLATE_ICON = { closed = "common-button-list-plus", open = "common-button-list-minus" }

-- An entry that opens: the hover line, and the plus or minus at its right
local function Card(b)
	RowHighlight(b)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetPoint("RIGHT", -8, -1)
	b.icon:SetAtlas(PLATE_ICON.closed, true)
	return b
end

-- The plus or minus for whether it's open
local function SetChevron(icon, open)
	icon:SetAtlas(open and PLATE_ICON.open or PLATE_ICON.closed, true)
end

-- A wing, group or other section: click to collapse or expand it, shift-click for every section
local function CreateWing(parent, width)
	local w = CreateFrame("Button", nil, parent)
	w:SetSize(width, WING_H)
	w.isForeverLootRow = true
	w:RegisterForClicks("LeftButtonUp")
	w.plate = Atlas(w, "BACKGROUND", "common-button-list-collapseExpand")
	w.plate:SetAllPoints()
	w.glow = Atlas(w, "HIGHLIGHT", "common-button-list-collapseExpand", 0.3)
	w.glow:SetAllPoints()
	w.glow:SetBlendMode("ADD")
	w.icon = w:CreateTexture(nil, "ARTWORK")
	w.icon:SetPoint("RIGHT", -8, -1)
	w.text = Text(w, "GameFontNormal")
	w.text:SetPoint("LEFT", 10, 0)
	w.levels = Text(w, "GameFontHighlightSmall", "RIGHT")
	w.levels:SetPoint("RIGHT", TEXT_RIGHT, 0)
	SetTextColor(w.levels, C.grey)
	w.text:SetPoint("RIGHT", w.levels, "LEFT", -10, 0)
	-- the name dips a pixel while the mouse is down, as Blizzard's headers do
	w:SetScript("OnMouseDown", function(self) if self.sectionId then self.text:SetPoint("LEFT", 11, -1) end end)
	w:SetScript("OnMouseUp", function(self) self.text:SetPoint("LEFT", 10, 0) end)
	w:SetScript("OnEnter", function(self)
		if not self.sectionId then return end
		ShowHint(self, self.text:GetText(), (UI:IsCollapsed(self.sectionId) and "Click to expand." or "Click to collapse.") ..
			" Shift-click expands or collapses every section.")
	end)
	w:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	w:SetScript("OnClick", function(self)
		if not self.sectionId then return end
		if IsShiftKeyDown() then UI:ToggleAllSections() else UI:ToggleSection(self.sectionId) end
	end)
	return w
end

-- data: id, text, right, and color for a name that isn't gold (a rank you haven't reached)
K.RegisterKind("wing", CreateWing, function(w, d)
	w.sectionId = d.id
	w.text:SetText(d.text)
	SetTextColor(w.text, d.color or C.gold)
	w.levels:SetText(d.right or "")
	local collapsed = d.id and UI:IsCollapsed(d.id)
	w.collapsed = collapsed and true or false
	if d.id then
		SetChevron(w.icon, not collapsed)
		w.icon:Show()
	else
		w.icon:Hide()
	end
	w:EnableMouse(d.id ~= nil)
end)


-- An item icon, trimmed of its own border as the spellbook and Trainer Locator trim theirs; the
-- item's quality shows in its name's color
local function ItemIcon(row, size, x)
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(size, size)
	row.icon:SetPoint("LEFT", x, 0)
	row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
end
K.ItemIcon = ItemIcon

-- The Wishlist tab's own list (not an alt's): everything on it is wanted, so no row gets the star
function K.OnOwnWishlist()
	return UI.mode == "wishlist" and (UI:IsSearching() or not (UI.current and UI.current.alt))
end

-- An item row, right to left from the one right edge: a column (where it comes from in search
-- results, sets and the wishlist; else who else wants it; else its drop rate), its type at a fixed
-- width, a tag (Owned, Seen, Classic), its name. The rows of one boss share their columns, so a
-- boss with a drop rate or a wanted drop keeps the column on every row and the types line up.
local function UpdateItemRow(row)
	local name, quality, typeText, icon, link = ns.ItemDisplay(row.itemID)
	local entry = ns.Items[row.itemID]
	local flag = entry and entry[4]
	row.icon:SetTexture(icon)
	-- a boss's loot lines up under its name
	local x = row.indent or 24
	row.icon:SetPoint("LEFT", x, 0)
	row.wanted:SetPoint("LEFT", x - 20, 0)
	local r, g, b = HexToRGB(ns.QUALITY_HEX[quality] or "ffffff")
	row.name:SetText(name)
	SetTextColor(row.name, { r, g, b })
	row.type:SetText(typeText or "")
	row.type:SetWidth(0)
	row.type:SetWidth(math.max(TYPE_W, math.ceil(row.type:GetStringWidth())))

	local others = not row.sourceText and K.OthersWanting(row.itemID) or {}
	row.source:SetShown(row.sourceText ~= nil)
	row.who:SetShown(#others > 0)
	row.pct:SetShown(not row.sourceText and #others == 0 and row.pctValue ~= nil)
	local column = 0
	if row.sourceText then
		row.source:SetText(row.sourceText)
		column = SOURCE_W + 10
	elseif #others > 0 or row.wantColumn then
		-- names in class colors, the rate (if any) in the tooltip
		row.who:SetText(K.WantedText(others))
		column = WANTED_W + 10
	elseif row.pctValue or row.rateColumn then
		column = RATE_W + 6
	end
	if row.pct:IsShown() then row.pct:SetText(FormatPct(row.pctValue)) end
	row.type:ClearAllPoints()
	row.type:SetPoint("RIGHT", TEXT_RIGHT - column, 0)

	-- the star: it's on your wishlist (except on the wishlist itself)
	row.wanted:SetShown(ns.Wishlist.IsWanted(row.itemID) and not K.OnOwnWishlist())
	-- Pawn's green arrow on the icon, as on your bags, for an upgrade you can wear now
	row.upgrade:SetShown(ns.Spec.PawnUpgrade(link))
	-- Classic only once on a page that's all Classic: the list and the header say it
	local classic = flag == 2 and not row.classicPage
	local badge = (row.owned and BADGES.owned) or (row.learnedCount and BADGES.seen) or (classic and BADGES.classic) or nil
	row.name:ClearAllPoints()
	row.name:SetPoint("LEFT", row.icon, "RIGHT", 10, 0)
	if SetBadge(row.badge, badge) then
		row.name:SetPoint("RIGHT", row.badge, "LEFT", -12, 0)
	else
		row.name:SetPoint("RIGHT", row.type, "LEFT", -8, 0)
	end
end

local function AddLootNotes(row, entry, bundled)
	local flag = entry and entry[4]
	local notes = {}
	if row.sourceNote then notes[#notes + 1] = { row.sourceNote, C.white } end
	if bundled and flag ~= 2 then
		notes[#notes + 1] = { "The server isn't sending this item's data, so these stats come from Wowhead.", C.silver }
	end
	if row.pctValue then notes[#notes + 1] = { "Drop chance (Classic data): " .. FormatPct(row.pctValue), C.silver } end
	if flag == 3 then
		notes[#notes + 1] = { "No site has confirmed which boss drops it yet.", C.silver }
	elseif flag == 2 then
		notes[#notes + 1] = { "Classic loot. Wowhead's Forever database doesn't have this item, so Forever may have replaced it.", C.grey }
	end
	if row.hint then notes[#notes + 1] = { "Its name points to " .. row.hint .. ".", C.silver } end
	if row.learnedCount then
		notes[#notes + 1] = { "Recorded from your loot (" .. row.learnedCount .. "x).", C.blue }
	elseif entry and entry[5] then
		notes[#notes + 1] = { "Listed by " .. entry[5] .. ".", C.silver }
	end
	if row.boss and row.dungeon then
		local drops = ns.Learn.DropText(row.dungeon, row.boss, row.itemID)
		if drops then notes[#notes + 1] = { drops, C.blue } end
	end
	if row.owned then notes[#notes + 1] = { "You have it: it's in your bags, bank or worn.", C.blue } end
	for _, n in ipairs(K.WantedNotes(row.itemID)) do notes[#notes + 1] = n end
	if bundled then
		for _, n in ipairs(K.CompareNotes(row.itemID)) do notes[#notes + 1] = n end
	end
	notes[#notes + 1] = K.WishlistNote(row.itemID)
	K.AddNotes(notes)
end

-- Who else wants an item: your alts (from their wishlists) and your group (from theirs, sent
-- by Group.lua)
function K.WantedNotes(itemID)
	local notes = {}
	local alts = ns.Wishlist.AltsWanting(itemID)
	if #alts > 0 then
		local names = {}
		for i, a in ipairs(alts) do names[i] = ns.ClassName(a.name, a.class) .. (a.owned and " (has it)" or "") end
		notes[#notes + 1] = { "On your alts' wishlists: " .. table.concat(names, ", "), C.white }
	end
	local group = ns.Group.WantedBy(itemID)
	if #group > 0 then
		notes[#notes + 1] = { "Wanted in your group by " .. ns.Group.Names(group), C.white }
	end
	return notes
end

-- Who else wants an item, for its row: your group first, then your alts ({ name, class } each)
function K.OthersWanting(itemID)
	local out = {}
	if ns.Group and ns.Group.WantedBy then
		for _, w in ipairs(ns.Group.WantedBy(itemID)) do out[#out + 1] = w end
	end
	for _, a in ipairs(ns.Wishlist.AltsWanting(itemID)) do out[#out + 1] = a end
	return out
end

-- "Brenna, Torvik +1": two names in their class colors, then how many more
function K.WantedText(list)
	local names = {}
	for i = 1, math.min(2, #list) do names[i] = ns.ClassName(list[i].name, list[i].class) end
	return table.concat(names, ", ") .. (#list > 2 and (" +" .. (#list - 2)) or "")
end

-- Whether anyone wants an item: you, your alts or your group
function K.AnyoneWants(itemID)
	return ns.Wishlist.IsWanted(itemID) or #K.OthersWanting(itemID) > 0
end

-- The bundled tooltip can't use the game's compare tooltips, so with Shift held it lists what
-- you wear in that slot instead
function K.CompareNotes(itemID)
	if not (IsShiftKeyDown and IsShiftKeyDown()) then return {} end
	local worn, wearable = ns.Spec.Worn(K.SearchInfo(itemID).slot)
	if not wearable then return {} end
	if #worn == 0 then return { { "You wear nothing there.", C.silver } } end
	return { { "You wear: " .. table.concat(worn, ", "), C.white } }
end

local function CreateItem(parent, width)
	local r = CreateFrame("Button", nil, parent)
	r:SetSize(width, ITEM_H)
	r.isForeverLootRow = true
	r.isForeverLootItem = true
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	RowHighlight(r)
	-- A star, like the auction house's favorites: it's on your wishlist
	r.wanted = Atlas(r, "OVERLAY", "auctionhouse-icon-favorite")
	r.wanted:SetSize(13, 12)
	r.wanted:SetPoint("LEFT", 4, 0)
	r.wanted:Hide()
	ItemIcon(r, 24, 24)
	r.upgrade = Atlas(r, "OVERLAY", "bags-greenarrow")
	r.upgrade:SetSize(12, 13)
	r.upgrade:SetPoint("TOPLEFT", r.icon, "TOPLEFT", -2, 2)
	r.upgrade:Hide()
	-- the right column, one of three (UpdateItemRow picks): drop rate, where it comes from, who wants it
	r.pct = Text(r, "GameFontHighlightSmall", "RIGHT")
	r.pct:SetPoint("RIGHT", TEXT_RIGHT, 0)
	r.pct:SetWidth(RATE_W)
	SetTextColor(r.pct, C.silver)
	r.source = Text(r, "GameFontHighlightSmall", "RIGHT")
	r.source:SetPoint("RIGHT", TEXT_RIGHT, 0)
	r.source:SetWidth(SOURCE_W)
	SetTextColor(r.source, C.silver)
	r.source:Hide()
	r.who = Text(r, "GameFontHighlightSmall", "RIGHT")
	r.who:SetPoint("RIGHT", TEXT_RIGHT, 0)
	r.who:SetWidth(WANTED_W)
	SetTextColor(r.who, C.silver)
	r.who:Hide()
	r.type = Text(r, "GameFontHighlightSmall", "RIGHT")
	r.type:SetPoint("RIGHT", TEXT_RIGHT, 0)
	SetTextColor(r.type, C.silver)
	r.badge = CreateBadge(r)
	r.badge:SetPoint("RIGHT", r.type, "LEFT", -12, 0)
	r.name = Text(r, "GameFontHighlight")

	r:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		local bundled = K.ItemTooltip(self.itemID)
		AddLootNotes(self, ns.Items[self.itemID], bundled)
		K.AddClickNote(self)
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	r:SetScript("OnClick", function(self, button)
		if K.ItemModifiedClick(self.itemID) then return end
		if button == "RightButton" then
			UI:ToggleWanted(self.itemID)
			return
		end
		-- Away from the item's own page (search results, a set's pieces, the wishlist) a click goes
		-- to where it comes from; on its own page (a boss's loot) it gives its Wowhead link
		local target = UI:ItemClickTarget(self)
		if target then
			GameTooltip:Hide()
			UI:Jump(target)
			return
		end
		local name = ns.ItemDisplay(self.itemID)
		local entry = ns.Items[self.itemID]
		if entry and entry[4] == 2 then
			UI:ShowURL(name .. " on Wowhead Classic", ns.WOWHEAD_CLASSIC .. "item=" .. self.itemID)
		else
			UI:ShowURL(name .. " on Wowhead", ns.WOWHEAD .. "item=" .. self.itemID)
		end
	end)
	return r
end

-- data: itemID, learnedCount, pct, hint, owned, and in search results source (the boss) and from
-- (tooltip line). rateColumn and wantColumn keep the drop rate's or the names' column on a row
-- without them (the boss's other drops have them); classicPage leaves out the Classic tag on a
-- Classic page.
K.RegisterKind("item", CreateItem, function(r, d)
	r.itemID = d.itemID
	r.boss, r.dungeon = d.boss, d.dungeon
	r.indent = d.indent
	r.owned = d.owned
	r.learnedCount = d.learnedCount
	r.pctValue = d.pct
	r.hint = d.hint
	r.sourceText, r.sourceNote = d.source, d.from
	r.rateColumn, r.wantColumn, r.classicPage = d.rateColumn, d.wantColumn, d.classicPage
	UpdateItemRow(r)
end, true)

local function CreateNote(parent, width)
	local n = CreateFrame("Frame", nil, parent)
	n:SetSize(width, NOTE_H)
	n.text = Text(n, "GameFontHighlightSmall")
	n.text:SetPoint("LEFT", 14, 0)
	n.text:SetPoint("RIGHT", -10, 0)
	SetTextColor(n.text, C.silver)
	return n
end

K.RegisterKind("note", CreateNote, function(n, d) n.text:SetText(d.text) end)

----------------------------------------------------------------------
-- Search index: every word an item can be found by
----------------------------------------------------------------------
-- Slot and type keys come from each item's type text in the data ("Leather Hands",
-- "Two-Hand Staff", "Finger", "Potion"), or from the client for items only known from your loot.
local SLOT_BY_TYPE = {
	Head = "head", Neck = "neck", Shoulder = "shoulder", Back = "back", Chest = "chest",
	Wrist = "wrist", Hands = "hands", Waist = "waist", Legs = "legs", Feet = "feet",
	Finger = "finger", Trinket = "trinket", Shield = "shield", ["Held In Off-hand"] = "offhand",
	Bow = "ranged", Crossbow = "ranged", Gun = "ranged", Thrown = "ranged", Wand = "ranged",
	Recipe = "recipe",
	Consumable = "consumable", Potion = "consumable", Elixir = "consumable", Flask = "consumable",
	Scroll = "consumable", ["Food & Drink"] = "consumable", ["Item Enhancement"] = "consumable",
	Bandage = "consumable",
	["Trade Goods"] = "tradegoods", Parts = "tradegoods", Explosives = "tradegoods", Devices = "tradegoods",
	Cloth = "tradegoods", Leather = "tradegoods", ["Metal & Stone"] = "tradegoods", Meat = "tradegoods",
	Herb = "tradegoods", Elemental = "tradegoods", Enchanting = "tradegoods", Reagent = "tradegoods",
	Bag = "bag", ["Soul Bag"] = "bag", ["Herb Bag"] = "bag", ["Enchanting Bag"] = "bag",
	["Engineering Bag"] = "bag", Quiver = "bag", ["Ammo Pouch"] = "bag",
}
local HAND_PREFIXES = {
	{ "One-Hand ", "onehand" }, { "Main Hand ", "onehand" }, { "Off Hand ", "onehand" }, { "Two-Hand ", "twohand" },
}
local MATERIALS = { Cloth = "cloth", Leather = "leather", Mail = "mail", Plate = "plate" }
local WEAPON_KINDS = {
	Axe = "axe", Bow = "bow", Crossbow = "crossbow", Dagger = "dagger", ["Fist Weapon"] = "fist",
	Gun = "gun", Mace = "mace", Polearm = "polearm", Staff = "staff", Sword = "sword",
	Thrown = "thrown", Wand = "wand",
}

local function ClassifyTypeText(text)
	local material, slot = text:match("^(%a+) (.+)$")
	if material and MATERIALS[material] then
		return SLOT_BY_TYPE[slot] or "other", MATERIALS[material]
	end
	for _, p in ipairs(HAND_PREFIXES) do
		if text:sub(1, #p[1]) == p[1] then return p[2], WEAPON_KINDS[text:sub(#p[1] + 1)] end
	end
	if text:sub(1, 6) == "Relic " then return "relic" end
	return SLOT_BY_TYPE[text] or "other", WEAPON_KINDS[text]
end

local SLOT_BY_EQUIPLOC = {
	INVTYPE_HEAD = "head", INVTYPE_NECK = "neck", INVTYPE_SHOULDER = "shoulder", INVTYPE_CLOAK = "back",
	INVTYPE_CHEST = "chest", INVTYPE_ROBE = "chest", INVTYPE_WRIST = "wrist", INVTYPE_HAND = "hands",
	INVTYPE_WAIST = "waist", INVTYPE_LEGS = "legs", INVTYPE_FEET = "feet", INVTYPE_FINGER = "finger",
	INVTYPE_TRINKET = "trinket", INVTYPE_WEAPON = "onehand", INVTYPE_WEAPONMAINHAND = "onehand",
	INVTYPE_WEAPONOFFHAND = "onehand", INVTYPE_2HWEAPON = "twohand", INVTYPE_RANGED = "ranged",
	INVTYPE_RANGEDRIGHT = "ranged", INVTYPE_THROWN = "ranged", INVTYPE_HOLDABLE = "offhand",
	INVTYPE_SHIELD = "shield", INVTYPE_RELIC = "relic",
}
-- Subclass ids of item classes 2 (weapons) and 4 (armor)
local KIND_BY_SUBCLASS = {
	[2] = { [0] = "axe", [1] = "axe", [2] = "bow", [3] = "gun", [4] = "mace", [5] = "mace", [6] = "polearm",
		[7] = "sword", [8] = "sword", [10] = "staff", [13] = "fist", [15] = "dagger", [16] = "thrown",
		[18] = "crossbow", [19] = "wand" },
	[4] = { [1] = "cloth", [2] = "leather", [3] = "mail", [4] = "plate" },
}
-- Cloaks count as cloth in the game's data, but only these slots have an armor type here
local ARMOR_SLOTS = { head = true, shoulder = true, chest = true, wrist = true, hands = true, waist = true, legs = true, feet = true }

local function ClassifyFromClient(itemID)
	local _, _, _, equipLoc, _, classID, subclassID = ns.GetItemInfoInstant(itemID)
	if not classID then return "other" end
	local slot = SLOT_BY_EQUIPLOC[equipLoc] or (classID == 9 and "recipe") or "other"
	local kind = KIND_BY_SUBCLASS[classID] and KIND_BY_SUBCLASS[classID][subclassID]
	if classID == 4 and not ARMOR_SLOTS[slot] then kind = nil end
	return slot, kind
end

-- Words each slot and type also answer to, so "gloves" finds every Hands item.
-- Plurals get added below, so "rings" and "daggers" work too.
local SLOT_WORDS = {
	head = "helm helmet hat hood cap cowl crown circlet mask",
	neck = "necklace amulet pendant choker jewelry",
	shoulder = "shoulders pauldrons spaulders mantle shoulderpads epaulets amice",
	back = "cloak cape drape",
	chest = "robe tunic vest breastplate chestpiece jerkin hauberk",
	wrist = "wrists bracers bracelets bindings cuffs wristguards wristbands",
	hands = "gloves gauntlets handguards handwraps grips mitts",
	waist = "belt girdle sash cord cinch",
	legs = "pants leggings legguards legplates trousers kilt breeches",
	feet = "boots shoes sandals slippers treads sabatons footwraps",
	finger = "ring band jewelry",
	onehand = "1h weapon melee",
	twohand = "2h weapon melee",
	ranged = "weapon",
	offhand = "holdable",
	shield = "offhand",
	recipe = "profession",
	consumable = "potion elixir flask scroll food drink bandage",
	tradegoods = "trade goods materials mats",
	bag = "container quiver",
	other = "misc",
}
local KIND_WORDS = {
	cloth = "armor", leather = "armor", mail = "armor chain", plate = "armor",
	staff = "staves", dagger = "knife", crossbow = "xbow",
}

-- Only this fixed vocabulary gets plurals. A general "drop the s" rule would make
-- "hands" also find "Hand of Justice".
local function WithPlurals(words)
	local out = {}
	for w in words:gmatch("%S+") do
		out[#out + 1] = w
		if not w:find("s$") then out[#out + 1] = w:find("[xh]$") and (w .. "es") or (w .. "s") end
	end
	return table.concat(out, " ")
end
for key in pairs(FILTER_MENUS.slot.names) do SLOT_WORDS[key] = WithPlurals(key .. " " .. (SLOT_WORDS[key] or "")) end
for key in pairs(FILTER_MENUS.kind.names) do KIND_WORDS[key] = WithPlurals(key .. " " .. (KIND_WORDS[key] or "")) end
local QUALITY_WORDS = { [2] = "uncommon", [3] = "rare", [4] = "epic", [5] = "legendary" }
local FLAG_WORDS = { [1] = "new", [2] = "classic", [3] = "new" }

function K.SlotWords(slot)
	return SLOT_WORDS[slot]
end

-- Stats from the bundled tooltip, so "agility gloves" or "spell power cloth" work
local STAT_ALIASES = { ["attack power"] = "ap", ["critical strike"] = "crit" }
local EQUIP_STATS = {
	{ "damage and healing done by magical spells", "spell power damage healing" },
	{ "healing done by spells", "healing" },
	{ "attack power", "attack power ap" },
	{ "critical strike", "critical strike crit" },
	{ "chance to hit", "hit" },
	{ "mana per", "mana mp5" },
	{ "health per", "health" },
	{ "defense", "defense" },
	{ "dodge", "dodge" },
	{ "parry", "parry" },
	{ "block", "block" },
}
-- Other things a tooltip line can say an item is
local TOOLTIP_KINDS = {
	{ "%d+ slot bag", "bag" },
	{ "slot quiver", "quiver" },
	{ "ammo pouch", "ammo pouch" },
	{ "^mount", "mount" },
	{ "begins a quest", "quest" },
}

local function TooltipWords(lines, out)
	for _, line in ipairs(lines or {}) do
		line = line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
		local equip = line:match("^equip: (.*)")
		local stat = (equip or line):match("^%+%d+ ([%a ]+)")
		if stat then
			out[#out + 1] = stat
			for name, alias in pairs(STAT_ALIASES) do
				if stat:find(name, 1, true) then out[#out + 1] = alias end
			end
		elseif equip then
			for _, s in ipairs(EQUIP_STATS) do
				if equip:find(s[1], 1, true) then out[#out + 1] = s[2] end
			end
			local school = equip:match("damage done by (%a+) spells")
			if school then out[#out + 1] = school .. " spell power damage" end
		end
		for _, k in ipairs(TOOLTIP_KINDS) do
			if line:find(k[1]) then out[#out + 1] = k[2] end
		end
	end
end

-- Lowercases, drops apostrophes and joins "two-hand", "off hand" and the like into one
-- word, so the item side and the query side always split into the same words
local HAND_WORDS = { "two", "one", "main", "off" }
local function Simplify(s)
	s = " " .. (s or ""):lower():gsub("'", ""):gsub("\226\128\153", "") .. " "
	s = s:gsub("handed", "hand")
	for _, w in ipairs(HAND_WORDS) do
		s = s:gsub("(%W)" .. w .. "[%s%-]*hand", "%1" .. w .. "hand")
	end
	return (s:gsub("[^%w]+", " "))
end
K.Simplify = Simplify

local searchInfo = {}

-- An item's slot, type and every word it can be found by
local function SearchInfo(itemID)
	local info = searchInfo[itemID]
	if info then return info end
	local entry = ns.Items[itemID]
	local words, name, typeText, slot, kind = {}
	if entry then
		name, typeText = entry[1], entry[3]
		if typeText ~= "" then slot, kind = ClassifyTypeText(typeText) else slot = "other" end
		words[#words + 1] = QUALITY_WORDS[entry[2]]
		words[#words + 1] = FLAG_WORDS[entry[4]]
		TooltipWords(entry[7], words)
	else
		local link, quality
		name, link, quality = ns.GetItemInfo(itemID)
		typeText = TypeTextFromClient(itemID)
		slot, kind = ClassifyFromClient(itemID)
		words[#words + 1] = quality and QUALITY_WORDS[quality]
	end
	words[#words + 1] = name
	words[#words + 1] = typeText
	words[#words + 1] = SLOT_WORDS[slot]
	words[#words + 1] = kind and KIND_WORDS[kind]
	info = { slot = slot, kind = kind, words = Simplify(table.concat(words, " ")) }
	-- Items only known from your own loot may still be waiting on their name from the server
	if entry or name then searchInfo[itemID] = info end
	return info
end
K.SearchInfo = SearchInfo

-- Each word of the query has to start one of the item's words ("glove" finds "gloves")
function K.ParseQuery(text)
	local terms = {}
	for term in Simplify(text):gmatch("%S+") do terms[#terms + 1] = " " .. term end
	return terms
end

function K.Matches(info, terms, filter, extra)
	if filter.slot and info.slot ~= filter.slot then return false end
	if filter.kind and info.kind ~= filter.kind then return false end
	for _, t in ipairs(terms) do
		if not (info.words:find(t, 1, true) or (extra and extra:find(t, 1, true))) then return false end
	end
	return true
end

----------------------------------------------------------------------
-- What the player's class can use, for the "My class" filter
----------------------------------------------------------------------
-- Class ids, as the game and Wowhead number them
local CLASS_IDS = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }
-- Each class's own armor, and the type it wears until it learns that one at level 40
local ARMOR = {
	WARRIOR = { plate = true, mail = true }, PALADIN = { plate = true, mail = true },
	HUNTER = { mail = true, leather = true }, SHAMAN = { mail = true, leather = true },
	ROGUE = { leather = true }, DRUID = { leather = true },
	PRIEST = { cloth = true }, MAGE = { cloth = true }, WARLOCK = { cloth = true },
}
-- Weapon skills each class can learn: "1" one-handed, "2" two-handed
local WEAPON_SKILLS = {
	WARRIOR = "axe1 axe2 mace1 mace2 sword1 sword2 dagger fist polearm staff bow crossbow gun thrown",
	PALADIN = "axe1 axe2 mace1 mace2 sword1 sword2 polearm",
	HUNTER = "axe1 axe2 sword1 sword2 dagger fist polearm staff bow crossbow gun thrown",
	ROGUE = "dagger fist mace1 sword1 bow crossbow gun thrown",
	PRIEST = "dagger mace1 staff wand",
	SHAMAN = "axe1 axe2 mace1 mace2 dagger fist staff",
	MAGE = "dagger sword1 staff wand",
	WARLOCK = "dagger sword1 staff wand",
	DRUID = "dagger fist mace1 mace2 staff",
}
local DUAL_WIELD = { WARRIOR = true, ROGUE = true, HUNTER = true }
local SHIELDS = { WARRIOR = true, PALADIN = true, SHAMAN = true }
local RELICS = { PALADIN = "Libram", SHAMAN = "Totem", DRUID = "Idol" }
local HELD_OFFHAND = { PALADIN = true, PRIEST = true, SHAMAN = true, MAGE = true, WARLOCK = true, DRUID = true }
local skillSets = {}
for class, list in pairs(WEAPON_SKILLS) do
	skillSets[class] = {}
	for skill in list:gmatch("%S+") do skillSets[class][skill] = true end
end

function K.PlayerClass()
	local name, file, id = UnitClass("player")
	return file, id or CLASS_IDS[file], name
end

-- Whether a class can equip the item. Anything that isn't armor, a weapon, a shield or a
-- relic (rings, cloaks, trinkets, recipes, bags) counts as usable.
function K.UsableBy(itemID, class)
	local entry = ns.Items[itemID]
	local classes = entry and entry[8]
	if classes then
		local id = CLASS_IDS[class]
		for _, c in ipairs(classes) do
			if c == id then return true end
		end
		return false
	end
	local info = SearchInfo(itemID)
	local slot, kind = info.slot, info.kind
	if ARMOR_SLOTS[slot] and kind then return ARMOR[class][kind] == true end
	if slot == "shield" then return SHIELDS[class] == true end
	if slot == "offhand" then return HELD_OFFHAND[class] == true end
	if slot == "relic" then
		local typeText = entry and entry[3] or ""
		return RELICS[class] ~= nil and typeText:find(RELICS[class], 1, true) ~= nil
	end
	if kind and (slot == "onehand" or slot == "twohand" or slot == "ranged") then
		local skills = skillSets[class]
		if kind == "axe" or kind == "mace" or kind == "sword" then
			if not skills[kind .. (slot == "twohand" and "2" or "1")] then return false end
		elseif not skills[kind] then
			return false
		end
		local typeText = entry and entry[3] or ""
		if typeText:sub(1, 9) == "Off Hand " then return DUAL_WIELD[class] == true end
		return true
	end
	return true
end

function K.Filters()
	return (ns.char and ns.char.filters) or {}
end

-- Whether the filters leave an item on the Instances and Gear tabs
function K.Visible(itemID)
	local f = K.Filters()
	if f.hideClassic then
		local entry = ns.Items[itemID]
		if entry and entry[4] == 2 then return false end
	end
	if f.myClass then
		local class = K.PlayerClass()
		if class and ARMOR[class] then
			-- armor goes by Spec.RightArmor: the type you'd wear by then, and lighter pre-raid
			-- pieces with stats you want (Devilsaur for a warrior), not outgrown leveling mail
			local info = SearchInfo(itemID)
			if ARMOR_SLOTS[info.slot] and info.kind and not (ns.Items[itemID] and ns.Items[itemID][8]) then
				if not ns.Spec.RightArmor(itemID, class, info.kind) then return false end
			elseif not K.UsableBy(itemID, class) then
				return false
			end
			if not ns.Spec.Fits(itemID, ns.Spec.Current()) then return false end
		end
	end
	return true
end

-- Gear For You lists: something you wear (not a recipe, bag or potion), green or better, that My
-- class would keep for you (whether it's on or not) and Hide Classic doesn't hide, and that you
-- haven't outgrown (it needs a level no more than OUTGROWN below yours)
local WORN = { head = true, neck = true, shoulder = true, back = true, chest = true, wrist = true, hands = true,
	waist = true, legs = true, feet = true, finger = true, trinket = true, shield = true, offhand = true,
	onehand = true, twohand = true, ranged = true, relic = true }
local OUTGROWN = 4
function K.ForYou(itemID)
	local entry = ns.Items[itemID]
	if not entry or (entry[2] or 0) < 2 then return false end
	if K.Filters().hideClassic and entry[4] == 2 then return false end
	local info = SearchInfo(itemID)
	if not WORN[info.slot] then return false end
	local req = ns.Spec.RequiredLevel(itemID)
	if not req or req < ns.Spec.PlayerLevel() - OUTGROWN then return false end
	local class = K.PlayerClass()
	if not (class and ARMOR[class]) then return true end
	if ARMOR_SLOTS[info.slot] and info.kind and not entry[8] then
		if not ns.Spec.RightArmor(itemID, class, info.kind) then return false end
	elseif not K.UsableBy(itemID, class) then
		return false
	end
	return ns.Spec.Fits(itemID, ns.Spec.Current())
end

-- The items the filters leave, and how many they hid
function K.VisibleItems(itemIDs)
	local f = K.Filters()
	if not (f.myClass or f.hideClassic) then return itemIDs, 0 end
	local out = {}
	for _, itemID in ipairs(itemIDs) do
		if K.Visible(itemID) then out[#out + 1] = itemID end
	end
	return out, #itemIDs - #out
end

-- "Plate, mail, and a Warrior's weapons" for the filter's tooltip
local ARMOR_ORDER = { "plate", "mail", "leather", "cloth" }
function K.ClassFilterText()
	local class, _, name = K.PlayerClass()
	if not (class and ARMOR[class]) then return "Only gear your class can use." end
	local armor = {}
	for _, a in ipairs(ARMOR_ORDER) do
		if ARMOR[class][a] then armor[#armor + 1] = a end
	end
	local armorText = table.concat(armor, " and ") .. " armor"
	if #armor == 2 then
		armorText = armor[1] .. " armor from level 40, " .. armor[2] .. " before it"
	end
	local spec = ns.Spec.Current()
	local lighter = ns.Spec.HasLighterArmor(class) and (" Lighter armor that needs level 40 or more shows when it has stats " ..
		(spec and spec.name or ("a " .. (name or class) .. " spec")) .. " wants.") or ""
	return "Only gear a " .. (name or class) .. " can use: " .. armorText ..
		", its weapon types" .. (SHIELDS[class] and ", shields" or "") .. (RELICS[class] and (", " .. RELICS[class]:lower() .. "s") or "") ..
		", and items made for the class." .. lighter .. " Rings, necks, cloaks and trinkets always show." ..
		(spec and ("|n|nSpec: " .. spec.name .. ". Gear with stats only other specs want is hidden too.") or
			"|n|nPick your spec in the dropdown to hide gear with stats your spec doesn't use.")
end

----------------------------------------------------------------------
-- Searching, shared by both tabs
----------------------------------------------------------------------
function UI:IsSearching()
	local f = self.filter
	return f.text ~= "" or f.slot ~= nil or f.kind ~= nil
end

function UI:RenderSearch()
	local mode, filter = self:Mode(), self.filter
	-- the page the results take the place of keeps its place, for when it's shown again
	self:RememberScroll()
	self:HideFlash()
	local groups, total = mode.Find(filter)
	self.searchGroups, self.searchTotal = groups, total

	-- Results were narrowed to an entry that no longer has any: show them all again
	local focus = filter.focus
	if focus then
		local found = false
		for _, g in ipairs(groups) do
			if g.entry == focus then found = true end
		end
		if not found then filter.focus, focus = nil, nil end
	end

	local matched = 0
	self:BeginContent()
	for _, g in ipairs(groups) do
		if not focus or g.entry == focus then
			matched = matched + (g.count or #g.rows)
			mode.AddResults(self, g)
		end
	end
	if total == 0 then
		for _, line in ipairs(mode.noMatch) do self:AddEntry("note", NOTE_H, { text = line }) end
	end
	self:EndContent()

	local h = self.header
	h.name:SetText("Search results")
	h.clear:Show()
	local meta
	if total == 0 then
		meta = "No matches"
	elseif focus then
		meta = Count(matched, mode.unit) .. " in " .. focus.name .. "   ·   " .. total .. " in all " .. mode.groupUnit .. "s"
	else
		meta = Count(total, mode.unit) .. " in " .. Count(#groups, mode.groupUnit)
	end
	h.meta:SetText(meta)

	local parts = {}
	if filter.text ~= "" then parts[#parts + 1] = 'Matching "' .. (filter.text:gsub("|", "||")) .. '"' end
	if filter.slot then parts[#parts + 1] = "Slot: " .. FILTER_MENUS.slot.names[filter.slot] end
	if filter.kind then parts[#parts + 1] = "Type: " .. FILTER_MENUS.kind.names[filter.kind] end
	local tip
	if total == 0 then
		tip = mode.searchAbout
	elseif focus then
		tip = 'Click "' .. mode.allLabel .. '" on the left to see every match.'
	else
		tip = "Click a " .. mode.groupUnit .. " on the left to see only its matches."
	end
	h.note:SetText("")
	h.about = table.concat(parts, "   ·   ") .. ".   " .. tip
	self:FitHeader()
	h.link:Hide()
	self:UpdateBackButton()

	self:BuildList()
end

-- Forgets the search text and filters without redrawing anything
function UI:ResetFilter()
	local f = self.filter
	f.text, f.slot, f.kind, f.focus = "", nil, nil, nil
	if self.searchBox then self.searchBox:SetText("") end
	if self.filterButtons then self:UpdateFilterButtons() end
end

function UI:FilterChanged()
	if not self.frame then return end
	if self:IsSearching() then
		-- The result groups the player opened stay open as the text or a dropdown changes (each is
		-- one dungeon, wing, set or profession whatever the search), until the search is cleared
		self:RememberScroll()
		self.loot:ScrollToTop()
		self:RenderSearch()
	else
		-- Nothing left to search for: back to the entry the results were narrowed to, the one that
		-- was open before, or (on a tab first opened mid-search) the tab's own first pick
		wipe(self.searchSections)
		local back = self.filter.focus or self.current or self:Mode().Default()
		self.filter.focus = nil
		if back then self:Select(back) else self:BuildList() end
	end
end

function UI:SetSearchText(text)
	text = strtrim(text or "")
	-- nothing to search by (only punctuation, say) is no search, not every item
	if not text:find("%w") then text = "" end
	if text == self.filter.text then return end
	self.filter.text = text
	self:FilterChanged()
end

-- `fromMenu`: the choice was picked in the dropdown itself, which updates its own label
function UI:SetFilter(which, value, fromMenu)
	if self.filter[which] == value then return end
	-- A Slot or Type picked on a dungeon's or raid's page looks there first ("All dungeons" is one
	-- click away)
	if value ~= nil and self.current and not self:IsSearching() and self.mode == "instances" then
		self.filter.focus = self.current
	end
	self.filter[which] = value
	if not fromMenu then self:UpdateFilterButtons() end
	self:FilterChanged()
end

function UI:FocusEntry(entry)
	self.filter.focus = entry
	self.loot:ScrollToTop()
	self:RenderSearch()
end

function UI:ClearSearch()
	-- the entry the results were narrowed to, if it's one of this tab's pages (For You's search
	-- groups are instances)
	local focus = self.filter.focus
	local back = (focus and self:IsListed(focus) and focus) or self.current or self:Mode().Default()
	wipe(self.searchSections)
	self:ResetFilter()
	if back then self:Select(back) end
end

-- Enter in the search box: open every group of results, and the groups in them
function UI:OpenAllResults()
	if not (self.frame and self.frame:IsShown() and self:IsSearching()) then return end
	local state = self.searchSections
	for _ = 1, 5 do
		local before = #self.sectionIds
		for _, id in ipairs(self.sectionIds) do state[id] = true end
		self:Refresh()
		if #self.sectionIds == before then break end
	end
end

-- /fl <text> opens the window straight onto search results
function UI:Search(text)
	if not (self.frame and self.frame:IsShown()) then self:Show() end
	self.searchBox:SetText(text or "")
	self:SetSearchText(text)
end

----------------------------------------------------------------------
-- Opening an entry, switching tabs
----------------------------------------------------------------------
-- The heading for an entry: the mode sets its name and line, and a note or an about (the name's
-- tooltip) when it has one
function UI:ShowHeader(entry)
	local h = self.header
	h.about = nil
	h.note:SetText("")
	self:Mode().ShowHeader(self, h, entry)
	self:SetHeaderLink(entry)
	self:FitHeader()
end

-- How many of an instance's quests your faction, race and class can take
local function QuestCount(d)
	local n = 0
	for _, q in ipairs(d.quests or {}) do
		if ns.QuestStatus(q.id, q) ~= "other" and ns.QuestOpenToMe(q) then n = n + 1 end
	end
	return n
end

-- The header's link on an instance's page to its Quests section, under its bosses
function UI:SetHeaderLink(entry)
	local link = self.header.link
	local target, label, hint
	if entry and entry.bosses and self.mode == "instances" then
		local n = QuestCount(entry)
		if n > 0 then
			target, label, hint = { mode = self:Part(entry), entry = entry, id = "d:" .. entry.key .. ":quests" },
				"Quests (" .. n .. ")", "Its quests: where each starts, the ones before it, and its rewards."
		end
	end
	link.target, link.hint = target, hint
	if not target then
		link:Hide()
		return
	end
	link.text:SetText(label)
	SetTextColor(link.text, C.silver)
	link:SetWidth(math.ceil(link.text:GetStringWidth()) + 4)
	link:Show()
end

-- The heading is as tall as what it shows: taller with a note under it
function UI:FitHeader()
	local h = self.header
	local note = h.note:GetText()
	h:SetHeight((note and note ~= "") and NOTE_HEADER_H or HEADER_H)
end

-- `at` is where to scroll the page to; without it, the page opens where it was left this session
function UI:Select(entry, at)
	if self:Mode().PageFor then entry = self:Mode().PageFor(entry) end
	if not entry then return end
	self:RememberScroll()
	-- Picking an entry leaves the search results (which forget the groups that were open)
	if self:IsSearching() then
		self:ResetFilter()
		wipe(self.searchSections)
	end
	local mode = self:Mode()
	self.current = entry
	mode.Remember(entry)
	if ns.KeepPlace then ns.KeepPlace() end
	self.header.clear:Hide()
	self:ShowHeader(entry)
	if self.listKey ~= self.mode .. ":entries" then self:BuildList() else self:UpdateListSelection() end
	self:ShowSelectedRow()
	local saved = self.scrolls[self.mode] and self.scrolls[self.mode][entry]
	self:HideFlash()
	self.loot:ScrollToTop()
	self:BeginContent()
	mode.Render(self, entry)
	self:EndContent()
	self.page = { mode = self.mode, entry = entry }
	local offset = at or saved
	if offset and offset > 0 then self.loot:ScrollTo(offset) end
	self:UpdateBackButton()
end

function UI:Refresh()
	if not (self.frame and self.frame:IsShown()) then return end
	local scroll = self.loot:GetVerticalScroll()
	if self:IsSearching() then
		self:RenderSearch()
	elseif self.current then
		self:BeginContent()
		self:Mode().Render(self, self.current)
		self:EndContent()
	else
		return
	end
	self.loot:ScrollTo(scroll)
end

-- `quiet` switches without drawing, for a caller that opens something right after. A part's key
-- (dungeons, raids, sets, pvp) opens its tab on one of the part's pages.
function UI:SetMode(key, quiet)
	local part = self.parentOf[key] and self.modes[key]
	key = self.parentOf[key] or key
	if not self.modes[key] then return end
	if key == self.mode then
		if part and not quiet and not self:IsSearching() and self:Part() ~= part.key then self:Select(part.Default()) end
		return
	end
	self:RememberScroll()
	self:CloseMenu()
	self.selected[self.mode] = self.current
	self.mode = key
	ns.db.mode = key
	if ns.KeepPlace then ns.KeepPlace() end
	self.current = self.selected[key]
	-- not one the filters have hidden since (a set My class rules out), and one of the part asked for
	if self.current and not self:IsListed(self.current) then self.current = nil end
	if part and self.current and self:Part() ~= part.key then self.current = nil end
	local f = self.filter
	f.focus = nil
	-- A filter only the other tab offers (like Consumable) doesn't carry over
	if f.slot and not MenuOffers("slot", key, f.slot) then f.slot = nil end
	if f.kind and not MenuOffers("kind", key, f.kind) then f.kind = nil end
	self:UpdateChrome()
	if quiet then return end
	if self:IsSearching() then
		self.loot:ScrollToTop()
		self:RenderSearch()
	else
		self:Select(self.current or (part and part.Default()) or self:Mode().Default())
	end
end

-- Right-click on an item or recipe: put it on the wishlist, or take it off
function UI:ToggleWanted(itemID)
	local name, _, _, _, link = ns.ItemDisplay(itemID)
	local wanted = ns.Wishlist.Toggle(itemID)
	ns:Print((link or name) .. (wanted and " is on your wishlist." or " is off your wishlist."))
	self:Refresh()
	-- The Wishlist tab's list and header count what's on it
	if not self:IsSearching() and self.current then
		self:ShowHeader(self.current)
		self:BuildList()
	end
end

-- /fl dungeons, /fl professions, /fl wishlist
function UI:ShowMode(key)
	if not (self.frame and self.frame:IsShown()) then self:Show() end
	self:SetMode(key)
end

-- Item names arrive from the server asynchronously; repaint visible rows as they do
function UI:RegisterItemEvents(on)
	if not self.itemEvents then
		self.itemEvents = CreateFrame("Frame")
		self.itemEvents:SetScript("OnEvent", function(_, event, itemID, success)
			-- Shift pressed or let go over an item: redraw its tooltip, so the game's compare
			-- tooltips (or the "You wear" line) come and go with it
			if event == "MODIFIER_STATE_CHANGED" then
				local owner = GameTooltip:IsShown() and GameTooltip:GetOwner()
				if owner and owner.isForeverLootItem and owner:GetScript("OnEnter") then
					owner:GetScript("OnEnter")(owner)
				end
				return
			end
			-- The server answers "no such item" for Classic items Forever removed; stop asking
			if success == false and itemID then ns.MarkNoServerData(itemID) end
			-- Swap a bundled tooltip for the game's own one when the item's data shows up
			if success and itemID and GameTooltip:IsShown() then
				local owner = GameTooltip:GetOwner()
				if owner and owner.isForeverLootItem and owner.itemID == itemID then
					owner:GetScript("OnEnter")(owner)
				end
			end
			if UI.pendingRefresh then return end
			UI.pendingRefresh = true
			C_Timer.After(0.25, function()
				UI.pendingRefresh = false
				for kind, spec in pairs(K.kinds) do
					local pool = spec.live and UI.pools[kind]
					if pool then
						for i = 1, UI.used[kind] or 0 do spec.fill(pool[i], pool[i].entry) end
					end
				end
			end)
		end)
	end
	if on then
		self.itemEvents:RegisterEvent("GET_ITEM_INFO_RECEIVED")
		self.itemEvents:RegisterEvent("MODIFIER_STATE_CHANGED")
	else
		self.itemEvents:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
		self.itemEvents:UnregisterEvent("MODIFIER_STATE_CHANGED")
	end
end

----------------------------------------------------------------------
-- Show / hide
----------------------------------------------------------------------
function UI:Show()
	self:Create()
	self.frame:Show()
	-- Jump to the dungeon you're standing in, once per visit, so browsing elsewhere isn't undone
	local here = ns.CurrentDungeon()
	local hereMode = here and (here.isRaid and "raids" or "dungeons")
	if here and here ~= self.lastAutoDungeon and self.modes[hereMode] then
		self.lastAutoDungeon = here
		self:SetMode(hereMode, true)
		self:Select(here)
	elseif not self.current then
		self:Select(self:Mode().Default())
	else
		-- what changed while it was closed (quests, skills, your bags) shows in the header too
		if not self:IsSearching() then self:ShowHeader(self.current) end
		self:Refresh()
	end
	-- On the page of the dungeon you're in, with one of its bosses targeted: that boss open
	if here and self.current and (self.current.parent or self.current) == here and self.mode == "instances"
		and not self:IsSearching()
		and not self.jumping then
		local boss = self:TargetedBoss(here)
		if boss then self:Jump(self:BossTarget(here, boss), true) end
	end
	if SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_OPEN then PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN) end
end

-- Leaving the dungeon the window last jumped to (any loading screen out of it) makes the next visit
-- a new one, which jumps to it again
local visits = CreateFrame("Frame")
visits:RegisterEvent("PLAYER_ENTERING_WORLD")
visits:SetScript("OnEvent", function()
	if UI.lastAutoDungeon and ns.CurrentDungeon() ~= UI.lastAutoDungeon then UI.lastAutoDungeon = nil end
end)

function UI:Hide()
	if self.frame and self.frame:IsShown() then
		self.frame:Hide()
		if SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_CLOSE then PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE) end
	end
end

function UI:Toggle()
	if self.frame and self.frame:IsShown() then
		self:Hide()
	else
		self:Show()
	end
end

----------------------------------------------------------------------
-- Getting around: jumps to where an item comes from (and to a quest, a boss, the other tab's
-- page), Back, and where each page was left
----------------------------------------------------------------------
-- How far each page was scrolled this session: [mode][entry] = offset
UI.scrolls = {}
-- The places jumps left, newest last, for Back
UI.backStack = {}
local BACK_MAX = 30
local FLASH_TIME, FLASH_ALPHA = 1.5, 0.3

-- Leaving a page (for another, another tab or search results): keeps its scroll for when it's
-- shown again. Select sets UI.page once a page is drawn.
function UI:RememberScroll()
	local page = self.page
	if not (page and self.loot) then return end
	self.page = nil
	local byEntry = self.scrolls[page.mode]
	if not byEntry then
		byEntry = {}
		self.scrolls[page.mode] = byEntry
	end
	byEntry[page.entry] = self.loot:GetVerticalScroll()
end

-- Where you are, for Back: the tab and its entry, the search (text, dropdowns, the entry it's
-- narrowed to, the groups open), and how far the page and the list are scrolled
function UI:Place()
	local f, open = self.filter, nil
	if self:IsSearching() then
		open = {}
		for id, on in pairs(self.searchSections) do open[id] = on end
	end
	return { mode = self.mode, entry = self.current, text = f.text, slot = f.slot, kind = f.kind, focus = f.focus,
		open = open, page = self.loot:GetVerticalScroll(), list = self.list:GetVerticalScroll() }
end

function UI:PushBack()
	if not self.frame then return end
	local stack = self.backStack
	stack[#stack + 1] = self:Place()
	if #stack > BACK_MAX then table.remove(stack, 1) end
	self:UpdateBackButton()
end

-- Where Back goes, for its tooltip
function UI:BackLabel()
	local place = self.backStack[#self.backStack]
	if not place then return "" end
	if place.open then return "the search results" end
	return (place.entry and place.entry.name) or (self.modes[place.mode] and self.modes[place.mode].tab) or ""
end

function UI:GoBack()
	local place = table.remove(self.backStack)
	if not (place and self.modes[place.mode]) then
		self:UpdateBackButton()
		return
	end
	self:CloseMenu()
	self:ClearSearchFocus()
	self:RememberScroll()
	self:SetMode(place.mode, true)
	local f = self.filter
	f.text, f.slot, f.kind, f.focus = place.text, place.slot, place.kind, place.focus
	self.searchBox:SetText(f.text)
	self:UpdateFilterButtons()
	if self:IsSearching() then
		wipe(self.searchSections)
		for id, on in pairs(place.open or {}) do self.searchSections[id] = on end
		self.current = place.entry
		self:RenderSearch()
		self.loot:ScrollTo(place.page)
	else
		wipe(self.searchSections)
		self:Select(place.entry or self:Mode().Default(), place.page)
	end
	self.list:ScrollTo(place.list)
	self:UpdateBackButton()
end

-- Back sits at the header's right, left of Clear search while that shows
function UI:UpdateBackButton()
	local h = self.header
	if not (h and h.back) then return end
	h.back:ClearAllPoints()
	if h.clear:IsShown() then
		h.back:SetPoint("RIGHT", h.clear, "LEFT", -6, 0)
	else
		h.back:SetPoint("TOPRIGHT", -22, -12)
	end
	h.back:SetShown(#self.backStack > 0)
end

-- The row a jump lands on lights up for a moment, with the list's own line
function UI:Flash(e)
	local f = self.flash
	if not f then
		f = CreateFrame("Frame", nil, self.loot.content)
		f:SetFrameLevel(self.loot.content:GetFrameLevel() + 10)
		LineGlow(f, "OVERLAY", FLASH_ALPHA)
		f:SetScript("OnUpdate", function(self, elapsed)
			self.t = self.t + elapsed
			if self.t >= FLASH_TIME then
				self:Hide()
				return
			end
			self:SetAlpha(math.min(1, (FLASH_TIME - self.t) / 0.8))
		end)
		self.flash = f
	end
	f:ClearAllPoints()
	f:SetPoint("TOPLEFT", 0, -e.y)
	f:SetSize(self.contentWidth, e.h)
	f.t = 0
	f.entry = e
	f:SetAlpha(1)
	f:Show()
end

function UI:HideFlash()
	if self.flash then self.flash:Hide() end
end

-- Goes down a page's entries: visit(entry, isHeader, around, outer) gets each one with the section
-- it's in (`around`) and, when that section sits inside another one (a boss in its wing, a quest
-- in the Quests section), that one too (`outer`). A wing is never inside anything; the bosses and
-- quests after one are in it. Stops when visit returns true.
local function WalkPage(entries, ids, visit)
	local isHeader = {}
	for _, id in ipairs(ids or {}) do isHeader[id] = true end
	local header, wing
	for _, e in ipairs(entries or {}) do
		local id = type(e.data) == "table" and e.data.id
		if id and isHeader[id] then
			if e.kind == "wing" then wing = nil end
			if visit(e, true, wing) then return end
			header = e
			if e.kind == "wing" then wing = e end
		elseif visit(e, false, header, header ~= wing and wing or nil) then
			return
		end
	end
end

-- Draws a page with every section open, without showing it, to see where a row is on it
local function Probe(self, mode, entry)
	local sections, searchSections = self.sections, self.searchSections
	local entries, y, ids = self.entries, self.contentY, self.sectionIds
	local open = setmetatable({}, { __index = function() return true end })
	self.sections, self.searchSections = open, open
	self:BeginContent()
	local ok, err = pcall(mode.Render, self, entry)
	local page, pageIds = self.entries, self.sectionIds
	self.sections, self.searchSections = sections, searchSections
	self.entries, self.contentY, self.sectionIds = entries, y, ids
	if not ok then error(err, 0) end
	return page, pageIds
end

-- Where a jump lands: the row target.row picks (the one under the section target.prefer likes,
-- when there are several: an item two bosses drop), else the section target.header picks (a boss
-- whose drops the filters hide: its own note says so). Returns what to look for on the page, and
-- the sections to open on the way there.
local function Locate(self, target)
	local entries, ids = Probe(self, self:Mode(), target.entry)
	local row, head
	WalkPage(entries, ids, function(e, isHeader, around, outer)
		if isHeader then
			if not head and target.header and target.header(e) then head = { e = e, around = around } end
		elseif target.row and target.row(e) then
			local liked = target.prefer ~= nil and target.prefer(around) == true
			if not row or (liked and not row.liked) then row = { e = e, around = around, outer = outer, liked = liked } end
		end
	end)
	if row then
		local under = row.around and row.around.data.id
		return { row = target.row, under = under }, { under, row.outer and row.outer.data.id }
	elseif head then
		return { id = head.e.data.id }, { head.e.data.id, head.around and head.around.data.id }
	end
	return nil, {}
end

-- Opens a place: target.mode (a tab) on target.entry, with the sections on the way to a row
-- opened, that row scrolled to and lit for a moment. The row is target.row's (see Locate), or the
-- section with the id target.id. A jump can be undone with Back, unless `noBack`.
function UI:Jump(target, noBack)
	if not (target and target.entry and self.modes[target.mode]) then return false end
	-- (a copy: the tab a part is on, and the page it lands on, are filled in below)
	local copy = {}
	for k, v in pairs(target) do copy[k] = v end
	target = copy
	target.mode = self.parentOf[target.mode] or target.mode
	-- (a jump that opens the window has no page to go back to)
	local wasShown = self.frame and self.frame:IsShown()
	if not wasShown then
		self.jumping = true
		self:Show()
		self.jumping = nil
	end
	if wasShown and not noBack then self:PushBack() end
	self:CloseMenu()
	self:ClearSearchFocus()
	if self:IsSearching() then
		self:ResetFilter()
		wipe(self.searchSections)
	end
	self:SetMode(target.mode, true)
	-- a dungeon with wing pages: the wing the target is in (its boss's), else Select's pick
	local PageFor = self:Mode().PageFor
	if PageFor then target.entry = PageFor(target.entry, target.wing) end
	local want, path = nil, {}
	-- (the sections a target section is inside: a quest in the Quests section)
	for _, id in ipairs(target.open or {}) do self.sections[id] = true end
	if target.id then
		want, path = { id = target.id }, { target.id }
	elseif target.row or target.header then
		want, path = Locate(self, target)
	end
	for _, id in ipairs(path) do self.sections[id] = true end
	-- a page opened for a row starts at its top; one opened for itself where it was left
	self:Select(target.entry, (target.id or target.row or target.header) and 0 or nil)
	local hit
	if want then
		WalkPage(self.entries, self.sectionIds, function(e, isHeader, around)
			if want.id then
				if isHeader and e.data.id == want.id then
					hit = { e = e }
					return true
				end
			elseif not isHeader and want.row(e) and (around and around.data.id) == want.under then
				hit = { e = e, header = around }
				return true
			end
		end)
	end
	if hit then
		-- the row with its boss (or quest, or list) above it when they fit, else a third of the way down
		local e, view = hit.e, self.loot:GetHeight()
		if not view or view < 50 then view = HEIGHT end
		local top = e.y
		if hit.header then
			top = (e.y + e.h - hit.header.y <= view - 8) and hit.header.y or (e.y - math.floor(view / 3))
		end
		self.loot:ScrollTo(top)
		self:Paint()
		self:Flash(e)
	end
	return true
end

-- Item sources in the order a jump picks them: a boss, then a quest, trash, a drop no site has
-- tied to a boss, a recipe, a PvP vendor
local SOURCE_ORDER = { boss = 1, quest = 2, trash = 3, unconfirmed = 4, craft = 5, pvp = 6 }

-- The tab a source is on
local function SourceMode(s)
	if s.kind == "craft" then return "professions" end
	if s.kind == "pvp" then return "pvp" end
	return s.instance.isRaid and "raids" or "dungeons"
end

-- How well a source fits where a row is listed: `near` is the instance, boss, quest, profession or
-- PvP list the row sits under
local function Nearness(s, near)
	if not near then return 0 end
	local n = 0
	if near.instance and s.instance == near.instance then n = n + 2 end
	if near.boss and s.boss and s.boss.name == near.boss then n = n + 1 end
	if near.quest and s.quest == near.quest then n = n + 1 end
	if near.profession and s.profession == near.profession then n = n + 2 end
	if near.pvp and s.entry == near.pvp then n = n + 2 end
	return n
end

-- Where an item comes from, best first: those open to you (quests your faction, race and class can
-- take, your side's PvP vendors), the ones near `near` before the rest
function UI:SourcesFor(itemID, near)
	local list = {}
	for i, s in ipairs(ns.SourcesOf(itemID)) do
		if SOURCE_ORDER[s.kind] and self.modes[SourceMode(s)]
			and not (s.kind == "quest" and not ns.QuestOpenToMe(s.quest))
			and not (s.kind == "pvp" and not ns.PvPForMe(s.section)) then
			list[#list + 1] = { s = s, i = i, near = Nearness(s, near) }
		end
	end
	table.sort(list, function(a, b)
		if a.near ~= b.near then return a.near > b.near end
		if a.s.kind ~= b.s.kind then return SOURCE_ORDER[a.s.kind] < SOURCE_ORDER[b.s.kind] end
		if (a.s.pct or 0) ~= (b.s.pct or 0) then return (a.s.pct or 0) > (b.s.pct or 0) end
		return a.i < b.i
	end)
	local out = {}
	for i, x in ipairs(list) do out[i] = x.s end
	return out
end

-- A jump to one source of an item: its tab and page, the item's row there (under its boss, its
-- quest, its vendor's list, or the recipe), and what a click line calls it
function UI:SourceTarget(s, itemID)
	local t = { mode = SourceMode(s) }
	local function IsItem(e) return e.kind == "item" and e.data.itemID == itemID end
	if s.kind == "craft" then
		t.entry, t.label = s.profession, s.profession.name
		t.row = function(e) return e.kind == "recipe" and e.data.recipe == s.recipe end
	elseif s.kind == "pvp" then
		local name = s.section.name
		local function Mine(h) return h ~= nil and type(h.data.text) == "string" and h.data.text:sub(1, #name) == name end
		t.entry, t.row, t.prefer, t.header = s.entry, IsItem, Mine, Mine
		t.label = s.entry.kind == "rep" and (s.entry.name .. ", " .. name) or name
	elseif s.kind == "quest" then
		local function Mine(h) return h ~= nil and h.data.quest == s.quest end
		t.entry, t.row, t.prefer, t.header, t.label = s.instance, IsItem, Mine, Mine, s.quest.name
	else
		local d, b = s.instance, s.boss
		local function Mine(h) return h ~= nil and h.kind == "boss" and h.data.name == b.name end
		t.entry, t.row, t.prefer, t.header, t.wing = d, IsItem, Mine, Mine, b.wing
		t.label = (s.kind == "boss" and b.name) or (s.kind == "trash" and (d.name .. " (trash)")) or d.name
	end
	return t
end

function UI:RevealTarget(itemID, near)
	local s = self:SourcesFor(itemID, near)[1]
	return s and self:SourceTarget(s, itemID) or nil
end

-- Opens the place an item comes from (/fl with a linked item); false when nothing lists it
function UI:Reveal(itemID)
	local t = self:RevealTarget(itemID)
	if not t then return false end
	return self:Jump(t)
end

-- What a row is listed under (an item the wishlist files under a dungeon, a set piece's source):
-- the row's own place (search results know theirs), else the section it's in and the source it names
function UI:RowPlace(data)
	if type(data) ~= "table" then return nil end
	if data.place then return data.place end
	local header
	WalkPage(self.entries, self.sectionIds, function(e, isHeader, around)
		if e.data == data then
			header = around
			return true
		end
	end)
	local near, id = {}, header and header.data.id or ""
	local key = id:match("^s?:?w:d:(.+)$")
	if key then near.instance = ns.DungeonByKey[key] end
	key = id:match("^s?:?w:p:(.+)$")
	if key then near.profession = ns.ProfessionByKey[key] end
	key = id:match("^s?:?w:v:(.+)$") or id:match("^s:pvp:(.+)$")
	for _, e in ipairs(key and ns.PvP or {}) do
		if e.key == key then near.pvp = e end
	end
	local boss = type(data.first) == "string" and data.first or (type(data.source) == "string" and data.source) or nil
	near.boss = boss and (boss:gsub(" %+%d+$", "")) or nil
	return near
end

-- On a PvP list, a Premier epic upgrade's row goes to the Seal that makes it, and a Seal's row to
-- the upgrade it makes for your class
local CLASS_BITS = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024 }
function UI:PvPPairTarget(itemID)
	local up = ns.PvPUpgrade and ns.PvPUpgrade[itemID]
	if up then
		local t = up[2] and self:RevealTarget(up[2])
		if t then t.label = (ns.ItemDisplay(up[2])) end
		return t
	end
	local class = K.PlayerClass()
	local bit = class and CLASS_BITS[class]
	for pass = 1, 2 do
		for _, e in ipairs(ns.PvP or {}) do
			for _, s in ipairs(e.kind == "upgrade" and e.sections or {}) do
				if ns.PvPForMe(s) and (pass == 2 or s.class == bit) then
					for _, id in ipairs(s.items) do
						local u = ns.PvPUpgrade[id]
						if u and u[2] == itemID then return self:SourceTarget({ kind = "pvp", entry = e, section = s }, id) end
					end
				end
			end
		end
	end
end

-- The tabs whose pages list an item where it comes from: a boss's loot, a quest's rewards, a recipe
local HOME_TABS = { instances = true, professions = true }

-- Where a click on an item row goes: nothing (its Wowhead link) on its own page; from anywhere else
-- (search results, a set's pieces, the wishlist) the place it comes from
function UI:ItemClickTarget(row)
	local itemID = row and row.itemID
	if not itemID then return nil end
	local onPage = self.current ~= nil and not self:IsSearching()
	if onPage and HOME_TABS[self.mode] then return nil end
	if onPage and self:Part() == "pvp" then return self:PvPPairTarget(itemID) end
	return self:RevealTarget(itemID, self:RowPlace(row.entry))
end

-- The line at the bottom of an item row's tooltip that says where a click goes
function K.AddClickNote(row)
	local t = UI:ItemClickTarget(row)
	if t and t.label then
		GameTooltip:AddLine("Click: go to " .. t.label, C.silver[1], C.silver[2], C.silver[3], true)
	end
end

-- The boss of the dungeon you're in that you have targeted; none in combat, or when the game keeps
-- the target's id secret
function UI:TargetedBoss(here)
	if InCombatLockdown() then return nil end
	local guid = UnitGUID("target")
	if guid == nil or (issecretvalue and issecretvalue(guid)) or type(guid) ~= "string" then return nil end
	local kind, _, _, _, _, npc = strsplit("-", guid)
	local boss = (kind == "Creature" or kind == "Vehicle") and ns.BossByNPC[tonumber(npc) or 0] or nil
	if not boss then
		local name = UnitName and UnitName("target")
		if name ~= nil and not (issecretvalue and issecretvalue(name)) and type(name) == "string" then
			for _, b in ipairs(here.bosses) do
				if b.name == name then boss = b end
			end
		end
	end
	if boss and boss.dungeon == here and not (boss.trash or boss.unconfirmed) then return boss end
end

function UI:BossTarget(d, boss)
	return { mode = d.isRaid and "raids" or "dungeons", entry = d, wing = boss.wing, label = boss.name,
		header = function(e) return e.kind == "boss" and e.data.name == boss.name end }
end

-- Every word of every item name, so a word like "shadow" stays a search, not Shadowfang Keep
local itemWords
local function IsItemWord(word)
	if not itemWords then
		itemWords = {}
		for _, entry in pairs(ns.Items) do
			for w in Simplify(entry[1]):gmatch("%S+") do itemWords[w] = true end
		end
	end
	return itemWords[word] == true
end

-- The one dungeon, wing or raid some words name: its short name ("brd", "lbrs"), its name or another
-- name of it, or the start of one of those ("strat", "blackrock dep", "dire maul e"). A name that fits
-- a dungeon's wing and the dungeon is the wing; one that fits several wings of a dungeon is the
-- dungeon. Nil for none, or several.
function UI:InstanceNamed(text)
	local key = ns.Normalize(text)
	if key == "" then return nil end
	local loose = #key >= 4 and not IsItemWord(Simplify(text):match("^%s*(.-)%s*$"))
	local exact, starts = {}, {}
	local function Try(place, short, names)
		local hit
		for _, name in ipairs(names) do
			local n = ns.Normalize(name)
			if n == key then hit = "exact" elseif not hit and loose and n:sub(1, #key) == key then hit = "starts" end
		end
		if short and short:lower() == key then hit = "exact" end
		if hit == "exact" then exact[#exact + 1] = place elseif hit then starts[#starts + 1] = place end
	end
	for _, list in ipairs({ ns.Dungeons, ns.Raids or {} }) do
		for _, d in ipairs(list) do
			local names = { d.name }
			for _, a in ipairs(d.aliases or {}) do names[#names + 1] = a end
			Try(d, d.key, names)
			for _, page in ipairs(d.pages or {}) do
				local pageNames = { page.name }
				for _, a in ipairs(page.aliases) do pageNames[#pageNames + 1] = a end
				Try(page, nil, pageNames)
			end
		end
	end
	local hits = #exact > 0 and exact or starts
	if #hits == 0 then return nil end
	-- one wing, maybe with its dungeon: the wing
	local wings = {}
	for _, h in ipairs(hits) do if h.parent then wings[#wings + 1] = h end end
	if #wings == 1 then
		for _, h in ipairs(hits) do
			if h ~= wings[1] and h ~= wings[1].parent then return nil end
		end
		return wings[1]
	end
	-- else everything named is one dungeon (or its wings), or it's no one place
	local found
	for _, h in ipairs(hits) do
		local d = h.parent or h
		if found and found ~= d then return nil end
		found = d
	end
	return found
end

-- Opens a dungeon, wing or raid on the Instances tab
function UI:OpenInstance(d)
	return self:Jump({ mode = d.isRaid and "raids" or "dungeons", entry = d })
end

-- The words a dungeon or raid answers to in a search: its names, and with a boss that boss's wing
-- and (a real boss, not trash) name
local placeWords = {}
function K.PlaceWords(d, boss)
	local key = boss or d
	local words = placeWords[key]
	if words then return words end
	local parts = { d.key, d.name }
	-- a boss on a wing page answers to that wing's names (not another wing's: "lbrs" isn't Rend)
	local page = boss and ns.WingPageOf(d, boss.wing)
	for _, a in ipairs(page and page.aliases or d.aliases or {}) do parts[#parts + 1] = a end
	if page then parts[#parts + 1] = page.name end
	if boss then
		if boss.wing then parts[#parts + 1] = boss.wing end
		if not (boss.trash or boss.unconfirmed) then parts[#parts + 1] = boss.name end
	end
	words = Simplify(table.concat(parts, " "))
	placeWords[key] = words
	return words
end

----------------------------------------------------------------------
-- The Instances tab's two parts: one view over ns.Dungeons and one over ns.Raids
----------------------------------------------------------------------
local function ByLevel(a, b)
	if a.minLevel ~= b.minLevel then return a.minLevel < b.minLevel end
	if a.maxLevel ~= b.maxLevel then return a.maxLevel < b.maxLevel end
	return a.name < b.name
end

-- Every dungeon, whole (quests, the wishlist)
local function SortedDungeons()
	local list = {}
	for _, d in ipairs(ns.Dungeons) do list[#list + 1] = d end
	table.sort(list, ByLevel)
	return list
end
K.SortedDungeons = SortedDungeons

-- The Instances tab's dungeon pages: each dungeon, a dungeon with wing pages as its wings, by level.
-- `whole` adds those dungeons themselves too, for the search's group of what drops in any wing.
local function DungeonPages(whole)
	local list = {}
	for _, d in ipairs(ns.Dungeons) do
		if d.pages then
			for _, page in ipairs(d.pages) do list[#list + 1] = page end
			if whole then list[#list + 1] = d end
		else
			list[#list + 1] = d
		end
	end
	table.sort(list, ByLevel)
	return list
end
K.DungeonPages = DungeonPages

-- The Instances tab's page for `d`: the dungeon, or for one with wing pages the page of `wing` (a
-- boss's), else the wing you're in, else the one you last had open, else the one for your level
local lastPageOf = {}
local function PageFor(d, wing)
	if not d then return nil end
	if d.wing and (not wing or wing == d.wing) then return d end
	d = d.parent or d
	if not d.pages then return d end
	local page = ns.WingPageOf(d, wing) or ns.WingPageOf(d, ns.WingHere(d)) or lastPageOf[d]
	if page then return page end
	local saved = ns.PageByID[ns.db.lastDungeon or ""]
	if saved and saved.parent == d then return saved end
	local level, gap = UnitLevel("player") or 1, nil
	for _, p in ipairs(d.pages) do
		local off = math.abs(level - (p.minLevel + p.maxLevel) / 2)
		if level < p.minLevel or level > p.maxLevel then off = off + 100 end
		if not gap or off < gap then page, gap = p, off end
	end
	return page
end
K.PageFor = PageFor

-- Raids keep their Data.lua order: Forever's own first, then the Classic ones by release
local function SortedRaids()
	local list = {}
	for _, r in ipairs(ns.Raids or {}) do list[#list + 1] = r end
	return list
end
K.SortedRaids = SortedRaids

-- "Level 60" or "Levels 13-18"
local function LevelText(d)
	if d.minLevel == d.maxLevel then return "Level " .. d.minLevel end
	return "Levels " .. d.minLevel .. "-" .. d.maxLevel
end
K.LevelText = LevelText

-- Items the player has looted that the bundled table doesn't list yet
local function LearnedFor(dungeon, keys, known)
	local byDungeon = ns.db.learned[dungeon.key]
	local items, counts = {}, {}
	if not byDungeon then return items, counts end
	for _, key in ipairs(keys) do
		local bucket = byDungeon[key]
		if bucket then
			for itemID, count in pairs(bucket.items) do
				if not known[itemID] and not counts[itemID] then
					items[#items + 1] = itemID
				end
				if not known[itemID] then counts[itemID] = (counts[itemID] or 0) + count end
			end
		end
	end
	table.sort(items)
	return items, counts
end

-- A section header's chevron, for whether the section is open
local function SetSectionIcon(icon, id)
	SetChevron(icon, not UI:IsCollapsed(id))
end

-- What a click on a section header does: open or close it, or with Shift every section
local function SectionClick(self)
	if IsShiftKeyDown() then
		UI:ToggleAllSections()
	else
		UI:ToggleSection(self.sectionId)
	end
end
K.SectionClick, K.SetSectionIcon, K.Card, K.SetChevron = SectionClick, SetSectionIcon, Card, SetChevron

-- "Click to see its loot." and the rest of a header's hint
local function SectionHint(id, what)
	return (UI:IsCollapsed(id) and ("Click to see " .. what .. ".") or "Click to close it.") ..
		" Shift-click opens or closes every section."
end
K.SectionHint = SectionHint

-- Boss bar: the boss's portrait from the Encounter Journal, its name, and how many drops it has.
-- Click it to see them.
local TRASH_ICON = "Interface\\Icons\\INV_Misc_Bag_10"
local SKULL_ICON = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
local UNCONFIRMED_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local function CreateBoss(parent, width)
	local b = Card(CreateFrame("Button", nil, parent))
	b:SetSize(width, BOSS_H)
	b.isForeverLootRow = true
	b:RegisterForClicks("LeftButtonUp")
	b.portrait = b:CreateTexture(nil, "ARTWORK")
	b.portrait:SetSize(PORTRAIT_W, PORTRAIT_H)
	b.portrait:SetPoint("BOTTOMLEFT", 2, 2)
	-- a boss the journal has no portrait for: the game draws one from its model, round, in the
	-- thin gold ring Blizzard puts around boss portraits on its kill banner
	b.face = b:CreateTexture(nil, "ARTWORK")
	b.face:SetSize(34, 34)
	b.face:SetPoint("CENTER", b.portrait, "CENTER", 0, 1)
	b.faceMask = b:CreateMaskTexture()
	b.faceMask:SetAtlas("CircleMaskScalable")
	b.faceMask:SetAllPoints(b.face)
	b.face:AddMaskTexture(b.faceMask)
	b.ring = Atlas(b, "OVERLAY", "BossBanner-PortraitBorder")
	b.ring:SetSize(40, 40)
	b.ring:SetPoint("CENTER", b.face, "CENTER")
	-- trash and unconfirmed drops get an icon in the portrait's place
	b.badgeIcon = b:CreateTexture(nil, "ARTWORK")
	b.badgeIcon:SetSize(30, 30)
	b.badgeIcon:SetPoint("CENTER", b.portrait, "CENTER")
	b.badgeIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	-- its level in the portrait's corner: a number in the quest log's color for how hard it is
	-- for you, or the target frame's skull for a boss the game shows as "??"
	b.levelPlate = b:CreateTexture(nil, "ARTWORK", nil, 7)
	b.levelPlate:SetColorTexture(0, 0, 0, 0.8)
	b.levelPlate:SetPoint("BOTTOMRIGHT", b.portrait, "BOTTOMRIGHT")
	b.levelPlate:SetHeight(14)
	b.level = Text(b, "GameFontNormalSmall", "CENTER")
	b.level:SetPoint("CENTER", b.levelPlate, "CENTER", 0, 0)
	b.skull = b:CreateTexture(nil, "OVERLAY", nil, 7)
	b.skull:SetTexture(SKULL_ICON)
	b.skull:SetSize(12, 12)
	b.skull:SetPoint("CENTER", b.levelPlate, "CENTER")
	b.name = Text(b, "GameFontHighlightMed2")
	b.name:SetPoint("LEFT", BOSS_TEXT_X, 0)
	b.tag = Text(b, "GameFontHighlightSmall", "RIGHT")
	b.tag:SetPoint("RIGHT", TEXT_RIGHT, 0)
	b.name:SetPoint("RIGHT", b.tag, "LEFT", -10, 0)
	SetTextColor(b.tag, C.grey)
	b:SetScript("OnEnter", function(self)
		if not self.sectionId then return end
		ShowHint(self, self.boss.name, SectionHint(self.sectionId, "its loot"))
	end)
	b:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	b:SetScript("OnClick", SectionClick)
	return b
end

-- data: id (none for a boss that doesn't open), name, tag, trash, unconfirmed, and empty for a boss
-- whose drops the filters all hide: its name dimmed, no plus, and it doesn't open (its count says why)
local DISC = { 0.05, 0.04, 0.03, 0.9 }
K.RegisterKind("boss", CreateBoss, function(b, d)
	b.sectionId = d.id
	b.boss = { name = d.name }
	b.name:SetText(d.name)
	SetTextColor(b.name, d.empty and C.grey or C.white)
	b.tag:SetText(d.tag or "")
	b:EnableMouse(d.id ~= nil)
	b.icon:SetShown(d.id ~= nil)
	if d.id then SetSectionIcon(b.icon, d.id) end
	-- the journal's portrait; else one the game draws from the boss's model, round, in its ring;
	-- else the ring around a dark disc with the boss's level in it; else (no level either) nothing
	local icon = d.trash and TRASH_ICON or (d.unconfirmed and UNCONFIRMED_ICON) or nil
	local art = not icon and ns.BossArt and ns.BossArt[d.name]
	local model = not icon and not art and SetPortraitTextureFromCreatureDisplayID and ns.BossModel and ns.BossModel[d.name]
	local level = (not icon and ns.BossLevelOf) and ns.BossLevelOf(d.name) or nil
	local disc = not icon and not art and not model and level ~= nil
	b.badgeIcon:SetShown(icon ~= nil)
	b.face:SetShown((model or disc) and true or false)
	b.ring:SetShown((model or disc) and true or false)
	b.portrait:SetShown(art and true or false)
	if icon then
		b.badgeIcon:SetTexture(icon)
	elseif model then
		SetPortraitTextureFromCreatureDisplayID(b.face, model)
	elseif disc then
		b.face:SetColorTexture(DISC[1], DISC[2], DISC[3], DISC[4])
	elseif art then
		b.portrait:SetTexture(art)
	end
	-- its level: on a plate in the portrait's corner, or in the middle of the disc
	local skull = level == -1
	b.levelPlate:SetShown(level ~= nil and not disc)
	b.skull:SetShown(skull)
	b.level:SetShown(level ~= nil and not skull)
	local at = disc and b.face or b.levelPlate
	b.level:SetPoint("CENTER", at, "CENTER", 0, 0)
	b.skull:SetPoint("CENTER", at, "CENTER", 0, 0)
	if skull then
		b.levelPlate:SetWidth(18)
	elseif level then
		local text = tostring(level)
		b.level:SetFontObject(Font(disc and "GameFontNormal" or "GameFontNormalSmall"))
		b.level:SetText(text)
		-- a range is colored by its top
		SetTextColor(b.level, DifficultyColor(tonumber(text:match("(%d+)$"))))
		b.levelPlate:SetWidth(math.ceil(b.level:GetStringWidth()) + 8)
	end
end)

----------------------------------------------------------------------
-- Quest rows: a quest's status as the quest log and quest givers show it, and the lines under
-- it (where it starts, the quests before it)
----------------------------------------------------------------------
local QUEST_ICON = "Interface\\GossipFrame\\AvailableQuestIcon"
local QLINE_H = 20

-- A yellow "!" you can pick up, a grey one you can't yet, a "?" in your log (yellow when it's
-- ready to turn in), a check when it's done, a cross when it isn't for you
local function SetQuestIcon(tex, status, complete)
	tex:SetDesaturated(false)
	tex:SetAlpha(1)
	if status == "done" then
		tex:SetAtlas("common-icon-checkmark")
	elseif status == "closed" or status == "other" then
		tex:SetAtlas("common-icon-redx")
		tex:SetAlpha(0.8)
	else
		-- a pooled texture keeps an atlas's crop after SetTexture
		tex:SetTexture(status == "active" and (complete and "Interface\\GossipFrame\\ActiveQuestIcon"
			or "Interface\\GossipFrame\\IncompleteQuestIcon") or QUEST_ICON)
		tex:SetTexCoord(0, 1, 0, 1)
		if status ~= "ready" and status ~= "active" and status ~= nil then
			-- not yet: earlier quests, level, reputation, skill
			tex:SetDesaturated(true)
			tex:SetAlpha(0.75)
		end
	end
end
K.SetQuestIcon = SetQuestIcon

-- The quests before one you haven't done yet
local function StepsLeft(id)
	local left = 0
	for _, step in ipairs(id and ns.QuestChain(id) or {}) do
		if ns.QuestStatus(step) ~= "done" then left = left + 1 end
	end
	return left
end

-- Reputation standings by where they start, and their names in your language
local STANDINGS = { { 42000, 8 }, { 21000, 7 }, { 9000, 6 }, { 3000, 5 }, { 0, 4 }, { -3000, 3 }, { -6000, 2 } }
local STANDING_NAMES = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
local function StandingName(rep)
	local reaction = 1
	for _, s in ipairs(STANDINGS) do
		if rep >= s[1] then reaction = s[2] break end
	end
	return _G["FACTION_STANDING_LABEL" .. reaction] or STANDING_NAMES[reaction]
end

-- The game's name for a faction (in your language), or the bundled one for a faction you haven't met
local function FactionName(factionID)
	local d = C_Reputation and C_Reputation.GetFactionDataByID and C_Reputation.GetFactionDataByID(factionID)
	if d and d.name and d.name ~= "" then return d.name end
	return ns.QuestFactions and ns.QuestFactions[factionID] or ("faction " .. factionID)
end

local function SkillName(skillID)
	local s = C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID and C_SkillInfo.GetSkillLineInfoByID(skillID)
	return s and s.name and s.name ~= "" and s.name or ("skill " .. skillID)
end

-- "Available", "In your log", "3 quests first"... and its color
local function StatusText(status, detail, id, q)
	local info = id and ns.QuestInfo and ns.QuestInfo[id]
	if status == "ready" then return "Available", C.gold end
	if status == "active" then
		if detail then return "Ready to turn in", C.green end
		return "In your log", C.blue
	end
	if status == "done" then return "Done", C.grey end
	if status == "level" then
		return "At level " .. ((q and q.req) or (info and info.req) or "?"), C.red
	end
	if status == "rep" then return StandingName(detail[2]) .. " with " .. FactionName(detail[1]), C.red end
	if status == "skill" then return SkillName(detail[1]) .. " " .. detail[2], C.red end
	if status == "special" then return "Something else first", C.silver end
	if status == "locked" then
		if detail then return "Turn in its lead-in first", C.silver end
		local left = StepsLeft(id)
		return left > 0 and (Count(left, "quest") .. " first") or "Earlier quests first", C.silver
	end
	if status == "closed" then return "Closed", C.grey end
	if status == "other" then return "Not for you", C.grey end
	return nil
end
K.QuestStatusText = StatusText

-- A quest's name, by id
local function QuestName(id)
	local info = id and ns.QuestInfo and ns.QuestInfo[id]
	return info and info.name or ("quest " .. tostring(id))
end

-- Tooltip lines about how to get a quest: its status, where it starts and ends, what comes first
local function AddQuestHowTo(id, q)
	local status, detail = ns.QuestStatus(id, q)
	local text, color = StatusText(status, detail, id, q)
	if text then GameTooltip:AddLine(text, color[1], color[2], color[3]) end
	local info = id and ns.QuestInfo and ns.QuestInfo[id]
	if not info then return end
	local silver = C.silver
	if status == "closed" and detail then
		if info.crumb == detail then
			GameTooltip:AddLine("It leads to " .. QuestName(detail) .. ", which you've taken or can't take.", silver[1], silver[2], silver[3], true)
		else
			GameTooltip:AddLine("You took " .. QuestName(detail) .. " instead.", silver[1], silver[2], silver[3], true)
		end
	elseif status == "closed" then
		GameTooltip:AddLine("You can't take it any more.", silver[1], silver[2], silver[3], true)
	elseif status == "locked" and detail then
		GameTooltip:AddLine("Turn in " .. QuestName(detail) .. " first.", silver[1], silver[2], silver[3], true)
	elseif status == "rep" then
		GameTooltip:AddLine("Needs " .. text .. ".", silver[1], silver[2], silver[3], true)
	elseif status == "skill" then
		GameTooltip:AddLine("Needs " .. text .. ".", silver[1], silver[2], silver[3], true)
	elseif status == "special" then
		GameTooltip:AddLine("It needs something the addon can't check, like a buff or an item. Its Wowhead page says what.",
			silver[1], silver[2], silver[3], true)
	end
	if info.from then
		local line = info.from[1] == "item" and ("Starts from an item: " .. info.from[2]) or ("Starts: " .. ns.QuestGiverText(info.from))
		GameTooltip:AddLine(line, C.white[1], C.white[2], C.white[3], true)
	end
	if info.to then
		GameTooltip:AddLine("Turn in: " .. ns.QuestGiverText(info.to), C.white[1], C.white[2], C.white[3], true)
	end
	if info.crumb and status ~= "done" then
		GameTooltip:AddLine("A lead-in to " .. QuestName(info.crumb) .. ".", silver[1], silver[2], silver[3], true)
	end
	local chain = ns.QuestChain(id)
	if #chain > 0 and status ~= "done" then
		local left = StepsLeft(id)
		GameTooltip:AddLine(Count(#chain, "quest") .. " before it" .. (left < #chain and (", " .. (#chain - left) .. " done") or "") .. ".",
			silver[1], silver[2], silver[3], true)
		local nextStep = ns.QuestNextSteps(id, q)[1]
		if nextStep and nextStep.id ~= id then
			local s = ns.QuestInfo[nextStep.id]
			local line
			if nextStep.status == "active" then
				local to = s and (s.to or s.from)
				line = "In your log: " .. QuestName(nextStep.id) .. (to and to[1] ~= "item" and (", turn in to " .. ns.QuestGiverText(to)) or "")
			else
				local from = s and s.from
				line = "Next: " .. QuestName(nextStep.id) .. (from and (from[1] == "item" and (" (from the item " .. from[2] .. ")")
					or (" from " .. ns.QuestGiverText(from))) or "")
			end
			GameTooltip:AddLine(line, C.gold[1], C.gold[2], C.gold[3], true)
		end
	end
end
K.AddQuestHowTo = AddQuestHowTo

-- Where a quest's name starts on its bar (after its status mark): its details and reward rows
-- line up there, on an instance's page
K.QUEST_DETAIL_X = STATUS_X + 22

-- Where a quest starts, in a word: its quest giver's zone, or "From an item" (nil when unknown)
local function QuestStartZone(id)
	local info = id and ns.QuestInfo and ns.QuestInfo[id]
	local from = info and info.from
	if not from then return nil end
	if from[1] == "item" then return "From an item" end
	return ns.MapName(from[3])
end
K.QuestStartZone = QuestStartZone

-- A quest's words on its bar: where it starts when you can pick it up (the "!" already says
-- you can), else where it stands for you ("In your log", "3 quests first"...). Tooltips keep
-- StatusText's full words.
local function QuestTagText(status, detail, id, q)
	if status == "ready" then
		local zone = QuestStartZone(id)
		if zone then return zone, C.gold end
	end
	return StatusText(status, detail, id, q)
end
K.QuestTagText = QuestTagText

local function QuestTag(q)
	local status, detail = ns.QuestStatus(q.id, q)
	local text, color = QuestTagText(status, detail, q.id, q)
	return text and ns.Colorize(color, text) or ""
end
K.QuestTag = QuestTag

-- Quest bar: its status mark, and the name colored by how hard the quest is for you, as in the
-- quest log. A section header: click it for where it starts and its rewards (item rows),
-- right-click for the quest's Wowhead link.
local function CreateQuest(parent, width)
	local b = Card(CreateFrame("Button", nil, parent))
	b:SetSize(width, QUEST_H)
	b.isForeverLootRow = true
	b:RegisterForClicks("LeftButtonUp")
	-- the card's plus or minus opens it; the quest's status mark is at its left
	b.toggle = b.icon
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(16, 16)
	b.icon:SetPoint("LEFT", STATUS_X, 0)
	b.icon:SetTexture(QUEST_ICON)
	b.tag = Text(b, "GameFontHighlightSmall", "RIGHT")
	b.tag:SetPoint("RIGHT", -28, 0)
	SetTextColor(b.tag, C.silver)
	b.name = Text(b, "GameFontNormal")
	b.name:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
	b.name:SetPoint("RIGHT", b.tag, "LEFT", -10, 0)
	b:SetScript("OnEnter", function(self)
		local q = self.quest
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(q.name, C.white[1], C.white[2], C.white[3])
		local level = {}
		if q.level then level[#level + 1] = "Level " .. q.level end
		if q.req then level[#level + 1] = "requires level " .. q.req end
		if #level > 0 then GameTooltip:AddLine(table.concat(level, ", "), C.gold[1], C.gold[2], C.gold[3]) end
		GameTooltip:AddLine(ns.QUEST_SIDES[q.side] and (ns.QUEST_SIDES[q.side] .. " only") or "Alliance and Horde",
			C.gold[1], C.gold[2], C.gold[3])
		local choices = #(q.choices or {})
		if choices > 1 then GameTooltip:AddLine("Choose one of " .. choices .. " rewards.", C.gold[1], C.gold[2], C.gold[3]) end
		for _, change in ipairs(q.changes or {}) do
			GameTooltip:AddLine("Forever: " .. change, C.green[1], C.green[2], C.green[3], true)
		end
		AddQuestHowTo(q.id, q)
		GameTooltip:AddLine(SectionHint(self.sectionId, "where it starts, the quests before it and its rewards"),
			C.silver[1], C.silver[2], C.silver[3], true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	b:SetScript("OnClick", SectionClick)
	return b
end

K.RegisterKind("quest", CreateQuest, function(b, d)
	b.sectionId = d.id
	b.quest = d.quest
	b.name:SetText(d.quest.name)
	SetTextColor(b.name, d.quest.level and DifficultyColor(d.quest.level) or C.gold)
	b.tag:SetText(QuestTag(d.quest))
	local status, complete = ns.QuestStatus(d.quest.id, d.quest)
	SetQuestIcon(b.icon, status or "ready", complete)
	SetSectionIcon(b.toggle, d.id)
end)
K.QUEST_H = QUEST_H

-- A line under a quest: where it starts, or one of the quests that come before it. A status
-- mark when it's a quest, and the game's map pin button when the spot is known (click it for a
-- pin on your map). data: text, color, right, rightColor, indent, status, complete, giver,
-- questID and name (for the tooltip and the Wowhead link), click (instead of the link), hint
local function CreateQuestLine(parent, width)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, QLINE_H)
	b.isForeverLootRow = true
	RowHighlight(b)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(14, 14)
	b.pin = CreateFrame("Button", nil, b)
	b.pin:SetSize(18, 18)
	b.pin:SetPoint("RIGHT", -6, 0)
	b.pin.art = Atlas(b.pin, "ARTWORK", "Waypoint-MapPin-Untracked")
	b.pin.art:SetAllPoints()
	b.pin.glow = Atlas(b.pin, "HIGHLIGHT", "Waypoint-MapPin-Tracked")
	b.pin.glow:SetAllPoints()
	b.pin:SetScript("OnClick", function(self)
		local d = self:GetParent().data
		ns.PinQuestGiver(d.giver, d.name)
	end)
	b.pin:SetScript("OnEnter", function(self)
		local d = self:GetParent().data
		ShowHint(self, d.giver[2], "Click for a map pin on " .. (ns.QuestGiverText(d.giver) or d.giver[2]) ..
			(" (%.1f, %.1f)."):format(d.giver[4], d.giver[5]))
	end)
	b.pin:SetScript("OnLeave", function() GameTooltip:Hide() end)
	b.right = Text(b, "GameFontHighlightSmall", "RIGHT")
	b.right:SetPoint("RIGHT", TEXT_RIGHT, 0)
	b.text = Text(b, "GameFontHighlightSmall")
	b.text:SetPoint("RIGHT", b.right, "LEFT", -8, 0)
	b:SetScript("OnEnter", function(self)
		local d = self.data
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if d.questID then
			local info = ns.QuestInfo and ns.QuestInfo[d.questID]
			GameTooltip:SetText(d.name or (info and info.name) or "", C.white[1], C.white[2], C.white[3])
			if info and (info.level or info.req) then
				local level = {}
				if info.level then level[#level + 1] = "Level " .. info.level end
				if info.req then level[#level + 1] = "requires level " .. info.req end
				GameTooltip:AddLine(table.concat(level, ", "), C.gold[1], C.gold[2], C.gold[3])
			end
			AddQuestHowTo(d.questID)
		else
			GameTooltip:SetText(d.tipTitle or self.text:GetText() or "", C.white[1], C.white[2], C.white[3])
		end
		if d.hint then GameTooltip:AddLine(d.hint, C.silver[1], C.silver[2], C.silver[3], true) end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	b:SetScript("OnClick", function(self)
		local d = self.data
		if d.click then
			d.click()
		elseif d.questID then
			UI:ShowURL((d.name or "Quest") .. " on Wowhead", ns.WOWHEAD .. "quest=" .. d.questID)
		end
	end)
	return b
end

K.RegisterKind("qline", CreateQuestLine, function(b, d)
	b.data = d
	local x = 14 + (d.indent or 0)
	b.icon:ClearAllPoints()
	b.text:ClearAllPoints()
	if d.status then
		b.icon:SetPoint("LEFT", x, 0)
		SetQuestIcon(b.icon, d.status, d.complete)
		b.icon:Show()
		b.text:SetPoint("LEFT", b.icon, "RIGHT", 5, 0)
	else
		b.icon:Hide()
		b.text:SetPoint("LEFT", x, 0)
	end
	b.text:SetPoint("RIGHT", b.right, "LEFT", -8, 0)
	b.text:SetText(d.text)
	SetTextColor(b.text, d.color or C.white)
	b.right:SetText(d.right or "")
	SetTextColor(b.right, d.rightColor or C.silver)
	b.pin:SetShown(ns.QuestGiverSpot(d.giver) ~= nil)
end)
K.QLINE_H = QLINE_H

-- The line under a quest: where it starts, and how many quests come before it
function K.QuestStartLine(q)
	local info = q.id and ns.QuestInfo and ns.QuestInfo[q.id]
	if not info then return nil end
	local giver, text = info.from, nil
	if giver then
		text = giver[1] == "item" and ("Starts from an item: " .. giver[2]) or ("Starts: " .. ns.QuestGiverText(giver))
	end
	local chain = ns.QuestChain(q.id)
	local right
	if #chain > 0 then
		local left = StepsLeft(q.id)
		right = left == 0 and (Count(#chain, "quest") .. " before it, all done") or
			(Count(#chain, "quest") .. " before it" .. (left < #chain and (", " .. (#chain - left) .. " done") or ""))
	end
	if not (text or right) then return nil end
	return { text = text or "Where it starts isn't on Wowhead yet.", color = text and C.white or C.grey, right = right,
		giver = giver, name = q.name, tipTitle = q.name }
end

-- A tab over one list of instances. `cfg` gives the list, the labels, and the row and note text.
----------------------------------------------------------------------
-- A tab made of parts: their lists one after the other, each under its heading ("Raids"), and
-- each entry drawn by its own part (its row, header, page and search results)
----------------------------------------------------------------------
-- def: key, tab, icon, listStyle, allLabel, unit, groupUnit, searchHint, searchAbout, noMatch;
-- parts (modes, each with a `heading`), partOf(entry) (the part an entry is in), remember (the
-- ns.db key that keeps which part was open last), opens (optional: the part it opens on the first
-- time), default (optional: the page it opens on)
function K.Combined(def)
	local M = { key = def.key, tab = def.tab, icon = def.icon, listStyle = def.listStyle, allLabel = def.allLabel,
		unit = def.unit or "result", groupUnit = def.groupUnit, searchHint = def.searchHint,
		searchAbout = def.searchAbout, noMatch = def.noMatch, filters = true, parts = def.parts }
	for _, part in ipairs(def.parts) do UI:RegisterPart(part, def.key) end
	local PartOf = def.partOf
	M.PartOf = PartOf

	function M.Entries()
		local list = {}
		for _, part in ipairs(def.parts) do
			for _, e in ipairs(part.Entries()) do list[#list + 1] = e end
		end
		return list
	end

	-- the list as shown: each part's entries under its heading
	local headings = {}
	function M.ListEntries()
		local list = {}
		for _, part in ipairs(def.parts) do
			local entries = part.Entries()
			if #entries > 0 and part.heading then
				headings[part] = headings[part] or { heading = part.heading }
				list[#list + 1] = headings[part]
			end
			for _, e in ipairs(entries) do list[#list + 1] = e end
		end
		return list
	end

	-- the hooks a list row uses, from the row's own part
	for _, hook in ipairs({ "RowInfo", "RowSub", "ListArt", "ListIcon", "ListMarks" }) do
		local any = false
		for _, part in ipairs(def.parts) do any = any or part[hook] ~= nil end
		if any then
			M[hook] = function(e, ...)
				local fn = PartOf(e)[hook]
				if fn then return fn(e, ...) end
				if hook == "RowInfo" then return e.name, "", "", false end
				if hook == "ListArt" then return K.InstanceArt(e) end
				if hook == "ListIcon" then return PartOf(e).icon end
			end
		end
	end

	function M.Default()
		if def.default then
			local e = def.default()
			if e then return e end
		end
		local last
		for _, part in ipairs(def.parts) do
			if part.key == ns.db[def.remember] then last = part end
		end
		return (last or def.opens or def.parts[1]).Default()
	end

	function M.Remember(e)
		local part = PartOf(e)
		part.Remember(e)
		ns.db[def.remember] = part.key
	end

	function M.PageFor(e, ...)
		local part = e and PartOf(e)
		if part and part.PageFor then return part.PageFor(e, ...) end
		return e
	end

	function M.ShowHeader(ui, h, e) return PartOf(e).ShowHeader(ui, h, e) end
	function M.Render(ui, e) return PartOf(e).Render(ui, e) end

	function M.Find(filter)
		local groups, total = {}, 0
		for _, part in ipairs(def.parts) do
			local found, n = part.Find(filter)
			for _, g in ipairs(found) do groups[#groups + 1] = g end
			total = total + n
		end
		return groups, total
	end

	function M.AddResults(ui, g) return PartOf(g.entry).AddResults(ui, g) end

	return M
end

local function InstanceMode(cfg)
	local M = {
		key = cfg.key,
		tab = cfg.tab,
		heading = cfg.heading,
		icon = cfg.icon,
		listStyle = "art",
		allLabel = cfg.allLabel,
		unit = "item",
		groupUnit = cfg.groupUnit,
		searchHint = cfg.searchHint,
		searchAbout = "The search looks at item names, slots, types and stats.",
		noMatch = cfg.noMatch,
		filters = true,
	}
	local Sorted = cfg.sorted
	-- the list's entries (a dungeon's wing pages in its place), and what the search groups by
	local Pages = cfg.pages or Sorted
	local SearchPlaces = cfg.searchPlaces or Sorted

	local function Mine(d)
		return d ~= nil and (d.isRaid or false) == cfg.raids
	end

	function M.Entries()
		return Pages()
	end

	-- the entry that shows an instance (for a dungeon with wing pages, one of its wings; `wing` picks it)
	M.PageFor = cfg.pageFor or function(d) return d end

	M.RowInfo = cfg.rowInfo
	M.RowSub = cfg.rowSub

	function M.Default()
		local here = ns.CurrentDungeon()
		if Mine(here) then return M.PageFor(here) end
		local saved = ns.db[cfg.remember]
		local last = saved and (ns.PageByID[saved] or ns.DungeonByKey[saved])
		if Mine(last) then return M.PageFor(last) end
		-- else the one at your level whose middle level is nearest yours
		local level = UnitLevel("player") or 1
		local best, gap
		for _, d in ipairs(Pages()) do
			if level >= d.minLevel and level <= d.maxLevel then
				local off = math.abs(level - (d.minLevel + d.maxLevel) / 2)
				if not gap or off < gap then best, gap = d, off end
			end
		end
		return best or Pages()[1]
	end

	function M.Remember(d)
		ns.db[cfg.remember] = d.id or d.key
		if cfg.remembered then cfg.remembered(d) end
	end

	-- Its name, levels, size and where it is; its own note if it has one
	function M.ShowHeader(ui, h, d)
		h.name:SetText(d.name)
		local parts = { LevelText(d) }
		if d.size then parts[#parts + 1] = d.size .. " players" end
		if d.location then parts[#parts + 1] = d.location end
		h.meta:SetText(table.concat(parts, "   ·   "))
		h.note:SetText(d.note or "")
		h.about = cfg.about()
	end

	function M.Render(ui, d)
		local lastWing
		local usedKeys = {}
		-- a raid Forever hasn't opened says Classic in the list and the header, not on every drop
		local classicPage = d.status == "classic"

		local function AnyOthers(itemIDs)
			for _, itemID in ipairs(itemIDs) do
				if #K.OthersWanting(itemID) > 0 then return true end
			end
			return false
		end

		-- `columns`: the right column the rows share ({ rates, wanted }); a list without it works out its own
		local function AddItems(itemIDs, learnedCounts, pct, hints, indent, boss, columns)
			columns = columns or { wanted = AnyOthers(itemIDs) }
			for _, itemID in ipairs(itemIDs) do
				ui:AddEntry("item", ITEM_H, { itemID = itemID, learnedCount = learnedCounts and learnedCounts[itemID],
					pct = pct and pct[itemID], hint = hints and hints[itemID], indent = indent, boss = boss, dungeon = boss and d,
					rateColumn = columns.rates, wantColumn = columns.wanted, classicPage = classicPage })
			end
		end

		local function AddNote(text)
			ui:AddEntry("note", NOTE_H, { text = text })
		end

		-- A boss bar over its drops (a section of its own: the drops show once it's opened, lined up
		-- under its name). Its count says how many drops it has, the ones the filters leave, and how
		-- many of those you, your alts or your group want, so a closed boss says it too. A boss whose
		-- drops the filters all hide is dimmed and doesn't open.
		local function AddBoss(key, name, tag, kind, loot, learnedKeys, emptyText, pct, hints, boss)
			local known = {}
			for _, itemID in ipairs(loot) do known[itemID] = true end
			local learned, counts = LearnedFor(d, learnedKeys, known)
			local shown, hidden = K.VisibleItems(loot)
			local shownLearned, hiddenLearned = K.VisibleItems(learned)
			if not tag then
				tag = #shown < #loot and (#shown .. " of " .. Count(#loot, "item")) or Count(#loot, "item")
			end
			local wanted = 0
			for _, list in ipairs({ shown, shownLearned }) do
				for _, itemID in ipairs(list) do
					if K.AnyoneWants(itemID) then wanted = wanted + 1 end
				end
			end
			if wanted > 0 then tag = tag .. "   ·   " .. wanted .. " wanted" end
			local data = { name = name, tag = tag, trash = kind == "trash", unconfirmed = kind == "unconfirmed" }
			if #shown + #shownLearned == 0 and hidden + hiddenLearned > 0 then
				data.empty = true
				ui:AddEntry("boss", BOSS_H, data)
				ui:AddGap(2)
				return
			end
			if ui:AddSection("d:" .. d.key .. ":b:" .. key, name, tag, "boss", data) then
				ui:AddGap(2)
				return
			end
			ui:AddGap(2)
			local columns = { rates = pct ~= nil and next(pct) ~= nil, wanted = AnyOthers(shown) or AnyOthers(shownLearned) }
			AddItems(shown, nil, pct, hints, BOSS_TEXT_X, boss, columns)
			AddItems(shownLearned, counts, nil, nil, BOSS_TEXT_X, boss, columns)
			if #shown == 0 and #shownLearned == 0 then AddNote(emptyText) end
			ui:AddGap(SECTION_GAP)
		end

		-- Returns true when the wing is collapsed, so its bosses are left out
		local function AddWing(label, levels)
			return ui:AddSection("d:" .. d.key .. ":" .. label, label,
				levels and ("Levels " .. levels[1] .. "-" .. levels[2]) or "")
		end

		local collapsed = false
		-- a wing page is one wing: no wing headers on it
		local onePage = d.wing ~= nil
		for _, boss in ipairs(d.bosses) do
			if onePage then
				-- its bosses, then the dungeon's trash, as on a dungeon without wings
			elseif boss.wing and boss.wing ~= lastWing then
				collapsed = AddWing(boss.wing, d.wings and d.wings[boss.wing])
				lastWing = boss.wing
			elseif not boss.wing and lastWing and (boss.trash or boss.unconfirmed) then
				-- keep instance-wide sections from looking like part of the last wing
				collapsed = AddWing(cfg.raids and "Whole raid" or "Whole dungeon")
				lastWing = nil
			end
			local keys = ns.Learn.KeysForBoss(boss)
			for _, k in ipairs(keys) do usedKeys[k] = true end
			if not collapsed then
				local plain = boss.trash or boss.unconfirmed
				local kind = boss.trash and "trash" or (boss.unconfirmed and "unconfirmed") or nil
				AddBoss((boss.wing and (boss.wing .. ":") or "") .. boss.name, boss.name, nil, kind, boss.loot, plain and {} or keys,
					boss.trash and "No trash drops listed." or "No drops listed yet. Kill it and loot to record them here.",
					boss.pct, boss.hints, not plain and boss or nil)
			end
		end

		-- Bosses we only know about from your own kills (on a wing page, the other wings' bosses aren't)
		if onePage then
			for _, boss in ipairs(d.parent.bosses) do
				for _, k in ipairs(ns.Learn.KeysForBoss(boss)) do usedKeys[k] = true end
			end
		end
		local byDungeon = ns.db.learned[d.key]
		if byDungeon then
			local extra = {}
			for key, bucket in pairs(byDungeon) do
				if not usedKeys[key] then extra[#extra + 1] = { key = key, name = bucket.name or key } end
			end
			table.sort(extra, function(a, b) return a.name < b.name end)
			if #extra > 0 and not ui:AddSection("d:" .. d.key .. ":recorded", "Recorded by you") then
				for _, e in ipairs(extra) do
					local npcID = tonumber(e.key:match("^npc:(%d+)$"))
					AddBoss("recorded:" .. e.key, e.name, "from your loot", nil, {}, { e.key }, "", nil, nil,
						{ name = e.name, npc = npcID and { npcID } or nil })
				end
			end
		end

		if #d.bosses == 0 and not byDungeon then
			AddNote("Wowhead has no boss or loot data for this " .. cfg.groupUnit .. " yet.")
			AddNote("Kill its bosses and loot them: drops will be recorded here automatically.")
		end

		-- Its quests (Quests.lua), then the item sets with pieces here (Sets.lua)
		if K.AddInstanceQuests then K.AddInstanceQuests(ui, d) end
		if K.AddInstanceSets then K.AddInstanceSets(ui, d) end
	end

	-- Every matching drop, grouped by instance in list order and by boss order within one.
	-- Mirrors Render, so items you recorded yourself are found too. The instance's names, and the
	-- boss's name and wing, count as the item's words too ("vancleef", "strat"). A dungeon with wing
	-- pages is a group per wing (its bosses' drops) and one of its own (trash, quest rewards, your
	-- recorded drops), so nothing is listed twice.
	function M.Find(filter)
		local terms = K.ParseQuery(filter.text)
		local groups, total = {}, 0
		for _, group in ipairs(SearchPlaces()) do
			local d = group.parent or group
			local wingOnly = group.wing
			local whole = not wingOnly and group.pages ~= nil
			local rows = {}
			local function Add(itemID, source, from, wing, learnedCount, pct, hint, place, words)
				local extra = (learnedCount and " seen " or "") .. (ns.Wishlist.IsWanted(itemID) and " wanted wishlist " or "") .. words
				if K.Visible(itemID) and K.Matches(SearchInfo(itemID), terms, filter, extra) then
					rows[#rows + 1] = { itemID = itemID, source = source, from = from, wing = wing,
						learnedCount = learnedCount, pct = pct, hint = hint, place = place }
				end
			end

			local usedKeys = {}
			for _, boss in ipairs(d.bosses) do
				local keys = ns.Learn.KeysForBoss(boss)
				for _, k in ipairs(keys) do usedKeys[k] = true end
			end
			for _, boss in ipairs(d.bosses) do
				local mine = (wingOnly and boss.wing == wingOnly) or (whole and not boss.wing) or (not wingOnly and not whole)
				if mine then
					local keys = ns.Learn.KeysForBoss(boss)
					local where = ns.WingName(d, boss.wing) or (d.name .. (boss.wing and (" (" .. boss.wing .. ")") or ""))
					local source, from
					if boss.trash then
						source, from = "Trash mobs", "Drops from trash in " .. where .. "."
					elseif boss.unconfirmed then
						source, from = "Boss unconfirmed", "Found in " .. where .. "."
					else
						source, from = boss.name, "Drops from " .. boss.name .. " in " .. where .. "."
					end
					local place, words = { instance = d, boss = boss.name }, K.PlaceWords(d, boss)
					for _, itemID in ipairs(boss.loot) do
						Add(itemID, source, from, boss.wing, nil, boss.pct and boss.pct[itemID], boss.hints and boss.hints[itemID], place, words)
					end
					if not (boss.trash or boss.unconfirmed) then
						local known = {}
						for _, itemID in ipairs(boss.loot) do known[itemID] = true end
						local learned, counts = LearnedFor(d, keys, known)
						for _, itemID in ipairs(learned) do Add(itemID, source, from, boss.wing, counts[itemID], nil, nil, place, words) end
					end
				end
			end

			local byDungeon = not wingOnly and ns.db.learned[d.key]
			if byDungeon then
				local extra = {}
				for key, bucket in pairs(byDungeon) do
					if not usedKeys[key] then extra[#extra + 1] = { key = key, name = bucket.name or key } end
				end
				table.sort(extra, function(a, b) return a.name < b.name end)
				for _, e in ipairs(extra) do
					local learned, counts = LearnedFor(d, { e.key }, {})
					local words = K.PlaceWords(d) .. K.Simplify(e.name)
					for _, itemID in ipairs(learned) do
						Add(itemID, e.name, "You looted it from " .. e.name .. " in " .. d.name .. ".", nil, counts[itemID], nil, nil,
							{ instance = d }, words)
					end
				end
			end

			-- Its quests found by name, giver or zone, or by a reward, each with the rewards that
			-- match under it, after the bosses (Quests.lua)
			local count = #rows
			if not wingOnly and K.FindInstanceQuests then
				local found, n = K.FindInstanceQuests(d, terms, filter)
				for _, r in ipairs(found) do
					r.wing = "Quests"
					rows[#rows + 1] = r
				end
				count = count + n
			end

			if #rows > 0 then
				groups[#groups + 1] = { entry = group, rows = rows, count = count }
				total = total + count
			end
		end
		return groups, total
	end

	-- A header per instance, and per wing where it has them, with how many matches it holds
	function M.AddResults(ui, g)
		local d = g.entry
		local runs = {}
		for _, r in ipairs(g.rows) do
			local last = runs[#runs]
			if not last or last.wing ~= r.wing then
				last = { wing = r.wing, rows = {} }
				runs[#runs + 1] = last
			end
			last.rows[#last.rows + 1] = r
		end
		for _, run in ipairs(runs) do
			if ui.contentY > 0 then ui:AddGap(SECTION_GAP) end
			local levels = run.wing and not d.wing and d.wings and d.wings[run.wing]
			local quests = 0
			for _, r in ipairs(run.rows) do
				if r.kind == "qline" then quests = quests + 1 end
			end
			local right = (quests > 0 and Count(quests, "quest") or Count(#run.rows, "item")) .. "   ·   " ..
				(levels and ("Levels " .. levels[1] .. "-" .. levels[2]) or LevelText(d))
			local title = d.name
			if run.wing and not d.wing then title = d.name .. ": " .. run.wing end
			if not ui:AddSection("s:d:" .. d.key .. ":" .. (run.wing or ""), title, right) then
				for _, r in ipairs(run.rows) do
					if r.kind == "qline" then ui:AddEntry("qline", QLINE_H, r) else ui:AddEntry("item", ITEM_H, r) end
				end
			end
		end
	end

	return M
end

local Dungeons = InstanceMode({
	key = "dungeons",
	tab = "Dungeons",
	heading = "Dungeons",
	icon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
	allLabel = "All dungeons",
	groupUnit = "dungeon",
	raids = false,
	remember = "lastDungeon",
	searchHint = "Search dungeons, e.g. gloves",
	noMatch = {
		"Nothing in any dungeon matches that.",
		"Try a slot like gloves or ring, a type like dagger or plate, or a stat like agility.",
	},
	sorted = SortedDungeons,
	pages = DungeonPages,
	searchPlaces = function() return DungeonPages(true) end,
	pageFor = PageFor,
	remembered = function(d) if d.parent then lastPageOf[d.parent] = d end end,
	-- name, levels (colored by how hard the dungeon is for you, as quests are), tag, and
	-- whether it's at your level
	rowInfo = function(d)
		local level = UnitLevel("player") or 0
		return d.name, d.minLevel .. "-" .. d.maxLevel, "", level >= d.minLevel and level <= d.maxLevel,
			nil, K.DifficultyColor(math.floor((d.minLevel + d.maxLevel) / 2))
	end,
	-- under its name: its levels, colored by how hard it is for you, and how many of its quests you
	-- can work on now
	rowSub = function(d)
		return ns.Colorize(K.DifficultyColor(math.floor((d.minLevel + d.maxLevel) / 2)), LevelText(d)) .. K.TodoMark(d)
	end,
	about = function()
		return "Classic loot plus Forever's new drops, from Wowhead, wowtbc.gg, warcraft.wiki.gg and Mobalytics (" ..
			(ns.DATA_DATE or "") .. "). Classic: not in Forever's game data, so it may have been replaced."
	end,
})

local Raids = InstanceMode({
	key = "raids",
	tab = "Raids",
	heading = "Raids",
	icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01",
	allLabel = "All raids",
	groupUnit = "raid",
	raids = true,
	remember = "lastRaid",
	searchHint = "Search raids, e.g. trinket",
	noMatch = {
		"Nothing in any raid matches that.",
		"Try a slot like helm or ring, a type like sword or plate, or a stat like spell power.",
	},
	sorted = SortedRaids,
	-- Classic raids Forever hasn't announced say Classic
	rowInfo = function(r)
		local level = UnitLevel("player") or 0
		local tag, color = "", nil
		if r.status == "classic" then
			tag, color = "Classic", C.grey
		end
		return r.name, tostring(r.size or ""), tag, level >= r.minLevel and level <= r.maxLevel, color
	end,
	-- under its name: its size, Classic for the ones Forever hasn't announced, and how many of its
	-- quests you can work on now
	rowSub = function(r)
		local text = r.size and (r.size .. " players") or ""
		if r.status == "classic" then text = text .. "   ·   " .. ns.Colorize(C.grey, "Classic") end
		return text .. K.TodoMark(r)
	end,
	about = function()
		return "Loot from Wowhead (" .. (ns.DATA_DATE or "") .. "). Classic: not in Forever's game data."
	end,
})

-- "   ·   !2": how many of an instance's quests you can work on now (Quests.lua counts them)
function K.TodoMark(d)
	local n = K.TodoCount and K.TodoCount(d) or 0
	if n == 0 then return "" end
	return "   ·   " .. ns.Colorize(C.gold, "|TInterface\\GossipFrame\\AvailableQuestIcon:0|t" .. n)
end

-- The Instances tab: the dungeons (a page per wing), then the raids. Each page has its bosses and
-- their loot, its quests and the item sets with pieces there.
local Instances = K.Combined({
	key = "instances",
	tab = "Instances",
	icon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
	listStyle = "art",
	allLabel = "All instances",
	groupUnit = "instance",
	searchHint = "Search instances, e.g. gloves",
	searchAbout = "The search looks at item names, slots, types and stats, and at quest names, quest givers and zones.",
	noMatch = {
		"Nothing in any dungeon or raid matches that.",
		"Try a slot like gloves or ring, a type like dagger or plate, a stat like agility, or a quest like defias.",
	},
	parts = { Dungeons, Raids },
	partOf = function(d) return d.isRaid and Raids or Dungeons end,
	remember = "lastInstance",
})
UI:RegisterMode(Instances)
