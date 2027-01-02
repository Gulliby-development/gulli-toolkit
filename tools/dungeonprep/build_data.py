"""Builds Gulli-DungeonPrep/Data.lua from the QuestieDB Forever data.

    python3 tools/dungeonprep/build_data.py <questiedb-checkout> [<allthethings-checkout> [<guidelime-dungeonquests-checkout>]]

With an AllTheThings checkout (MIT, its `.contrib/.db/forever` folder is enough), every quest
ATT lists under a dungeon belongs to it too, and ATT's faction wins over QuestieDB's race mask
for WoW Forever's own quests (see att.py).

With a Guidelime_DungeonQuests checkout (GPLv3), the quests of each dungeon's levelling guide
belong to it too, also the chain steps outside it, and `D.main` names them: the chains a player
takes for the dungeon while levelling, not every quest that touches it (see guides.py).

For each dungeon: the quests that belong to it (the quest's zone is the dungeon, or a mob,
object or drop it asks for is there), with who can take them, their faction, and who starts
them and where, who takes it back, its reward items, the dungeon mobs it needs (lowest level
first, a rough boss order), and its place in a chain. Repeatable quests and item exchanges at a machine (started and finished by
the same object, such as the Sparklematic 5200) give no experience and are left out.
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "questcleaner"))
import questie  # noqa: E402
import luadata  # noqa: E402
sys.path.insert(0, HERE)
import att  # noqa: E402
import guides  # noqa: E402
sys.path.insert(0, os.path.join(HERE, "..", "i18n"))
import i18n  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "Gulli-DungeonPrep", "Data.lua")

# questKeys, npcKeys, objectKeys, itemKeys of QuestieDB (src/meta/*Meta.lua).
Q_NAME, Q_STARTED_BY, Q_REQ_LEVEL, Q_LEVEL, Q_RACES, Q_CLASSES = 1, 2, 4, 5, 6, 7
Q_FINISHED_BY, Q_OBJECTIVES, Q_PRE_GROUP, Q_PRE_SINGLE, Q_ZONE, Q_EXCLUSIVE = 3, 10, 12, 13, 17, 16
Q_SPECIAL, Q_TEXT = 24, 8
Q_SKILL = 18
REPEATABLE = 1
N_NAME, N_MAX_LEVEL, N_SPAWNS, N_ZONE, N_FACTION = 1, 5, 7, 9, 13
O_NAME, O_SPAWNS, O_ZONE = 1, 4, 5
I_NAME, I_NPC_DROPS, I_OBJECT_DROPS, I_START_QUEST, I_QUEST_REWARDS = 1, 2, 3, 5, 6
Q_SOURCE_ITEM = 11

# key, area ids (the first names the dungeon; none for a Forever area the client data does not
# name), English name, level range.
DUNGEONS = [
    ("RFC", [2437], "Ragefire Chasm", 13, 18),
    ("WC", [718], "Wailing Caverns", 17, 24),
    ("DM", [1581], "The Deadmines", 17, 26),
    ("SFK", [209], "Shadowfang Keep", 22, 30),
    ("BFD", [719], "Blackfathom Deeps", 24, 32),
    ("STOCKS", [717], "The Stockade", 24, 32),
    ("GNOMER", [721, 133], "Gnomeregan", 29, 38),
    ("RFK", [491, 1717], "Razorfen Kraul", 30, 40),
    ("SM", [796], "Scarlet Monastery", 34, 45),
    ("RFD", [722], "Razorfen Downs", 37, 46),
    ("ULDA", [1337, 1517], "Uldaman", 41, 51),
    ("ZF", [1176], "Zul'Farrak", 44, 54),
    ("MARA", [2100], "Maraudon", 46, 55),
    ("ST", [1477, 1417], "Sunken Temple", 50, 56),
    ("BRD", [1584, 1585, 17803], "Blackrock Depths", 52, 60),
    ("LBRS", [1583, 17804], "Lower Blackrock Spire", 55, 60),
    ("UBRS", [1583, 17804], "Upper Blackrock Spire", 58, 60),
    ("DME", [2557], "Dire Maul: East", 55, 60),
    ("DMW", [2557], "Dire Maul: West", 57, 60),
    ("DMN", [2557], "Dire Maul: North", 57, 60),
    ("SCHOLO", [2057], "Scholomance", 58, 60),
    ("STRATL", [2017], "Stratholme: Living", 58, 60),
    ("STRATU", [2017], "Stratholme: Undead", 58, 60),
    # WoW Forever's own dungeons (levels from Blizzard's list of September 15, 2026).
    ("THANES", [16919], "The Hall of Thanes", 13, 18),
    ("LORDAERON", [16611, 16612, 16614, 16615, 16617], "Ruins of Lordaeron", 15, 20),
    ("EXCAVATION", [16732, 16877, 16878, 16879, 16880], "Excavation Site: Wetlands", 24, 29),
    ("DALARAN", [16544, 16558, 16559, 16562], "City of Dalaran", 28, 33),
    ("DROWNED", [16550], "The Drowned City", 35, 40),
    ("KROLDOK", [17780, 16842], "Krol'dok Stronghold", 40, 45),
    ("ALCAZ", [16620], "Alcaz Prison", 48, 53),
    ("BLACKMAW", [16554], "Blackmaw Hold", 55, 60),
    ("SHAPERS", [16985, 16667], "Shaper's Terrace", 58, 60),
    # WoW Forever's raids (RAIDS): the journal lists them apart, on the contents' Raids tab.
    ("HYJAL", [16597], "Hyjal Summit", 60, 60),
    ("BARROW", [16871, 17180], "Barrow Deeps", 60, 60),
    ("ONYXIA", [2159], "Onyxia's Lair", 60, 60),
]
# The raids of DUNGEONS and how many players each takes (Wowhead's WoW Forever raid guides,
# 2026-12-10). They never show among the dungeons, never give Reals, and the contents list them
# on a tab of their own (owner's choice of 2026-12-10). A new raid gets a row here.
RAIDS = {"HYJAL": 20, "BARROW": 10, "ONYXIA": 40}

# The wings the journal shows as dungeons of their own (owner's decision of 2026-12-01): each
# wing -> its instance key, ATT's wing (att.WINGS) and the instance's English name. The wings of
# an instance share its area ids, so the generator finds the instance's quests first and then
# gives each one its wing (wings_of in main): its levelling guide, the wing of the mobs, items
# and NPCs it names (ATT's order), the steps of its chain, WING_QUESTS, else every wing.
WINGS = {
    "LBRS": ("BRS", "LOWER", "Blackrock Spire"), "UBRS": ("BRS", "UPPER", "Blackrock Spire"),
    "DME": ("DIREMAUL", "EAST", "Dire Maul"), "DMW": ("DIREMAUL", "WEST", "Dire Maul"),
    "DMN": ("DIREMAUL", "NORTH", "Dire Maul"),
    "STRATL": ("STRAT", "MAIN", "Stratholme"), "STRATU": ("STRAT", "SERVICE", "Stratholme"),
}
# Quests the rules above cannot give a wing: wing -> quest ids. The tier 0.5 set steps that
# name no boss stay in every wing.
WING_QUESTS = {
    "UBRS": [7761, 84377, 97883],  # Blackhand's Command, End of the Dark Horde (Rend and Drakkisath)
    "DME": [5526, 5527],  # Shards of the Felvine, A Reliquary of Purity: Alzzin the Wildshaper
    # The library of Dire Maul West: the compendiums, Quel'Serrar, the armorsmith's Enchanted
    # Thorium plans and the warlock's Dreadsteed.
    "DMW": [7507, 7508, 7581, 7631, 7649, 7650, 7651, 84555],
    "STRATU": [5463, 8945],  # Menethil's Gift, Dead Man's Plea: the Scourge side
}


def inst(key):
    """The instance of a dungeon key: the key itself, or the instance a wing is part of."""
    return WINGS[key][0] if key in WINGS else key


# The Forever dungeons' mobs have no spawns in the data, so they are named here: the bosses
# and the mobs whose drops quests ask for, by npc id. A Forever quest (id 90000 and up) that
# names the dungeon in its objective (WORDS) belongs to it too.
NPCS = {
    "THANES": [261306, 261311, 261319],
    "LORDAERON": [250483, 250631, 255699, 256035, 256097, 250657],
    "EXCAVATION": [260322, 260325, 260326],
    "DALARAN": [245999, 246003, 246008, 246017, 247032, 247126, 246931, 246020],
    "DROWNED": [258905, 270882, 258924, 270883, 260042, 270884, 260213, 268478, 263886, 270887, 273738,
                260243, 260274, 267852, 269466, 270886],
    "KROLDOK": [258966, 258972, 258964, 258968, 259256, 268423],
    "ALCAZ": [255391, 255997, 257016, 256236, 255702, 255707, 264770],
    "BLACKMAW": [247195, 247206, 247209, 247198, 247234, 247207, 247231],
    "SHAPERS": [253201, 261812, 261813, 262127, 261974, 261993, 262297, 262081, 272561, 261809],
    # Blackrock Depths: the Rugged Traveler, on a hidden ledge over the lava (the data files him
    # under the Burning Steppes).
    "BRD": [222530,
            9537, 9541],  # Hurley Blackbreath and his cronies, called in the Grim Guzzler (no spawns)
    # Bosses the data has no spawns for: they come by an event or a summon inside.
    "ZF": [7273, 7796],  # Gahz'rilla, Nekrum Gutchewer
    # Darkmaster Gandling, who comes once his six teachers are dead; Kirtonos, Death Knight Darkreaver
    "SCHOLO": [1853, 10506, 14516],
    "STRATU": [10439],  # Ramstein the Gorger, let out before Baron Rivendare
    "STRATL": [10808],  # Timmy the Cruel
    "LBRS": [10268],  # Gizrul the Slavener, who comes once Halycon is dead
    # Gyth, the Chromatic Whelps and Dragonspawn, Rend Blackhand and Solakar Flamewreath
    "UBRS": [10339, 10442, 10447, 10429, 10264],
    "DMW": [14502],  # the Xorothian Dreadsteed, summoned in Dire Maul West
}
# Givers the data does not name, by npc id: Mason Connery, chained at the end of Alcaz Prison,
# gives The Man in the Iron Chains (ATT and the players' reports; not offered once The
# Questioner is dead). An npc here that stands in the dungeon belongs in NPCS too.
STARTERS = {96335: 264770, 82062: 222530}  # and the Rugged Traveler's Ever After
# NPCs the classic data puts on no map although they stand outside the dungeon (a ghost seen
# only while dead, an NPC that walks in for an event): name -> area, x, y of where to look for
# them (0, 0 without a spot). A quest they give or take back is not taken or handed in inside.
OUTSIDE_NPCS = {
    "Franclorn Forgewright": (46, 29.4, 37.6),  # a ghost in Blackrock Mountain, by the way to the Depths
    "Lothos Riftwaker": (46, 29.4, 37.6),       # Blackrock Mountain, by the way to the Depths
    "Bodley": (46, 29.4, 37.6),                 # a ghost in Blackrock Mountain, by the way to the Spire
    "Reginald Windsor": (1519, 0, 0),           # rides up to the gates of Stormwind
}
# Who takes a quest back where the data names nobody, by npc id: Mason Connery again.
FINISHERS = {96335: 264770}
# Quests the data cannot tie to their dungeon (their item has no drop data).
QUESTS = {"BLACKMAW": [92065],
          # Class mount steps done in the dungeon whose objective the data cannot place there.
          "DME": [7643],  # Ancient Equine Spirit (Paladin): the spirit in Dire Maul East
          # A Kingly Tribute (tier 1 leggings): the Crown Jewels lie in the Gordok Tribute chest.
          "DMN": [99027, 99030, 99033],
          "SCHOLO": [7629]}  # Imp Delivery (Warlock): the parchment is made in Scholomance
WORDS = {
    "THANES": ["Hall of Thanes"], "LORDAERON": ["Ruins of Lordaeron"], "EXCAVATION": ["Excavation Site"],
    "DALARAN": ["City of Dalaran"], "DROWNED": ["Drowned City"], "KROLDOK": ["Krol'dok Stronghold"],
    "ALCAZ": ["Alcaz Prison"], "BLACKMAW": ["Blackmaw Hold"], "SHAPERS": ["Shaper's Terrace"],
}

# Marked repeatable in QuestieDB's base data, though its own classic corrections (which
# questie.load_forever does not read) say once: Enchanted Thorium Platemail: Volume III.
ONCE = {7651}

# Each dungeon's file in AllTheThings' `.contrib/.db/forever/dungeons & raids/`.
ATT_FILES = {
    "RFC": "ragefire chasm", "WC": "wailing caverns", "DM": "the deadmines", "SFK": "shadowfang keep",
    "BFD": "blackfathom deeps", "STOCKS": "the stockade", "GNOMER": "gnomeregan", "RFK": "razorfen kraul",
    "SM": "scarlet monastery", "RFD": "razorfen downs", "ULDA": "uldaman", "ZF": "zul'farrak",
    "MARA": "maraudon", "ST": "the temple of atal'hakkar", "BRD": "blackrock depths",
    "BRS": "blackrock spire", "DIREMAUL": "dire maul", "SCHOLO": "scholomance", "STRAT": "stratholme",
    "THANES": "hall of thanes", "LORDAERON": "ruins of lordaeron", "EXCAVATION": "excavation site - wetlands",
    "DALARAN": "city of dalaran", "DROWNED": "the drowned city", "KROLDOK": "krol'dok stronghold",
    "ALCAZ": "alcaz prison", "BLACKMAW": "blackmaw hold", "SHAPERS": "the shaper's terrace",
    "HYJAL": "1.0 - hyjal summit", "BARROW": "1.0 - barrow deeps", "ONYXIA": "1.0 - onyxia's lair",
}
FOREVER_QUESTS = 90000
# Quests the levelling guides leave out on purpose that still count as a chain for the dungeon
# (owner's decision, each one by name): they join D.main.
MAIN_EXTRA = {
    "MARA": [93404],  # Rot and Regret, the Maraudon step of the Shen'dralas chain
    "RFD": [93604],  # Agamaggan's Blood, the end of that chain
    "EXCAVATION": [95737],  # Seeking Caitlin
    "KROLDOK": [94969],  # Krol'dok No More!
    "BLACKMAW": [92065, 99187],  # Blackmaw Reclamation, The Reliquary of Tyr
    "DALARAN": [92459, 97287],  # Friend of the Kirin Tor, Shrewd Negotiations
    "BRD": [82062],  # Ever After, WoW Forever's hidden quest on a ledge over the lava (owner's word of 2026-11-23)
}

# Tips for a quest no levelling guide has, by stage (t take, d work, h hand in), in English and
# in our own words; translated through tools/i18n like the guides' tips.
TIPS = {
    82062: {"t": "From the Ring of Law, take the bridge east that runs north over the lava. By the small "
                 "brazier on its left side, jump from the railing onto the platform below, follow the wall "
                 "to the corner and drop down onto the rock ledge: the Rugged Traveler stands there. The door "
                 "on the ledge leads on above Lord Incendius, with no way back."},
    # The recipe: what the players found on Wowhead's pages, in our own words.
    4134: {"d": "In the Grim Guzzler, break the three ale kegs in the back room. Hurley Blackbreath then "
                "comes in with his elite friends, and each of them drops a recipe for everyone in the "
                "group. If the group dies in that fight, Hurley and the kegs are gone until the dungeon "
                "resets."},
    4126: {"d": "In the Grim Guzzler, break the three ale kegs in the back room. Hurley Blackbreath then "
                "comes in with his elite friends, and each of them drops a recipe for everyone in the "
                "group. If the group dies in that fight, Hurley and the kegs are gone until the dungeon "
                "resets."},
    4122: {"d": "In WoW Forever this escort may fail: players saw Grark fade away at the top of the left "
                "ramp in Blackrock Mountain. One group got him through by walking right behind him, step "
                "by step, and without stealth."},
    # Secret of the Barrow Deeps (the steps and prices are AllTheThings').
    96265: {"t": "Five bosses of the raid each drop a shard: Elder Tangleclaw, Well of Sorrow, Chillhowl, "
                 "Khalith the Dreadspinner and Amethrax. Join the five shards into the Corrupted Gemstone, which "
                 "starts the quest. You need Honored with The Watchers."},
    96266: {"d": "The quartermaster of The Watchers in Winterspring sells the Intricate Filigree at "
                 "Honored for 200 gold."},
}

# Rewards QuestieDB does not tie to their quest: quest id -> items (AllTheThings lists them).
MORE_REWARDS = {
    97252: [277136],  # Secret of the Barrow Deeps: Brooch of the Wardens
}

# Tips a game change made wrong, by stage: these replace a guide's tip too (None drops it), each
# with the hotfix that changed the game.
GAME_TIPS = {
    # Hotfix of 2026-12-09: freed, Mason Connery takes the quest back at the prison entrance.
    96335: {"h": "Once the group frees him, Mason Connery waits at the Alcaz Prison entrance: "
                 "hand the quest in to him there."},
}

def comment_tips():
    """Tips from the players' Wowhead comments (tools/dungeonprep/comments.py), in our own words:
    `comment-tips.json`, quest id -> stage -> English text. A guide's tip and TIPS win."""
    path = os.path.join(HERE, "comment-tips.json")
    if not os.path.exists(path):
        return {}
    with open(path, encoding="utf-8") as fh:
        return {int(q): by for q, by in json.load(fh).items()}


# A class quest the dungeon's list has is a chain for the dungeon too (owner's decision of
# 2026-11-22: every class's quests that lead into or are done in a dungeon show there, also
# where its levelling guide leaves them to a class guide). Not the tier 0.5 set exchanges, which
# are gear turn-ins over many runs, not steps of a dungeon run (owner's decision of 2026-11-18).
# They go into D.set instead: the whole tier 0.5 chain (these quests and every level 58+ quest
# linked to them as a step before or after), which the journal shows only at the top level, folded
# under the list (owner's decision of 2026-11-22).
SET_LEVEL = 58
SET_QUESTS = {"An Earnest Proposition", "Just Compensation", "Anthion's Parting Words",
              "Saving the Best for Last"}
CLASS_SKIP = {97179}  # Collection of Goods, the Forever copy of the set exchange
ALL_CLASSES = 1 + 2 + 4 + 8 + 16 + 64 + 128 + 256 + 1024


def add_class_masks(quests):
    """WoW Forever's own copies of class quests often have no class mask in QuestieDB (the
    Alliance Darkreaver Menace): Wowhead's list of WoW Forever class quests (the Worth It
    snapshot) gives it, so the quest shows only for its class."""
    path = os.path.join(HERE, "..", "worthit", "wowhead-classquests.json")
    if not os.path.exists(path):
        return
    with open(path, encoding="utf-8") as fh:
        for w in json.load(fh)["quests"]:
            q = quests.get(w["id"])
            if q is not None and not q.get(Q_CLASSES) and w.get("classes"):
                q[Q_CLASSES] = w["classes"]


def drop_replaced_set(quests):
    """WoW Forever gives the tier 0.5 hand-ins under its own ids (84147-84210, 974xx, from the
    new Deliana and Mokvar; QuestieDB's Forever corrections), so the Era quests 8905-9022 of the
    same name are gone from the game: they would show twice, with no place to take them."""
    forever = {q.get(Q_NAME) for qid, q in quests.items() if qid >= 84000 and q.get(Q_NAME) in SET_QUESTS}
    for qid in range(8905, 9023):
        if qid in quests and quests[qid].get(Q_NAME) in forever:
            del quests[qid]


def add_set_masks(quests):
    """WoW Forever's copies of the tier 0.5 quests have no class mask either: each asks for
    pieces of one class's set, so it takes the mask of the original quests that ask for the
    same piece (an item every class turns in, such as a key, tells nothing)."""
    of_item = {}
    for q in quests.values():
        mask = q.get(Q_CLASSES) or 0
        if mask and q.get(Q_NAME) in SET_QUESTS:
            for o in seq((q.get(Q_OBJECTIVES) or {}).get(3) or {}):
                of_item.setdefault(o.get(1), set()).add(mask)
    for q in quests.values():
        if q.get(Q_CLASSES) or q.get(Q_NAME) not in SET_QUESTS:
            continue
        masks = set()
        for o in seq((q.get(Q_OBJECTIVES) or {}).get(3) or {}):
            found = of_item.get(o.get(1)) or set()
            if len(found) == 1:
                masks |= found
        if len(masks) == 1:
            q[Q_CLASSES] = masks.pop()


def class_quest(qid, q):
    mask = q.get(Q_CLASSES) or 0
    return (mask and mask & ALL_CLASSES != ALL_CLASSES and qid not in CLASS_SKIP
            and q.get(Q_NAME) not in SET_QUESTS)


# Quests whose work the game moved out of the dungeon: the data still ties it there, so the
# "inside" mark of that part is dropped by hand (the quest stays in the dungeon's list).
OUTSIDE_WORK = {
    93604: "d",  # Agamaggan's Blood: the elite area outside Razorfen Downs too (hotfix of 2026-11-17)
    # What the players' comments on Wowhead put outside the instance (tools/dungeonprep/comments.py):
    959: "d",  # Trouble at the Docks: Mad Magglish walks the cave before the portal
    6626: "d",  # A Host of Evil: the elites of the thorny maze outside Razorfen Downs
    721: "d",  # A Sign of Hope: Hammertoe Grez camps in the cave before Uldaman's portal
    722: "d",  # Amulet of Secrets: Magregan Deepshadow patrols that cave
    1360: "d",  # Reclaimed Treasures: the chests in the halls outside Uldaman
    2342: "d",  # Reclaimed Treasures, the Horde copy
    7068: "d",  # Shadowshard Fragments: the elementals before Maraudon's purple portal
    7070: "d",  # Shadowshard Fragments, the Horde copy
    92432: "d",  # An Alarming Request: a breadcrumb to Archmage Modera outside the portal
}
# Quests whose work is done in the dungeon while the data cannot place it there (an object or
# item with no spawns): quest id -> the flags to add.
INSIDE_WORK = {
    4735: "d",  # Egg Collection: the dragon eggs of the Rookery in Upper Blackrock Spire
    3374: "d",  # The Essence of Eranikus: from the Shade of Eranikus in the Sunken Temple
    3528: "d",  # The God Hakkar: the egg is filled at the altar of the Sunken Temple
    2930: "d",  # Data Rescue: the punch card machines of Gnomeregan
    # What the players' comments on Wowhead put inside (tools/dungeonprep/comments.py); the flags
    # to add are any of t, d, h:
    92415: "t",  # Remember That I Love You: the letter lies by a boss deep in the Ruins of Lordaeron
    95161: "t",  # Remember That I Love You, the Horde copy
    95795: "t",  # Fallen in the Fen: taken in the Excavation
    95647: "h",  # Lost in the Thicket Things: handed in on the ramp by the last boss
    95772: "h",  # Songblade Search: handed in at the tent of the Dragonmaw part
    95790: "t",  # Digestible Research: taken at the start of Shaper's Terrace
    96265: "t",  # Secret of the Barrow Deeps: its gemstone is made of shards of five bosses there
}

# Each dungeon's levelling guides in Guidelime_DungeonQuests (the part of the file name after
# the levels): the quest chains a player takes for it while levelling, for each faction.
GDQ_FILES = {
    "THANES": ["The_Hall_of_Thanes"], "RFC": ["Ragefire_Chasm"], "LORDAERON": ["Ruins_of_Lordaeron"],
    "DM": ["Deadmines"], "WC": ["Wailing_Caverns"], "SFK": ["Shadowfang_Keep"],
    "EXCAVATION": ["Excavation_Site_Wetlands"], "BFD": ["Blackfathom_Deeps"], "STOCKS": ["The_Stockade"],
    "DALARAN": ["City_of_Dalaran"], "RFK": ["Razorfen_Kraul"], "GNOMER": ["Gnomeregan"],
    "SM": ["Scarlet_Monastery_Armory", "Scarlet_Monastery_Cathedral", "Scarlet_Monastery_Graveyard",
           "Scarlet_Monastery_Library"],
    "DROWNED": ["The_Drowned_City"], "RFD": ["Razorfen_Downs"], "KROLDOK": ["Krol_dok_Stronghold"],
    "ULDA": ["Uldaman"], "ZF": ["Zul_Farrak"], "ALCAZ": ["Alcaz_Prison"], "MARA": ["Maraudon"],
    "ST": ["The_Temple_of_Atal_Hakkar"], "BRD": ["Blackrock_Depths"], "BLACKMAW": ["Blackmaw_Hold"],
    "DME": ["Dire_Maul_East"], "DMN": ["Dire_Maul_North"], "DMW": ["Dire_Maul_West"],
    "LBRS": ["Lower_Blackrock_Spire"], "UBRS": ["Upper_Blackrock_Spire"], "SCHOLO": ["Scholomance"],
    "SHAPERS": ["The_Shapers_Terrace"], "STRATL": ["Stratholme_Living"], "STRATU": ["Stratholme_Undead"],
}

# The way in of each dungeon: the zone's area id and the spot on its map in percent. Read
# off the game's maps by hand (QuestieDB has no entrances); check one in the game when moved.
ENTRANCES = {
    "RFC": (1637, 52.0, 49.6), "WC": (17, 46.0, 36.4), "DM": (40, 42.5, 71.7), "SFK": (130, 44.8, 67.8),
    "BFD": (331, 14.2, 13.9), "STOCKS": (1519, 40.5, 55.9), "GNOMER": (1, 24.3, 39.8), "RFK": (17, 42.3, 89.9),
    "SM": (85, 82.9, 33.2), "RFD": (17, 49.0, 93.9), "ULDA": (3, 44.0, 12.3), "ZF": (440, 38.7, 20.0),
    "MARA": (405, 29.1, 62.5), "ST": (8, 69.9, 53.5), "BRD": (46, 29.4, 37.6), "LBRS": (46, 29.4, 37.6),
    "UBRS": (46, 29.4, 37.6), "DME": (357, 59.0, 44.9), "DMW": (357, 59.0, 44.9), "DMN": (357, 59.0, 44.9),
    "SCHOLO": (28, 69.4, 73.2), "STRATL": (139, 27.4, 11.6), "STRATU": (139, 27.4, 11.6),
    # Forever: Krol'dok from the Riverglades guide run; the rest stand at the NPC next to the way
    # in (QuestieDB has no entrances and no site gives numbers yet), so check them in the game.
    "THANES": (1537, 33.2, 48.0), "LORDAERON": (85, 61.9, 66.0), "EXCAVATION": (11, 38.8, 52.4),
    "DALARAN": (36, 14.3, 59.6), "DROWNED": (33, 25.5, 25.0), "KROLDOK": (16591, 44.4, 26.5),
    "ALCAZ": (15, 70.3, 18.9), "BLACKMAW": (16, 42.4, 20.9), "SHAPERS": (490, 34.9, 22.1),
    # Raids: Mount Hyjal (616) from Wowhead's raid guides, Onyxia from AllTheThings.
    "HYJAL": (616, 89.0, 32.0), "BARROW": (616, 70.0, 62.0), "ONYXIA": (15, 52.3, 76.2),
}


# Zones and dungeons on Kalimdor (area ids); every other zone is in the Eastern Kingdoms.
KALIMDOR = [14, 15, 16, 17, 141, 148, 215, 331, 357, 361, 400, 405, 406, 440, 490, 493, 618, 1377,
            1637, 1638, 1657, 2437, 718, 719, 491, 722, 1176, 2100, 2557, 16985,
            616, 16597, 16871, 17180, 2159]


def seq(t):
    return [t[k] for k in sorted(t)] if isinstance(t, dict) else []


def required_skill(q):
    """The profession a quest asks for: (skill line, rank), or (0, 0). A rank without a line says nothing."""
    ask = q.get(Q_SKILL)
    if not isinstance(ask, dict) or not ask.get(1):
        return 0, 0
    return ask[1], ask.get(2) or 1


def all_skills(quests):
    """Quest -> (skill line, rank): its own, else the one an earlier quest it cannot do without asks
    for (Fiery Plate Gauntlets comes only after Hot Fiery Death, a blacksmith's quest)."""
    known = {}

    def ask(qid, way=()):
        if qid in known:
            return known[qid]
        q = quests.get(qid)
        if q is None or qid in way:
            return 0, 0
        found = required_skill(q)
        if not found[0]:
            before = [ask(p, way + (qid,)) for p in seq(q.get(Q_PRE_GROUP) or {})]
            one = [ask(p, way + (qid,)) for p in seq(q.get(Q_PRE_SINGLE) or {})]
            # any one of these opens the quest, so all of them must ask for the same profession
            if one and len({line for line, _ in one}) == 1:
                before.append(min(one, key=lambda s: s[1]))
            found = max(before, key=lambda s: (s[0] > 0, s[1]), default=(0, 0))
        if not way:
            known[qid] = found
        return found

    return {qid: ask(qid) for qid in quests}


def zones_of(rec, spawns_key, zone_key):
    z = set()
    if rec.get(zone_key):
        z.add(rec[zone_key])
    if isinstance(rec.get(spawns_key), dict):
        z.update(rec[spawns_key].keys())
    return z


def lua_str(s):
    return '"' + (s or "").replace("\\", "\\\\").replace('"', '\\"') + '"'


def num(v):
    return ("%.1f" % v).rstrip("0").rstrip(".") if v else "0"


def lua_list(values):
    return "{" + ",".join(str(v) for v in values) + "}"


def load_xp(root):
    """Quest -> (quest level, experience at that level), from QuestieDB's Forever QuestXP tables
    (the classic table, then what players' traces measured in WoW Forever). Read as text."""
    out = {}
    d = os.path.join(root, "support", "Forever", "QuestXP")
    for name in ("xpDB-classic.lua", "xpDB-traces.lua"):
        path = os.path.join(d, name)
        if not os.path.exists(path):
            continue
        with open(path, encoding="utf-8") as fh:
            for m in re.finditer(r"^\s*(?:QuestXP\.db)?\[(\d+)\]\s*=\s*\{\s*(\d+)\s*,\s*(\d+)\s*\}", fh.read(), re.M):
                out[int(m.group(1))] = (int(m.group(2)), int(m.group(3)))
    return out


def load_att(root):
    """Dungeon key -> {quest id: "A" | "H" | ""} from an AllTheThings checkout,
    {quest id: {"pre", "alt", "lvl"}} of every quest there, and the side of the quests in its
    zone files (quest id -> "A" | "H" | ""); all empty without one."""
    if not root:
        return {}, {}, {}
    base = os.path.join(root, ".contrib", ".db", "forever")
    folder = os.path.join(base, "dungeons & raids")
    out, links, sides = {}, {}, {}
    for key, name in ATT_FILES.items():
        path = os.path.join(folder, name + ".lua")
        if os.path.exists(path):
            out[key] = att.quests(path)
        else:
            print("no AllTheThings file for %s: %s" % (key, path))
    # A chain may start in a zone file (The Missing Kor'kron in Orgrimmar's).
    for d, _, files in sorted(os.walk(base)):
        for f in sorted(files):
            if f.endswith(".lua"):
                if os.path.relpath(d, base).split(os.sep)[0] == "zones":
                    for qid, side in att.quests(os.path.join(d, f)).items():
                        sides.setdefault(qid, side)
                for qid, link in att.links(os.path.join(d, f)).items():
                    have = links.setdefault(qid, {"pre": [], "alt": [], "lvl": 0, "breadcrumb": False})
                    have["pre"] += [p for p in link["pre"] if p not in have["pre"]]
                    have["alt"] += [a for a in link["alt"] if a not in have["alt"]]
                    have["lvl"] = have["lvl"] or link["lvl"]
                    have["breadcrumb"] = have["breadcrumb"] or link["breadcrumb"]
    return out, links, sides


def add_att_links(quests, links):
    """Fills in what QuestieDB lacks from ATT: the quests before one (State Secrets needs the
    Document Box of More Valuable Than Gold; Grark Lorkrub needs KILL ON SIGHT: High Ranking
    Dark Iron Officials), and for WoW Forever's own quests also the copies that close it and the
    level it opens at. A quest ATT marks as a breadcrumb is never a quest before: it only sends
    the player on. QuestieDB's own values always stay."""
    for qid, link in links.items():
        q = quests.get(qid)
        if q is None:
            continue
        races = q.get(Q_RACES) or 0
        # ATT names the copy of the other faction too (A Light in Dark Places): only a quest
        # the same races can take stands before this one.
        pre = [p for p in link["pre"] if p in quests and not (links.get(p) or {}).get("breadcrumb")
               and (not races or not quests[p].get(Q_RACES) or races & quests[p][Q_RACES])]
        if qid < FOREVER_QUESTS:
            if pre and not seq(q.get(Q_PRE_SINGLE) or {}) and not seq(q.get(Q_PRE_GROUP) or {}):
                q[Q_PRE_GROUP if len(pre) > 1 else Q_PRE_SINGLE] = {i + 1: p for i, p in enumerate(pre)}
            continue
        if pre and not seq(q.get(Q_PRE_SINGLE) or {}) and not seq(q.get(Q_PRE_GROUP) or {}):
            q[Q_PRE_GROUP if len(pre) > 1 else Q_PRE_SINGLE] = {i + 1: p for i, p in enumerate(pre)}
        alt = [a for a in link["alt"] if a in quests]
        if alt and not seq(q.get(Q_EXCLUSIVE) or {}):
            q[Q_EXCLUSIVE] = {i + 1: a for i, a in enumerate(alt)}
        if link["lvl"] and not q.get(Q_REQ_LEVEL):
            q[Q_REQ_LEVEL] = link["lvl"]


def add_starters(quests):
    """Hand-set givers and takers the data lacks (STARTERS, FINISHERS)."""
    for field, table in ((Q_STARTED_BY, STARTERS), (Q_FINISHED_BY, FINISHERS)):
        for qid, nid in table.items():
            q = quests.get(qid)
            if q is not None and not seq((q.get(field) or {}).get(1) or {}):
                q.setdefault(field, {})[1] = {1: nid}


def load_guides(root, tips=None):
    """Dungeon key -> set of quest ids from a Guidelime_DungeonQuests checkout, or {}. `tips`
    gets each quest's tips by stage (guides.tips), the first guide's first."""
    if not root:
        return {}
    names = os.listdir(root)
    out = {}
    for key, files in GDQ_FILES.items():
        for f in files:
            found = [n for n in names if re.match(r"^\d+(-\d+)?_" + re.escape(f) + r"\.lua$", n)]
            if len(found) != 1:
                print("no Guidelime_DungeonQuests guide for %s: %s" % (key, f))
                continue
            path = os.path.join(root, found[0])
            out.setdefault(key, set()).update(guides.quests(path))
            if tips is not None:
                for qid, by in guides.tips(path).items():
                    for stage, text in by.items():
                        tips.setdefault(qid, {}).setdefault(stage, text)
    return out


# Our language -> the game client's locale of QuestieDB's translations (Polish has no client).
GAME_LOCALES = {"de": "deDE", "es": "esES", "fr": "frFR", "pt": "ptBR", "ru": "ruRU", "zh": "zhCN"}


def game_objectives(root):
    """{lang: {quest: objective}}: the game's own text of each quest in that language, from
    QuestieDB's l10n lookups (the Forever ones, else the Classic ones)."""
    out = {}
    for lang, loc in GAME_LOCALES.items():
        for flavor in ("Forever", "Classic"):
            path = os.path.join(root, "l10n", flavor, "lookupQuests", loc + ".lua")
            if os.path.exists(path):
                break
        else:
            continue
        src = open(path, encoding="utf-8").read()
        m = re.search(r"loadstring\(\[(=*)\[\s*return\s*(.*?)\]\1\]", src, re.S)
        if not m:
            continue
        got = {}
        for qid, row in luadata.parse(m.group(2)).items():
            lines = row.get(2) if isinstance(row, dict) else None
            if isinstance(lines, dict):
                text = " ".join(v for _, v in sorted(lines.items()) if isinstance(v, str) and v.strip())
                text = re.sub(r"[ \t\r\n]+", " ", text).strip()
                if text:
                    got[qid] = text
        out[lang] = got
    return out


def write_translations(texts, tips, game=None):
    """Data_<lang>.lua: the objectives and the guide tips in each language. An objective is the
    game's own text where QuestieDB has it (`game`), else ours from tools/i18n. A file keeps only
    what is translated; the rest shows in English. Each file returns at once on a client of
    another language, so only one language stays in memory."""
    game = game or {}
    need = {}
    for qid, t in texts.items():
        if t:
            for lang in i18n.LANGS:
                if qid not in game.get(lang, {}):
                    need.setdefault(t, set()).add(lang)
    tr_text = i18n.sync("dungeonprep-objectives", {t: sorted(ls) for t, ls in need.items()})
    tr_tips = i18n.sync("dungeonprep-tips", [t for by in tips.values() for t in by.values()])
    for lang in i18n.LANGS:
        lines = [
            "-- Generated by tools/dungeonprep/build_data.py from tools/i18n. Do not edit.",
            "local _, ns = ...",
            "if ns.lang ~= %s then return end" % lua_str(lang),
            "local D = ns.Data",
            "D.L = { text = {}, tips = {} }",
            "local text, tips = D.L.text, D.L.tips",
        ]
        for qid in sorted(texts):
            v = game.get(lang, {}).get(qid) or (tr_text.get(texts[qid]) or {}).get(lang)
            if v and texts[qid]:
                lines.append("text[%d]=%s" % (qid, lua_str(i18n.font_safe(v, lang))))
        for qid in sorted(tips):
            parts = []
            for k in "tdh":
                v = (tr_tips.get(tips[qid].get(k)) or {}).get(lang)
                if v:
                    parts.append("%s=%s" % (k, lua_str(i18n.font_safe(v, lang))))
            if parts:
                lines.append("tips[%d]={%s}" % (qid, ",".join(parts)))
        out = os.path.join(os.path.dirname(OUT), "Data_%s.lua" % lang)
        with open(out, "w", encoding="utf-8", newline="\n") as f:
            f.write("\n".join(lines) + "\n")


def main(root, att_root=None, gdq_root=None):
    # The data files and the Forever corrections, where everything Forever added lives.
    quests, npcs, objects, items = questie.load_forever(root)
    quest_xp = load_xp(root)
    att_quests, att_links, att_zone_side = load_att(att_root)
    add_att_links(quests, att_links)
    add_starters(quests)
    add_class_masks(quests)
    drop_replaced_set(quests)
    add_set_masks(quests)
    guide_tips = {}
    guide_quests = load_guides(gdq_root, guide_tips)
    for qid, by in list(TIPS.items()) + list(comment_tips().items()):
        for stage, text in by.items():
            guide_tips.setdefault(qid, {}).setdefault(stage, text)
    for qid, by in GAME_TIPS.items():
        for stage, text in by.items():
            if text is None:
                guide_tips.get(qid, {}).pop(stage, None)
            else:
                guide_tips.setdefault(qid, {})[stage] = text
    # A zone file speaks only for a quest it calls both factions' and QuestieDB gives no race
    # mask: Loren Ravenlock (tier 1 tokens) is a Horde NPC in QuestieDB, his quests are not.
    att_side = {qid: s for qid, s in att_zone_side.items() if s == "" and not (quests.get(qid) or {}).get(Q_RACES)}
    for listed in att_quests.values():
        att_side.update(listed)

    area_to_key = {}
    for key, areas, _, _, _ in DUNGEONS:
        for a in areas:
            area_to_key[a] = inst(key)

    # A mob or object belongs to a dungeon when every place it spawns is inside it.
    def inside(zones):
        keys = {area_to_key.get(z) for z in zones}
        if len(keys) == 1 and None not in keys:
            return keys.pop()

    named = {n: inst(k) for k, ids in NPCS.items() for n in ids}

    def npc_key(nid):
        if nid in named:
            return named[nid]
        return inside(zones_of(npcs.get(nid) or {}, N_SPAWNS, N_ZONE))

    def obj_key(oid):
        return inside(zones_of(objects.get(oid) or {}, O_SPAWNS, O_ZONE))

    # An item belongs to a dungeon when most of what drops it is there.
    def item_key(iid):
        it = items.get(iid) or {}
        sources = [npc_key(n) for n in seq(it.get(I_NPC_DROPS) or {})]
        sources += [obj_key(o) for o in seq(it.get(I_OBJECT_DROPS) or {})]
        if not sources:
            return None
        best = max(set(sources), key=sources.count)
        if best and sources.count(best) * 3 >= len(sources) * 2:
            return best

    # The items that start a quest: its startedBy items, the items whose startQuest names it,
    # and its sourceItemId when no NPC or object gives it. An item without drops takes the drops
    # of the item of the same name that has them: the Forever data often lists the drop only
    # on one faction's copy (Krol'dok Moulding: Tunk drops 267138, the Horde quest names 267137).
    starts_of = {}
    for iid, it in items.items():
        if it.get(I_START_QUEST):
            starts_of.setdefault(it[I_START_QUEST], set()).add(iid)
    twins = {}
    for iid, it in items.items():
        if it.get(I_NAME) and (seq(it.get(I_NPC_DROPS) or {}) or seq(it.get(I_OBJECT_DROPS) or {})):
            twins.setdefault(it[I_NAME], []).append(iid)

    def start_items(qid, q):
        sb = q.get(Q_STARTED_BY) or {}
        ids = set(seq(sb.get(3) or {})) | starts_of.get(qid, set())
        if q.get(Q_SOURCE_ITEM) and not seq(sb.get(1) or {}) and not seq(sb.get(2) or {}):
            ids.add(q[Q_SOURCE_ITEM])
        out = set()
        for i in ids:
            it = items.get(i) or {}
            if seq(it.get(I_NPC_DROPS) or {}) or seq(it.get(I_OBJECT_DROPS) or {}):
                out.add(i)
            else:
                out.update(twins.get(it.get(I_NAME), [i]))
        return sorted(out)

    # By instance: the wings of one share its quests until wings_of splits them.
    ranges = {}
    for k, _, _, lo, hi in DUNGEONS:
        was = ranges.get(inst(k), (lo, hi))
        ranges[inst(k)] = (min(lo, was[0]), max(hi, was[1]))
    by_dungeon = {k: [] for k in ranges}
    def exchange(q):
        sb, fb = q.get(Q_STARTED_BY) or {}, q.get(Q_FINISHED_BY) or {}
        objs = seq(sb.get(2) or {})
        return (not seq(sb.get(1) or {}) and not seq(sb.get(3) or {}) and objs
                and not seq(fb.get(1) or {}) and set(objs) == set(seq(fb.get(2) or {})))

    dropped = []
    for qid, q in quests.items():
        level = q.get(Q_LEVEL)
        if not level:
            continue
        if ((q.get(Q_SPECIAL) or 0) & REPEATABLE and qid not in ONCE) or exchange(q):
            dropped.append(qid)
            continue
        keys = set()
        if q.get(Q_ZONE) in area_to_key:
            keys.add(area_to_key[q[Q_ZONE]])
        obj = q.get(Q_OBJECTIVES) or {}
        keys.update(npc_key(o.get(1)) for o in seq(obj.get(1) or {}))
        keys.update(obj_key(o.get(1)) for o in seq(obj.get(2) or {}))
        keys.update(item_key(o.get(1)) for o in seq(obj.get(3) or {}))
        # Started by an item that drops there (Krol'dok Moulding from Tunk).
        keys.update(item_key(i) for i in start_items(qid, q))
        text = " ".join(t for t in seq(q.get(Q_TEXT) or {}) if isinstance(t, str))
        for k, words in WORDS.items():
            if qid >= 90000 and any(w in text for w in words):
                keys.add(k)
        for k, ids in QUESTS.items():
            if qid in ids:
                keys.add(inst(k))
        keys.discard(None)
        for k in keys:
            lo, hi = ranges[k]
            # Cloth and leather turn-ins are level 60 everywhere; keep quests near the dungeon.
            if lo - 6 <= level <= hi + 4:
                by_dungeon[k].append(qid)
        # ATT lists the quest under the dungeon (checked in the game): it belongs there too.
        for k, listed in att_quests.items():
            if qid in listed and qid not in by_dungeon[k]:
                by_dungeon[k].append(qid)
        # A step of a levelling chain for the dungeon, also the ones outside it (the key quests).
        for k, listed in guide_quests.items():
            if qid in listed and qid not in by_dungeon[inst(k)]:
                by_dungeon[inst(k)].append(qid)

    # The first spawn in the zone, in map percent; 0, 0 when it is not on a map (inside).
    def spot(rec, spawns_key, zone):
        pts = seq((rec.get(spawns_key) or {}).get(zone) or {})
        if pts:
            xy = seq(pts[0])
            if len(xy) >= 2 and xy[0] >= 0 and xy[1] >= 0:
                return xy[0], xy[1]
        return 0, 0

    # The zone to show: its own zone, unless it spawns only elsewhere (QuestieDB moved Rexxar
    # to Desolace and kept Feralas as his zone), then the first zone with a spawn.
    def home(rec, spawns_key, zone_key):
        zs = sorted(zones_of(rec, spawns_key, zone_key))
        zone = rec.get(zone_key) or (zs[0] if zs else 0)
        if zone and spot(rec, spawns_key, zone) == (0, 0):
            for z in sorted((rec.get(spawns_key) or {}).keys()):
                if spot(rec, spawns_key, z) != (0, 0):
                    return z
        return zone

    def starter(q):
        sb = q.get(Q_STARTED_BY) or {}
        for nid in seq(sb.get(1) or {}):
            n = npcs.get(nid) or {}
            zone = home(n, N_SPAWNS, N_ZONE)
            if not zone and n.get(N_NAME) in OUTSIDE_NPCS:
                return (n[N_NAME],) + OUTSIDE_NPCS[n[N_NAME]]
            return (n.get(N_NAME) or "", zone) + spot(n, N_SPAWNS, zone)
        for oid in seq(sb.get(2) or {}):
            o = objects.get(oid) or {}
            zone = home(o, O_SPAWNS, O_ZONE)
            return (o.get(O_NAME) or "", zone) + spot(o, O_SPAWNS, zone)
        for iid in seq(sb.get(3) or {}) or ([q[Q_SOURCE_ITEM]] if q.get(Q_SOURCE_ITEM) else []):
            return item_place(items.get(iid) or {})
        return "", 0, 0, 0

    def item_place(it):
        """An item that starts a quest is taken where it lies or drops: the object that holds it,
        else the mob that drops it and has the most spawns. Named "Item (Source)"."""
        name = it.get(I_NAME) or ""
        best, most = None, -1
        for key, recs, spawns, zkey, nkey in ((I_OBJECT_DROPS, objects, O_SPAWNS, O_ZONE, O_NAME),
                                              (I_NPC_DROPS, npcs, N_SPAWNS, N_ZONE, N_NAME)):
            for rid in seq(it.get(key) or {}):
                rec = recs.get(rid) or {}
                zs = sorted(zones_of(rec, spawns, zkey))
                zone = rec.get(zkey) or (zs[0] if zs else 0)
                x, y = spot(rec, spawns, zone)
                pts = rec.get(spawns) if isinstance(rec.get(spawns), dict) else {}
                n = sum(len(seq(v)) for v in pts.values())
                if zone and (x or y) and n > most:
                    best, most = (rec.get(nkey) or "", zone, x, y), n
            if best:
                break
        if not best:
            return name, 0, 0, 0
        return (name if best[0] in ("", name) else "%s (%s)" % (name, best[0]),) + best[1:]

    # "A" or "H" when the quest is for one faction only: from its race mask, else from the
    # NPCs that give and take it (QuestieDB leaves the race mask 0 on many such quests).
    ALLIANCE, HORDE = 1 + 4 + 8 + 64, 2 + 16 + 32 + 128

    def att_says(qid):
        """ATT's faction for a Forever quest, or None: QuestieDB's race masks are sometimes
        wrong there (Important Heirlooms is for both factions, QuestieDB says Alliance)."""
        if qid >= FOREVER_QUESTS and qid in att_side:
            return att_side[qid]

    def faction(q, qid=None):
        if qid is not None and att_says(qid) is not None:
            return att_says(qid)
        races = q.get(Q_RACES) or 0
        low = races % 2 ** 32
        if races:
            if low & ALLIANCE and not low & HORDE:
                return "A"
            if low & HORDE and not low & ALLIANCE:
                return "H"
            return ""
        for key in (Q_STARTED_BY, Q_FINISHED_BY):
            for nid in seq((q.get(key) or {}).get(1) or {}):
                f = (npcs.get(nid) or {}).get(N_FACTION)
                if f in ("A", "H"):
                    return f
        return ""

    def finisher(q):
        fb = q.get(Q_FINISHED_BY) or {}
        for nid in seq(fb.get(1) or {}):
            n = npcs.get(nid) or {}
            zone = home(n, N_SPAWNS, N_ZONE)
            if not zone and n.get(N_NAME) in OUTSIDE_NPCS:
                return (n[N_NAME],) + OUTSIDE_NPCS[n[N_NAME]]
            return (n.get(N_NAME) or "", zone) + spot(n, N_SPAWNS, zone)
        for oid in seq(fb.get(2) or {}):
            o = objects.get(oid) or {}
            zone = home(o, O_SPAWNS, O_ZONE)
            return (o.get(O_NAME) or "", zone) + spot(o, O_SPAWNS, zone)
        return "", 0, 0, 0

    rewards = {}
    for iid, it in items.items():
        for qid in seq(it.get(I_QUEST_REWARDS) or {}):
            rewards.setdefault(qid, []).append(iid)
    for qid, more in MORE_REWARDS.items():
        rewards[qid] = sorted(set(rewards.get(qid, [])) | set(more))

    # The dungeon mobs a quest needs: kill targets and what drops its items, inside `keys`, the
    # dungeons that list it (Pix Xizzix's sets send to two or three).
    def targets(q, keys):
        found = {}
        obj = q.get(Q_OBJECTIVES) or {}
        for o in seq(obj.get(1) or {}):
            if npc_key(o.get(1)) in keys:
                found[o.get(1)] = True
        for o in seq(obj.get(3) or {}):
            it = items.get(o.get(1)) or {}
            drops = [n for n in seq(it.get(I_NPC_DROPS) or {}) if npc_key(n) in keys]
            if 0 < len(drops) <= 2:
                for n in drops:
                    found[n] = True
        out = [(npcs.get(n) or {}) for n in found]
        # "[DNT] Kill Credit: ..." are the game's hidden credit dummies, nobody a player meets.
        out = [n for n in out if n.get(N_NAME) and not n[N_NAME].startswith("[DNT]")]
        out.sort(key=lambda n: (n.get(N_MAX_LEVEL) or 0, n.get(N_NAME)))
        return list(dict.fromkeys(n[N_NAME] for n in out))[:4]

    # Where a dungeon quest happens: "t" when it is taken inside the dungeon, "d" when its
    # work is done there, "h" when it is handed in there. Taken or handed in inside: the NPC or
    # object stands in the dungeon (or, in the classic data, nowhere on a map: it shows up
    # during the run, as Celebras the Redeemed does), or the starting item drops there. Done
    # inside: a mob, object or item of its objectives is the dungeon's, or its objective names
    # the dungeon. When the data cannot tell, there is no flag: the mark is only ever a hint.
    names = {inst(k): [n[4:] if n.startswith("The ") else n] + WORDS.get(k, [])
             for k, _, n, _, _ in DUNGEONS for n in [WINGS[k][2] if k in WINGS else n]}
    areas_of = {inst(k): a for k, a, _, _, _ in DUNGEONS}

    def stands_in(side, key, qid):
        for nid in seq(side.get(1) or {}):
            n = npcs.get(nid) or {}
            if npc_key(nid) == key:
                return True
            if n.get(N_NAME) in OUTSIDE_NPCS:
                return False
            if qid < FOREVER_QUESTS and not zones_of(n, N_SPAWNS, N_ZONE) and not n.get(N_ZONE):
                return True
            return False
        for oid in seq(side.get(2) or {}):
            o = objects.get(oid) or {}
            if obj_key(oid) == key:
                return True
            return qid < FOREVER_QUESTS and not zones_of(o, O_SPAWNS, O_ZONE) and not o.get(O_ZONE)
        return False

    def inside_flags(qid, key):
        q = quests[qid]
        sb = q.get(Q_STARTED_BY) or {}
        flags = ""
        if stands_in(sb, key, qid) or (not seq(sb.get(1) or {}) and not seq(sb.get(2) or {})
                                       and any(item_key(i) == key for i in start_items(qid, q))):
            flags += "t"
        obj = q.get(Q_OBJECTIVES) or {}
        work = (any(npc_key(o.get(1)) == key for o in seq(obj.get(1) or {}))
                or any(obj_key(o.get(1)) == key for o in seq(obj.get(2) or {}))
                or any(item_key(o.get(1)) == key for o in seq(obj.get(3) or {})))
        text = objective(q)
        handed = stands_in(q.get(Q_FINISHED_BY) or {}, key, qid)
        # Without such an objective: a talk that starts and ends inside, or an escort from inside.
        if not work and flags:
            work = (handed and q.get(Q_ZONE) in areas_of[key]) or text.startswith("Escort ")
        if work or any(w in text for w in names[key]):
            flags += "d"
        if handed:
            flags += "h"
        flags = "".join(f for f in "tdh" if f in flags or f in INSIDE_WORK.get(qid, ""))
        return "".join(f for f in flags if f not in OUTSIDE_WORK.get(qid, ""))

    def pres(qid):
        q = quests.get(qid) or {}
        return seq(q.get(Q_PRE_GROUP) or {}) + seq(q.get(Q_PRE_SINGLE) or {})[:1]

    # The place of a quest in its chain: steps before it (the longest way back) and after it.
    after = {}
    for qid, q in quests.items():
        for p in pres(qid):
            after.setdefault(p, []).append(qid)

    def depth(qid, seen=()):
        if qid in seen or len(seen) > 30:
            return 0
        return max([1 + depth(p, seen + (qid,)) for p in pres(qid) if p in quests] or [0])

    def rest(qid, seen=()):
        if qid in seen or len(seen) > 30:
            return 0
        return max([1 + rest(n, seen + (qid,)) for n in after.get(qid, []) if n in quests] or [0])

    # The tier 0.5 chain: the SET_QUESTS and every level 58+ step linked to them.
    set_ids = {qid for qid, q in quests.items() if q.get(Q_NAME) in SET_QUESTS}
    todo = list(set_ids)
    while todo:
        cur = todo.pop()
        for n in pres(cur) + after.get(cur, []):
            if n in quests and n not in set_ids and (quests[n].get(Q_LEVEL) or 0) >= SET_LEVEL:
                set_ids.add(n)
                todo.append(n)

    # The whole chain a quest is in, first step first: back along the longest way, then on
    # along the longest way of quests for the same faction.
    def chain(qid):
        side = faction(quests[qid], qid)
        mask = quests[qid].get(Q_CLASSES) or 0

        # Of several quests before (any one of them opens the step: the tier 0.5 hand-ins of every
        # class and side), the one of the quest's own class and side.
        def fits(p):
            pm = quests[p].get(Q_CLASSES) or 0
            ps = faction(quests[p], p)
            return (not mask or not pm or bool(mask & pm)) and ps in ("", side)

        path, cur = [qid], qid
        while len(path) < 15:
            back = [p for p in pres(cur) if p in quests and p not in path]
            singles = [p for p in seq(quests[cur].get(Q_PRE_SINGLE) or {}) if p in quests and p not in path]
            if singles and singles[0] in back and not fits(singles[0]):
                back = [p for p in back if p != singles[0]] + [p for p in singles if fits(p)][:1]
            if not back:
                break
            cur = max(back, key=lambda p: (fits(p), depth(p), -p))
            path.insert(0, cur)
        cur = qid
        while len(path) < 15:
            nxt = [n for n in after.get(cur, []) if n not in path and faction(quests[n], n) in ("", side)]
            if not nxt:
                break
            cur = max(nxt, key=lambda n: (rest(n), -n))
            path.append(cur)
        return path if len(path) > 1 else []

    # Each wing's quests out of its instance's (see WINGS).
    walks = {}
    if att_root:
        folder = os.path.join(att_root, ".contrib", ".db", "forever", "dungeons & raids")
        for i in {w[0] for w in WINGS.values()}:
            path = os.path.join(folder, ATT_FILES[i] + ".lua")
            if os.path.exists(path):
                walks[i] = att.walk(path)

    def wing_hints(qid, key):
        """The wings of an instance the mobs, items and NPCs a quest names stand in (ATT)."""
        w = walks.get(key) or {}
        npc_wing = {n: g for n, g in w.get("order") or [] if g}
        item_wing = {}
        for n, its in (w.get("loot") or {}).items():
            for i in its:
                if int(n) in npc_wing:
                    item_wing.setdefault(i, set()).add(npc_wing[int(n)])
        q = quests[qid]
        obj = q.get(Q_OBJECTIVES) or {}
        found = set()
        for o in seq(obj.get(1) or {}):
            if o.get(1) in npc_wing:
                found.add(npc_wing[o.get(1)])
        for o in seq(obj.get(3) or {}):
            it = items.get(o.get(1)) or {}
            for n in seq(it.get(I_NPC_DROPS) or {}):
                if n in npc_wing:
                    found.add(npc_wing[n])
            found |= item_wing.get(o.get(1), set())
        for side in (Q_STARTED_BY, Q_FINISHED_BY):
            for n in seq((q.get(side) or {}).get(1) or {}):
                if n in npc_wing:
                    found.add(npc_wing[n])
        return found

    def wings_of(key):
        """Wing key -> its quests, for an instance of WINGS."""
        children = [k for k, *_ in DUNGEONS if k in WINGS and WINGS[k][0] == key]
        by_att = {WINGS[c][1]: c for c in children}
        own = {}
        ids = by_dungeon[key]
        for qid in ids:
            got = {c for c in children if qid in guide_quests.get(c, ())}
            got |= {c for c in children if qid in WING_QUESTS.get(c, ()) or qid in QUESTS.get(c, ())}
            if not got:
                got = {by_att[g] for g in wing_hints(qid, key) if g in by_att}
            if got:
                own[qid] = got
        # A step of a chain goes where the chain's other steps of this instance go.
        for _ in range(4):
            for qid in ids:
                if qid in own:
                    continue
                near = set()
                for n in pres(qid) + after.get(qid, []) + chain(qid):
                    near |= own.get(n, set())
                if near:
                    own[qid] = near
        alone = [qid for qid in ids if qid not in own]
        if alone:
            print("%s: no wing, in every wing: %s" % (key, ", ".join(
                "%d %s" % (q, quests[q].get(Q_NAME)) for q in sorted(alone))))
        return {c: sorted(q for q in ids if c in own.get(q, children)) for c in children}

    split = {}
    for key in {w[0] for w in WINGS.values()}:
        split.update(wings_of(key))

    def quests_of(key):
        return split[key] if key in split else sorted(by_dungeon[key])

    def objective(q):
        texts = [t for t in seq(q.get(Q_TEXT) or {}) if isinstance(t, str) and t.strip()]
        # QuestieDB's texts may carry double spaces; collapse them so the i18n keys stay put
        text = re.sub(r"[ \t\r\n]+", " ", " ".join(texts)).strip()
        return text[:300]

    lines = [
        "-- Generated by tools/dungeonprep/build_data.py from QuestieDB (Forever data). Do not edit.",
        "-- Quest data (c) the Questie team and contributors, GPLv3.",
        "-- Dungeon quest lists checked against AllTheThings (MIT); levelling chains from",
        "-- Guidelime_DungeonQuests (https://github.com/JanRK/Guidelime_DungeonQuests, GPLv3).",
        "local _, ns = ...",
        "local D = {}",
        "ns.Data = D",
        "-- { key, area ids, English name, min level, max level }",
        "D.dungeons = {",
    ]
    for key, areas, name, lo, hi in sorted(DUNGEONS, key=lambda d: (d[3], d[4])):
        ea, ex, ey = ENTRANCES[key]
        lines.append("{%s,%s,%s,%d,%d,%d,%s,%s}," % (lua_str(key), lua_list(areas), lua_str(name), lo, hi,
                                                     ea, num(ex), num(ey)))
    lines.append("}")
    lines.append("-- (the last three: the entrance's area id and its spot on that zone's map)")
    lines.append("-- Raid -> how many players it takes; the contents list these apart.")
    lines.append("D.raids = {%s}" % ",".join("%s=%d" % (k, n) for k, n in sorted(RAIDS.items())))
    lines.append("-- Dungeon -> quests.")
    lines.append("D.byDungeon = {")
    used = set()
    for key, *_ in DUNGEONS:
        ids = quests_of(key)
        used.update(ids)
        lines.append("%s=%s," % (key, lua_list(ids)))
    lines.append("}")
    lines.append("-- Dungeon -> the quests of its levelling chains (from Guidelime_DungeonQuests, GPLv3).")
    lines.append("D.main = {")
    for key, *_ in DUNGEONS:
        ids = sorted(q for q in quests_of(key)
                     if (q in guide_quests.get(key, ()) or q in MAIN_EXTRA.get(key, ())
                     or class_quest(q, quests[q])) and q not in set_ids)
        if ids:
            lines.append("%s=%s," % (key, lua_list(ids)))
    lines.append("}")
    lines.append("-- Dungeon -> the quests of the tier 0.5 set chain, shown only at the top level.")
    lines.append("D.set = {")
    for key, *_ in DUNGEONS:
        ids = sorted(q for q in quests_of(key) if q in set_ids)
        if ids:
            lines.append("%s=%s," % (key, lua_list(ids)))
    lines.append("}")
    lines.append("-- Quest -> { English name, level, required level, race mask, class mask,")
    lines.append("--   who starts it, the area id there, quests before it (all of them), quests before it (one of them),")
    lines.append("--   quests that close it, faction (A, H or \"\" for both), x, y on the zone map,")
    lines.append("--   who takes it back, the area id there, x, y, chain step, chain length }.")
    lines.append("D.quest = {")
    key_of = {}
    for key in by_dungeon:
        for qid in by_dungeon[key]:
            key_of.setdefault(qid, set()).add(key)
    for qid in sorted(used):
        q = quests[qid]
        who, area, x, y = starter(q)
        fwho, farea, fx, fy = finisher(q)
        before, later = depth(qid), rest(qid)
        lines.append("[%d]={%s,%d,%d,%d,%d,%s,%d,%s,%s,%s,%s,%s,%s,%s,%d,%s,%s,%d,%d}," % (
            qid, lua_str(q.get(Q_NAME)), q.get(Q_LEVEL) or 0, q.get(Q_REQ_LEVEL) or 0,
            0 if att_says(qid) == "" else q.get(Q_RACES) or 0,
            q.get(Q_CLASSES) or 0, lua_str(who), area or 0, lua_list(seq(q.get(Q_PRE_GROUP) or {})),
            lua_list(seq(q.get(Q_PRE_SINGLE) or {})), lua_list(seq(q.get(Q_EXCLUSIVE) or {})),
            lua_str(faction(q, qid)), num(x), num(y), lua_str(fwho), farea or 0, num(fx), num(fy),
            before + 1 if before + later else 0, before + later + 1 if before + later else 0))
    lines.append("}")
    # Quests before the dungeon quests that are not dungeon quests themselves, for their names.
    chains = {qid: chain(qid) for qid in used}
    others = set()
    for qid in used:
        for p in pres(qid) + chains[qid]:
            if p not in used and p in quests:
                others.add(p)
    skills = all_skills(quests)
    lines.append("-- Quests only a profession can take (also through an earlier quest): quest -> { skill line, rank }.")
    lines.append("D.skill = {")
    for qid in sorted(used | others):
        line, rank = skills[qid]
        if line:
            lines.append("[%d]={%d,%d}," % (qid, line, rank))
    lines.append("}")
    lines.append("-- Other quests of a chain: quest -> { English name, level, who starts it, the area id there, x, y }.")
    lines.append("D.pre = {")
    for qid in sorted(others):
        q = quests[qid]
        who, area, x, y = starter(q)
        lines.append("[%d]={%s,%d,%s,%d,%s,%s}," % (qid, lua_str(q.get(Q_NAME)), q.get(Q_LEVEL) or 0, lua_str(who),
                                                    area or 0, num(x), num(y)))
    lines.append("}")
    lines.append("-- Quest -> its whole chain, first step first (dungeon quests and D.pre quests).")
    lines.append("D.chain = {")
    for qid in sorted(used):
        if chains[qid]:
            lines.append("[%d]=%s," % (qid, lua_list(chains[qid])))
    lines.append("}")
    lines.append("-- Quest -> its objective in English (the game's own text replaces it while it is in the log).")
    lines.append("D.text = {")
    for qid in sorted(used):
        t = objective(quests[qid])
        if t:
            lines.append("[%d]=%s," % (qid, lua_str(t)))
    lines.append("}")
    lines.append("-- Quest -> the items it rewards (both the ones it gives and the ones to choose from).")
    lines.append("D.reward = {")
    for qid in sorted(used):
        if rewards.get(qid):
            lines.append("[%d]=%s," % (qid, lua_list(sorted(rewards[qid]))))
    lines.append("}")
    lines.append("-- Quest -> the experience it gives at its own level (less for a character far above it).")
    lines.append("D.xp = {")
    # The chain steps outside the dungeon (D.pre) too: their pages show it.
    # QuestieDB first, else the Wowhead snapshot of tools/dungeonprep/questxp.py (WoW Forever's own quests).
    wowhead_xp = {}
    if os.path.exists(os.path.join(HERE, "wowhead-questxp.json")):
        with open(os.path.join(HERE, "wowhead-questxp.json"), encoding="utf-8") as fh:
            wowhead_xp = {int(k): v for k, v in json.load(fh)["quests"].items()}
    for qid in sorted(used | others):
        xp = quest_xp[qid][1] if qid in quest_xp else 0
        if xp <= 0:
            xp = wowhead_xp.get(qid, 0)
        if xp > 0:
            lines.append("[%d]=%d," % (qid, xp))
    lines.append("}")
    lines.append("-- Dungeon -> quest -> what of it happens inside the dungeon: t taken, d done, h handed in.")
    lines.append("D.inside = {")
    for key, *_ in DUNGEONS:
        parts = ["[%d]=%s" % (qid, lua_str(f)) for qid in quests_of(key)
                 for f in [inside_flags(qid, inst(key))] if f]
        if parts:
            lines.append("%s={%s}," % (key, ",".join(parts)))
    lines.append("}")
    lines.append("-- Quest -> the dungeon mobs it needs, lowest level first (a rough boss order).")
    lines.append("D.target = {")
    for qid in sorted(used):
        t = targets(quests[qid], key_of[qid])
        if t:
            lines.append("[%d]={%s}," % (qid, ",".join(lua_str(n) for n in t)))
    lines.append("}")
    lines.append("-- Quest -> its quest items: { item id, English name }, for the objective rows before")
    lines.append("--   the quest is in the log (the game gives the counts then).")
    lines.append("D.goal = {")
    for qid in sorted(used):
        obj = quests[qid].get(Q_OBJECTIVES) or {}
        goal = [(o.get(1), (items.get(o.get(1)) or {}).get(I_NAME)) for o in seq(obj.get(3) or {})]
        goal = [(i, n) for i, n in goal if i and n][:4]
        if goal:
            lines.append("[%d]={%s}," % (qid, ",".join("{%d,%s}" % (i, lua_str(n)) for i, n in goal)))
    lines.append("}")
    lines.append("-- Quest -> tips from its Guidelime_DungeonQuests guide (GPLv3), in English:")
    lines.append("--   t taking it, d its work, h handing it in.")
    lines.append("D.tips = {")
    for qid in sorted(used):
        by = guide_tips.get(qid)
        if by:
            lines.append("[%d]={%s}," % (qid, ",".join("%s=%s" % (k, lua_str(by[k])) for k in "tdh" if k in by)))
    lines.append("}")
    lines.append("-- Area ids on Kalimdor; the rest are in the Eastern Kingdoms.")
    lines.append("D.kalimdor = %s" % lua_list(KALIMDOR))
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    write_translations({qid: objective(quests[qid]) for qid in used},
                       {qid: guide_tips[qid] for qid in used if qid in guide_tips}, game_objectives(root))
    print(", ".join("%s %d" % (k, len(quests_of(k))) for k, *_ in DUNGEONS))
    print("quests %d, %d bytes; left out %d repeatable or exchange quests" % (
        len(used), os.path.getsize(OUT), len(dropped)))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".", sys.argv[2] if len(sys.argv) > 2 else None,
         sys.argv[3] if len(sys.argv) > 3 else None)
