"""Writes Gulli-DungeonPrep/MapData.lua: the route and the boss spots of each dungeon map
(D.map), read from ForeverDungeonRoutes (github.com/Checkov23/ForeverDungeonRoutes, GPL-3
since 1.7.0, MIT before; Data/DefaultRoutes.lua) as text.

    python3 tools/dungeonprep/build_maps.py <ForeverDungeonRoutes checkout>

A spot is tied to our boss by its English name in JournalData.lua (D.boss), so the map shows
the journal's boss. A point is 0..1 of the game's map of that floor (1503 x 1002 with its
frame); the art in Maps/ has the same frame (tools/dungeonprep/maps.py).
Our drawings of the raids were made from version 1.7.0 of that addon (its tag v1.7.0): later versions
drew Hyjal Summit and the Barrow Deeps on other frames, so a newer checkout moves every spot and `geo`
of these two off our drawings. Take v1.7.0 until they are drawn again.

A new map: a row in MAPS and LABELS, the floor art in tools/dungeonprep/maps/<KEY><n>.jpg, then this
script and maps.py.
"""
import os
import pathlib
import re
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from build_journal import by_order  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "Gulli-DungeonPrep" / "MapData.lua"
JOURNAL = ROOT / "Gulli-DungeonPrep" / "JournalData.lua"
POS = ROOT / "Gulli-DungeonPrep" / "PosData.lua"

# our dungeon key -> [(ForeverDungeonRoutes key, its floor map ids)], the parts in our floor order:
# a dungeon of several wings (Scarlet Monastery, Dire Maul, Blackrock Spire) has one part per wing
MAPS = {
    "RFC": [("ragefire", [213])],
    "WC": [("wailingcaverns", [279])],
    "DM": [("deadmines", [291, 292])],
    "SFK": [("shadowfang", [310, 311, 316, 312, 313, 314, 315])],
    "BFD": [("blackfathom", [221, 222, 223])],
    "STOCKS": [("stockade", [225])],
    "GNOMER": [("gnomeregan", [226, 227, 228, 229])],
    "RFK": [("razorfenkraul", [301])],
    "SM": [("sm_graveyard", [302]), ("sm_library", [303]), ("sm_armory", [304]), ("sm_cathedral", [305])],
    "RFD": [("razorfendowns", [300])],
    "ULDA": [("uldaman", [230, 231])],
    "ZF": [("zulfarrak", [219])],
    "MARA": [("maraudon@both", [280, 281])],
    "BRD": [("blackrockdepths", [242, 243])],
    "DME": [("diremaul_east", [239, 240])],
    "DMN": [("diremaul_north", [235])],
    "DMW": [("diremaul_west", [236, 237, 238])],
    # one ForeverDungeonRoutes key with a route per side: "key@side" reads the route "default:<side>"
    "STRATL": [("stratholme@living", [317])],
    "STRATU": [("stratholme@undead", [318])],
    "THANES": [("hallofthanes", [1030651])],
    "LORDAERON": [("ruinsoflordaeron", [1029991])],
    "EXCAVATION": [("excavationsite", [1029981])],
    "DALARAN": [("dalaran", [1029591, 1029592])],
    "DROWNED": [("drownedcity", [1029701, 1029702])],
    "KROLDOK": [("kroldok", [1030391])],
    "ALCAZ": [("alcazprison", [1029941, 1029942])],
    "BLACKMAW": [("blackmawhold", [1029741, 1029742, 1029743, 1029744, 1029745, 1029746])],
    "SHAPERS": [("shapersterrace", [1030011])],
    # the raids (owner's OK of 2026-12-11): the game has maps for none of them but Onyxia's Lair
    "HYJAL": [("hyjalsummit", [1029811, 1029812, 1029813, 1029814])],
    "BARROW": [("barrowdeeps", [1030521])],
    "ONYXIA": [("onyxia", [248])],
}
# where each floor's name goes, on the name scroll of its drawing: x, y and the room for the
# name, 0..1 of the frame; maps.py draws a scroll there when the drawing has none. Keep it clear
# of the floor tabs (top left) and New run (top right).
# more entrances than the route's start, { floor, x, y }: Maraudon's first floor is entered from the
# orange side (the route's start) and from the purple side, the start of ForeverDungeonRoutes' purple route
# (owner, 2026-12-02)
DOORS = {
    "MARA": [(1, 0.7666, 0.6559)],
}
# where a map's way in really is, when ForeverDungeonRoutes starts its route elsewhere: { floor, x, y },
# laid in front of the first main way (owner, 2026-12-02: the Excavation Site is entered from the north,
# above the lake)
ENTRY = {
    "EXCAVATION": (1, 0.6978, 0.2194),
}
LABELS = {
    "DM": [(0.5243, 0.0808, 0.19), (0.87, 0.9, 0.17)],
    "RFC": [(0.32, 0.098, 0.24)],
    "THANES": [(0.79, 0.9, 0.27)],
    "LORDAERON": [(0.5, 0.11, 0.27)],  # outdoor: the top, clear of the strip
    "WC": [(0.71, 0.1, 0.26)],
    "SFK": [(0.51, 0.085, 0.25), (0.51, 0.92, 0.25), (0.51, 0.085, 0.25), (0.51, 0.085, 0.25), (0.5, 0.075, 0.25),
            (0.5, 0.075, 0.25), (0.5, 0.075, 0.25)],
    "BFD": [(0.5, 0.065, 0.24), (0.5, 0.07, 0.3), (0.5, 0.07, 0.3)],
    "STOCKS": [(0.51, 0.065, 0.2)],
    "GNOMER": [(0.46, 0.065, 0.2), (0.49, 0.065, 0.22), (0.49, 0.065, 0.22), (0.5, 0.065, 0.3)],
    "RFK": [(0.5, 0.065, 0.25)],
    "SM": [(0.5, 0.075, 0.25), (0.38, 0.07, 0.28), (0.4, 0.075, 0.22), (0.5, 0.07, 0.25)],
    "RFD": [(0.545, 0.065, 0.3)],
    "ULDA": [(0.76, 0.11, 0.2), (0.73, 0.11, 0.22)],
    "ZF": [(0.8, 0.88, 0.27)],
    "LBRS": [(0.15, 0.08, 0.2)] * 5,
    "SCHOLO": [(0.15, 0.08, 0.2)] * 4,
    "ST": [(0.15, 0.08, 0.2)] * 5,
    "UBRS": [(0.15, 0.08, 0.2)] * 4,
    "MARA": [(0.67, 0.06, 0.17), (0.54, 0.06, 0.2)],
    "BRD": [(0.53, 0.07, 0.3), (0.29, 0.075, 0.22)],
    "DME": [(0.72, 0.07, 0.28), (0.46, 0.07, 0.28)],
    "DMN": [(0.63, 0.075, 0.28)],
    "DMW": [(0.45, 0.055, 0.2), (0.45, 0.05, 0.2), (0.53, 0.91, 0.28)],
    "STRATL": [(0.5, 0.075, 0.2)],
    "STRATU": [(0.24, 0.84, 0.22)],
    "EXCAVATION": [(0.5, 0.104, 0.27)],  # outdoor
    "DALARAN": [(0.5, 0.11, 0.27), (0.29, 0.13, 0.27)],  # the first outdoor
    "DROWNED": [(0.5, 0.11, 0.27), (0.75, 0.1, 0.27)],
    "KROLDOK": [(0.5, 0.11, 0.27)],  # outdoor
    "ALCAZ": [(0.75, 0.9, 0.27), (0.79, 0.9, 0.27)],
    "SHAPERS": [(0.5, 0.11, 0.27)],  # outdoor
    "BLACKMAW": [(0.5, 0.11, 0.27)] + [(0.79, 0.9, 0.27)] * 3 + [(0.84, 0.9, 0.27), (0.79, 0.9, 0.27)],
    "HYJAL": [(0.5, 0.065, 0.3)] * 4,
    "BARROW": [(0.5, 0.065, 0.3)],
    "ONYXIA": [(0.5, 0.065, 0.3)],
}
# a boss ForeverDungeonRoutes names otherwise than the game (its note says "Called X in the game")
ALIASES = {"Infurnus": "Magmatus", "The Butcher": "The Baron",
           # one spot for an event or a pair, named by the journal's boss of it
           "Ring of Law": "Anub'shiah", "Warder Stilgiss & Verek": "Warder Stilgiss and Verek",
           "Spirestone Battle Lord, Spirestone Lord Magus": "Spirestone Battle Lord", "The Lost Dwarves": "Baelog",
           "Balnazzar": "Grand Crusader Dathrohan",
           # two dragons the journal shows as one entry: the spot of the first
           "Dreamscythe": "Dreamscythe and Weaver", "Hazzas": "Hazzas and Morphaz",
           # another spelling
           "Lord Alexei Barov": "Lord Alexi Barov", "Handler Ashka": "War Handler Ashka", "Overseer Mugg": "Overlord Mugg",
           "Pyromancer Braxton": "\"Pyromancer\" Braxton"}
# a spot of ForeverDungeonRoutes that is no boss of the journal (a group of rares in one spot, ...)
SKIP = {"Razorfen Spearhide", "The Vault", "Bijou", "Old Ironbark", "Knot Thimblejack",
        "Highland Horror", "Mana Elemental", "Deathless Guardians", "Tunk", "Zalfan Moonshadow",
        "Commander Folkar", "Ravasaur Hunters", "King Op",
        "Weaver", "Morphaz"}   # the second dragon of a pair the journal shows as one
# A stop ForeverDungeonRoutes has only as a note: our key -> [(kind, floor id, x, y, journal name)].
# The Sunken Temple's six trolls stand on the balconies of the upper gallery: one stop for all,
# on the gallery (set by hand, owner's request of 2026-12-01).
# Watchman Doomgrip comes only when the Vault's twelve Relic Coffers are opened: a side stop in the
# Vault behind Warder Stilgiss (owner's question of 2026-12-02).
HAND = {"ST": [("boss", 220, 0.585, 0.475, "Gasher")],
        "BRD": [("rare", 243, 0.6068, 0.6667, "Watchman Doomgrip")]}
# A stop ForeverDungeonRoutes puts where our drawing has no room: our key -> its name there -> x, y on
# our drawing; a way through the old spot goes through the new one. Blackrock Depths (owner's review of
# 2026-12-02): Stilgiss and Verek in the Vault drawn off the ring, Angerforge on the landing under the stairs
MOVE = {"BRD": {"Warder Stilgiss & Verek": (0.5961, 0.6547), "General Angerforge": (0.364, 0.778)},
        # ForeverDungeonRoutes puts these beside the drawn rooms (game rooms of WMOAreaTable agree with the drawing)
        "STRATL": {"Archivist Galford": (0.2515, 0.7465), "Crimson Hammersmith": (0.0998, 0.489),
                   "Cannon Master Willey": (0.0466, 0.509)},
        # ForeverDungeonRoutes does not know where the prison's bosses stand yet and lines them up
        # at the gate: their rooms (Prison of Desire, Enfeeblement Chamber, Seat of the Raven) as
        # its own room boxes give them, the pins of another map addon agree
        "BARROW": {"Ravus and Darlissa": (0.6122, 0.6421), "Del'lynar Songwood": (0.6031, 0.3829),
                   "Sonya Darkhallow": (0.7561, 0.3326)}}
# A boss of the map that is no boss of the way: our key -> its name there -> kind. The Barrow Deeps'
# prison three open only with the Watchers' reputation, but they are bosses of the way (owner's
# request of 2026-12-12), numbered 6 to 8 after the Well of Sorrow.
KINDS = {}
# A route of our own made from ForeverDungeonRoutes' main ways: our key -> its pieces in order, each an
# index of its main ways (of the map's floors, in file order) or (floor, points), a way it lacks. The
# map's links between floors come from where the pieces change floor, so the order is the way the
# raid goes. Hyjal (owner's OK of 2026-12-11): from the gate to Bandalar, the east and the south
# wing from his platform, the north wing down the shaft by the lake into the Undergrove, back up
# by the flight from its platform to the shaft, through the circle under Bandalar into the
# Rootspire, and after Nythus the Dreambound Pinnacle. Nobody wrote down yet how the Pinnacle is
# reached: its way starts at the rocks at the top of the circle.
HYJAL_SHAFT, HYJAL_CIRCLE, HYJAL_FLIGHT = (0.5238, 0.3629), (0.3879, 0.4868), (0.3902, 0.3459)


def hyjal(main):
    start, east, north, under, south, roots = main
    # Gharalis' platform lies on the Undergrove's first long straight: a point there, so he is passed
    # on it, not on the way back
    under = under[:2] + [0.3702, 0.373] + under[2:]
    back = []  # from Kathris back the way the Undergrove came to its flight up
    for i in range(len(under) - 2, -1, -2):
        back += under[i:i + 2]
        if abs(under[i] - 0.4059) < 1e-3:
            break
    up = []  # from the shaft back to Bandalar, on to the circle under his platform
    for i in range(len(north) - 2, -1, -2):
        up += north[i:i + 2]
    return [(1, start), (1, east), (1, south), (1, north), (2, under), (2, back + list(HYJAL_FLIGHT)),
            (1, up + list(HYJAL_CIRCLE)), (3, roots), (4, [0.5, 0.25, 0.5, 0.5, 0.498, 0.8298])]


ROUTES = {"HYJAL": hyjal}
# keys whose stops follow their route (the raids: the journal's order is by part, not by the way)
ALONG = {"HYJAL", "BARROW", "ONYXIA"}
# The order a raid really kills its bosses where ForeverDungeonRoutes' way passes them otherwise:
# our key -> boss names first, the other stops after them in the way's order. The Barrow Deeps
# (owner's report of 2026-12-12, two Warcraft Logs raids, gGtdNcZnFMyrYxRQ and KJgVqYzdwnW4vM76):
# Chillhowl in the middle first, the Well of Sorrow last; the three between came in another order
# in each log, Amethrax always second of them.
STOP_ORDER = {"BARROW": ["Chillhowl", "Khalith the Dreadspinner", "Amethrax", "Elder Tangleclaw", "Well of Sorrow",
                         "Del'lynar Songwood", "Ravus and Darlissa", "Sonya Darkhallow"]}
MISSING = []

# A map of our own instead of ForeverDungeonRoutes' (owner's request of 2026-12-02): Lower Blackrock
# Spire as the five levels of WowPeek's overview (tools/dungeonprep/wowpeek.py), not the game's six
# maps of the whole spire. Points are pixels of that overview, part by part: the bosses where it
# prints their Atlas number (AtlasLoot's AtlasMapBossID: 4 Butcher, 5 Omokk, 6 Battle Lord and
# Lord Magus, 7 Vosh'gajin, 9 Voone, 12 Bannok, 13 Smolderweb, 14 Crystal Fang, 15 Urok, 16 Zigris,
# 17 Halycon and Gizrul, 18 Ghok, 19 Wyrmthalak), the way from the passage a level is entered by
# (A the door, then C, D, E, F) past its bosses to the next one. `also` keeps the game's maps of the
# spire, which tell the wing (ns.CurrentDungeon), since no floor of ours is one of them.
# map 220's frame (PosData: x north from -718.52 to -255.17, y west from -252.27 to 442.76) as a geo row
GEO_220 = (109, 0, -1 / (442.76 + 252.27), 442.76 / (442.76 + 252.27), -1 / (-255.17 + 718.52), 0, -255.17 / (-255.17 + 718.52))
OWN = {
    "LBRS": {
        "also": [253, 252, 251, 250, 254, 255],
        # where ForeverDungeonRoutes puts the same bosses on the game's maps: the arrow's anchors
        "game": [("lowerblackrock", [253, 252, 251, 250, 254, 255])],
        "paths": [
            (1, [(133, 122), (172, 116), (200, 150), (232, 175), (230, 213), (245, 232), (285, 222), (315, 217), (343, 201)]),
            (2, [(475, 100), (480, 150), (491, 197), (505, 180), (521, 168)]),
            (3, [(521, 320), (495, 300), (468, 272), (510, 262), (549, 253)]),
            (4, [(559, 351), (550, 358), (470, 358), (432, 372), (430, 413), (440, 450), (524, 489), (548, 474),
                 (470, 470), (425, 440), (425, 390), (412, 440), (396, 484)]),
            (5, [(225, 388), (215, 410), (300, 420), (316, 441), (250, 425), (195, 437), (185, 400),
                 (167, 356), (175, 322), (260, 320), (332, 305)]),
        ],
        "stops": [
            ("boss", 1, 230, 213, "Highlord Omokk"),
            ("rare", 1, 245, 232, "Spirestone Battle Lord"),
            ("rare", 1, 315, 217, "Spirestone Butcher"),
            ("boss", 2, 491, 197, "Shadow Hunter Vosh'gajin"),
            ("boss", 3, 468, 272, "War Master Voone"),
            ("rare", 4, 430, 413, "Bannok Grimaxe"),
            ("rare", 4, 524, 489, "Crystal Fang"),
            ("boss", 4, 548, 474, "Mother Smolderweb"),
            ("boss", 4, 425, 390, "Urok Doomhowl"),
            ("boss", 5, 316, 441, "Quartermaster Zigris"),
            ("boss", 5, 195, 437, "Halycon"),
            ("boss", 5, 208, 422, "Gizrul the Slavener"),
            ("rare", 5, 167, 356, "Ghok Bashguud"),
            ("boss", 5, 332, 305, "Overlord Wyrmthalak"),
        ],
        # the encounters the game names (ENCOUNTER_END), as ForeverDungeonRoutes had them
        "encounters": {"Highlord Omokk": 267, "Shadow Hunter Vosh'gajin": 268, "War Master Voone": 269,
                       "Mother Smolderweb": 270, "Urok Doomhowl": 271, "Quartermaster Zigris": 272,
                       "Gizrul the Slavener": 273, "Halycon": 274, "Overlord Wyrmthalak": 275},
    },
    # Atlas' maps (owner's request of 2026-12-02): the numbers are AtlasLoot's AtlasMapBossID, the
    # letters the passages between the parts; a way may come back to a part it left.
    "SCHOLO": {
        "game": [("scholomance", [306, 307, 308, 309])],
        "paths": [
            (1, [(255, 158), (200, 180), (147, 66), (125, 173), (40, 173)]),
            (2, [(290, 115), (350, 100), (419, 78)]),
            (1, [(40, 173), (72, 225), (133, 231), (155, 250), (97, 365), (97, 392), (206, 237)]),
            (3, [(181, 365), (232, 290), (302, 363), (233, 443), (345, 363)]),
            (4, [(355, 363), (386, 429), (465, 363), (388, 270), (395, 363)]),
        ],
        "stops": [
            ("optional", 1, 147, 66, "Kirtonos the Herald"), ("boss", 2, 419, 78, "Jandice Barov"),
            ("boss", 1, 72, 225, "Rattlegore"), ("boss", 1, 133, 231, "Marduk Blackpool"), ("boss", 1, 155, 250, "Vectus"),
            ("boss", 1, 97, 392, "Ras Frostwhisper"), ("optional", 1, 97, 365, "Kormok"),
            ("boss", 3, 232, 290, "Lorekeeper Polkelt"), ("boss", 3, 302, 363, "Doctor Theolen Krastinov"),
            ("boss", 3, 233, 443, "Instructor Malicia"), ("boss", 4, 386, 429, "The Ravenian"),
            ("boss", 4, 465, 363, "Lord Alexi Barov"), ("boss", 4, 388, 270, "Lady Illucia Barov"),
            ("boss", 4, 395, 363, "Darkmaster Gandling"),
        ],
        # where each stop and way stands on the drawings (owner's reviews of 2026-12-02 and 2026-12-04)
        "px": {
            "paths": [
                (1, [(752, 334), (900, 340), (745, 215), (774, 105), (650, 300), (548, 338)]),
                (2, [(335, 525), (800, 450), (1236, 334)]),
                (1, [(548, 338), (605, 485), (724, 454), (767, 457), (658, 718), (655, 833), (862, 478)]),
                (3, [(470, 500), (655, 210), (920, 495), (660, 780), (1060, 462)]),
                (4, [(520, 520), (605, 750), (865, 495), (600, 240), (600, 515)]),
            ],
            "stops": {"Kirtonos the Herald": (774, 105), "Jandice Barov": (1236, 334), "Rattlegore": (605, 485),
                      "Marduk Blackpool": (724, 454), "Vectus": (767, 457), "Kormok": (658, 718),
                      "Ras Frostwhisper": (655, 833), "Lorekeeper Polkelt": (655, 210),
                      "Doctor Theolen Krastinov": (920, 495), "Instructor Malicia": (660, 780),
                      "The Ravenian": (605, 750), "Lord Alexi Barov": (865, 495),
                      "Lady Illucia Barov": (600, 240), "Darkmaster Gandling": (600, 515)},
        },
        "encounters": {"Kirtonos the Herald": 2805, "Jandice Barov": 2804, "Rattlegore": 2811, "Marduk Blackpool": 2809,
                       "Vectus": 2813, "Ras Frostwhisper": 2810, "Kormok": 3055, "Lorekeeper Polkelt": 2808,
                       "Doctor Theolen Krastinov": 2802, "Instructor Malicia": 2803, "The Ravenian": 2812,
                       "Lord Alexi Barov": 2807, "Lady Illucia Barov": 2806, "Darkmaster Gandling": 2801},
    },
    # The Sunken Temple as Reyes' four levels of the game's map 220, redrawn in our style (owner's
    # pick of 2026-12-05), and our own drawing of the main level (Jammal'an, the Avatar, the dragons,
    # the Shade) as the fifth, since Reyes has no level for those bosses. Points are pixels of the
    # drawing itself (1503 x 1002); `geo` per floor: Reyes' levels lie on the frame of map 220
    # (its world box in PosData.lua), the fifth keeps the fit of the overview it was drawn from.
    "ST": {
        "drawing": True,
        "also": [220],
        "geo": [GEO_220] * 4 + [(109, 0.000136584, -0.00128033, 0.702602, -0.00180286, 0.000212205, -0.42404)],
        "paths": [
            # the entrance (the portal), down the hall to the lower ring
            (1, [(755, 258), (750, 340), (760, 450), (750, 700)]),
            # the Hall of Serpents: round the ring to the stairs down
            (2, [(795, 40), (795, 175), (1090, 440), (930, 790)]),
            # the Pit of Refuse: down to Atal'alarion's pool and back
            (3, [(690, 215), (760, 90), (910, 100), (910, 450), (915, 560), (902, 681), (910, 300)]),
            # the balcony of the Hall of the Cursed: the six trolls each at his statue
            (4, [(745, 60), (750, 250), (540, 528), (655, 355), (852, 350), (965, 528), (855, 700), (655, 700),
                 (745, 900)]),
            # the main level
            (5, [(750, 85), (691, 230), (1099, 334), (420, 405), (701, 787), (753, 517), (987, 792)]),
        ],
        "stops": [
            ("optional", 3, 902, 681, "Atal'alarion"),
            ("boss", 4, 540, 528, "Gasher"), ("boss", 4, 655, 355, "Hukku"), ("boss", 4, 852, 350, "Loro"),
            ("boss", 4, 965, 528, "Mijan"), ("boss", 4, 855, 700, "Zolo"), ("boss", 4, 655, 700, "Zul'Lor"),
            ("boss", 5, 1099, 334, "Jammal'an the Prophet"), ("optional", 5, 420, 405, "Avatar of Hakkar"),
            ("boss", 5, 701, 787, "Hazzas and Morphaz"), ("boss", 5, 753, 517, "Dreamscythe and Weaver"),
            ("boss", 5, 987, 792, "Shade of Eranikus"),
        ],
        "encounters": {"Atal'alarion": 2814, "Jammal'an the Prophet": 488, "Dreamscythe and Weaver": 486,
                       "Hazzas and Morphaz": 491, "Avatar of Hakkar": 492, "Shade of Eranikus": 493},
    },
    "UBRS": {
        "game": [("upperblackrock", [1002295, 1002296, 1002297])],
        # ForeverDungeonRoutes rebuilt the spire's floors itself, on the frame of the game's spire maps
        "boxes": {1002295: 250, 1002296: 250, 1002297: 250},
        # the first part has no boss: its way in and the passage to the next part. The way in is
        # where the instance puts a player who comes in (world 78.4, -226 on map 229, the spot
        # the arrow showed at the door in the game); ForeverDungeonRoutes' first floor starts
        # more than 100 yards from it, which put the arrow beside the drawing and on floor 2
        "anchors": [(1, 12, 190, 1002295, 0.2668, 0.3824), (1, 62, 40, 1002295, 0.302, 0.215)],
        # the first part has only these two points: a weak pull toward the shared fit keeps them
        "pull": {1: 0.2},
        "paths": [
            (1, [(12, 190), (60, 190), (110, 150), (80, 90), (62, 40)]),
            (2, [(45, 268), (45, 325), (120, 400), (75, 420), (22, 410)]),
            (3, [(215, 190), (257, 102), (303, 102), (410, 102), (410, 165), (470, 210)]),
            (4, [(385, 410), (475, 348), (462, 375), (300, 420), (190, 437)]),
        ],
        "stops": [
            ("boss", 2, 45, 325, "Pyroguard Emberseer"), ("optional", 2, 120, 400, "Solakar Flamewreath"),
            ("optional", 3, 257, 102, "Goraluk Anvilcrack"), ("rare", 3, 303, 102, "Jed Runewatcher"),
            ("boss", 3, 410, 102, "Warchief Rend Blackhand"), ("boss", 4, 475, 348, "The Beast"),
            ("optional", 4, 462, 375, "Lord Valthalak"), ("boss", 4, 190, 437, "General Drakkisath"),
        ],
        # floor 4 as the drawing has it (owner's review of 2026-12-04): the Beast in the small room up
        # in the east, Valthalak in the hall under it, Drakkisath in the west of his hall
        "px": {
            "paths": {3: [(920, 700), (1195, 450), (1096, 699), (700, 690), (376, 676)]},
            "stops": {"The Beast": (1195, 450), "Lord Valthalak": (1096, 699), "General Drakkisath": (376, 676)},
        },
        "encounters": {"Pyroguard Emberseer": 3062, "Warchief Rend Blackhand": 3063, "The Beast": 3068,
                       "Lord Valthalak": 3070, "General Drakkisath": 3069},
    },
}


def pos_boxes():
    """uiMapID -> the world box of its frame and its instance, from PosData.lua"""
    text = POS.read_text(encoding="utf-8")
    return {int(m.group(1)): [float(v) for v in m.group(2).split(",")[:5]]
            for m in re.finditer(r"P\.floors\[(\d+)\] = \{ ([^}]*) \}", text)}


def game_spots(fdr_src, parts):
    """English boss name -> (uiMapID, x, y) where ForeverDungeonRoutes puts it on the game's map"""
    out = {}
    for fdr_key, part in parts:
        for m in re.finditer(r'\{kind="\w+", floor=(\d+), x=([\d.]+), y=([\d.]+), name="([^"]+)"', route_block(fdr_src, fdr_key)):
            if int(m.group(1)) in part:
                out.setdefault(ALIASES.get(m.group(4), m.group(4)), (int(m.group(1)), float(m.group(2)), float(m.group(3))))
    return out


def geo(key, o, fdr_src):
    """Per floor of an own map: { instance, a, b, c, d, e, f }, the world point (x north, y west) to
    0..1 of the floor's frame, u = a x + b y + c, w = d x + e y + f. Fitted from the bosses ForeverDungeonRoutes
    places on the game's maps: one linear part for the whole overview, each part's own shift, and each
    part's linear part pulled toward the shared one (an overview is drawn by hand, not to scale)."""
    import numpy as np
    from wowpeek import OVERVIEWS, scale
    boxes, spots = pos_boxes(), game_spots(fdr_src, o["game"])
    rows, inst = [], None
    for kind, fl, x, y, name in o["stops"]:
        g = spots.get(name)
        box = g and boxes.get(o.get("boxes", {}).get(g[0], g[0]))
        if not box:
            continue
        inst = int(box[0])
        # the inverse of ns.WorldToFloor
        wy, wx = box[4] - g[1] * (box[4] - box[3]), box[2] - g[2] * (box[2] - box[1])
        rows.append((fl, x, y, wx, wy))
    for fl, x, y, ui, gx, gy in o.get("anchors", []):
        box = boxes[o.get("boxes", {}).get(ui, ui)]
        inst = int(box[0])
        rows.append((fl, x, y, box[2] - gy * (box[2] - box[1]), box[4] - gx * (box[4] - box[3])))
    nparts = len(OVERVIEWS[key][1])
    parts = sorted({r[0] for r in rows})
    if not rows or len(parts) < nparts:
        sys.exit("%s: every floor needs a boss on the game's map for the arrow" % key)
    # world in hundreds of yards, so the pull toward the shared part weighs alike everywhere
    k = 0.01
    n = 4 + 2 * len(parts)
    a, b = [], []
    for fl, x, y, wx, wy in rows:
        i = parts.index(fl)
        r = [0.0] * n; r[0], r[1], r[4 + 2 * i] = wx * k, wy * k, 1; a.append(r); b.append(x)
        r = [0.0] * n; r[2], r[3], r[5 + 2 * i] = wx * k, wy * k, 1; a.append(r); b.append(y)
    shared = np.linalg.lstsq(np.array(a), np.array(b), rcond=None)[0]
    out, worst = [], 0.0
    for fl in range(1, nparts + 1):
        pts = [r for r in rows if r[0] == fl]
        lam = o.get("pull", {}).get(fl, 2.0)
        a, b = [], []
        for _, x, y, wx, wy in pts:
            a.append([wx * k, wy * k, 1, 0, 0, 0]); b.append(x)
            a.append([0, 0, 0, wx * k, wy * k, 1]); b.append(y)
        for j, c in zip((0, 1, 3, 4), shared[:4]):
            r = [0.0] * 6; r[j] = lam; a.append(r); b.append(lam * c)
        m = np.linalg.lstsq(np.array(a), np.array(b), rcond=None)[0]
        for _, x, y, wx, wy in pts:
            if os.environ.get("GEO_DEBUG"):
                print("  %s %d: %.0f, %.0f at %d, %d" % (key, fl, m[0] * wx * k + m[1] * wy * k + m[2] - x, m[3] * wx * k + m[4] * wy * k + m[5] - y, x, y))
            worst = max(worst, abs(m[0] * wx * k + m[1] * wy * k + m[2] - x), abs(m[3] * wx * k + m[4] * wy * k + m[5] - y))
        # then the overview's pixel to the frame, as wowpeek.spot does
        s, ox, oy = scale(key, fl)
        x0, y0 = OVERVIEWS[key][1][fl - 1][:2]
        su, sw = s / 1536, s / 1024
        out.append([inst, m[0] * k * su, m[1] * k * su, (ox + (m[2] - x0) * s) / 1536,
                    m[3] * k * sw, m[4] * k * sw, (oy + (m[5] - y0) * s) / 1024])
    print("%s: the arrow's fit misses a boss by at most %.0f pixels of the overview" % (key, worst))
    return out


def drawn(key, o):
    """`px` of an OWN row: per floor, a stop's or a way's spot in pixels of maps/<KEY><floor>.jpg
    (1503 x 1002), set on the drawing itself where Codex moved a room away from the overview.
    It wins over the overview's spot of the same stop (by name) or way point (by floor and index)."""
    from wowpeek import OVERVIEWS, scale
    px = o.get("px")
    if not px:
        return o

    def back(fl, X, Y):
        s, ox, oy = scale(key, fl)
        x0, y0 = OVERVIEWS[key][1][fl - 1][:2]
        return (X / 1503 * 1536 - ox) / s + x0, (Y / 1002 * 1024 - oy) / s + y0
    o = dict(o)
    stops = px.get("stops", {})
    o["stops"] = [(k, fl, *back(fl, *stops[n]), n) if n in stops else (k, fl, x, y, n) for k, fl, x, y, n in o["stops"]]
    paths = px.get("paths")
    if isinstance(paths, dict):
        # only some ways, by their place in "paths"
        paths = [(fl, paths[i]) if i in paths else (fl, None) for i, (fl, _) in enumerate(o["paths"])]
    if paths:
        o["paths"] = [(fl, [back(fl, X, Y) for X, Y in pts]) if pts else old
                      for (fl, pts), old in zip(paths, o["paths"])]
    return o


def own(key, o, fdr_src, pictures=""):
    from wowpeek import spot
    fit = geo
    if o.get("drawing"):
        # points in pixels of the drawing itself, geo given per floor
        def spot(_, fl, x, y):
            return round(x / 1503, 4), round(y / 1002, 4)

        def fit(*_):
            return o["geo"]
    npcs = journal_npcs(key)
    floors = len({fl for fl, _ in o["paths"]})
    lines = ["%s = {" % key, "  floors = %d," % floors, "  maps = %s," % lua_list([0] * floors),
             "  geo = { %s }," % ", ".join("{ %d, %s }" % (g[0], ", ".join("%.6g" % v for v in g[1:])) for g in fit(key, o, fdr_src)),
             "  labels = { %s }," % ", ".join(lua_list(xy) for xy in LABELS[key])]
    # the game's maps of the instance and their names: only ns.CurrentDungeon reads them, to name the wing
    also = o.get("also") or [f for _, part in o["game"] for f in part]
    lines.insert(3, "  also = {%s}," % ",".join(str(f) for f in also))
    if pictures and any(f >= GAME_MAPS for f in also):
        rows = [floor_names(pictures, f) for f in also if f >= GAME_MAPS]
        lines.insert(4, "  alsoNames = { %s }," % ", ".join(
            "{ %s }" % ", ".join("%s = %s" % (c, lua_str(n[c])) for c, _ in LANGS) for n in rows))
    if floors == 1:
        names = {k: n for k, _, n, _, _ in DUNGEONS}
        lines.append("  title = %s," % lua_str(WING_NAMES.get(key) or names[key]))
    lines.append("  paths = {")
    for fl, pts in o["paths"]:
        lines.append("    { true, %d, %s }," % (fl, lua_list([c for x, y in pts for c in spot(key, fl, x, y)])))
    lines += ["  },", "  stops = {"]
    for kind, fl, x, y, name in o["stops"]:
        if name not in npcs:
            MISSING.append("%s: %s is not a boss of D.boss.%s" % (key, name, key))
            continue
        sx, sy = spot(key, fl, x, y)
        lines.append('    { "%s", %d, %g, %g, %d, %d }, -- %s' % (kind, fl, sx, sy, npcs[name], o["encounters"].get(name, 0), name))
    lines += ["  },", "},"]
    return lines
sys.path.insert(0, str(ROOT / "tools" / "questcleaner"))
sys.path.insert(0, str(ROOT / "tools" / "dungeonprep"))
from build_data import DUNGEONS, WINGS  # noqa: E402
WING_NAMES = {k: name for k, _, name, _, _ in DUNGEONS if k in WINGS}


def journal_npcs(key):
    text = JOURNAL.read_text(encoding="utf-8")
    block = re.search(r"\n%s = \{\n(.*?)\n\},\n" % re.escape(key), text, re.S)
    if not block:
        sys.exit("no D.boss entry for " + key)
    # a name may hold an escaped quote ("Pyromancer" Braxton)
    return {m.group(2).replace('\\"', '"'): int(m.group(1))
            for m in re.finditer(r'^\{(\d+),"((?:[^"\\]|\\.)*)"', block.group(1), re.M)}


def route_block(src, fdr_key):
    fdr_key, _, side = fdr_key.partition("@")
    start = src.find('DR.DefaultRoutes["%s"]' % fdr_key)
    if start < 0:
        sys.exit("no route for " + fdr_key)
    end = src.find("\nDR.DefaultRoutes[", start + 10)
    block = src[start:end if end > 0 else len(src)]
    # a dungeon with several routes (Maraudon's purple and orange side): the first is the default one
    if side:
        at = block.find('\n  id = "default:%s"' % side)
        if at < 0:
            sys.exit("no route %s of %s" % (side, fdr_key))
        nxt = block.find("\n  id = ", at + 1)
        return block[:block.find("\n  id = ")] + block[at:nxt if nxt > 0 else len(block)]
    first = block.find("\n  id = ")
    second = block.find("\n  id = ", first + 1) if first > 0 else -1
    return block[:second] if second > 0 else block


def along(stops, paths):
    """the stops in the order the main way passes them: the first piece and point nearest each"""
    def place(st):
        best = None
        for n, (kind, fl, pts) in enumerate(paths):
            if kind != "main" or fl != st[1]:
                continue
            for i in range(0, len(pts) - 1, 2):
                d = (pts[i] - st[2]) ** 2 + (pts[i + 1] - st[3]) ** 2
                if best is None or d < best[0] - 1e-9:
                    best = (d, n, i)
        return (best[1], best[2]) if best else (len(paths), 0)
    return sorted(stops, key=place)


def nums(s):
    return [round(float(x), 4) for x in s.split(",") if x.strip()]


def lua_list(v):
    return "{" + ",".join(("%g" % x) for x in v) + "}"


# our languages -> the suffix of ForeverDungeonRoutes' floor names (name, nameDE, ...)
LANGS = [("en", ""), ("de", "DE"), ("fr", "FR"), ("es", "ES"), ("pt", "PT"), ("ru", "RU"), ("zh", "CN")]
GAME_MAPS = 1000000  # a floor id from here on is ForeverDungeonRoutes' own: the game has no map for it


def floor_names(pictures, floor):
    """The floor's name in every language, from ForeverDungeonRoutes' Data/Pictures.lua."""
    m = re.search(r"DR\.Floors\[%d\] = \{([^\n]*)" % floor, pictures) or re.search(
        r"\[%d\] = \{ (name[^\n]*)" % floor, pictures)
    if not m:
        sys.exit("no name for floor %d" % floor)
    names = {}
    for code, suf in LANGS:
        n = re.search(r'\bname%s = "([^"]*)"' % suf, m.group(1))
        names[code] = n.group(1) if n else names["en"]
    return names


def frame_geo(key, floors, pictures, dungeons):
    """The `geo` rows of floors ForeverDungeonRoutes drew: the frame each picture was laid out with, else
    the world box it fills. They must be of the version our drawing was made from (see the top)."""
    if all(f < GAME_MAPS for f in floors):
        return []
    rows = []
    for f in floors:
        block = re.search(r"DR\.Floors\[%d\] = \{.*?(?=\nDR\.|\Z)" % f, pictures, re.S)
        i = re.search(r"instanceID = (\d+), floors = \{[^}]*\b%d\b" % f, dungeons)
        frame = block and re.search(r"\bframe = \{([^}]*)\}", block.group(0))
        box = block and re.search(r"\bworld = \{([^}]*)\}", block.group(0))
        if not i or not (frame or box):
            sys.exit("%s: no frame for floor %d, the player's arrow needs it" % (key, f))
        if frame:
            g = [float(v) for v in frame.group(1).split(",")]
        else:
            x0, y0, x1, y1 = (float(v) for v in box.group(1).split(","))
            g = [0, -1 / (y1 - y0), y1 / (y1 - y0), -1 / (x1 - x0), 0, x1 / (x1 - x0)]
        rows.append("{ %s, %s }" % (i.group(1), ", ".join("%.6g" % v for v in g)))
    return ["  geo = { %s }," % ", ".join(rows)]


def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def dungeon_name(dungeons, fdr_key):
    """the dungeon's English name in ForeverDungeonRoutes"""
    m = re.search(r'key = "%s",[^\n]*\n\s*name = "([^"]+)"' % re.escape(fdr_key), dungeons)
    if not m:
        sys.exit("no name for " + fdr_key)
    return m.group(1)


def build(fdr_src, key, parts, pictures="", dungeons=""):
    npcs = journal_npcs(key)
    floors = [f for _, fl in parts for f in fl]
    paths, stops = [], []
    for fdr_key, part in parts:
        block = route_block(fdr_src, fdr_key)
        for m in re.finditer(r'\{kind="(main|side)", floor=(\d+)[^{]*?pts=\{([^}]*)\}\}', block):
            floor = int(m.group(2))
            if floor in part:
                paths.append((m.group(1), floors.index(floor) + 1, nums(m.group(3))))
        for m in re.finditer(r'\{kind="(\w+)", floor=(\d+), x=([\d.]+), y=([\d.]+), name="([^"]+)"([^\n]*)', block):
            kind, floor, name = m.group(1), int(m.group(2)), m.group(5)
            if floor not in part:
                continue
            npc = npcs.get(ALIASES.get(name, name))
            if not npc:
                if name not in SKIP:
                    MISSING.append("%s: %s is not a boss of D.boss.%s" % (fdr_key, name, key))
                continue
            e = re.search(r"encounters=\{(\d+)", m.group(6))
            enc = int(e.group(1)) if e else 0
            x, y = round(float(m.group(3)), 4), round(float(m.group(4)), 4)
            if name in MOVE.get(key, {}):
                nx, ny = MOVE[key][name]
                for _, fl, pts in paths:
                    for i in range(0, len(pts) - 1, 2):
                        if fl == floors.index(floor) + 1 and abs(pts[i] - x) < 1e-3 and abs(pts[i + 1] - y) < 1e-3:
                            pts[i], pts[i + 1] = nx, ny
                x, y = nx, ny
            kind = KINDS.get(key, {}).get(name, kind)
            stops.append((kind, floors.index(floor) + 1, x, y, npc, enc, name))
    if key in ROUTES:
        main = [p[2] for p in paths if p[0] == "main"]
        paths = [("main", fl, pts) for fl, pts in ROUTES[key](main)] + [p for p in paths if p[0] != "main"]
    for kind, floor, x, y, name in HAND.get(key) or []:
        if name not in npcs:
            MISSING.append("%s: %s is not a boss of D.boss.%s" % (key, name, key))
            continue
        stops.append((kind, floors.index(floor) + 1, x, y, npcs[name], 0, name))
    stops = along(stops, paths) if key in ALONG else by_order(key, stops, lambda st: st[4])
    if key in STOP_ORDER:
        first = STOP_ORDER[key]
        stops = sorted(stops, key=lambda st: first.index(st[6]) if st[6] in first else len(first))
    lines = ["%s = {" % key, "  floors = %d," % len(floors), "  maps = %s," % lua_list([f if f < GAME_MAPS else 0 for f in floors]),
             "  labels = { %s }," % ", ".join(lua_list(xy) for xy in LABELS[key])]
    lines += frame_geo(key, floors, pictures, dungeons)
    if key in DOORS:
        lines.append("  doors = { %s }," % ", ".join(lua_list(d) for d in DOORS[key]))
    if len(floors) == 1 and dungeons:
        # one floor: its scroll names the dungeon, in English (owner's decision of 2026-11-29)
        # a wing of WINGS by its own name: ForeverDungeonRoutes names the whole instance
        name = WING_NAMES.get(key) or dungeon_name(dungeons, parts[0][0].partition("@")[0])
        lines.append("  title = %s," % lua_str(name))
    if any(f >= GAME_MAPS for f in floors):
        rows = []
        for f in floors:
            n = floor_names(pictures, f) if f >= GAME_MAPS else None
            rows.append("{ %s }" % ", ".join("%s = %s" % (c, lua_str(n[c])) for c, _ in LANGS) if n else "false")
        lines.append("  names = { %s }," % ", ".join(rows))
    if key in ENTRY:
        fl, x, y = ENTRY[key]
        i = next(i for i, p in enumerate(paths) if p[0] == "main")
        paths[i] = (paths[i][0], paths[i][1], [x, y] + list(paths[i][2]))
    lines.append("  paths = {")
    for kind, fl, pts in paths:
        lines.append('    { %s, %d, %s },' % ("true" if kind == "main" else "false", fl, lua_list(pts)))
    lines.append("  },")
    lines.append("  stops = {")
    for kind, fl, x, y, npc, enc, name in stops:
        lines.append('    { "%s", %d, %g, %g, %d, %d }, -- %s' % (kind, fl, x, y, npc, enc, name))
    lines.append("  },")
    lines.append("},")
    return lines


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    fdr = pathlib.Path(sys.argv[1]) / "ForeverDungeonRoutes" / "Data" / "DefaultRoutes.lua"
    src = fdr.read_text(encoding="utf-8")
    # the floors ForeverDungeonRoutes drew itself are in Pictures.lua, the rebuilt ones (Upper
    # Blackrock Spire) in Floors.lua
    pictures = (fdr.parent / "Pictures.lua").read_text(encoding="utf-8") + (fdr.parent / "Floors.lua").read_text(encoding="utf-8")
    dungeons = (fdr.parent / "Dungeons.lua").read_text(encoding="utf-8")
    out = [
        "-- Generated by tools/dungeonprep/build_maps.py from ForeverDungeonRoutes (Checkov23, GPL-3). Do not edit.",
        "local _, ns = ...",
        "local D = ns.Data",
        "-- D.map[dungeon] = { floors = n, maps = { uiMapID per floor, 0 where the game has none },",
        "--   labels = { { x, y, room } per floor }, names = { the floor's name by language, or false } (only",
        "--   where the game has no map, so no name of its own), title = the English name on the scroll of",
        "--   a dungeon of one floor, also = the game's maps of a dungeon whose floors are our own drawings,",
        "--   geo = { { instance, a, b, c, d, e, f } per floor } where the game has no map: a world point (x north,",
        "--   y west) to the frame, u = a x + b y + c, v = d x + e y + f; the game's own maps are in PosData.lua,",
        "--   paths = { { main, floor, { x1, y1, x2, y2, ... } } }, doors = { { floor, x, y } }: more entrances,",
        "--   stops = { { kind (boss, rare, optional), floor, x, y, npc, encounter id } } }: the route",
        "--   of a group, floor by floor, and where each boss stands, as 0..1 of the floor's map.",
        "D.map = {",
    ]
    for key, parts in MAPS.items():
        out += build(src, key, parts, pictures, dungeons)
    for key, o in OWN.items():
        out += own(key, drawn(key, o), src, pictures)
    out.append("}")
    if MISSING:
        sys.exit("\n".join(MISSING) + "\n(add them to ALIASES or SKIP)")
    OUT.write_text("\n".join(out) + "\n", encoding="utf-8", newline="\n")
    print(OUT.relative_to(ROOT))


if __name__ == "__main__":
    main()
