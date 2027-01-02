-- Tests of Gulli-Gathering: skill bands, zones, the loop, the finder, corpses, trainers, the farm map.
local W = dofile("tests/gathering/wow.lua")
local test, eq = W.test, W.eq
local function ok(v, what) eq(v and true or false, true, what) end

-- A point of a loop, as the player's place.
local function stand(ns, route, along)
    W.east, W.north = ns.Routes.PointAt(route, along % route.len)
end
-- The compass angle of the loop at a point (0 north, anticlockwise).
local function face(ns, route, along)
    local _, _, tx, ty = ns.Routes.PointAt(route, along % route.len)
    W.facing = math.atan2(-tx, ty)
end

test("texts in every language", function()
    Fake()
    W.CheckLocales(Load())
end)

test("loading and entering the game cost nothing", function()
    Fake({ herb = 60 })
    local ns = Load()
    local frames = #W.frames
    ok(frames <= 4, "frames at load: " .. frames)
    W.Fire("PLAYER_LOGIN")
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    W.Pass(5)
    ok(not (GulliGatheringWindow and GulliGatheringWindow:IsShown()), "no window")
    eq(#W.toasts, 0, "no notice")
end)

test("the skill bands follow the node's need", function()
    Fake({ herb = 100, east = 4000, north = 0 })
    local ns = Enter()
    -- the steps: orange, yellow, green, grey
    for i, node in ipairs(ns.NODES) do
        if node[2] == "herb" then
            local s = { ns.Steps(node[3]) }
            local band = ns.Band(i)
            if node[3] > 100 then eq(band, "high", node[5])
            elseif 100 < s[2] then eq(band, "always", node[5])
            elseif 100 < s[3] then eq(band, "often", node[5])
            elseif 100 < s[4] then eq(band, "rare", node[5])
            else eq(band, "never", node[5]) end
        else
            eq(ns.Band(i), "none", node[5] .. " without Mining")
        end
    end
end)

test("at the cap nothing gives skill, a bonus opens nodes only", function()
    Fake({ ore = { 75, 75, 0 } })
    local ns = Enter()
    for i, node in ipairs(ns.NODES) do
        if node[2] == "ore" and node[3] <= 75 then eq(ns.Band(i), "never", node[5]) end
    end
    W.skill[186] = { 60, 75, 5 }
    ns.ForgetSkills()
    eq(ns.Skill("ore").rank, 60, "rank")
    eq(ns.Skill("ore").skill, 65, "with the bonus")
    for i, node in ipairs(ns.NODES) do
        if node[5] == "Tin Vein" then eq(ns.Band(i), "always", "the bonus opens Tin") end
    end
end)

test("the zones for the skill: every one gives points, in order", function()
    Fake({ herb = 120, ore = 120, level = 25 })
    local ns = Enter()
    local rows = ns.ZoneRows("skill")
    ok(#rows > 3, "rows: " .. #rows)
    for i, r in ipairs(rows) do
        ok(r.value > 0, r.name)
        ok(ns.Routes.Get(r.map, r.which, r.loop), "a loop of " .. r.name)
        if i > 1 and rows[i - 1].far == r.far then ok(rows[i - 1].value >= r.value, "order at " .. i) end
    end
end)

test("the zones for gold need prices, for crafting the plan", function()
    Fake({ herb = 300 })
    local ns = Enter()
    eq(#ns.ZoneRows("gold"), 0, "no price, no row")
    eq(#ns.ZoneRows("craft"), 0, "no plan, no row")
    local prices, item, node = {}, nil, nil
    for i, n in ipairs(ns.NODES) do
        if n[2] == "herb" and n[4] then prices[n[4]] = 100 * i; item, node = item or n[4], node or i end
    end
    Fake({ herb = 300, prices = prices, needs = { [item] = 12 } })
    ns = Enter()
    ok(#ns.ZoneRows("gold") > 5, "zones for gold")
    local craft = ns.ZoneRows("craft")
    ok(#craft > 0, "zones for crafting")
    for _, r in ipairs(craft) do ok(ns.Routes.Count(r.map, node) > 0, r.name .. " has it") end
end)

local function nodeOf(ns, key)
    for i, n in ipairs(ns.NODES) do if n[1] == key then return i end end
end
local function itemOf(y, id)
    for _, e in ipairs(y.items) do if e[1] == id then return e end end
end
-- A price for everything a node can bring: `copper` each, then the ones of `own`.
local function pricesOf(copper, own)
    local out = {}
    for _, row in pairs(Load().YIELDS) do for i = 2, #row, 2 do out[row[i]] = copper end end
    for id, c in pairs(own or {}) do out[id] = c end
    return out
end

test("every node of the loot table is one of ours and every ordinary node has its loot", function()
    Fake({})
    local ns = Load()
    for key, row in pairs(ns.YIELDS) do
        ok(nodeOf(ns, key), key)
        ok(#row >= 3 and #row % 2 == 1, "pairs of " .. key)
        for i = 2, #row, 2 do ok(row[i] % 1 == 0 and row[i + 1] > 0 and row[i + 1] < 30, key .. " " .. row[i]) end
    end
    -- nobody has counted these yet; a new node gets its loot or its place here
    local unknown = {}
    for _, n in ipairs(ns.NODES) do if not ns.YIELDS[n[1]] then unknown[#unknown + 1] = n[1] end end
    table.sort(unknown)
    eq(table.concat(unknown, " "), "bloodstone coldiron dreamroot foolsgold indurium moonroot moonstone nightmaremoss silphium "
        .. "starlotus starsilver tombweed")
end)

test("the gold of a node counts all that it brings, less the cut", function()
    local tin
    Fake({ ore = 100, prices = pricesOf(1000) })
    local ns = Enter()
    tin = nodeOf(ns, "tin")
    local y, count = ns.NodeYield(tin), 0
    for i = 3, #ns.YIELDS.tin, 2 do count = count + ns.YIELDS.tin[i] end
    ok(math.abs(y.sum - count * 950) < 1, "all of it: " .. y.sum)
    ok((y.parts.gem or 0) > 0 and (y.parts.stone or 0) > 0, "gems and stone")
    ok(y.sum > (y.parts.main or 0) * 1.05, "more than the ore alone")
    eq(ns.NodeGold(tin), y.sum)
end)

test("the Legacy talent raises the scarce materials only", function()
    Fake({ herb = 300, ore = 300, prices = pricesOf(1000) })
    local ns = Enter()
    local rank = 0
    ns.Game.KnowsSpell = function(id) return id == 1225435 and rank > 0 end
    C_Traits = nil
    for _, key in ipairs({ "richthorium", "briarthorn" }) do
        local node = nodeOf(ns, key)
        rank = 0
        ns.GoldChanged()
        local before = ns.NodeYield(node)
        eq(ns.HarvestRank(), 0)
        rank = 1
        W.Fire("TRAIT_CONFIG_UPDATED", 1)
        local after = ns.NodeYield(node)
        eq(ns.HarvestRank(), 1, "read again")
        for _, e in ipairs(before.items) do
            local now = itemOf(after, e[1])
            ok(math.abs(now[2] - e[2] * (ns.SCARCE[e[1]] and 1.2 or 1)) < 1e-6, key .. " " .. e[1])
        end
    end
    -- the trees do not answer yet after a login: they are asked again, and win over the spellbook
    local answer
    C_Traits = {
        GetConfigIDByTreeID = function(tree) return answer and tree end,
        GetTreeNodes = function(tree) return tree == 1188 and { 7 } or {} end,
        GetNodeInfo = function() return { entryIDs = { 8 }, currentRank = 5 } end,
        GetEntryInfo = function() return { definitionID = 9 } end,
        GetDefinitionInfo = function() return { spellID = 1225435 } end,
    }
    ns.GoldChanged()
    eq(ns.HarvestRank(), 1, "the spellbook only")
    answer = true
    W.Pass(11)
    eq(ns.HarvestRank(), 5, "the trees answer")
    answer = nil
    ns.GoldChanged()
    eq(ns.HarvestRank(), 5, "no answer takes nothing away")
    -- a client whose talent calls break or hide their answer has no talent
    C_Traits = setmetatable({}, { __index = function() return function() error("boom") end end })
    ns.Game.KnowsSpell = function() return false end
    ns.GoldChanged()
    eq(ns.HarvestRank(), 0, "it broke")
    C_Traits = nil
end)

test("a vendor's price is the floor, and alone it is no gold per hour", function()
    Fake({ ore = 100, prices = pricesOf(10) })
    local ns = Enter()
    local tin = nodeOf(ns, "tin")
    C_Item.GetItemInfo = function() return "x", nil, 1, 1, 1, "", "", 20, "", 1, 50 end
    ns.GoldChanged()
    eq(itemOf(ns.NodeYield(tin), 2771)[3], 50 * itemOf(ns.NodeYield(tin), 2771)[2], "the vendor pays more")
    eq(ns.NodeGold(tin), 0, "no auction price is worth it")
    W.prices = {}
    ns.GoldChanged()
    eq(#ns.ZoneRows("gold"), 0, "no zones")
    local map, z = next(ns.Routes.Zones())
    local g = ns.LoopGold(map, z.ore and z.ore[1] or z.both and z.both[1] or z.herb[1])
    ok(g.gold == 0 and not next(g.node) and not next(g.parts) and not g.extra[1], "and nothing beside the 0")
    C_Item.GetItemInfo = nil
end)

test("an old price and an odd listing do not make a zone rich", function()
    local gem
    Fake({ ore = 300, prices = pricesOf(1000) })
    local ns = Enter()
    local node, y = nodeOf(ns, "thorium"), nil
    y = ns.NodeYield(node)
    for _, e in ipairs(y.items) do if e[4] == "gem" and e[2] < 0.05 then gem = gem or e[1] end end
    ok(gem, "a gem")
    W.prices[gem] = 1000 * 10000
    ns.GoldChanged()
    ok(itemOf(ns.NodeYield(node), gem)[3] < itemOf(y, gem)[3] * 10, "one gem at a silly price")
    local age = Auctionator.API.v1.GetAuctionAgeByItemID
    Auctionator.API.v1.GetAuctionAgeByItemID = function() return 60 end
    ns.GoldChanged()
    eq(ns.NodeGold(node), 0, "too old to count")
    local _, why = ns.EmptyText("gold")
    eq(why, ns.L.EMPTY_SCAN_D, "a new scan is what it needs")
    Auctionator.API.v1.GetAuctionAgeByItemID = function() return 6 end
    ns.GoldChanged()
    ok(ns.NodeGold(node) > 0, "six days are fine")
    Auctionator.API.v1.GetAuctionAgeByItemID = age
end)

test("a zone's gold is of an hour, by what the player takes", function()
    Fake({ herb = 300, ore = 300, level = 60, prices = pricesOf(1000) })
    local ns = Enter()
    local rows = ns.ZoneRows("gold")
    ok(#rows > 10, "zones: " .. #rows)
    for i, z in ipairs(rows) do
        local loop = ns.Routes.Zone(z.map)[z.which][z.loop]
        local g = ns.LoopGold(z.map, loop)
        eq(z.value, g.gold, z.name)
        if i > 1 and rows[i - 1].far == z.far then ok(rows[i - 1].value >= z.value, "order") end
        local parts, nodes = 0, 0
        for _, sum in pairs(g.parts) do parts = parts + sum end
        for _, sum in pairs(g.node) do nodes = nodes + sum end
        ok(math.abs(parts - g.gold) < 1 and math.abs(nodes - g.gold) < 1, "the parts add up")
        ok(g.nodes > 3 and g.nodes < 200, z.name .. " nodes an hour: " .. g.nodes)
        local before
        for _, n in ipairs(ns.LoopNodes(z.map, z.which, z.loop, "gold")) do
            local sum = g.node[n.node] or 0
            ok(not before or before >= sum, z.name .. " rows by the gold they show")
            before = sum
        end
        -- a node taken out of the loop brings nothing, and what is left comes round no slower
        local off = next(g.node)
        local less = ns.LoopGold(z.map, loop, { [off] = true })
        eq(less.node[off], nil, "out")
        for node, sum in pairs(less.node) do ok(sum >= g.node[node] - 1, "the others stay") end
    end
end)

test("one heavy thorium stands for eight rich in the zone they share", function()
    Fake({ ore = 300, level = 60, prices = pricesOf(1000) })
    local ns = Enter()
    local heavy, rich, seen = nodeOf(ns, "heavythorium"), nodeOf(ns, "richthorium"), 0
    local weight = ns.YIELDS.heavythorium[1] / ns.YIELDS.richthorium[1]
    for map, z in pairs(ns.Routes.Zones()) do
        local places = ns.Routes.Count(map, heavy) or 0
        if places > 0 then
            -- by the places of the whole zone, not by the weight alone: new places ask for a new weight
            local each = ns.Routes.Count(map, rich) / (places * weight)
            ok(each > 7.5 and each < 8.5, map .. " rich for one heavy: " .. each)
        end
        for _, loop in ipairs(z.ore or {}) do
            if loop[4][heavy] and loop[4][rich] then
                seen = seen + 1
                local g = ns.LoopGold(map, loop)
                local h, r = g.node[heavy] / ns.NodeGold(heavy), g.node[rich] / ns.NodeGold(rich)
                ok(r / h > 6 and r / h < 10, map .. " rich for one heavy on a loop: " .. r / h)
            end
        end
    end
    ok(seen > 0, "loops with both")
end)

test("one Black Lotus stands in a zone, however many places it has", function()
    Fake({ herb = 300, level = 60, prices = pricesOf(1, { [13468] = 1000000 }) })
    local ns = Enter()
    local seen = 0
    for _, z in ipairs(ns.ZoneRows("gold")) do
        local lotus = ns.LoopGold(z.map, ns.Routes.Zone(z.map)[z.which][z.loop]).parts.lotus
        if lotus then
            seen = seen + 1
            ok(lotus <= 1000000, z.name .. " " .. lotus)
        end
    end
    ok(seen > 0, "zones with a lotus")
end)

test("every high herb brings a Black Lotus as often", function()
    Fake({ herb = 300 })
    local ns = Enter()
    local seen = 0
    for key, y in pairs(ns.YIELDS) do
        for i = 4, #y, 2 do
            if y[i] == 13468 then
                seen = seen + 1
                eq(y[i + 1], .015, key)
            end
        end
    end
    eq(seen, 8, "herbs with a lotus")
end)

test("the gold on the screen: per hour, two figures, with what it is made of", function()
    Fake({ herb = 300, ore = 300, level = 60, prices = pricesOf(1000) })
    local ns = Enter()
    eq(ns.RoundGold(124700), 120000)
    eq(ns.RoundGold(48321), 48000)
    eq(ns.RoundGold(99), 99)
    eq(ns.RoundGold(0), 0)
    ns.SetPref("mode", "gold")
    ns.Toggle()
    local lines = {}
    local function note(_, a, b) lines[#lines + 1] = tostring(a) .. "|" .. tostring(b) end
    local add, double = GameTooltip.AddLine, GameTooltip.AddDoubleLine
    GameTooltip.AddLine, GameTooltip.AddDoubleLine = note, note
    ns.LootTip(nodeOf(ns, "tin"))
    ok(#lines >= 4, "the loot of a vein: " .. #lines)
    ok(table.concat(lines, " "):find("Item2771"), "by name")
    GameTooltip.AddLine, GameTooltip.AddDoubleLine = add, double
end)

test("a goal of Farm Tracker counts like a need, until it is reached", function()
    local FakeApi = dofile("tests/fakeapis.lua")
    Fake({ herb = 300 })
    FakeApi.FarmTrack({ targets = { { kind = "item", id = 765, goal = 40 } }, s = { items = { [765] = 15 } } })
    local ns = Enter()
    eq(ns.Needs()[765], 25, "what is left")
    ok(#ns.ZoneRows("craft") > 0, "zones")
    FakeApi.FarmTrack({ targets = { { kind = "item", id = 765, goal = 40 } }, s = { items = { [765] = 40 } } })
    W.Pass(6)
    eq(ns.Needs()[765], nil, "reached")
    GulliFarmTrack = { api = 1, Goal = function() error("boom") end }
    W.Pass(6)
    eq(next(ns.Needs()), nil, "it broke")
    GulliFarmTrack = nil
end)

test("an odd answer of Craft Profit is no plan", function()
    for _, odd in ipairs({ "x", 5, { "a" }, { [765] = "many" }, { x = 1 } }) do
        Fake({ herb = 300, needs = odd })
        local ns = Enter()
        eq(#ns.ZoneRows("craft"), 0, tostring(odd))
    end
    Fake({ herb = 300 })
    GulliCraftProfit = { api = 1, Needs = function() error("boom") end }
    eq(#Enter().ZoneRows("craft"), 0, "it broke")
end)

local function follow(spec)
    spec = spec or {}
    spec.herb, spec.ore, spec.level = spec.herb or 120, spec.ore or 120, spec.level or 25
    Fake(spec)
    local ns = Enter()
    local best = ns.ZoneRows("skill")[1]
    local route = ns.Routes.Get(best.map, best.which, best.loop)
    W.map, W.world = best.map, route.continent
    stand(ns, route, 0)
    face(ns, route, 0)
    ok(ns.StartLoop(best.map, best.which, best.loop), "started")
    return ns, route, best
end

test("a node left out of the loop shows nowhere, and comes back", function()
    local ns, route = follow()
    local node
    for _, p in ipairs(ns.Loop().next.places) do node = node or p.node end
    local map, east, north = ns.Here()
    local function count()
        ns.PinsChanged(); ns.PaintMinimap(); ns.Kit.NearStale(); ns.Kit.ReadNear(GetTime())
        local n = 0
        for i = 1, ns.Kit.nearCount do if ns.Kit.near[i].node == node then n = n + 1 end end
        local _, mini = ns.MapMarks()
        return n, mini.stops + mini.dots
    end
    local ground, marks = count()
    ok(ground > 0 and marks > 0, "there at first")
    ns.LoopNode(node, false)
    eq(ns.LeftOut(node, map), true, "left out"); eq(ns.LeftOut(node, map + 1), false, "only on the loop's map")
    local g2, m2 = count()
    eq(g2, 0, "no ring on the ground"); ok(m2 < marks, "fewer rings at the minimap")
    ns.LoopNode(node, true)
    eq(count(), ground, "back")
end)

test("the green way back to a loop does not blink at the edge of it", function()
    local ns = follow()
    local run = ns.Loop()
    local function way(off) run.off = off; return ns.Kit.WayTo() ~= nil end
    eq(way(35), false, "near the loop: none"); eq(way(41), true, "strayed off: back to it")
    eq(way(38), true, "stays"); eq(way(41), true, "stays"); eq(way(25), true, "until near the loop")
    eq(way(19), false, "back on it"); eq(way(35), false, "none again before the far limit")
end)

test("the way back is green, ends on the loop and stands still, whatever the blue one's switches say", function()
    local ns, route = follow()
    local run, K = ns.Loop(), ns.Kit
    ns.SetPref("live", false); ns.SetPref("groundPath", false)
    -- beside the loop, 60 yards to its side
    local function aside(at)
        local e, n, tx, ty = ns.Routes.PointAt(route, at)
        local len = math.sqrt(tx * tx + ty * ty)
        W.east, W.north = e - ty / len * 60, n + tx / len * 60
        ns.LoopStep()
    end
    local was, changes, ways = nil, 0, 0
    for at = 0, 100, 2 do
        aside(at)
        if run.off > 45 then
            local east, north, key, color = K.WayTo()
            ok(east, "a way"); eq(color, K.BACK, "green")
            local _, off = ns.Routes.Locate(route, east, north)
            ok(off < 0.5, "to the loop itself")
            ways = ways + 1
            if key ~= was then was, changes = key, changes + 1 end
        end
    end
    ok(ways > 10, "strayed: " .. ways); ok(changes <= 5, "the end holds: " .. changes)
    ns.SetPref("groundLoop", false)
    eq(K.WayTo(), nil, "the loop is not drawn: no way back")
    ns.SetPref("groundLoop", true)
    ok(K.WayTo(), "and again")
    ns.StopLoop()
    eq(select(4, K.WayTo()), nil, "no loop, nothing green")
end)

test("the place the player is led to is blue", function()
    local ns, route = follow()
    for at = 0, 400, 8 do stand(ns, route, at); ns.LoopStep() end
    ns.PinsChanged(); ns.PaintMinimap()
    local aim, others = ns.Kit.AIM, 0
    local e = { place = ns.Loop().next.place, node = ns.Loop().next.place.node }
    eq(ns.Kit.ColorOf(e), aim, "its ring on the ground")
    ok(ns.Kit.ColorOf({ place = {}, node = e.node }) ~= aim, "no other one")
    local _, mini = ns.MapMarks()
    for i = 1, mini.stops do
        local m = mini.stop[i]
        if m.aim:IsShown() then
            others = others + 1
            local r, g, b = m.aim:GetVertexColor()
            ok(r == aim[1] and g == aim[2] and b == aim[3], "blue at the minimap")
        end
    end
    ok(others <= 1, "one at most")
end)

test("a loop without its water herb drops the ways made only for it, and stays on its own track", function()
    Fake({ herb = 120 })
    local ns = Enter()
    local R, kelp = ns.Routes, nil
    for i, n in ipairs(ns.NODES) do if n[1] == "stranglekelp" then kelp = i end end
    local all = ns.LoopRoute({ map = 1421, which = "herb", loop = 1, off = {} })
    local cut = ns.LoopRoute({ map = 1421, which = "herb", loop = 1, off = { [kelp] = true } })
    eq(all.len, R.Get(1421, "herb", 1).len, "whole with everything on")
    ok(cut.len < all.len - 500, "shorter: " .. cut.len .. " of " .. all.len)
    for _, p in ipairs(cut.path) do
        local _, off = R.Locate(all, p[1], p[2])
        ok(off < 1, "a point of the loop")
    end
    -- every other place stays in reach
    local keep = function(p) return p.node ~= kelp and ns.Shows(p.node) end
    local left = {}
    for _, s in ipairs(R.Stops(cut, ns.LOOP_REACH, keep)) do left[s.place] = true end
    local lost = 0
    for _, s in ipairs(R.Stops(all, ns.LOOP_REACH, keep)) do if not left[s.place] then lost = lost + 1 end end
    ok(lost == 0, "places lost: " .. lost)
    -- switched while it is followed: the player's spot is found on the new loop
    W.map, W.world = 1421, all.continent
    stand(ns, all, 100)
    ok(ns.StartLoop(1421, "herb", 1), "started")
    ns.LoopNode(kelp, false)
    eq(ns.Loop().route.len, cut.len, "the shorter one"); ok(ns.Loop().along <= cut.len and ns.Loop().next, "leads on")
    ns.LoopNode(kelp, true)
    eq(ns.Loop().route.len, all.len, "and back")
end)

test("a lap: every stop comes once and falls behind", function()
    local ns, route = follow()
    ok(ns.Following(), "follows")
    local _, all = ns.LoopProgress()
    ok(all > 3, "stops")
    eq(#W.pins >= 1, true, "a waypoint")
    local last = 0
    for at = 0, route.len + 150, 8 do
        stand(ns, route, at)
        ns.LoopStep()
        local done = ns.LoopProgress()
        if ns.Loop().laps == 0 then ok(done >= last, "never back"); last = done end
    end
    eq(ns.Loop().laps, 1, "one lap, after " .. last .. " of " .. all)
end)

-- The player at a spot off the loop.
local function at(east, north) W.east, W.north = east, north end
local function yardsTo(p) return math.sqrt((p.east - W.east) ^ 2 + (p.north - W.north) ^ 2) end

test("near the next stop its nearest place is led to, and it is done once the player stood there and left", function()
    local ns, route = follow()
    -- a stop ahead with two places well apart
    local run, stop, far = ns.Loop(), nil, nil
    for _ = 1, #run.stops do
        local s = run.next
        for _, p in ipairs(s.places) do
            if math.sqrt((p.east - s.main.east) ^ 2 + (p.north - s.main.north) ^ 2) > 40 then stop, far = s, p end
        end
        if stop then break end
        ns.PassStop()
    end
    ok(stop, "a wide stop")
    at(far.east + 10, far.north); ns.LoopStep()
    eq(run.next, stop, "still it")
    local nearest = math.huge
    for _, p in ipairs(stop.places) do nearest = math.min(nearest, yardsTo(p)) end
    ok(run.next.place ~= stop.main and yardsTo(run.next.place) <= nearest + 15, "a place beside the player, not the one worth most")
    far = run.next.place
    at(far.east + 10, far.north); ns.LoopStep()
    local pin = ns.Pinned()
    if pin then eq(pin[2], far.x, "the waypoint too") end
    -- a yard here and there changes nothing
    for i = 1, 10 do at(far.east + 10 + i % 2, far.north); ns.LoopStep(); eq(run.next.place, far, "stays") end
    at(far.east + 3, far.north); ns.LoopStep(); eq(run.next, stop, "there: still it")
    at(far.east + 25, far.north); ns.LoopStep()
    ok(run.next ~= stop and run.seen[stop], "looked at and left: the next one")
    eq(stop.place, stop.main, "the map shows it by its best place again")
end)

test("a stop right beside the player that comes later on the loop is taken first", function()
    local ns, route = follow()
    local run = ns.Loop()
    -- one that comes much later, met while the next one is far
    local late
    for _, s in ipairs(run.stops) do
        local d = (s.along - run.along) * ns.cdb.loop.dir % route.len
        if d > route.len * 0.4 and d < route.len * 0.7 and s ~= run.next then late = s break end
    end
    ok(late, "a late stop")
    local before = run.next
    at(late.main.east + 12, late.main.north); ns.LoopStep()
    local near = run.next
    ok(near ~= before and yardsTo(near.place) <= 40, "the one beside the player: " .. math.floor(yardsTo(near.place)))
    for i = 1, 20 do at(late.main.east + 12 + i % 3, late.main.north); ns.LoopStep(); eq(run.next, near, "no jumping about") end
    local seen = 0
    for _ in pairs(run.seen) do seen = seen + 1 end
    ok(seen <= 3, "the ones before it are not lost: " .. seen)
end)

test("a gathered node beside the loop's stops leads on, and a lap changes its target only a few times", function()
    local ns, route = follow()
    local run, turns, last, away = ns.Loop(), 0, nil, 0
    for d = 0, route.len, 3 do
        stand(ns, route, d); ns.LoopStep()
        if run.next ~= last then turns, last = turns + 1, run.next end
        -- never led off while an open one lies much nearer
        for _, s in ipairs(run.stops) do
            if not run.seen[s] and s ~= run.next and yardsTo(s.place) < 40 and yardsTo(run.next.place) > 100 then away = away + 1 end
        end
    end
    ok(turns <= #run.stops * 1.5 + 2, "targets: " .. turns .. " for " .. #run.stops .. " stops")
    eq(away, 0, "led away from a near one")
end)

test("the loop turns with the player, by the button and skips a stop", function()
    local ns, route = follow()
    local dir = GulliGatheringCharDB.loop.dir
    local first = ns.Loop().next
    ns.PassStop()
    ok(ns.Loop().next ~= first, "passed")
    ns.SkipStop(ns.Loop().next)
    ok(next(GulliGatheringCharDB.loop.skip) ~= nil, "skipped for good")
    ns.TurnLoop()
    eq(GulliGatheringCharDB.loop.dir, -dir, "turned")
end)

test("ending the loop takes away only our own waypoint", function()
    local ns = follow()
    ns.StopLoop()
    eq(W.way, nil, "ours is gone")
    eq(GulliGatheringCharDB.loop, nil, "no loop saved")
    ns = follow()
    W.way = { map = 1, x = 0.5, y = 0.5 }
    ns.StopLoop()
    ok(W.way, "the player's stays")
end)

test("one guide leads at a time", function()
    local ns = follow()
    eq(GulliHUD.guide.owner, "Gathering", "owner")
    GulliHUD.guide.stop()
    eq(ns.Following(), false, "another guide ended it")
    local stopped
    GulliHUD.guide = { owner = "Other", stop = function() stopped = true end }
    ns.LeadBest()
    ok(stopped, "the other one was told")
end)

test("a reload goes on with the loop, a broken save does not", function()
    local ns, route, best = follow()
    local cdb = GulliGatheringCharDB
    Fake({ herb = 120, ore = 120, level = 25, cdb = cdb, map = best.map, world = route.continent, east = W.east, north = W.north })
    ns = Enter()
    ok(ns.Following(), "goes on")
    for _, bad in ipairs({ "x", {}, { map = "a", which = 1, loop = {} }, { map = 99999, which = "both", loop = 1 },
        { map = best.map, which = "nothing", loop = 1 }, { map = best.map, which = best.which, loop = 9999 } }) do
        Fake({ herb = 120, cdb = { loop = bad, trainer = 5, farm = "x" }, db = { taken = 1, found = { [1411] = { 5, { 1 } }, x = {} },
            mode = "none", farmSize = "big", farmPoint = { 1 }, farmKey = 4, hideMin = 0 / 0 } })
        ns = Enter()
        eq(ns.Following(), false, "no loop")
        ns.Toggle()
        for _, page in ipairs({ "go", "book", "settings" }) do ns.ShowPage(page) end
    end
end)

test("a gathered node goes for a while, a new place is learned", function()
    local ns, route = follow()
    local p = ns.Routes.Places(route.map)[1]
    W.east, W.north = p.east, p.north
    local object
    for id, node in pairs(ns.NODE_OF) do if node == p.node then object = id end end
    W.loot = { "GameObject-0-1-1-1-" .. object .. "-0000000001" }
    W.Fire("LOOT_READY")
    ok(ns.JustTaken(p, time()), "taken")
    eq(#W.toasts, 0, "quiet")
    W.now = W.now + 3600
    eq(ns.JustTaken(p, time()), false, "grown back")
    -- far from every known place of it
    local before = #ns.Routes.Places(route.map)
    W.loot = { "GameObject-0-1-1-1-" .. object .. "-0000000002" }
    local free
    for dx = -3000, 3000, 150 do
        for dy = -3000, 3000, 150 do
            local x, y = ns.Routes.ToMap(W.map, p.east + dx, p.north + dy)
            local _, off = ns.NearestPlace(W.map, p.node, p.east + dx, p.north + dy)
            if not free and x and x > 0.05 and x < 0.95 and y > 0.05 and y < 0.95 and off and off > 100 then free = { p.east + dx, p.north + dy } end
        end
    end
    ok(free, "a free spot")
    W.east, W.north = free[1], free[2]
    W.Fire("LOOT_READY")
    eq(#ns.Routes.Places(route.map), before + 1, "learned")
end)

test("a death that switched the finder off is told once", function()
    Fake({ herb = 60, tracking = "herb" })
    local ns = Enter()
    W.dead = true
    W.Fire("PLAYER_DEAD")
    W.tracking = nil
    W.Fire("MINIMAP_UPDATE_TRACKING")
    W.Pass(3)
    eq(#W.toasts, 0, "not while dead")
    W.dead = false
    W.Fire("PLAYER_UNGHOST")
    W.Pass(3)
    eq(#W.toasts, 1, "one notice")
    W.toasts[1].buttons[1].onClick()
    eq(W.tracking, "herb", "on again")
    W.Fire("PLAYER_UNGHOST")
    W.Pass(3)
    eq(#W.toasts, 1, "once")
end)

test("the finders are swapped only on the move, off at first", function()
    Fake({ herb = 60, ore = 60, tracking = "herb", moving = true, map = 1411, east = 0, north = 0 })
    local ns = Enter()
    W.Pass(30)
    eq(#W.swaps, 0, "off at first")
    ns.SetPref("swap", true)
    W.Pass(12)
    ok(#W.swaps >= 2, "swapped: " .. #W.swaps)
    ok(W.swaps[1] ~= W.swaps[2], "in turn")
    for _, stop in ipairs({ "combat", "dead", "resting", "instance", "taxi" }) do
        local n = #W.swaps
        W[stop] = true
        W.Pass(12)
        eq(#W.swaps, n, "never: " .. stop)
        W[stop] = false
    end
    W.moving = false
    W.Pass(6)
    local n = #W.swaps
    W.Pass(20)
    eq(#W.swaps, n, "standing still")
    W.moving = true
    ns.Pause(true)
    W.Pass(20)
    eq(#W.swaps, n, "paused")
end)

test("a tracking of another kind is never taken off", function()
    Fake({ herb = 60, ore = 60, moving = true })
    local ns = Load()
    W.finders[#W.finders + 1] = { name = "Track Beasts", type = "spell", spellID = 1494, texture = 9, kind = "beast" }
    W.tracking = "beast"
    W.Fire("PLAYER_LOGIN"); W.Fire("PLAYER_ENTERING_WORLD", true, false)
    ns.SetPref("swap", true)
    W.Pass(20)
    eq(#W.swaps, 0, "left alone")
end)

test("the card about a body to skin is off at first, once for older saves too", function()
    for what, db in pairs({ new = {}, ["an older save"] = { tellSkin = true } }) do
        Fake({ skin = 75, units = { target = { guid = "Creature-0-1-1-1-1-01", name = "Boar", level = 12, dead = true, skin = true,
            hostile = true } }, map = 1411, east = 0, north = 0, db = db })
        local ns = Enter()
        W.Fire("LOOT_CLOSED"); W.Pass(1); W.east = 40; W.Pass(3)
        eq(#W.toasts, 0, what)
        -- switched on by the player it stays on
        ns.SetPref("tellSkin", true)
        Fake({ skin = 75, map = 1411, east = 0, north = 0, db = ns.db })
        ns = Enter()
        eq(ns.db.tellSkin, true, "kept: " .. what)
        ns.Reset()
        eq(ns.db.tellSkin, false, "a reset takes it off")
    end
end)

test("a corpse left unskinned is told once", function()
    local beast = { guid = "Creature-0-1-1-1-1-01", name = "Boar", level = 12, dead = true, skin = true, hostile = true }
    Fake({ skin = 75, units = { target = beast }, map = 1411, east = 0, north = 0, db = { skinOff = true, tellSkin = true } })
    local ns = Enter()
    W.toasts = {}
    W.Fire("LOOT_CLOSED")
    W.Pass(1)
    W.east = 40
    W.Pass(3)
    eq(#W.toasts, 1, "one notice")
    W.Pass(5)
    eq(#W.toasts, 1, "once")
    -- skinned: nothing to say
    beast.guid, W.east = "Creature-0-1-1-1-1-02", 0
    W.Fire("LOOT_CLOSED"); W.Pass(1)
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 8613)
    W.east = 40; W.Pass(3)
    eq(#W.toasts, 1, "skinned")
    -- too hard
    beast.guid, beast.level, W.east = "Creature-0-1-1-1-1-03", 40, 0
    W.Fire("LOOT_CLOSED"); W.Pass(1); W.east = 40; W.Pass(3)
    eq(#W.toasts, 1, "too hard for the skill")
end)

test("hidden names and GUIDs raise nothing", function()
    local secret = setmetatable({}, { __eq = error, __lt = error, __concat = error })
    Fake({ skin = 75, herb = 75, units = { target = { guid = secret, name = secret, level = secret, dead = true, skin = true } },
        map = 1411, east = 0, north = 0, db = { skinOff = true, tellSkin = true } })
    issecretvalue = function(v) return v == nil and false or rawequal(v, secret) end
    local ns = Enter()
    W.loot = { secret }
    W.Fire("LOOT_READY"); W.Fire("LOOT_CLOSED")
    W.Pass(3)
    ns.UnitTip("target")
    ns.NodeTip(secret, secret)
    issecretvalue = nil
end)

test("the trainer: once near the cap, once at it, only at the level", function()
    Fake({ ore = { 49, 75 }, level = 9 })
    local ns = Enter()
    W.toasts = {}
    local function rank(n, level)
        W.skill[186][1] = n
        W.level = level or W.level
        W.Fire("SKILL_LINES_CHANGED")
        W.Pass(3)
    end
    rank(60)
    eq(#W.toasts, 0, "too low a level")
    rank(61, 10)
    eq(#W.toasts, 1, "the next rank is open")
    rank(62)
    eq(#W.toasts, 1, "once")
    rank(75)
    eq(#W.toasts, 2, "the skill stands")
    W.toasts[2].buttons[1].onClick()
    eq(#W.pins, 1, "a pin on the trainer")
end)

test("a mark at the minimap is a ring: the game's own dot shows inside", function()
    local ns = follow()
    ns.PinsChanged(); ns.PaintMinimap()
    local _, mini = ns.MapMarks()
    ok(mini.stops > 0 and mini.dots > 0 and mini.lines > 0, "stops, places and the loop show")
    local spots = {}
    for i = 1, mini.dots do
        local d = mini.dot[i]
        ok(tostring(d:GetTexture()):find("Spot", 1, true), "a hollow picture")
        ok(not rawget(d, "core"), "nothing filled in it")
        local _, _, _, x, y = d:GetPoint()
        for _, o in ipairs(spots) do
            ok(not (o[1] == x and o[2] == y), "two rings on one spot")
        end
        spots[#spots + 1] = { x, y }
    end
    for i = 1, mini.stops do
        local m = mini.stop[i]
        ok(tostring(m.ring:GetTexture()):find("Spot", 1, true), "a stop is hollow too")
        ok(not rawget(m, "tex") and not rawget(m, "fill"), "no icon over the dot")
    end
end)

test("places side by side share the best ring, one just gathered never hides an open one", function()
    Fake({ herb = 100, east = 4000, north = 0 })
    local ns = Enter()
    local node = {}
    for i, n in ipairs(ns.NODES) do if n[2] == "herb" then node[ns.Band(i)] = node[ns.Band(i)] or i end end
    local map, pe, pn = ns.Here()
    local function at(band, east) return { node = node[band], map = map, east = pe + east, north = pn } end
    local a, b, far = at("rare", 0), at("always", 12), at("rare", 90)
    local taken = {}
    ns.Routes.Places = function() return { a, b, far } end
    ns.JustTaken = function(p) return taken[p] end
    local function rings()
        ns.PinsChanged(); ns.PaintMinimap()
        local _, mini = ns.MapMarks()
        local r, g, _, alpha = mini.dot[1]:GetVertexColor()
        return mini.dots, r, g, alpha
    end
    local best = ns.BandColor("always")
    local n, r, g, bright = rings()
    eq(n, 2, "two rings for three places"); eq(r, best[1], "the best colour"); eq(g, best[2], "the best colour")
    taken[b] = true
    local low = ns.BandColor("rare")
    n, r, g = rings()
    eq(n, 2, "still two"); eq(r, low[1], "the open one counts"); eq(g, low[2], "the open one counts")
    taken[a] = true
    ok(select(4, rings()) < bright, "both gathered: pale")
end)

test("the loop's line stops at the rings", function()
    Fake({ herb = 60 })
    local ns = Enter()
    local function cut(...) local n = {}; for _, c in ipairs(ns.CutLine(...)) do n[#n + 1] = c[1] .. ">" .. c[3] end return table.concat(n, " ") end
    eq(cut(0, 0, 100, 0, {}, 10), "0>100", "no ring")
    eq(cut(0, 0, 100, 0, { { 0, 0 }, { 100, 0 }, { 50, 0 } }, 10), "10>40 60>90", "three rings")
    eq(cut(0, 0, 100, 0, { { 50, 0 }, { 45, 0 }, { 50, 30 } }, 10), "0>35 60>100", "two that touch, one aside")
    eq(cut(0, 0, 5, 0, { { 0, 0 } }, 10), "", "all of it inside")
    eq(cut(3, 3, 3, 3, {}, 10), "", "no length")
end)

test("the farm map: the minimap comes back exactly", function()
    Fake({ herb = 60 })
    local ns = Enter()
    Minimap:SetAlpha(0.9); Minimap:SetZoom(3)
    local x = select(4, Minimap:GetPoint())
    ns.ToggleFarm()
    ok(ns.FarmOpen(), "open")
    ok(Minimap:GetWidth() > 140, "bigger")
    eq((Minimap:GetPoint()), "CENTER", "in the middle")
    ns.SetPref("farmSize", 80); ns.SetPref("farmShape", "square")
    ns.ToggleFarm()
    eq(ns.FarmOpen(), false, "closed")
    eq(Minimap:GetWidth(), 140, "width"); eq(Minimap:GetHeight(), 140, "height")
    eq(Minimap:GetAlpha(), 0.9, "alpha"); eq(Minimap:GetZoom(), 3, "zoom")
    eq((Minimap:GetPoint()), "TOPRIGHT", "place"); eq(select(4, Minimap:GetPoint()), x, "offset")
end)

test("the farm map in a fight closes and comes back, or fades", function()
    Fake({ herb = 60 })
    local ns = Enter()
    ns.ToggleFarm()
    W.Fire("PLAYER_REGEN_DISABLED"); W.combat = true
    eq(ns.FarmOpen(), false, "closed for the fight")
    ns.ToggleFarm(); ns.ToggleFarm()
    eq(#(W.blocked or {}), 0, "nothing refused")
    W.combat = false; W.Fire("PLAYER_REGEN_ENABLED")
    ok(ns.FarmOpen(), "back")
    ns.SetPref("farmCombat", "fade")
    local a = Minimap:GetAlpha()
    W.Fire("PLAYER_REGEN_DISABLED"); W.combat = true
    ok(ns.FarmOpen() and Minimap:GetAlpha() < a, "fades")
    W.combat = false; W.Fire("PLAYER_REGEN_ENABLED")
    eq(Minimap:GetAlpha(), a, "as before")
    ns.Pause(true)
    eq(ns.FarmOpen(), false, "a pause closes it")
    eq(Minimap:GetWidth(), 140, "as the game had it")
end)

test("the farm map opens with the mount when asked", function()
    Fake({ herb = 60 })
    local ns = Enter()
    W.mounted = true; W.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    eq(ns.FarmOpen(), false, "off at first")
    W.mounted = false; W.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    ns.SetPref("farmMount", true)
    W.mounted = true; W.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    ok(ns.FarmOpen(), "opens")
    W.mounted = false; W.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    eq(ns.FarmOpen(), false, "closes")
end)

test("the key of the farm map goes with a pause", function()
    Fake({ herb = 60 })
    local ns = Enter()
    ns.SetFarmKey("CTRL-M")
    ok(next(W.bindings), "bound")
    ns.Pause(true)
    eq(next(W.bindings), nil, "free")
    ns.Pause(false)
    ok(next(W.bindings), "bound again")
end)

test("a paused module does nothing", function()
    local ns = follow()
    ns.Pause(true)
    local pins, toasts = #W.pins, #W.toasts
    for _, e in ipairs({ "LOOT_READY", "LOOT_CLOSED", "PLAYER_DEAD", "PLAYER_UNGHOST", "SKILL_LINES_CHANGED", "ZONE_CHANGED_NEW_AREA" }) do W.Fire(e) end
    W.Pass(10)
    eq(#W.pins, pins, "no waypoint"); eq(#W.toasts, toasts, "no notice")
    eq(ns.NodeTip("GameObject-0-1-1-1-1617-01", "Silverleaf"), nil, "no line")
end)

test("the tooltip of a node: what it asks for and gives", function()
    Fake({ herb = 60, prices = { [765] = 250 } })
    local ns = Enter()
    local lines = ns.NodeTip("GameObject-0-1-1-1-1617-01", "Silverleaf")
    ok(lines and #lines > 0, "lines")
    for _, l in ipairs(lines) do ok(ns.Skin.TIP_GROUPS and l.group, "a group") end
    Fake({ ore = 60 })
    ns = Enter()
    ns.NodeTip("GameObject-0-1-1-1-1617-01", "Silverleaf") -- no Herbalism: no error
end)

test("the window: every page with and without a profession", function()
    for _, spec in ipairs({ {}, { herb = 1 }, { herb = 300, ore = 300, skin = 300 }, { skin = 50 } }) do
        Fake(spec)
        local ns = Enter()
        ns.Toggle()
        ok(ns.Window():IsShown(), "shown")
        for _, page in ipairs({ "go", "book", "settings" }) do ns.ShowPage(page) end
        for _, mode in ipairs(ns.MODES) do ns.SetPref("mode", mode); ns.ShowPage("go") end
        for i in ipairs(ns.NODES) do ns.BookNode(i) end
        ns.Toggle()
        eq(ns.Window():IsShown(), false, "closed")
    end
end)

test("the window leads", function()
    Fake({ herb = 120, ore = 120, level = 25 })
    local ns = Enter()
    ns.Toggle()
    ns.Lead()
    ok(ns.Following(), "leads")
    ns.Lead()
end)

test("the hub gets a line, the settings and the panel", function()
    Fake({ herb = 60, hub = true })
    local ns = Enter()
    local t = W.registered
    eq(t.key, "Gathering", "key")
    ok(t.window and t.pause and t.reset and t.export and t.move, "the contract")
    ok(type(t.summary()) == "string", "a line")
    ok(#t.options <= 6, "options")
    for _, o in ipairs(t.options) do local v = o.get(); o.set(not v); eq(o.get(), not v, o.label); o.set(v) end
    local e = t.export()[1]
    eq(e.db, "GulliGatheringDB", "saved")
    for k in pairs(e.keys) do ok(k ~= "taken" and k ~= "found", "no data") end
    t.move(true); t.move(false)
    ns.SetPref("high", true)
    t.reset()
    eq(ns.db.high, false, "defaults")
end)

test("the slash command", function()
    Fake({ herb = 120, level = 25 })
    local ns = Enter()
    for _, w in ipairs({ "lead", "stop", "farm", "farm", "help", "" }) do ns.Slash(w) end
    ok(ns.Window():IsShown(), "the window")
end)

-- Found in review -------------------------------------------------------------

test("a row of the loop's materials has a tooltip, also with places gathered", function()
    local ns, route = follow()
    local p = ns.Routes.Places(route.map)[1]
    ns.db.taken[route.map] = { [ns.PlaceKey(p)] = { time(), 2 } }
    ok(ns.TakenAt(p), "gathered")
    eq(ns.TakenAt({ node = p.node, map = route.map }), nil, "no place, no time")
    ns.PlaceTip({ node = p.node, map = route.map }, nil, false)
end)

test("a node that does not show counts for nothing, and no loop leads to nothing", function()
    Fake({ herb = 300 })
    local ns, prices, grey = Load(), {}, nil
    for _, n in ipairs(ns.NODES) do if n[4] then prices[n[4]] = 100 end end
    Fake({ herb = 300, ore = 60, prices = prices }) -- ore still grows, so grey herbs can hide
    ns = Enter()
    for i, n in ipairs(ns.NODES) do if n[2] == "herb" and ns.Band(i) == "never" then grey = i; break end end
    ok(grey and ns.Worth(grey, "gold") > 0, "grey ones sell")
    local map = ns.ZoneRows("gold")[1].map
    ns.SetPref("grey", false)
    eq(ns.Worth(grey, "gold"), 0, "hidden ones do not count")
    local off = {}
    for i in ipairs(ns.NODES) do off[i] = true end
    eq(ns.StartLoop(map, "herb", 1, off), false, "nothing to stop at")
    eq(ns.Following(), false, "no loop")
end)

test("the world map's button ends only the loop of its own zone", function()
    local ns, route = follow()
    local other
    for _, r in ipairs(ns.ZoneRows("skill")) do if r.map ~= route.map then other = r.map; break end end
    ok(other, "another zone")
    local _, here = ns.ShownLoop(route.map)
    ok(here, "the loop's own zone")
    local _, there = ns.ShownLoop(other)
    ok(not there, "not the other one's")
end)

test("the bar in the corner of the world map: an icon a switch, off with a slash, gone in a pause", function()
    local ns, route = follow()
    local map = W.stub()
    map.ScrollContainer = W.stub()
    map.ScrollContainer.Child = W.stub()
    map.GetMapID = function() return route.map end
    WorldMapFrame = map
    local before = #W.frames
    ns.HookWorldMap()
    eq(#W.frames, before, "nothing is built before the map shows")
    map:Show()
    map:GetScript("OnShow")(map)
    local bar, by = nil, {}
    for _, f in ipairs(W.frames) do
        if rawget(f, "buttons") then bar = f end
        if rawget(f, "show") then by[f.show.key] = f end
    end
    ok(bar and bar:IsShown(), "the bar shows")
    eq(#bar.buttons, 4, "four switches")
    local at, to, corner, x, y = bar:GetPoint()
    ok(at == "TOPRIGHT" and to == map.ScrollContainer and corner == "TOPRIGHT" and x == 0 and y == 0, "in the very corner")
    ok(by.ore.icon.tex:GetTexture():find("INV_Ore_"), "ore is ore, not a pickaxe")
    local lines
    GameTooltip.SetText = function(_, text) lines = { text } end
    GameTooltip.AddLine = function(_, text) lines[#lines + 1] = text end
    for key, b in pairs(by) do
        for _ = 1, 2 do
            local saved = key == "herb" and "mapHerb" or key == "ore" and "mapOre" or key
            local was = ns.db[saved] ~= false
            b:GetScript("OnClick")(b)
            local on = ns.db[saved] ~= false
            eq(on, not was, key .. " changes")
            eq(b.off:IsShown(), not on, key .. " has its slash while off")
            b:GetScript("OnEnter")(b)
            eq(lines[1], ns.L[b.show.text], "its name")
            eq(lines[3], on and ns.L.MAP_ON or ns.L.MAP_OFF, "and its state in words")
            eq(lines[4], key == "mapLoop" and ns.L.MAP_LOOP_STAYS or nil, "the followed loop stays whatever the switch says")
        end
    end
    ok(ns.db.herb ~= false and ns.db.ore ~= false, "the zones and loops keep both kinds")
    -- a kind the character does not gather has no icon, and the bar gets shorter
    local wide, there = bar:GetWidth(), ns.KindThere
    ns.KindThere = function(kind) return kind ~= "ore" end
    map:GetScript("OnShow")(map)
    ok(not by.ore:IsShown() and by.herb:IsShown() and bar:GetWidth() < wide, "no ore without Mining")
    ns.KindThere = there
    map:GetScript("OnShow")(map)
    eq(bar:GetWidth(), wide, "and back")
    -- a switch changed in the window shows on the bar too
    ns.SetPref("mapLoop", false)
    ns.PaintMap()
    eq(by.mapLoop.off:IsShown(), true, "off from the window")
    ns.Pause(true)
    ns.PaintMap()
    eq(bar:IsShown(), false, "gone in a pause")
end)

test("the marks on the world map lie over the explored land, under the game's pins, and our panels over all", function()
    local ns, route = follow()
    local map, levels = W.stub(), W.MapLevels()
    map.ScrollContainer = W.stub()
    map.ScrollContainer.Child = W.stub()
    map.GetMapID = function() return route.map end
    map.GetPinFrameLevelsManager = function() return levels end
    WorldMapFrame = map
    ns.HookWorldMap()
    map:Show()
    map:GetScript("OnShow")(map)
    local wm = ns.WorldMarks()
    local function at(name, index) return levels:GetValidFrameLevel("PIN_FRAME_LEVEL_" .. name, index) end
    local function check(when)
        local layer = wm.layer:GetFrameLevel()
        for _, land in ipairs({ "MAP_EXPLORATION", "FOG_OF_WAR", "QUEST_BLOB", "MAP_HIGHLIGHT" }) do
            ok(layer > at(land), when .. ": the loop's line and the dots over " .. land)
        end
        local stops, top = 0, 0
        for _, b in ipairs(wm.stops.list) do
            if b:IsShown() then
                stops, top = stops + 1, math.max(top, b:GetFrameLevel())
                ok(b:GetFrameLevel() > layer, when .. ": a stop over the line")
            end
        end
        ok(stops > 0, when .. ": there are stops")
        for _, pin in ipairs({ "DUNGEON_ENTRANCE", "FLIGHT_POINT", "ACTIVE_QUEST", "GROUP_MEMBER" }) do
            ok(top < at(pin), when .. ": under " .. pin .. ", which can still be clicked")
        end
        ok(wm.top:GetFrameLevel() > at("TOPMOST", 999) and wm.low:GetFrameLevel() > at("TOPMOST", 999), when .. ": the panels over every pin")
    end
    check("as the game has it")
    -- another addon puts layers of its own in: every level moves up, and ours follow when the map shows again
    local plain = levels.GetValidFrameLevel
    function levels:GetValidFrameLevel(...) return plain(self, ...) + 50 end
    map:GetScript("OnShow")(map)
    check("moved up")
    -- the game raised the map's window and the explored land with it, past its own number
    levels.GetValidFrameLevel = plain
    local land = W.stub()
    land:SetFrameLevel(2300)
    map.EnumeratePinsByTemplate = function(_, template)
        return pairs(template == "MapExplorationPinTemplate" and { [land] = true } or {})
    end
    map:GetScript("OnShow")(map)
    ok(wm.layer:GetFrameLevel() > 2300, "over the land where it really is")
    ok(wm.top:GetFrameLevel() > wm.layer:GetFrameLevel() + 2, "and the panels over the marks")
    map.EnumeratePinsByTemplate = nil
    -- a client that does not say: the levels it has today
    map.GetPinFrameLevelsManager = function() error("gone") end
    levels.GetValidFrameLevel = plain
    map:GetScript("OnShow")(map)
    check("not told")
end)

test("a fight frees the mouse of the farm map, also with Alt held", function()
    Fake({ herb = 60 })
    local ns = Enter()
    ns.SetPref("farmCombat", "stay")
    local mouse
    Minimap.EnableMouse = function(_, on) mouse = on end
    ns.ToggleFarm()
    eq(mouse, false, "clicks go through")
    IsAltKeyDown = function() return true end
    W.Fire("MODIFIER_STATE_CHANGED", "LALT", 1)
    eq(mouse, true, "Alt takes them")
    W.Fire("PLAYER_REGEN_DISABLED"); W.combat = true
    eq(mouse, false, "free before the fight")
    IsAltKeyDown = function() return false end
    W.combat = false; W.Fire("PLAYER_REGEN_ENABLED")
    eq(mouse, false, "and after it")
end)

test("the farm map after a pause knows the fight and the mount of now", function()
    Fake({ herb = 60 })
    local ns = Enter()
    W.Fire("PLAYER_REGEN_DISABLED"); W.combat = true
    ns.Pause(true)
    W.combat = false; W.Fire("PLAYER_REGEN_ENABLED")
    ns.Pause(false)
    ns.ToggleFarm()
    ok(ns.FarmOpen(), "no fight any more")
end)

test("a farm map the mount opened is not left open by a reload", function()
    Fake({ herb = 60 })
    local ns = Enter()
    ns.SetPref("farmMount", true)
    W.mounted = true; W.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    ok(ns.FarmOpen(), "open")
    local db, cdb = GulliGatheringDB, GulliGatheringCharDB
    Fake({ herb = 60, db = db, cdb = cdb })
    W.mounted = true
    ns = Enter()
    ok(ns.FarmOpen(), "still mounted: open")
    W.mounted = false; W.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    eq(ns.FarmOpen(), false, "goes with the mount")
    cdb.farm = "mount"
    Fake({ herb = 60, db = db, cdb = cdb })
    ns = Enter()
    eq(ns.FarmOpen(), false, "on foot: closed")
    eq(GulliGatheringCharDB.farm, nil, "and forgotten")
end)

test("paused before the reload: loads quietly and starts later", function()
    Fake({ herb = 60, hub = true, hubPaused = true })
    local ns = Enter()
    ok(ns.paused, "paused")
    ns.ToggleFarm()
    eq(ns.FarmOpen(), false, "does nothing")
    W.registered.pause(false)
    ns.ToggleFarm()
    ok(ns.FarmOpen(), "works")
end)

test("in a dungeon the key opens the waiting farm map, and closes it", function()
    Fake({ herb = 60 })
    local ns = Enter()
    ns.ToggleFarm()
    W.instance = true
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    W.Pass(2)
    eq(ns.FarmOpen(), false, "closed inside")
    ns.ToggleFarm()
    ok(ns.FarmOpen(), "the key opens it")
    ns.ToggleFarm()
    eq(ns.FarmOpen(), false, "and closes it")
end)

test("the farm map has a cross while it is open", function()
    Fake({ herb = 60 })
    local ns = Enter()
    ns.ToggleFarm()
    local cross
    for _, f in ipairs(W.frames) do if rawget(f, "_name") == "GulliGatheringFarmClose" then cross = f end end
    ok(cross and cross:IsShown(), "there")
    cross.x:GetScript("OnClick")(cross.x)
    eq(ns.FarmOpen(), false, "closes the map")
    eq(cross:IsShown(), false, "and goes")
end)

test("the skill mode says when there is nothing left to learn", function()
    Fake({ herb = 300 })
    local ns = Enter()
    eq((ns.EmptyText("skill")), ns.L.EMPTY_TOP, "complete")
    Fake({ herb = 300, ore = 40 })
    ns = Enter()
    ok(ns.EmptyText("skill") ~= ns.L.EMPTY_TOP, "Mining is not")
end)

test("the window is never empty while there are zones to show", function()
    local all = {}
    Fake({})
    for map in pairs(Enter().Routes.Zones()) do all[map] = true end
    for _, mode in ipairs({ "skill", "gold", "craft" }) do
        -- the mode is the account's: another character may have chosen it
        Fake({ db = { mode = mode } })
        local ns = Enter()
        eq(ns.Mode(), "any", mode .. " counts nothing")
        eq(ns.db.mode, mode, "the choice stays")
        local rows, seen = ns.ZoneRows(ns.Mode()), 0
        for _, r in ipairs(rows) do seen = seen + (all[r.map] and 1 or 0) end
        ok(seen > 30, mode .. ": " .. seen)
        ok(ns.LeadBest(), "and it leads")
    end
    Fake({ herb = 300, ore = 300, db = { mode = "skill" } })
    eq(Enter().Mode(), "any", "a full skill")
    Fake({ herb = 60, ore = 60, db = { mode = "craft" } })
    eq(Enter().Mode(), "any", "nothing needed")
    Fake({ herb = 60, ore = 60, db = { mode = "craft" }, needs = { [765] = 5 } })
    eq(Enter().Mode(), "craft", "something needed")
end)

test("one kind always counts: with both off, or the only one off, the window still has its zones", function()
    for _, who in ipairs({ {}, { herb = 60, ore = 60 }, { ore = 60 }, { herb = 60 } }) do
        Fake({ herb = who.herb, ore = who.ore, db = { herb = false, ore = false } })
        local ns = Enter()
        eq(ns.KindOn("herb"), who.ore == nil or who.herb ~= nil, "herbs count when they are there")
        eq(ns.KindOn("ore"), who.herb == nil or who.ore ~= nil, "ore counts when it is there")
        ok(#ns.ZoneRows(ns.Mode()) > 5, "and the zones show")
    end
    Fake({ ore = 60, db = { ore = false } })
    ok(#Enter().ZoneRows("skill") > 0, "a miner who switched ore off")
end)

test("the chips: any click leaves a kind on, the map's switches hide marks only", function()
    Fake({ herb = 60, ore = 60 })
    local ns = Enter()
    ns.ToggleKind("herb")
    eq(ns.KindOn("herb"), false, "herbs off")
    eq(ns.KindOn("ore"), true, "ore stays")
    ns.ToggleKind("ore")
    eq(ns.KindOn("ore"), false, "the last one goes off")
    eq(ns.KindOn("herb"), true, "and brings the other")
    ns.ToggleKind("ore")
    ok(ns.KindOn("herb") and ns.KindOn("ore"), "both again")
    ns.ToggleMapKind("herb")
    ns.ToggleMapKind("ore")
    ok(not ns.MapKind("herb") and not ns.MapKind("ore"), "no marks on the map")
    ok(ns.KindOn("herb") and ns.KindOn("ore"), "the zones and loops still count both")
    ns.ToggleKind("ore")
    ns.ToggleMapKind("ore")
    ok(ns.MapKind("ore") and ns.KindOn("ore"), "its marks on the map bring a kind back")

    Fake({ herb = 60, ore = 60, db = { herb = false, ore = false } }) -- a save of 1.1.1
    ns = Enter()
    ns.ToggleKind("herb")
    eq(ns.KindOn("herb"), false, "a click on a lit chip puts it out")
    eq(ns.KindOn("ore"), true, "the other one stays lit")

    Fake({ ore = 60 })
    ns = Enter()
    ns.ToggleKind("ore")
    ns.ToggleKind("herb")
    eq(ns.KindOn("ore"), true, "the only kind of a miner")
end)

test("no gain left and grey nodes hidden: the zones still show, and a loop leads", function()
    for _, who in ipairs({ { herb = { 75, 75 } }, { herb = { 300, 300 }, ore = { 300, 300 } },
        { herb = { 75, 75 }, ore = 60, db = { ore = false, grey = false } } }) do
        who.db = who.db or { grey = false }
        Fake(who)
        local ns = Enter()
        local rows = ns.ZoneRows(ns.Mode())
        ok(#rows > 0, "zones to show")
        ok(#ns.LoopNodes(rows[1].map, rows[1].which, rows[1].loop, ns.Mode()) > 0, "with their herbs and ore")
        ok(ns.LeadBest(), "and a loop to follow")
        ok(#ns.LoopStops(ns.Loop().route, {}) > 0, "with its stops")
    end
    Fake({ herb = { 75, 75 }, ore = 60, db = { grey = false } })
    local ns = Enter()
    for i, n in ipairs(ns.NODES) do
        if n[2] == "herb" then eq(ns.Shows(i), false, n[5] .. " stays hidden while ore still gives skill") end
    end
end)

test("the world map's switches take a kind's icons and dots away, and bring them back", function()
    Fake({ herb = 60, ore = 60 })
    WorldMapFrame = CreateFrame("Frame", "WorldMapFrame", UIParent)
    WorldMapFrame.ScrollContainer = CreateFrame("Frame", nil, WorldMapFrame)
    WorldMapFrame.ScrollContainer.Child = CreateFrame("Frame", nil, WorldMapFrame.ScrollContainer)
    local canvas = WorldMapFrame.ScrollContainer.Child
    function canvas:GetScale() return 1 end
    function canvas:GetWidth() return 1000 end
    function canvas:GetHeight() return 667 end
    WorldMapFrame:Show()
    function WorldMapFrame:GetMapID() return 1411 end
    local ns = Enter()
    WorldMapFrame:_OnShow()
    local function icons()
        ns.PaintMap()
        local n = { herb = 0, ore = 0 }
        for _, b in ipairs(ns.WorldMarks().stops.list) do
            if b:IsShown() then
                local kind = ns.NODES[b.stop.place.node][2]
                n[kind] = n[kind] + 1
            end
        end
        for _, m in ipairs(ns.WorldMarks().at) do
            local kind = ns.NODES[m[3].node][2]
            n[kind] = n[kind] + 1
        end
        return n
    end
    local n = icons()
    ok(n.herb > 0 and n.ore > 0, "both kinds: " .. n.herb .. " and " .. n.ore)
    ns.ToggleMapKind("herb")
    n = icons()
    eq(n.herb, 0, "no herbs"); ok(n.ore > 0, "ore stays")
    ns.ToggleMapKind("herb")
    ok(icons().herb > 0, "herbs again")
end)

test("the game names no levels for a zone: ours do, and zones far above the character go last", function()
    Fake({ level = 14 })
    local ns = Enter()
    local lo, hi = ns.MapLevels(1435)
    eq(lo, 35, "Swamp of Sorrows"); eq(hi, 45, "Swamp of Sorrows")
    eq(ns.MapLevels(1454), nil, "a city has none")
    local far, seen = false, 0
    for _, r in ipairs(ns.ZoneRows(ns.Mode())) do
        if r.far then far = true else ok(not far, ns.MapName(r.map) .. " comes after a far zone") end
        if r.lo then seen = seen + 1 end
    end
    ok(far and seen > 30, "levels: " .. seen)
    ok((ns.ZoneRows(ns.Mode())[1].lo or 0) <= 16, "the first zone fits a level 14")
    Fake({ level = 14, levels = { [1435] = { 12, 18 } } })
    eq((Enter().MapLevels(1435)), 12, "the game's own win once it names them")
end)

test("a profession the game names but the character never learned is none", function()
    Fake({ herb = { 1, 1, 0 }, ore = { 1, 1, 0 } })
    local ns = Enter()
    eq(ns.Gathers(), false, "not learned")
    eq((ns.EmptyText("skill")), ns.L.EMPTY_NONE, "said in words")
    Fake({ herb = { 1, 75, 0 }, ore = { 1, 1, 0 } })
    ns = Enter()
    ok(ns.Skill("herb") and not ns.Skill("ore"), "only the learned one")
end)

test("a refused swap is said once", function()
    Fake({ herb = 60, ore = 60, tracking = "herb", moving = true, map = 1411, east = 0, north = 0 })
    local ns = Enter()
    ns.SetPref("swap", true)
    ns.SwapRefused()
    eq(#W.toasts, 0, "nothing of ours was refused")
    local set = C_Minimap.SetTracking
    C_Minimap.SetTracking = function() ns.SwapRefused() end
    W.Pass(20)
    eq(#W.toasts, 1, "told")
    eq(W.toasts[1].text, ns.L.SWAP_KEYS_D, "with the player's keys")
    C_Minimap.SetTracking = set
end)

test("the learned places of a zone have a limit", function()
    local many = {}
    for i = 1, 900 do many[i] = { 1, 0.1 + i / 2000, 0.2 } end
    Fake({ herb = 60, db = { found = { [1411] = many } } })
    local ns = Enter()
    ok(#ns.db.found[1411] <= 500, "cut")
end)

test("a unit without a name is nothing to skin", function()
    Fake({ skin = 60 })
    local ns = Enter()
    eq(ns.Skinnable(nil), nil, "no unit")
end)

-- The ground --------------------------------------------------------------------------------------------------------

-- Follows a loop with the ground of its continent installed: flat, ten yards high, all round the player.
local function onGround(spec, along)
    spec = spec or {}
    if spec.ground == nil then spec.ground = function() return W.Flat(-W.east, W.north, W.height, 20) end end
    local ns, route, best = nil, nil, nil
    spec.herb, spec.ore, spec.level = spec.herb or 120, spec.ore or 120, spec.level or 25
    Fake(spec)
    -- the best loop is known only once the module runs: stand there before the character enters the world
    local probe = Load()
    W.Fire("PLAYER_LOGIN")
    best = probe.ZoneRows("skill")[1]
    route = probe.Routes.Get(best.map, best.which, best.loop)
    Fake(spec)
    W.map, W.world = best.map, route.continent
    stand(probe, route, along or 0)
    face(probe, route, along or 0)
    ns = Load()
    W.zone = ns.Routes.Zone
    W.Fire("PLAYER_LOGIN")
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    W.Pass(3)
    route = ns.Routes.Get(best.map, best.which, best.loop)
    W.camera.yaw = W.facing
    return ns, route, best
end
-- The game's own pictures: the waypoint moves, and says so.
local function play(ns, seconds, move)
    local seen
    for i = 1, math.floor(seconds / 0.05) do
        if move then move(i) end
        W.Frames(1)
        if W.way ~= seen then seen = W.way; W.Fire("USER_WAYPOINT_UPDATED") end
    end
end
-- The pictures of the ground that show: { x, y } on the screen, by the file of the texture.
local function drawn(ns)
    local out = {}
    for _, t in ipairs(ns.Kit.GroundDots.Shown()) do out[#out + 1] = t end
    return out
end

test("no ground installed: nothing is asked, built or drawn, and the loop keeps its pin", function()
    local ns, _, best = onGround({ ground = false })
    ns.StartLoop(best.map, best.which, best.loop)
    eq(ns.GroundRunning(), false, "nothing runs")
    eq(#W.loaded, 0, "nothing loaded")
    ok(W.way, "the loop's own pin")
    eq(ns.GroundState(), "none", "for the settings")
    W.ground = "off"
    eq(ns.GroundState(), "off", "switched off in the game's list")
end)

test("the ground is loaded only when something is to be drawn", function()
    local off = { groundLoop = false, groundRings = false, groundPath = false }
    local ns, _, best = onGround({ db = off })
    eq(#W.loaded, 0, "every switch off")
    ns.StartLoop(best.map, best.which, best.loop)
    eq(#W.loaded, 0, "with a loop too")
    ns.SetPref("groundLoop", true)
    play(ns, 0.5)
    eq(#W.loaded, 1, "loaded once")
    eq(ns.GroundRunning(), true, "runs")
    -- a character without the professions loads nothing until it learns one
    Fake({ level = 25, map = best.map, east = W.east, north = W.north, world = W.world,
           ground = function() return W.Flat(-W.east, W.north, W.height, 20) end })
    ns = Enter()
    eq(#W.loaded, 0, "no profession")
    W.skill[182] = { 1, 75, 0 }
    W.Fire("SKILL_LINES_CHANGED")
    W.Pass(1)
    eq(ns.GroundRunning(), true, "learned")
end)

test("the dots of the loop lie on the ground where the game's camera shows it", function()
    local ns, route, best = onGround(nil, 40)
    ns.StartLoop(best.map, best.which, best.loop)
    play(ns, 2)
    eq(W.errors[1], nil, "no error")
    local Dots = ns.Kit.GroundDots
    eq(Dots.why, nil, "it draws")
    ok(Dots.shown > 5, "dots: " .. Dots.shown)
    -- every dot is the picture of a spot of the loop, by the fake game's own camera
    local spots = {}
    for d = -80, 80, 0.1 do
        local e, n = ns.Routes.PointAt(route, (40 + d) % route.len)
        local x, y = W.Project(e, n, W.height)
        if x then spots[#spots + 1] = { x, y } end
    end
    local list = drawn(ns)
    ok(#list > 5, "pictures")
    for _, t in ipairs(list) do
        local x, y, near = t._point[4], t._point[5], math.huge
        for _, p in ipairs(spots) do near = math.min(near, math.sqrt((p[1] - x) ^ 2 + (p[2] - y) ^ 2)) end
        if x > 0 and x < 1600 and y > 0 and y < 900 then ok(near < 6, "a dot " .. near .. " pixels off the loop") end
    end
end)

test("the lines on the ground: green back to the loop, blue to what is seen to stand, none to what is only known", function()
    local ns, route, best = onGround({ db = { groundLoop = false, groundRings = false, groundPath = false, liveOn = true } }, 40)
    local lines, make = {}, CreateFrame
    CreateFrame = function(...)
        local f = make(...)
        rawset(f, "CreateLine", function()
            local l = { SetThickness = function() end }
            function l:SetColorTexture(r, g, b) self.color = { r, g, b } end
            function l:SetStartPoint(_, _, x, y) self.from = { x, y } end
            function l:SetEndPoint(_, _, x, y) self.to = { x, y } end
            function l:Show() self.shown = true end
            function l:Hide() self.shown = false end
            lines[#lines + 1] = l
            return l
        end)
        return f
    end
    local function count(color)
        local n, other = 0, 0
        for _, l in ipairs(lines) do
            if l.shown then
                if l.color[1] == color[1] and l.color[2] == color[2] and l.color[3] == color[3] then n = n + 1 else other = other + 1 end
            end
        end
        return n, other
    end
    local K, grows = ns.Kit, nil
    ns.Grows = function(p) return p == grows end
    ns.Standing = function() return { grows } end
    ns.db.groundLoop, ns.db.groundPath, ns.db.live = true, true, true
    ns.StartLoop(best.map, best.which, best.loop)
    -- 60 yards beside the loop, looking back at it
    local e, n, tx, ty = ns.Routes.PointAt(route, 40)
    local len = math.sqrt(tx * tx + ty * ty)
    local function off(yards, back)
        W.east, W.north = e - ty / len * yards, n + tx / len * yards
        W.facing = math.atan2(-(ty / len) * back, -(tx / len) * back)
        W.camera.yaw = W.facing
    end
    off(60, 1)
    play(ns, 3, function(i) if i % 4 == 0 then ns.LoopStep() end end)
    eq(W.errors[1], nil, "no error")
    local green, other = count(K.BACK)
    ok(green > 5, "green pieces: " .. green); eq(other, 0, "nothing else")
    -- something grows in front: blue, and no green with it
    for _, p in ipairs(ns.Routes.Places(route.map)) do
        local d = math.sqrt((p.east - W.east) ^ 2 + (p.north - W.north) ^ 2)
        local _, side = ns.Routes.Locate(route, p.east, p.north)
        if d > 25 and d < 95 and side < 55 and ns.Listed(p.node, p.map) then grows = p break end
    end
    ok(grows, "a place near by")
    W.facing = math.atan2(-(grows.east - W.east), grows.north - W.north)
    W.camera.yaw = W.facing
    play(ns, 3, function(i) if i % 4 == 0 then ns.LoopStep() end end)
    local blue
    blue, other = count(K.AIM)
    ok(blue > 3, "blue pieces: " .. blue); eq(other, 0, "the old green is painted over")
    -- no loop any more: blue to it, and nothing once it is only known
    ns.StopLoop()
    play(ns, 3)
    blue, other = count(K.AIM)
    ok(blue > 3, "without a loop: " .. blue); eq(other, 0, "only blue")
    grows = nil
    play(ns, 3)
    eq(count(K.AIM), 0, "only known: no line")
    eq(W.errors[1], nil, "no error")
end)

test("the dots stay on the loop while the player walks it and the camera turns", function()
    local ns, route, best = onGround(nil, 40)
    ns.StartLoop(best.map, best.which, best.loop)
    play(ns, 1)
    local drew, total = 0, 0
    play(ns, 6, function(i)
        local at = 40 + i * 0.35
        stand(ns, route, at)
        face(ns, route, at)
        W.camera.yaw = W.camera.yaw + math.max(-0.02, math.min(0.02, (W.facing - W.camera.yaw + math.pi) % (2 * math.pi) - math.pi))
        if i % 10 == 0 then ns.LoopStep() end
        total = total + 1
        if ns.Kit.GroundDots.shown > 0 then drew = drew + 1 end
    end)
    eq(W.errors[1], nil, "no error")
    ok(drew > total * 0.7, "drawn in " .. drew .. " of " .. total .. " pictures")
end)

test("the loop's pin stands back for the drawing and comes back after it", function()
    local ns, _, best = onGround()
    ns.StartLoop(best.map, best.which, best.loop)
    local pin = ns.Pinned()
    ok(pin == nil or W.way, "a pin")
    play(ns, 1)
    ok(ns.GroundHolds(), "ours is the camera's point")
    ok(W.way, "a waypoint")
    ns.SetPref("groundLoop", false)
    ns.SetPref("groundRings", false)
    ns.SetPref("groundPath", false)
    eq(ns.GroundRunning(), false, "stopped")
    pin = ns.Pinned()
    ok(pin and W.way and W.way.x == pin[2], "the loop's own pin again")
    ns.StopLoop()
    eq(W.way, nil, "nothing of ours stays")
end)

local MINE = { map = 1411, x = 0.25, y = 0.75 }
local function mine() return W.way ~= nil and W.way.map == 1411 and W.way.x == 0.25 end

test("the player's waypoint and quest come back when the loop ends, with the rings on and off", function()
    for _, rings in ipairs({ true, false }) do
        local ns, _, best = onGround({ quest = 77, db = { groundRings = rings, groundPath = rings } })
        W.way = MINE
        ns.StartLoop(best.map, best.which, best.loop)
        play(ns, 1)
        ok(not mine(), "ours leads")
        eq(W.quest, 0, "the quest steps aside")
        ns.StopLoop()
        play(ns, 3)
        ok(mine(), "the marker, rings " .. tostring(rings))
        eq(W.quest, 77, "the quest")
        eq(GulliGatheringCharDB.ground.kept, nil, "nothing left over")
    end
end)

test("Dungeon Journal's arrow gives the player's tracking back before the loop notes it", function()
    local ns, _, best = onGround({ quest = 77 })
    -- while it measures, a flight point of its own is tracked and the quest is kept there
    local borrowed
    local function borrow() borrowed, W.quest, W.flight = W.quest, 0, 31 end
    GulliHUD = { trackingBack = function()
        if borrowed then W.quest, W.flight, borrowed = borrowed, nil, nil end
    end }
    borrow()
    ns.StartLoop(best.map, best.which, best.loop)
    play(ns, 1)
    eq(GulliGatheringCharDB.ground.kept.quest, 77, "the quest is noted")
    eq(GulliGatheringCharDB.ground.kept.pinId, nil, "never the arrow's flight point")
    borrow()
    ns.StopLoop()
    play(ns, 3)
    eq(W.quest, 77, "the quest comes back"); eq(W.flight, nil)
    GulliHUD = nil
end)

test("without the ground data the loop gives the player's waypoint back too", function()
    local ns, _, best = onGround({ ground = false })
    W.way = MINE
    ns.StartLoop(best.map, best.which, best.loop)
    ok(not mine(), "the loop's")
    ns.StopLoop()
    ok(mine(), "back")
end)

test("a flight or a switch in the middle of a loop does not lose the player's waypoint", function()
    local ns, _, best = onGround()
    W.way = MINE
    ns.StartLoop(best.map, best.which, best.loop)
    play(ns, 1)
    UnitOnTaxi = function() return true end
    play(ns, 1)
    ok(ns.Pinned() and W.way.x == ns.Pinned()[2], "in the air the loop's own pin leads")
    UnitOnTaxi = function() return false end
    play(ns, 1)
    ns.SetPref("groundLoop", false)
    play(ns, 1)
    ns.StopLoop()
    ok(mine(), "back")
end)

test("a logout gives everything back, and what a crash left over is put right", function()
    local ns, _, best = onGround({ quest = 77 })
    W.way = MINE
    ns.StartLoop(best.map, best.which, best.loop)
    play(ns, 1)
    W.Fire("PLAYER_LOGOUT")
    ok(mine(), "the marker")
    eq(W.quest, 77, "the quest")
    eq(GulliGatheringCharDB.ground.kept, nil, "nothing left over")
    Fake({ herb = 60, cdb = { ground = { kept = { own = { m = 1415, x = 0.5, y = 0.5 }, m = 1411, x = 0.25, y = 0.75, tracked = true } } } })
    W.way = { map = 1415, x = 0.5, y = 0.5 }
    Enter()
    ok(mine(), "after a crash")
    eq(GulliGatheringCharDB.ground.kept, nil, "once")
end)

test("a waypoint the player sets while the loop is drawn wins, and the quest from before stays away", function()
    local ns, _, best = onGround({ quest = 77 })
    ns.StartLoop(best.map, best.which, best.loop)
    play(ns, 1)
    W.way, W.onWaypoint = MINE, true
    W.Fire("USER_WAYPOINT_UPDATED")
    play(ns, 1)
    ok(mine(), "theirs")
    eq(W.quest, 0, "the way to it is not covered by the quest")
    eq(ns.GroundWaits(), "pin", "the settings say why")
end)

test("the rings alone wait for a quest, a marker or a flight point of the player, and say so", function()
    local ns = onGround({ quest = 77 })
    play(ns, 1)
    eq(ns.Kit.GroundDots.rings, 0, "no rings")
    eq(W.quest, 77, "the quest is left alone")
    eq(ns.GroundWaits(), "quest", "why")
    W.quest = 0
    play(ns, 2)
    ok(ns.Kit.GroundDots.rings > 0, "rings")
    eq(ns.GroundWaits(), nil, "no reason")
    ns = onGround()
    W.flight = 5
    play(ns, 1)
    eq(W.flight, 5, "the flight point is left alone")
    eq(ns.GroundWaits(), "pin", "why")
end)

test("far from the loop its own pin leads, near it the drawing", function()
    local ns, _, best = onGround({ ground = function() return W.Flat(-W.east, W.north, W.height, 40) end })
    ns.StartLoop(best.map, best.which, best.loop)
    play(ns, 1)
    ok(ns.GroundHolds(), "drawn")
    local east, north = W.east, W.north
    ns.Loop().off = 400
    play(ns, 0.5)
    eq(ns.GroundHolds(), false, "too far")
    ok(ns.Pinned() and W.way.x == ns.Pinned()[2], "the loop's pin")
    ns.Loop().off = 0
    W.east, W.north = east, north
    play(ns, 1)
    ok(ns.GroundHolds(), "drawn again")
end)

test("with the loop not drawn its pin stays while the rings are on", function()
    local ns, _, best = onGround({ db = { groundLoop = false } })
    ns.StartLoop(best.map, best.which, best.loop)
    play(ns, 1)
    eq(ns.GroundHolds(), false, "the pin leads")
    ok(ns.Pinned() and W.way.x == ns.Pinned()[2], "on the stop")
end)

test("a dead player is led to the body, and the loop goes on after it", function()
    local ns, _, best = onGround()
    ns.StartLoop(best.map, best.which, best.loop)
    play(ns, 1)
    W.dead = true
    play(ns, 1)
    eq(W.way, nil, "no waypoint of ours")
    W.dead = false
    W.Fire("PLAYER_UNGHOST")
    play(ns, 1)
    ok(ns.GroundHolds() and W.way, "again")
end)

test("a reset starts the drawing again", function()
    local ns = onGround({ db = { groundLoop = false, groundRings = false, groundPath = false } })
    eq(ns.GroundRunning(), false, "off")
    ns.Reset()
    eq(ns.GroundRunning(), true, "on")
end)

test("a pause ends the drawing at once", function()
    local ns, _, best = onGround({ hub = true })
    ns.StartLoop(best.map, best.which, best.loop)
    play(ns, 1)
    eq(ns.GroundRunning(), true, "runs")
    W.registered.pause(true)
    eq(ns.GroundRunning(), false, "stopped")
    eq(ns.Kit.GroundDots.shown, 0, "nothing shown")
    W.registered.pause(false)
    W.Pass(3)
    eq(ns.GroundRunning(), true, "goes on")
end)

test("a fight that hides the position holds the drawing still, without an error", function()
    local ns, _, best = onGround()
    ns.StartLoop(best.map, best.which, best.loop)
    play(ns, 1)
    local secret = {}
    local was, facing, zoom = UnitPosition, GetPlayerFacing, GetCameraZoom
    issecretvalue = function(v) return v == secret end
    UnitPosition = function() return secret, secret, secret, secret end
    GetPlayerFacing = function() return secret end
    GetCameraZoom = function() return secret end
    W.combat = true
    play(ns, 1)
    W.Fire("SKILL_LINES_CHANGED") -- a weapon skill gained in the fight
    W.Pass(1)
    play(ns, 1)
    eq(ns.GroundRunning(), true, "a skill gained does not end it")
    eq(W.errors[1], nil, "no error")
    eq(ns.Kit.GroundDots.shown, 0, "nothing is drawn on a guess")
    UnitPosition, GetPlayerFacing, GetCameraZoom, issecretvalue, W.combat = was, facing, zoom, nil, false
    play(ns, 2)
    ok(ns.Kit.GroundDots.shown > 0, "back after it")
end)

test("the ground is never loaded in a fight", function()
    local ns, _, best = onGround({ db = { groundLoop = false, groundRings = false, groundPath = false } })
    ns.StartLoop(best.map, best.which, best.loop)
    W.combat = true
    ns.SetPref("groundLoop", true)
    play(ns, 1)
    eq(#W.loaded, 0, "waits")
    W.combat = false
    play(ns, 1)
    eq(#W.loaded, 1, "after it")
end)

test("only the place the player is led to has its price over it", function()
    for _, path in ipairs({ true, false }) do
        local ns = onGround({ db = { groundPath = path } })
        local asked, count = {}, 0
        function ns.Kit.PriceText(e)
            if not asked[e.key] then asked[e.key], count = true, count + 1 end
            return "1"
        end
        play(ns, 1)
        ok(ns.Kit.GroundDots.rings > 1, "several rings")
        eq(count, 1, "one price, the way drawn: " .. tostring(path))
    end
end)

test("rings stand on the known places near the player, without a loop too", function()
    local ns = onGround()
    play(ns, 2)
    eq(W.errors[1], nil, "no error")
    ok(ns.Kit.nearCount > 0, "places near")
    ok(ns.Kit.GroundDots.rings > 0, "rings")
    -- where the blue mark goes without a nameplate, also right beside the player
    local found
    for i = 1, ns.Kit.nearCount do
        local p = ns.Kit.near[i].place
        local x, y = ns.Kit.GroundDots.At(p)
        local wx, wy = W.Project(p.east, p.north, W.height)
        if x and wx and wx > 0 and wx < 1024 and wy > 0 and wy < 768 then found = found or p; ok(math.abs(x - wx) < 12 and math.abs(y - wy) < 12, "a place on the screen") end
    end
    ok(found, "one in front")
    W.east, W.north, ns.Kit.lit = found.east + 3 * math.sin(W.camera.yaw), found.north - 3 * math.cos(W.camera.yaw), found
    ns.Kit.NearStale()
    play(ns, 1)
    ok(ns.Kit.GroundDots.At(found), "three yards off")
    ns.Kit.lit = nil
    -- a place just gathered has no ring
    local p, key = ns.Kit.near[1].place, ns.Kit.near[1].key
    ns.NoteGathered(p.node, 1, W.map, p.east, p.north)
    play(ns, 1.5)
    for i = 1, ns.Kit.nearCount do ok(ns.Kit.near[i].key ~= key, "no ring at the place gathered") end
    ns.SetPref("groundRings", false)
    play(ns, 0.5)
    eq(ns.Kit.GroundDots.rings, 0, "the switch")
end)

test("broken saves of the ground are mended", function()
    for _, odd in ipairs({ 5, "x", { navSense = 3, feet = { "a" }, kept = { m = "x", own = 4 } },
                           { navSense = { ok = {}, miss = { a = "b" }, off = {}, lies = 1 }, feet = { 0, 1, 2, 0 / 0 }, kept = 7 } }) do
        Fake({ herb = 60, cdb = { ground = odd } })
        local ns = Enter()
        local g = GulliGatheringCharDB.ground
        eq(type(g), "table", "a table")
        eq(g.kept, nil, "kept")
        eq(g.feet, nil, "feet")
        ok(ns.GroundRunning() == false, "does nothing")
    end
end)

-- The light at the herb or vein before the character -----------------------------------------------------------------

local function copy(t) local o = {} for k, v in pairs(t) do o[k] = v end return o end
-- A character who can pick Peacebloom, not Dreamfoil; the settings are the player's own.
local function soft(spec)
    spec = spec or {}
    spec.herb, spec.east, spec.north = spec.herb or 60, spec.east or 4000, spec.north or 0
    spec.cvars, spec.key = spec.cvars or copy(W.SOFT), spec.key or "F"
    Fake(spec)
    return Enter()
end
local function lit(ns)
    local now, frame = ns.NearState()
    return now.anchor ~= nil and frame:IsShown() and now.state or nil
end
local HERB = { name = "Peacebloom", guid = "GameObject-0-1-1-1-1618-1", cursor = "GatherHerbs", near = true }
local function own(cvars, what)
    for name, value in pairs(W.SOFT) do eq(cvars[name], value, what .. " " .. name) end
end

test("the light: on the herb before the character, with the key", function()
    local ns = soft()
    eq(lit(ns), nil, "nothing in front")
    eq(W.cvars.SoftTargetInteract, "3", "the game looks for objects")
    eq(W.cvars.SoftTargetIconGameObject, "0", "no nameplates for objects while none is a node")
    local o = copy(HERB)
    W.Front(o)
    W.Frames(10)
    eq(lit(ns), "ready", "lit")
    eq(o.icon:GetAlpha(), 0, "the game's icon gives way")
    local plate = select(2, ns.NearState()).plate
    eq(plate.key:GetText(), "F", "the key")
    eq(plate.line:GetText(), "Herbalism 1", "the skill it asks for")
    eq(plate.mark:IsShown(), ns.BAND_ART[ns.Band(ns.NodeByName("Peacebloom"))] ~= nil, "and by a mark what it gives")
    eq(plate.name:GetText(), "Peacebloom", "what stands there")
    W.Front(nil)
    W.Frames(5)
    eq(lit(ns), nil, "gone with it")
    eq(o.icon:GetAlpha(), 1, "the icon is back")
    eq(W.cvars.SoftTargetIconGameObject, "0", "the nameplates too")
end)

test("the light: far, in reach, too high, no key", function()
    local ns = soft({ ore = 60 })
    local o = { name = "Copper Vein", guid = "GameObject-0-1-1-1-1731-1", cursor = "Mine", near = false }
    W.Front(o)
    W.Frames(10)
    eq(lit(ns), "far", "out of reach")
    local plate = select(2, ns.NearState()).plate
    eq(plate.cap:IsShown(), false, "no key there")
    o.near = true
    W.Frames(10)
    eq(lit(ns), "ready", "in reach")
    eq(plate.line:GetText(), "Mining 1", "mining")
    W.Front({ name = "Dreamfoil", guid = "GameObject-0-1-1-1-176584-1", cursor = "UnableGatherHerbs", near = true })
    W.Frames(20)
    eq(lit(ns), "locked", "the skill is too low")
    eq(plate.line:GetText(), "Herbalism 270", "says what it asks for")
    ok(plate.mark:IsShown(), "the padlock")
    eq(select(1, ns.NearState()).band, "high", "red")
    eq(plate.cap:IsShown(), false, "no key")
    W.key = nil
    W.Front(copy(HERB))
    W.Frames(10)
    eq(lit(ns), "ready", "without a key")
    eq(plate.cap:IsShown(), false, "no empty key")
end)

test("the light: nothing but herbs and ore, and only what the character gathers", function()
    local ns = soft()
    for what, o in pairs({
        chest = { name = "Chest", guid = "GameObject-0-1-1-1-2843-1", near = true },
        ["a vein without Mining"] = { name = "Copper Vein", guid = "GameObject-0-1-1-1-1731-1", cursor = "Mine", near = true },
        ["a creature"] = { name = "Peacebloom", guid = "Creature-0-1-1-1-1618-1", cursor = "Speak", near = true, creature = true },
    }) do
        W.Front(o)
        W.Frames(10)
        eq(lit(ns), nil, what)
        eq(W.cvars.SoftTargetNameplateInteract, "0", "no nameplate for " .. what)
    end
end)

test("the light: hidden names leave the cursor", function()
    local ns = soft()
    local hidden = {}
    issecretvalue = function(v) return v == hidden end
    W.Front({ name = hidden, guid = hidden, cursor = "GatherHerbs", near = true })
    W.Frames(10)
    eq(lit(ns), "ready", "the cursor says herb")
    eq(select(2, ns.NearState()).plate.name:GetText(), ns.KindName("herb"), "without a name of a node")
    W.Front({ name = hidden, guid = hidden, cursor = hidden, near = hidden })
    W.Frames(10)
    eq(lit(ns), nil, "nothing known")
end)

test("the light: a known place near by is no reason to light something else", function()
    local ns = soft()
    -- the character stands at a Peacebloom place
    local at
    for _, map in ipairs(ns.Routes.Maps and ns.Routes.Maps() or { ns.Here() }) do
        for _, p in ipairs(ns.Routes.Places(map)) do if p.node == ns.NodeByName("Peacebloom") then at = at or p end end
    end
    ok(at, "a place")
    W.east, W.north = at.east, at.north
    local hidden = {}
    issecretvalue = function(v) return v == hidden end
    for what, o in pairs({
        ["a mailbox"] = { name = "Mailbox", guid = "GameObject-0-1-1-1-142075-1", near = true },
        ["a hidden thing with another cursor"] = { name = hidden, guid = hidden, cursor = "Mail", near = true },
    }) do
        W.Front(o)
        W.Frames(20)
        eq(lit(ns), nil, what)
    end
    W.Front({ name = hidden, guid = hidden, cursor = "GatherHerbs", near = true })
    W.Frames(20)
    eq(lit(ns), "ready", "a hidden herb")
    eq(select(2, ns.NearState()).plate.name:GetText(), ns.NodeName(at.node), "named by the place")
    -- how far it is
    W.east = at.east + 30
    W.Front({ name = "Peacebloom", guid = "GameObject-0-1-1-1-1618-1", cursor = "GatherHerbs", near = false })
    W.Frames(30)
    eq(lit(ns), "far", "too far")
    local word = select(2, ns.NearState()).plate.line:GetText()
    ok(word and word:find(ns.L.YARDS:format(30), 1, true), "says how far: " .. tostring(word))
end)

test("the light: the label and the glow follow the skill, in colour and in a mark", function()
    local node
    for skill, band in pairs({ [60] = "always", [90] = "often", [120] = "rare", [200] = "never", [20] = "high" }) do
        local ns = soft({ herb = skill })
        node = node or ns.NodeByName("Mageroyal")
        -- Mageroyal asks for 50
        local v = ns.NearView("ready", "herb", node)
        eq(v.band, band, "at " .. skill)
        eq(v.mark ~= nil, band ~= "never", "a mark at " .. skill)
        eq(v.line, "Herbalism 50", "the number at " .. skill)
        local o = { name = "Mageroyal", guid = "x", cursor = "GatherHerbs", near = true }
        W.Front(o)
        W.Frames(40)
        local now, frame = ns.NearState()
        eq(now.band, band, "shown at " .. skill)
        local r, g, b = frame.light.halo:GetVertexColor()
        local c = ns.BandColor(band)
        if r then ok(math.abs(r - c[1]) + math.abs(g - c[2]) + math.abs(b - c[3]) < 0.01, "the glow's colour at " .. skill) end
    end
    -- the skill goes up while it shows
    local ns = soft({ herb = 74 })
    W.Front({ name = "Mageroyal", guid = "x", cursor = "GatherHerbs", near = true })
    W.Frames(10)
    eq(select(1, ns.NearState()).band, "always", "before")
    W.skill[182][1] = 75
    W.Fire("SKILL_LINES_CHANGED")
    W.Pass(3)
    W.Frames(10)
    eq(select(1, ns.NearState()).band, "often", "after")
end)

test("what grows now is on at first, once for an older save, and stays off when the player says so", function()
    Fake({ herb = 60 })
    local ns = Enter()
    eq(ns.db.live, true, "a new save")
    Fake({ herb = 60, db = { live = false } })
    ns = Enter()
    eq(ns.db.live, true, "an older save, once")
    ns.SetPref("live", false)
    Fake({ herb = 60, db = ns.db })
    ns = Enter()
    eq(ns.db.live, false, "the player's own")
end)

-- On the ground beside a known place with nothing else near, looking at it from four yards.
local function beside(spec)
    spec = spec or {}
    spec.cvars, spec.key = spec.cvars or copy(W.SOFT), "F"
    local ns, _, best = onGround(spec)
    local p
    for _, q in ipairs(ns.Routes.Places(best.map)) do
        local alone = ns.Shows(q.node) and ns.NODES[q.node][2] == "herb"
        for _, o in ipairs(alone and ns.Routes.Places(best.map) or {}) do
            if o ~= q and (o.east - q.east) ^ 2 + (o.north - q.north) ^ 2 < 40 ^ 2 then alone = false end
        end
        if alone and (q.east - W.east) ^ 2 + (q.north - W.north) ^ 2 < 600 ^ 2 then p = q break end
    end
    ok(p, "a place of its own")
    W.east, W.north, W.facing, W.camera.yaw = p.east, p.north - 4, 0, 0
    ns.Kit.NearStale()
    play(ns, 2)
    return ns, p, { name = ns.NodeName(p.node), guid = "GameObject-0-1-1-1-999999-1", cursor = "GatherHerbs", near = true }
end
-- The character turns with the camera behind it, as in the game.
local function turn(to) W.facing, W.camera.yaw = to, to end
-- It turns its back to the herb: the game gives it no more.
local function turnBack() W.Front(nil); turn(math.pi) end
local function arrow(ns) local f = ns.CircleFrame() return f ~= nil and f:IsShown() end

test("the light stays on a herb behind the character, at its place on the screen", function()
    local ns, p, herb = beside()
    turn(math.pi); play(ns, 2)
    eq(lit(ns), nil, "nobody saw anything there: no light"); eq(arrow(ns), false, "and no arrow")
    turn(0); W.Front(herb); play(ns, 1)
    eq(lit(ns), "ready", "in front")
    turnBack(); play(ns, 1)
    eq(W.errors[1], nil, "no error")
    eq(lit(ns), "behind", "behind")
    local now, frame = ns.NearState()
    eq(now.node, p.node, "the same herb"); eq(frame.plate.cap:IsShown(), false, "no key: the game does not give it")
    eq(frame.plate.name:GetText(), herb.name, "its name")
    local x, y = W.Project(p.east, p.north, W.height + 0.5)
    local at = frame._point
    ok(math.abs(at[4] - x) < 12 and math.abs(at[5] - y) < 12, "on the herb: " .. at[4] .. " " .. at[5] .. " for " .. x .. " " .. y)
    eq(arrow(ns), false, "the circle is not needed")
    -- in front again: back on the nameplate, with the key
    turn(0); W.Front(herb); play(ns, 1)
    eq(lit(ns), "ready", "in front again"); eq(frame.plate.cap:IsShown(), true, "the key"); eq(ns.NearState().spot, nil, "on the nameplate")
    turnBack(); play(ns, 1); eq(lit(ns), "behind", "and behind")
    -- gathered
    ns.NoteGathered(p.node, 1, W.map, p.east, p.north); play(ns, 1)
    eq(lit(ns), nil, "gathered: gone")
end)

test("the light behind goes when the herb is gone, far off, in a fight or switched off", function()
    for what, go in pairs({
        ["somebody took it"] = function(ns) turn(0); play(ns, 2); turn(math.pi) end,
        ["far off"] = function() W.north = W.north - 25 end,
        ["a fight"] = function() W.combat = true; W.Fire("PLAYER_REGEN_DISABLED"); W.north = nil end,
        ["switched off"] = function(ns) ns.SetPref("near", false) end,
        ["paused"] = function(ns) ns.Pause(true) end,
        ["too long ago"] = function() W.now = W.now + 130 end,
    }) do
        local ns, _, herb = beside()
        W.Front(herb); play(ns, 1); turnBack(); play(ns, 1)
        eq(lit(ns), "behind", "before: " .. what)
        go(ns); play(ns, 1)
        eq(lit(ns), nil, what)
        eq(ns.Kit.behind, nil, "nothing asked for: " .. what)
    end
end)

test("where nothing can be drawn an arrow at the feet points to the herb behind", function()
    for what, spec in pairs({ ["no ground"] = { ground = false }, ["a tracked quest"] = { quest = 7 } }) do
        local ns, p, herb = beside(spec)
        W.Front(herb); play(ns, 1); eq(lit(ns), "ready", "in front"); eq(arrow(ns), false, "no arrow in front")
        turnBack(); play(ns, 2)
        eq(lit(ns), nil, "no light: " .. what); eq(arrow(ns), true, "the arrow: " .. what)
        local f = ns.CircleFrame()
        eq(#f.list, 1, "to it alone"); eq(f.list[1].place, p)
        local _, _, _, _, y = f.marks[1].arrow:GetPoint()
        ok(y < -5, "backward")
        turn(0); W.Front(herb); play(ns, 1); eq(arrow(ns), false, "in front again")
        turnBack(); play(ns, 2); ns.SetPref("circle", false); play(ns, 1); eq(arrow(ns), false, "its switch")
    end
end)

test("the light behind stands at the plant seen, not at a neighbour place", function()
    local ns, p, herb = beside()
    -- a second known place of the same herb right behind the character, where nothing stands
    local x, y = ns.Routes.ToMap(W.map, p.east, p.north - 8)
    local q = ns.Routes.AddPlace({ node = p.node, x = x, y = y, map = W.map })
    W.Front(herb); play(ns, 1)
    eq(ns.Kit.shines, p, "the one in front"); turnBack(); W.facing = math.pi / 2; W.camera.yaw = math.pi / 2; play(ns, 1)
    eq(ns.NearState().spot, p, "not the empty one")
    ns.NoteGathered(q.node, 1, W.map, q.east, q.north); play(ns, 1)
    eq(lit(ns), nil, "gathered, and the data had it at the other place")
end)

test("the light knows the place once the character came nearer, and short misses do not lose it", function()
    local ns, p, herb = beside()
    W.north = p.north - 19; herb.near = false
    W.Front(herb); play(ns, 1); eq(lit(ns), "far"); eq(ns.Kit.shines, nil, "too far to say which")
    W.north = p.north - 5; herb.near = true; play(ns, 1); eq(ns.Kit.shines, p, "the same nameplate, now known")
    for _ = 1, 2 do W.Front(nil); play(ns, 0.3); W.Front(herb); play(ns, 4) end
    W.Front(nil); play(ns, 0.3); turnBack(); play(ns, 1)
    eq(lit(ns), "behind", "two misses are no loss")
    -- something else picked right beside it says nothing about the herb
    turn(0); W.Front({ name = "Chest", guid = "GameObject-0-1-1-1-2843-1", near = true }); play(ns, 2)
    turnBack(); play(ns, 1); eq(lit(ns), "behind", "a chest beside it")
end)

test("a herb taken by somebody farther off loses its light while the player looks at it", function()
    local ns, p, herb = beside()
    W.north = p.north - 13; herb.near = false
    W.Front(herb); play(ns, 1); eq(lit(ns), "far")
    W.Front(nil); play(ns, 2); eq(lit(ns), nil, "gone")
    turnBack(); play(ns, 1); eq(lit(ns), nil, "and forgotten")
end)

test("the light behind keeps its place in a turn with the rings off", function()
    local ns, p, herb = beside({ db = { groundRings = false } })
    W.Front(herb); play(ns, 1); turnBack(); play(ns, 1); eq(lit(ns), "behind")
    local _, frame = ns.NearState()
    for i = 1, 12 do
        turn(math.pi + i * 0.04); play(ns, 0.05)
        local x, y = W.Project(p.east, p.north, W.height + 0.5)
        ok(math.abs(frame._point[4] - x) < 4 and math.abs(frame._point[5] - y) < 4, "off by " .. frame._point[4] - x)
    end
end)

test("rings go up to the player's feet, but not under the light", function()
    local ns, p, herb = beside()
    local function ring() return ns.Kit.GroundDots.At(p) ~= nil end
    ok(ring(), "four yards off"); eq(ns.Kit.shines, nil)
    W.Front(herb); play(ns, 1); eq(ns.Kit.shines, p, "the light has the place")
    W.Front(nil); turn(math.pi); play(ns, 1); eq(ns.Kit.shines, p, "behind too")
    ns.SetPref("near", false); play(ns, 1); eq(ns.Kit.shines, nil, "without the light the ring is back")
end)

test("without the profession: nothing near, until the player asks to see it", function()
    for what, spec in pairs({ ["no profession"] = { herb = false }, ["only Mining"] = { herb = false, ore = 60 } }) do
        local function enter(db)
            Fake({ herb = spec.herb, ore = spec.ore, east = 4000, north = 0, cvars = copy(W.SOFT), key = "F", db = db })
            return Enter()
        end
        local ns = enter()
        local node = ns.NodeByName("Peacebloom")
        eq(ns.db.noProf, false, "off at first")
        W.Front(copy(HERB))
        W.Frames(20)
        eq(lit(ns), nil, "dark: " .. what)
        local rows = #ns.ZoneRows("skill")
        ns.SetPref("noProf", true)
        W.Frames(30)
        ok(lit(ns), "lit: " .. what)
        local now, frame = ns.NearState()
        eq(now.band, "high", "red: it cannot be gathered")
        ok(frame.plate.line:GetText():find("1", 1, true), "what it asks for")
        eq(frame.plate.cap:IsShown(), false, "no key that would do nothing")
        ok(ns.Shows(node), "its places show")
        ok(ns.MapKind("herb"), "on the map too")
        eq(ns.Skill("herb"), nil, "no skill made up")
        eq(#ns.ZoneRows("skill"), rows, "the zones stay as they were")
        ns.SetPref("noProf", false)
        W.Frames(5)
        eq(lit(ns), nil, "and off again: " .. what)
        own(what == "no profession" and W.cvars or W.SOFT, "the game's settings")
    end
end)

test("without the profession: what the character gathers comes first, and nothing else changes", function()
    -- a miner; herbs were switched off on another character
    Fake({ herb = false, ore = 150, map = 1411, east = 0, north = 0, db = { herb = false, noProf = true, ping = true }, cvars = copy(W.SOFT) })
    local ns = Enter()
    local herb, vein = ns.NodeByName("Peacebloom"), ns.NodeByName("Copper Vein")
    ok(ns.Shows(herb) and ns.MapKind("herb"), "the other character's pick does not hide them")
    eq(ns.Listed(herb, 1411), false, "no flash and no sound")
    eq(ns.Worth(herb, "any"), 0, "counts for nothing")
    ok(ns.Worth(vein, "any") > 0, "a vein does")
    local both = ns.Routes.Zone(1411).both
    if both then
        for _, s in ipairs(ns.LoopStops(ns.Routes.Get(1411, "both", 1), { map = 1411, which = "both", loop = 1, off = {} })) do
            for _, p in ipairs(s.places) do eq(ns.NODES[p.node][2], "ore", "no stop for herbs") end
        end
    end
    -- the way: a vein in sight wins over a nearer herb
    local K, found = ns.Kit, false
    for _, p in ipairs(ns.Routes.Places(1411)) do
        if ns.NODES[p.node][2] == "herb" then
            W.east, W.north = p.east, p.north
            K.NearStale(); K.ReadNear(W.now)
            local has = false
            for i = 1, K.nearCount do has = has or ns.NODES[K.near[i].node][2] == "ore" end
            if has then
                found = true
                eq(ns.NODES[K.near[1].node][2], "ore", "the vein first")
                K.WayTo()
                ok(K.IsAim(K.near[1]), "and led to")
                break
            end
        end
    end
    ok(found, "a herb with a vein in sight")
end)

test("the rings on the ground show without a profession when asked to", function()
    local ns = onGround(nil, 40)
    ns.StopLoop()
    local at = { W.map, W.east, W.north, W.world, W.height }
    Fake({ level = 25, map = at[1], east = at[2], north = at[3], world = at[4],
           ground = function() return W.Flat(-W.east, W.north, W.height, 20) end })
    ns = Enter()
    eq(ns.GroundRunning(), false, "no profession")
    ns.SetPref("noProf", true)
    eq(ns.GroundRunning(), true, "runs")
    ns.Kit.NearStale()
    ns.Kit.ReadNear(W.now)
    ok(ns.Kit.nearCount > 0, "with the places near")
    ns.SetPref("noProf", false)
    eq(ns.GroundRunning(), false, "stops")
end)

test("the light: fades where it stood, at once when it is switched off, and waits for no toolkit", function()
    eq(GulliToolkit, nil, "no toolkit")
    local ns = soft()
    W.Front(copy(HERB))
    W.Frames(20)
    local now, frame = ns.NearState()
    W.Front(nil)
    for _ = 1, 20 do if now.anchor then W.Frames(1) end end
    ok(now.leaving and frame:IsShown(), "fading")
    eq(frame:GetParent(), UIParent, "off the nameplate")
    W.Frames(60)
    eq(frame:IsShown(), false, "gone")
    W.Front(copy(HERB))
    W.Frames(20)
    eq(lit(ns), "ready", "and back")
    ns.SetPref("near", false)
    eq(frame:IsShown(), false, "at once")
    -- Reduce motion: no fade, the light at its end state
    ns.SetPref("near", true)
    GulliToolkitDB = { calm = true }
    W.Frames(20)
    eq(lit(ns), "ready", "calm")
    eq(now.appear, 1, "whole")
    W.Front(nil)
    W.Frames(10)
    eq(frame:IsShown(), false, "no fade")
    GulliToolkitDB = nil
end)

test("the light: where the toolkit's quest light stands only the label shows", function()
    local ns = soft()
    local quest = true
    GulliToolkit = { SparkleOn = function() return quest end }
    W.Front(copy(HERB))
    W.Frames(20)
    local now, frame = ns.NearState()
    eq(now.quest, true, "seen")
    eq(lit(ns), "ready", "the label")
    eq(select(4, frame.light.halo:GetVertexColor()), 0, "no glow of its own")
    quest = false
    W.Frames(20)
    eq(now.quest, nil, "the glow again")
    ok(select(4, frame.light.halo:GetVertexColor()) > 0.3, "bright")
    GulliToolkit = nil
end)

test("the light's pictures are the toolkit's own", function()
    for _, name in ipairs({ "Soft", "Halo", "Wisp", "Ring", "Comet", "Flare" }) do
        local function read(path) local f = assert(io.open(path, "rb")) local s = f:read("*a") f:close() return s end
        ok(read("Gulli-Toolkit/Art/Sparkle/" .. name .. ".tga") == read("Gulli-Gathering/Art/Glow" .. name .. ".tga"), name)
    end
end)

test("the light: a setting the player changes while it runs stays", function()
    local ns = soft()
    W.cvars.SoftTargetInteractRange = "25"
    ns.NearApply()
    W.herb = 61
    W.Fire("SKILL_LINES_CHANGED")
    W.Pass(3)
    W.Frames(10)
    eq(W.cvars.SoftTargetInteractRange, "25", "the player's")
end)

test("the light: with the toolkit the settings go through its one store", function()
    local ns = soft()
    ns.SetPref("near", false)
    local held, asked = {}, 0
    GulliToolkit = { HoldCVars = function(owner, want) held[owner], asked = want, asked + 1 end }
    ns.SetPref("near", true)
    eq(held.gathering.SoftTargetInteract, 3, "asked for")
    eq(held.gathering.SoftTargetIconGameObject, nil, "the gate is closed")
    own(W.cvars, "nothing set by the module itself")
    W.Front(copy(HERB))
    W.Frames(10)
    eq(held.gathering.SoftTargetIconGameObject, 1, "the gate is open")
    local n = asked
    W.Frames(30)
    eq(asked, n, "asked once")
    ns.Pause(true)
    eq(held.gathering, nil, "given back")
    eq(next(ns.db.nearSaved or {}), nil, "nothing kept here")
    GulliToolkit = nil
end)

test("the light: the player's settings come back", function()
    for what, leave in pairs({
        ["switched off"] = function(ns) ns.SetPref("near", false) end,
        paused = function(ns) ns.Pause(true) end,
        ["left the game"] = function() W.Fire("PLAYER_LOGOUT") end,
    }) do
        local ns = soft()
        W.Front(copy(HERB))
        W.Frames(10)
        eq(W.cvars.SoftTargetNameplateInteract, "1", "open")
        leave(ns)
        own(W.cvars, what)
        eq(next(ns.db.nearSaved or {}), nil, "nothing kept: " .. what)
        if what ~= "left the game" then
            eq(lit(ns), nil, "dark: " .. what)
            W.Frames(10)
            own(W.cvars, what .. ", later")
        end
    end
    -- a setting the player changed meanwhile stays
    local ns = soft()
    W.cvars.SoftTargetInteractRange = "25"
    ns.SetPref("near", false)
    eq(W.cvars.SoftTargetInteractRange, "25", "the player's")
    eq(W.cvars.SoftTargetInteract, "1", "the others back")
end)

test("the light: after a crash, and what a broken save holds", function()
    local ns = soft()
    W.Front(copy(HERB))
    W.Frames(10)
    local saved, cvars = ns.db.nearSaved, copy(W.cvars)
    -- the next login finds the switch off
    soft({ db = { near = false, nearSaved = saved }, cvars = cvars })
    own(W.cvars, "after the crash")
    for _, odd in ipairs({ 5, "x", { SoftTargetInteract = 3 }, { SoftTargetInteract = { owner = "near" } } }) do
        ns = soft({ db = { nearSaved = odd } })
        W.Front(copy(HERB))
        W.Frames(10)
        eq(lit(ns), "ready", "runs")
        ns.SetPref("near", false)
        own(W.cvars, "a broken save")
    end
end)

test("the light in a fight changes no setting", function()
    local ns = soft()
    W.combat = true
    W.Fire("PLAYER_REGEN_DISABLED")
    W.Front(copy(HERB))
    W.Frames(10)
    eq(W.refused, nil, "nothing asked for")
    eq(lit(ns), nil, "no nameplate, no light")
    ns.SetPref("near", false)
    eq(W.refused, nil, "not when it goes off either")
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    own(W.cvars, "after the fight")
end)

test("the light does nothing without the profession or the game's settings", function()
    Fake({ cvars = copy(W.SOFT), east = 4000, north = 0 })
    local ns = Enter()
    own(W.cvars, "no profession")
    eq(ns.NearWanted(), false, "not wanted")
    Fake({ herb = 60, east = 4000, north = 0 })
    ns = Enter()
    W.Front(copy(HERB))
    W.Frames(10)
    eq(lit(ns), nil, "a client without them")
end)

-- The flash and the sound beside what is gathered ----------------------------------------------------------------------

local function pinging(spec)
    spec = spec or {}
    spec.db = spec.db or { ping = true }
    local ns = soft(spec)
    W.rang = 0
    PlaySound = function() W.rang = W.rang + 1 end
    SOUNDKIT = { MAP_PING = 7 }
    return ns
end
local function marked(ns)
    local now, frame = ns.PingState()
    return frame ~= nil and frame:IsShown() and not now.fade and now.node ~= nil
end

test("the flash: off at first, and a herb that is gathered rings once and stays marked", function()
    local ns = soft()
    eq(ns.db.ping, false, "off at first"); eq(ns.PingWanted(), false, "does nothing")
    ns = pinging()
    eq(W.rang, 0, "nothing there")
    W.Front(copy(HERB)); W.Frames(20)
    ok(marked(ns), "marked"); eq(W.rang, 1, "one sound")
    local _, frame = ns.PingState()
    ok(frame.dot:IsShown(), "the dot")
    W.Frames(100); eq(W.rang, 1, "no more")
    W.Front(nil); W.Frames(100); ok(not frame:IsShown(), "gone with it")
    W.Front(copy(HERB)); W.Frames(20); ok(marked(ns), "back"); eq(W.rang, 1, "the same one is quiet")
    local other = copy(HERB); other.guid = "GameObject-0-1-1-1-1618-2"
    W.Front(other); W.Frames(20); eq(W.rang, 2, "another one rings")
    ns.SetPref("ping", false); ok(not frame:IsShown(), "switched off"); W.Front(copy(HERB)); W.Frames(20); eq(W.rang, 2, "quiet")
end)

test("the flash: nothing for what is no node, too high for the character or without the light", function()
    local ns = pinging()
    W.Front({ name = "Old Chest", guid = "GameObject-0-1-1-1-2843-1", near = true }); W.Frames(20)
    W.Front({ name = "Innkeeper", guid = "Creature-0-1-1-1-295-1", near = true, creature = true }); W.Frames(20)
    W.Front({ name = "Dreamfoil", guid = "GameObject-0-1-1-1-176584-1", near = true }); W.Frames(20)
    eq(W.rang, 0, "quiet"); ok(not marked(ns), "dark")
    ns.SetPref("near", false); W.Front(copy(HERB)); W.Frames(20); eq(W.rang, 0, "the light is off")
    ns.PING_ALONE = true; ns.PingApply(); W.Front(copy(HERB)); W.Frames(20); eq(W.rang, 1, "alone where the game has the settings on")
end)

test("the flash: with a loop only its own herbs, and none left out of it", function()
    local ns, route = follow()
    local node = ns.Loop().next.place.node
    ok(ns.Listed(node, route.map), "on the loop")
    ns.LoopNode(node, false); eq(ns.Listed(node, route.map), false, "left out")
    ns.LoopNode(node, true); ok(ns.Listed(node, route.map), "and back")
    local foreign
    for i, n in ipairs(ns.NODES) do if n[2] == "herb" and not ns.Loop().route.nodes[i] and ns.Shows(i) and ns.CanGather(i) then foreign = i end end
    if foreign then eq(ns.Listed(foreign, route.map), false, "not of this loop"); ns.StopLoop(); ok(ns.Listed(foreign, route.map), "without a loop all that show") end
end)

-- The circle where the ground cannot be drawn ------------------------------------------------------------------------

local function circle(ns)
    local f = ns.CircleFrame()
    return f ~= nil and f:IsShown()
end

test("the circle comes in a cave and goes outside", function()
    local ns, _, best = onGround({ ground = false })
    ns.StartLoop(best.map, best.which, best.loop)
    W.Frames(60)
    eq(circle(ns), false, "outside")
    W.indoors = true
    W.Frames(20)
    eq(circle(ns), false, "not for a doorway")
    W.Frames(30)
    eq(circle(ns), true, "in the cave")
    local f = ns.CircleFrame()
    ok(#f.list > 0 and #f.list <= 6, "marks: " .. #f.list)
    eq(f.list[1].next, true, "the loop's next stop first")
    eq(f.marks[1].far:GetText(), ns.L.YARDS:format(math.floor(f.list[1].d + 0.5)), "how far")
    W.indoors = false
    W.Frames(30)
    eq(circle(ns), false, "outside again")
end)

test("the circle comes in a cave also with the rings off and nothing seen to stand", function()
    local ns = onGround({ db = { groundRings = false, liveOn = true, live = true } })
    eq(ns.GroundRunning(), true, "the drawing runs")
    ns.Kit.GroundTrack.Sure = function() return false end
    W.indoors = true
    play(ns, 5)
    eq(ns.Kit.nearGrows, nil, "nothing seen"); ok(ns.Kit.nearCount > 0, "places near")
    eq(circle(ns), true, "the circle")
end)

test("short misses of the ground one after another do not bring the circle", function()
    local ns, _, best = onGround({ ground = false })
    ns.StartLoop(best.map, best.which, best.loop)
    for _ = 1, 12 do
        W.indoors = true
        W.Frames(12)
        W.indoors = false
        W.Frames(6)
        eq(circle(ns), false, "no circle")
    end
end)

test("the circle turns with the character", function()
    local ns, _, best = onGround({ ground = false, indoors = true })
    ns.StartLoop(best.map, best.which, best.loop)
    W.Frames(60)
    local f = ns.CircleFrame()
    local e = f.list[1]
    -- facing it, its arrow is ahead: on top of the circle, in the middle
    W.facing = -e.angle % (2 * math.pi)
    W.Frames(1)
    local _, _, _, x, y = f.marks[1].arrow:GetPoint()
    ok(math.abs(x) < 1 and y > 10, "ahead")
    -- turned to the left by a quarter, it is on the right
    W.facing = (W.facing + math.pi / 2) % (2 * math.pi)
    W.Frames(1)
    _, _, _, x, y = f.marks[1].arrow:GetPoint()
    ok(x > 10 and math.abs(y) < 1, "on the right")
end)

test("the circle hides where nobody gathers", function()
    local ns, _, best = onGround({ ground = false, indoors = true })
    ns.StartLoop(best.map, best.which, best.loop)
    W.Frames(60)
    eq(circle(ns), true, "there")
    for _, why in ipairs({ "combat", "resting", "taxi", "dead", "instance" }) do
        W[why] = true
        W.Frames(10)
        eq(circle(ns), false, why)
        W[why] = false
        W.Frames(60)
        eq(circle(ns), true, "back after " .. why)
    end
    local hidden = {}
    issecretvalue = function(v) return v == hidden end
    W.facing = hidden
    W.Frames(10)
    eq(circle(ns), false, "a hidden facing")
    W.facing = 0
    W.Frames(20)
    eq(circle(ns), true, "and back")
    ns.Pause(true)
    eq(circle(ns), false, "paused")
    ns.Pause(false)
    W.Pass(3)
    W.Frames(60)
    eq(circle(ns), true, "goes on")
    ns.SetPref("circle", false)
    W.Frames(60)
    eq(circle(ns), false, "the switch")
end)

-- What stands right now ----------------------------------------------------------------------------------------------

-- On the best zone's loop with the scanner on: every fourth place of the zone holds a node.
local function scanning(spec)
    spec = spec or {}
    spec.ground, spec.dots, spec.along = false, {}, nil
    spec.db = spec.db or { live = true }
    spec.ore = 0
    local ns, route, best = onGround(spec)
    local n = 0
    local places = ns.Routes.Places(best.map)
    W.tracking = "herb"
    W.Fire("MINIMAP_UPDATE_TRACKING")
    return ns, route, best, places
end
local function run(seconds) for _ = 1, seconds / 0.05 do W.Frames(1) W.RunTimers() end end
local function far(p) return math.sqrt((p.east - W.east) ^ 2 + (p.north - W.north) ^ 2) end

-- The places near the player that a node of the search fits, those with nothing else within 30 yards.
local function alone(ns, places)
    local out = {}
    for _, p in ipairs(places) do
        if far(p) < 170 and ns.NODES[p.node][2] == "herb" and ns.Shows(p.node) then
            local only = true
            for _, q in ipairs(places) do
                if q ~= p and (q.east - p.east) ^ 2 + (q.north - p.north) ^ 2 < 900 then only = false end
            end
            if only then out[#out + 1] = p end
        end
    end
    return out
end

test("the scanner finds what stands and nothing else, and gives the minimap back", function()
    local ns, _, _, places = scanning({ other = true })
    local free = alone(ns, places)
    ok(#free >= 2, "two places of their own near the player")
    local look, busy = W.MapLook(), 0
    W.dots[1] = free[1]
    -- a mailbox stands at the other one: its name can be read, so it is no herb
    W.dots[2] = { east = free[2].east, north = free[2].north, name = "Mailbox" }
    for _ = 1, 200 do
        W.Frames(1); W.RunTimers()
        if ns.LiveMap.IsAway() then
            busy = busy + 1
        else
            eq(W.MapLook(), look, "the minimap between two looks")
            eq(ns.cdb.trackingOff, nil, "no search left off")
        end
    end
    ok(busy > 0, "it looked")
    ok(busy < 100, "the minimap is at home most of the time: " .. busy)
    ok(ns.Grows(free[1]), "stands")
    ok(not ns.Grows(free[2]), "a mailbox is no herb")
    eq(#ns.Standing(), 1, "nothing else")

    -- gathered by somebody: gone after two empty looks from near by
    W.dots = {}
    W.east, W.north = free[1].east - 40, free[1].north
    run(20)
    ok(not ns.Grows(free[1]), "gone")
    eq(#W.errors, 0, "no error: " .. tostring(W.errors[1]))
end)

test("the scanner: a picture of the minimap stands in while it is away", function()
    local ns = scanning()
    local cover, seen = nil, 0
    for _ = 1, 200 do
        W.Frames(1); W.RunTimers()
        for _, f in ipairs(W.frames) do cover = cover or rawget(f, "holders") and f end
        if ns.LiveMap.IsAway() then
            seen = seen + 1
            ok(cover and cover:IsShown(), "the cover shows")
            local border = 0
            for _, h in pairs(cover.holders) do
                for _, t in ipairs(h.textures) do if t:IsShown() and t:GetTexture() == "border" then border = border + 1 end end
            end
            eq(border, 1, "with the minimap's border")
        end
    end
    ok(seen > 0, "it looked")
    ns.SetPref("live", false)
    run(3)
    ok(not cover:IsShown(), "gone afterwards")
    eq(#W.errors, 0, tostring(W.errors[1]))
end)

test("the scanner: a place gathered just now does not stand", function()
    local ns, _, _, places = scanning()
    local p = alone(ns, places)[1]
    W.dots[1] = p
    run(10)
    ok(ns.Grows(p), "stands")
    ns.LiveTaken(p)
    ok(not ns.Grows(p), "gathered")
    run(5)
    ok(not ns.Grows(p), "the client still draws its dot for a moment")
end)

test("the scanner switched off costs nothing", function()
    local ns = scanning({ db = { live = false, liveOn = true } })
    eq(ns.db.live, false, "off")
    run(5)
    eq(W.readings, 0, "no reading")
    ok(not ns.LiveMap.IsHeld(), "the minimap is not touched")
    eq(#ns.Standing(), 0, "nothing known")
end)

test("the scanner says what it waits for and rests then", function()
    local ns, _, _, places = scanning()
    local look, dot = W.MapLook(), alone(ns, places)[1]
    W.dots[1] = dot
    run(10)
    eq(ns.LiveWaits(), nil, "it looks")
    local function waits(why, on, off)
        on()
        run(1)
        eq(ns.LiveWaits(), why, why)
        ok(ns.L["LIVE_" .. why] ~= nil, "a text: " .. why)
        eq(W.MapLook(), look, "the minimap is back: " .. why)
        local n = W.readings
        run(6)
        eq(W.readings, n, "no reading: " .. why)
        off()
        run(6)
        eq(ns.LiveWaits(), nil, "goes on after " .. why)
        ok(W.readings > n, "reads again after " .. why)
    end
    waits("FINDER", function() W.tracking = nil; W.Fire("MINIMAP_UPDATE_TRACKING") end,
        function() W.tracking = "herb"; W.Fire("MINIMAP_UPDATE_TRACKING") end)
    waits("ROTATE", function() W.cvars.rotateMinimap = "1" end, function() W.cvars.rotateMinimap = "0" end)
    waits("MOMENT", function() W.combat = true; W.Fire("PLAYER_REGEN_DISABLED") end,
        function() W.combat = false; W.Fire("PLAYER_REGEN_ENABLED") end)
    eq(#W.errors, 0, "no error: " .. tostring(W.errors[1]))
end)

test("the scanner: a fight, a pause, the switch and the farm map give the minimap back in the middle of a look", function()
    for what, stop in pairs({
        fight = function() W.combat = true; W.Fire("PLAYER_REGEN_DISABLED") end,
        pause = function(ns) ns.Pause(true) end,
        switch = function(ns) ns.SetPref("live", false) end,
        logout = function() W.Fire("PLAYER_LOGOUT") end,
    }) do
        local ns, _, _, places = scanning({ other = true })
        local look = W.MapLook()
        W.dots[1] = alone(ns, places)[1]
        for _ = 1, 400 do
            W.Frames(1); W.RunTimers()
            if ns.LiveMap.IsAway() then break end
        end
        ok(ns.LiveMap.IsAway(), "in the middle of a look: " .. what)
        stop(ns)
        eq(W.MapLook(), look, "at once: " .. what)
        run(2)
        eq(W.MapLook(), look, "later: " .. what)
        ok(not ns.LiveMap.IsAway(), "stays: " .. what)
        eq(#W.errors, 0, what .. ": " .. tostring(W.errors[1]))
        W.combat = false
    end
end)

-- What the scanner is made to know: list.up what grows, list.bare what is empty.
local function knowing(spec)
    local ns, route = follow(spec)
    local list = { up = {}, bare = {} }
    ns.Grows = function(p) return list.up[p] == true end
    ns.Bare = function(p) return list.bare[p] == true end
    ns.Standing = function() local out = {} for p in pairs(list.up) do out[#out + 1] = p end return out end
    return ns, route, list
end
-- A place of the loop's list for which fits(place, yards to the player, yards to the loop) holds.
local function spot(ns, route, fits)
    for _, p in ipairs(ns.Routes.Places(route.map)) do
        if ns.Listed(p.node, p.map) and p ~= ns.Loop().next.place then
            local _, off = ns.Routes.Locate(route, p.east, p.north)
            if fits(p, far(p), off) then return p end
        end
    end
end

test("what the scanner sees growing near the loop is led to at once, and then the loop goes on", function()
    local ns, route, list = knowing()
    local run = ns.Loop()
    local p = spot(ns, route, function(_, d, off) return d > 30 and d < 90 and off < 55 end)
    ok(p, "a place near by")
    local before = run.next
    list.up[p] = true
    ns.LoopStep()
    eq(run.next.place, p, "led there")
    local east, _, _, color = ns.Kit.WayTo()
    eq(east, p.east, "the way on the ground too"); eq(color, ns.Kit.AIM, "blue")
    run.off = 90
    ns.db.groundPath = false
    eq(select(4, ns.Kit.WayTo()), ns.Kit.BACK, "without the blue way the green one leads back")
    ns.db.groundPath = true
    for _ = 1, 20 do ns.LoopStep(); eq(run.next.place, p, "stays") end
    -- another only a little nearer changes nothing
    local q = spot(ns, route, function(o, d, off) return o ~= p and off < 55 and d < far(p) and d > far(p) - 35 end)
    if q then list.up[q] = true; ns.LoopStep(); eq(run.next.place, p, "no jumping"); list.up[q] = nil end
    list.up[p] = nil
    ns.LoopStep()
    eq(run.next, before, "gone: back to the loop"); eq(run.live, nil, "nothing led to")
    -- looked at and left with the dot still there: not again on this lap
    list.up[p] = true; ns.LoopStep(); eq(run.next.place, p, "again")
    W.east, W.north = p.east, p.north; ns.LoopStep()
    W.east = p.east + 30; ns.LoopStep(); ns.LoopStep()
    ok(run.live == nil, "left alone")
end)

test("what grows far off, far from the loop or left out of the list leads nobody away", function()
    local ns, route, list = knowing()
    local run = ns.Loop()
    local before = run.next
    local p = spot(ns, route, function(_, d) return d > 110 and d < 190 end)
    ok(p, "one far off"); list.up = { [p] = true }; ns.LoopStep(); eq(run.live, nil, "too far")
    p = spot(ns, route, function(_, d, off) return d < 100 and off > 65 end)
    if p then list.up = { [p] = true }; ns.LoopStep(); eq(run.live, nil, "far from the loop") end
    p = spot(ns, route, function(_, d, off) return d < 90 and off < 55 end)
    list.up = { [p] = true }; ns.LoopStep(); ok(run.live, "near")
    ns.PassStop(); eq(run.live, nil, "skipped by the player"); ns.LoopStep(); eq(run.live, nil, "for good")
    run.past = {}
    ns.LoopNode(p.node, false); ns.LoopStep(); eq(run.live, nil, "left out")
    ok(before, "a loop")
end)

test("a stop the scanner saw empty is skipped, and comes back when that is no longer known", function()
    local ns, _, list = knowing()
    local run = ns.Loop()
    local first = run.next
    for i, p in ipairs(first.places) do if i > 1 then list.bare[p] = true end end
    ns.LoopStep()
    eq(run.next, first, "one place not known: still it"); eq(first.place, first.places[1], "and led to that one")
    list.bare[first.places[1]] = true
    ns.LoopStep(); ok(run.next ~= first, "all empty: the next one"); ok(not run.seen[first], "not counted as passed")
    list.bare = {}
    ns.LoopStep()
    local open = false
    for _, s in ipairs(ns.StopsAhead(99)) do open = open or s == first end
    ok(open, "not known any more: it counts again")
end)

test("the scanner takes a place it saw empty twice off the ground, never before it has seen anything", function()
    local ns, _, _, places = scanning()
    local free = alone(ns, places)
    local gone
    for i = #free, 2, -1 do if far(free[i]) < 95 and far(free[i]) > 15 then gone = free[i] end end
    if not gone then
        W.east, W.north = free[1].east - 40, free[1].north
        gone = free[1]
    end
    local function ring()
        ns.Kit.NearStale(); ns.Kit.ReadNear(GetTime())
        for i = 1, ns.Kit.nearCount do if ns.Kit.near[i].place == gone then return true end end
        return false
    end
    run(15); ok(not ns.Bare(gone), "nothing seen yet: not trusted"); ok(ring(), "its ring stays")
    for _, p in ipairs(places) do
        if far(p) < 90 and far(p) > 15 and (p.east - gone.east) ^ 2 + (p.north - gone.north) ^ 2 > 900 and ns.Shows(p.node)
            and ns.NODES[p.node][2] == "herb" then W.dots[1] = p break end
    end
    ok(W.dots[1], "another one near")
    run(20); ok(ns.Bare(gone), "empty"); ok(not ring(), "its ring is gone")
    W.looking = true; run(60); ok(ns.Bare(gone), "a while without a look"); run(70); ok(not ns.Bare(gone), "too old"); ok(ring(), "the ring is back")
    W.looking = false; run(20); ok(ns.Bare(gone), "seen again")
    W.dots[2] = gone; run(12); ok(ns.Grows(gone) and not ns.Bare(gone), "grown again"); ok(ring(), "with its ring")
    eq(#W.errors, 0, tostring(W.errors[1]))
end)

test("the way on the ground leads to what grows before what is nearer", function()
    local ns = scanning()
    local K, list = ns.Kit, {}
    ns.Grows = function(p) return p == list.grows end
    K.NearStale()
    K.ReadNear(W.now)
    ok(K.nearCount >= 2, "places near by")
    local first = K.near[1].place
    list.last = K.near[K.nearCount].place
    eq(K.WayTo(), nil, "only known, not seen: no way")
    ok(K.IsAim(K.near[1]), "still the place led to")
    list.grows = list.last
    K.NearStale()
    K.ReadNear(W.now)
    local east, north = K.WayTo()
    eq(east, list.last.east, "what grows")
    eq(north, list.last.north, "what grows")
    eq(select(4, K.WayTo()), K.AIM, "blue")
    ns.SetPref("live", false)
    eq(K.WayTo(), nil, "never without the scanner")
    ns.SetPref("live", true)
    list.grows = nil
    K.NearStale()
    K.ReadNear(W.now)
    -- gathered or gone: back to the nearest, unless the last one is hardly farther
    local e = K.near[K.nearCount]
    eq(K.WayTo(), nil, "no way any more")
    if e.d > K.near[1].d + 25 then ok(K.IsAim({ key = K.near[1].key }) and K.near[1].place == first, "the nearest again") end
end)

-- Runs frames until the minimap is away for a look.
local function away(ns)
    for _ = 1, 400 do
        W.Frames(1); W.RunTimers()
        if ns.LiveMap.IsAway() then return true end
    end
    return false
end

test("the scanner gives every frame on the minimap its own clicks and hover back", function()
    local ns = scanning()
    local made = {}
    for what, mouse in pairs({ both = { true, true }, hover = { false, true }, clicks = { true, false } }) do
        local f = CreateFrame("Frame")
        rawset(f, "IsMouseClickEnabled", function() return mouse[1] end)
        rawset(f, "IsMouseMotionEnabled", function() return mouse[2] end)
        rawset(f, "SetMouseClickEnabled", function(_, v) mouse[1] = v end)
        rawset(f, "SetMouseMotionEnabled", function(_, v) mouse[2] = v end)
        rawset(f, "EnableMouse", function(_, v) mouse[1], mouse[2] = v, v end)
        rawset(f, "GetAlpha", function() return 1 end)
        rawset(f, "GetNumPoints", function() return 0 end)
        rawset(f, "GetChildren", function() end)
        rawset(f, "GetRegions", function() end)
        W.children[#W.children + 1], made[what] = f, mouse
    end
    -- the player's minimap may not even hear the cursor
    W.mapState.motion = false
    local look = W.MapLook()
    ok(away(ns), "it looks")
    for what, mouse in pairs(made) do ok(not mouse[1] and not mouse[2], "deaf meanwhile: " .. what) end
    eq(W.mapState.motion, true, "the minimap hears the cursor for the look")
    ns.SetPref("live", false)
    eq(W.MapLook(), look, "the minimap as it was")
    eq(made.both[1] and made.both[2], true, "both")
    eq(made.hover[1], false, "never took clicks")
    eq(made.hover[2], true, "hover")
    eq(made.clicks[1], true, "clicks")
    eq(made.clicks[2], false, "never heard the cursor")
    eq(#W.errors, 0, tostring(W.errors[1]))
end)

test("the scanner: an error on the way to a look gives the minimap back and ends it", function()
    local ns = scanning()
    local look, raise = W.MapLook(), Minimap.SetFrameStrata
    rawset(Minimap, "SetFrameStrata", function(m, v)
        if v == "TOOLTIP" then error("another addon") end
        return raise(m, v)
    end)
    run(10)
    eq(W.MapLook(), look, "as it was")
    eq(ns.LiveWaits(), "BROKEN", "says so")
    eq(#W.errors, 1, "told once")
    rawset(Minimap, "SetFrameStrata", raise)
    ns.SetPref("live", false)
    ns.SetPref("live", true)
    ok(away(ns), "starts anew by the switch")
end)

test("the scanner in gamepad mode: reads with the hidden cursor where it may, and gives up where that reaches nothing", function()
    local ns, _, _, places = scanning()
    local dot, look = alone(ns, places)[1], W.MapLook()
    W.dots[1] = dot
    InputUtil = { IsGamepadUIEnabled = function() return true end }
    W.looking = true -- the camera stick counts as looking round
    run(6)
    eq(ns.LiveWaits(), "GAMEPAD", "waits there by itself")
    eq(W.readings, 0, "no reading")
    ns.LIVE_PAD = true
    -- the map lies under the cursor while it is away
    local foci = GetMouseFoci
    GetMouseFoci = function() return { ns.LiveMap.IsAway() and Minimap or WorldFrame } end
    run(10)
    ok(ns.Grows(dot), "stands")
    -- the cursor does not reach it: no answer, not an empty spot
    GetMouseFoci = foci
    run(30)
    ok(ns.liveBroken, "gives up")
    eq(ns.LiveWaits(), "BROKEN", "says so")
    eq(W.MapLook(), look, "the minimap is at home")
    ns.LiveApply()
    eq(ns.LiveWaits(), "BROKEN", "and does not try again after every fight")
    InputUtil = nil
    eq(#W.errors, 0, tostring(W.errors[1]))
end)

test("the scanner says so when the game hides every answer", function()
    local ns = scanning()
    local look = W.MapLook()
    W.refuseAll = true
    run(60)
    eq(ns.LiveWaits(), "BROKEN", "says so")
    eq(W.MapLook(), look, "the minimap is at home")
    local n = W.readings
    run(10)
    eq(W.readings, n, "and stays there")
    eq(#W.errors, 0, "no error: " .. tostring(W.errors[1]))
end)

test("the scanner never hides a tooltip that is the player's", function()
    local ns = scanning()
    local tip, data, owner = GameTooltip, nil, nil
    rawset(tip, "GetTooltipData", function() return data end)
    rawset(tip, "GetOwner", function() return owner end)
    rawset(tip, "GetAlpha", function() return rawget(tip, "_alpha") or 1 end)
    rawset(tip, "SetAlpha", function(_, v) rawset(tip, "_alpha", v) end)
    ok(away(ns), "a look")
    -- the reading's own
    data = { type = Enum.TooltipDataType and Enum.TooltipDataType.MinimapMouseover }
    tip:Show()
    rawget(tip, "_OnShow")(tip)
    eq(tip:GetAlpha(), 0, "hidden")
    tip:Hide()
    rawget(tip, "_OnHide")(tip)
    eq(tip:GetAlpha(), 1, "and its look is back")
    -- a plain text of a button, right after a look
    data, owner = nil, CreateFrame("Button")
    tip:Show()
    rawget(tip, "_OnShow")(tip)
    eq(tip:GetAlpha(), 1, "a button's tooltip shows")
    -- a plain text nobody owns may be the reading's for a moment, no longer
    owner = nil
    rawget(tip, "_OnShow")(tip)
    eq(tip:GetAlpha(), 0, "not sure yet")
    ns.SetPref("live", false)
    W.Pass(1)
    rawget(tip, "_OnUpdate")(tip, 0.01)
    eq(tip:GetAlpha(), 1, "the player's after all")
    tip:Hide()
end)

test("the farm map waits for a look to end, and the scanner rests while it is open", function()
    local ns, _, _, places = scanning()
    W.dots[1] = alone(ns, places)[1]
    for _ = 1, 400 do
        W.Frames(1); W.RunTimers()
        if ns.LiveMap.IsAway() then break end
    end
    ns.ToggleFarm()
    run(2)
    ok(ns.FarmOpen(), "the farm map is open")
    ok(not ns.LiveMap.IsHeld(), "the scanner let go")
    eq(ns.LiveWaits(), "FARM", "and says so")
    local n = W.readings
    run(6)
    eq(W.readings, n, "no reading in the farm map")
    ns.ToggleFarm()
    ok(not ns.FarmOpen(), "closed")
    W.Frames(1)
    eq(rawget(Minimap, "_w"), 140, "the size of before")
    run(8)
    ok(W.readings > n, "it looks again")
    eq(#W.errors, 0, tostring(W.errors[1]))
end)

test("the scanner leaves a busy cursor alone", function()
    local ns, _, _, places = scanning()
    W.dots[1] = alone(ns, places)[1]
    W.looking = true
    run(8)
    eq(W.readings, 0, "the camera turns")
    W.looking, W.focus = false, CreateFrame("Button")
    run(8)
    eq(W.readings, 0, "over a button")
    W.focus = nil
    -- a mouse that jerks: where it will be cannot be told
    for i = 1, 160 do W.cursor[1] = 400 + (i % 2) * 30 + i; W.Frames(1); W.RunTimers() end
    eq(W.readings, 0, "a moving mouse")
    run(8)
    ok(W.readings > 0, "a cursor at rest")
    ok(ns.Grows(W.dots[1]), "and it finds the place")
end)

test("the scanner: searches left off by a crash come back, also from a broken save", function()
    Fake({ herb = 75, map = 1411, east = 0, north = 0, dots = {}, other = false, cdb = { trackingOff = { 11 } } })
    local ns = Enter()
    eq(W.other, true, "on again")
    eq(ns.cdb.trackingOff, nil, "forgotten")
    for _, bad in ipairs({ "x", 5, { "a", {} } }) do
        Fake({ herb = 75, map = 1411, east = 0, north = 0, dots = {}, other = false, cdb = { trackingOff = bad } })
        ns = Enter()
        eq(ns.cdb.trackingOff, nil, "dropped")
        eq(W.other, false, "nothing switched")
        eq(#W.errors, 0, tostring(W.errors[1]))
    end
end)

-- how fast the character goes round a loop, whatever it does right now
local function speed(spec)
    Fake(spec)
    local ns = Enter()
    return ns.Speed(), ns
end

local function mount()
    W.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    run(2)
end

test("riding: the speed is the best mount the character can ride", function()
    eq(speed({ herb = 300, level = 60 }), 7, "level 60 without a mount goes on foot")
    eq(speed({ herb = 300, level = 60, riding = 75 }), 11.2, "Apprentice Riding")
    eq(speed({ herb = 300, level = 60, riding = 150 }), 14, "Journeyman Riding")
    eq(speed({ herb = 300, level = 45, knows = { [33388] = true } }), 11.2, "known as a spell only")
    eq(speed({ herb = 300, level = 60, knows = { [33388] = true, [33391] = true } }), 14, "both spells")
    eq(speed({ herb = 300, level = 60, knows = { [23161] = true } }), 14, "a warlock's Dreadsteed")
    eq(speed({ herb = 300, level = 40, knows = { [13819] = true } }), 11.2, "a paladin's Warhorse")
    eq(speed({ herb = 300, level = 40, knows = { [1279399] = true } }), 11.2, "a Forsaken paladin's Warhorse")
    eq(speed({ herb = 300, level = 60, knows = { [1296534] = true } }), 14, "a Forsaken paladin's Charger")
end)

test("riding: getting on and off changes no number", function()
    Fake({ herb = 300, ore = 300, level = 60, riding = 150, ride = 14, prices = pricesOf(1000) })
    local ns = Enter()
    local z = ns.ZoneRows("gold")[1]
    local before = z.value
    eq(ns.RidePercent(), 100, "+100%")
    W.mounted = true
    mount()
    eq(ns.ZoneRows("gold")[1].value, before, "mounted")
    W.mounted = false
    mount()
    eq(ns.ZoneRows("gold")[1].value, before, "on foot again")
    eq(ns.cdb.rode, nil, "the skill said it: nothing to note")
end)

test("riding: a ride proves a speed the game did not tell", function()
    local v, ns = speed({ herb = 300, level = 60, ride = 14 })
    eq(v, 7, "nothing known yet")
    W.mounted, W.taxi = true, true
    mount()
    eq(ns.Speed(), 7, "a flight is no ride")
    W.taxi, W.ride = false, setmetatable({}, { __eq = error, __lt = error, __le = error })
    issecretvalue = function(v) return rawequal(v, W.ride) end
    mount()
    eq(ns.Speed(), 7, "a hidden speed says nothing")
    issecretvalue, W.ride = nil, 11.5 -- 60% and a little from the boots
    mount()
    eq(ns.Speed(), 11.2, "+60%")
    W.ride = 14
    mount()
    W.mounted = false
    eq(ns.Speed(), 14, "+100%, also on foot")
    eq(ns.cdb.rode, 14, "saved")
    eq(speed({ herb = 300, level = 60, cdb = { rode = 14 } }), 14, "after a reload")
    for _, bad in ipairs({ "x", 99, {}, true }) do
        eq(speed({ herb = 300, level = 60, cdb = { rode = bad } }), 7, "a broken save")
        eq(#W.errors, 0, tostring(W.errors[1]))
    end
end)

test("riding: learning it counts at once, a client that tells nothing goes by the level", function()
    local _, ns = speed({ herb = 300, level = 60, riding = 75 })
    W.skill[762] = { 150, 150, 0 }
    W.Fire("SKILL_LINES_CHANGED")
    run(2)
    eq(ns.Speed(), 14, "Journeyman Riding learned")
    Fake({ herb = 300, level = 60 })
    IsPlayerSpell, C_SpellBook, C_SkillInfo = nil, nil, nil
    ns = Enter()
    eq(ns.Speed(), 11.2, "level 60")
    Fake({ herb = 300, level = 30 })
    IsPlayerSpell, C_SpellBook, C_SkillInfo = nil, nil, nil
    eq(Enter().Speed(), 7, "level 30")
end)

W.finish()
