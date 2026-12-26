-- Sets the gold per hour of Gulli-Gathering/Gold.lua and Yields.lua beside what players measured.
--   lua5.1 tools/gathering/gold_check.lua      (from the root of the repository)
-- Prints per zone "ours (measured)" in gold and, for herbs and for ore, the mean ratio and the usual factor
-- between the two. Run it after a change to a yield or to a number of Gold.lua: the mean stays near 1, and
-- the factor does not grow. New measurements and the prices of their day go in together.
-- Measured: bootybaybroker.com/forever/gold-farms, 24 to 26 December 2026, mounted, gold per active hour.

local PRICES = {
    [2447] = 14, [765] = 14, [2449] = 29, [785] = 24, [2450] = 98, [3820] = 325, [2453] = 43, [3355] = 55,
    [3369] = 497, [3356] = 59, [3357] = 111, [3818] = 218, [3821] = 465, [3358] = 190, [3819] = 1500,
    [4625] = 696, [8831] = 399, [8836] = 784, [8838] = 694, [8839] = 1700, [8845] = 2000, [8846] = 2600,
    [13464] = 850, [13463] = 3000, [13465] = 417, [13466] = 900, [13467] = 750, [13468] = 70000,
    [2452] = 215, [8153] = 1299, [249399] = 1500, [249424] = 1500, [249274] = 1500, [248821] = 3000,
    [248822] = 5000, [248823] = 5000, [268415] = 100, [268416] = 100, [268417] = 100, [268418] = 100,
    [2770] = 326, [2771] = 319, [2772] = 475, [2775] = 1590, [2776] = 1425, [3340] = 50, [3858] = 1025,
    [7911] = 1694, [10620] = 1592, [11370] = 5050, [248815] = 3749, [2835] = 12, [2836] = 165, [2838] = 318,
    [7912] = 210, [12365] = 758, [249391] = 7975, [249425] = 460, [249426] = 1245, [774] = 15, [818] = 248,
    [1210] = 300, [1206] = 800, [1705] = 800, [1529] = 998, [3864] = 913, [7909] = 1182, [7910] = 5247,
    [9262] = 1199, [7067] = 300, [7068] = 1500, [12361] = 136000, [12363] = 105500, [12364] = 10500,
    [12799] = 7070, [12800] = 12400, [248819] = 205000, [248820] = 16500,
}
-- uiMapID -> gold per hour
local MEASURED = {
    herb = { [1435] = 13, [1425] = 8.3, [1447] = 21, [1423] = 22, [1428] = 25, [1451] = 20, [1419] = 17,
        [1422] = 21, [1448] = 19, [1443] = 26, [1416] = 6.9, [1417] = 3.5, [1413] = 3.4, [1424] = 3,
        [1432] = 3, [1427] = 6.8, [1429] = .97 },
    ore = { [1416] = 17, [1425] = 15, [1446] = 11, [1441] = 9, [1433] = 6 },
}

local kind
local ns = {
    Game = { Readable = function() return true end, KnowsSpell = function() return false end },
    Skin = { AuctionPrice = function(id) return PRICES[id], 0 end },
    Speed = function() return 11.2 end, CanGather = function() return true end,
    VendorPrice = function() return 0 end,
}
for _, file in ipairs({ "Nodes", "Data", "Routes", "Yields", "Gold" }) do
    assert(loadfile("Gulli-Gathering/" .. file .. ".lua"))("Gulli-Gathering", ns)
end
ns.Shows = function(node) return ns.NODES[node][2] == kind end

for _, k in ipairs({ "herb", "ore" }) do
    kind = k
    local maps = {}
    for map in pairs(MEASURED[k]) do maps[#maps + 1] = map end
    table.sort(maps, function(a, b) return MEASURED[k][a] > MEASURED[k][b] end)
    local sum, square, off = 0, 0, {}
    for _, map in ipairs(maps) do
        local best = 0
        for _, loop in ipairs(ns.Routes.Zone(map)[k]) do best = math.max(best, ns.LoopGold(map, loop).gold / 10000) end
        local d = math.log(best / MEASURED[k][map])
        sum, square, off[#off + 1] = sum + d, square + d * d, math.abs(d)
        print(("%-5s %d  %5.1f (%.1f)"):format(k, map, best, MEASURED[k][map]))
    end
    table.sort(off)
    print(("%s: mean ratio %.2f, usual factor %.2f, half of the zones within %.2f"):format(k, math.exp(sum / #maps),
        math.exp(math.sqrt(square / #maps)), math.exp(off[math.ceil(#off / 2)])))
end
