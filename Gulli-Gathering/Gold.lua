local _, ns = ...
local G = ns.Game
local R = ns.Routes
local floor, max, min = math.floor, math.max, math.min

-- What a round is worth: the gold per hour of a loop, from all a node gives (Yields.lua), and what that sum
-- is made of. An estimate. Of a loop's known places a part has something up at once, and other gatherers
-- take most of that. Set beside 22 measured zones: right on average, half of the zones within 1.6 times of
-- what was measured. A change to a number here or in Yields.lua is set beside them again
-- (tools/gathering/gold_check.lua).

local STANDING = 0.25   -- the part of the known places where something is up
local MINE = 0.22       -- what of it is left for the player; fitted to the measured zones
local REGROW = 300      -- seconds until a gathered place counts again
local GATHER = { herb = 10, ore = 12 } -- seconds a stop takes, with the way to it and back into the saddle
local LOTUS = "blacklotus" -- one stands in a zone at a time, for about an hour
local AH_CUT = 0.05
local OLD = 7           -- days: an older auction price says nothing
local SPIKE = 3         -- one odd listing never counts for more than this many times what is usual

local clock = function() return GetTime and GetTime() or 0 end

-- The rank of Bountiful Harvest, 0 to 5: each brings 20% more scarce materials. It is read from the Legacy
-- trees and kept until the talents change. The trees may not answer yet after a login, so without an answer
-- it is asked again with the next look at the loot, and what was read before stays.
local HARVEST, TREES = 1225435, { 1187, 1188, 1189 }
local harvest, sure, askedAt = 0, false, -100
local function ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    local good, a = pcall(fn, ...)
    if good and G.Readable(a) then return a end
end
local function fromTrees()
    local T = C_Traits
    if not T then return nil end
    for _, tree in ipairs(TREES) do
        local config = ask(T.GetConfigIDByTreeID, tree)
        local nodes = config and ask(T.GetTreeNodes, tree)
        for _, id in ipairs(type(nodes) == "table" and nodes or {}) do
            local info = ask(T.GetNodeInfo, config, id)
            for _, entry in ipairs(type(info) == "table" and type(info.entryIDs) == "table" and info.entryIDs or {}) do
                local e = ask(T.GetEntryInfo, config, entry)
                local d = type(e) == "table" and e.definitionID and ask(T.GetDefinitionInfo, e.definitionID)
                if type(d) == "table" and G.Readable(d.spellID) and d.spellID == HARVEST then
                    local rank = info.currentRank or info.activeRank or info.ranksPurchased
                    return G.Readable(rank) and tonumber(rank) or nil
                end
            end
        end
    end
end
function ns.HarvestRank()
    if not sure and clock() - askedAt >= 10 then
        askedAt = clock()
        local rank = fromTrees()
        if rank then
            harvest, sure = max(0, min(5, rank)), true
        else
            harvest = G.KnowsSpell(HARVEST) and max(1, harvest) or 0
        end
    end
    return harvest
end

-- What one item brings in copper, less the auction's cut, or what a vendor pays when that is more; and the
-- age of the auction price in days, nil for a vendor's.
local function worthOf(item)
    local price, age = ns.Skin.AuctionPrice(item, OLD)
    if price and (age or 0) > OLD then price = nil end
    local own = price and rawget(_G, "GulliAuction")
    local usual = type(own) == "table" and ask(own.Normal, item)
    if type(usual) == "number" and usual > 0 then price = min(price, usual * SPIKE) end
    local vendor = ns.VendorPrice(item)
    local net = price and price * (1 - AH_CUT) or 0
    if net > vendor then return net, age or 0 end
    return vendor
end

-- What one node of a kind brings on average: { sum, parts = { main, side, stone, scarce }, items = { { id,
-- count, worth of them all, part }, the most first }, age, priced = the auction has a price for some of it };
-- nil for a node nobody counted. Kept for ten seconds, since the zone list asks for every node of every loop.
local STONE = { [2835] = true, [2836] = true, [2838] = true, [7912] = true, [12365] = true }
ns.GOLD_PARTS = { "main", "side", "gem", "stone", "scarce", "lotus" }
local kept, keptAt = {}, -100
local function yieldOf(node)
    local n = ns.NODES[node]
    local row = n and ns.YIELDS[n[1]]
    if not row then return nil end
    local y = { sum = 0, parts = {}, items = {}, age = 0 }
    local gems = {}
    for i = 2, #row, 2 do
        local id, count = row[i], row[i + 1]
        local one, age = worthOf(id)
        local part = ns.SCARCE[id] and "scarce" or STONE[id] and "stone" or count >= 1 and "main"
            or n[2] == "ore" and "gem" or "side"
        if part == "scarce" then count = count * (1 + 0.2 * ns.HarvestRank()) end
        local e = { id, count, one, part }
        y.items[#y.items + 1] = e
        if age then y.age, y.priced = max(y.age, age), true end
        if part == "gem" and count < 0.05 then gems[#gems + 1] = e end
    end
    -- the common gems of a vein cost about the same: one far above the others is a single odd listing
    if #gems > 2 then
        local list = {}
        for i, e in ipairs(gems) do list[i] = e[3] end
        table.sort(list)
        local cap = list[math.ceil(#list / 2)] * SPIKE
        if cap > 0 then for _, e in ipairs(gems) do e[3] = min(e[3], cap) end end
    end
    for _, e in ipairs(y.items) do
        e[3] = e[3] * e[2]
        y.sum = y.sum + e[3]
        y.parts[e[4]] = (y.parts[e[4]] or 0) + e[3]
    end
    table.sort(y.items, function(a, b) if a[3] ~= b[3] then return a[3] > b[3] end return a[1] < b[1] end)
    return y
end
function ns.NodeYield(node)
    if clock() - keptAt >= 10 then kept, keptAt = {}, clock() end
    if kept[node] == nil then kept[node] = yieldOf(node) or false end
    return kept[node] or nil
end
function ns.GoldChanged() kept, sure, askedAt = {}, false, -100 end
-- What a node brings in copper, 0 when the auction has no price for any of it.
function ns.NodeGold(node)
    local y = ns.NodeYield(node)
    return y and y.priced and y.sum or 0
end

-- The gold of an hour on a loop of a zone: { gold in copper, nodes, parts, age, top = the item that brings
-- the most, topGold; node = node -> its gold; extra = what comes along with the herbs and the ore: { id, gold }, the
-- most first }. `off` are nodes the player does not take.
function ns.LoopGold(map, loop, off)
    local own, raw, lotus, lotusNode = 0, 0, 0, nil
    for node, places in pairs(loop[4]) do
        local key = ns.NODES[node][1]
        raw = raw + places
        if key == LOTUS then
            lotus, lotusNode = places, node
        else
            own = own + places * ((ns.YIELDS[key] or { 1 })[1])
        end
    end
    local function takes(node) return not (off and off[node]) and ns.Counts(node) and ns.CanGather(node) end
    -- what is up on one lap, and how long the lap takes with the stops at the player's part of it
    local up, lap = {}, loop[2] / ns.Speed()
    local standing = own > 0 and STANDING * loop[3] * (1 - lotus / raw) / own or 0
    for node, places in pairs(loop[4]) do
        if node ~= lotusNode and takes(node) then
            up[node] = standing * places * ((ns.YIELDS[ns.NODES[node][1]] or { 1 })[1]) * MINE
            lap = lap + up[node] * GATHER[ns.NODES[node][2]]
        end
    end
    local out = { gold = 0, nodes = 0, parts = {}, age = 0, node = {}, extra = {} }
    local items, along = {}, {}
    local function add(node, count, part)
        out.nodes = out.nodes + count
        local y = ns.NodeYield(node)
        if not y then return end
        out.gold, out.age = out.gold + y.sum * count, max(out.age, y.age)
        out.priced = out.priced or y.priced
        out.node[node] = y.sum * count
        for _, e in ipairs(y.items) do
            local p = part or e[1] == 13468 and "lotus" or e[4]
            out.parts[p] = (out.parts[p] or 0) + e[3] * count
            items[e[1]] = (items[e[1]] or 0) + e[3] * count
            if part or p ~= "main" then along[e[1]] = (along[e[1]] or 0) + e[3] * count end
        end
    end
    for node, count in pairs(up) do add(node, count * 3600 / max(lap, REGROW)) end
    if lotusNode and takes(lotusNode) then
        add(lotusNode, MINE * min(1, lotus / max(1, R.Count(map, lotusNode))), "lotus")
    end
    for id, sum in pairs(items) do
        if not out.top or sum > out.topGold or sum == out.topGold and id < out.top then out.top, out.topGold = id, sum end
    end
    for id, sum in pairs(along) do if sum > 0 then out.extra[#out.extra + 1] = { id, sum } end end
    table.sort(out.extra, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    -- vendor prices alone are no gold per hour
    if not out.priced then out.gold, out.parts, out.node, out.extra, out.top = 0, {}, {}, {}, nil end
    return out
end

-- An estimate says no more than two figures: 12g 47s is 12g, 4g 83s is 4g 80s.
function ns.RoundGold(copper)
    local step = 1
    while copper / step >= 100 do step = step * 10 end
    return floor(copper / step + 0.5) * step
end
function ns.GoldHour(copper) return ns.L.PER_HOUR:format(ns.Skin.MoneyText(ns.RoundGold(copper), true)) end
