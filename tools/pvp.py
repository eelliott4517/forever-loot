"""PvP gear for Data.lua: Forever's honor, rank and battleground reputation vendors (build_data.py calls it).

Inputs:
  raw/pvp_vendors.json  the "sells" list of each vendor's Wowhead Forever page (item, quality, status, standing,
                        side, level, cost). Forever's own stock is status "n" (new); the Classic rank sets those
                        vendors still list on Wowhead lost their set bonuses and aren't sold, so the honor and
                        weapon vendors keep only "n" items.
  raw/pvp_items.json    from Forever's ItemSparse table (wago.tools, build 1.60.1.71346): the standing each
                        vendor item needs (Wowhead gives none for Warsong Gulch's and Alterac Valley's), and the
                        epic Premier pieces the rank Seals turn the blue ones into. Rebuild it with
                        `python3 tools/pvp.py <ItemSparse.csv>`.

What it makes (see emit()):
  ns.PvP         the PvP tab's entries in list order: Premier gear (Honor and Marks of Honor), the epic
                 upgrades, rank rewards, and one entry per battleground with its reputation rewards
  ns.PvPVendors  who sells it and where (map pins)
  ns.PvPCost     what each item costs: copper, Honor, a Mark of Honor and how many, the rank it needs
  ns.PvPUpgrade  epic Premier piece -> the blue piece and the Seal that make it
"""
import csv
import json
import os
import re
import sys
from collections import defaultdict

HERE = os.path.dirname(os.path.abspath(__file__))
RAW = os.environ.get("FL_RAW", os.path.join(HERE, "raw"))
VENDORS_JSON = os.path.join(RAW, "pvp_vendors.json")
ITEMS_JSON = os.path.join(RAW, "pvp_items.json")

ALLIANCE, HORDE = 1, 2
HONOR = 1792
SOD = range(200000, 240000)
ARMOR_SLOTS = (1, 3, 5, 20, 6, 7, 8, 9, 10)   # head, shoulder, chest, robe, waist, legs, feet, wrist, hands
SLOT_ORDER = {1: 1, 3: 2, 5: 3, 20: 3, 9: 4, 10: 5, 6: 6, 7: 7, 8: 8}

# npc id: name, side (0 either), what they sell. Where they stand comes from Wowhead's tooltips.
VENDORS = {
    12777: ("Captain Dirgehammer", ALLIANCE, "armor"),
    12792: ("Lady Palanseer", HORDE, "armor"),
    12782: ("Captain O'Neal", ALLIANCE, "weapons"),
    14581: ("Sergeant Thunderhorn", HORDE, "weapons"),
    12781: ("Master Sergeant Biggins", ALLIANCE, "accessories"),
    12793: ("Brave Stonehide", HORDE, "accessories"),
    12783: ("Lieutenant Karter", ALLIANCE, "mounts"),
    12796: ("Raider Bork", HORDE, "mounts"),
    14753: ("Illiyana Moonblaze", ALLIANCE, "rep"),
    14754: ("Kelm Hargunth", HORDE, "rep"),
    15127: ("Samuel Hawke", ALLIANCE, "rep"),
    15126: ("Rutherford Twing", HORDE, "rep"),
    263569: ("Bryanna Embreeze", ALLIANCE, "rep"),
    263570: ("Creeg Bothunk", HORDE, "rep"),
    13217: ("Thanthaldis Snowgleam", ALLIANCE, "rep"),
    13219: ("Jekyll Flandring", HORDE, "rep"),
}
# The vendors each side's honor gear and rank rewards come from
MAIN = {
    "armor": {ALLIANCE: 12777, HORDE: 12792},
    "weapons": {ALLIANCE: 12782, HORDE: 14581},
    "accessories": {ALLIANCE: 12781, HORDE: 12793},
    "mounts": {ALLIANCE: 12783, HORDE: 12796},
}

# key, name, level to queue, mark of honor, { side: (factionID, faction name, quartermaster) }
BATTLEGROUNDS = [
    ("WSG", "Warsong Gulch", 10, 20558,
     {ALLIANCE: (890, "Silverwing Sentinels", 14753), HORDE: (889, "Warsong Outriders", 14754)}),
    ("AB", "Arathi Basin", 20, 20559,
     {ALLIANCE: (509, "The League of Arathor", 15127), HORDE: (510, "The Defilers", 15126)}),
    ("DSI", "Darkspear Islands", 30, 274895,
     {ALLIANCE: (2799, "Theramore Expeditionary Force", 263569), HORDE: (2798, "Darkspear Raiders", 263570)}),
    ("AV", "Alterac Valley", 50, 20560,
     {ALLIANCE: (730, "Stormpike Guard", 13217), HORDE: (729, "Frostwolf Clan", 13219)}),
]
MARKS = [m for _, _, _, m, _ in BATTLEGROUNDS]

CLASS_ORDER = [1, 2, 4, 8, 16, 64, 128, 256, 1024]   # ItemSparse class bits, in the game's class order
RANK = re.compile(r"\(Rank (\d+)\)")
TITLE = re.compile(r"^Premier ((?:Field |Lieutenant |Grand |High )?[\w-]+'s) ")


def load(path):
    with open(path) as f:
        return json.load(f)


def family(name):
    """The armor family a Premier piece belongs to: "Magus" for Premier Magus Hood and Premier Warlord's Magus Cowl"""
    rest = name[len("Premier "):] if name.startswith("Premier ") else name
    m = TITLE.match(name)
    if m:
        rest = name[m.end():]
    return rest.split()[0]


def rank_of(meta, iid):
    for line in (meta.get(iid) or {}).get("lines", []):
        m = RANK.search(line)
        if m:
            return int(m.group(1))
    return 0


class PvP:
    def __init__(self):
        self.vendors = load(VENDORS_JSON)["vendors"]
        items = load(ITEMS_JSON)
        self.sparse = {int(k): v for k, v in items["items"].items()}   # id: [minFaction, minRep, invType, classMask]
        self.epics = {int(k): v for k, v in items["epics"].items()}    # id: [name, invType, classMask]
        self.cost = {}      # item: [copper, honor, mark, marks]
        self.meta = {}

    def stock(self, npc, new_only):
        out = []
        for iid, quality, status, standing, side, level, cost in self.vendors[str(npc)]["items"]:
            if iid in SOD or (new_only and status != "n"):
                continue
            money, currencies, items = (cost[0] + [0, [], []])[:3] if cost else (0, [], [])
            honor = next((n for c, n in currencies if c == HONOR), 0)
            mark = next(((i, n) for i, n in items if i in MARKS), (0, 0))
            out.append({"id": iid, "q": quality, "status": status, "standing": standing,
                        "cost": [money, honor, mark[0], mark[1]]})
            self.cost.setdefault(iid, [money, honor, mark[0], mark[1]])
        return out

    def item_ids(self):
        """Every item the PvP tab lists (before the tooltip lookups), plus the marks for their icons"""
        ids = set(MARKS)
        for npc, (_, _, role) in VENDORS.items():
            ids.update(x["id"] for x in self.stock(npc, role in ("armor", "weapons")))
        ids.update(self.epics)
        self.cost.clear()
        return ids

    def plan(self, meta, report):
        """The PvP tab's entries, from the vendor lists and the items' tooltips (meta)"""
        entries = []
        self.meta = meta
        name = lambda i: meta[i]["name"]

        # Premier gear: each side's blue sets, one section per armor family, by class
        blue = {}       # (side, family, slot) -> blue piece
        premier = {"key": "PREMIER", "name": "Premier gear", "kind": "honor", "sections": []}
        seals = {}      # slot -> seal
        for side in (ALLIANCE, HORDE):
            npc = MAIN["armor"][side]
            fams = defaultdict(list)
            for x in self.stock(npc, True):
                iid = x["id"]
                if iid not in meta:
                    continue
                if "Seal" in name(iid):
                    seals[name(iid).split()[2]] = iid     # Premier Emboldened Head Seal
                    continue
                fams[(self.class_mask(iid, meta), family(name(iid)))].append(iid)
            for (mask, fam), ids in sorted(fams.items(), key=lambda kv: (self.class_index(kv[0][0]), kv[0][1])):
                ids.sort(key=lambda i: SLOT_ORDER.get(self.slot(i), 9))
                for i in ids:
                    blue[(side, fam, self.slot(i))] = i
                st = next((meta[i]["set"]["name"] for i in ids if meta[i].get("set")), "Premier " + fam)
                premier["sections"].append({"name": st, "side": side, "class": mask, "family": fam,
                                            "vendor": npc, "items": ids})
        entries.append(premier)

        # The epic upgrades: each blue piece and its slot's Seal make one
        upgrade = {"key": "UPGRADES", "name": "Premier epic upgrades", "kind": "upgrade", "sections": []}
        self.upgrades = {}
        seal_by_slot = {}
        for word, iid in seals.items():
            for slot in SEAL_SLOTS.get(word, ()):
                seal_by_slot[slot] = iid
        fams = defaultdict(list)
        for iid, (ename, inv, mask) in self.epics.items():
            if iid not in meta:
                continue
            fam = family(ename)
            for side in (ALLIANCE, HORDE):
                b = blue.get((side, fam, inv)) or blue.get((side, fam, 5 if inv == 20 else 20 if inv == 5 else inv))
                if b:
                    fams[(side, mask, fam)].append(iid)
                    self.upgrades[iid] = (b, seal_by_slot.get(inv) or seal_by_slot.get(5 if inv == 20 else inv))
                    break
        for (side, mask, fam), ids in sorted(fams.items(), key=lambda kv: (kv[0][0], self.class_index(kv[0][1]), kv[0][2])):
            ids.sort(key=lambda i: SLOT_ORDER.get(self.epics[i][1], 9))
            st = next((meta[i]["set"]["name"] for i in ids if meta[i].get("set")), "Premier " + fam)
            upgrade["sections"].append({"name": st, "side": side, "class": mask, "family": fam,
                                        "vendor": MAIN["armor"][side], "items": ids})
        missing = [i for i in self.epics if i in meta and i not in self.upgrades]
        if missing:
            report.append(f"-- pvp: {len(missing)} epic Premier pieces with no blue piece: {sorted(missing)[:10]}")
        entries.append(upgrade)

        # Rank rewards: what the accessory, mount and weapon quartermasters and the Seals need a rank for
        ranks = {"key": "RANKS", "name": "Rank rewards", "kind": "rank", "sections": []}
        for side in (ALLIANCE, HORDE):
            by_rank = defaultdict(list)
            for role in ("accessories", "mounts", "weapons", "armor"):
                npc = MAIN[role][side]
                stock = self.stock(npc, role in ("armor", "weapons"))
                new_names = {name(x["id"]) for x in stock if x["status"] == "n" and x["id"] in meta}
                for x in stock:
                    iid = x["id"]
                    if iid not in meta or (role == "armor" and "Seal" not in name(iid)):
                        continue
                    # a Classic copy of something Forever remade (Knight's Colors) is left out
                    if x["status"] != "n" and name(iid) in new_names:
                        continue
                    r = rank_of(meta, iid)
                    self.cost[iid] = self.cost[iid][:4] + [r]
                    by_rank[r].append((role, iid, npc))
            for r in sorted(by_rank):
                rows = sorted(by_rank[r], key=lambda t: (ROLE_ORDER[t[0]], -meta[t[1]]["quality"], name(t[1])))
                ranks["sections"].append({"name": RANK_NAME(r, side), "side": side, "rank": r,
                                          "items": [i for _, i, _ in rows], "vendors": sorted({n for *_, n in rows})})
        entries.append(ranks)

        # Battleground reputations: each quartermaster's rewards by the standing they need
        for key, bg, level, mark, factions in BATTLEGROUNDS:
            e = {"key": key, "name": bg, "kind": "rep", "level": level, "mark": mark, "factions": factions,
                 "sections": []}
            for side, (fid, fname, npc) in factions.items():
                by = defaultdict(list)
                for x in self.stock(npc, False):
                    iid = x["id"]
                    if iid not in meta:
                        continue
                    # the tooltip's "Requires Stormpike Guard - Honored"; else Wowhead's standing or the client's
                    # (0-based: 4 is Friendly), as Alterac Valley's items have neither
                    standing = next((STANDING_WORDS[m.group(1)] for line in meta[iid].get("lines", [])
                                     for m in [REQUIRES.match(line)] if m), 0)
                    if not standing:
                        f, rep = (self.sparse.get(iid) or [0, 0])[:2]
                        standing = (x["standing"] or (rep if f in (0, fid) else 0)) + 1
                    if standing < 5:     # Neutral: anyone can buy it (bandages, the tabard)
                        continue
                    by[standing].append(iid)
                for st in sorted(by):
                    ids = sorted(by[st], key=lambda i: (-meta[i]["quality"], -meta[i].get("req", 0), name(i)))
                    e["sections"].append({"name": STANDINGS[st], "side": side, "standing": st, "faction": fid,
                                          "vendor": npc, "items": ids})
            entries.append(e)
        return entries

    def class_mask(self, iid, meta):
        s = self.sparse.get(iid)
        if s and s[3] not in (-1, 0):
            return s[3]
        classes = meta[iid].get("classes") or []
        return sum(CLASS_ORDER[[1, 2, 3, 4, 5, 7, 8, 9, 11].index(c)] for c in classes if c in (1, 2, 3, 4, 5, 7, 8, 9, 11)) or -1

    def class_index(self, mask):
        return next((i for i, b in enumerate(CLASS_ORDER) if mask > 0 and mask & b), 99)

    def slot(self, iid):
        s = self.sparse.get(iid)
        if s:
            return s[2]
        # not in the client's table yet: the slot in its tooltip's type ("Mail Chest")
        words = (self.meta.get(iid) or {}).get("type", "").split()
        return SLOT_WORDS.get(words[-1], 0) if words else 0


SLOT_WORDS = {"Head": 1, "Shoulder": 3, "Chest": 5, "Waist": 6, "Legs": 7, "Feet": 8, "Wrist": 9, "Hands": 10}
SEAL_SLOTS = {"Head": (1,), "Shoulder": (3,), "Chest": (5, 20), "Wrist": (9,), "Hands": (10,), "Belt": (6,),
              "Legs": (7,), "Feet": (8,)}
ROLE_ORDER = {"accessories": 0, "armor": 1, "mounts": 2, "weapons": 3}
STANDINGS = {5: "Friendly", 6: "Honored", 7: "Revered", 8: "Exalted"}
STANDING_WORDS = {v: k for k, v in STANDINGS.items()}
REQUIRES = re.compile(r"^Requires .+ - (Friendly|Honored|Revered|Exalted)$")
RANKS = {
    ALLIANCE: ["", "Private", "Corporal", "Sergeant", "Master Sergeant", "Sergeant Major", "Knight",
               "Knight-Lieutenant", "Knight-Captain", "Knight-Champion", "Lieutenant Commander", "Commander",
               "Marshal", "Field Marshal", "Grand Marshal"],
    HORDE: ["", "Scout", "Grunt", "Sergeant", "Senior Sergeant", "First Sergeant", "Stone Guard", "Blood Guard",
            "Legionnaire", "Centurion", "Champion", "Lieutenant General", "General", "Warlord", "High Warlord"],
}


def RANK_NAME(r, side):
    return f"Rank {r}: {RANKS[side][r]}" if r else "No rank needed"


def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def ids_lua(ids):
    return "{ " + ", ".join(str(i) for i in ids) + " }"


def emit(pvp, entries, meta, places, area, L):
    """Writes ns.PvPVendors, ns.PvP, ns.PvPCost and ns.PvPUpgrade into L"""
    L.append("-- PvP gear from Forever's vendors (Wowhead's Forever vendor lists; standings Wowhead leaves out")
    L.append("-- from Forever's ItemSparse table). Vendors: [npc] = { name, side, uiMapID, x, y }; side 1 Alliance,")
    L.append("-- 2 Horde.")
    L.append("ns.PvPVendors = {")
    for npc, (vname, side, _) in sorted(VENDORS.items()):
        p = places.get(f"npc:{npc}") or {}
        ui = area.get(p.get("zone"))
        spot = f", {ui}, {p['x']:g}, {p['y']:g}" if ui and p.get("x") and p.get("y") else (f", {ui}" if ui else "")
        L.append(f"\t[{npc}] = {{ {lua_str(p.get('name') or vname)}, {side}{spot} }},")
    L.append("}")
    L.append("")
    L.append("-- The PvP tab: kind \"honor\" (Premier gear), \"upgrade\" (what the Seals make of it), \"rank\" (rank")
    L.append("-- rewards) or \"rep\" (a battleground's quartermasters, sections by standing: 5 Friendly .. 8 Exalted).")
    L.append("-- A section is one side's: side, then class (ItemSparse class bits), rank, standing, faction, vendor(s).")
    L.append("ns.PvP = {")
    for e in entries:
        head = [f"key = {lua_str(e['key'])}", f"name = {lua_str(e['name'])}", f"kind = {lua_str(e['kind'])}"]
        if e.get("level"):
            head.append(f"level = {e['level']}")
        if e.get("mark"):
            head.append(f"mark = {e['mark']}")
        icon_item = ENTRY_ICON.get(e["key"]) or e.get("mark")
        if icon_item in meta and meta[icon_item].get("icon"):
            head.append("icon = " + lua_str("Interface\\Icons\\" + meta[icon_item]["icon"]))
        L.append("\t{ " + ", ".join(head) + ",")
        if e.get("factions"):
            parts = [f"[{s}] = {{ {fid}, {lua_str(fn)}, {npc} }}" for s, (fid, fn, npc) in sorted(e["factions"].items())]
            L.append("\t\tfactions = { " + ", ".join(parts) + " },")
        L.append("\t\tsections = {")
        for s in e["sections"]:
            parts = [f"name = {lua_str(s['name'])}", f"side = {s['side']}"]
            for k in ("class", "rank", "standing", "faction", "vendor"):
                if s.get(k) is not None:
                    parts.append(f"{k} = {s[k]}")
            if s.get("vendors"):
                parts.append("vendors = " + ids_lua(s["vendors"]))
            parts.append("items = " + ids_lua(s["items"]))
            L.append("\t\t\t{ " + ", ".join(parts) + " },")
        L.append("\t\t},")
        L.append("\t},")
    L.append("}")
    L.append("")
    listed = {i for e in entries for s in e["sections"] for i in s["items"]}
    L.append("-- [item] = { copper, Honor, Mark of Honor item, marks, rank it needs }")
    L.append("ns.PvPCost = {")
    for iid in sorted(listed):
        c = pvp.cost.get(iid)
        if c:
            c = (c + [0] * 5)[:5]
            while c and not c[-1]:
                c.pop()
            L.append(f"\t[{iid}] = {{ {', '.join(str(v) for v in c)} }},")
    L.append("}")
    L.append("")
    L.append("-- [epic Premier piece] = { the blue piece, the Seal }")
    L.append("ns.PvPUpgrade = {")
    for iid, (b, seal) in sorted(pvp.upgrades.items()):
        if iid in listed:
            L.append(f"\t[{iid}] = {{ {b}, {seal or 0} }},")
    L.append("}")
    L.append("")
    return listed


# The list icon of each entry: an item's icon (the marks are the battlegrounds')
ENTRY_ICON = {"PREMIER": 272459, "UPGRADES": 275238, "RANKS": 274445}


def extract(itemsparse_csv):
    """Writes raw/pvp_items.json from ItemSparse.csv"""
    vendors = load(VENDORS_JSON)["vendors"]
    wanted = {it[0] for v in vendors.values() for it in v["items"]}
    items, epics = {}, {}
    with open(itemsparse_csv, newline="") as f:
        for r in csv.DictReader(f):
            iid = int(r["ID"])
            row = [int(r["MinFactionID"] or 0), int(r["MinReputation"] or 0), int(r["InventoryType"] or 0),
                   int(r["AllowableClass"] or -1)]
            if iid in wanted:
                items[iid] = row
            name = r["Display_lang"]
            if name.startswith("Premier") and r["OverallQualityID"] == "4" and row[2] in ARMOR_SLOTS:
                epics[iid] = [name, row[2], row[3]]
                items[iid] = row
    with open(ITEMS_JSON, "w") as f:
        json.dump({"source": "Forever's ItemSparse table, wago.tools build 1.60.1.71346",
                   "fields": {"items": ["MinFactionID", "MinReputation (0 Hated .. 7 Exalted)", "InventoryType",
                                        "AllowableClass"],
                              "epics": ["name", "InventoryType", "AllowableClass"]},
                   "items": {str(k): v for k, v in sorted(items.items())},
                   "epics": {str(k): v for k, v in sorted(epics.items())}}, f, indent=0)
    print(f"wrote {ITEMS_JSON}: {len(items)} items, {len(epics)} epic Premier pieces "
          f"({len(wanted - set(items))} vendor items aren't in ItemSparse)")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    extract(sys.argv[1])
