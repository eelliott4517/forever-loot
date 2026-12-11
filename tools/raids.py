"""Curated raid list for WoW: Forever.

Same shape as dungeons.py, plus:
  size      players
  status    "new" (new in Forever), "forever" (a Classic raid that is in Forever) or
            "classic" (a Classic raid Forever hasn't opened)
  map       instance map id (for recording your own loot)
  objects   on a boss: loot containers credited to it (e.g. Majordomo's chest)
  tbc       the raid's wowtbc.gg loot table page(s), {slug: wing or None}, as in dungeons.py. A raid
            with one takes Forever's own loot from it; Wowhead Classic's drops for it are kept only
            where Wowhead's Forever data still credits them to the same boss (build_data.py).

Sources:
  Forever raids (open since Dec 9, 2026): wowtbc.gg's Forever raid loot tables (2026-12-11), which list
  only The Barrow Deeps, Hyjal Summit and Onyxia's Lair. Boss names are wowtbc.gg's, checked against
  the "Dropped by" lines of Wowhead's Forever item tooltips and warcraft.wiki.gg's raid pages; where
  those differ the other names are kept as aliases. The boss order is the datamined one (Blizzard
  Watch, matching wowclassicforever.info, 2026-09-25).
  Classic raids: boss lists and loot from Wowhead Classic; Forever still has these zones.
"""

from dungeons import w

SUMMON = "Summoned"

RAIDS = [
    # ---------------------------------------------------------------- Forever (open since Dec 9, 2026)
    dict(key="BARROW", name="The Barrow Deeps", zones=[], size=10, status="new", levels=(60, 60),
         location="Mount Hyjal, plus two other entrances", aliases=["Barrow Deeps"],
         tbc={"barrow-deeps": None},
         # Chillhowl was datamined as the Deepscar Matriarch (the wiki still lists it so); wowtbc.gg
         # and Wowhead's tooltips (its drops and the Corrupted Chillhowl Shard) say Chillhowl
         bosses=[dict(name="Chillhowl", aliases=["Deepscar Matriarch"]), "Elder Tangleclaw", "Khalith the Dreadspinner",
                 "Well of Sorrow", "Amethrax", "Del'lynar Songwood", "Ravus and Darlissa", "Sonya Darkhallow"]),
    dict(key="HYJAL", name="Hyjal Summit", zones=[], size=20, status="new", levels=(60, 60),
         location="Mount Hyjal", tbc={"hyjal-summit": None},
         # Wowhead's tooltips and the wiki's page title say "Bandalar, Summit Guardian"; the wiki spells
         # Sylvestris "Sylvesteris" (with no page), where wowtbc.gg and Wowhead agree with the name here
         bosses=[dict(name="Bandalar", aliases=["Bandalar, Summit Guardian"]), "Ancient of Decay",
                 "Time-Lost Battalion", dict(name="Sylvestris Dusksong", aliases=["Sylvesteris Dusksong"]), "Old Gloomlurker",
                 "Gharalis the Abyssal", "Kathris the Haunted", "Anara Chillwind", "Elder Minderel",
                 "Tracker Stillwind", "Council of Thorns", "Nythus the Dreambound", "The Wild King"]),
    dict(key="ONY", name="Onyxia's Lair", zones=[2159], map=249, size=40, status="forever", levels=(60, 60),
         location="Dustwallow Marsh", tbc={"onyxia-s-lair": None},
         bosses=[dict(name="Onyxia", npc=[10184, 268401], aliases=["Onyxia Prime"])]),

    # ---------------------------------------------------------------- Classic raids
    dict(key="MC", name="Molten Core", zones=[2717], map=409, size=40, status="classic", levels=(60, 60),
         location="Blackrock Mountain",
         bosses=["Lucifron", "Magmadar", "Gehennas", "Garr", "Shazzrah", "Baron Geddon", "Golemagg the Incinerator",
                 "Sulfuron Harbinger", dict(name="Majordomo Executus", objects=["Cache of the Firelord"]),
                 "Ragnaros"]),
    dict(key="BWL", name="Blackwing Lair", zones=[2677], map=469, size=40, status="classic", levels=(60, 60),
         location="Blackrock Mountain",
         bosses=["Razorgore the Untamed", "Vaelastrasz the Corrupt", "Broodlord Lashlayer", "Firemaw", "Ebonroc",
                 "Flamegor", "Chromaggus", "Nefarian"]),
    dict(key="ZG", name="Zul'Gurub", zones=[1977], map=309, size=20, status="classic", levels=(60, 60),
         location="Stranglethorn Vale",
         bosses=["High Priestess Jeklik", "High Priest Venoxis", "High Priestess Mar'li", "Bloodlord Mandokir",
                 dict(name="Edge of Madness", tag="One of four", aliases=["Gri'lek", "Hazza'rah", "Renataki", "Wushoolay"]),
                 dict(name="Gahz'ranka", tag=SUMMON), "High Priest Thekal", "High Priestess Arlokk",
                 "Jin'do the Hexxer", "Hakkar"]),
    dict(key="AQ20", name="Ruins of Ahn'Qiraj", zones=[3429], map=509, size=20, status="classic", levels=(60, 60),
         location="Silithus",
         bosses=["Kurinnaxx", "General Rajaxx", "Moam", "Buru the Gorger", "Ayamiss the Hunter",
                 "Ossirian the Unscarred"]),
    dict(key="AQ40", name="Temple of Ahn'Qiraj", zones=[3428], map=531, size=40, status="classic", levels=(60, 60),
         location="Silithus", aliases=["Ahn'Qiraj"],
         bosses=["The Prophet Skeram",
                 dict(name="Silithid Royalty", aliases=["Lord Kri", "Princess Yauj", "Vem"]),
                 "Battleguard Sartura", "Fankriss the Unyielding", "Viscidus", "Princess Huhuran",
                 dict(name="Twin Emperors", aliases=["Emperor Vek'lor", "Emperor Vek'nilash"]),
                 "Ouro", "C'Thun"]),
    dict(key="NAXX", name="Naxxramas", zones=[3456], map=533, size=40, status="classic", levels=(60, 60),
         location="Eastern Plaguelands",
         bosses=w("Arachnid Quarter", "Anub'Rekhan", "Grand Widow Faerlina", "Maexxna")
                + w("Plague Quarter", "Noth the Plaguebringer", "Heigan the Unclean", "Loatheb")
                + w("Military Quarter", "Instructor Razuvious", "Gothik the Harvester",
                    dict(name="The Four Horsemen", objects=["Four Horsemen Chest"],
                         aliases=["Thane Korth'azz", "Lady Blaumeux", "Highlord Mograine", "Sir Zeliek"]))
                + w("Construct Quarter", "Patchwerk", "Grobbulus", "Gluth", "Thaddius")
                + w("Frostwyrm Lair", "Sapphiron", "Kel'Thuzad")),
]
