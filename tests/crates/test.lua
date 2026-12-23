-- Run from the repository root: lua5.1 tests/crates/test.lua
local W = dofile("tests/crates/wow.lua")
local test, eq = W.test, W.eq

local FLOWER = 248691 -- 10 Wintersbite, 10 Firebloom, 20 Purple Lotus, 10 Arthas' Tears
local WB, FB, PL, AT = 3819, 4625, 8831, 8836
local NAMES = { [FLOWER] = "Waylaid Crate: Flowering Expert Herbs", [WB] = "Wintersbite", [FB] = "Firebloom",
                [PL] = "Purple Lotus", [AT] = "Arthas' Tears" }

local function names(extra)
    local t = {}
    for k, v in pairs(NAMES) do t[k] = v end
    for k, v in pairs(extra or {}) do t[k] = v end
    return t
end

test("every language has every text", function()
    Fake({})
    W.CheckLocales(Load())
end)

test("the table has thirty crates, each with bundles of positive counts", function()
    Fake({})
    local ns = Load()
    local n = 0
    for id, c in pairs(ns.CRATES) do
        n = n + 1
        assert(c[1] >= 10, "level of " .. id)
        assert(#c[2] >= 2, "bundles of " .. id)
        for _, b in ipairs(c[2]) do assert(b[1] > 0 and b[2] > 0, "bundle of " .. id) end
    end
    eq(n, 30, "crates")
end)

test("the crate's tooltip wins over the table", function()
    Fake({ names = names(), tooltips = { [FLOWER] = { NAMES[FLOWER], "Use: Fill the crate with any bundle from the following list:\n- 12 Wintersbite\n- 10 Firebloom\n- 20 Purple Lotus\n- 10 Arthas' Tears", "Requires Level 20" } } })
    local ns = Load()
    local b = ns.Bundles(FLOWER)
    eq(#b, 4)
    eq(b[1][1], WB); eq(b[1][2], 12)
    eq(b[4][1], AT)
end)

test("a tooltip line with an unknown item falls back to the table", function()
    Fake({ names = names(), tooltips = { [FLOWER] = { "- 10 Wintersbite", "- 5 Something New" } } })
    local ns = Load()
    eq(ns.Bundles(FLOWER)[1][2], 10)
    eq(#ns.Bundles(FLOWER), 4)
end)

test("a crate the table lacks is found by its tooltip, another item is not", function()
    Fake({ bags = { [999001] = 1, [999002] = 3 }, names = names({ [999001] = "Waylaid Crate: New", [999002] = "Rock" }),
           tooltips = { [999001] = { "Waylaid Crate: New", "- 5 Firebloom", "- 8 Purple Lotus" },
                        [999002] = { "Rock", "- 2 apples" } } })
    local ns = Load()
    local crates = ns.Crates()
    eq(#crates, 1)
    eq(crates[1].id, 999001)
    eq(ns.Bundles(999001)[2][2], 8)
end)

test("the cheapest bundle wins, and the bags and bank cost nothing", function()
    Fake({ bags = { [FLOWER] = 1, [FB] = 4 }, bank = { [FB] = 6 }, names = names(),
           prices = { [WB] = 300, [FB] = 1000, [PL] = 100, [AT] = 500 } })
    local ns = Load()
    local plan = ns.Calculate()
    local e = plan.crates[1]
    eq(e.bundle[1], FB, "Firebloom: all ten owned")
    eq(e.cost, 0)
    eq(e.rows[1].bags, 4); eq(e.rows[1].bank, 6); eq(e.rows[1].buy, 0)
    eq(#ns.ShoppingList(plan), 0)
    eq(e.others[1].bundle[1], PL, "next best: 20 Purple Lotus for 2000")
    eq(e.others[1].cost, 2000)
end)

test("without the bank switch the bank does not count", function()
    Fake({ bags = { [FLOWER] = 1, [FB] = 4 }, bank = { [FB] = 6 }, names = names(),
           prices = { [WB] = 300, [FB] = 1000, [PL] = 100, [AT] = 500 }, db = { bank = false } })
    local ns = Load()
    local e = ns.Calculate().crates[1]
    eq(e.bundle[1], PL)
    eq(e.cost, 2000)
end)

test("several crates share the stock: owned items fill one, the next buys", function()
    Fake({ bags = { [FLOWER] = 2, [WB] = 10 }, names = names(), prices = { [WB] = 300, [FB] = 1000, [PL] = 200, [AT] = 500 } })
    local ns = Load()
    local plan = ns.Calculate()
    eq(#plan.crates, 2)
    eq(plan.crates[1].bundle[1], WB); eq(plan.crates[1].cost, 0)
    eq(plan.crates[2].bundle[1], WB, "10 Wintersbite for 3000 beats 20 Lotus for 4000")
    eq(plan.crates[2].cost, 3000)
    eq(plan.total, 3000)
    local list = ns.ShoppingList(plan)
    eq(#list, 1); eq(list[1].id, WB); eq(list[1].n, 10)
end)

test("the shopping list adds up the same item over crates", function()
    Fake({ bags = { [FLOWER] = 3 }, names = names(), prices = { [WB] = 300, [FB] = 1000, [PL] = 200, [AT] = 500 } })
    local ns = Load()
    local list = ns.ShoppingList(ns.Calculate())
    eq(#list, 1); eq(list[1].n, 30); eq(list[1].cost, 9000)
end)

test("a part owned is used and only the rest is bought", function()
    Fake({ bags = { [FLOWER] = 1, [PL] = 15 }, names = names(), prices = { [WB] = 300, [FB] = 1000, [PL] = 200, [AT] = 500 } })
    local ns = Load()
    local e = ns.Calculate().crates[1]
    eq(e.bundle[1], PL, "5 Lotus for 1000 beat 10 Wintersbite for 3000")
    eq(e.rows[1].buy, 5); eq(e.cost, 1000)
end)

test("without prices only owned bundles count, and an unfillable crate says so", function()
    Fake({ bags = { [FLOWER] = 2, [AT] = 10 }, names = names(), noAuctionator = true })
    local ns = Load()
    local plan = ns.Calculate()
    eq(plan.crates[1].bundle[1], AT)
    assert(plan.crates[2].none, "the second crate has no price")
    assert(plan.unpriced[WB])
end)

test("an unticked crate is left out", function()
    Fake({ bags = { [FLOWER] = 1, [248682] = 1 }, names = names(), prices = { [WB] = 300, [2447] = 10 } })
    local ns = Load()
    ns.picked[FLOWER] = false
    local plan = ns.Calculate()
    eq(#plan.crates, 1)
    eq(plan.crates[1].crate, 248682)
end)

test("a crate unticked can be ticked again, as often as the player likes", function()
    Fake({ bags = { [FLOWER] = 1 }, names = names() })
    local ns = Load()
    ns.TogglePick(FLOWER)
    eq(ns.picked[FLOWER], false, "unticked")
    eq(#ns.Picks(), 0)
    ns.TogglePick(FLOWER)
    eq(ns.picked[FLOWER], nil, "ticked again")
    eq(#ns.Picks(), 1)
    ns.TogglePick(FLOWER); ns.TogglePick(FLOWER)
    eq(#ns.Picks(), 1, "and again")
end)

test("ticking a crate on and off plans again at once, so the price follows", function()
    Fake({ bags = { [FLOWER] = 1, [248682] = 1 }, order = { FLOWER, 248682 }, names = names(),
           prices = { [WB] = 300, [2447] = 10 } })
    local ns = Load()
    ns.Calculate()
    eq(ns.plan.total, 3200)
    ns.TogglePick(FLOWER)
    eq(#ns.plan.crates, 1); eq(ns.plan.total, 200, "only the Apprentice crate")
    eq(#ns.buy.queue, 1)
    ns.TogglePick(FLOWER)
    eq(#ns.plan.crates, 2); eq(ns.plan.total, 3200, "back with both")
    ns.TogglePick(FLOWER); ns.TogglePick(248682)
    eq(ns.plan, nil, "nothing ticked: no plan")
    ns.TogglePick(248682)
    eq(ns.plan, nil, "without a plan a tick does not plan by itself")
end)

test("a tick while the auction house answers a price waits; after it, the plan follows", function()
    Fake({ bags = { [FLOWER] = 1, [248682] = 1 }, order = { FLOWER, 248682 }, names = names(),
           prices = { [WB] = 300, [2447] = 10 } })
    local ns = Load()
    W.Fire("AUCTION_HOUSE_SHOW")
    ns.Calculate()
    ns.BuyClick()
    eq(ns.buy.phase, "quote")
    ns.TogglePick(248682)
    eq(#ns.plan.crates, 2, "not while the price is asked")
    eq(ns.buy.phase, "quote")
    W.Fire("COMMODITY_PRICE_UPDATED", 300, 3000)
    ns.TogglePick(248682)
    eq(ns.picked[248682], nil)
    eq(#ns.plan.crates, 2)
    eq(ns.buy.phase, "idle", "a new plan starts the buying again")
    eq(W.calls[#W.calls], "cancel", "the price asked is let go")
end)

test("bought on one visit, the crate leaves the list on the next and waits in the History", function()
    Fake({ bags = { [FLOWER] = 1, [248682] = 1 }, order = { FLOWER, 248682 }, names = names(),
           prices = { [WB] = 300, [2447] = 10 } })
    local ns = Load()
    W.Fire("AUCTION_HOUSE_SHOW")
    eq(#ns.plan.crates, 2, "the auction house plans by itself")
    ns.BuyClick()
    W.Fire("COMMODITY_PRICE_UPDATED", 320, 3200)
    ns.BuyClick()
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    W.bags[WB] = 10
    W.Fire("BAG_UPDATE_DELAYED")
    W.Fire("AUCTION_HOUSE_CLOSED")
    W.Fire("AUCTION_HOUSE_SHOW")
    eq(#ns.buy.queue, 1, "only the Peacebloom is left to buy")
    eq(ns.Current().id, 2447)
    local rows = ns.PlanRows(ns.plan)
    eq(rows[1].e.crate, 248682, "the filled crate is not listed")
    eq(rows[#rows].kind, "ready"); eq(rows[#rows].n, 1)
    local ready = ns.Ready()
    eq(#ready, 1)
    eq(ready[1].crate, FLOWER); eq(ready[1].paid, 3200); eq(ready[1].bought, 10)
    eq(#ns.db.history, 0, "not used yet")
    W.bags[FLOWER], W.bags[WB] = nil, nil
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.db.history, 1)
    eq(#ns.Ready(), 0, "used: now a filled crate")
end)

test("two crates of one item share the lots in the ready list", function()
    Fake({ bags = { [FLOWER] = 2, [WB] = 20 }, names = names(), db = { lots = { ["Tester-Realm"] = { [WB] = { { 15, 4500 } } } } } })
    local ns = Load()
    local ready = ns.Ready()
    eq(#ready, 2)
    eq(ready[1].paid, 3000); eq(ready[1].bought, 10)
    eq(ready[2].paid, 1500); eq(ready[2].bought, 5)
end)

test("the whole way: pick, calculate, buy line by line, fill, and the window clears", function()
    Fake({ bags = { [FLOWER] = 1, [248682] = 1, [WB] = 4 }, order = { FLOWER, 248682, WB }, names = names(),
           prices = { [WB] = 300, [FB] = 900, [PL] = 900, [AT] = 900, [2447] = 10, [765] = 40, [2449] = 90,
                      [785] = 90, [2450] = 90 } })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    W.Fire("AUCTION_HOUSE_SHOW")
    ns.Window():Show()
    ns.Calculate()
    eq(#ns.buy.queue, 2, "6 Wintersbite and 20 Peacebloom")
    for i, want in ipairs({ { 3819, 6, 1920 }, { 2447, 20, 240 } }) do
        ns.BuyClick()
        eq(W.calls[#W.calls], "start " .. want[1] .. " " .. want[2], "price of line " .. i)
        W.Fire("COMMODITY_PRICE_UPDATED", want[3] / want[2], want[3])
        ns.BuyClick()
        eq(W.calls[#W.calls], "buy " .. want[1] .. " " .. want[2], "buy line " .. i)
        W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
        W.bags[want[1]] = (W.bags[want[1]] or 0) + want[2]
        W.Fire("BAG_UPDATE_DELAYED")
    end
    eq(ns.buy.phase, "done"); eq(ns.buy.spent, 2160)
    W.bags[FLOWER], W.bags[WB] = nil, nil
    W.Fire("BAG_UPDATE_DELAYED")
    assert(ns.plan ~= nil, "one crate left")
    W.bags[248682], W.bags[2447] = nil, nil
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.db.history, 2)
    eq(ns.db.history[2].paid, 1920); eq(ns.db.history[1].paid, 240)
    eq(ns.plan, nil, "no crate left: the window clears")
end)

test("buying: one click for the price, one to buy, then one per line", function()
    Fake({ bags = { [FLOWER] = 2 }, names = names(), prices = { [WB] = 300, [FB] = 310, [PL] = 900, [AT] = 900 } })
    local ns = Load()
    W.Fire("AUCTION_HOUSE_SHOW")
    ns.Calculate()
    -- two crates: Wintersbite for the first, then Firebloom (the 20 Wintersbite would cost the same per crate)
    eq(#ns.buy.queue, 1, "both crates take 10 Wintersbite: one line of 20")
    ns.BuyClick()
    eq(W.calls[1], "start 3819 20")
    eq(ns.buy.phase, "quote")
    ns.BuyClick()
    eq(#W.calls, 1, "a click while waiting does nothing")
    W.Fire("COMMODITY_PRICE_UPDATED", 310, 6200)
    eq(ns.buy.phase, "ready")
    ns.BuyClick()
    eq(W.calls[2], "buy 3819 20")
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(ns.buy.phase, "done")
    eq(ns.buy.spent, 6200)
    assert(W.printed[#W.printed]:find("bought 1 lines", 1, true), W.printed[#W.printed])
end)

test("after a purchase the next price waits for the next click", function()
    Fake({ bags = { [FLOWER] = 1, [248682] = 1 }, order = { FLOWER, 248682 }, names = names(),
           prices = { [WB] = 300, [2447] = 10 } })
    local ns = Load()
    W.Fire("AUCTION_HOUSE_SHOW")
    ns.Calculate()
    eq(#ns.buy.queue, 2)
    ns.BuyClick()
    W.Fire("COMMODITY_PRICE_UPDATED", 300, 3000)
    ns.BuyClick()
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(#W.calls, 2, "no protected call from the event")
    eq(ns.buy.phase, "idle")
    ns.BuyClick()
    eq(W.calls[3], "start 2447 20")
    eq(ns.buy.phase, "quote")
end)

test("sold out: the line says so and Skip goes on", function()
    Fake({ bags = { [FLOWER] = 1, [248682] = 1 }, order = { FLOWER, 248682 }, names = names(),
           prices = { [WB] = 300, [2447] = 10 } })
    local ns = Load()
    W.Fire("AUCTION_HOUSE_SHOW")
    ns.Calculate()
    ns.BuyClick()
    W.Fire("COMMODITY_PRICE_UNAVAILABLE")
    eq(ns.buy.phase, "idle"); eq(ns.buy.err, "ERR_SOLD_OUT")
    ns.Skip()
    eq(ns.Current().id, 2447)
    eq(#ns.buy.failed, 1)
end)

test("no answer in time lets the button ask again", function()
    Fake({ bags = { [FLOWER] = 1 }, names = names(), prices = { [WB] = 300 } })
    local ns = Load()
    W.Fire("AUCTION_HOUSE_SHOW")
    ns.Calculate()
    ns.BuyClick()
    W.RunTimers()
    eq(ns.buy.phase, "idle"); eq(ns.buy.err, "ERR_NO_ANSWER")
end)

test("away from the auction house the button buys nothing", function()
    Fake({ bags = { [FLOWER] = 1 }, names = names(), prices = { [WB] = 300 } })
    local ns = Load()
    ns.Calculate()
    ns.BuyClick()
    eq(#W.calls, 0)
end)

test("a much dearer quote is flagged", function()
    Fake({ bags = { [FLOWER] = 1 }, names = names(), prices = { [WB] = 300 } })
    local ns = Load()
    W.Fire("AUCTION_HOUSE_SHOW")
    ns.Calculate()
    ns.BuyClick()
    W.Fire("COMMODITY_PRICE_UPDATED", 600, 6000)
    assert(ns.Dear())
end)

test("without the commodity auction house the list goes to Auctionator", function()
    Fake({ bags = { [FLOWER] = 1 }, names = names(), prices = { [WB] = 300 }, ah = false })
    local ns = Load()
    ns.Calculate()
    eq(ns.CanBuy(), false)
    eq(ns.ExportList(), 1)
    eq(W.list.terms[1], '"Wintersbite"')
end)

test("the window opens at the auction house only with a crate and the switch on", function()
    Fake({ bags = { [FLOWER] = 1 }, names = names() })
    local ns = Load()
    W.Fire("AUCTION_HOUSE_SHOW")
    assert(ns.Window():IsShown(), "opened")
    W.Fire("AUCTION_HOUSE_CLOSED")
    assert(not ns.Window():IsShown(), "closed with the auction house")
    Fake({ bags = { [FLOWER] = 1 }, names = names(), db = { auto = false } })
    ns = Load()
    W.Fire("AUCTION_HOUSE_SHOW")
    assert(not ns.Window():IsShown(), "switch off")
    Fake({ bags = { [2447] = 5 }, names = names() })
    ns = Load()
    W.Fire("AUCTION_HOUSE_SHOW")
    assert(not ns.Window():IsShown(), "no crate")
end)

test("beside the auction house on a small screen: the window fits the room, never the game's window", function()
    Fake({ bags = { [FLOWER] = 1 }, names = names() })
    local ns = Load()
    local S = ns.Skin
    local saveW, saveH = UIParent.GetWidth, UIParent.GetHeight
    local function screen(w, h)
        rawset(UIParent, "GetWidth", function() return w end)
        rawset(UIParent, "GetHeight", function() return h end)
    end
    -- the auction house as the game places it: 800 wide, 16 from the left, 104 under the top
    local ah = W.stub()
    rawset(ah, "GetLeft", function() return 16 end); rawset(ah, "GetRight", function() return 816 end)
    rawset(ah, "GetTop", function() return UIParent:GetHeight() - 104 end); rawset(ah, "GetBottom", function() return 126 end)
    local function win()
        local w = W.stub()
        rawset(w, "SetScale", function(_, k) rawset(w, "_scale", k) end)
        return w
    end
    -- a wide screen at UI scale 1 (2560 by 1440 or 1920 by 1080 alike): the usual scale, right of it
    screen(1365, 768)
    local w = win()
    local k, side = S.PlaceBeside(w, ah, 8, S.NARROW_W, S.DOCK_H)
    eq(side, "right"); eq(k, S.FitScale(S.NARROW_W, S.DOCK_H), "nothing changes with room")
    eq(rawget(w, "_point")[2], ah)
    -- a small UI scale gives more units: still the usual, bigger scale
    screen(1920, 1080)
    k, side = S.PlaceBeside(win(), ah, 8, S.NARROW_W, S.DOCK_H)
    eq(side, "right"); eq(k, S.FitScale(S.NARROW_W, S.DOCK_H))
    -- 1280 by 768 units: a little less room, a little smaller, still beside it
    screen(1280, 768)
    w = win()
    k, side = S.PlaceBeside(w, ah, 8, S.NARROW_W, S.DOCK_H)
    eq(side, "right")
    assert(k < 1 and k >= S.BESIDE_MIN, "shrinks to the room")
    assert(816 + 8 + S.NARROW_W * k <= 1280 + 0.001, "ends on the screen")
    eq(rawget(w, "_scale"), k)
    -- 1024 by 768 (4:3): no room on either side, so it stands at the screen's right edge
    screen(1024, 768)
    w = win()
    k, side = S.PlaceBeside(w, ah, 8, S.NARROW_W, S.DOCK_H)
    eq(side, "edge"); eq(k, S.BESIDE_MIN)
    local p = rawget(w, "_point")
    eq(p[1], "TOPRIGHT"); eq(p[2], UIParent)
    -- a game window at the right: the room on its left is taken
    local right = W.stub()
    rawset(right, "GetLeft", function() return 600 end); rawset(right, "GetRight", function() return 1000 end)
    rawset(right, "GetTop", function() return 664 end); rawset(right, "GetBottom", function() return 200 end)
    k, side = S.PlaceBeside(win(), right, 8, S.NARROW_W, S.DOCK_H)
    eq(side, "left")
    -- a client that cannot tell where the game window is: beside it as before
    k, side = S.PlaceBeside(win(), W.stub(), 8, S.NARROW_W, S.DOCK_H)
    eq(side, "right")
    rawset(UIParent, "GetWidth", nil); rawset(UIParent, "GetHeight", nil)
    assert(saveW and saveH)
end)

test("beside the auction house: one window stands alone, two share the place as tabs", function()
    Fake({ bags = { [FLOWER] = 1 }, names = names() })
    local ns = Load()
    local S = ns.Skin
    GulliToolkitDB = {}
    local other, picked = W.stub(), 0
    rawset(other, "docked", false); rawset(other, "bar", W.stub())
    S.SideAdd({ key = "Other", order = 20, title = "Gulli Other", icon = "icon", window = function() return other end,
                badge = function() return 2 end, picked = function() picked = picked + 1 end })
    W.Fire("AUCTION_HOUSE_SHOW")
    local T = GulliHUD.side
    assert(ns.Window():IsShown())
    assert(not (T.strip and T.strip:IsShown()), "one tab: no strip, the window as it is")
    -- a second module has work here: the strip comes, the first window stays in front
    S.SideOpen("Other")
    assert(T.strip:IsShown(), "two tabs")
    assert(ns.Window():IsShown() and not other:IsShown(), "only one window shows")
    eq(T.strip.tabs[1].key, "Crates"); eq(T.strip.tabs[2].key, "Other")
    eq(T.strip.tabs[2].name:GetText(), "Other", "the short name, without Gulli")
    eq(T.strip.tabs[2].badge.text:GetText(), "2")
    assert(T.strip.tabs[1].on and not T.strip.tabs[2].on)
    -- the badge is what the Buy button has left
    ns.plan = ns.plan or { crates = {} }
    local queue, at = ns.buy.queue, ns.buy.i
    ns.buy.queue, ns.buy.i = { {}, {}, {} }, 2
    eq(ns.LinesLeft(), 2)
    S.SideRefresh()
    eq(T.strip.tabs[1].badge.text:GetText(), "2")
    ns.buy.i = 4
    S.SideRefresh()
    assert(not T.strip.tabs[1].badge:IsShown(), "nothing left: no number")
    ns.buy.queue, ns.buy.i = queue, at
    -- a click on a tab swaps the windows and is remembered
    rawget(T.strip.tabs[2], "_OnClick")(T.strip.tabs[2])
    assert(other:IsShown() and not ns.Window():IsShown())
    eq(GulliToolkitDB.sideTab, "Other"); eq(picked, 1)
    local open, shown = S.SideIs("Crates")
    assert(open and not shown, "its tab is still there")
    -- the slash command brings its own tab up instead of opening a second window
    ns.Toggle()
    assert(ns.Window():IsShown() and not other:IsShown())
    eq(GulliToolkitDB.sideTab, "Crates")
    -- the other module is done: the strip goes
    S.SideClose("Other")
    assert(not T.strip:IsShown() and ns.Window():IsShown())
    -- the tab chosen last comes first the next time
    GulliToolkitDB.sideTab = "Other"
    W.Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 21) -- walked away: no AUCTION_HOUSE_CLOSED
    assert(not ns.Window():IsShown())
    eq(ns.atAH, false)
    W.Fire("AUCTION_HOUSE_SHOW")
    S.SideOpen("Other")
    assert(other:IsShown() and not ns.Window():IsShown(), "remembered")
    -- the player closes the window that shows: its tab goes, the other one takes the place
    other:Hide()
    rawget(other, "_OnHide")(other)
    assert(ns.Window():IsShown() and not T.strip:IsShown())
    -- the strip's cross closes them all
    S.SideOpen("Other")
    rawget(T.strip.close, "_OnClick")(T.strip.close)
    assert(not ns.Window():IsShown() and not other:IsShown())
    eq(ns.byAH, false)
    GulliToolkitDB = nil
end)

test("a paused module does nothing at the auction house", function()
    local reg
    Fake({ bags = { [FLOWER] = 1 }, names = names(), prices = { [WB] = 300 } })
    GulliToolkit = { Register = function(m) reg = m end }
    local ns = Load()
    reg.pause(true)
    W.Fire("AUCTION_HOUSE_SHOW")
    assert(not ns.plan and not ns.Window():IsShown())
    reg.pause(false)
    ns.Calculate()
    ns.BuyClick()
    eq(W.calls[1], "start 3819 10", "the pause ended at the auction house: buying works at once")
end)

test("a filled crate goes into the history: crate and bundle leave the bags together", function()
    Fake({ bags = { [FLOWER] = 2, [WB] = 10, [PL] = 20 }, names = names(), prices = { [WB] = 300 } })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    W.bags[FLOWER], W.bags[WB] = 1, nil
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.db.history, 1)
    local e = ns.db.history[1]
    eq(e.crate, FLOWER); eq(e.item, WB); eq(e.n, 10)
    eq(e.paid, 0, "all from the stock")
    eq(e.worth, 3000)
    eq(e.who, "Tester")
end)

test("the crate and its items may leave in separate bag updates, either first", function()
    Fake({ bags = { [FLOWER] = 2, [WB] = 10, [PL] = 20 }, names = names() })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    W.bags[FLOWER] = 1
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.db.history, 0, "the crate alone is not yet a fill")
    W.bags[WB] = nil
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.db.history, 1, "crate first")
    W.bags[PL] = nil
    W.Fire("BAG_UPDATE_DELAYED")
    W.bags[FLOWER] = nil
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.db.history, 2, "items first")
    eq(ns.db.history[1].item, PL)
end)

test("a crate that leaves the bags alone is not a fill", function()
    Fake({ bags = { [FLOWER] = 1, [WB] = 10 }, names = names() })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    W.bags[FLOWER] = nil
    W.Fire("BAG_UPDATE_DELAYED")
    W.now = W.now + 10
    W.bags[WB] = nil
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.db.history, 0)
    W.bags = { [FLOWER] = 1, [WB] = 10 }
    W.Fire("BAG_UPDATE_DELAYED")
    W.bags[WB] = nil
    W.Fire("BAG_UPDATE_DELAYED")
    W.now = W.now + 10
    W.bags[FLOWER] = nil
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.db.history, 0, "items that left long before do not make a fill")
end)

test("a crate put into the bank or a letter with its items is not a fill", function()
    local function start(bags, bank)
        Fake({ bags = bags, bank = bank, names = names() })
        local ns = Load()
        W.Fire("PLAYER_ENTERING_WORLD")
        return ns
    end
    local ns = start({ [FLOWER] = 2, [WB] = 20 })
    W.bags, W.bank = { [FLOWER] = 1, [WB] = 10 }, { [FLOWER] = 1, [WB] = 10 }
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.db.history, 0, "banked together")
    W.bags = {}
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.db.history, 1, "the next one is filled, whatever the bank holds")

    ns = start({ [FLOWER] = 1, [WB] = 10 })
    W.bags = { [WB] = 10 }
    W.Fire("BAG_UPDATE_DELAYED")
    W.bank = { [FLOWER] = 1 } -- the bank shows it an update later
    W.Fire("BAG_UPDATE_DELAYED")
    W.bags = {}
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.db.history, 0, "the bank showed the crate later")

    ns = start({ [FLOWER] = 1 }, { [WB] = 10 })
    W.bags, W.bank = { [FLOWER] = 1, [WB] = 10 }, {}
    W.Fire("BAG_UPDATE_DELAYED")
    W.bags = {}
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.db.history, 1, "taken from the bank, then filled")

    local letter = { { FLOWER, 1 }, { WB, 10 } }
    GetSendMailItem = function(j) local a = letter[j] if a then return "x", a[1], "icon", a[2] end end
    ns = start({ [FLOWER] = 2, [WB] = 20 })
    ns.NoteSent()
    W.bags = { [FLOWER] = 1, [WB] = 10 }
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.db.history, 0, "mailed together")
    W.bags = {}
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.db.history, 1, "the next one is filled")

    ns = start({ [FLOWER] = 1, [WB] = 10 })
    ns.NoteSent()
    W.Fire("MAIL_FAILED")
    W.bags = {}
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.db.history, 1, "a refused letter took nothing")

    -- the letter took what nobody watched: its note never eats a later fill
    letter = { { WB, 10 } }
    ns = start({ [WB] = 10 })
    ns.NoteSent()
    W.bags = {}
    W.Fire("BAG_UPDATE_DELAYED")
    W.bags = { [FLOWER] = 1, [WB] = 10 }
    W.Fire("BAG_UPDATE_DELAYED")
    W.bags = {}
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.db.history, 1, "a fill after a letter without a crate in the bags")

    -- the bags got as many as the letter took: once it is sent, the note runs out soon
    ns = start({ [FLOWER] = 1, [WB] = 10 })
    ns.NoteSent()
    W.Fire("MAIL_SEND_SUCCESS")
    W.now = W.now + 3
    W.bags = {}
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.db.history, 1, "the note of a sent letter runs out")
    GetSendMailItem = nil
end)

test("what leaves the bags during a pause is never a fill", function()
    Fake({ bags = { [FLOWER] = 1, [WB] = 10 }, names = names() })
    local reg
    GulliToolkit = { Register = function(t) reg = t end }
    local ns = Load()
    GulliToolkit = nil
    W.Fire("PLAYER_ENTERING_WORLD")
    reg.pause(true)
    W.bags = {}
    W.Fire("BAG_UPDATE_DELAYED")
    reg.pause(false)
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.db.history, 0)
end)

test("the history knows what the auction house got for a crate", function()
    Fake({ bags = { [FLOWER] = 1, [WB] = 4 }, names = names(), prices = { [WB] = 300, [FB] = 900, [PL] = 900, [AT] = 900 } })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    W.Fire("AUCTION_HOUSE_SHOW")
    ns.Calculate()
    eq(ns.Current().n, 6)
    ns.BuyClick()
    W.Fire("COMMODITY_PRICE_UPDATED", 320, 1920)
    ns.BuyClick()
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    W.bags[WB] = 10
    W.Fire("BAG_UPDATE_DELAYED")
    W.bags[FLOWER], W.bags[WB] = nil, nil
    W.Fire("BAG_UPDATE_DELAYED")
    local e = ns.db.history[1]
    eq(e.paid, 1920); eq(e.bought, 6)
    eq(ns.TakeLots(WB, 5), 0, "the lot is used up")
end)

test("the history filters by period and adds up", function()
    Fake({ names = names(), db = { history = {
        { at = 100000 - 3600, crate = FLOWER, item = WB, n = 10, paid = 3000 },
        { at = 100000 - 3 * 86400, crate = FLOWER, item = WB, n = 10, paid = 1000 },
        { at = 100000 - 30 * 86400, crate = FLOWER, item = PL, n = 20, paid = 0 } } } })
    local ns = Load()
    local list, sum = ns.History("day")
    eq(#list, 1); eq(sum.spent, 3000)
    list, sum = ns.History("week")
    eq(#list, 2); eq(sum.avg, 2000)
    list, sum = ns.History("all")
    eq(sum.count, 3); eq(sum.spent, 4000)
end)

test("an old plan goes when no crate is left, or all is bought and the auction house closed", function()
    Fake({ bags = { [FLOWER] = 1 }, names = names(), prices = { [WB] = 300 } })
    local ns = Load()
    ns.Calculate()
    W.bags[FLOWER] = nil
    W.Fire("BAG_UPDATE_DELAYED")
    eq(ns.plan, nil, "no crate")
    W.bags[FLOWER] = 1
    W.Fire("AUCTION_HOUSE_SHOW")
    ns.Calculate()
    ns.BuyClick()
    W.Fire("COMMODITY_PRICE_UPDATED", 300, 3000)
    ns.BuyClick()
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    W.Fire("BAG_UPDATE_DELAYED")
    assert(ns.plan ~= nil, "kept while at the auction house")
    W.Fire("AUCTION_HOUSE_CLOSED")
    eq(ns.plan, nil, "all bought")
end)

test("the refresh button plans anew, or clears the plan without crates", function()
    Fake({ bags = { [FLOWER] = 1 }, names = names(), prices = { [WB] = 300 } })
    local ns = Load()
    ns.Recheck()
    assert(ns.plan and #ns.plan.crates == 1, "planned")
    W.bags[248682] = 1
    ns.Recheck()
    eq(#ns.plan.crates, 2, "the new crate counts")
    W.bags = {}
    ns.Recheck()
    eq(ns.plan, nil)
end)

test("a window alone keeps its scale and comes up on top, whatever OnShow the module sets", function()
    Fake({ bags = { [FLOWER] = 1 }, names = names() })
    local ns = Load()
    local w = ns.Window()
    local scale, raised = nil, 0
    rawset(w, "SetScale", function(_, k) scale = k end)
    rawset(w, "Raise", function() raised = raised + 1 end)
    local own = 0
    w:SetScript("OnShow", function() own = own + 1 end)
    rawget(w, "_OnShow")(w)
    eq(own, 1, "the module's own script still runs")
    assert(type(scale) == "number" and scale > 0, "the window was scaled")
    eq(raised, 1, "and raised over the other windows")
    -- inside the hub the hub scales and layers it
    scale, raised = nil, 0
    rawset(w, "docked", true)
    rawget(w, "_OnShow")(w)
    eq(scale, nil); eq(raised, 0)
    rawset(w, "docked", false)
end)

test("beside the auction house every window has one scale and shows without the opening motion", function()
    Fake({ bags = { [FLOWER] = 1 }, names = names() })
    local ns = Load()
    local S = ns.Skin
    GulliToolkitDB = {}
    local other = W.stub()
    rawset(other, "docked", false); rawset(other, "bar", W.stub())
    S.SideAdd({ key = "Other", order = 20, title = "Other", icon = "x", window = function() return other end })
    local scales, quiet = {}, {}
    for key, w in pairs({ Crates = ns.Window(), Other = other }) do
        rawset(w, "SetScale", function(_, k) scales[key] = k end)
        rawset(w, "Show", function(self) quiet[key] = rawget(self, "quietShow"); rawset(self, "_shown", true) end)
    end
    S.SideOpen("Crates", true)
    S.SideOpen("Other", true)
    assert(scales.Crates and scales.Crates == scales.Other, "the same scale, so the tabs stand still")
    assert(quiet.Crates == true and quiet.Other == true, "no opening motion under the tabs")
    eq(rawget(other, "quietShow"), false, "only for that show")
    S.SideClose()
end)

test("the history tab draws without errors", function()
    Fake({ names = names(), db = { history = { { at = 99000, crate = FLOWER, item = WB, n = 10, paid = 3000, bought = 6, who = "Tester" } } } })
    local ns = Load()
    ns.Window():Show()
    ns.ShowTab(3)
    ns.Refresh()
    ns.ShowTab(1)
end)

test("Auctionator's prices older than four hours are told, newer ones not", function()
    Fake({ now = 1000000, bags = { [FLOWER] = 1 }, names = names() })
    local ns = Load()
    eq(ns.StaleHours(), nil, "Auctionator cannot tell")
    Auctionator.SavedState = { TimeOfLastReplicateScan = W.now - 5 * 3600, TimeOfLastBrowseScan = W.now - 9 * 3600 }
    eq(ns.StaleHours(), 5, "the newest scan counts")
    Auctionator.SavedState.TimeOfLastBrowseScan = W.now - 3600
    eq(ns.StaleHours(), nil, "an hour old is fine")
    Auctionator.SavedState = nil
    AUCTIONATOR_SAVEDVARS = { TimeOfLastGetAllScan = W.now - 30 * 3600 }
    eq(ns.StaleHours(), 30, "the saved variable when the table is not reachable")
    AUCTIONATOR_SAVEDVARS = nil
    local ages = { [WB] = 2, [FB] = 3, [PL] = 5, [AT] = 2 }
    Auctionator.API.v1.GetAuctionAgeByItemID = function(_, id) return ages[id] end
    eq(ns.StaleHours(), 48, "without scan times: the freshest bundle item, in days")
    ages[FB] = 0
    eq(ns.StaleHours(), nil, "seen today: maybe fresh, so nothing is said")
end)

test("the price warning shows in the window, closes with its cross, and comes back on the next visit", function()
    Fake({ bags = { [FLOWER] = 1 }, names = names() })
    local ns = Load()
    Auctionator.SavedState = { TimeOfLastReplicateScan = W.now - 6 * 3600 }
    W.Fire("AUCTION_HOUSE_SHOW")
    local w = ns.Window()
    assert(w:IsShown(), "open at the auction house")
    local banner
    for _, f in ipairs(W.frames) do if rawget(f, "onClose") then banner = f end end
    assert(banner and banner:IsShown(), "the warning shows")
    banner.close:GetScript("OnClick")(banner.close)
    assert(not banner:IsShown(), "closed")
    ns.Refresh()
    assert(not banner:IsShown(), "stays closed on this visit")
    W.Fire("AUCTION_HOUSE_CLOSED")
    W.Fire("AUCTION_HOUSE_SHOW")
    assert(banner:IsShown(), "back on the next visit")
    Auctionator.SavedState.TimeOfLastReplicateScan = W.now
    ns.Refresh()
    assert(not banner:IsShown(), "gone after a scan")
end)

test("the window draws a plan without errors", function()
    Fake({ bags = { [FLOWER] = 2, [WB] = 3 }, bank = { [WB] = 4 }, names = names(), prices = { [WB] = 300, [FB] = 1000 } })
    local ns = Load()
    W.Fire("AUCTION_HOUSE_SHOW")
    ns.Calculate()
    ns.Refresh()
    local rows = ns.PlanRows(ns.plan)
    eq(rows[1].kind, "crate")
    eq(rows[2].kind, "item")
    eq(ns.ShortName(NAMES[FLOWER]), "Flowering Expert Herbs")
end)

-- ---------- the Merchant's Favor goal ----------

test("every crate pays its Favor: gathering 5 a tier, crafted twice that", function()
    Fake({})
    local ns = Load()
    for id in pairs(ns.CRATES) do assert(ns.FAVOR[id] and ns.FAVOR[id] % 5 == 0, "Favor of " .. id) end
    eq(ns.FAVOR[248682], 5, "Apprentice Herbs")
    eq(ns.FAVOR[248691], 15, "Flowering Expert Herbs")
    eq(ns.FAVOR[248703], 10, "Apprentice Ingots")
    eq(ns.FAVOR[248709], 30, "Expert Ingots")
end)

-- A pays 5, B pays 10, C pays 30. Each bundle item has a price.
local A, B, C, X, Y, Z = 1, 2, 3, 10, 20, 30
local FAV = { [A] = 5, [B] = 10, [C] = 30 }
local function tplan(ns, goal, prices, stock, crates)
    local bundles = { [A] = { { X, 10 } }, [B] = { { Y, 10 } }, [C] = { { Z, 10 } } }
    return ns.TokenPlan(goal, { A, B, C }, function(id) return FAV[id] end, function(id) return bundles[id] end,
        function(id) return (stock or {})[id] or 0, 0 end, function(id) return prices[id] end, true,
        function(id) return (crates or {})[id] or 0 end)
end

test("the Favor goal takes the mix of crates that costs least", function()
    Fake({})
    local ns = Load()
    -- A: 100 + 50 = 150 for 5; B: 100 + 100 = 200 for 10; C: 900 + 100 = 1000 for 30
    local prices = { [A] = 100, [B] = 100, [C] = 900, [X] = 5, [Y] = 10, [Z] = 10 }
    local plan = tplan(ns, 30, prices)
    eq(plan.favor, 30)
    eq(plan.total, 600, "three B, not six A (900) nor one C (1000)")
    eq(#plan.crates, 3)
    for _, e in ipairs(plan.crates) do eq(e.crate, B) end
    eq(plan.short, 0)
    -- 35: three B and one A beat four B
    plan = tplan(ns, 35, prices)
    eq(plan.favor, 35); eq(plan.total, 750)
end)

test("crates and bundle items in the bags are used first", function()
    Fake({})
    local ns = Load()
    local prices = { [A] = 100, [B] = 100, [C] = 900, [X] = 5, [Y] = 10, [Z] = 10 }
    local plan = tplan(ns, 30, prices, { [Z] = 10 }, { [C] = 1 })
    eq(#plan.crates, 1, "the Expert crate in the bags with its herbs is free")
    eq(plan.crates[1].crate, C)
    assert(plan.crates[1].own)
    eq(plan.total, 0)
    eq(#ns.ShoppingList(plan), 0)
    plan = tplan(ns, 10, prices, nil, { [A] = 2 })
    eq(plan.total, 100, "two A from the bags (two bundles, 100) beat one B bought (200)")
    local list = ns.ShoppingList(plan)
    eq(#list, 1); eq(list[1].id, X); eq(list[1].n, 20)
    local groups = ns.TokenGroups(plan)
    eq(#groups, 1); eq(groups[1].own, 2); eq(groups[1].favor, 5)
end)

test("a crate with no price is left out, and the Favor out of reach is told", function()
    Fake({})
    local ns = Load()
    local plan = tplan(ns, 50, { [A] = 100, [X] = 5 }, nil, { [B] = 1 })
    eq(plan.short, 0, "A has a price, so the goal is reached")
    plan = tplan(ns, 50, { [Y] = 1 }, nil, { [B] = 2 })
    eq(plan.favor, 20, "only the two B in the bags")
    eq(plan.short, 30)
end)

test("the Favor tab plans for the player's level and buys through the same button", function()
    Fake({ level = 15, names = names(), prices = { [248682] = 500, [2447] = 10, [248690] = 1 } })
    local ns = Load()
    for _, id in ipairs(ns.TokenCrates()) do assert(ns.CRATES[id][1] <= 15, "crate " .. id .. " above the level") end
    ns.SetGoal(10)
    eq(ns.db.goal, 10)
    eq(ns.tokenPlan, nil, "no plan before Calculate")
    W.Fire("AUCTION_HOUSE_SHOW")
    local plan = ns.TokenCalculate()
    eq(ns.source, "tokens")
    eq(#plan.crates, 2, "Apprentice Herbs pay 5 each")
    eq(plan.crates[1].crate, 248682)
    eq(plan.total, 2 * (500 + 20 * 10))
    eq(ns.Current().id, 248682, "the crates are bought first")
    eq(ns.Current().n, 2)
    ns.BuyClick()
    eq(W.calls[#W.calls], "start 248682 2")
    W.Fire("COMMODITY_PRICE_UPDATED", 500, 1000)
    ns.BuyClick()
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(ns.Current().id, 2447)
    -- a preset plans again at once while a plan is shown
    ns.SetGoal(5)
    eq(#ns.tokenPlan.crates, 1)
    ns.SetGoal(10)
    W.bags[248682] = 2
    W.Fire("AUCTION_HOUSE_CLOSED")
    W.Fire("AUCTION_HOUSE_SHOW")
    eq(ns.source, "tokens", "the auction house plans the goal again")
    assert(ns.tokenPlan.crates[1].own, "the bought crates count now")
    eq(ns.Current().id, 2447)
    -- a Fill plan takes the Buy button over
    ns.Calculate()
    eq(ns.source, "fill")
    assert(ns.tokenPlan ~= nil, "the Favor plan stays")
end)

test("the price of n units walks up the auction lots", function()
    Fake({})
    local ns = Load()
    local lots = { { 5, 10 }, { 50, 100 } }
    eq(ns.LadderPrice(lots, 10, 0), 5)
    eq(ns.LadderPrice(lots, 10, 10), 50, "the next ten take the dearer lot")
    eq(ns.LadderPrice(lots, 20, 0), 27.5)
    eq(ns.LadderPrice(lots, 1, 110), nil, "more than is listed")
    eq(ns.LadderPrice({}, 1, 0), nil)
end)

test("when the cheap lots run out, the Favor plan takes another crate", function()
    Fake({})
    local ns = Load()
    local FAV2 = { [A] = 10, [B] = 10 }
    local bundles = { [A] = { { X, 10 } }, [B] = { { Y, 10 } } }
    local lots = { [X] = { { 5, 20 }, { 50, 100 } } }
    local function price(id, n, skip)
        if lots[id] then return ns.LadderPrice(lots[id], n or 1, skip or 0) end
        return ({ [A] = 100, [B] = 100, [Y] = 10 })[id]
    end
    local plan = ns.TokenPlan(30, { A, B }, function(id) return FAV2[id] end, function(id) return bundles[id] end,
        function() return 0, 0 end, price, true, function() return 0 end)
    local n = {}
    for _, e in ipairs(plan.crates) do n[e.crate] = (n[e.crate] or 0) + 1 end
    eq(n[A], 2, "two A while the cheap herbs last")
    eq(n[B], 1, "then one B, not a third A at the dear lot")
    eq(plan.total, 150 + 150 + 200)
end)

local function liveFake(extra)
    local spec = { bags = { [FLOWER] = 2 }, names = names(), prices = { [WB] = 300, [FB] = 310, [PL] = 900, [AT] = 900 },
                   lots = { [WB] = { { 300, 10 }, { 2000, 100 } }, [FB] = { { 310, 100 } } } }
    for k, v in pairs(extra or {}) do spec[k] = v end
    Fake(spec)
    return Load()
end

test("at the auction house Calculate reads the lots of what it buys and plans again", function()
    local ns = liveFake()
    ns.Calculate()
    assert(ns.plan.estimate, "away from the auction house the plan is an estimate")
    eq(#W.searches, 0, "no search away from the auction house")
    W.Fire("AUCTION_HOUSE_SHOW")
    assert(ns.Scanning(), "the auction house reads the lots")
    W.AnswerSearches()
    assert(not ns.Scanning())
    eq(W.searches[1], WB)
    eq(W.searches[2], FB, "the second plan buys Firebloom, so it is read too")
    eq(#W.searches, 2)
    eq(ns.plan.crates[1].bundle[1], WB)
    eq(ns.plan.crates[2].bundle[1], FB, "only ten Wintersbite are cheap")
    eq(ns.plan.total, 3000 + 3100)
    assert(not ns.plan.estimate, "every price comes from the lots")
end)

test("the lots are read only after the game's own favorites search came back", function()
    local ns = liveFake()
    C_AuctionHouse.HasFavorites = function() return true end
    W.Fire("AUCTION_HOUSE_SHOW")
    eq(#W.searches, 0, "the game's favorites go first")
    assert(ns.Scanning(), "the reading waits, it is not dropped")
    W.RunTimers()
    eq(#W.searches, 0)
    W.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    W.RunTimers()
    eq(#W.searches, 1, "then the first search goes out")
    W.AnswerSearches()
    eq(#W.searches, 2)
    assert(not ns.Scanning())
end)

test("the lots switch and closing the auction house stop the reading", function()
    local ns = liveFake({ db = { live = false } })
    W.Fire("AUCTION_HOUSE_SHOW")
    ns.Calculate()
    eq(#W.searches, 0, "switched off")
    assert(ns.plan.estimate)
    ns.db.live = true
    ns.Calculate()
    eq(#W.searches, 1)
    W.Fire("AUCTION_HOUSE_CLOSED")
    assert(not ns.Scanning(), "closing stops it")
    W.Fire("COMMODITY_SEARCH_RESULTS_UPDATED", WB)
    W.RunTimers()
    eq(#W.searches, 1, "no search after closing")
end)

test("a search for another item (the player's own) is not taken for ours", function()
    local ns = liveFake()
    W.Fire("AUCTION_HOUSE_SHOW")
    W.Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 12345)
    eq(ns.lots[12345], nil)
    assert(ns.Scanning())
end)

test("the setting from 1.4.0 is dropped", function()
    Fake({ db = { favor = 7 } })
    local ns = Load()
    eq(ns.db.favor, nil)
end)

test("the Favor tab draws without errors", function()
    Fake({ bags = { [248682] = 1 }, names = names(), prices = { [248682] = 500, [2447] = 10 } })
    local ns = Load()
    local w = ns.Window()
    w:Show()
    ns.ShowTab(2)
    ns.Refresh()
    W.Fire("AUCTION_HOUSE_SHOW")
    ns.TokenCalculate()
    ns.Refresh()
    local rows = ns.TokenRows(ns.tokenPlan)
    eq(rows[1].kind, "tcrate")
    eq(rows[2].kind, "item")
    ns.Recheck("tokens")
    eq(ns.source, "tokens")
end)

test("a line shows the item's name, never its id", function()
    Fake({ bags = { [FLOWER] = 1 }, names = { [FLOWER] = NAMES[FLOWER] } })
    local ns = Load()
    local w = ns.Window()
    w:Show()
    local line = ns.ItemLine(WB, 10)
    eq(line:find("3819") == nil, true, "no item id while the name loads")
    eq(line, "10 x " .. ns.L.ITEM_LOADING)
    W.names[WB] = "Wintersbite"
    W.Fire("GET_ITEM_INFO_RECEIVED", WB, true)
    W.RunTimers()
    eq(ns.ItemLine(WB, 10), "10 x Wintersbite")
    eq(ns.namesPending, nil, "the redraw ran")
end)

test("a big Favor goal can be typed, picked or stepped by 50", function()
    Fake({ level = 60, names = names() })
    local ns = Load()
    ns.Window():Show()
    ns.ShowTab(2)
    eq(ns.GOALS[#ns.GOALS], ns.GOAL_MAX, "the biggest quick pick is the most a goal can be")
    local st = ns.goalStepper
    local e = st.edit
    st.typeHit:GetScript("OnClick")(st.typeHit)
    eq(e:IsShown(), true, "a click on the number opens the box")
    e:SetText("1000")
    e:GetScript("OnEnterPressed")(e)
    e:GetScript("OnEditFocusLost")(e)
    eq(ns.db.goal, 1000, "the typed goal is kept")
    eq(e:IsShown(), false)
    st.typeHit:GetScript("OnClick")(st.typeHit)
    e:SetText("99999")
    e:GetScript("OnEditFocusLost")(e)
    eq(ns.db.goal, ns.GOAL_MAX, "a typed goal stops at the most")
    st.typeHit:GetScript("OnClick")(st.typeHit)
    e:SetText("7")
    e:GetScript("OnEscapePressed")(e)
    e:GetScript("OnEditFocusLost")(e)
    eq(ns.db.goal, ns.GOAL_MAX, "Escape keeps the old goal")
    ns.SetGoal(100)
    IsShiftKeyDown = function() return true end
    st.plus:GetScript("OnClick")(st.plus)
    eq(ns.db.goal, 150, "Shift steps by 50")
    IsShiftKeyDown = function() return false end
    st.minus:GetScript("OnClick")(st.minus)
    eq(ns.db.goal, 145, "a plain click steps by 5")
    IsShiftKeyDown = nil
end)

test("two characters of one first name keep their own lots; old keys move once (audit A2)", function()
    Fake({ name = "Bullet", surname = "Rainy", guid = "Player-1-000000B1",
           db = { lots = { ["Bullet-Realm"] = { [WB] = { { 10, 500 } } } } } })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    eq(#GulliCratesDB.lots["Player-1-000000B1"][WB], 1)
    eq(GulliCratesDB.lots["Bullet-Realm"], nil)
    Fake({ name = "Bullet", surname = "Storm", guid = "Player-1-000000B2", realm = "", db = GulliCratesDB })
    ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    eq(select(2, ns.PeekLots(WB, 10)), 0, "the other Bullet's lots are not this one's")
    eq(select(2, ns.TakeLots(WB, 10)), 0)
    eq(#GulliCratesDB.lots["Player-1-000000B1"][WB], 1)
end)

-- ---------- the strip over the bags ----------

local function openBags(ns)
    ContainerFrameCombinedBags:Show()
    ns.RefreshStrip()
end
local function stripSpec(bags, extra)
    local spec = { bags = bags, names = names() }
    for k, v in pairs(extra or {}) do spec[k] = v end
    Fake(spec)
    ContainerFrameCombinedBags = W.stub()
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    return ns
end

test("fillable: only what the bags alone hold, one stock used once", function()
    local ns = stripSpec({ [FLOWER] = 2, [WB] = 10 }, { bank = { [FB] = 10 } })
    local f = ns.Fillable()
    eq(#f, 1, "ten Wintersbite fill one crate; the bank does not count")
    eq(f[1].crate, FLOWER); eq(f[1].item, WB); eq(f[1].n, 10)
    W.bags[FB] = 10
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.Fillable(), 2, "a second bundle fills the second crate")
    W.bags[FLOWER] = nil
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#ns.Fillable(), 0, "no crate, nothing to fill")
end)

test("the strip shows only with the bags open, a crate to fill and its switch on", function()
    local ns = stripSpec({ [FLOWER] = 1, [WB] = 10 })
    eq(ns.db.strip, true, "on at first")
    ns.RefreshStrip()
    eq(ns.StripFrame and ns.aimed, nil, "bags closed: nothing aimed")
    eq(ns.StripView(false), nil)
    openBags(ns)
    local v = ns.StripView(ns.BagsOpen())
    eq(v.state, "ready"); eq(v.done, 0); eq(v.total, 1); eq(v.next.crate, FLOWER); eq(v.left, 0)
    eq(ns.aimed, FLOWER, "the secure button uses the crate")
    assert(ns.StripFrame():IsShown(), "the strip shows")
    ns.db.strip = false
    ns.RefreshStrip()
    assert(not ns.StripFrame():IsShown(), "switched off: hidden")
    eq(ns.aimed, nil, "and the button is taken away")
    ns.db.strip = true
    ns.paused = true
    eq(ns.StripView(true), nil, "a paused module shows nothing")
    ns.paused = false
    ContainerFrameCombinedBags:Hide()
    ns.RefreshStrip()
    assert(not ns.StripFrame():IsShown(), "bags closed: hidden")
end)

test("the strip never shows when the bags hold no bundle", function()
    local ns = stripSpec({ [FLOWER] = 1, [WB] = 9 })
    openBags(ns)
    eq(ns.StripView(true), nil)
    eq(ns.aimed, nil)
end)

test("each click counts its crate; all filled says so, then the strip goes", function()
    local ns = stripSpec({ [FLOWER] = 2, [WB] = 10, [FB] = 10 })
    openBags(ns)
    eq(ns.StripView(true).total, 2)
    local b = ns.FillButton()
    b:GetScript("PostClick")(b, "LeftButton", true)
    eq(ns.fill.clicked, nil, "the press down is not the click")
    b.crate = FLOWER
    b:GetScript("PostClick")(b, "LeftButton", false)
    W.bags[FLOWER], W.bags[WB] = 1, nil
    W.Fire("BAG_UPDATE_DELAYED")
    local v = ns.StripView(true)
    eq(v.done, 1); eq(v.total, 2); eq(v.state, "ready"); eq(v.next.item, FB)
    -- a bag change without a click counts nothing
    W.bags[AT] = 3
    W.Fire("BAG_UPDATE_DELAYED")
    eq(ns.StripView(true).done, 1)
    b:GetScript("PostClick")(b, "LeftButton", false)
    W.bags[FLOWER], W.bags[FB] = nil, nil
    W.Fire("BAG_UPDATE_DELAYED")
    v = ns.StripView(true)
    eq(v.state, "done"); eq(v.done, 2); eq(v.total, 2)
    eq(ns.aimed, nil, "nothing left to use")
    W.now = W.now + ns.STRIP_DONE + 1
    W.RunTimers()
    eq(ns.StripView(true), nil, "the line goes by itself")
    eq(ns.fill.done, 0, "and the count starts anew")
    assert(not ns.StripFrame():IsShown())
end)

test("a click whose crate stayed is forgotten", function()
    local ns = stripSpec({ [FLOWER] = 1, [WB] = 10 })
    openBags(ns)
    ns.FillClicked(FLOWER)
    W.now = W.now + ns.STRIP_CLICK + 1
    W.Fire("BAG_UPDATE_DELAYED")
    eq(ns.fill.clicked, nil)
    eq(ns.fill.done, 0)
end)

test("in a fight the secure button never changes; it comes back after the fight", function()
    local ns = stripSpec({ [FLOWER] = 2, [WB] = 10, [FB] = 10 })
    W.combat = true
    openBags(ns)
    eq(ns.StripView(true).state, "combat")
    eq(ns.FillButton(), nil, "not even built in a fight")
    eq(ns.aimed, nil)
    assert(ns.StripFrame():IsShown(), "the strip itself shows")
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    eq(ns.aimed, FLOWER, "aimed once the fight ended")
    -- a fight starts while it shows: the handlers run before the lockdown
    W.Fire("PLAYER_REGEN_DISABLED")
    W.combat = true
    eq(ns.StripView(true).state, "combat")
    W.bags[AT] = 5
    W.Fire("BAG_UPDATE_DELAYED")
    ns.db.strip = false
    ns.RefreshStrip()
    ns.db.strip = true
    ns.RefreshStrip()
    ContainerFrameCombinedBags:Hide()
    ns.RefreshStrip()
    eq(#W.blocked, 0, "nothing the game would refuse: " .. tostring(W.blocked[1]))
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    eq(ns.aimed, nil, "bags closed meanwhile: taken away after the fight")
    eq(#W.blocked, 0)
end)

test("the Unlock mode shows a sample without the secure button", function()
    local ns = stripSpec({})
    ns.Move(true)
    local v = ns.StripView(false)
    assert(v and v.sample, "a sample to place")
    assert(ns.StripFrame():IsShown())
    eq(ns.aimed, nil)
    ns.Move(false)
    assert(not ns.StripFrame():IsShown())
end)

test("with a bag addon the game's open and close calls are followed", function()
    Fake({ bags = { [FLOWER] = 1, [WB] = 10 }, names = names() })
    ContainerFrameCombinedBags = nil
    local hooks = {}
    hooksecurefunc = function(name, fn) hooks[name] = fn end
    OpenAllBags, CloseAllBags, ToggleAllBags = function() end, function() end, function() end
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    eq(ns.BagsOpen(), false)
    hooks.ToggleAllBags(); W.RunTimers()
    eq(ns.BagsOpen(), true)
    assert(ns.StripFrame():IsShown())
    hooks.CloseAllBags(); W.RunTimers()
    eq(ns.BagsOpen(), false)
    assert(not ns.StripFrame():IsShown())
    OpenAllBags, CloseAllBags, ToggleAllBags = nil, nil, nil
end)

-- A bag addon's window with the item buttons of its slots, the game's own window kept out of
-- sight, and the game's bag bar: its slot buttons answer GetBagID too and always show.
local function bagButtonIn(parent, name, bag)
    local button = W.stub()
    rawset(button, "_parent", parent); rawset(button, "_shown", true)
    rawset(button, "GetBagID", function() return bag end)
    rawset(button, "IsObjectType", function(_, t) return t == "Button" end)
    rawset(button, "IsVisible", function() return parent:IsShown() end)
    if name then rawset(button, "GetName", function() return name end) end
    return button
end

local function walk(list)
    EnumerateFrames = function(f)
        if f == nil then return list[1] end
        for i, x in ipairs(list) do if x == f then return list[i + 1] end end
    end
end

local function bagBar(list, named)
    local bar = W.stub()
    rawset(bar, "_shown", true)
    if named then rawset(bar, "GetName", function() return "BagsBar" end) end
    for i = 0, 5 do
        list[#list + 1] = bagButtonIn(bar, named and (i == 0 and "MainMenuBarBackpackButton" or "CharacterBag" .. (i - 1) .. "Slot"), i)
    end
    return bar
end

local function bagAddon(ns)
    local win = W.stub()
    local other = W.stub()
    rawset(other, "_shown", true)
    local list = { other }
    bagBar(list, false)
    for i = 1, 16 do list[#list + 1] = bagButtonIn(win, nil, i <= 12 and 0 or 1) end
    walk(list)
    return win
end

test("a bag bar is never taken for a bag window", function()
    local ns = stripSpec({ [FLOWER] = 1, [WB] = 10 })
    local hooks = {}
    hooksecurefunc = function(name, fn) hooks[name] = fn end
    ToggleAllBags = function() end
    ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    rawset(UIParent, "GetWidth", function() return 1400 end)
    -- the bags are closed: only the bar shows, an unnamed one (an action bar addon's) and the game's
    local list = {}
    bagBar(list, false); bagBar(list, true)
    walk(list)
    hooks.ToggleAllBags(); W.RunTimers()
    hooks.ToggleAllBags(); W.RunTimers()
    eq(ns.BagFrame(), nil, "the bag bar is no bag window")
    assert(not ns.StripFrame():IsShown(), "no strip over the bag bar with the bags closed")
    EnumerateFrames, ToggleAllBags = nil, nil
end)

test("a bag addon's window is found by its item buttons, and the strip stands on it", function()
    local ns = stripSpec({ [FLOWER] = 1, [WB] = 10 })
    local hooks = {}
    hooksecurefunc = function(name, fn) hooks[name] = fn end
    ToggleAllBags = function() end
    ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    local win = bagAddon(ns)
    rawset(UIParent, "GetWidth", function() return 1400 end)
    -- the game's window is "shown" under a hidden parent: not on the screen
    rawset(ContainerFrameCombinedBags, "_shown", true); rawset(ContainerFrameCombinedBags, "_under", false)
    win:Show()
    hooks.ToggleAllBags(); W.RunTimers()
    local frame, addon = ns.BagFrame()
    eq(frame, win, "the addon's window, not the game's hidden one"); eq(addon, true)
    assert(ns.StripFrame():IsShown())
    eq(rawget(ns.StripFrame(), "_point")[2], win, "anchored to the bag window")
    assert(not ns.StripFrame().close:IsShown(), "a window we follow: no cross of our own")
    -- the window closes with no call of the game's: the strip goes with it
    win:Hide()
    rawget(win, "_OnHide")(win); W.RunTimers()
    eq(ns.BagsOpen(), false)
    assert(not ns.StripFrame():IsShown(), "closed with the bags")
    win:Show()
    rawget(win, "_OnShow")(win); W.RunTimers()
    assert(ns.StripFrame():IsShown(), "and back with them")
    EnumerateFrames, ToggleAllBags = nil, nil
end)

test("a bag window we cannot find: the game's hidden window tells open and closed", function()
    local ns = stripSpec({ [FLOWER] = 1, [WB] = 10 })
    rawset(ContainerFrameCombinedBags, "_shown", true); rawset(ContainerFrameCombinedBags, "_under", false)
    eq(ns.BagFrame(), nil, "a window out of sight is no place for the strip")
    ns.RefreshStrip()
    assert(ns.StripFrame():IsShown())
    assert(ns.StripFrame().close:IsShown(), "its own cross")
    -- the bags close: the strip's own watch hides it
    ContainerFrameCombinedBags:Hide()
    rawget(ns.StripFrame(), "_OnUpdate")(ns.StripFrame(), 1)
    assert(not ns.StripFrame():IsShown(), "gone with the bags")
    -- the cross puts it away until the bags open again
    rawset(ContainerFrameCombinedBags, "_shown", true)
    ns.RefreshStrip()
    assert(ns.StripFrame():IsShown())
    rawget(ns.StripFrame().close, "_OnClick")(ns.StripFrame().close)
    assert(not ns.StripFrame():IsShown(), "closed by its cross")
end)

test("the click puts the bundle's item into the crate by itself", function()
    local ns = stripSpec({ [FLOWER] = 1, [WB] = 10, [AT] = 3 })
    W.order = { AT, FLOWER, WB }
    W.Fire("BAG_UPDATE_DELAYED")
    openBags(ns)
    local b = ns.FillButton()
    eq(b:GetAttribute("item"), "item:" .. FLOWER)
    eq(b:GetAttribute("target-bag"), 0)
    eq(b:GetAttribute("target-slot"), 3, "the slot of the Wintersbite")
    local bag, slot = ns.StackOf(WB, 10)
    eq(bag, 0); eq(slot, 3)
    eq(ns.StackOf(12345, 1), nil, "an item the bags lack has no slot")
    W.order = nil
end)

test("Esc and bags without a crate never walk every frame", function()
    -- Esc runs CloseAllWindows each time: a walk over every frame there froze the game menu
    local walks = 0
    local function counting(list)
        walk(list)
        local inner = EnumerateFrames
        EnumerateFrames = function(f) if f == nil then walks = walks + 1 end return inner(f) end
    end
    local ns = stripSpec({ [FLOWER] = 1, [WB] = 10 })
    local hooks = {}
    hooksecurefunc = function(name, fn) hooks[name] = fn end
    CloseAllWindows, ToggleAllBags = function() end, function() end
    ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    counting({ W.stub() })
    hooks.CloseAllWindows(); W.RunTimers()
    hooks.CloseAllWindows(); W.RunTimers()
    eq(walks, 0, "a close is no reason to look for a bag window")
    hooks.ToggleAllBags(); W.RunTimers()
    eq(walks, 1, "an open looks once")
    hooks.ToggleAllBags(); W.RunTimers(); hooks.ToggleAllBags(); W.RunTimers()
    eq(walks, 1, "a walk that found nothing waits before the next")
    W.now = W.now + ns.SEARCH_GAP + 1
    hooks.ToggleAllBags(); W.RunTimers()
    eq(walks, 2, "and looks again later")
    -- no crate in the bags: the strip has nothing to show, so nothing is looked for
    ns = stripSpec({ [WB] = 10 })
    hooksecurefunc = function(name, fn) hooks[name] = fn end
    ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    walks = 0
    counting({ W.stub() })
    W.now = W.now + ns.SEARCH_GAP + 1
    hooks.ToggleAllBags(); W.RunTimers()
    eq(walks, 0, "no crate, no walk")
    EnumerateFrames, ToggleAllBags, CloseAllWindows = nil, nil, nil
end)

-- Buys the line at hand for `total` copper.
local function buyLine(ns, total)
    ns.BuyClick()
    W.Fire("COMMODITY_PRICE_UPDATED", 1, total)
    ns.BuyClick()
end

test("what was bought waits in the mail: the next visit does not buy it again", function()
    Fake({ bags = { [FLOWER] = 1 }, names = names(), prices = { [WB] = 300 } })
    TakeInboxItem = function() end
    local hooked = {}
    local realHook = hooksecurefunc
    hooksecurefunc = function(a, b, c) if type(a) == "string" then hooked[a] = b end end
    local ns = Load()
    hooksecurefunc = realHook
    W.Fire("AUCTION_HOUSE_SHOW")
    buyLine(ns, 3000)
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(ns.OnTheWay(WB), 10)
    W.Fire("AUCTION_HOUSE_CLOSED")
    W.Fire("AUCTION_HOUSE_SHOW")
    eq(#ns.buy.queue, 0, "it is in the mail, not to be bought again")
    eq(ns.plan.crates[1].rows[1].mail, 10)
    ns.Window():Show(); ns.Refresh()
    eq(#ns.Ready(), 0, "a crate is ready only with the items at hand")
    -- the same item looted elsewhere is not the letter
    W.bags[WB] = 3
    W.Fire("BAG_UPDATE_DELAYED")
    eq(ns.OnTheWay(WB), 10)
    hooked.TakeInboxItem()
    W.bags[WB] = 13
    W.Fire("BAG_UPDATE_DELAYED")
    eq(ns.OnTheWay(WB), 0, "taken from the letter")
    eq(#ns.Ready(), 1)
    -- an empty mailbox ends what an older purchase left
    ns.NoteWay(WB, 5)
    GetInboxNumItems = function() return 0, 0 end
    W.Fire("MAIL_INBOX_UPDATE")
    eq(ns.OnTheWay(WB), 5, "the letter of a purchase just made may still be on its way")
    W.now = W.now + 3600
    W.Fire("MAIL_INBOX_UPDATE")
    eq(ns.OnTheWay(WB), 0)
    ns.NoteWay(WB, 5)
    ns.db.way[ns.CharKey()][WB][2] = time() - ns.WAY_KEEP - 1
    eq(ns.OnTheWay(WB), 0, "letters do not live longer")
    TakeInboxItem, GetInboxNumItems = nil, nil
end)

test("a purchase confirmed late is still written down", function()
    Fake({ bags = { [FLOWER] = 1 }, names = names(), prices = { [WB] = 300 } })
    local ns = Load()
    W.Fire("AUCTION_HOUSE_SHOW")
    buyLine(ns, 3000)
    eq(ns.buy.phase, "buying")
    ns.Skip()
    eq(ns.buy.phase, "buying", "no skip while the auction house buys")
    W.Fire("AUCTION_HOUSE_CLOSED")
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(ns.TakeLots(WB, 10), 3000, "what it cost is known")
    eq(ns.OnTheWay(WB), 10)
    -- a purchase nobody confirms lets the button go
    Fake({ bags = { [FLOWER] = 1 }, names = names(), prices = { [WB] = 300 } })
    ns = Load()
    W.Fire("AUCTION_HOUSE_SHOW")
    buyLine(ns, 3000)
    W.RunTimers()
    eq(ns.buy.phase, "idle"); eq(ns.buy.err, "ERR_NO_ANSWER")
    W.now = W.now + 300
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(ns.OnTheWay(WB), 0, "the player's own purchase later is not ours")
end)

test("a broken save never breaks the module", function()
    Fake({ bags = { [FLOWER] = 1 }, names = names(), prices = { [WB] = 300 }, db = {
        goal = 1e12, stripPoint = { "CENTER" }, picked = 5,
        history = { 1, { at = "x" }, { at = 5, crate = FLOWER, item = WB, n = 10, paid = "a" } },
        lots = { a = 1, [""] = { [WB] = { 3, { "a", 1 }, { 5, 100 } }, [FB] = 7 } },
        way = { a = 3, b = { [WB] = 4, [FB] = { 1, "x" } } } } })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    eq(ns.db.goal, ns.GOAL_MAX); eq(ns.db.stripPoint, nil)
    eq(#ns.db.history, 1); eq(ns.db.history[1].paid, nil)
    eq(ns.db.way.a, nil); eq(next(ns.db.way.b), nil)
    W.Fire("AUCTION_HOUSE_SHOW")
    ns.Window():Show(); ns.Refresh()
    ns.History("all")
end)

test("the Favor goal says what is missing when one lot is not enough for every crate", function()
    Fake({})
    local ns = Load()
    -- 10 units on sale: enough for one crate, while each type alone could be filled
    local price = function(id, n, skip) if id == WB and (skip or 0) + n <= 10 then return 1 end end
    local plan = ns.TokenPlan(200, { 1, 2 }, function() return 100 end, function() return { { WB, 10 } } end,
                              function() return 0, 0 end, price, true, function() return 1 end)
    eq(plan.favor, 100)
    assert(plan.short >= 100, "short " .. tostring(plan.short))
end)

test("a name the server refuses is asked for once", function()
    Fake({ bags = { [FLOWER] = 1 } })
    local n = 0
    C_Item.RequestLoadItemDataByID = function() n = n + 1 end
    local ns = Load()
    ns.ReadBundles(FLOWER)
    ns.ReadBundles(FLOWER)
    local first = n
    for _ = 1, 5 do W.Fire("GET_ITEM_INFO_RECEIVED", 1, false); ns.ReadBundles(FLOWER) end
    eq(n, first)
end)

test("a search answered in parts counts once", function()
    Fake({ bags = { [FLOWER] = 1 } })
    local ns = Load()
    W.Fire("AUCTION_HOUSE_SHOW")
    ns.scan.busy, ns.scan.got, ns.scan.n, ns.scan.done = WB, nil, 3, 0
    ns.OnSearch(WB); ns.OnSearch(WB)
    eq(ns.scan.done, 1)
end)

test("a switch on the hub's card plans again like the one in the window", function()
    Fake({ bags = { [FLOWER] = 1 } })
    local ns = Load()
    local n, info = 0, ns.alone
    ns.Replan = function() n = n + 1 end
    for _, o in ipairs(info.options) do o.set(o.get()) end
    eq(n, 2) -- the bank and the listings; not the opening nor the strip
end)

W.finish()
