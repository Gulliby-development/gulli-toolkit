-- What the previews of Gathering show in place of the game's own names and pictures: the zones by map id,
-- and the item icons by item id.
local D = {}
D.zones = { [1411] = "Durotar", [1412] = "Mulgore", [1413] = "The Barrens", [1416] = "Alterac Mountains",
    [1417] = "Arathi Highlands", [1418] = "Badlands", [1419] = "Blasted Lands", [1420] = "Tirisfal Glades",
    [1421] = "Silverpine Forest", [1422] = "Western Plaguelands", [1423] = "Eastern Plaguelands",
    [1424] = "Hillsbrad Foothills", [1425] = "The Hinterlands", [1426] = "Dun Morogh", [1427] = "Searing Gorge",
    [1428] = "Burning Steppes", [1429] = "Elwynn Forest", [1431] = "Duskwood", [1432] = "Loch Modan",
    [1433] = "Redridge Mountains", [1434] = "Stranglethorn Vale", [1435] = "Swamp of Sorrows", [1436] = "Westfall",
    [1437] = "Wetlands", [1438] = "Teldrassil", [1439] = "Darkshore", [1440] = "Ashenvale",
    [1441] = "Thousand Needles", [1442] = "Stonetalon Mountains", [1443] = "Desolace", [1444] = "Feralas",
    [1445] = "Dustwallow Marsh", [1446] = "Tanaris", [1447] = "Azshara", [1448] = "Felwood",
    [1449] = "Un'Goro Crater", [1451] = "Silithus", [1452] = "Winterspring", [1453] = "Stormwind City",
    [1454] = "Orgrimmar", [1455] = "Ironforge", [1456] = "Thunder Bluff", [2482] = "Mount Hyjal",
    [2521] = "Zephras Isle", [2548] = "Riverglades", [2652] = "Shen'dralas" }
D.levels = { [1411] = { 1, 10 }, [1412] = { 1, 10 }, [1413] = { 10, 25 }, [1416] = { 30, 40 }, [1417] = { 30, 40 },
    [1418] = { 35, 45 }, [1419] = { 45, 55 }, [1420] = { 1, 10 }, [1421] = { 10, 20 }, [1422] = { 51, 58 },
    [1423] = { 53, 60 }, [1424] = { 20, 30 }, [1425] = { 40, 50 }, [1426] = { 1, 10 }, [1427] = { 45, 50 },
    [1428] = { 50, 58 }, [1429] = { 1, 10 }, [1431] = { 18, 30 }, [1432] = { 10, 20 }, [1433] = { 15, 25 },
    [1434] = { 30, 45 }, [1435] = { 35, 45 }, [1436] = { 10, 20 }, [1437] = { 20, 30 }, [1438] = { 1, 10 },
    [1439] = { 10, 20 }, [1440] = { 18, 30 }, [1441] = { 25, 35 }, [1442] = { 15, 27 }, [1443] = { 30, 40 },
    [1444] = { 40, 50 }, [1445] = { 35, 45 }, [1446] = { 40, 50 }, [1447] = { 45, 55 }, [1448] = { 48, 55 },
    [1449] = { 48, 55 }, [1451] = { 55, 60 }, [1452] = { 53, 60 }, [2482] = { 58, 60 }, [2521] = { 20, 30 },
    [2548] = { 30, 40 }, [2652] = { 40, 50 } }
D.icons = { [2447] = "INV_Misc_Flower_02", [765] = "INV_Misc_Herb_10", [2449] = "INV_Misc_Herb_07",
    [785] = "INV_Jewelry_Talisman_03", [2450] = "INV_Misc_Root_01", [3820] = "INV_Misc_Herb_11",
    [2453] = "INV_Misc_Herb_01", [3355] = "INV_Misc_Flower_01", [3369] = "INV_Misc_Dust_02",
    [3356] = "INV_Misc_Herb_03", [3357] = "INV_Misc_Root_02", [3818] = "INV_Misc_Herb_12",
    [3821] = "INV_Misc_Herb_15", [3358] = "INV_Misc_Herb_08", [3819] = "INV_Misc_Flower_03",
    [4625] = "INV_Misc_Herb_19", [8831] = "INV_Misc_Herb_17", [8836] = "INV_Misc_Herb_13",
    [8838] = "INV_Misc_Herb_18", [8839] = "INV_Misc_Herb_14", [8845] = "INV_Mushroom_08",
    [8846] = "INV_Misc_Herb_16", [13464] = "INV_Misc_Herb_SansamRoot", [13463] = "INV_Misc_Herb_DreamFoil",
    [13465] = "INV_Misc_Herb_MountainSilverSage", [13466] = "INV_Misc_Herb_PlagueBloom",
    [13467] = "INV_Misc_Herb_IceCap", [13468] = "INV_Misc_Herb_BlackLotus", [2770] = "INV_Ore_Copper_01",
    [2771] = "INV_Ore_Tin_01", [2775] = "INV_Stone_16", [2772] = "INV_Ore_Iron_01", [2776] = "INV_Ore_Copper_01",
    [3858] = "INV_Ore_Mithril_02", [7911] = "INV_Ore_TrueSilver_01", [11370] = "INV_Ore_Mithril_01",
    [10620] = "INV_Ore_Thorium_02" }
-- What a unit sells for at the auction, in copper.
D.prices = { [2447] = 90, [765] = 80, [2449] = 240, [785] = 310, [2450] = 420, [3820] = 900, [2453] = 520, [3355] = 700,
    [3369] = 1100, [3356] = 650, [3357] = 800, [3818] = 1500, [3821] = 1250, [3358] = 1350, [3819] = 2400, [4625] = 1700,
    [8831] = 2600, [8836] = 2900, [8838] = 1900, [8839] = 1500, [8845] = 4200, [8846] = 2300, [13464] = 2100,
    [13463] = 3400, [13465] = 3900, [13466] = 3100, [13467] = 3600, [13468] = 98000, [2770] = 150, [2771] = 420,
    [2775] = 900, [2772] = 800, [2776] = 1600, [3858] = 1400, [7911] = 3500, [11370] = 2500, [10620] = 3300 }
-- The zones whose map the previews draw (icons.sh fetches their tiles).
D.art = { [1417] = "Arathi", [1424] = "Hilsbrad", [1434] = "Stranglethorn", [1413] = "Barrens", [1437] = "Wetlands", [1443] = "Desolace",
    [1416] = "Alterac", [1435] = "SwampOfSorrows" }
return D
