local FakeApi = dofile("tests/fakeapis.lua")
-- Run from the repository root: lua5.1 tests/vendorflip/test.lua
local W = dofile("tests/vendorflip/wow.lua")
local test, eq = W.test, W.eq

local ORE, FANG, BELT, CLOAK, ROCK = 2770, 3300, 5001, 5002, 2836
local ITEMS = {
    [ORE] = { "Copper Ore", 1, 10, 20, 7 },      -- vendor pays 10c, stacks of 20, a trade good
    [FANG] = { "Broken Fang", 0, 230, 10, 15 },
    [BELT] = { "Warrior's Belt", 2, 11200, 1, 4 }, -- armour
    [CLOAK] = { "Shore Cloak", 2, 3500, 1, 4 },
    [ROCK] = { "Coarse Stone", 1, 3, 20, 7 },
}

local function market(extra)
    local spec = { items = ITEMS, money = 1000000, free = 10,
        browse = { { ORE, 4 }, { FANG, 75 }, { BELT, 4800 }, { CLOAK, 2000 }, { ROCK, 8 } },
        commodity = { [ORE] = { { 4, 30 }, { 6, 10 }, { 12, 100 } }, [FANG] = { { 75, 12 }, { 300, 5 } },
                      [ROCK] = { { 8, 50 } } },
        lots = { [BELT] = { { 901, 1, 4800 }, { 902, 1, 20000 } }, [CLOAK] = { { 911, 1, 2000, true } } } }
    for k, v in pairs(extra or {}) do spec[k] = v end
    return spec
end

local function find(ns, id)
    for _, line in ipairs(ns.lines) do if line.id == id then return line end end
end

test("a disenchant purchase shows what its disenchants really gave, from Bag Space's log", function()
    Fake({})
    local ns = Load()
    ns.Skin.AuctionPrice = function(id) return ({ [11083] = 400, [11082] = 3000 })[id] end
    ns.db.history = {
        { at = 500, id = 5001, n = 1, paid = 900, value = 1700, sold = 0, de = true },
        { at = 300, id = 5001, n = 2, paid = 1800, value = 3400, sold = 0, de = true },
        { at = 250, id = 5002, n = 1, paid = 100, value = 300, sold = 0 },
        { at = 200, id = 5002, n = 1, paid = 100, value = 300, sold = 0, de = true },
    }
    local h = ns.db.history
    -- without Bag Space, or with an odd answer, nothing is said
    FakeApi.BagSpace(nil)
    local y, has = ns.Yields()
    eq(next(y), nil); eq(has, false)
    FakeApi.BagSpace("odd")
    y, has = ns.Yields()
    eq(next(y), nil); eq(has, false)
    GulliBagSpace = { Disenchants = function() error("broken") end }
    y, has = ns.Yields()
    eq(next(y), nil); eq(has, false)
    -- newest first, as Bag Space gives them; the one of 100 came before any purchase
    FakeApi.BagSpace({
        { at = 600, id = 5001, mats = { { 11083, 2 } } },
        { at = 400, id = 5001, mats = { { 11083, 1 }, { 11082, 1 } } },
        { at = 350, id = 5001, mats = { { 11083, 3 } } },
        { at = 220, id = 5002, mats = { { 99999, 1 } } },
        { at = 100, id = 5001, mats = { { 11083, 9 } } },
        "odd", { id = "x" },
    })
    y, has = ns.Yields()
    eq(has, true)
    -- the older purchase of two takes the two oldest disenchants after it, the newer one the next
    eq(y[h[2]].n, 2); eq(y[h[2]].mats[1][1], 11083); eq(y[h[2]].mats[1][2], 4); eq(y[h[2]].mats[2][2], 1)
    eq(y[h[2]].worth, math.floor((4 * 400 + 3000) * ns.DE_CUT + 0.5))
    eq(y[h[1]].n, 1); eq(y[h[1]].mats[1][2], 2)
    eq(y[h[3]], nil, "a purchase for a vendor has no disenchant")
    eq(y[h[4]].n, 1); eq(y[h[4]].worth, nil, "a material without a price: no sum")
    FakeApi.BagSpace(nil)
end)

test("every language has every text", function()
    Fake({})
    W.CheckLocales(Load())
end)

test("free slots are the bags only, never a quiver", function()
    Fake(market({ free = 3, quiver = 12 }))
    local ns = Load()
    eq(ns.FreeSlots(), 3, "12 free quiver slots are no room for a purchase")
end)

test("candidates are the items a vendor pays more for, best gain first", function()
    Fake({ items = ITEMS })
    local ns = Load()
    local sell = function(id) return ITEMS[id] and ITEMS[id][3] end
    local res = {}
    for _, b in ipairs({ { ORE, 4 }, { ROCK, 8 }, { BELT, 4800 }, { 99999, 1 } }) do
        res[#res + 1] = { itemKey = { itemID = b[1] }, minPrice = b[2] }
    end
    local c = ns.Candidates(res, sell)
    eq(#c, 2, "rock costs more than a vendor pays, the unknown item waits")
    eq(c[1].id, BELT)
    eq(c[2].id, ORE)
    eq(c[2].gain, 6)
end)

test("a commodity is bought up the ladder only while a unit sells for more", function()
    Fake({})
    local ns = Load()
    local d = ns.CommodityDeal({ { 4, 30 }, { 6, 10 }, { 12, 100 } }, 10, 1000000, 10, 20)
    eq(d.n, 40)
    eq(d.cost, 30 * 4 + 10 * 6)
    eq(d.value, 400)
    eq(d.gain, 400 - 180)
    -- own units are skipped
    d = ns.CommodityDeal({ { 4, 30, 30 }, { 6, 10 } }, 10, 1000000, 10, 20)
    eq(d.n, 10)
    -- money and room cut it
    eq(ns.CommodityDeal({ { 4, 30 } }, 10, 41, 10, 20).n, 10)
    eq(ns.CommodityDeal({ { 4, 30 } }, 10, 1000000, 1, 20).n, 20)
    eq(ns.CommodityDeal({ { 10, 30 } }, 10, 1000000, 10, 20), nil, "equal price is no gain")
end)

test("an item is bought lot by lot, never a bid-only or an own lot", function()
    Fake({})
    local ns = Load()
    local d = ns.ItemDeals({ { 1, 1, 4800, 11200 }, { 2, 1, 20000, 11200 }, { 3, 1, nil, 11200 }, { 4, 1, 100, 11200, true },
                             { 5, 2, 400, 600 } })
    eq(#d, 2)
    eq(d[1].auction, 1)
    eq(d[1].gain, 6400)
    eq(d[2].auction, 5)
    eq(d[2].value, 600)
    eq(d[2].left, 2)
end)

test("an item result's buyout is the price of one: 41 at 25s with a vendor at 20s is no deal", function()
    Fake({})
    local ns = Load()
    eq(#ns.ItemDeals({ { 7, 41, 2500, 2000 } }), 0, "dearer than the vendor, however many there are")
    local d = ns.ItemDeals({ { 8, 3, 1500, 2000 } })[1]
    eq(d.n, 1, "a line is one item")
    eq(d.left, 3)
    eq(d.pay, 1500, "one click pays for one")
    eq(d.cost, 1500)
    eq(d.value, 2000)
    eq(d.gain, 500, "the gain of one")
end)

test("a lot of many bags dearer than a vendor pays is never shown or bought", function()
    local PACK = 4245
    local items = { [PACK] = { "Small Silk Pack", 1, 2000, 1, 1 } }
    -- 41 bags at 25s and 30s each, a vendor pays 20s: the old sum (41 x 20s against one 25s) was +7g 95s
    local w = Fake({ items = items, money = 1000000, free = 10, browse = { { PACK, 1900 } },
                     lots = { [PACK] = { { 601, 41, 2500 }, { 602, 32, 3000 } } }, db = { minGain = 0 } })
    local ns = Load()
    w.ScanAll(ns)
    eq(find(ns, PACK), nil, "no line")
    -- a line that got dear since the scan: the click refuses and says so
    local line = { kind = "i", id = PACK, auction = 603, n = 1, left = 5, cost = 2500, pay = 2500, value = 2000,
                   sellEach = 2000, gain = -500, uid = "i603" }
    ns.lines[#ns.lines + 1] = line
    ns.Click(line)
    for _, c in ipairs(w.calls) do assert(not c:find("^bid"), "bought at a loss: " .. c) end
    eq(line.state, "lose")
end)

test("old history entries of one bag logged as the whole lot are put right", function()
    local PACK, ORE2 = 4245, 2770
    local items = { [PACK] = { "Small Silk Pack", 1, 2000, 1, 1 }, [ORE2] = { "Copper Ore", 1, 10, 20, 7 } }
    local who
    local w = Fake({ items = items })
    local ns = Load()
    who = ns.db and next(ns.Owed() and ns.db.owed)
    ns.db.history = { { at = 1, id = PACK, n = 41, paid = 2500, value = 82000, sold = 0, who = who },
                      { at = 1, id = ORE2, n = 30, paid = 120, value = 300, sold = 0, who = who } }
    ns.db.owed[who] = { [PACK] = 41, [ORE2] = 30 }
    ns.db.groupFix = nil
    ns.History("all")
    eq(ns.db.history[1].n, 1)
    eq(ns.db.history[1].value, 2000)
    eq(ns.db.owed[who][PACK], 1)
    eq(ns.db.history[2].n, 30, "a stack stays as it was")
    eq(ns.db.owed[who][ORE2], 30)
    eq(ns.db.groupFix, 1)
end)

test("a click buys one of an item's lot; the rest stays and is searched again", function()
    local PACK = 4245
    local items = { [PACK] = { "Small Silk Pack", 1, 2000, 1, 1 } }
    local w = Fake({ items = items, money = 1000000, free = 10, browse = { { PACK, 1500 } },
                     lots = { [PACK] = { { 501, 3, 1500 } } }, db = { minGain = 0 } })
    local ns = Load()
    w.ScanAll(ns)
    local line = find(ns, PACK)
    eq(line.n, 1)
    eq(line.left, 3)
    local tip = ns.LineTip(line)
    eq(#tip, 2)
    ns.Click(line)
    eq(w.calls[#w.calls], "bid 501 1500", "one bag at its own price")
    -- the game sells one; the result now has two under a new auction id
    w.lots[PACK] = { { 502, 2, 1500 } }
    local sent = #w.searches
    w.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 501)
    eq(ns.db.history[1].n, 1, "one bought")
    eq(ns.db.history[1].paid, 1500)
    eq(ns.db.history[1].value, 2000)
    eq(line.left, 2)
    eq(line.state, nil, "not marked bought while more are on sale")
    eq(line.stale, true)
    eq(ns.RowButton(line).on, false, "waits for the new auction id")
    ns.Click(line)
    eq(w.calls[#w.calls], "bid 501 1500", "no click on a sold auction")
    assert(#w.searches > sent, "the item is searched again")
    w.Fire("ITEM_SEARCH_RESULTS_UPDATED", w.searches[#w.searches])
    local fresh = find(ns, PACK)
    eq(fresh.auction, 502)
    eq(fresh.left, 2)
    ns.Click(fresh)
    eq(w.calls[#w.calls], "bid 502 1500")
end)

test("a refused bid on a lot of several: the rest is searched again, not dropped", function()
    local PACK = 4245
    local items = { [PACK] = { "Small Silk Pack", 1, 2000, 1, 1 } }
    local w = Fake({ items = items, money = 1000000, free = 10, browse = { { PACK, 1500 } },
                     lots = { [PACK] = { { 501, 3, 1500 } } }, db = { minGain = 0 } })
    local ns = Load()
    w.ScanAll(ns)
    ns.Click(find(ns, PACK))
    -- somebody took one first: the rest is there under a new id
    w.lots[PACK] = { { 502, 2, 1500 } }
    w.Fire("AUCTION_HOUSE_SHOW_ERROR", 99)
    w.Fire("ITEM_SEARCH_RESULTS_UPDATED", w.searches[#w.searches])
    eq(find(ns, PACK).auction, 502)
    ns.Click(find(ns, PACK))
    eq(w.calls[#w.calls], "bid 502 1500")
end)

test("a scan at the auction house finds the lines, best gain first", function()
    local w = Fake(market({ db = { minGain = 0 } }))
    local ns = Load()
    w.ScanAll(ns)
    eq(#w.queries, 1, "one browse")
    eq(w.queries[1].searchString, "")
    local shown = ns.Shown()
    eq(#shown, 3, "belt, fangs and ore; rock is dearer, the own cloak is skipped")
    eq(shown[1].id, BELT)
    eq(shown[1].kind, "i")
    eq(shown[2].id, FANG)
    eq(shown[2].n, 12)
    eq(shown[3].id, ORE)
    eq(shown[3].n, 40)
    eq(ns.Open(), 3)
    eq(ns.Top(), shown[1])
end)

test("the auction house's query gate: our searches wait for the favorites, others' queries and the throttle", function()
    local w = Fake(market({ db = { minGain = 0 } }))
    local A = C_AuctionHouse
    A.HasFavorites = function() return true end
    -- the game's hooks run after the call, as in the game
    hooksecurefunc = function(t, name, fn)
        local orig = t[name]
        t[name] = function(...) orig(...); fn(...) end
    end
    local ns = Load()
    local S = ns.Skin
    w.Fire("AUCTION_HOUSE_SHOW")
    eq(S.AuctionReady(), false, "the game's favorites first")
    local ran = 0
    S.AuctionLater("t", function() ran = ran + 1 end)
    eq(ran, 0)
    -- the scan waits too: no browse goes out
    ns.Scan(true)
    w.RunTimers()
    eq(#w.queries, 0, "no browse while the favorites load")
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    eq(S.AuctionReady(), true)
    w.RunTimers()
    eq(ran, 1, "the waiting task ran once")
    -- a query of the player or another addon makes ours wait a moment
    A.SendSearchQuery(A.MakeItemKey(ORE), {}, true)
    eq(S.AuctionReady(), false)
    w.now = w.now + S.AH_QUIET + 0.1
    eq(S.AuctionReady(), true)
    -- our own query does not
    S.AuctionSend(A.SendSearchQuery, A.MakeItemKey(ORE), {}, true)
    eq(S.AuctionReady(), true)
    w.throttled = true
    eq(S.AuctionReady(), false, "the client's throttle")
    w.throttled = false
    -- without favorites the gate opens at once; after 8 seconds it opens anyway
    w.Fire("AUCTION_HOUSE_CLOSED")
    A.HasFavorites = function() return false end
    w.Fire("AUCTION_HOUSE_SHOW")
    eq(S.AuctionReady(), true)
    w.Fire("AUCTION_HOUSE_CLOSED")
    A.HasFavorites = function() return true end
    w.Fire("AUCTION_HOUSE_SHOW")
    eq(S.AuctionReady(), false)
    w.now = w.now + S.AH_FAV_WAIT + 0.1
    eq(S.AuctionReady(), true)
    -- a late look between two visits does not use up the next visit's wait
    w.Fire("AUCTION_HOUSE_CLOSED")
    S.AuctionReady()
    w.now = w.now + 60
    w.Fire("AUCTION_HOUSE_SHOW")
    eq(S.AuctionReady(), false, "the favorites of the new visit")
    -- what our query returns comes back whole, nils too
    local ok, x, y, z = S.AuctionSend(function() return nil, nil, 3 end)
    assert(ok and x == nil and y == nil and z == 3, "the results of a query")
end)

test("the least gain setting hides small lines", function()
    local w = Fake(market({ db = { minGain = 2000 } }))
    local ns = Load()
    w.ScanAll(ns)
    eq(#ns.Shown(), 1)
    eq(ns.Shown()[1].id, BELT)
end)

test("lines that would take the gold reserve or the free slots are hidden", function()
    local w = Fake(market({ money = 6000, db = { reserve = 2000, minGain = 0 } }))
    local ns = Load()
    w.ScanAll(ns)
    for _, line in ipairs(ns.Shown()) do assert(line.id ~= BELT, "the belt would take the reserve") end
    w = Fake(market({ free = 2, db = { keepFree = 2 } }))
    ns = Load()
    w.ScanAll(ns)
    eq(#ns.Shown(), 0, "no slot left above the two kept free")
end)

test("a commodity takes two clicks: the price, then the purchase", function()
    local w = Fake(market())
    local ns = Load()
    w.ScanAll(ns)
    local ore = find(ns, ORE)
    ns.Click(ore)
    eq(w.calls[#w.calls], "start " .. ORE .. " 40")
    eq(ns.buy.phase, "quote")
    w.Fire("COMMODITY_PRICE_UPDATED", 5, 200)
    eq(ns.buy.phase, "ready")
    local spec = ns.RowButton(ore)
    assert(spec.primary and spec.on, "the row button buys now")
    ns.Click(ore)
    eq(w.calls[#w.calls], "buy " .. ORE .. " 40")
    w.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(ore.state, "bought")
    eq(#ns.db.history, 1)
    eq(ns.db.history[1].paid, 200)
    eq(ns.db.history[1].value, 400)
    eq(ns.Owed()[ORE], 40)
end)

test("a price that came back dearer than the vendor pays is never bought", function()
    local w = Fake(market())
    local ns = Load()
    w.ScanAll(ns)
    local ore = find(ns, ORE)
    ns.Click(ore)
    w.Fire("COMMODITY_PRICE_UPDATED", 10, 400)
    eq(ore.state, "lose")
    eq(w.calls[#w.calls], "cancel")
    ns.Click(ore)
    for _, c in ipairs(w.calls) do assert(not c:find("^buy"), "bought at a loss: " .. c) end
end)

test("an item lot is bought out with one click", function()
    local w = Fake(market())
    local ns = Load()
    w.ScanAll(ns)
    local belt = find(ns, BELT)
    ns.Click(ns.Top())
    eq(w.calls[#w.calls], "bid 901 4800")
    w.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 901)
    eq(belt.state, "bought")
    eq(ns.Top().id, FANG, "the big button goes on with the next line")
end)

test("a bought line goes under the open ones and leaves when the next scan starts", function()
    local w = Fake(market({ db = { minGain = 0 } }))
    local ns = Load()
    w.ScanAll(ns)
    local belt = find(ns, BELT)
    ns.Click(ns.Top())
    w.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 901)
    eq(belt.state, "bought")
    local shown = ns.Shown()
    eq(shown[1].id, FANG, "the open lines come first")
    eq(shown[#shown], belt, "the bought belt is last")
    ns.DropDone()
    for _, line in ipairs(ns.lines) do
        eq(line ~= belt, true, "a new scan clears the bought line; it is in the history")
    end
    eq(#ns.db.history, 1)
end)

test("a line without the gold for it buys nothing", function()
    local w = Fake(market())
    local ns = Load()
    w.ScanAll(ns)
    w.money = 100
    ns.Click(find(ns, BELT))
    eq(ns.buy.err, "ERR_ROOM")
    eq(#w.calls, 0)
end)

test("a buy click in the middle of a scan buys at once; the scan waits and goes on after", function()
    local w = Fake(market({ db = { minGain = 0 } }))
    local ns = Load()
    w.ScanAll(ns)
    w.now = w.now + ns.INTERVAL + 1
    ns.Tick()
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    eq(ns.scan.phase, "detail")
    local sent = #w.searches
    -- the player clicks the belt of the last scan while the scan reads lots
    local belt
    for _, line in ipairs(ns.lines) do if line.id == BELT then belt = line end end
    ns.Click(belt)
    eq(w.calls[#w.calls], "bid 901 4800", "bought at once")
    w.AnswerSearches()
    w.RunTimers()
    eq(#w.searches, sent, "no new search while the purchase runs")
    eq(ns.scan.held, "buy")
    w.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 901)
    eq(belt.state, "bought")
    w.now = w.now + ns.HOLD + 1
    w.RunTimers()
    w.AnswerSearches()
    w.RunTimers()
    assert(#w.searches > sent, "the scan goes on")
    eq(ns.scan.phase, "idle")
end)

test("each search shows its finds at once, while the scan still reads the rest", function()
    local w = Fake(market({ db = { minGain = 0 } }))
    local ns = Load()
    w.Fire("AUCTION_HOUSE_SHOW")
    assert(ns.Scan(true))
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    eq(ns.scan.phase, "detail")
    eq(#ns.Shown(), 0)
    -- the first answer: the best candidate (the belt) shows before the scan ends
    local key = w.searches[1]
    if w.commodity[key.itemID] then w.Fire("COMMODITY_SEARCH_RESULTS_UPDATED", key.itemID)
    else w.Fire("ITEM_SEARCH_RESULTS_UPDATED", key) end
    eq(ns.scan.phase, "detail", "still reading")
    local shown = ns.Shown()
    eq(#shown, 1)
    eq(shown[1].id, key.itemID)
    -- it can be bought at once
    ns.Click(shown[1])
    assert(ns.Busy(), "the purchase started")
    w.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", shown[1].auction)
    w.now = w.now + ns.HOLD + 1
    w.RunTimers()
    -- the rest of the scan: the belt stays bought, the others join
    for _ = 1, 20 do
        local k = w.searches[#w.searches]
        if ns.scan.phase ~= "detail" then break end
        if w.commodity[k.itemID] then w.Fire("COMMODITY_SEARCH_RESULTS_UPDATED", k.itemID)
        else w.Fire("ITEM_SEARCH_RESULTS_UPDATED", k) end
        w.RunTimers()
    end
    eq(ns.scan.phase, "idle")
    assert(find(ns, ORE) and find(ns, FANG), "the commodities joined")
    -- a line the next scan does not find again leaves the list when that scan ends
    w.lots[BELT] = nil
    w.now = w.now + ns.INTERVAL + 1
    w.ScanAll(ns)
    eq(find(ns, BELT), nil)
end)

test("clicks during a purchase queue lines; the big button buys them in order", function()
    local w = Fake(market({ db = { minGain = 0 } }))
    local ns = Load()
    w.ScanAll(ns)
    local ore, belt, fang = find(ns, ORE), find(ns, BELT), find(ns, FANG)
    ns.Click(ore)
    eq(ns.buy.phase, "quote")
    ns.Click(belt)
    ns.Click(fang)
    eq(ns.QueuePos(belt), 1)
    eq(ns.QueuePos(fang), 2)
    eq(ns.RowButton(fang).text, ns.L.QUEUED:format(2))
    assert(ns.RowButton(fang).on, "a queued line can be clicked out of the queue")
    eq(#w.calls, 1, "a queued click buys nothing by itself")
    ns.Click(fang)
    eq(ns.QueuePos(fang), nil, "a second click takes it out")
    ns.Click(fang)
    w.Fire("COMMODITY_PRICE_UPDATED", 5, 200)
    ns.Click(ns.Top())
    eq(w.calls[#w.calls], "buy " .. ORE .. " 40")
    w.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(ns.Top(), belt, "the first queued line comes next")
    ns.Click(ns.Top())
    eq(w.calls[#w.calls], "bid 901 4800")
    w.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 901)
    eq(ns.Top(), fang)
    eq(ns.QueuePos(belt), nil)
    w.Fire("AUCTION_HOUSE_CLOSED")
    eq(#ns.queue, 0, "closing the auction house empties the queue")
end)

test("a purchase confirmed after the wait gave up is still in the history", function()
    local w = Fake(market({ db = { minGain = 0 } }))
    local ns = Load()
    w.ScanAll(ns)
    local belt, ore = find(ns, BELT), find(ns, ORE)
    ns.Click(belt)
    w.RunTimers() -- no answer in time
    eq(ns.buy.err, "ERR_NO_ANSWER")
    w.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 901)
    eq(belt.state, "bought")
    eq(#ns.db.history, 1)
    ns.Click(ore)
    w.Fire("COMMODITY_PRICE_UPDATED", 5, 200)
    ns.Click(ore)
    w.RunTimers()
    eq(ns.buy.phase, "idle")
    w.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(ore.state, "bought")
    eq(#ns.db.history, 2)
    eq(ns.db.history[1].paid, 200)
    w.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 901)
    eq(#ns.db.history, 2, "one confirmation, one entry")
end)

test("a click while the auction house is still busy queues the line and says to click again", function()
    local w = Fake(market({ db = { minGain = 0 } }))
    local ns = Load()
    w.ScanAll(ns)
    local belt = find(ns, BELT)
    w.throttled = true
    ns.Click(belt)
    eq(ns.buy.err, "ERR_WAIT")
    eq(ns.QueuePos(belt), 1)
    eq(#w.calls, 0)
    w.throttled = false
    ns.Click(ns.Top())
    eq(w.calls[#w.calls], "bid 901 4800")
end)

test("a queue nobody clicks on and a price nobody confirms never hold the scan for good", function()
    local w = Fake(market({ db = { minGain = 0 } }))
    local ns = Load()
    w.ScanAll(ns)
    local belt = find(ns, BELT)
    w.throttled = true
    ns.Click(belt)
    w.throttled = false
    eq(ns.QueuePos(belt), 1)
    eq(ns.Holding(), true, "a fresh click holds the scan")
    w.now = w.now + ns.QUEUE_HOLD + 1
    eq(ns.Holding(), false, "the queued line no longer stops the scan")
    -- a commodity's price shown and never confirmed
    local ore = find(ns, ORE)
    ns.queue = {}
    ns.Click(ore)
    w.Fire("COMMODITY_PRICE_UPDATED", 5, 200)
    eq(ns.buy.phase, "ready")
    w.now = w.now + ns.READY_WAIT + 1
    w.RunTimers()
    eq(ns.buy.phase, "idle", "the price is let go")
    eq(w.calls[#w.calls], "cancel", "and the game's purchase is cancelled")
    eq(ns.Holding(), false)
end)

test("Stop scan ends a running scan; the deals found so far stay", function()
    local w = Fake(market({ db = { minGain = 0 } }))
    local ns = Load()
    w.ScanAll(ns)
    local n = #ns.lines
    w.now = w.now + ns.INTERVAL + 1
    ns.Tick()
    eq(ns.Scanning(), true)
    eq(ns.CancelScan(), true)
    eq(ns.Scanning(), false)
    eq(#ns.lines, n, "the lines stay")
    ns.Tick()
    eq(ns.Scanning(), false, "no new scan at once")
    eq(ns.CancelScan(), false, "nothing to stop")
end)

test("the scan waits while the player searches the auction house", function()
    local w = Fake(market())
    local ns = Load()
    w.Fire("AUCTION_HOUSE_SHOW")
    ns.OthersQuery()
    eq(ns.Scan(), false)
    w.now = w.now + ns.QUIET + 1
    eq(ns.Scan(), true)
    -- the player's query in the middle of ours stops ours
    ns.OthersQuery()
    eq(ns.Scanning(), false)
end)

test("the game's own call for more pages of our browse never ends the scan", function()
    local w = Fake(market())
    local ns = Load()
    w.Fire("AUCTION_HOUSE_SHOW")
    eq(ns.Scan(), true)
    -- the auction window shows our browse and asks for its next page by itself
    ns.OthersQuery(true)
    eq(ns.Scanning(), true)
    eq(ns.scan.quietUntil < w.now + 1, true, "no wait of its own")
    -- with nothing running it is a query like any other
    ns.StopScan()
    ns.OthersQuery(true)
    eq(ns.Scan(), false)
end)

test("the picked interval: from 5 seconds to 5 minutes, fewer lots per scan when short", function()
    local w = Fake(market({ db = { interval = 5 } }))
    local ns = Load()
    w.ScanAll(ns)
    eq(#w.queries, 1)
    w.now = w.now + 4
    ns.Tick()
    eq(#w.queries, 1)
    w.now = w.now + 2
    ns.Tick()
    eq(#w.queries, 2, "the next scan 5 seconds after the last ended")
    assert(ns.DetailMax(5) < ns.DETAIL_MAX, "a short interval reads fewer lots")
    eq(ns.DetailMax(60), ns.DETAIL_MAX)
    eq(ns.DetailMax(300), ns.DETAIL_MAX)
    for _, i in ipairs(ns.INTERVALS) do
        assert(ns.DetailMax(i) * 60 / i <= ns.SEARCHES_PER_MIN or ns.DetailMax(i) == ns.DETAIL_MIN, "too many searches at " .. i)
    end
    ns.SetPref("interval", 7)
    eq(ns.Interval(), ns.INTERVAL, "a value not in the list is a minute")
    ns.SetPref("interval", 300)
    eq(ns.Interval(), 300)
end)

test("the scan runs again every minute, and not with the switch off", function()
    local w = Fake(market())
    local ns = Load()
    w.ScanAll(ns)
    eq(#w.queries, 1)
    w.now = w.now + ns.INTERVAL - 5
    ns.Tick()
    eq(#w.queries, 1)
    w.now = w.now + 10
    ns.Tick()
    eq(#w.queries, 2)
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    w.AnswerSearches()
    ns.SetPref("scan", false)
    w.now = w.now + 3 * ns.INTERVAL
    ns.Tick()
    eq(#w.queries, 2)
end)

test("the next scan clears a bought line; the purchase stays in the history", function()
    local w = Fake(market())
    local ns = Load()
    w.ScanAll(ns)
    ns.Click(find(ns, BELT))
    w.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 901)
    w.searches = {}
    w.now = w.now + ns.INTERVAL + 1
    ns.Tick()
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    w.AnswerSearches()
    for _, line in ipairs(ns.lines) do eq(line.state, nil, "no bought line is left") end
    eq(#ns.db.history, 1)
end)

-- A letter of the auction house: what was paid for one item (taken from DustFlip).
local function letters(list)
    GetInboxText = function() end
    GetInboxInvoiceInfo = function(i) local m = list[i]; if m then return m.kind or "buyer", "x", "seller", m.bid or 0, m.paid end end
    GetInboxItem = function(i) local m = list[i]; if m then return "x", m.id, nil, m.n or 1 end end
    GetInboxItemLink = function() return nil end
end

-- n units of id come out of an auction letter into the bags: the first slots that hold them stand
-- for the goods, empty until the letter was taken.
local function arrive(ns, id, n, letter)
    local slots, left = {}, n
    for _, e in ipairs(W.bags) do
        if e[1] == id and left > 0 and e[2] > 0 then slots[#slots + 1] = { e, e[2] }; left = left - e[2]; e[2] = 0 end
    end
    eq(left, 0, "the goods are whole stacks")
    W.bags[#W.bags + 1] = { 6948, 1 }
    letter = letter or {}
    GetInboxHeaderInfo = function() return nil, nil, "Auction House", letter.subject or "", 0, 0, 29, 1, false, false, false, letter.reply end
    GetInboxInvoiceInfo = function() return letter.kind or (not letter.subject and "buyer" or nil) end
    GetInboxItem = function(_, i) if i == 1 then return "x", id, nil, n end end
    ns.MailArrive(1, 1)
    for _, e in ipairs(slots) do e[1][2] = e[2] end
    W.Fire("BAG_UPDATE_DELAYED")
end

test("goods still in the mail or used up never make it offer the player's own (#1417)", function()
    local own = { ORE, 15 }
    local w = Fake(market({ bags = { own } }))
    local ns = Load()
    W.Fire("PLAYER_LOGIN")
    ns.Log(ORE, 20, 80, 200)
    eq(#ns.ToSell(), 0, "the 20 bought are still in the mailbox")
    -- looted ore is the player's own too
    w.bags[2] = { ORE, 5 }
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.ToSell(), 0, "a gain without a letter is not ours")
    -- 15 of them come (the first stack stands for them): no more than that is offered
    w.bags[3] = { ORE, 20 }
    arrive(ns, ORE, 15)
    local list = ns.ToSell()
    eq(#list, 1); eq(list[1].n, 15, "as many as came, not the 20 beside them")
    -- used at the forge: no longer owed, and the rest of the bags is the player's
    for _, e in ipairs(w.bags) do if e[1] == ORE then e[2] = 0 end end
    W.Fire("BAG_UPDATE_DELAYED")
    eq(ns.Owed()[ORE], 5, "15 were used, 5 never came")
    own[2] = 15
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.ToSell(), 0)
end)

test("the letter is told by its invoice or its subject; an expired auction brings the player's own", function()
    local function run(letter)
        local w = Fake(market({ bags = { { ORE, 20 } } }))
        AUCTION_WON_MAIL_SUBJECT = "Auction won: %s"
        local ns = Load()
        ns.Log(ORE, 20, 80, 200)
        issecretvalue = letter and letter.secret and function(v) return v == letter.subject end or nil
        arrive(ns, ORE, 20, letter)
        issecretvalue = nil
        AUCTION_WON_MAIL_SUBJECT = nil
        return #ns.ToSell()
    end
    eq(run(), 1, "the invoice")
    eq(run({ subject = "Auction won: Copper Ore (20)" }), 1, "the subject alone")
    eq(run({ subject = "Auction expired: Copper Ore (20)" }), 0)
    eq(run({ subject = "Copper Ore", kind = "seller" }), 0)
    eq(run({ subject = "Auction won: Copper Ore (20)", reply = true }), 0, "a player wrote that")
    eq(run({ subject = "Auction won: Copper Ore (20)", secret = true }), 0, "a hidden subject tells nothing")
end)

test("a letter emptied in one call counts every stack of it", function()
    local w = Fake(market({ bags = { { 6948, 1 }, { ORE, 0 }, { ORE, 0 } } }))
    local hooks = {}
    TakeInboxItem, AutoLootMailItem = function() end, function() end
    hooksecurefunc = function(name, fn) hooks[name] = fn end
    local ns = Load()
    W.Fire("PLAYER_LOGIN")
    ns.Log(ORE, 40, 160, 400)
    letters({})
    GetInboxHeaderInfo = nil
    GetInboxInvoiceInfo = function() return "buyer" end
    GetInboxItem = function(_, i) if i <= 2 then return "x", ORE, nil, 20 end end
    hooks.AutoLootMailItem(1)
    w.bags[2][2] = 20
    W.Fire("BAG_UPDATE_DELAYED")
    w.bags[3][2] = 20
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.ToSell(), 2)
    TakeInboxItem, AutoLootMailItem = nil, nil
end)

test("a reload between the mailbox and the vendor keeps what came; a loss meanwhile counts", function()
    Fake(market({ bags = { { ORE, 20 }, { ORE, 15 } } }))
    local ns = Load()
    W.Fire("PLAYER_LOGIN")
    ns.Log(ORE, 20, 80, 200)
    arrive(ns, ORE, 20)
    local bags = W.bags
    Fake(market({ bags = bags, db = GulliVendorFlipDB }))
    ns = Load()
    W.Fire("PLAYER_LOGIN")
    local list = ns.ToSell()
    eq(#list, 1); eq(list[1].n, 20)
    -- the bags are not loaded: nothing is lost
    W.bags = {}
    W.Fire("BAG_UPDATE_DELAYED")
    W.bags = bags
    eq(#ns.ToSell(), 1)
    -- mailed to another character while the module was off
    bags[1][2] = 0
    Fake(market({ bags = bags, db = GulliVendorFlipDB }))
    ns = Load()
    W.Fire("PLAYER_LOGIN")
    eq(#ns.ToSell(), 0, "the 15 are the player's own")
    eq(ns.Owed()[ORE], nil)
end)

test("a sale is counted once, also when the bags tell of it before the next step", function()
    local w = Fake(market({ bags = { { ORE, 20 }, { ORE, 20 }, { ORE, 20 } } }))
    local ns = Load()
    W.Fire("PLAYER_LOGIN")
    ns.Log(ORE, 60, 240, 600)
    arrive(ns, ORE, 40)
    w.Fire("MERCHANT_SHOW")
    ns.Sell()
    W.Fire("BAG_UPDATE_DELAYED")
    W.Fire("BAG_UPDATE_DELAYED")
    for _ = 1, 3 do w.RunTimers() end
    eq(#w.used, 2, "20 are still in the mail, the third stack is the player's")
    eq(ns.Owed()[ORE], 20); eq(ns.db.history[1].sold, 40)
end)

test("a purchase that never came stops being owed after its letter is gone", function()
    local key = "Player-1-0000000A"
    local old = { at = 100000 - 32 * 86400, id = ORE, n = 20, paid = 80, value = 200, sold = 0, who = key }
    local new = { at = 99000, id = FANG, n = 3, paid = 80, value = 200, sold = 1, who = key }
    Fake(market({ db = { history = { new, old }, owed = { [key] = { [ORE] = 20, [FANG] = 5 } },
                         came = { [key] = { [FANG] = { have = 1, seen = 1 }, [BELT] = "x", [ROCK] = { have = -1, seen = 0 } }, x = 5 } } }))
    local ns = Load()
    eq(ns.db.came.x, nil); eq(ns.db.came[key][BELT], nil); eq(ns.db.came[key][ROCK], nil)
    W.Fire("PLAYER_LOGIN")
    eq(ns.CharKey(), key)
    eq(ns.Owed()[ORE], nil); eq(ns.Owed()[FANG], 3)
end)

test("only what was bought here is sold at a vendor, and only with the switch or a click", function()
    local w = Fake(market({ bags = { { ORE, 20 }, { ORE, 20 }, { ORE, 15 }, { FANG, 3 }, { ROCK, 5 } } }))
    local ns = Load()
    w.ScanAll(ns)
    ns.Log(ORE, 40, 180, 400)
    ns.Log(FANG, 3, 225, 690)
    arrive(ns, ORE, 40)
    arrive(ns, FANG, 3)
    GulliToolkit = { IsProtected = function(id) return id == FANG end }
    w.Fire("MERCHANT_SHOW")
    eq(#w.used, 0, "with the switch off a notice asks first")
    ns.Sell()
    eq(#w.used, 2, "two stacks of 20 ore; the third stack is the player's, the fangs are protected")
    for _, u in ipairs(w.used) do eq(u.id, ORE) end
    eq(ns.Owed()[ORE], 40, "counted once the slots are empty")
    w.RunTimers()
    eq(ns.Owed()[ORE], nil)
    eq(ns.db.history[2].sold, 40)
    GulliToolkit = nil
end)

test("a sale the server drops is tried again and counted only once it went", function()
    local w = Fake(market({ bags = { { ORE, 20 }, { ORE, 20 } } }))
    local ns = Load()
    w.ScanAll(ns)
    ns.Log(ORE, 40, 180, 400)
    arrive(ns, ORE, 40)
    w.Fire("MERCHANT_SHOW")
    local use, drop = C_Container.UseContainerItem, true
    C_Container.UseContainerItem = function(b, s)
        if s == 2 and drop then drop = false; return end
        use(b, s)
    end
    ns.Sell()
    w.RunTimers()
    eq(ns.Owed()[ORE], 20, "the dropped stack is still owed")
    for _ = 1, 3 do w.RunTimers() end
    eq(ns.Owed()[ORE], nil, "sold on the second try")
    eq(#w.used, 2)
    eq(#W.timers, 0, "the sale ended")
end)

test("the sell switch sells at once; a kept line is not sold", function()
    local w = Fake(market({ bags = { { ORE, 20 }, { BELT, 1 } }, db = { sell = true } }))
    local ns = Load()
    ns.Log(ORE, 20, 80, 200)
    ns.Log(BELT, 1, 4800, 11200)
    arrive(ns, ORE, 20)
    arrive(ns, BELT, 1)
    ns.Keep(ns.db.history[1])
    w.Fire("MERCHANT_SHOW")
    eq(#w.used, 1)
    eq(w.used[1].id, ORE)
    local _, sum = ns.History("all")
    eq(sum.profit, 120, "the kept belt is out of the totals")
end)

test("a paused module neither scans nor opens", function()
    local w = Fake(market())
    GulliToolkit = { Register = function(o) W.reg = o end }
    local ns = Load()
    GulliToolkit = nil
    W.reg.pause(true)
    w.Fire("AUCTION_HOUSE_SHOW")
    eq(ns.atAH, nil)
    eq(ns.Scan(true), false)
    W.reg.pause(false)
end)

test("at the auction house its tab opens beside it, unless the switch is off", function()
    local w = Fake(market())
    local ns = Load()
    w.Fire("AUCTION_HOUSE_SHOW")
    eq((ns.Skin.SideIs("VendorFlip")), true)
    w.Fire("AUCTION_HOUSE_CLOSED")
    eq((ns.Skin.SideIs("VendorFlip")), false)
    -- walking away: the client may send only the interaction manager's hide
    w.Fire("AUCTION_HOUSE_SHOW")
    eq((ns.Skin.SideIs("VendorFlip")), true)
    w.Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 5) -- a vendor: not this place
    eq((ns.Skin.SideIs("VendorFlip")), true)
    w.Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 21)
    eq((ns.Skin.SideIs("VendorFlip")), false, "walking away closes it")
    eq(ns.atAH, false)
    w = Fake(market({ db = { auto = false } }))
    ns = Load()
    w.Fire("AUCTION_HOUSE_SHOW")
    eq((ns.Skin.SideIs("VendorFlip")), false)
end)

test("a wait for the auction house's throttle is no purchase; only a long wait is named", function()
    local w = Fake(market({ db = { minGain = 0 } }))
    local ns = Load()
    w.ScanAll(ns)
    w.now = w.now + ns.INTERVAL + 1
    ns.Tick()
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    eq(ns.scan.phase, "detail")
    w.throttled = true
    w.AnswerSearches()
    w.RunTimers()
    eq(ns.scan.held, "gate", "waits for the throttle, not for a purchase")
    local text = ns.ScanLine()
    assert(text ~= ns.L.SCAN_HELD and text ~= ns.L.SCAN_GATE, "a short wait shows the progress: " .. text)
    w.now = w.now + ns.GATE_SHOW + 1
    eq(ns.ScanLine(), ns.L.SCAN_GATE, "a long wait is named")
    w.throttled = false
    w.RunTimers()
    assert(ns.scan.held ~= "gate", "goes on once the auction house is ready")
end)

test("the window builds and every tab draws", function()
    local w = Fake(market({ bags = { { ORE, 20 } } }))
    local ns = Load()
    w.ScanAll(ns)
    local f = ns.Window()
    f:Show()
    ns.Refresh()
    for i = 1, 3 do ns.ShowTab(i); ns.Refresh() end
    ns.ShowTab(1)
    local text = ns.ScanLine()
    assert(text:find("1:00") or text:find("0:5"), "next scan countdown: " .. text)
end)

test("money fields: gold, silver and copper each step by one coin and take a typed number", function()
    Fake({})
    local ns = Load()
    local S = ns.Skin
    assert(select(1, S.MoneyParts(123456)) == 12 and select(2, S.MoneyParts(123456)) == 34
           and select(3, S.MoneyParts(123456)) == 56, "parts")
    assert(S.MoneyJoin(1, 150, 7) == 19907, "silver over 99 is kept to 99")
    local v = 1
    local m = S.MoneyStepper(W.stub(), function() return v end, function(x) v = x end, ns.MIN_GAIN, ns.MAX_MONEY)
    local g, s, c = m.fields[1], m.fields[2], m.fields[3]
    c.minus:GetScript("OnClick")(c.minus)
    assert(v == 1, "the least gain goes no lower than one copper: " .. v)
    c.plus:GetScript("OnClick")(c.plus)
    assert(v == 2, "copper +1: " .. v)
    s.plus:GetScript("OnClick")(s.plus)
    g.plus:GetScript("OnClick")(g.plus)
    assert(v == 10102, "silver and gold +1: " .. v)
    s.box:SetText("45")
    s.box:GetScript("OnEnterPressed")(s.box)
    assert(v == 14502, "typed silver: " .. v)
    g.box:SetText("")
    g.box:GetScript("OnEditFocusLost")(g.box)
    assert(v == 4502, "an empty gold box is no gold: " .. v)
    assert(g.box:GetText() == "0" and s.box:GetText() == "45" and c.box:GetText() == "2", "the boxes show the amount")
    -- Escape keeps the amount, the next focus lost saves again
    s.box:SetText("77")
    s.box:GetScript("OnEscapePressed")(s.box)
    s.box:GetScript("OnEditFocusLost")(s.box)
    if v ~= 4502 then error("Escape saved what was typed: " .. v) end
    assert(s.box:GetText() == "45", "the box shows the kept amount")
    s.box:GetScript("OnEnterPressed")(s.box)
    assert(v == 4502, "Enter after Escape: " .. v)
    s.box:SetText("46")
    s.box:GetScript("OnEditFocusLost")(s.box)
    assert(v == 4602, "a later edit is saved: " .. v)
end)

test("a least gain of one copper shows the smallest lines", function()
    local w = Fake(market({ db = { minGain = 1 } }))
    local ns = Load()
    w.ScanAll(ns)
    local all = Fake(market({ db = { minGain = 0 } }))
    local ns0 = Load()
    all.ScanAll(ns0)
    assert(#ns.Shown() == #ns0.Shown(), "every line gains at least a copper")
end)

test("Scan now on the deals page starts a scan at once", function()
    local w = Fake(market({ db = { scan = false } }))
    local ns = Load()
    w.Fire("AUCTION_HOUSE_SHOW")
    ns.Window():Show()
    ns.Refresh()
    assert(ns.scan.phase == "idle", "no scan while scanning is off")
    assert(ns.Scan(true), "the button's call starts a scan")
    assert(ns.scan.phase == "browse", "browsing")
end)

test("the filters: gear only, goods only, by quality", function()
    local function ids(db)
        db.minGain = 0
        local w = Fake(market({ db = db }))
        local ns = Load()
        w.ScanAll(ns)
        local out = {}
        for _, line in ipairs(ns.Shown()) do out[#out + 1] = line.id end
        table.sort(out)
        return table.concat(out, ","), w
    end
    eq(ids({ goods = false }), tostring(BELT), "gear only")
    eq(ids({ gear = false }), ORE .. "," .. FANG, "goods only")
    eq(ids({ gq2 = false }), ORE .. "," .. FANG, "no green gear")
    eq(ids({ oq2 = false }), ORE .. "," .. FANG .. "," .. BELT, "the ticks of goods leave gear alone")
    eq(ids({ oq0 = false, oq1 = false }), tostring(BELT), "no grey or white goods")
    eq(ids({ q0 = false, q1 = false }), tostring(BELT), "an older save: one row for both kinds")
    local got, w = ids({ gear = false, goods = false })
    eq(got, "", "nothing wanted")
    eq(#w.searches, 0, "an item left out is never searched")
end)

test("a filter changed after the scan hides its lines at once", function()
    local w = Fake(market({ db = { minGain = 0 } }))
    local ns = Load()
    w.ScanAll(ns)
    eq(#ns.Shown(), 3)
    ns.SetPref("gear", false)
    eq(#ns.Shown(), 2)
    ns.SetPref("gear", true)
    eq(#ns.Shown(), 3)
end)

test("settings of an older version move over", function()
    local w = Fake(market({ db = { minGain = 0, q2 = false, q4 = false, full = true, maxPrice = 100, minPct = 50 } }))
    local ns = Load()
    eq(ns.db.gq2, false); eq(ns.db.oq2, false); eq(ns.db.gq4, false); eq(ns.db.gq1, true)
    eq(ns.db.q2, nil); eq(ns.db.full, nil); eq(ns.db.maxPrice, nil); eq(ns.db.minPct, nil)
    eq(ns.db.soundAt, 10000, "the sound keeps its old 1 gold until the player sets another")
    eq(ns.Wanted(5, 4, { gq4 = false }), false, "legendary counts as purple")
    eq(ns.Wanted(5, 7, { gq4 = false }), true, "the gear ticks are not for goods")
end)

test("a big market is looked at a part per frame, loads few items and redraws once per burst", function()
    local browse = {}
    for k = 1, 2000 do browse[#browse + 1] = { 100000 + k, k } end -- items the client does not know yet
    browse[#browse + 1] = { BELT, 4800 }
    local w = Fake(market({ browse = browse, db = { minGain = 0 } }))
    local ns = Load()
    local draws = 0
    local real = ns.Refresh
    ns.Refresh = function() draws = draws + 1; return real() end
    w.Fire("AUCTION_HOUSE_SHOW")
    assert(ns.Scan(true))
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    eq(ns.scan.phase, "sift", "not all in one frame")
    eq(ns.scan.sifted, ns.SIFT_STEP)
    local frames = 1
    while ns.scan.phase == "sift" do w.RunTimers(); frames = frames + 1 end
    assert(frames >= 2001 / ns.SIFT_STEP, "frames: " .. frames)
    eq(w.loads, ns.LOAD_MAX, "the client is asked for at most LOAD_MAX items")
    eq(ns.scan.phase, "detail")
    w.AnswerSearches()
    eq(find(ns, BELT) ~= nil, true, "the known deal past the unknown ones is found")
    draws = 0
    for _ = 1, 500 do w.Fire("GET_ITEM_INFO_RECEIVED", 1) end
    eq(draws, 0, "no redraw per item")
    w.RunTimers()
    eq(draws, 1, "one redraw for the burst")
end)

test("random markets: nothing is offered at a loss or past the limits", function()
    math.randomseed(20261119)
    local offered = 0
    for round = 1, 200 do
        local items, browse, commodity, lots = {}, {}, {}, {}
        for k = 1, 6 do
            local id = 1000 + k
            local sell = math.random(1, 3000)
            items[id] = { "Item " .. k, math.random(0, 4), sell, math.random(1, 20), math.random() < 0.4 and 4 or 7 }
            if math.random() < 0.5 then
                local l = {}
                for _ = 1, math.random(1, 4) do l[#l + 1] = { math.random(1, 4000), math.random(1, 30), math.random() < 0.2 and 1 or 0 } end
                table.sort(l, function(a, b) return a[1] < b[1] end)
                commodity[id] = l
                browse[#browse + 1] = { id, l[1][1] }
            else
                local l = {}
                for j = 1, math.random(1, 3) do l[#l + 1] = { round * 100 + k * 10 + j, 1, math.random(1, 4000), math.random() < 0.2 } end
                lots[id] = l
                browse[#browse + 1] = { id, l[1][3] }
            end
        end
        local money, free = math.random(0, 50000), math.random(0, 6)
        local w = Fake({ items = items, browse = browse, commodity = commodity, lots = lots, money = money, free = free,
                         db = { minGain = 0, reserve = math.random(0, 3) * 1000, keepFree = math.random(0, 2),
                                gear = math.random() < 0.8, goods = math.random() < 0.8,
                                oq0 = math.random() < 0.8, gq2 = math.random() < 0.8, oq1 = math.random() < 0.8 } })
        local ns = Load()
        w.ScanAll(ns)
        for _, line in ipairs(ns.Shown()) do
            offered = offered + 1
            assert(line.cost < line.value, "a line at a loss")
            assert(line.cost <= money - ns.db.reserve, "a line past the reserve")
            assert(line.slots <= free - ns.db.keepFree, "a line past the free slots")
            local it = items[line.id]
            assert(ns.Wanted(it[2], it[5], ns.db), "a line the filters leave out")
            if line.kind == "i" then
                for _, l in ipairs(lots[line.id]) do if l[1] == line.auction then assert(not l[4], "an own lot") end end
            end
        end
    end
    assert(offered > 50, "the rounds offered too little: " .. offered)
end)

-- ---------- own prices ----------

test("a price a day: a new day moves the old price into the history, at most 14 days", function()
    Fake({})
    local ns = Load()
    local m = ns.NewMarket()
    ns.NotePrice(m, 1, 500, 3, 100)
    ns.NotePrice(m, 1, 450, 7, 100)
    eq(ns.PriceOf(m, 1, 100), 450, "the same day: the market as it is now")
    eq(ns.QuantityOf(m, 1), 7)
    eq(#ns.PriceDays(m, 1), 1)
    ns.NotePrice(m, 1, 600, 1, 101)
    local price, age = ns.PriceOf(m, 1, 103)
    eq(price, 600)
    eq(age, 2, "last seen two days ago")
    eq(table.concat(ns.PriceDays(m, 1), ","), "600,450")
    for day = 102, 130 do ns.NotePrice(m, 1, day, 1, day) end
    eq(#ns.PriceDays(m, 1), ns.PRICE_DAYS)
    eq(ns.PriceDays(m, 1)[1], 130)
    eq(m.n, 1)
    eq(ns.PriceOf(m, 2, 100), nil, "never seen")
    ns.NotePrice(m, 3, 0, 1, 100)
    eq(ns.PriceOf(m, 3, 100), nil, "a lot without a buyout is no price")
end)

test("the usual price is the median of the days; old items leave the list", function()
    Fake({})
    local ns = Load()
    local m = ns.NewMarket()
    for i, p in ipairs({ 100, 110, 5, 120, 900 }) do ns.NotePrice(m, 1, p, 1, 200 + i) end
    eq(ns.NormalOf(m, 1), 110, "one cheap and one dear day do not move it")
    ns.NotePrice(m, 2, 50, 1, 100)
    eq(ns.PrunePrices(m, 205 + ns.PRICE_DROP), 1, "item 2 was last seen long ago")
    eq(ns.PriceOf(m, 2, 300), nil)
    eq(m.n, 1)
    assert(ns.PriceOf(m, 1, 300))
end)

test("a scan notes the price of everything it saw; the cheapest key of an item wins", function()
    local w = Fake(market({ db = { minGain = 0 },
        browse = { { ORE, 4, 140 }, { BELT, 4800 }, { BELT, 3900 }, { BELT, 9000 }, { ROCK, 8, 50 } } }))
    local ns = Load()
    eq(GulliAuction.Ready(), false, "no prices before the first scan")
    w.ScanAll(ns)
    local price, age = GulliAuction.Price(ORE)
    eq(price, 4)
    eq(age, 0)
    eq(GulliAuction.Price(BELT), 3900, "three keys of the belt: its lowest")
    eq(GulliAuction.Price(ROCK), 8, "no deal, but a price")
    eq(GulliAuction.Price(FANG), nil, "not on sale")
    eq(GulliAuction.Ready(), true)
    eq(ns.QuantityOf(ns.Market(), ORE), 140)
    eq(ns.MarketKey(), "Realm|Alliance")
    assert(GulliVendorFlipDB.markets["Realm|Alliance"].items[ORE], "saved per realm and faction")
    eq(GulliAuction.Normal(ORE), 4)
end)

test("a goblin auction house keeps its own prices; materials count at the faction's", function()
    local w = Fake(market({ auctioneer = "Neutral", db = { minGain = 0 }, browse = { { ORE, 9, 10 } } }))
    local ns = Load()
    w.ScanAll(ns)
    eq(ns.neutral, true, "the goblin auctioneer")
    eq(ns.MarketKey(), "Realm|Neutral")
    eq(ns.MarketKey(true), "Realm|Alliance")
    assert(GulliVendorFlipDB.markets["Realm|Neutral"].items[ORE], "noted in the goblin market")
    local home = GulliVendorFlipDB.markets["Realm|Alliance"]
    assert(not (home and home.items[ORE]), "the faction's prices are left alone")
    eq(ns.MatPrice(ORE), 9, "no faction price yet: the goblin one")
    ns.NotePrice(ns.Market(true), ORE, 4, 100, ns.Today())
    eq(ns.MatPrice(ORE), 4, "the faction's price, where the materials are sold")
    ns.AuctionClosed()
    eq(ns.MarketKey(), "Realm|Alliance", "away from it: the faction's market again")
end)

test("the goblin auction house is told by its place when nobody is talked to", function()
    Fake(market({ subzone = "Booty Bay" }))
    local ns = Load()
    local old = C_Map
    C_Map = { GetAreaInfo = function(id) return id == 35 and "Booty Bay" or "Elsewhere" end }
    eq(ns.NeutralHouse(), true)
    GetSubZoneText = function() return "Ironforge" end
    eq(ns.NeutralHouse(), false)
    C_Map = old
end)

test("a page that does not come is asked for again before the browse gives up", function()
    local w = Fake(market({ partial = true, db = { minGain = 0 } }))
    local ns = Load()
    w.Fire("AUCTION_HOUSE_SHOW")
    assert(ns.Scan(true))
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    local function asked()
        local n = 0
        for _, c in ipairs(w.calls) do if c == "more" then n = n + 1 end end
        return n
    end
    eq(asked(), 1, "the second page")
    w.RunTimers()
    eq(asked(), 2, "no answer: once more")
    eq(ns.scan.phase, "browse")
    w.RunTimers()
    eq(asked(), 3)
    w.RunTimers()
    eq(asked(), #ns.PAGE_WAITS, "then it gives up")
    assert(ns.scan.phase ~= "browse", "and goes on with what it has")
    ns.StopScan()
end)

test("browse results of the player's own search are valued with the next scan", function()
    local w = Fake(market({ db = { minGain = 0 }, browse = { { BELT, 4800 } } }))
    local ns = Load()
    w.Fire("AUCTION_HOUSE_SHOW")
    ns.StopScan()
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") -- nobody of ours asked
    eq(#ns.extra.rows, 1, "kept")
    w.browse = { { ROCK, 8 } }
    assert(ns.Scan(true))
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    w.AnswerSearches()
    w.RunTimers()
    assert(find(ns, BELT), "the belt the player's search showed is a deal")
    eq(ns.extra, nil, "used once")
    -- old ones are not valued
    ns.StopScan()
    w.browse = { { BELT, 4800 } }
    ns.lines = {}
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    w.now = w.now + ns.EXTRA_KEEP + 1
    w.browse = { { ROCK, 8 } }
    assert(ns.Scan(true))
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    w.AnswerSearches()
    w.RunTimers()
    eq(find(ns, BELT), nil)
    -- a paused module keeps nothing
    ns.StopScan()
    ns.paused = true
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    eq(ns.extra, nil)
    ns.paused = nil
end)

test("an item whose cheapest lot cannot be bought is not searched again at the same price", function()
    local w = Fake(market({ db = { minGain = 0 }, browse = { { CLOAK, 2000 } } }))
    local ns = Load()
    local function searched()
        local n = 0
        for _, k in ipairs(w.searches) do if k.itemID == CLOAK then n = n + 1 end end
        return n
    end
    w.ScanAll(ns)
    eq(searched(), 1)
    eq(find(ns, CLOAK), nil, "the player's own lot")
    ns.StopScan()
    assert(ns.Scan(true))
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    w.AnswerSearches(); w.RunTimers()
    eq(searched(), 1, "the same lowest price: left alone")
    -- another lowest price: looked at again
    ns.StopScan()
    w.browse = { { CLOAK, 1500 } }
    w.lots[CLOAK] = { { 912, 1, 1500 } }
    assert(ns.Scan(true))
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    w.AnswerSearches(); w.RunTimers()
    eq(searched(), 2)
    assert(find(ns, CLOAK), "now a deal")
    -- closing the auction house forgets
    ns.AuctionClosed()
    eq(next(ns.noDeal), nil)
end)

test("a scan reads the cheapest pages; only the button reads the whole market", function()
    local w = Fake(market({ db = { minGain = 0 } }))
    local ns = Load()
    w.ScanAll(ns)
    eq(ns.Market().at, nil, "a usual scan is no look at the whole market")
    assert(ns.Market().n > 0, "but it saved the prices it saw")
    w.now = w.now + 7200
    assert(ns.Scan(true))
    eq(ns.scan.full, false, "never by itself, however long ago")
    eq(ns.scan.maxPages, ns.MAX_PAGES)
    ns.StopScan()
    assert(ns.PricesLine():find("%d"), "the Prices card tells how many prices there are")
    -- the button reads it all, also with scanning off
    ns.SetPref("scan", false)
    assert(ns.Scan(true, true))
    eq(ns.scan.full, true)
    eq(ns.scan.maxPages, ns.FULL_PAGES)
    ns.StopScan()
end)

-- ---------- gear to disenchant ----------

local SDUST, LMAGIC, GLIMMER = 10940, 10938, 10978
local RING, AXE, SHIRT = 6001, 6002, 6003
local DE_ITEMS = {
    [SDUST] = { "Strange Dust", 1, 1, 20, 7 }, [LMAGIC] = { "Lesser Magic Essence", 2, 1, 10, 7 },
    [GLIMMER] = { "Small Glimmering Shard", 3, 1, 10, 7 },
    [RING] = { "Green Vest", 2, 50, 1, 4, 12 },   -- armour of item level 12
    [AXE] = { "Blue Axe", 3, 80, 1, 2, 22 },      -- a weapon of item level 22
    [SHIRT] = { "White Shirt", 1, 5, 1, 4, 12 },
}

local function deMarket(extra)
    local spec = { items = DE_ITEMS, money = 1000000, free = 10, enchanter = true, db = { minGain = 0 },
        browse = { { SDUST, 400 }, { LMAGIC, 900 }, { GLIMMER, 3000 }, { RING, 200 }, { AXE, 2000 }, { SHIRT, 100 } },
        commodity = { [SDUST] = { { 400, 50 } }, [LMAGIC] = { { 900, 10 } }, [GLIMMER] = { { 3000, 4 } } },
        lots = { [RING] = { { 801, 2, 200 }, { 802, 1, 390 } }, [AXE] = { { 811, 1, 2000 } }, [SHIRT] = { { 821, 1, 100 } } } }
    for k, v in pairs(extra or {}) do spec[k] = v end
    return spec
end

test("what a disenchant gives: WoW Forever's table for a green, a blue and a purple, after the cut", function()
    Fake({})
    local ns = Load()
    local prices = { [SDUST] = 400, [LMAGIC] = 900, [GLIMMER] = 3000, [14344] = 20000, [20725] = 90000, [11177] = 5000 }
    local priceOf = function(id) return prices[id] end
    -- item level 12: 1.5 dust or 1.5 essence, no shard in that tier
    local armour = math.floor((0.8 * 1.5 * 400 + 0.2 * 1.5 * 900) * ns.DE_CUT)
    eq(ns.DisenchantFloor(2, 12, priceOf, 4), armour, "armour")
    eq(ns.DisenchantFloor(2, 12, priceOf, 2), math.floor((0.2 * 1.5 * 400 + 0.8 * 1.5 * 900) * ns.DE_CUT), "a weapon")
    eq(ns.DisenchantFloor(3, 14, priceOf, 4), armour, "a blue of 5 to 20 gives what a green does")
    eq(ns.DisenchantFloor(3, 22, priceOf, 2), math.floor(3000 * ns.DE_CUT), "a blue from 21: its shard")
    local astral = { [SDUST] = 400, [10998] = 1000 }
    eq(ns.DisenchantFloor(2, 22, function(id) return astral[id] end, 4),
       math.floor((0.75 * 5 * 400 + 0.15 * 1.5 * 1000) * ns.DE_CUT), "five dust; a shard without a price counts nothing")
    eq(ns.DisenchantFloor(4, 45, priceOf, 4), math.floor(3 * 5000 * ns.DE_CUT), "a purple of 45: three Small Radiant Shards")
    eq(ns.DisenchantFloor(4, 60, priceOf, 4), math.floor((0.8 * 90000 + 0.2 * 3 * 20000) * ns.DE_CUT),
       "a purple of 60: a Nexus Crystal four times of five, else Large Brilliant Shards")
    eq(ns.DisenchantFloor(4, 70, priceOf, 2), math.floor((0.75 * 1.5 * 90000 + 0.25 * 3 * 20000) * ns.DE_CUT))
    eq(ns.DisenchantFloor(4, 39, priceOf, 4), nil, "a purple under 40 has no band")
    eq(ns.DisenchantFloor(4, 60, function() return nil end, 4), nil, "no price, no line")
    eq(ns.DisenchantFloor(1, 12, priceOf, 4), nil, "white gear cannot be disenchanted")
    eq(ns.DisenchantFloor(2, 3, priceOf, 4), nil, "too low")
    eq(ns.DisenchantFloor(2, 12, priceOf, 4, { id = 11287 }), nil, "an item the client never disenchants")
    eq(ns.DisenchantFloor(2, 12, priceOf, 4, { loc = "INVTYPE_BODY" }), nil, "a shirt")
    eq(ns.DisenchantFloor(2, 12, function(id) return id == SDUST and 400 or nil end, 4), nil, "no guess without both prices")
    eq(ns.DisenchantFloor(2, 12, function(id) return id == SDUST and 400 or id == 10939 and 2700 or nil end, 4), armour,
       "a lesser essence without a price is a third of its greater one")
end)

test("an enchanter gets gear that costs less than its disenchant, in a list of its own", function()
    local w = Fake(deMarket())
    local ns = Load()
    w.ScanAll(ns)
    -- the vests are armour of item level 12: 80% of 1.5 dust, 20% of 1.5 essences
    local floor = math.floor((0.8 * 1.5 * 400 + 0.2 * 1.5 * 900) * ns.DE_CUT)
    eq(#ns.Shown("v"), 0, "nothing sells to a vendor for more")
    local shown = ns.Shown("d")
    eq(#shown, 3, "the axe under its shard, the two vests at 2s and the one at 3s90; the shirt is not")
    eq(shown[1].id, AXE)
    eq(shown[1].mode, "d")
    eq(shown[1].value, math.floor(3000 * ns.DE_CUT))
    eq(shown[2].id, RING)
    eq(shown[2].left, 2)
    eq(shown[2].value, floor)
    eq(shown[2].gain, floor - 200)
    eq(shown[3].id, RING); eq(shown[3].gain, floor - 390)
    eq(ns.Open(), 3, "the number on the side tab counts both lists")
    eq(ns.Open("v"), 0)
    for _, line in ipairs(ns.Shown("all")) do assert(line.cost < line.value, "a line at a loss") end
    ns.SetView("d")
    eq(ns.Top(), shown[1], "the big button works on the list shown")
    assert(ns.LineTip(shown[1])[1]:find("Disenchant"), "its tooltip speaks of disenchanting")
    ns.Window():Show()
    ns.Refresh()
end)

test("gear bought to disenchant is never owed to a vendor", function()
    local w = Fake(deMarket())
    local ns = Load()
    w.ScanAll(ns)
    ns.SetView("d")
    local axe = ns.Shown("d")[1]
    ns.Click(axe)
    eq(w.calls[#w.calls], "bid 811 2000")
    w.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 811)
    eq(ns.db.history[1].de, true)
    eq(next(ns.Owed()), nil, "nothing to sell at the next vendor")
    eq(#ns.ToSell(), 0)
    ns.Keep(ns.db.history[1])
    eq(ns.db.history[1].keep, nil, "nothing to keep back either")
end)

test("no disenchant list without Enchanting, with the switch off or without material prices", function()
    local w = Fake(deMarket({ enchanter = false }))
    local ns = Load()
    w.ScanAll(ns)
    eq(#ns.Shown("d"), 0, "not an enchanter")
    w = Fake(deMarket({ db = { minGain = 0, de = false } }))
    ns = Load()
    w.ScanAll(ns)
    eq(#ns.Shown("d"), 0, "switched off")
    w = Fake(deMarket({ browse = { { RING, 200 }, { AXE, 2000 } }, commodity = {} }))
    ns = Load()
    w.ScanAll(ns)
    eq(#ns.Shown("d"), 0, "no price for dust, essence or shard: no guess")
end)

test("the disenchant list has its own switch; the vendor list's kinds and ticks leave it alone", function()
    local w = Fake(deMarket({ db = { minGain = 0, gq3 = false, gear = false } }))
    local ns = Load()
    w.ScanAll(ns)
    local n = #ns.Shown("d")
    assert(n >= 1, "gear to disenchant shows with the vendor list's gear off")
    ns.SetPref("de", false)
    w.ScanAll(ns)
    eq(#ns.Shown("d"), 0)
end)

test("a material's price is the lot a tenth of the units reach, never one cheap lot or the player's own", function()
    Fake({})
    local ns = Load()
    eq(ns.SharePrice({ { 100, 1 }, { 400, 50 }, { 500, 49 } }), 400, "one unit at 1s is no price: ten of a hundred are needed")
    eq(ns.SharePrice({ { 400, 50 } }), 400)
    eq(ns.SharePrice({ { 100, 20, 20 }, { 400, 50 } }), 400, "the player's own lot does not count")
    eq(ns.SharePrice({ { 500, 5 }, { 300, 5 } }), 300, "sorted first")
    eq(ns.SharePrice({}), nil)
    eq(ns.SharePrice({ { 100, 3, 3 } }), nil, "only own lots: no price")
    eq(select(2, ns.SharePrice({ { 100, 3 }, { 200, 7, 2 } })), 8, "the units on sale without the own")
end)

test("a material that jumped counts at most a quarter over its usual price, once three days are known", function()
    Fake({})
    local ns = Load()
    local m = ns.NewMarket()
    local mats = ns.MatMarket(m)
    ns.NotePrice(mats, 1, 400, 10, 100)
    ns.NotePrice(mats, 1, 420, 10, 101)
    eq(ns.MatValue(m, 1, 101), 420, "two days: no usual price yet")
    ns.NotePrice(mats, 1, 1500, 10, 102)
    local price, age, held, from = ns.MatValue(m, 1, 102)
    eq(price, math.floor(420 * ns.SPIKE), "the median of 400, 420 and 1500 is 420")
    eq(age, 0); eq(held, true); eq(from, "lots")
    ns.NotePrice(mats, 1, 430, 10, 103)
    price, age, held = ns.MatValue(m, 1, 103)
    eq(price, 430); eq(held, false, "a usual price is left alone")
    -- lots read too long ago give way to the lowest buyout the scans noted
    ns.NotePrice(m, 1, 380, 10, 106)
    price, age, held, from = ns.MatValue(m, 1, 106)
    eq(price, 380); eq(from, "low")
    eq(ns.MatValue(m, 2, 106), nil, "never seen")
    eq(ns.MatValue({ n = 0, items = {}, mats = "broken" }, 1, 106), nil, "a broken save")
    -- old material prices leave with the rest
    ns.PrunePrices(m, 200)
    eq(next(mats.items), nil)
end)

test("a scan reads the materials' lots first and values gear with them, each material at most every 15 minutes", function()
    -- one bait unit of dust at 1c under 50 at 4s: the browse says 1c, the lots say 4s
    local w = Fake(deMarket({ browse = { { SDUST, 1 }, { LMAGIC, 900 }, { GLIMMER, 3000 }, { RING, 200 }, { AXE, 2000 } },
        commodity = { [SDUST] = { { 1, 1 }, { 400, 50 } }, [LMAGIC] = { { 900, 10 } }, [GLIMMER] = { { 3000, 4 } } } }))
    local ns = Load()
    w.ScanAll(ns)
    eq(ns.MatPrice(SDUST), 400, "the price of the dust is its lots', not the bait's")
    eq(ns.OwnPrice(SDUST), 1, "the lowest buyout stays what the market shows")
    local vest = ns.Shown("d")[2]
    eq(vest.id, RING)
    eq(vest.value, math.floor((0.8 * 1.5 * 400 + 0.2 * 1.5 * 900) * ns.DE_CUT))
    local mats = 0
    for _, key in ipairs(w.searches) do if key.itemID == SDUST or key.itemID == LMAGIC or key.itemID == GLIMMER then mats = mats + 1 end end
    eq(mats, 3, "the three materials on sale were read")
    eq(#w.searches, 3 + ns.MAT_UNSEEN + 2, "the three on sale, two nobody was seen selling, then the two pieces of gear")
    eq(w.searches[1].itemID, SDUST, "the materials on sale go first, in the table's order")
    eq(w.searches[2].itemID, LMAGIC); eq(w.searches[3].itemID, GLIMMER)
    -- the next scan a minute later reads other materials, never the same again
    local before = #w.searches
    w.ScanAll(ns)
    for i = before + 1, #w.searches do
        local id = w.searches[i].itemID
        assert(id ~= SDUST and id ~= LMAGIC and id ~= GLIMMER, "a material read again too soon")
    end
    -- nothing of this for a character without Enchanting
    w = Fake(deMarket({ enchanter = false }))
    ns = Load()
    w.ScanAll(ns)
    eq(#w.searches, 0, "no material is read, and nothing sells to a vendor for more")
end)

test("a lowest buyout seen long after a material's lots wins over them (#1360)", function()
    Fake({})
    local ns = Load()
    local m = ns.NewMarket()
    local mats = ns.MatMarket(m)
    local t = 100 * 86400
    -- the shard of the report: yesterday's lots, today's browse at a third
    ns.NotePrice(mats, 1, 24387, 436, 100, t)
    ns.NotePrice(m, 1, 7959, 1889, 101, t + 90000)
    local price, _, _, from = ns.MatValue(m, 1, 101)
    eq(price, 7959); eq(from, "low")
    -- the same without times, as an older version saved it
    mats.items[1][5], m.items[1][5] = nil, nil
    eq(ns.MatValue(m, 1, 101), 7959, "an old save goes by its days")
    -- the same day, hours later
    ns.NotePrice(mats, 2, 500, 10, 100, t)
    ns.NotePrice(m, 2, 200, 10, 100, t + ns.MAT_OLD + 1)
    eq(ns.MatValue(m, 2, 100), 200)
    -- a bait lot in the scan that read the lots changes nothing
    ns.NotePrice(m, 2, 1, 10, 100, t + 60)
    eq(ns.MatValue(m, 2, 100), 500)
end)

test("Scan now reads every material that is due; a scan by itself the ones read longest ago", function()
    local w = Fake(deMarket())
    local ns = Load()
    local all = ns.Skin.DE_MATERIALS
    local m = ns.Market()
    local mats = ns.MatMarket(m)
    for i, id in ipairs(all) do
        ns.NotePrice(m, id, 100, 1, ns.Today(), w.now)
        ns.NotePrice(mats, id, 100, 1, ns.Today(), w.now - i * 1000)   -- the last of the table is the oldest
    end
    local first = ns.MatsToRead(w.now, ns.MAT_STEP)
    eq(#first, ns.MAT_STEP)
    for i = 1, ns.MAT_STEP do eq(first[i], all[#all + 1 - i]) end
    w.ScanAll(ns)
    local read = {}
    for _, key in ipairs(w.searches) do read[key.itemID] = true end
    for _, id in ipairs(all) do assert(read[id], "not read after Scan now: " .. id) end
end)

test("a line already found is valued again when its material gets cheaper, and a click checks it", function()
    local w = Fake(deMarket())
    local ns = Load()
    w.ScanAll(ns)
    ns.SetView("d")
    local axe = ns.Shown("d")[1]
    eq(axe.id, AXE); eq(axe.value, math.floor(3000 * ns.DE_CUT))
    local mats = ns.MatMarket(ns.Market())
    -- a little cheaper: the line stays with its new worth
    ns.NotePrice(mats, GLIMMER, 2600, 4, ns.Today(), w.now)
    ns.Revalue()
    eq(axe.value, math.floor(2600 * ns.DE_CUT)); eq(axe.gain, axe.value - 2000)
    eq(axe.cap, ns.DisenchantCap(axe.value)); eq(axe.sellEach, axe.value)
    -- the price falls and nothing valued the list yet: the click buys nothing
    ns.NotePrice(mats, GLIMMER, 1000, 4, ns.Today(), w.now)
    local calls = #w.calls
    ns.Click(axe)
    eq(axe.state, "lose"); eq(#w.calls, calls, "no bid")
    -- an open line that no longer pays leaves the list, the others stay
    axe.state = nil
    ns.Revalue()
    for _, line in ipairs(ns.lines) do assert(line ~= axe, "a line at a loss stayed") end
    assert(#ns.Shown("d") >= 1, "the vests still pay")
end)

test("the rest of a lot keeps the buying limit and the item level after a purchase", function()
    local w = Fake(deMarket())
    local ns = Load()
    w.ScanAll(ns)
    ns.SetView("d")
    local vest
    for _, line in ipairs(ns.Shown("d")) do if line.auction == 801 then vest = line end end
    local cap, level = vest.cap, vest.level
    assert(cap and level)
    ns.Click(vest)
    w.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 801)
    local r = ns.refetchWant or ns.refetch
    eq(r.cap, cap); eq(r.level, level)
end)

test("gear is bought to disenchant only up to nine tenths of what it gives", function()
    local worth = math.floor((0.8 * 1.5 * 400 + 0.2 * 1.5 * 900) * 0.95)   -- 712
    local w = Fake(deMarket({ browse = { { SDUST, 400 }, { LMAGIC, 900 }, { RING, 600 } },
        lots = { [RING] = { { 801, 1, 600 }, { 802, 1, 650 }, { 803, 1, 700 } } } }))
    local ns = Load()
    eq(ns.DisenchantCap(worth), 640)
    w.ScanAll(ns)
    local shown = ns.Shown("d")
    eq(#shown, 1, "6s is under the limit of 6s40; 6s50 and 7s would gain on paper and are left")
    eq(shown[1].cost, 600); eq(shown[1].value, worth); eq(shown[1].cap, 640)
    eq(shown[1].gain, worth - 600, "the gain is still counted from the whole worth")
    -- a line whose price went over the limit is never bid on
    ns.SetView("d")
    shown[1].pay = 645
    ns.Click(shown[1])
    eq(shown[1].state, "lose")
    for _, c in ipairs(w.calls) do assert(not c:find("^bid"), "a bid over the limit") end
    -- the cheapest lot over the limit: the item is not even searched
    w = Fake(deMarket({ browse = { { SDUST, 400 }, { LMAGIC, 900 }, { RING, 650 } }, lots = { [RING] = { { 801, 1, 650 } } } }))
    ns = Load()
    w.ScanAll(ns)
    for _, key in ipairs(w.searches) do assert(key.itemID ~= RING, "searched gear over the limit") end
end)

test("an enchanter's scan asks for green to purple gear by itself when the market is bigger than its pages", function()
    local PURPLE = 6004
    local items = {}
    for k, v in pairs(DE_ITEMS) do items[k] = v end
    items[PURPLE] = { "Purple Blade", 4, 90, 1, 2, 45 }
    items[11177] = { "Small Radiant Shard", 3, 1, 10, 7 }
    local spec = deMarket({ items = items, partial = true,
        browse = { { SDUST, 400 }, { LMAGIC, 900 }, { GLIMMER, 3000 }, { 11177, 5000 }, { RING, 200 }, { PURPLE, 9000 }, { SHIRT, 100 } },
        commodity = { [SDUST] = { { 400, 50 } }, [LMAGIC] = { { 900, 10 } }, [GLIMMER] = { { 3000, 4 } }, [11177] = { { 5000, 9 } } },
        lots = { [RING] = { { 801, 1, 200 } }, [PURPLE] = { { 831, 1, 9000 } } } })
    local w = Fake(spec)
    local ns = Load()
    ns.MAX_PAGES, ns.GEAR_PAGES = 1, 1
    w.Fire("AUCTION_HOUSE_SHOW")
    assert(ns.Scan(true))
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    eq(#w.queries, 2, "the first pass ended at its last page: the gear passes follow")
    -- one narrow query per quality and class, armour and weapons in turn
    local want = { { 5, 4 }, { 5, 2 }, { 6, 4 }, { 6, 2 }, { 7, 4 }, { 7, 2 } }
    for i, p in ipairs(want) do
        local q = w.queries[i + 1]
        assert(q, "gear pass " .. i .. " was sent")
        eq(#q.filters, 1); eq(q.filters[1], p[1])
        eq(#q.itemClassFilters, 1); eq(q.itemClassFilters[1].classID, p[2])
        eq(ns.scan.phase, "browse")
        w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    end
    eq(#w.queries, 7)
    w.AnswerSearches()
    w.RunTimers()
    eq(ns.scan.phase, "idle")
    local n = { [RING] = 0, [PURPLE] = 0 }
    for _, key in ipairs(w.searches) do if n[key.itemID] then n[key.itemID] = n[key.itemID] + 1 end end
    eq(n[RING], 1, "found by both passes, searched once")
    eq(n[PURPLE], 1)
    local blade
    for _, line in ipairs(ns.Shown("d")) do if line.id == PURPLE then blade = line end end
    assert(blade, "a purple is on the list")
    eq(blade.value, math.floor(3 * 5000 * ns.DE_CUT), "item level 45: three Small Radiant Shards")
    -- its tooltip says what it is made of and the limit
    local tip = table.concat(ns.LineTip(blade), "\n")
    assert(tip:find("Small Radiant Shard x3", 1, true), tip)
    assert(tip:find("on average", 1, true), tip)
    assert(tip:find("nine tenths", 1, true), tip)
    -- the whole market in one go, a client without the filters, or no Enchanting: one pass
    for _, extra in ipairs({ { partial = false }, { noFilters = true }, { enchanter = false } }) do
        local sp = deMarket({ items = items, partial = true, browse = spec.browse, commodity = spec.commodity, lots = spec.lots })
        for k, v in pairs(extra) do sp[k] = v end
        w = Fake(sp)
        ns = Load()
        ns.MAX_PAGES, ns.GEAR_PAGES = 1, 1
        w.Fire("AUCTION_HOUSE_SHOW")
        assert(ns.Scan(true))
        w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
        eq(#w.queries, 1)
        w.AnswerSearches(); w.RunTimers()
        eq(ns.scan.phase, "idle")
    end
end)

test("with both kinds of the vendor list off, an enchanter's scan reads only the gear passes", function()
    local PURPLE = 6004
    local items = {}
    for k, v in pairs(DE_ITEMS) do items[k] = v end
    items[PURPLE] = { "Purple Blade", 4, 90, 1, 2, 45 }
    items[11177] = { "Small Radiant Shard", 3, 1, 10, 7 }
    local w = Fake(deMarket({ items = items, partial = true, db = { gear = false, goods = false, minGain = 0 },
        browse = { { 11177, 5000 }, { PURPLE, 9000 } },
        commodity = { [11177] = { { 5000, 9 } } },
        lots = { [PURPLE] = { { 831, 1, 9000 } } } }))
    local ns = Load()
    ns.GEAR_PAGES = 1
    w.Fire("AUCTION_HOUSE_SHOW")
    assert(ns.Scan(true))
    eq(#w.queries, 1)
    eq(w.queries[1].itemClassFilters[1].classID, 7, "first the enchanting materials")
    eq(w.queries[1].itemClassFilters[1].subClassID, ns.ENCHANTING_GOODS)
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    eq(#w.queries[2].filters, 1, "then the gear passes")
    eq(w.queries[2].itemClassFilters[1].classID, 4)
    local text = ns.ScanLine()
    assert(text:find("1/6", 1, true), text)
    for _ = 1, 6 do w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end
    eq(#w.queries, 7, "no browse of the whole market")
    local read = false
    for _, k in ipairs(w.searches) do if k.itemID == 11177 then read = true end end
    assert(read, "the shard on sale had its lots read")
    w.AnswerSearches(); w.RunTimers()
    eq(ns.scan.phase, "idle")
    local found
    for _, line in ipairs(ns.Shown("d")) do if line.id == PURPLE then found = true end end
    assert(found, "the disenchant list still finds the purple")
    -- Read the whole market still reads the whole market
    assert(ns.Scan(true, true))
    eq(#w.queries[8].filters, 0)
    eq(#w.queries[8].itemClassFilters, 0)
end)

test("a gear pass values a lot the client has not loaded, and drops a late page of another pass", function()
    local BLADE, HELM, LATE = 6004, 6005, 6006
    local items = {}
    for k, v in pairs(DE_ITEMS) do items[k] = v end
    items[BLADE] = { "Purple Blade", 4, 90, 1, 2, 45 }
    items[HELM] = { "Purple Helm", 4, 90, 1, 4, 45 }
    items[LATE] = { "Late Blade", 4, 90, 1, 2, 45 }
    items[11177] = { "Small Radiant Shard", 3, 1, 10, 7 }
    local w = Fake(deMarket({ items = items, partial = true, unloaded = { [BLADE] = true, [HELM] = true, [LATE] = true },
        browse = { { SDUST, 400 }, { 11177, 5000 }, { HELM, 9000, 1, 45 }, { BLADE, 9000, 1, 45 } },
        commodity = { [SDUST] = { { 400, 50 } }, [11177] = { { 5000, 9 } } },
        lots = { [BLADE] = { { 831, 1, 9000 } }, [HELM] = { { 832, 1, 9000 } }, [LATE] = { { 833, 1, 9000 } } } }))
    local ns = Load()
    ns.MAX_PAGES, ns.GEAR_PAGES = 1, 1
    w.Fire("AUCTION_HOUSE_SHOW")
    assert(ns.Scan(true))
    for _ = 1, 4 do w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end   -- the first pass, green, blue armour
    ns.GEAR_PAGES = 2
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")                        -- blue weapons
    eq(#w.queries, 6, "the purple armour pass runs")
    eq(w.queries[6].itemClassFilters[1].classID, 4)
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")                        -- its first page: the helm
    eq(#ns.scan.results, 1)
    -- a page of weapons comes while armour was asked for: it belongs to another query
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", { { itemKey = { itemID = LATE, itemLevel = 45, itemSuffix = 0, battlePetSpeciesID = 0 },
                                                     minPrice = 9000, totalQuantity = 1 } })
    eq(#ns.scan.results, 1, "the late page is left out")
    eq(#w.queries, 6, "and the pass still waits for its own page")
    ns.GEAR_PAGES = 1
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", {})                      -- its own second page: the pass ends
    eq(#w.queries, 7)
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")                        -- purple weapons
    w.AnswerSearches()
    w.RunTimers()
    eq(ns.scan.phase, "idle")
    local found = {}
    for _, line in ipairs(ns.Shown("d")) do found[line.id] = line end
    assert(found[HELM] and found[BLADE], "valued from the pass's quality and class and the lot's level, with no item data")
    eq(found[HELM].value, math.floor(3 * 5000 * ns.DE_CUT))
    assert(not found[LATE], "the late page's lot was never taken")
end)

test("the lot's own item level counts when the auction house names it", function()
    local w = Fake(deMarket({ browse = { { SDUST, 400 }, { LMAGIC, 900 }, { GLIMMER, 3000 } } }))
    local ns = Load()
    w.Fire("AUCTION_HOUSE_SHOW")
    ns.scan.de = true
    ns.NotePrice(ns.Market(), SDUST, 400, 1, ns.Today())
    ns.NotePrice(ns.Market(), LMAGIC, 900, 1, ns.Today())
    ns.NotePrice(ns.Market(), 10939, 2700, 1, ns.Today())
    local function de(id, key) return ns.DeOf(id, key) end
    local plain = ns.Candidates({ { itemKey = { itemID = RING, itemLevel = 0 }, minPrice = 100 } }, de, "d")[1]
    eq(plain.level, 12, "the item's own level")
    local high = ns.Candidates({ { itemKey = { itemID = RING, itemLevel = 18 }, minPrice = 100 } }, de, "d")[1]
    eq(high.level, 18)
    assert(high.sell > plain.sell, "level 18 is the next band: more dust")
end)

test("gear taken from an auction letter: ours is only counted, a cheap one bought elsewhere joins the history", function()
    local w = Fake(deMarket())
    local ns = Load()
    w.ScanAll(ns)
    ns.SetView("d")
    local axe = ns.Shown("d")[1]
    local worth = axe.value
    ns.Click(axe)
    w.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 811)
    eq(#ns.db.history, 1)
    letters({ { id = AXE, paid = 2000 }, { id = AXE, paid = 1500 }, { id = AXE, paid = worth + 10 },
              { id = SDUST, paid = 5 }, { id = AXE, paid = 1500, kind = "seller" }, { id = AXE, paid = 1400, n = 2 } })
    eq(ns.MailTake(1, 1), "ours")
    eq(#ns.db.history, 1); eq(ns.db.history[1].got, 1)
    -- the same letter taken by a second call is one take
    eq(ns.MailTake(1, 1), nil)
    -- bought in the game's own window for less than its disenchant gives
    eq(ns.MailTake(2), "new")
    local e = ns.db.history[1]
    eq(e.ext, true); eq(e.de, true); eq(e.paid, 1500); eq(e.value, worth); eq(e.n, 1)
    eq(next(ns.Owed()), nil, "never owed to a vendor")
    -- dearer than its disenchant, a material, a sale of ours, a stack: none of ours
    eq(ns.MailTake(3), nil); eq(ns.MailTake(4), nil); eq(ns.MailTake(5), nil); eq(ns.MailTake(6), nil)
    eq(ns.MailTake(9), nil)
    eq(#ns.db.history, 2)
    -- a secret amount is left alone
    issecretvalue = function(v) return v == 1234 end
    letters({ { id = AXE, paid = 1234 } })
    eq(ns.MailTake(1), nil)
    issecretvalue = nil
    eq(#ns.db.history, 2)
end)

test("nothing is read from the mail without Enchanting, with the list off or while paused", function()
    Fake(deMarket({ enchanter = false }))
    local ns = Load()
    letters({ { id = AXE, paid = 100 } })
    eq(ns.MailTake(1), nil)
    Fake(deMarket())
    ns = Load()
    ns.Skin.AuctionPrice = function(id) return ({ [SDUST] = 400, [LMAGIC] = 900, [GLIMMER] = 3000 })[id] end
    letters({ { id = AXE, paid = 100 }, { id = AXE, paid = 101 }, { id = AXE, paid = 102 } })
    ns.db.de = false
    eq(ns.MailTake(1), nil)
    ns.db.de = true
    ns.paused = true
    eq(ns.MailTake(2), nil)
    ns.paused = nil
    eq(ns.MailTake(3), "new")
    eq(#ns.db.history, 1)
end)

test("the real gain counts what was sold to a vendor and what a disenchant gave, not what waits", function()
    Fake({})
    local ns = Load()
    ns.Skin.AuctionPrice = function(id) return ({ [11083] = 400 })[id] end
    ns.db.history = {
        { at = 500, id = 5001, n = 2, paid = 1000, value = 3000, sold = 0, de = true },
        { at = 400, id = 2770, n = 10, paid = 40, value = 100, sold = 5 },
        { at = 300, id = 2770, n = 4, paid = 400, value = 40, sold = 4, keep = true },
        { at = 200, id = 5002, n = 1, paid = 700, value = 900, sold = 0, de = true },
        "odd",
    }
    FakeApi.BagSpace(nil)
    local r = ns.RealGain(ns.db.history)
    eq(r.gain, 30); eq(r.n, 5); eq(r.paid, 20); eq(r.open, 1720)
    -- one of the two was disenchanted: 2 dust at 400 less the cut, against half of what was paid
    FakeApi.BagSpace({ { at = 600, id = 5001, mats = { { 11083, 2 } } } })
    r = ns.RealGain(ns.db.history)
    local got = math.floor(800 * ns.DE_CUT + 0.5)
    eq(r.gain, 30 + got - 500); eq(r.n, 6); eq(r.open, 1220)
end)

test("the sound rings from the gain the player set", function()
    local rang
    local function run(at)
        local w = Fake(market({ db = { minGain = 0, sound = true, soundAt = at } }))
        rang = 0
        PlaySound = function() rang = rang + 1 end
        SOUNDKIT = { AUCTION_WINDOW_OPEN = 1 }
        local ns = Load()
        w.ScanAll(ns)
    end
    run(1)
    assert(rang >= 1, "any gain rings at 1 copper")
    run(99999999)
    eq(rang, 0, "nothing gains that much")
end)

test("two characters of one first name keep their own lists (audit A2)", function()
    Fake({ name = "Bullet", surname = "Rainy", guid = "Player-1-000000B1" })
    local ns = Load()
    W.Fire("PLAYER_LOGIN")
    ns.Owed()[ORE] = 5
    Fake({ name = "Bullet", surname = "Storm", guid = "Player-1-000000B2", db = GulliVendorFlipDB })
    ns = Load()
    W.Fire("PLAYER_LOGIN")
    eq(ns.Owed()[ORE], nil, "the other Bullet's purchases are not this one's")
    eq(GulliVendorFlipDB.owed["Player-1-000000B1"][ORE], 5)
end)

test("an empty realm keeps the same key and market; old name keys move once", function()
    Fake({ name = "Bullet", guid = "Player-1-000000B1", db = { owed = { ["Bullet-Realm"] = { [ORE] = 3 }, ["Bullet-?"] = { [FANG] = 2 },
                                   ["Other-?"] = {} },
                          markets = { ["?|Alliance"] = { items = {} } },
                          history = { { at = 1, id = ORE, n = 3, paid = 1, value = 30, sold = 0, who = "Bullet-Realm" },
                                      { at = 1, id = FANG, n = 2, paid = 1, value = 30, sold = 0, who = "Bullet-?" } } } })
    local ns = Load()
    W.Fire("PLAYER_LOGIN")
    local key = "Player-1-000000B1"
    eq(ns.CharKey(), key)
    eq(GulliVendorFlipDB.owed[key][ORE], 3)
    eq(GulliVendorFlipDB.owed[key][FANG], 2)
    eq(GulliVendorFlipDB.owed["Bullet-Realm"], nil)
    eq(GulliVendorFlipDB.owed["Bullet-?"], nil)
    eq(GulliVendorFlipDB.owed["Other-?"], nil, "an empty stray goes")
    eq(GulliVendorFlipDB.markets["?|Alliance"], nil, "a market without prices goes")
    eq(GulliVendorFlipDB.history[1].who, key)
    -- a reload and a session with an empty realm change nothing
    Fake({ name = "Bullet", guid = "Player-1-000000B1", realm = "", db = GulliVendorFlipDB })
    ns = Load()
    W.Fire("PLAYER_LOGIN")
    eq(ns.CharKey(), key)
    eq(GulliVendorFlipDB.owed[key][ORE], 3, "moved once, not twice")
    eq(ns.MarketKey(), "Realm|Alliance", "the last realm seen stands in")
end)

test("a long deal list scrolls and keeps its place when it is filled again", function()
    Fake({})
    local ns = Load()
    local S = ns.Skin
    local list = S.VList(CreateFrame("Frame"), 24, function() end, function(r, item) r.item = item end)
    local items = {}
    for i = 1, 160 do items[i] = i end
    list:SetData(items)
    -- the fake frame is 300 high: 12 rows of 24
    eq(list.offset, 0)
    eq(list.bar:IsShown(), true, "the bar shows beside a list longer than its room")
    eq(list.rows[1].item, 1)
    list:Scroll(-1)
    eq(list.offset, 3, "a notch of the wheel moves three rows")
    eq(list.rows[1].item, 4)
    list:SetData(items)
    eq(list.offset, 3, "filled again, the list stays where it was")
    -- the wheel over a row moves the list too
    list.rows[2]:GetScript("OnMouseWheel")(list.rows[2], -1)
    eq(list.offset, 6)
    for _ = 1, 100 do list:Scroll(-1) end
    eq(list.offset, 160 - 12, "never past the last row")
    eq(list.rows[12].item, 160)
    local few = { 1, 2, 3 }
    list:SetData(few)
    eq(list.offset, 0, "a shorter list goes back to its top")
    eq(list.bar:IsShown(), false)
    eq(list.rows[4]:IsShown(), false)
    list:SetData(items); list:Scroll(-2); list:Top()
    eq(list.offset, 0)
end)

test("a scan that ends keeps the line bought meanwhile", function()
    local w = Fake(market({ db = { minGain = 0 } }))
    local ns = Load()
    w.ScanAll(ns)
    local belt = find(ns, BELT)
    -- the next scan runs and finds neither of them
    w.browse = { { FANG, 75 } }
    w.searches = {}
    assert(ns.Scan(true))
    w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    ns.Click(belt)
    w.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 901)
    w.now = w.now + ns.HOLD + 1
    w.AnswerSearches()
    for _ = 1, 3 do w.RunTimers() end
    eq(ns.Scanning(), false, "the scan ended")
    eq(find(ns, BELT), belt, "bought during the scan: shown as bought until the next one")
    eq(find(ns, ORE), nil, "what it did not find is gone")
end)

test("two lots bought one after another are both searched again", function()
    local PACK, SACK = 4245, 4246
    local items = { [PACK] = { "Small Silk Pack", 1, 2000, 1, 1 }, [SACK] = { "Small Sack", 1, 3000, 1, 1 } }
    local w = Fake({ items = items, money = 1000000, free = 10, browse = { { PACK, 1500 }, { SACK, 1600 } },
                     lots = { [PACK] = { { 501, 3, 1500 } }, [SACK] = { { 601, 3, 1600 } } }, db = { minGain = 0 } })
    local ns = Load()
    w.ScanAll(ns)
    local pack, sack = find(ns, PACK), find(ns, SACK)
    ns.Click(pack)
    w.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 501)   -- its search is on the way
    ns.Click(sack)
    w.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 601)
    eq(pack.stale and sack.stale, true)
    w.lots = { [PACK] = { { 502, 2, 1500 } }, [SACK] = { { 602, 2, 1600 } } }
    w.Fire("ITEM_SEARCH_RESULTS_UPDATED", w.searches[#w.searches])
    eq(w.searches[#w.searches].itemID, SACK, "the second one is asked after the first answer")
    w.Fire("ITEM_SEARCH_RESULTS_UPDATED", w.searches[#w.searches])
    eq(find(ns, PACK).auction, 502); eq(find(ns, PACK).stale, nil)
    eq(find(ns, SACK).auction, 602); eq(find(ns, SACK).stale, nil)
end)

test("a search again that gets no answer is repeated, then the line leaves", function()
    local PACK = 4245
    local w = Fake({ items = { [PACK] = { "Small Silk Pack", 1, 2000, 1, 1 } }, money = 1000000, free = 10,
                     browse = { { PACK, 1500 } }, lots = { [PACK] = { { 501, 3, 1500 } } }, db = { minGain = 0, scan = false } })
    local ns = Load()
    w.ScanAll(ns)
    local sent = #w.searches
    ns.Click(find(ns, PACK))
    w.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 501)
    for _ = 1, 10 do w.RunTimers() end
    eq(#w.searches - sent, ns.REFETCH_TRIES)
    eq(find(ns, PACK), nil, "no line that can never be clicked stays")
end)

test("a purchase never answered does not take the next one's confirmation", function()
    local w = Fake(market({ db = { minGain = 0 } }))
    local ns = Load()
    w.ScanAll(ns)
    local ore, fang = find(ns, ORE), find(ns, FANG)
    ns.Click(ore); w.Fire("COMMODITY_PRICE_UPDATED", 5, 200); ns.Click(ore)
    w.RunTimers() -- no answer, and none ever comes
    w.now = w.now + ns.PENDING_MAX + 1
    ns.Click(fang); w.Fire("COMMODITY_PRICE_UPDATED", 75, 900); ns.Click(fang)
    w.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(#ns.db.history, 1)
    eq(ns.db.history[1].id, FANG, "what was bought is what is written down")
    eq(ns.Owed()[ORE], nil)
    eq(ns.Owed()[FANG], 12)
end)

test("the switch lets a purchase go, writes down a late confirmation and stops a sale", function()
    local bags = {}
    for i = 1, 40 do bags[i] = { ORE, 1 } end
    local w = Fake(market({ db = { minGain = 0 }, bags = bags }))
    GulliToolkit = { Register = function(o) W.reg = o end }
    local ns = Load()
    GulliToolkit = nil
    w.ScanAll(ns)
    local belt = find(ns, BELT)
    ns.Click(belt)
    W.reg.pause(true)
    eq(ns.Busy(), false)
    w.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 901)
    eq(#ns.db.history, 1, "bought before the switch, so it is written down")
    eq(ns.Owed()[BELT], 1)
    w.Fire("AUCTION_HOUSE_CLOSED")
    -- switched on at an open auction house and at an open vendor, it starts there
    w.Fire("AUCTION_HOUSE_SHOW")
    eq(ns.atAH, false)
    W.reg.pause(false)
    eq(ns.atAH, true)
    w.Fire("AUCTION_HOUSE_CLOSED")
    ns.Log(ORE, 40, 100, 400)
    arrive(ns, ORE, 40)
    w.Fire("MERCHANT_SHOW")
    ns.Sell()
    local used = #w.used
    assert(used > 0 and used < 40, "the sale runs in steps")
    W.reg.pause(true)
    for _ = 1, 5 do w.RunTimers() end
    eq(#w.used, used, "nothing is sold after the switch")
    eq(ns.Owed()[ORE], 40 - used, "what went before it is counted")
end)

test("while it sells, the counter Merchant reads is up, and it comes down at every end", function()
    GulliJunkShared = { lists = {}, sales = 0 }
    local function start()
        local w = Fake(market({ bags = { { ORE, 20 }, { ORE, 20 } } }))
        local ns = Load()
        ns.Log(ORE, 40, 180, 400)
        arrive(ns, ORE, 40)
        w.Fire("MERCHANT_SHOW")
        local use, seen = C_Container.UseContainerItem, {}
        C_Container.UseContainerItem = function(b, s) seen[#seen + 1] = GulliJunkShared.sales; use(b, s) end
        ns.Sell()
        ns.Sell()
        eq(#seen, 2)
        for _, n in ipairs(seen) do eq(n, 1, "the game sells while the counter is up") end
        eq(GulliJunkShared.sales, 1, "a second press starts no second sale")
        return w
    end
    local w = start()
    for _ = 1, 3 do w.RunTimers() end
    eq(GulliJunkShared.sales, 0, "all sold")
    w = start()
    w.Fire("MERCHANT_CLOSED")
    w.RunTimers()
    eq(GulliJunkShared.sales, 0, "the vendor closed")
    w = start()
    W.reg.pause(true)
    w.RunTimers()
    eq(GulliJunkShared.sales, 0, "switched off")
    -- a vendor that never takes the items: the sale gives up
    w = Fake(market({ bags = { { ORE, 20 } } }))
    local ns = Load()
    ns.Log(ORE, 20, 80, 200)
    arrive(ns, ORE, 20)
    w.Fire("MERCHANT_SHOW")
    C_Container.UseContainerItem = function() end
    ns.Sell()
    for _ = 1, 40 do w.RunTimers() end
    eq(GulliJunkShared.sales, 0, "given up")
    GulliJunkShared = nil
end)

test("a sale counts what went before the vendor closed", function()
    local w = Fake(market({ bags = { { ORE, 20 } } }))
    local ns = Load()
    ns.Log(ORE, 20, 80, 200)
    arrive(ns, ORE, 20)
    w.Fire("MERCHANT_SHOW")
    ns.Sell()
    eq(#w.used, 1)
    w.Fire("MERCHANT_CLOSED")
    w.RunTimers()
    eq(ns.Owed()[ORE], nil, "else the player's own ore would be offered next time")
    eq(ns.db.history[1].sold, 20)
end)

test("broken saved lists are mended and never stop the module", function()
    local good = { at = 99000, id = ORE, n = 5, paid = 20, value = 50, who = "Player-1-0000000A" }
    local w = Fake(market({ db = {
        history = { good, "odd", { id = ORE }, { at = "x", id = ORE, n = 1, paid = 1, value = 1 }, { at = 1, id = ORE, n = 0, paid = 0, value = 0 } },
        owed = { ["Player-1-0000000A"] = { [ORE] = 5, [FANG] = "x", odd = 2 }, x = 5 },
        markets = { a = 5, b = {}, ["Realm|Alliance"] = { at = "x", items = { [ORE] = { 10, 4, 1, "" }, [FANG] = 7, [ROCK] = { "x" }, [BELT] = { 1157, 9 } },
                    mats = { items = 3 } } } } }))
    local ns = Load()
    eq(ns.broken, nil)
    w.Fire("PLAYER_LOGIN")
    eq(#ns.db.history, 1)
    eq(good.sold, 0)
    eq(ns.db.markets.a, nil); eq(ns.db.markets.b, nil)
    eq(ns.Market().items[FANG], nil); eq(ns.Market().items[ROCK], nil)
    eq(ns.Market().mats, nil); eq(ns.Market().at, nil)
    eq(ns.Owed()[ORE], 5); eq(ns.Owed()[FANG], nil)
    ns.History("day"); ns.RealGain(ns.History("all")); ns.ToSell(); ns.Yields()
    ns.Window(); ns.Toggle()
    w.ScanAll(ns)
end)

test("too little money or a busy auction house does not take the deal off the list", function()
    local PACK = 4245
    local w = Fake({ items = { [PACK] = { "Small Silk Pack", 1, 2000, 1, 1 } }, money = 1000000, free = 10,
                     browse = { { PACK, 1500 } }, lots = { [PACK] = { { 501, 1, 1500 } } }, db = { minGain = 0 } })
    local ns = Load()
    w.ScanAll(ns)
    local line = find(ns, PACK)
    Enum = Enum or {}
    local old = Enum.AuctionHouseError
    Enum.AuctionHouseError = { NotEnoughMoney = 0, ItemNotFound = 4 }
    ns.Click(line); w.Fire("AUCTION_HOUSE_SHOW_ERROR", 0)
    eq(line.state, nil); eq(ns.buy.err, "ERR_BUY")
    ns.Click(line); w.Fire("AUCTION_HOUSE_SHOW_ERROR", 4)
    eq(line.state, "gone")
    Enum.AuctionHouseError = old
end)

W.finish()
