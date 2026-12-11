// Syntax-check the addon as Lua 5.1 and list every global it touches, so typos
// and accidental globals stand out. Usage: node lint.js <addon dir>
const fs = require("fs");
const path = require("path");
const luaparse = require(process.env.LUAPARSE || "luaparse");

const dir = process.argv[2];
const toc = fs.readFileSync(path.join(dir, "ForeverLoot.toc"), "utf8");
const files = toc.split(/\r?\n/).map((l) => l.trim()).filter((l) => l && !l.startsWith("#"));

// Globals the addon is allowed to read or write
const KNOWN = new Set(`
  _G C_Item C_Timer CreateFrame CreateFont UIParent Minimap GameTooltip DEFAULT_CHAT_FRAME UISpecialFrames
  SlashCmdList SLASH_FOREVERLOOT1 SLASH_FOREVERLOOT2 ForeverLootDB
  GetItemInfo GetItemInfoInstant GetItemIcon GetInstanceInfo UnitLevel GetTime GetCursorPosition
  SetPortraitTextureFromCreatureDisplayID
  IsModifierKeyDown HandleModifiedItemClick PlaySound SOUNDKIT GetNumLootItems GetLootSlotLink GetLootSourceInfo
  GameFontNormal GameFontNormalSmall GameFontNormalLarge GameFontNormalHuge GameFontHighlight GameFontHighlightSmall
  ChatFontNormal strsplit strtrim wipe tinsert UnitGUID
  ForeverLootCharDB GetItemCount IsEquippedItem time issecretvalue IsShiftKeyDown GetNumSkillLines
  GetSkillLineInfo GetSpellLink ChatEdit_InsertLink GetLootRollItemLink
  C_SkillInfo C_Spell ChatFrameUtil
  UnitClass UnitFactionGroup TooltipDataProcessor Enum ItemRefTooltip
  GetQuestGreenRange QuestDifficultyColors StaticPopupDialogs StaticPopup_Show CLOSE
  C_QuestLog UnitRace C_Map UiMapPoint C_SuperTrack TomTom C_Reputation FACTION_STANDING_LABEL
  UnitExists UnitIsPlayer UnitName UnitPVPRank CLASS_ICON_TCOORDS
  GetRealmName RAID_CLASS_COLORS LOCALIZED_CLASS_NAMES_MALE GetInventoryItemLink PawnShouldItemLinkHaveUpgradeArrow
  C_AddOns GetAddOnMetadata date C_ChatInfo IsInGroup IsInRaid GetNumGroupMembers Ambiguate
  LE_PARTY_CATEGORY_INSTANCE LE_PARTY_CATEGORY_HOME
  ipairs pairs type tostring tonumber select math table string next error pcall setmetatable
  InCombatLockdown
`.split(/\s+/).filter(Boolean));

let failed = false;
const globals = new Map();
for (const f of files) {
  const src = fs.readFileSync(path.join(dir, f), "utf8");
  let ast;
  try {
    ast = luaparse.parse(src, { luaVersion: "5.1", scope: true, locations: true });
  } catch (e) {
    console.log(`SYNTAX ERROR ${f}: ${e.message}`);
    failed = true;
    continue;
  }
  (function walk(node) {
    if (!node || typeof node !== "object") return;
    if (Array.isArray(node)) return node.forEach(walk);
    if (node.type === "Identifier" && node.isLocal === false) {
      const key = node.name;
      if (!globals.has(key)) globals.set(key, []);
      globals.get(key).push(`${f}:${node.loc.start.line}`);
    }
    for (const k of Object.keys(node)) if (k !== "loc" && k !== "range") walk(node[k]);
  })(ast);
  // Lua 5.1 has no goto/labels, integer division or bit operators; luaparse 5.1 mode already rejects them.
  // Since build 70291 a frame's strata can be a secret, which can't be compared: don't read it.
  if (/GetFrameStrata\s*\(/.test(src)) {
    console.log(`GetFrameStrata in ${f}: it can return a secret since build 70291`);
    failed = true;
  }
  if (src.includes("\u2014")) {
    console.log(`EM DASH found in ${f}`);
    failed = true;
  }
}

const unknown = [...globals.entries()].filter(([k]) => !KNOWN.has(k));
console.log(`files: ${files.join(", ")}`);
console.log(`globals used: ${[...globals.keys()].sort().join(" ")}`);
if (unknown.length) {
  failed = true;
  console.log("UNKNOWN GLOBALS:");
  for (const [k, where] of unknown) console.log(`  ${k}  (${where.slice(0, 4).join(", ")})`);
}
console.log(failed ? "LINT FAILED" : "LINT OK");
process.exit(failed ? 1 : 0);
