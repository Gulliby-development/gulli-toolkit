-- Run from the repository root: lua5.1 tests/craftsmanswrit/test.lua
local W = dofile("tests/craftsmanswrit/wow.lua")
local test, eq = W.test, W.eq

local OGRE = 264011     -- Craftsman's Writ (J, Alchemy): 1 Elixir of Ogre's Strength, quest 94004
local OGRE_ITEM, OGRE_Q = 3391, 94004
local WISDOM = 264012   -- J, 1 Elixir of Wisdom
local WISDOM_ITEM, WISDOM_Q = 3383, 94212
local FROST = 264056    -- E, 1 Frost Protection Potion
local FROST_ITEM = 6050
local SHOT = 264037     -- J, 200 Crafted Solid Shot
local BOOTS = 264052    -- J; made Alliance only below, since the data has no one-sided writ today
local KEY = 264023      -- J, no customer in the data
local SEALED_J, SEALED_E = 262888, 262889
local POUCH_J = 284584

local function writ(id, extra)
    local d = { id = id, rank = "J", rep = 75, item = 1, count = 1, own = 0 }
    for k, v in pairs(extra or {}) do d[k] = v end
    return d
end

-- A price function from a table of { [id] = unit price } (every unit the same) or of ladders.
local function prices(t)
    return function(id, n, skip)
        local p = t[id]
        if type(p) == "table" then
            local sum = 0
            for i = skip + 1, skip + n do
                if not p[i] then return nil end
                sum = sum + p[i]
            end
            return sum / n
        end
        return p
    end
end
local function stock(t) return function(id) return t and t[id] or 0 end end

test("every language has every text", function()
    Fake({})
    W.CheckLocales(Load())
end)

test("the data has 150 writs of three ranks, each with a quest and an item", function()
    Fake({})
    local ns = Load()
    local n, ranks, quests = 0, { J = 0, E = 0, A = 0 }, {}
    for id, d in pairs(ns.WRITS) do
        n = n + 1
        ranks[d[2]] = ranks[d[2]] + 1
        assert(d[1] >= 94000 and d[1] < 95000, "quest of " .. id)
        assert(not quests[d[1]], "quest twice: " .. d[1])
        quests[d[1]] = true
        assert(d[4] > 0 and d[5] > 0, "item of " .. id)
        assert(({ AL = 1, BS = 1, EN = 1, LW = 1, TA = 1 })[d[3]], "profession of " .. id)
        assert(d[6] == nil or d[6] == "A" or d[6] == "H", "side of " .. id)
        if d[8] then assert(d[9] > 0 and d[9] < 100 and d[10] > 0 and d[10] < 100, "spot of " .. id) end
        if d[7] then assert(ns.NPCS[d[7]], "customer name of " .. id) end
    end
    eq(n, 150, "writs")
    eq(ranks.J, 45); eq(ranks.E, 60); eq(ranks.A, 45)
    eq(ns.SEALED[SEALED_J], "J")
    eq(ns.WRITS[SHOT][5], 200, "the Solid Shot writ asks for 200")
end)

test("the plan takes the cheapest writs to the goal", function()
    Fake({})
    local ns = Load()
    local plan = ns.Plan({ need = 150, days = 1,
        writs = { writ(1, { item = 11 }), writ(2, { item = 12 }), writ(3, { item = 13 }) },
        price = prices({ [1] = 100, [2] = 100, [3] = 100, [11] = 500, [12] = 50, [13] = 900 }),
        stock = stock() })
    eq(#plan.lines, 2)
    eq(plan.rep, 150)
    eq(plan.total, 100 + 50 + 100 + 500, "the two cheapest")
    eq(plan.short, 0)
end)

test("a writ is a one-time quest: one copy, and none once it was handed in", function()
    Fake({})
    local ns = Load()
    local input = { need = 525, writs = { writ(1, { item = 11 }) }, price = prices({ [1] = 100, [11] = 100 }), stock = stock() }
    input.days = 3
    local plan = ns.Plan(input)
    eq(#plan.lines, 1, "more days give no second copy")
    eq(plan.lines[1].day, 1)
    eq(plan.short, 450)
    input.writs[1].done = true
    plan = ns.Plan(input)
    eq(#plan.lines, 0, "a writ handed in is never planned again")
end)

test("Special Deliveries: 4000 reputation once 3 more writs are handed in", function()
    Fake({})
    local ns = Load()
    local function input(need, n)
        local ws = {}
        for i = 1, n do ws[i] = writ(i, { item = 10 + i, rep = 175 }) end
        return { need = need, days = 1, writs = ws, bonus = { rep = 4000, after = 3, quest = 100362 },
                 price = prices({ [1] = 100, [2] = 100, [3] = 100, [4] = 100, [11] = 100, [12] = 200, [13] = 300, [14] = 400 }),
                 stock = stock() }
    end
    local plan = ns.Plan(input(4300, 4))
    eq(#plan.lines, 3, "three writs and the quest reach 4300")
    eq(plan.short, 0); eq(plan.rep, 3 * 175 + 4000); eq(plan.bonus.rep, 4000)
    -- a goal the writs alone reach cheaper: no third writ for the quest
    plan = ns.Plan(input(175, 4))
    eq(#plan.lines, 1); eq(plan.bonus, nil)
    -- fewer than three writs to hand in: no quest
    plan = ns.Plan(input(4300, 2))
    eq(#plan.lines, 2); eq(plan.bonus, nil); eq(plan.short, 4300 - 350)
    -- the game: after You're Hired!, the count from the quest log; nothing before it or once done
    Fake({})
    ns = Load()
    eq(ns.Bonus(), nil, "You're Hired! not done")
    W.done[100360] = true
    eq(ns.Bonus().after, 3, "not taken yet: three writs")
    W.log[100362] = true
    C_QuestLog.GetQuestObjectives = function() return { { numFulfilled = 2, numRequired = 3 } } end
    eq(ns.Bonus().after, 1)
    eq(ns.PlanInput().bonus.after, 1)
    W.done[100362] = true
    eq(ns.Bonus(), nil, "done")
end)

test("the bags come first, then the cheapest lot", function()
    Fake({})
    local ns = Load()
    local plan = ns.Plan({ need = 225, writs = { writ(1, { item = 11, own = 1 }), writ(2, { item = 11 }), writ(3, { item = 11 }) },
        price = prices({ [2] = { 100 }, [3] = { 300 }, [11] = { 10, 20, 30 } }), stock = stock({ [11] = 1 }) })
    eq(#plan.lines, 3)
    local l = plan.lines
    eq(l[1].writFrom, "own"); eq(l[1].writ, 0); eq(l[1].itemFrom, "own"); eq(l[1].item, 0)
    local writs = 0
    for _, x in ipairs(l) do writs = writs + x.writ end
    eq(writs, 400, "the two writs not held, each at its own lot")
end)

test("the Coin Pouch is taken off every line, and a writ that pays is always taken", function()
    Fake({})
    local ns = Load()
    local plan = ns.Plan({ need = 75, days = 3, writs = { writ(1, { item = 11 }), writ(2, { item = 12 }), writ(3, { item = 13 }), writ(4, { item = 14 }) },
        price = prices({ [1] = 100, [11] = 100, [2] = 100, [12] = 100, [3] = 100, [13] = 100, [4] = 5000, [14] = 5000 }), stock = stock(),
        pouch = function() return 3000 end })
    -- writs 1 to 3 cost 200 and pay 3000: every one is taken, beyond the goal
    eq(#plan.lines, 3)
    eq(plan.buy, 600); eq(plan.pouch, 9000); eq(plan.total, 600 - 9000)
    eq(plan.profit, 3)
    eq(plan.lines[1].cost, -2800)
end)

test("a Sealed Writ is an estimate at the mean item price of its rank", function()
    Fake({})
    local ns = Load()
    local plan = ns.Plan({ need = 75, days = 1,
        writs = { writ(1, { item = 11 }), writ(2, { item = 12 }) },
        sealed = { { id = SEALED_J, rank = "J", own = 0 } },
        price = prices({ [11] = 100, [12] = 300, [SEALED_J] = 50 }), stock = stock() })
    -- the writs themselves have no price: only the Sealed Writ is on sale
    eq(#plan.lines, 1)
    eq(plan.lines[1].kind, "sealed")
    eq(plan.lines[1].item, 200, "the mean of 100 and 300")
    eq(plan.estimate, true)
end)

test("the goal is the next standing, or the one picked", function()
    Fake({})
    local ns = Load()
    local need, goal = ns.Need({ reaction = 5, value = 4000 }, 0)
    eq(goal, 6); eq(need, 5000)
    need, goal = ns.Need({ reaction = 5, value = 4000 }, 8)
    eq(goal, 8); eq(need, 38000)
    need = ns.Need({ reaction = 8, value = 42500 }, 0)
    eq(need, 0)
end)

test("Today sorts the writs held: ready, missing their item, handed in", function()
    Fake({ bags = { [OGRE] = 1, [OGRE_ITEM] = 1, [WISDOM] = 1 }, done = { [94256] = true } })
    local ns = Load()
    local t = ns.Today()
    eq(t.ready, 1); eq(t.item, 1); eq(t.done, 1)
    eq(t.readyRep, 175)
    local rows = ns.TodayRows()
    eq(rows[1].head, ns.L.GROUP_ready)
    eq(rows[2].s.w.id, OGRE)
    eq(rows[4].s.w.id, WISDOM)
end)

test("a writ handed in says Handed in: it is a one-time quest", function()
    Fake({ bags = { [WISDOM] = 1 }, done = { [WISDOM_Q] = true }, reset = 4 * 3600 + 33 * 60 })
    local ns = Load()
    ns.Toggle()
    eq(ns.DoneText(), "Handed in")
    local found
    for _, l in ipairs(ns.TipLines and ns.TipLines(WISDOM) or {}) do
        if l.right == "Handed in" then found = true; eq(l.rcolor, ns.Skin.BAD, "in red") end
    end
    assert(found, "the tooltip says it was handed in")
    local n, all = ns.HandedIn()
    eq(n, 1); eq(all > 100, true)
end)

test("an Expert writ needs level 20 and an Artisan writ level 35", function()
    Fake({ bags = { [FROST] = 1, [FROST_ITEM] = 1 }, level = 15 })
    local ns = Load()
    eq(ns.LevelOK("J"), true); eq(ns.LevelOK("E"), false); eq(ns.LevelOK("A"), false)
    local input = ns.PlanInput()
    for _, w in ipairs(input.writs) do assert(w.rank == "J", "only Journeyman writs at level 15") end
    local s = ns.StateOf(ns.Writ(FROST))
    eq(s.low, true); eq(s.lead, nil, "the guide does not lead to a writ the character cannot take")
end)

test("Today shows what handing in each held writ costs: the item less its pouch", function()
    Fake({ bags = { [OGRE] = 1 }, bank = { [WISDOM] = 1, [WISDOM_ITEM] = 1 }, prices = { [OGRE_ITEM] = 5000 } })
    local ns = Load()
    local pouch = ns.PouchOf("J")
    local rows = ns.TodayRows()
    local byId, heads = {}, {}
    for _, r in ipairs(rows) do
        if r.s then byId[r.s.w.id] = r elseif r.head then heads[#heads + 1] = r end
    end
    eq(byId[OGRE].s.status, "item")
    eq(byId[OGRE].close.item, 5000)
    eq(byId[OGRE].close.total, 5000 - pouch)
    eq(byId[OGRE].close.estimate, true)
    -- the writ and its item wait in the bank: handing it in only gives the pouch
    eq(byId[WISDOM].s.status, "bank")
    eq(byId[WISDOM].close.total, -pouch)
    eq(heads[1].cost, 5000 - pouch)
    eq(heads[2].cost, -pouch)
    -- the tooltip names it too
    local found
    for _, l in ipairs(ns.TipLines(OGRE)) do if l.left == ns.L.TIP_CLOSE then found = l end end
    eq(found ~= nil, true)
end)

test("a held writ without a price keeps its group's head without a sum", function()
    Fake({ bags = { [OGRE] = 1 } })
    local ns = Load()
    local rows = ns.TodayRows()
    eq(rows[1].cost, nil)
    eq(rows[2].close.total, nil)
end)

test("the writ and item names are asked for at login, only the missing ones", function()
    Fake({ names = { [OGRE] = "Craftsman's Writ: Elixir of Ogre's Strength" } })
    local ns = Load()
    W.requested = {}
    ns.prefetching = nil
    ns.Prefetch()
    -- the requests go out a few at a time
    for _ = 1, 30 do W.RunTimers() end
    eq(W.requested[OGRE], nil)
    eq(W.requested[OGRE_ITEM], true)
    eq(W.requested[SEALED_J], true)
    eq(W.requested[POUCH_J], true)
end)

test("the Writs tab sorts the best gain first and the writs without a price last", function()
    Fake({ prices = { [OGRE] = 100, [OGRE_ITEM] = 100, [WISDOM] = 90000, [WISDOM_ITEM] = 90000,
                      [FROST] = 100, [FROST_ITEM] = 50000 } })
    local ns = Load()
    local rows = ns.WritRows(nil, "gain")
    eq(rows[1].id, OGRE)
    local at = {}
    for i, w in ipairs(rows) do at[w.id] = i end
    eq(at[FROST] < at[WISDOM], true)
    eq(at[WISDOM] < at[SHOT], true) -- no price for the shot: at the end
    local plain = ns.WritRows(nil, "prof")
    eq(plain[1].id, ns.Writs()[1].id)
end)

test("a writ taken into the log needs no writ item", function()
    Fake({ log = { [OGRE_Q] = true }, bags = { [OGRE_ITEM] = 1 } })
    local ns = Load()
    eq(ns.StateOf(ns.Writ(OGRE)).status, "ready")
end)

test("the other side's writs are left out", function()
    -- AllTheThings opened every writ to both sides (2026-12-09): mark one for the rule
    Fake({ faction = "Horde" })
    local ns = Load()
    ns.WRITS[BOOTS][6] = "A"
    for _, w in ipairs(ns.Writs()) do assert(w.id ~= BOOTS, "an Alliance writ for the Horde") end
    Fake({ faction = "Alliance" })
    ns = Load()
    ns.WRITS[BOOTS][6] = "A"
    local found
    for _, w in ipairs(ns.Writs()) do if w.id == BOOTS then found = true end end
    assert(found, "the Alliance writ")
end)

test("Calculate plans from the game, and the bank counts only with its switch", function()
    Fake({ rep = { 5, 8925 }, bank = { [OGRE] = 1, [OGRE_ITEM] = 1 },
           prices = { [OGRE] = 50000, [OGRE_ITEM] = 50000, [WISDOM] = 10000, [WISDOM_ITEM] = 10000 },
           db = { days = 1, sealed = false } })
    local ns = Load()
    local plan = ns.Calculate()
    eq(plan.need, 75)
    eq(#plan.lines, 1)
    eq(plan.lines[1].id, OGRE, "the bank's writ and item are free")
    eq(plan.lines[1].writFrom, "own")
    ns.SetPref("bank", false)
    eq(ns.stale, true, "a change marks the plan outdated")
    plan = ns.Calculate()
    eq(plan.lines[1].id, WISDOM)
    eq(ns.stale, nil)
end)

test("buying: price, then purchase, in two clicks, and the history pays it", function()
    Fake({ rep = { 5, 8925 }, prices = { [WISDOM] = 100, [WISDOM_ITEM] = 200 }, db = { days = 1, sealed = false, live = false } })
    local ns = Load()
    W.Fire("AUCTION_HOUSE_SHOW")
    ns.Calculate()
    eq(#ns.buy.queue, 2)
    local first = ns.Current().id
    ns.BuyClick()
    eq(W.calls[1], "start " .. first .. " 1")
    W.Fire("COMMODITY_PRICE_UPDATED", 150, 150)
    eq(ns.buy.phase, "ready")
    ns.BuyClick()
    eq(W.calls[2], "buy " .. first .. " 1")
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(ns.buy.i, 2)
    ns.BuyClick()
    W.Fire("COMMODITY_PRICE_UPDATED", 200, 200)
    ns.BuyClick()
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(ns.buy.phase, "done")
    eq(ns.buy.spent, 350)
    local e = ns.TurnedIn(WISDOM_Q)
    eq(e.paid, 350)
    eq(e.rep, 175)
    eq(#ns.db.history, 1)
    local _, sum = ns.History("all")
    eq(sum.count, 1)
end)

-- One writ of Elixir of Wisdom, made to ask for three elixirs here (WoW Forever's writs ask for
-- one; the Solid Shot writ for 200): the writ and the elixirs are sold one auction at a time.
local function threeDays(extra)
    local spec = { rep = { 5, 8825 }, prices = { [WISDOM] = 100, [WISDOM_ITEM] = 200 },
                   db = { sealed = false, live = false },
                   auctions = { [WISDOM] = { { 11, 120 }, { 12, 130 }, { 13, 140 } },
                                [WISDOM_ITEM] = { { 21, 200, 2 }, { 22, 210 }, { 23, 220 } } } }
    for k, v in pairs(extra or {}) do spec[k] = v end
    Fake(spec)
    local ns = Load()
    ns.WRITS[WISDOM][5] = 3
    W.Fire("AUCTION_HOUSE_SHOW")
    ns.Calculate()
    return ns
end

test("the plan is bought in steps: a writ type a step, its writ first, then its item", function()
    local ns = threeDays({ bags = { [WISDOM_ITEM] = 1 } })
    eq(#ns.buy.steps, 1)
    local s = ns.buy.steps[1]
    eq(s.copies, 1)
    eq(s.writ.n, 1)
    eq(s.item.n, 2, "the elixir in the bags is one less to buy")
    local n = ns.StepNodes(s)
    eq(n.writ.done, 0); eq(n.item.done, 0, "a node is a whole copy: two elixirs still missing")
    eq(ns.Current().part, "writ")
    eq(ns.ShoppingList(ns.plan)[2].n, 2)
end)

test("items that are no commodity: one click finds the lot, then one click a unit", function()
    local ns = threeDays({ status = { [WISDOM] = 1, [WISDOM_ITEM] = 1 } })
    ns.BuyClick()
    eq(W.itemSearches[1], WISDOM, "the first click searches the writ's auctions")
    W.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = WISDOM })
    eq(ns.buy.phase, "ready")
    ns.BuyClick()
    eq(W.bids[1], "11 120")
    W.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 11)
    eq(ns.StepNodes(ns.buy.steps[1]).writ.done, 1)
    eq(ns.Current().part, "item")
    ns.BuyClick()
    W.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = WISDOM_ITEM })
    for i = 1, 3 do
        ns.BuyClick()
        eq(W.bids[1 + i], (20 + i) .. " " .. (190 + 10 * i))
        W.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 20 + i)
        if i == 1 then
            -- that row held two: its rest has a new id, so the results held are old
            eq(ns.buy.phase, "quote"); eq(#W.itemSearches, 3, "searched again at once")
            W.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = WISDOM_ITEM })
        end
        if i < 3 then eq(ns.buy.phase, "ready", "the next lot is ready at once, without the one just bought") end
    end
    eq(#W.itemSearches, 3, "no search while the results still have lots")
    eq(ns.buy.phase, "done")
    eq(ns.buy.bought, 4)
    eq(ns.buy.spent, 120 + 200 + 210 + 220)
end)

test("a row of several units: its rest is bought under its new id, never the dearer row", function()
    local lots = { [WISDOM] = { { 11, 120 } }, [WISDOM_ITEM] = { { 21, 200, 3 }, { 30, 900 } } }
    local ns = threeDays({ status = { [WISDOM] = 1, [WISDOM_ITEM] = 1 }, bags = { [WISDOM] = 1 }, auctions = lots })
    local item = { itemID = WISDOM_ITEM }
    ns.BuyClick(); W.Fire("ITEM_SEARCH_RESULTS_UPDATED", item)
    ns.BuyClick(); eq(W.bids[1], "21 200")
    W.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 21)
    eq(ns.buy.phase, "quote", "searched again, no click on the dearer row")
    W.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = WISDOM })
    eq(ns.buy.phase, "quote", "another item's answer says nothing")
    W.auctions[WISDOM_ITEM] = { { 22, 200, 2 }, { 30, 900 } }
    W.Fire("ITEM_SEARCH_RESULTS_UPDATED", item)
    ns.BuyClick(); eq(W.bids[2], "22 200")
    -- refused: someone took a unit first, so the row has a new id once more
    W.Fire("AUCTION_HOUSE_SHOW_ERROR"); eq(ns.buy.err, "ERR_GONE")
    ns.BuyClick(); eq(ns.buy.phase, "quote", "the next click searches")
    W.auctions[WISDOM_ITEM] = { { 23, 200, 2 }, { 30, 900 } }
    -- that search is never answered: the results held are still old
    W.RunTimers(); eq(ns.buy.err, "ERR_NO_ANSWER")
    local n = #W.itemSearches
    ns.BuyClick(); eq(#W.itemSearches, n + 1); eq(ns.buy.phase, "quote")
    W.Fire("ITEM_SEARCH_RESULTS_UPDATED", item)
    ns.BuyClick(); eq(W.bids[3], "23 200")
    -- no answer, and the new search still has that id: nothing was bought of it, so it is offered
    W.RunTimers()
    ns.BuyClick(); W.Fire("ITEM_SEARCH_RESULTS_UPDATED", item)
    eq(ns.buy.quote.auction, 23, "not the dearer row")
end)

test("a lot sold to someone else: the next click takes the next one", function()
    local ns = threeDays({ status = { [WISDOM] = 1, [WISDOM_ITEM] = 1 } })
    ns.BuyClick()
    W.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = WISDOM })
    ns.BuyClick()
    W.Fire("AUCTION_HOUSE_SHOW_ERROR")
    eq(ns.buy.err, "ERR_GONE")
    ns.BuyClick()
    eq(ns.buy.phase, "ready")
    eq(ns.buy.quote.auction, 12)
end)

test("an item the client does not know yet: no commodity, so it is searched as an item", function()
    local ns = threeDays()
    ns.BuyClick()
    eq(W.calls[1], "start " .. WISDOM .. " 1")
    W.Fire("COMMODITY_PRICE_UNAVAILABLE")
    eq(ns.buy.err, nil)
    eq(W.itemSearches[1], WISDOM)
    W.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = WISDOM })
    eq(ns.buy.phase, "ready")
end)

test("a busy auction house: the click waits instead of failing", function()
    local ns = threeDays({ status = { [WISDOM] = 1 } })
    W.throttled = true
    ns.BuyClick()
    eq(ns.buy.err, "ERR_WAIT")
    eq(ns.buy.phase, "idle")
    W.throttled = false
    ns.BuyClick()
    eq(ns.buy.phase, "quote")
end)

test("a commodity of several units is bought at once, and the step's nodes fill", function()
    local ns = threeDays({ status = { [WISDOM] = 2, [WISDOM_ITEM] = 2 } })
    ns.BuyClick()
    W.Fire("COMMODITY_PRICE_UPDATED", 110, 110)
    ns.BuyClick()
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(ns.Current().part, "item")
    ns.BuyClick()
    eq(W.calls[3], "start " .. WISDOM_ITEM .. " 3")
    W.Fire("COMMODITY_PRICE_UPDATED", 200, 600)
    ns.BuyClick()
    eq(W.calls[4], "buy " .. WISDOM_ITEM .. " 3")
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(ns.StepNodes(ns.buy.steps[1]).item.done, 1)
end)

test("Recalculate at the auction house reads every lot again; away from it no lot counts", function()
    Fake({ rep = { 5, 8925 }, prices = { [WISDOM] = 100, [WISDOM_ITEM] = 200 }, db = { days = 1, sealed = false },
           lots = { [WISDOM] = { { 100, 5 } }, [WISDOM_ITEM] = {} } })
    local ns = Load()
    ns.lots[WISDOM_ITEM] = { t = time(), l = {} } -- read earlier: sold out
    local plan = ns.Calculate()
    eq(#plan.lines, 1, "away from the auction house the old lots say nothing")
    W.Fire("AUCTION_HOUSE_SHOW") -- plans anew, as Recalculate does
    local n = W.AnswerSearches()
    assert(n >= 2, "both lots read again, got " .. n)
    eq(#ns.plan.lines, 0, "the elixir is sold out now, never free")
end)

test("the Writs search finds by every word: name, item, trade and zone", function()
    Fake({})
    local ns = Load()
    local w = ns.Writ(OGRE)
    eq(ns.WritMatches(w, ""), true)
    local spot = ns.Spot(w)
    if spot then
        local zone = ns.ZoneName(spot.map)
        eq(ns.WritMatches(w, zone:upper()), true)
    end
    eq(ns.WritMatches(w, "alchemy"), true)
    eq(ns.WritMatches(w, "alchemy nothinglikethis"), false)
    eq(ns.Fold("RÜSTUNG ÉPÉE ŁUK ŻÓŁTY ЁЛКА ×"), "rüstung épée łuk żółty ёлка ×", "accented letters in any case")
    local all, some = #ns.WritRows(nil, "prof", ""), #ns.WritRows(nil, "prof", "alchemy")
    assert(some > 0 and some < all, "the search narrows the list")
    eq(ns.Fold("ХИНТЕРЛАНД"), "хинтерланд")
end)

test("the Buy button never works away from the auction house or while paused", function()
    Fake({ rep = { 5, 8925 }, prices = { [WISDOM] = 100, [WISDOM_ITEM] = 200 }, db = { days = 1, sealed = false } })
    local ns = Load()
    ns.Calculate()
    ns.BuyClick()
    eq(#W.calls, 0)
    W.Fire("AUCTION_HOUSE_SHOW")
    ns.alone.pause(true)
    ns.BuyClick()
    eq(#W.calls, 0)
end)

test("the window closes its auction work when the player walks away", function()
    Fake({})
    local ns = Load()
    W.Fire("AUCTION_HOUSE_SHOW")
    eq(ns.atAH, true)
    W.Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 21)
    eq(ns.atAH, false)
end)

test("a paused module does not react to the auction house", function()
    Fake({ bags = { [OGRE] = 1 } })
    local ns = Load()
    ns.alone.pause(true)
    local calls, searches = #W.calls, #(W.searches or {})
    W.Fire("AUCTION_HOUSE_SHOW")
    eq(#W.calls, calls, "paused: nothing asked"); eq(#(W.searches or {}), searches)
    assert(not (ns.Shown and ns.Shown()), "paused: no window")
    eq(ns.TipLines(OGRE), nil, "no tooltip lines while paused")
end)

test("an opened Coin Pouch teaches what it holds", function()
    Fake({ bags = { [POUCH_J] = 2 } })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    W.Fire("LOOT_OPENED")
    W.bags[POUCH_J] = 1
    W.money = W.money + 5000
    W.Fire("PLAYER_MONEY")
    local avg, n = ns.PouchAvg("J")
    eq(n, 1)
    eq(avg, math.floor((10 * ns.POUCH_AVG.J + 5000) / 11 + 0.5))
    eq(ns.Today().pouchGold, 5000)
    ns.SetPref("pouch", false)
    eq(ns.PouchOf("J"), 0, "the switch takes the pouch out of the plan")
end)

test("pouches noted before the hotfix of 2026-12-08 are dropped once", function()
    Fake({ db = { pouches = { J = { n = 40, total = 40 * 3490 } } } })
    local ns = Load()
    local _, n = ns.PouchAvg("J")
    eq(n, 0, "the old pouches held far less")
    eq(ns.db.pouchV, ns.POUCH_V)
    ns.db.pouches.J = { n = 1, total = 7000 }
    W.Fire("ADDON_LOADED", "Gulli-CraftsmansWrit")
    eq(select(2, ns.PouchAvg("J")), 1, "only once")
end)

test("money from a vendor is no pouch", function()
    Fake({ bags = { [POUCH_J] = 2 } })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    W.Fire("MERCHANT_SHOW")
    W.Fire("LOOT_OPENED")
    W.bags[POUCH_J] = 1
    W.money = W.money + 5000
    W.Fire("PLAYER_MONEY")
    local _, n = ns.PouchAvg("J")
    eq(n, 0)
end)

test("the Diplomat bonus is learned from the reputation a turn-in gives", function()
    Fake({ rep = { 5, 4000 } })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    ns.TurnedIn(OGRE_Q)
    W.rep = { 5, 4000 + 189 }
    W.Fire("UPDATE_FACTION")
    eq(ns.Mult(), 1.08)
    eq(ns.db.history[1].rep, 189)
end)

test("a customer the data lacks is learned at the turn-in, never from a secret name", function()
    Fake({ map = 1453, x = 0.5, y = 0.4 })
    local ns = Load()
    issecretvalue = function(v) return v == "SECRET" end
    local real = UnitName
    UnitName = function(u) if u == "npc" then return "SECRET" end return real(u) end
    ns.TurnedIn(264023 - 264023 + 94223)
    local s = ns.db.spots[94223]
    eq(s.map, 1453)
    eq(s.name, nil, "the secret name is not kept")
    UnitName = function(u) if u == "npc" then return "Smith" end return real(u) end
    ns.TurnedIn(94223)
    eq(ns.Customer(ns.Writ(KEY)), "Smith")
    issecretvalue = nil
end)

test("old name keys move to the character's GUID once; an empty realm changes nothing (audit A2)", function()
    local G = "Player-1-0000000A"
    Fake({ realm = "", db = { realm = "Realm", chars = { ["Tester-"] = { side = "A", writs = { [OGRE] = 3 } } },
                              lots = { ["Tester-Realm"] = { [OGRE] = { { 1, 500 } } }, ["Tester-"] = { [OGRE] = { { 2, 800 } } } } } })
    local ns = Load()
    eq(ns.CharKey(), G)
    eq(ns.db.chars["Tester-"], nil)
    eq(ns.db.chars[G].writs[OGRE], 3)
    eq(#ns.db.lots[G][OGRE], 2, "the lots of both old keys join")
    eq(ns.db.lots["Tester-Realm"], nil)
    W.Fire("PLAYER_ENTERING_WORLD")
    eq(#ns.db.lots[G][OGRE], 2, "moved once, not again")
    eq(ns.db.chars[G].realm, "Realm", "the last realm seen stands in")
end)

test("two characters of one first name keep their own entries (audit A2)", function()
    Fake({ name = "Bullet", surname = "Rainy", guid = "Player-1-000000B1", bags = { [OGRE] = 1 } })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    ns.AddLot(OGRE_ITEM, 1, 100)
    Fake({ name = "Bullet", surname = "Storm", guid = "Player-1-000000B2", db = GulliCraftsmansWritDB })
    ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    eq(ns.db.lots["Player-1-000000B2"], nil, "the other Bullet's lots are not this one's")
    eq(ns.db.chars["Player-1-000000B1"].name, "Bullet Rainy")
    local found
    for _, l in ipairs(ns.TipLines(OGRE)) do if l.group == "stock" and l.left == "Bullet Rainy" then found = l.right end end
    eq(found, "1", "the other Bullet shows by its whole name")
end)

test("other characters' writs show in the tooltip", function()
    Fake({ db = { chars = { ["Alt-Realm"] = { side = "A", class = "MAGE", writs = { [OGRE] = 2 }, items = {} } } } })
    local ns = Load()
    local found
    for _, l in ipairs(ns.TipLines(OGRE)) do if l.group == "stock" and l.left == "Alt" then found = l.right end end
    eq(found, "2")
end)

test("tooltip lines for a writ, a Sealed Writ, a pouch and a needed item", function()
    Fake({ names = { [OGRE] = "Craftsman's Writ: Elixir of Ogre's Strength", [OGRE_ITEM] = "Elixir of Ogre's Strength" },
           bags = { [OGRE_ITEM] = 1 }, prices = { [OGRE] = 1000, [OGRE_ITEM] = 1000 } })
    local ns = Load()
    local lines = ns.TipLines(OGRE)
    eq(lines[1].group, "quest")
    eq(lines[2].rcolor, ns.Skin.GOOD, "the item is in the bags")
    assert(lines[4] and lines[4].group == "quest", "the customer")
    local price
    for _, l in ipairs(lines) do if l.group == "price" then price = l end end
    assert(price, "the cost per 100 reputation")
    eq(#ns.TipLines(SEALED_J), 2)
    eq(ns.TipLines(POUCH_J)[1].group, "price")
    local item = ns.TipLines(OGRE_ITEM)
    eq(item[1].left, ns.Skin.Cap(ns.L.TIP_FOR_WRIT:format("Elixir of Ogre's Strength")))
    eq(ns.TipLines(12345), nil, "an item no writ asks for")
    ns.SetPref("tooltip", false)
    eq(ns.TipLines(OGRE), nil)
end)

test("the guide pins the nearest customer and takes over another module's guide", function()
    Fake({ bags = { [OGRE] = 1, [OGRE_ITEM] = 1, [WISDOM] = 1, [WISDOM_ITEM] = 1 }, map = 1416, x = 0.38, y = 0.61,
           log = { [OGRE_Q] = true, [WISDOM_Q] = true } })
    local ns = Load()
    local stopped
    GulliHUD = GulliHUD or {}
    GulliHUD.guide = { owner = "WorthIt", stop = function() stopped = true end }
    assert(ns.StartGuide(), "two writs are ready")
    eq(stopped, true)
    eq(GulliHUD.guide.owner, "CraftsmansWrit")
    eq(#ns.stops, 2)
    eq(ns.stop.spot.map, 1416, "the customer in the player's zone first")
    eq(W.waypoints[1].map, 1416)
    eq(#W.opened, 0, "a pin the guide sets opens no map")
    eq(#ns.TrackerItems(), 2)
    ns.StopGuide()
    eq(GulliHUD.guide, nil)
    eq(W.way, nil, "its own pin goes with it")
    assert(ns.StartGuide())
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(1416, 0.1, 0.2))
    ns.StopGuide()
    eq(W.way.x, 0.1, "a waypoint the player set since stays")
end)

test("the guide walks the customers in a route from the player, one after another", function()
    local ASH, ASH_ITEM, ASH_Q = 264013, 3385, 94213
    Fake({ bags = { [OGRE] = 1, [OGRE_ITEM] = 1, [WISDOM] = 1, [WISDOM_ITEM] = 1, [ASH] = 1, [ASH_ITEM] = 1,
                    [KEY] = 1, [15869] = 1 }, map = 1416, x = 0.38, y = 0.61,
           log = { [OGRE_Q] = true, [WISDOM_Q] = true, [ASH_Q] = true, [94223] = true } })
    local ns = Load()
    assert(ns.StartGuide())
    local keys = {}
    for _, st in ipairs(ns.stops) do keys[#keys + 1] = st.spot and st.spot.map or "?" end
    eq(table.concat(keys, " "), "1416 1417 1440 ?", "here, the same continent, Kalimdor, unknown last")
    local i, of = ns.GuideStep()
    eq(i, 1); eq(of, 4)
    local items, more = ns.TrackerItems()
    eq(items[1].n, 1); eq(items[4].n, 4); eq(more, 0)
    eq(items[4].note, ns.L.TR_NOSPOT, "a customer with no place says so")
    W.done[OGRE_Q] = true
    W.Fire("QUEST_TURNED_IN", OGRE_Q)
    eq(ns.stop.spot.map, 1417, "the next customer after a hand-in")
    eq(W.waypoints[#W.waypoints].map, 1417)
    i, of = ns.GuideStep()
    eq(i, 2); eq(of, 4)
    eq(ns.TrackerItems()[1].n, 2)
    -- walking somewhere else does not change the order
    W.Fire("ZONE_CHANGED_NEW_AREA")
    eq(ns.stop.spot.map, 1417)
    for _, q in ipairs({ WISDOM_Q, ASH_Q }) do W.done[q] = true; W.Fire("QUEST_TURNED_IN", q) end
    eq(ns.stop.spot, nil, "only the customer with no known spot is left")
    eq(W.way, nil, "the pin of the customer before is gone")
    W.done[94223] = true; W.Fire("QUEST_TURNED_IN", 94223)
    eq(ns.Guiding(), false, "the guide ends with the last customer")
end)

test("what was bought at the auction house counts for the guide, the mailbox is not waited for", function()
    Fake({ bags = {} })
    local ns = Load()
    eq(ns.StartGuide(), false)
    ns.NoteMailed(OGRE, 1)
    ns.NoteMailed(OGRE_ITEM, 1)
    local s = ns.StateOf(ns.Writ(OGRE))
    eq(s.lead, true); eq(s.fetch, "mail"); eq(s.status, "none")
    eq(ns.Today().lead, 1)
    assert(ns.StartGuide(), "bought is enough")
    eq(ns.TrackerItems()[1].note, ns.L.TR_FETCH_MAIL)
    -- taken from the mailbox: nothing on the way any more
    W.bags[OGRE], W.bags[OGRE_ITEM] = 1, 1
    ns.Invalidate()
    s = ns.StateOf(ns.Writ(OGRE))
    eq(s.status, "ready"); eq(s.fetch, nil); eq(ns.OnTheWay(OGRE), 0)
    eq(next(ns.db.mail[ns.CharKey()]), nil, "the entries go once the items came")
    -- an item in the bank: the guide leads, with a note to take it first
    W.bags[OGRE_ITEM], W.bank[OGRE_ITEM] = nil, 1
    ns.Invalidate()
    s = ns.StateOf(ns.Writ(OGRE))
    eq(s.lead, true); eq(s.fetch, "bank")
    ns.StopGuide()
end)

test("a writ whose item is neither owned nor bought keeps the guide's line quiet", function()
    Fake({ bags = { [OGRE] = 1, [WISDOM] = 1, [WISDOM_ITEM] = 1 } })
    local ns = Load()
    local t = ns.Today()
    eq(t.lead, 1); eq(t.short, 1)
end)

test("no guide without a writ ready", function()
    Fake({ bags = { [OGRE] = 1 } })
    local ns = Load()
    eq(ns.StartGuide(), false)
end)

test("the window builds every tab, with a plan and without", function()
    Fake({ bags = { [OGRE] = 1, [OGRE_ITEM] = 1, [SEALED_E] = 1 }, rep = { 5, 8800 },
           prices = { [WISDOM] = 100, [WISDOM_ITEM] = 100, [FROST] = 300, [FROST_ITEM] = 50 } })
    local ns = Load()
    local w = ns.Window()
    w:Show()
    for i = 1, 5 do ns.ShowTab(i) end
    ns.Calculate()
    ns.ShowTab(2)
    ns.Refresh()
    local rows = ns.PlanRows(ns.plan)
    assert(#rows > 0)
    assert(ns.LineParts(ns.plan.lines[1]):find("pouch", 1, true), "every line shows its pouch")
    eq(ns.CostText(-500):sub(1, 1) ~= "", true)
    eq(ns.CostText(500, true):find("~", 1, true), nil)
    eq(ns.CostText(500):find(ns.Skin.Hex(ns.Skin.BAD) .. "-", 1, true) ~= nil, true)
    W.Fire("AUCTION_HOUSE_SHOW")
    ns.MoveTracker(true)
    assert(ns.TrackerFrame(), "the tracker for the Unlock mode")
    ns.MoveTracker(false)
end)

test("a long plan is calculated over several frames, with its share for the bar", function()
    local prices = {}
    Fake({ rep = { 5, 3000 }, db = { days = 13, goal = 7, sealed = true, sealedOff = true, live = false }, prices = prices })
    local ns = Load()
    for id, d in pairs(ns.WRITS) do prices[id] = 20000 + id % 97 * 1000; prices[d[4]] = 5000 + d[4] % 53 * 2000 end
    -- the game's frame clock: each look at it is a millisecond later
    local ms = 0
    debugprofilestop = function() ms = ms + 1; return ms end
    local w = ns.Window()
    w:Show()
    ns.ShowTab(2)
    eq(ns.Calculate(), nil)
    local running, share = ns.Calculating()
    eq(running, true)
    eq(ns.plan, nil)
    -- the job's frame steps it each frame
    local frames, last = 0, share
    while ns.Calculating() and frames < 10000 do
        for _, g in ipairs(W.frames) do
            local fn = rawget(g, "_OnUpdate")
            if fn then fn(g, 0.016) end
        end
        frames = frames + 1
        local _, now = ns.Calculating()
        if ns.Calculating() then assert(now >= last, "the bar only moves forward"); last = now end
    end
    debugprofilestop = nil
    eq(ns.Calculating(), false)
    assert(frames > 3, "it took several frames: " .. frames)
    assert(ns.plan and #ns.plan.lines > 0, "the plan came at the end")
end)

test("the window reads the bags and prices once until they change", function()
    Fake({ bags = { [OGRE] = 1 }, prices = { [OGRE_ITEM] = 100 } })
    local ns = Load()
    local a = ns.States()
    eq(ns.States() == a, true)
    W.Fire("BAG_UPDATE_DELAYED")
    eq(ns.States() == a, false)
end)

test("the module registers for the hub with its window and its tracker", function()
    Fake({})
    local ns = Load()
    local a = ns.alone
    eq(a.key, "CraftsmansWrit")
    eq(a.slash, "/gcw")
    assert(a.window() == ns.Window())
    eq(a.frames[1].key, "tracker")
    assert(a.frames[1].frame())
    assert(#a.options >= 3)
    for _, o in ipairs(a.options) do assert(o.label and o.icon, "option") end
end)

-- ---------- the pinned plan ----------

local MANA, MANA_ITEM, MANA_Q = 264013, 3385, 94213
local DAY = 86400
-- a game day on; a writ handed in stays handed in (a one-time quest)
local function nextDay() W.now = W.now + DAY end
local function handIn(q) W.done[q] = true; W.Fire("QUEST_TURNED_IN", q) end
local function buyOne(ns)
    ns.BuyClick()
    W.Fire("COMMODITY_PRICE_UPDATED", 120, 120)
    ns.BuyClick()
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
end
-- Three Journeyman writs, 525 reputation to the next standing: the plan takes all three.
local function threeWrits(extra)
    local spec = { rep = { 5, 8475 }, db = { sealed = false, live = false },
                   prices = { [OGRE] = 100, [OGRE_ITEM] = 150, [WISDOM] = 100, [WISDOM_ITEM] = 200,
                              [MANA] = 100, [MANA_ITEM] = 250 } }
    for k, v in pairs(extra or {}) do spec[k] = v end
    Fake(spec)
    local ns = Load()
    W.Fire("AUCTION_HOUSE_SHOW")
    ns.Calculate()
    return ns
end
local function copyOf(pin, id)
    for _, c in ipairs(pin.copies) do if c.id == id and not c.dropped then return c end end
end
local FROST_Q = 0 -- set below from the data

test("a plan pins itself at the first purchase, and Undo keeps it off for the session", function()
    local ns = threeWrits()
    eq(ns.PinFor(), nil)
    local toasts = {}
    ns.Skin.Toast = function(o) toasts[#toasts + 1] = o end
    buyOne(ns)
    local pin = ns.PinFor()
    assert(pin, "pinned by the purchase")
    eq(#pin.copies, 3)
    for _, c in ipairs(pin.copies) do eq(c.p, 1, "every writ on the first day") end
    eq(toasts[1].buttons[1].text, ns.L.UNDO)
    toasts[1].buttons[1].onClick()
    eq(ns.PinFor(), nil, "Undo takes it away")
    buyOne(ns)
    eq(ns.PinFor(), nil, "and it does not pin again this session")
    eq(ns.PinNow() ~= nil, true, "the pin button still pins")
end)

test("the switch stops the plan from pinning itself, and keeps the plan up to date", function()
    local ns = threeWrits()
    ns.Skin.Toast = function() end
    ns.SetPref("autoPin", false)
    eq(ns.stale, nil, "the switch does not make the plan outdated")
    buyOne(ns)
    eq(ns.PinFor(), nil, "no pin by a purchase")
    handIn(WISDOM_Q)
    eq(ns.PinFor(), nil, "no pin by a hand-in")
    ns.SetPref("autoPin", true)
end)

test("a plan pins itself at the first hand-in of one of its writs", function()
    local ns = threeWrits()
    ns.Skin.Toast = function() end
    FROST_Q = ns.Writ(FROST).quest
    handIn(FROST_Q)
    eq(ns.PinFor(), nil, "a writ the plan does not have pins nothing")
    handIn(WISDOM_Q)
    local pin = ns.PinFor()
    assert(pin, "pinned by the hand-in")
    eq(copyOf(pin, WISDOM).done.day, 1, "and its copy is done")
    eq(pin.off or 0, 0, "the hand-in counts for the plan, not beside it")
end)

test("what is not handed in moves on a day, Do not catch up drops it", function()
    local ns = threeWrits()
    local pin = ns.PinNow()
    eq(ns.PinDay(pin), 1)
    handIn(WISDOM_Q)
    local v = ns.PinView(pin)
    eq(v.doneToday, 1); eq(v.ofToday, 3)
    nextDay()
    ns.PinFor()
    v = ns.PinView(pin)
    eq(v.today, 2)
    eq(pin.days[1].n, 3); eq(pin.days[1].done, 1)
    eq(#v.miss, 2, "yesterday's two writs are missed")
    eq(v.missYesterday.n, 2)
    eq(copyOf(pin, OGRE).day, 2, "a missed writ moves to today")
    eq(v.behindN, 2)
    eq(ns.PinNoCatchUp(pin), 2)
    v = ns.PinView(pin)
    eq(copyOf(pin, OGRE), nil, "dropped")
    eq(#v.miss, 0)
    eq(pin.days[1].done, 1, "the frozen day still says what happened")
    eq(ns.PinDays(pin)[1].miss, 2)
end)

test("a writ handed in without the plan knowing is done, and copies of a pin made before the hotfix go", function()
    local ns = threeWrits()
    local pin = ns.PinNow()
    pin.copies[#pin.copies + 1] = { kind = "writ", id = WISDOM, quest = WISDOM_Q, k = 2, p = 2, day = 2, rep = 175 }
    W.done[OGRE_Q] = true
    ns.PinFor()
    eq(copyOf(pin, OGRE).done ~= nil, true, "seen done")
    local n = 0
    for _, c in ipairs(pin.copies) do if c.id == WISDOM and c.dropped then n = n + 1 end end
    eq(n, 1, "a second copy of one writ leaves the plan")
    W.Fire("QUEST_TURNED_IN", OGRE_Q)
    eq(pin.off or 0, 0, "the late event is the same hand-in")
end)

test("a hand-in the plan does not have counts its reputation; the goal reached ends the plan", function()
    local ns = threeWrits()
    local pin = ns.PinNow()
    eq(ns.PinHandIn(ns.Writ(FROST)), nil)
    eq(pin.off, 1)
    W.rep = { 6, 9000 }
    eq(ns.PinFor(), nil, "the goal is reached")
    assert(pin.finished and pin.result, "kept as finished, with its result")
    local run, done = ns.PinRows()
    eq(#run, 0); eq(#done, 1)
    eq(ns.PinNow() ~= nil, true, "a new plan can be pinned")
end)

test("one running plan per character; Recalculate prices keeps the steps", function()
    local ns = threeWrits()
    local pin = ns.PinNow()
    eq(ns.PinNow(), nil, "a second plan of the same character")
    local ids = {}
    for i, c in ipairs(pin.copies) do ids[i] = c.id .. ":" .. c.p end
    W.prices[WISDOM_ITEM] = 400
    ns.PinRecalc()
    assert(pin.priced, "prices were read")
    for i, c in ipairs(pin.copies) do eq(c.id .. ":" .. c.p, ids[i], "the steps stay") end
    local buys = ns.PinBuys(pin, "all")
    local item
    for _, l in ipairs(buys.lines) do if l.id == WISDOM_ITEM then item = l end end
    eq(item.left, 1)
    eq(item.dear ~= nil, true, "dearer than the plan")
    eq(buys.left > buys.planLeft, true)
end)

test("the purchases give the bags to the copies, and the Buy button works through the pin", function()
    local ns = threeWrits({ bags = { [WISDOM_ITEM] = 1 } })
    local pin = ns.PinNow()
    local today = ns.PinBuys(pin, "today")
    local writ, item
    for _, l in ipairs(today.lines) do if l.id == WISDOM then writ = l elseif l.id == WISDOM_ITEM then item = l end end
    eq(writ.need, 1); eq(writ.left, 1)
    eq(item.have, 1); eq(item.left, 0, "the elixir is in the bags")
    ns.db.pinScope = "all"
    ns.ResetBuy()
    eq(#ns.buy.steps, 3)
end)

test("Is there a cheaper plan: the same plan again is about the same, Go over keeps what was done", function()
    local ns = threeWrits()
    local pin = ns.PinNow()
    handIn(WISDOM_Q)
    W.rep = { 5, 8650 }
    ns.PinCompareStart()
    assert(ns.fresh, "the calculation aside")
    eq(ns.plan ~= ns.fresh, true, "the plan of the Plan tab stays")
    local c = ns.PinCompare(pin, ns.fresh)
    eq(c.mine.n, 2)
    eq(c.verdict, "same")
    ns.PinSwitch()
    eq(ns.compare, nil)
    local done, open = 0, 0
    for _, x in ipairs(pin.copies) do
        if not x.dropped then if x.done then done = done + 1 else open = open + 1 end end
    end
    eq(done, 1, "the hand-in stays")
    eq(open, 2)
end)

test("another character's plan is kept, shown from the list and never pinned over", function()
    local ns = threeWrits()
    local pin = ns.PinNow()
    pin.key, pin.who = "Other-Realm", "Other"
    eq(ns.PinFor(), nil)
    ns.viewPin = pin
    eq(ns.PinShown(), pin)
    ns.Skin.Toast = function() error("no auto-pin while another plan shows") end
    buyOne(ns)
    eq(ns.PinFor(), nil)
    local run = ns.PinRows()
    eq(run[1], pin)
end)

test("the login note tells the plan's day once a game day", function()
    local ns = threeWrits({ cdb = {} })
    ns.PinNow()
    local n = 0
    ns.Skin.Toast = function(o) n = n + 1; assert(o.title and o.text) end
    ns.PinLoginNote(); ns.PinLoginNote()
    eq(n, 1)
    nextDay()
    ns.PinLoginNote()
    eq(n, 2)
    ns.db.planNote = false
    nextDay()
    ns.PinLoginNote()
    eq(n, 2, "the switch stops it")
end)

test("the hub's tile, the Today card and the window while a plan is pinned", function()
    local ns = threeWrits({ bags = { [WISDOM] = 1, [WISDOM_ITEM] = 1 } })
    local pin = ns.PinNow()
    local line, icon, tile = ns.alone.summary()
    assert(line and icon and tile, "a line and a tile")
    eq(tile.pips[1], 0); eq(tile.pips[2], 3)
    local info = ns.PinCardInfo()
    eq(info.of, 3)
    local rows = ns.TodayRows()
    eq(rows[1].head, ns.L.GROUP_plan)
    eq(#ns.Stops(), 1)
    local w = ns.Window()
    w:Show()
    ns.ShowTab(1)
    ns.ShowTab(2)
    eq(ns.RefreshPin(), true)
    ns.pinMode = "buys"; ns.Refresh()
    ns.PinShowList(true)
    eq(#ns.PinListRows() >= 1, true)
    ns.PinShowList(false)
    ns.PinCompareStart(); ns.Refresh(); ns.PinCompareStop()
    handIn(WISDOM_Q)
    eq(ns.PinView(pin).doneToday, 1)
    eq(ns.PinStatus() ~= nil, true)
    ns.PinClick()
    eq(ns.PinFor(), nil, "the pin button takes it away")
end)

test("a pinned plan works with an empty realm name", function()
    Fake({ rep = { 5, 8775 }, prices = { [WISDOM] = 100, [WISDOM_ITEM] = 200 }, db = { sealed = false, live = false } })
    GetRealmName = function() return "" end
    local ns = Load()
    ns.Calculate()
    local pin = ns.PinNow()
    assert(pin and ns.PinFor() == pin)
end)

-- ---------- the mailbox and the guide's stages ----------

test("the plan says what each day lacks, for the mailbox", function()
    local ns = threeWrits({ bags = { [WISDOM] = 1, [WISDOM_ITEM] = 1 } })
    eq(ns.MailPlan({}), nil, "no plan pinned and nothing of a writ in the letters")
    local loose = ns.MailPlan({ [WISDOM] = 2, [WISDOM_ITEM] = 3, [777] = 5 })
    eq(loose.pinned, false)
    eq(loose.needs[1].id, WISDOM); eq(loose.needs[1].n, 2); eq(#loose.needs, 1, "the held writ has its item")
    ns.PinNow()
    local plan = GulliCraftsmansWrit.MailPlan({})
    eq(plan.pinned, true); eq(plan.today, 1); eq(#plan.days, 1, "every writ on one day")
    eq(plan.days[1].writs, 3)
    local writs, items = 0, 0
    for _, n in ipairs(plan.days[1].needs) do
        assert(n.id ~= WISDOM and n.id ~= WISDOM_ITEM, "the writ and the elixir in the bags are not asked for")
        if n.writ then writs = writs + 1 else items = items + 1 end
    end
    eq(writs, 2); eq(items, 2)
    -- a day on: what was not handed in moves to that day
    nextDay(); ns.Invalidate()
    plan = ns.MailPlan()
    eq(plan.today, 2); eq(plan.days[1].d, 2)
    ns.paused = true
    eq(GulliCraftsmansWrit.MailPlan({}), nil, "a paused module has no plan to give")
    ns.paused = false
end)

test("the guide asks to accept the writs before the route, one click a writ", function()
    Fake({ bags = { [OGRE] = 1, [OGRE_ITEM] = 1, [WISDOM] = 1, [WISDOM_ITEM] = 1 }, map = 1416, x = 0.38, y = 0.61 })
    GulliMail = nil
    local accepted = 0
    AcceptQuest = function() accepted = accepted + 1 end
    local shown = OGRE_Q
    GetQuestID = function() return shown end
    local ns = Load()
    eq(ns.OnQuestDetail(), false, "no guide, no accepting")
    assert(ns.StartGuide())
    local stage, info = ns.GuideStage()
    eq(stage, "accept"); eq(info.done, 0); eq(info.of, 2)
    eq(ns.stop, nil, "no customer is pinned before the writs are accepted")
    eq(#W.waypoints, 0)
    local v = ns.StageView()
    eq(v.act, "accept"); eq(v.writ.id, info.next.id)
    assert(ns.AcceptButton(), "the secure button was built")
    eq(ns.OnQuestDetail(), false, "a quest window the button did not open is left alone")
    eq(accepted, 0)
    ns.AcceptArmed()
    shown = 12345
    eq(ns.OnQuestDetail(), false, "another quest is never accepted")
    ns.AcceptArmed()
    W.now = W.now + ns.ACCEPT_WAIT + 1
    shown = OGRE_Q
    eq(ns.OnQuestDetail(), false, "too long after the click")
    ns.AcceptArmed()
    W.Fire("QUEST_DETAIL")
    eq(accepted, 1)
    W.log[OGRE_Q] = true
    W.Fire("QUEST_ACCEPTED", OGRE_Q)
    stage, info = ns.GuideStage()
    eq(stage, "accept"); eq(info.done, 1); eq(info.next.id, WISDOM)
    W.log[WISDOM_Q] = true
    W.Fire("QUEST_ACCEPTED", WISDOM_Q)
    eq((ns.GuideStage()), "route")
    assert(ns.stop, "now the route leads")
    eq(ns.StageView(), nil)
    ns.StopGuide()
    -- Skip goes on without accepting
    W.log = {}
    ns.Invalidate()
    assert(ns.StartGuide())
    eq((ns.GuideStage()), "accept")
    ns.SkipStage("accept")
    eq((ns.GuideStage()), "route")
    assert(ns.stop)
    ns.StopGuide()
    -- a full quest log: nothing to accept, the route says so
    C_QuestLog.GetMaxNumQuestsCanAccept = function() return 25 end
    C_QuestLog.GetNumQuestLogEntries = function() return 30, 25 end
    eq(ns.LogRoom(), 0)
    AcceptQuest, GetQuestID = nil, nil
end)

test("in a fight the accept button is not built or moved", function()
    Fake({ bags = { [OGRE] = 1, [OGRE_ITEM] = 1 }, combat = true })
    GulliMail = nil
    local ns = Load()
    assert(ns.StartGuide())
    eq((ns.GuideStage()), "accept")
    eq(ns.AcceptButton(), nil)
    ns.StopGuide()
end)

test("the mailbox is a stage only with Gulli Mail there; without it the route leads as before", function()
    Fake({ bags = {} })
    GulliMail = nil
    local ns = Load()
    ns.NoteMailed(OGRE, 1)
    ns.NoteMailed(OGRE_ITEM, 1)
    assert(ns.StartGuide())
    eq((ns.GuideStage()), "route", "no Gulli Mail: no mailbox stage")
    eq(ns.StageView(), nil)
    eq(ns.CanTakeMail(), false); eq(ns.TakeMail(), false)
    eq(GulliCraftsmansWrit.WantsMail(), false)
    -- an older or odd Gulli Mail is no Gulli Mail
    for _, odd in ipairs({ 5, "x", {}, { TakeWrits = 1, IsOpen = 2 }, { TakeWrits = function() end },
                           { TakeWrits = function() end, IsOpen = function() return true end,
                             Paused = function() return true end },
                           { TakeWrits = function() end, IsOpen = function() return true end,
                             Paused = function() error("broken") end } }) do
        GulliMail = odd
        eq(ns.HasMail(), false)
        eq((ns.GuideStage()), "route")
        ns.RefreshTracker()
    end
    -- Gulli Mail there, the mailbox closed: the stage says where to go and has no button
    local open, took = false, nil
    GulliMail = { api = 1, IsOpen = function() return open end, Paused = function() return false end,
                  TakeWrits = function(what) took = what; return true end }
    local stage, info = ns.GuideStage()
    eq(stage, "mail"); eq(info.writs, 1); eq(info.items, 1)
    eq(GulliCraftsmansWrit.WantsMail(), true)
    local v = ns.StageView()
    eq(v.button, nil); eq(v.sub, ns.L.TR_MAIL_GO)
    eq(ns.TakeMail(), false); eq(took, nil)
    ns.StepGuide()
    eq(ns.stop, nil, "no customer before the mailbox")
    open = true
    v = ns.StageView()
    eq(v.act, "mail"); eq(v.button, ns.L.TR_MAIL_BTN)
    eq(ns.TakeMail(), true); eq(took, "today")
    -- a Gulli Mail that breaks inside takes nothing and breaks nothing
    GulliMail.TakeWrits = function() error("broken") end
    eq(ns.TakeMail(), false)
    GulliMail.IsOpen = function() error("broken") end
    eq(ns.CanTakeMail(), false)
    ns.RefreshTracker()
    -- the things came: on to accepting
    GulliMail.IsOpen = function() return true end
    W.bags[OGRE], W.bags[OGRE_ITEM] = 1, 1
    ns.Invalidate()
    eq((ns.GuideStage()), "accept")
    -- Skip on the mailbox stage goes on too
    W.bags[OGRE], W.bags[OGRE_ITEM] = nil, nil
    ns.NoteMailed(OGRE, 1); ns.NoteMailed(OGRE_ITEM, 1)
    ns.Invalidate()
    eq((ns.GuideStage()), "mail")
    ns.SkipStage("mail")
    eq((ns.GuideStage()), "route")
    ns.StopGuide()
    GulliMail = nil
end)

test("Sealed Writs in the plan start off, and an older save moves once", function()
    Fake({ rep = { 5, 8925 } })
    local ns = Load()
    eq(ns.db.sealed, false, "a new save")
    Fake({ rep = { 5, 8925 }, db = { sealed = true } })
    ns = Load()
    eq(ns.db.sealed, false, "an older save moves")
    Fake({ rep = { 5, 8925 }, db = { sealed = true, sealedOff = true } })
    ns = Load()
    eq(ns.db.sealed, true, "the player's later choice stays")
end)

-- Customers on a line: A (0), B (100 yards), C (5000), all in Kalimdor; D across the sea.
local function routeInput(extra)
    local pos = { A = 0, B = 100, C = 5000 }
    local input = { need = 150, days = 1,
        writs = { writ(1, { item = 11, at = "A", cont = "K" }), writ(2, { item = 12, at = "B", cont = "K" }),
                  writ(3, { item = 13, at = "C", cont = "K" }), writ(4, { item = 14, at = "D", cont = "E" }) },
        price = prices({ [1] = 100, [2] = 100, [3] = 100, [4] = 100, [11] = 50, [12] = 900, [13] = 100, [14] = 60 }),
        stock = stock(),
        dist = function(a, b) return pos[a.at] and pos[b.at] and math.abs(pos[a.at] - pos[b.at]) or nil end }
    for k, v in pairs(extra or {}) do input[k] = v end
    return input
end
local function ids(plan)
    local out = {}
    for _, l in ipairs(plan.lines) do out[#out + 1] = l.id end
    table.sort(out)
    return table.concat(out, ",")
end

test("the route rules are off at first: the plan is the least gold", function()
    Fake({})
    local ns = Load()
    eq(ns.DEFAULTS.near, false); eq(ns.DEFAULTS.oneCont, false)
    eq(ns.db.near, false); eq(ns.db.oneCont, false)
    local plan = ns.Plan(routeInput())
    eq(ids(plan), "1,4", "the two cheapest, on two continents")
    eq(plan.route, nil)
end)

test("run less: the cheapest customer first, then the nearest ones, as many as the goal needs", function()
    Fake({})
    local ns = Load()
    local plan = ns.Plan(routeInput({ near = true }))
    eq(ids(plan), "1,2", "A is cheapest, B stands beside it, though C and D are cheaper")
    eq(plan.short, 0)
    eq(plan.route.customers, 2); eq(plan.route.near, true)
    -- more days change nothing: a writ is a one-time quest
    plan = ns.Plan(routeInput({ near = true, days = 2 }))
    eq(ids(plan), "1,2")
    -- a farther goal grows the circle
    plan = ns.Plan(routeInput({ near = true, need = 225 }))
    eq(ids(plan), "1,2,3")
    eq(plan.route.customers, 3)
    -- the other continent comes after every customer of this one
    plan = ns.Plan(routeInput({ near = true, need = 300 }))
    eq(ids(plan), "1,2,3,4")
    -- what cannot be reached is planned the plain way and says so
    plan = ns.Plan(routeInput({ near = true, need = 375 }))
    eq(plan.route.miss, true)
    eq(plan.short, 75)
end)

test("one continent: the plan stays on a continent that reaches the goal alone", function()
    Fake({})
    local ns = Load()
    local plan = ns.Plan(routeInput({ oneCont = true }))
    eq(ids(plan), "1,3", "the cheapest two of Kalimdor; D is left out")
    eq(plan.route.cont, "K")
    eq(plan.short, 0)
    -- the goal needs both continents: the plain plan, marked
    plan = ns.Plan(routeInput({ oneCont = true, need = 300 }))
    eq(ids(plan), "1,2,3,4")
    eq(plan.route.miss, true)
    -- of two continents that reach it, the cheaper one
    local input = routeInput({ oneCont = true, need = 75 })
    input.price = prices({ [1] = 100, [2] = 100, [3] = 100, [4] = 100, [11] = 500, [12] = 900, [13] = 400, [14] = 60 })
    plan = ns.Plan(input)
    eq(ids(plan), "4"); eq(plan.route.cont, "E")
    -- both rules: near customers of one continent
    plan = ns.Plan(routeInput({ oneCont = true, near = true }))
    eq(ids(plan), "1,2"); eq(plan.route.cont, "K"); eq(plan.route.customers, 2)
end)

test("a route rule plans no Sealed Writ, and a customer with no known spot comes last", function()
    Fake({})
    local ns = Load()
    local function sealedIn(plan)
        for _, l in ipairs(plan.lines) do if l.kind == "sealed" then return true end end
        return false
    end
    local input = routeInput({ near = true, need = 300, sealed = { { id = 900, rank = "J", own = 5 } } })
    input.price = prices({ [1] = 100, [2] = 100, [3] = 100, [4] = 100, [11] = 50, [12] = 9000, [13] = 100, [14] = 60 })
    eq(sealedIn(ns.Plan(input)), false)
    input.near = nil
    eq(sealedIn(ns.Plan(input)), true, "without the rule a held Sealed Writ beats the dear writ")
    input = routeInput({ near = true, need = 225 })
    input.writs[2].at, input.writs[2].cont = nil, nil
    eq(ids(ns.Plan(input)), "1,3,4", "the unknown customer waits behind the other continent")
end)

test("the route switches mark a shown plan outdated and reach the planner's input", function()
    Fake({ rep = { 5, 8925 } })
    local ns = Load()
    ns.plan = { lines = {} }
    ns.SetPref("near", true)
    eq(ns.stale, true)
    local input = ns.PlanInput()
    eq(input.near, true); eq(input.oneCont, false)
    local with
    for _, w in ipairs(input.writs) do
        if w.at then with = w; assert(w.cont == "K" or w.cont == "E", "continent of " .. w.id) end
    end
    assert(with, "customers have their spots")
    ns.SetPref("near", false)
    eq(ns.PlanInput().writs[1].at, nil, "no spots read while the rules are off")
end)

test("the Settings tab shows every switch as a small cell with its tooltip", function()
    Fake({ rep = { 5, 8925 } })
    local ns = Load()
    local seen = {}
    for _, g in ipairs(ns.SETTING_GROUPS) do
        assert(ns.L["SET_" .. g.key], "group text")
        for _, key in ipairs(g) do
            seen[key] = true
            assert(ns.L["OPT_" .. key] and ns.L["TIP_" .. key] and ns.OPT_ICON[key], "texts and icon of " .. key)
            assert(ns.DEFAULTS[key] ~= nil, "default of " .. key)
        end
    end
    for _, key in ipairs({ "near", "oneCont", "sealed", "bank", "pouch", "live", "auto", "tooltip", "autoPin", "planNote" }) do
        assert(seen[key], key .. " is on the tab")
    end
end)

test("one TomTom waypoint of ours at a time, none once the guide stops", function()
    Fake({})
    local ns = Load()
    local live, n = {}, 0
    TomTom = { AddWaypoint = function() n = n + 1; live[n] = true; return n end,
               RemoveWaypoint = function(_, uid) live[uid] = nil end }
    local function count() local c = 0; for _ in pairs(live) do c = c + 1 end; return c end
    eq(ns.SetPin({ who = "A", spot = { map = 1429, x = 40, y = 60 } }), true)
    ns.SetPin({ who = "B", spot = { map = 1429, x = 42, y = 61 } })
    eq(count(), 1, "the waypoint before is gone")
    ns.StopGuide()
    eq(count(), 0)
    TomTom = nil
end)

test("the tracker has a height limit that its Unlock grip and, alone, its settings change", function()
    Fake({})
    local ns = Load()
    ns.MoveTracker(true)
    local tr = ns.TrackerFrame()
    eq(ns.TRACK_HEIGHT.get(), 300, "300 at first")
    assert(tr.mover and tr.mover.height == ns.TRACK_HEIGHT, "its grip in the Unlock mode")
    assert(tr:GetHeight() <= 300)
    ns.TRACK_HEIGHT.set(5)
    eq(ns.db.trackerMax, ns.TRACK_HEIGHT.min, "never under a few rows")
    ns.TRACK_HEIGHT.set(nil)
    ns.MoveTracker(false)
end)

-- ---------- purchases, the mailbox and broken saves (bug sweep of 2026-12-23) ----------

-- A plan that buys the Wisdom writ and its three elixirs as commodities, at the auction house.
local function commodities(extra)
    local spec = { status = { [WISDOM] = 2, [WISDOM_ITEM] = 2 } }
    for k, v in pairs(extra or {}) do spec[k] = v end
    return threeDays(spec)
end

test("a purchase confirmed late still counts: after the wait gave up and after the auction house closed", function()
    local ns = commodities()
    local line = ns.Current()
    eq(line.id, WISDOM)
    ns.BuyClick(); W.Fire("COMMODITY_PRICE_UPDATED", 120, 120)
    ns.BuyClick()
    W.RunTimers()
    eq(ns.buy.err, "ERR_NO_ANSWER")
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(line.got, 1); eq(ns.Current().id, WISDOM_ITEM, "on to the next line")
    eq(ns.OnTheWay(WISDOM), 1)
    -- and the next one is confirmed after the player walked away
    ns.BuyClick(); W.Fire("COMMODITY_PRICE_UPDATED", 200, 600)
    ns.BuyClick()
    W.Fire("AUCTION_HOUSE_CLOSED")
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(ns.OnTheWay(WISDOM_ITEM), 3)
    eq((ns.TakeLots(WISDOM_ITEM, 3)), 600)
end)

test("pausing stops the lot scan and the asked price; a purchase sent before it is still noted", function()
    local ns = commodities()
    ns.BuyClick(); W.Fire("COMMODITY_PRICE_UPDATED", 120, 120)
    ns.BuyClick()
    ns.alone.pause(true)
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(ns.OnTheWay(WISDOM), 1)
    assert(ns.buy.phase ~= "buying")
    ns.alone.pause(false)
    eq(ns.atAH, true, "the auction house is still open")
    -- opened while paused: the switch goes on where the player stands
    ns.alone.pause(true)
    W.Fire("AUCTION_HOUSE_CLOSED"); W.Fire("AUCTION_HOUSE_SHOW")
    ns.alone.pause(false)
    eq(ns.atAH, true)
end)

test("what waits in the mailbox is never planned or bought twice", function()
    local ns = threeDays()
    ns.NoteMailed(WISDOM, 1); ns.NoteMailed(WISDOM_ITEM, 3)
    ns.Calculate()
    for _, l in ipairs(ns.ShoppingList(ns.plan)) do
        assert(l.id ~= WISDOM and l.id ~= WISDOM_ITEM, "bought already: " .. l.id)
    end
    -- the same for a pinned plan
    ns = threeDays()
    local pin = ns.PinNow()
    assert(pin)
    ns.NoteMailed(WISDOM, 1); ns.NoteMailed(WISDOM_ITEM, 2)
    local left = {}
    for _, l in ipairs(ns.PinBuys(pin, "all").lines) do left[l.id] = l.left end
    eq(left[WISDOM], 0); eq(left[WISDOM_ITEM], 1)
end)

test("a writ taken from the mail and handed in is not on the way again", function()
    Fake({ bags = {} })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    ns.NoteMailed(OGRE, 1)
    W.bags[OGRE] = 1; W.Fire("BAG_UPDATE_DELAYED")
    W.bags[OGRE] = nil; W.Fire("BAG_UPDATE_DELAYED")
    eq(ns.OnTheWay(OGRE), 0)
    -- the bags count as empty while the character leaves: nothing changes then
    W.bags[FROST] = 2
    ns.NoteMailed(FROST, 1)
    W.Fire("PLAYER_LEAVING_WORLD")
    W.bags[FROST] = nil; W.Fire("BAG_UPDATE_DELAYED")
    W.bags[FROST] = 2; W.Fire("PLAYER_ENTERING_WORLD"); W.Fire("BAG_UPDATE_DELAYED")
    eq(ns.OnTheWay(FROST), 1)
end)

test("gold of a mob looted before is no part of the next pouch", function()
    Fake({ bags = { [POUCH_J] = 1 } })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    W.Fire("LOOT_OPENED"); W.money = W.money + 700; W.Fire("PLAYER_MONEY"); W.Fire("LOOT_CLOSED")
    W.now = W.now + 60
    W.Fire("LOOT_OPENED")
    W.RunTimers() -- the timer of the window before does not end this one
    W.bags[POUCH_J] = nil; W.money = W.money + 5000; W.Fire("PLAYER_MONEY")
    eq(ns.db.pouches.J.total, 5000)
end)

test("a reputation gain that is not the writ's own never goes into the history", function()
    Fake({ rep = { 5, 4000 }, bags = {} })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    local e = ns.TurnedIn(OGRE_Q)
    local was = e.rep
    W.rep = { 5, 4000 + 4175 }; W.Fire("UPDATE_FACTION")
    eq(e.rep, was); eq(ns.Mult(), 1)
end)

test("too little money or a busy auction house does not burn the lot", function()
    local ns = threeDays({ status = { [WISDOM] = 1, [WISDOM_ITEM] = 1 } })
    Enum = Enum or {}
    local old = Enum.AuctionHouseError
    Enum.AuctionHouseError = { NotEnoughMoney = 0, ItemNotFound = 4, IsBusy = 7 }
    ns.BuyClick(); W.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = WISDOM })
    ns.BuyClick(); W.Fire("AUCTION_HOUSE_SHOW_ERROR", 0)
    eq(ns.buy.err, "ERR_BUY")
    ns.BuyClick()
    eq(ns.buy.quote.auction, 11, "the same lot is still the cheapest")
    ns.BuyClick(); W.Fire("AUCTION_HOUSE_SHOW_ERROR", 4)
    eq(ns.buy.err, "ERR_GONE")
    -- no answer at all: maybe bought, so that lot is never bid on again
    ns.BuyClick(); eq(ns.buy.quote.auction, 12)
    ns.BuyClick(); W.RunTimers(); eq(ns.buy.err, "ERR_NO_ANSWER")
    ns.BuyClick(); eq(ns.buy.quote.auction, 13)
    W.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 12)
    eq(ns.Current().id, WISDOM_ITEM, "the late answer ends the line")
    eq((ns.TakeLots(WISDOM, 1)), 130, "at the price it was bought for")
    Enum.AuctionHouseError = old
end)

test("broken saved lists never stop the module", function()
    local bad = { 5, "x", false, {}, { at = "x" } }
    Fake({ bags = { [OGRE] = 1 }, db = { history = { 1, { at = 5, writ = OGRE, paid = "x" }, {}, "y" },
           lots = { ["Player-1"] = { [OGRE] = { { 1, 5 }, 7, { "a" } }, [5] = 3 }, x = 1 },
           mail = { a = 1, b = { [OGRE] = 2 } }, spots = { [OGRE_Q] = { map = "x" }, [5] = 1 },
           chars = { a = 1, b = { writs = 5, items = { x = "y" } } }, pouches = { J = { n = "x" }, E = 1 },
           pouchV = 99, plans = bad } })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD"); W.RunTimers()
    eq(ns.broken, nil)
    eq(#ns.db.history, 1); eq(ns.db.history[1].paid, nil)
    eq(#ns.db.plans, 0)
    W.Fire("AUCTION_HOUSE_SHOW")
    ns.Toggle()
    for i = 1, 5 do ns.ShowTab(i) end
    ns.TurnedIn(OGRE_Q)
    ns.TipLines(OGRE)
end)

test("a finished plan counts the hand-ins of its own character, not of a namesake", function()
    Fake({ rep = { 5, 8825 }, prices = { [WISDOM] = 100, [WISDOM_ITEM] = 200 }, db = { sealed = false, live = false } })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    ns.Calculate()
    local pin = assert(ns.PinNow())
    ns.db.history = { { at = W.now, writ = OGRE, key = "Player-other", who = UnitName("player"), paid = 999 },
                      { at = W.now, writ = OGRE, key = ns.CharKey(), who = UnitName("player"), paid = 5 } }
    pin.rep = pin.goalAt
    ns.PinCheckEnd(pin)
    eq(pin.result.n, 1); eq(pin.result.spent, 5)
end)

-- The chip and the pin button are drawn shown, and only the Plan tab's refresh hid them: a player
-- without a plan saw both on the Today tab, the chip without a word.
test("without a plan no tab shows a mark of one, alone and in the hub", function()
    Fake({})
    local ns = Load()
    local w = ns.Window()
    w:Show()
    local P = ns.pinUI
    local function none(where)
        for tab = 1, 5 do
            ns.ShowTab(tab)
            assert(not P.chip:IsShown(), where .. ": the header chip on tab " .. tab)
            assert(not P.pinBtn:IsShown(), where .. ": the pin button on tab " .. tab)
        end
    end
    assert(not P.chip:IsShown() and not P.pinBtn:IsShown(), "as the window opens")
    none("alone")
    w:Hide()
    w:Dock(CreateFrame("Frame", nil, UIParent), {})
    ns.Refresh()
    none("in the hub")
end)

test("a plan's chip shows on every tab as it comes and goes; its pin button only on the Plan tab", function()
    local ns = threeWrits()
    ns.Window():Show()
    local P = ns.pinUI
    ns.ShowTab(2)
    assert(P.pinBtn:IsShown() and not P.chip:IsShown(), "calculated, not pinned")
    ns.ShowTab(1)
    assert(not P.pinBtn:IsShown(), "the button stays on the Plan tab")
    local pin = ns.PinNow()
    ns.Refresh()
    assert(P.chip:IsShown(), "pinned while the Today tab shows")
    eq(P.chip:GetText(), ns.L.LIST_CHIP:format(1))
    ns.Unpin(pin)
    ns.Refresh()
    assert(not P.chip:IsShown(), "and gone with the plan")
end)

W.finish()
