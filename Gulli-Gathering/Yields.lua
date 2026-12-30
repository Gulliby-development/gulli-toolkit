local _, ns = ...

-- What a node gives, for the gold per hour of the zones (Gold.lua). By node key: how much of a place it
-- shares with other nodes is its own (1 the usual vein of the place, silver and gold stand there now and
-- then), then item and how many of it one node brings on average. Written by hand; a new id goes through
-- tools/items/check.py.
--
-- Herbs: the chances of maxdps.com/forever/gathering (Wowhead's counts of WoW Forever, December 2026), the
-- herb itself 1-3 a gather and doubled by the hotfix of 2026-12-17, which left the scarce, zone and quest
-- herbs alone and gave the high herbs a 1-3% chance of a Black Lotus (1.5% here, the owner's pick).
-- Ore: farmboy.evyl.net/mining, Pitchblende classicwowforever.com, both by the hit; a vein takes 2 to 4
-- hits, a small thorium vein 1 or 2 (DisenchantInfo by majouli, GPL-3.0), so the numbers are the chance
-- times 3 or 1.5. Silver, gold, truesilver and dark iron: their recorded gathers for each of their places
-- beside those of the usual vein there.
-- Heavy thorium shares its places in Mount Hyjal with rich thorium, and nobody published how often it is the
-- one that stands there. The owner's pick of 2026-12-30 is one heavy to eight rich over the whole zone, and
-- .166 gives that for its 141 heavy and 187 rich places. It lies between a player's hour there (1 heavy, 24
-- rich) and Wowhead's gathers (732 heavy, 2597 rich in all zones). A better count replaces it.
-- Nobody counted Fel Creep, Tainted Vitriol and the amber's own loot yet, so they are left out.
ns.YIELDS = {
    peacebloom = { 1, 2447, 4, 268415, .011 },
    silverleaf = { 1, 765, 4, 268415, .011 },
    earthroot = { 1, 2449, 4, 249399, .084, 268415, .011 },
    mageroyal = { 1, 785, 4, 2452, .315, 249399, .079, 268416, .011 },
    briarthorn = { 1, 2450, 3.84, 2452, .615, 249399, .077, 268416, .011 },
    stranglekelp = { 1, 3820, 4, 249399, .071, 268416, .011 },
    bruiseweed = { 1, 2453, 4, 249399, .078, 268416, .011 },
    steelbloom = { 1, 3355, 4, 249399, .066, 268416, .012 },
    gravemoss = { 1, 3369, 4, 249399, .058, 268416, .011 },
    kingsblood = { 1, 3356, 4, 249399, .063, 268416, .012 },
    liferoot = { 1, 3357, 4, 249424, .095, 268417, .011 },
    fadeleaf = { 1, 3818, 4, 249424, .097, 268417, .011 },
    goldthorn = { 1, 3821, 4, 249424, .095, 268418, .011 },
    khadgar = { 1, 3358, 4, 249424, .092, 268417, .011 },
    wintersbite = { 1, 3819, 4, 249424, .11, 268417, .011 },
    firebloom = { 1, 4625, 4, 249424, .081, 268418, .011 },
    purplelotus = { 1, 8831, 4, 8153, .22, 249424, .088, 268418, .011 },
    arthastears = { 1, 8836, 4, 249424, .048, 268418, .011 },
    sungrass = { 1, 8838, 4, 249274, .11, 268418, .01 },
    blindweed = { 1, 8839, 4, 249274, .10, 268418, .012 },
    ghostmushroom = { 1, 8845, 1.96, 249274, .12, 268418, .013 },
    gromsblood = { 1, 8846, 4, 249274, .11, 13468, .015 },
    goldensansam = { 1, 13464, 4, 249274, .11, 268418, .009, 13468, .015 },
    dreamfoil = { 1, 13463, 4, 249274, .11, 268418, .011, 248822, .003, 13468, .015 },
    silversage = { 1, 13465, 4, 249274, .12, 268418, .013, 248822, .004, 13468, .015 },
    plaguebloom = { 1, 13466, 4, 249274, .12, 268418, .012, 13468, .015 },
    icecap = { 1, 13467, 4, 249274, .12, 268418, .011, 13468, .015 },
    blacklotus = { 0, 13468, 1, 249274, .12 }, -- counted apart: one stands in a zone at a time
    demonsage = { 1, 13465, 1.88, 248821, 1.76, 249274, .12, 248822, .072, 13468, .015 },
    marefoil = { 1, 13463, 1.84, 248823, 1.8, 249274, .12, 248822, .069, 13468, .015 },

    copper = { 1, 2770, 2.88, 2835, 2.01, 249391, .078, 1210, .033, 818, .033, 774, .033 },
    amber = { 1, 2770, 2.82, 2835, 2.64 },
    tin = { 1, 2771, 2.88, 2836, 1.86, 249391, .075, 1206, .039, 1210, .033, 1705, .03, 1529, .009 },
    incendicite = { 1, 3340, 3, 249391, .066 },
    silver = { .14, 2775, 3, 249391, .069, 1206, .051, 1210, .039, 1705, .033 },
    iron = { 1, 2772, 2.88, 2838, 2.31, 249391, .054, 1529, .042, 1705, .033, 3864, .027, 7909, .009 },
    gold = { .09, 2776, 2.55, 249425, .078, 1705, .027, 3864, .027, 1529, .027, 7910, .006, 7909, .003 },
    mithril = { 1, 3858, 2.85, 7912, 2.94, 249425, .084, 3864, .042, 9262, .033, 7909, .027, 7910, .027,
        7067, .003, 7068, .003 },
    truesilver = { .2, 7911, 1.44, 249426, .039, 7909, .039, 3864, .024, 7910, .024, 7068, .009 },
    darkiron = { .3, 11370, 2.97, 11754, .84, 249426, .117, 7067, .069, 7068, .069, 9262, .033 },
    thorium = { 1, 10620, 1.44, 12365, 1.19, 249426, .05, 9262, .017, 12361, .017, 7067, .017, 7068, .017,
        12799, .015, 12800, .015, 7910, .014, 12364, .012 },
    richthorium = { 1, 10620, 2.7, 12365, 2.34, 12363, .162, 249426, .111, 12799, .042, 12364, .03,
        7910, .027, 12800, .024, 7067, .021, 7068, .021, 12361, .021 },
    heavythorium = { .166, 248815, 2.67, 10620, 2.55, 12365, 2.01, 249426, .114, 248820, .102, 248819, .087,
        12799, .03, 12361, .009, 12364, .009, 12800, .009 },
}
-- The scarce materials: Bountiful Harvest of the Legacy talents brings more of them, and of nothing else.
ns.SCARCE = { [249391] = true, [249425] = true, [249426] = true, [249399] = true, [249424] = true, [249274] = true }
