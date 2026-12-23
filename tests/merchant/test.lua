-- Run from the repository root: lua5.1 tests/merchant/test.lua
local W = dofile("tests/merchant/wow.lua")
local test, eq = W.test, W.eq

test("every language has every text", function()
    Fake({})
    W.CheckLocales(Load())
end)

test("at a vendor the gray items with a price are sold, nothing else", function()
    Fake({ slots = { { 0, 1, 10, 3, 0 }, { 0, 2, 11, 1, 1 }, { 0, 3, 12, 1, 0, true }, { 0, 4, 13, 1, 0 } },
           prices = { [10] = 5, [11] = 100, [13] = 0 } })
    Load()
    W.Fire("MERCHANT_SHOW")
    W.RunTimers()
    eq(#W.sold, 1)
    eq(W.sold[1], 10)
    assert(W.printed[#W.printed]:find("sold 1 junk items for 15c", 1, true), W.printed[#W.printed])
end)

test("protected items are never sold", function()
    Fake({ slots = { { 0, 1, 10, 1, 0 }, { 0, 2, 20, 1, 0 } }, prices = { [10] = 5, [20] = 5 } })
    Load()
    GulliToolkit = { IsProtected = function(id) return id == 20 end }
    W.Fire("MERCHANT_SHOW")
    W.RunTimers()
    eq(#W.sold, 1)
    eq(W.sold[1], 10)
end)

test("many items are sold in steps of twelve", function()
    local slots = {}
    for i = 1, 16 do slots[i] = { 0, i, 100 + i, 1, 0 } end
    local prices = {}
    for i = 1, 16 do prices[100 + i] = 1 end
    Fake({ slots = slots, prices = prices })
    Load()
    W.Fire("MERCHANT_SHOW")
    eq(#W.sold, 12)
    local t = W.timers; W.timers = {}
    for _, fn in ipairs(t) do fn() end
    eq(#W.sold, 16)
end)

test("a sale the server refuses is tried again, and only real sales count", function()
    local slots, prices = {}, {}
    for i = 1, 16 do slots[i] = { 0, i, 100 + i, 1, 0 }; prices[100 + i] = 1 end
    Fake({ slots = slots, prices = prices })
    local ns = Load()
    -- The server takes only the first try of every third item, the rest it drops while busy;
    -- item 116 is never taken.
    local use, tries = C_Container.UseContainerItem, {}
    C_Container.UseContainerItem = function(b, s)
        tries[s] = (tries[s] or 0) + 1
        if s == 16 then return end
        if s % 3 ~= 0 and tries[s] == 1 then return end
        use(b, s)
    end
    W.Fire("MERCHANT_SHOW")
    for _ = 1, 20 do W.RunTimers() end
    eq(#W.sold, 15, "every item but the one never taken")
    eq(tries[16], ns.J.TRIES, "the refused one is given up")
    eq(#W.timers, 0, "the sale ended")
    assert(W.printed[#W.printed]:find("sold 15 junk", 1, true), W.printed[#W.printed])
end)

test("a locked slot waits for its sale and is not sold twice", function()
    Fake({ slots = { { 0, 1, 10, 1, 0 } }, prices = { [10] = 5 } })
    Load()
    local info, use, calls, locked = C_Container.GetContainerItemInfo, C_Container.UseContainerItem, 0, false
    C_Container.GetContainerItemInfo = function(b, s)
        local i = info(b, s)
        if i then i.isLocked = locked end
        return i
    end
    C_Container.UseContainerItem = function() calls = calls + 1; locked = true end
    W.Fire("MERCHANT_SHOW")
    for _ = 1, 3 do W.RunTimers() end
    eq(calls, 1, "one try while the slot is locked")
    locked = false
    C_Container.UseContainerItem = use
    use(0, 1)
    W.RunTimers()
    eq(#W.sold, 1)
    eq(#W.timers, 0)
end)

test("closing the vendor stops the selling", function()
    local slots = {}
    for i = 1, 14 do slots[i] = { 0, i, 100 + i, 1, 0 } end
    local prices = {}
    for i = 1, 14 do prices[100 + i] = 1 end
    Fake({ slots = slots, prices = prices })
    Load()
    W.Fire("MERCHANT_SHOW")
    W.Fire("MERCHANT_CLOSED")
    W.RunTimers()
    eq(#W.sold, 12)
end)

test("repairs from the guild bank when allowed, else with own money", function()
    Fake({ repair = { 5000, guild = true } })
    Load()
    W.Fire("MERCHANT_SHOW")
    eq(W.repaired, "guild")
    Fake({ repair = { 5000, guild = true, limit = 100 } })
    Load()
    W.Fire("MERCHANT_SHOW")
    eq(W.repaired, "own", "the guild limit is too low")
    eq(W.money, 95000)
end)

test("switches and Shift turn it off", function()
    Fake({ slots = { { 0, 1, 10, 1, 0 } }, prices = { [10] = 5 }, repair = { 100 },
           db = { sell = false, repair = false } })
    Load()
    W.Fire("MERCHANT_SHOW")
    W.RunTimers()
    eq(#W.sold, 0); eq(W.repaired, nil)
    Fake({ slots = { { 0, 1, 10, 1, 0 } }, prices = { [10] = 5 }, repair = { 100 } })
    Load()
    W.shift = true
    W.Fire("MERCHANT_SHOW")
    eq(#W.sold, 0); eq(W.repaired, nil)
end)

test("short of money: sells the junk first, then repairs with what it brought", function()
    Fake({ slots = { { 0, 1, 10, 1, 0 } }, prices = { [10] = 600 }, repair = { 500 }, money = 100 })
    local use = C_Container.UseContainerItem
    C_Container.UseContainerItem = function(b, s) use(b, s); W.money = W.money + 600 end
    Load()
    W.Fire("MERCHANT_SHOW")
    eq(W.repaired, nil, "not before the sale")
    W.Drain()
    eq(W.repaired, "own")
    eq(W.money, 200)
    for _, line in ipairs(W.printed) do assert(not line:find("not enough money", 1, true), line) end
end)

test("selling more than 12 says only the last 12 come back; the safe switch sells 12", function()
    local slots, prices = {}, {}
    for i = 1, 15 do slots[i] = { 0, i, 100 + i, 1, 0 }; prices[100 + i] = 1 end
    Fake({ slots = slots, prices = prices })
    Load()
    W.Fire("MERCHANT_SHOW")
    W.Drain()
    eq(#W.sold, 15)
    assert(W.printed[#W.printed]:find("last 12", 1, true), W.printed[#W.printed])
    slots = {}
    for i = 1, 15 do slots[i] = { 0, i, 100 + i, 1, 0 } end
    Fake({ slots = slots, prices = prices, db = { safe = true } })
    Load()
    W.Fire("MERCHANT_SHOW")
    W.Drain()
    eq(#W.sold, 12)
    assert(not W.printed[#W.printed]:find("last 12", 1, true))
end)

test("the always-sell list: /gmc junk adds a white item, it sells, and protected items cannot join", function()
    Fake({ slots = { { 0, 1, 10, 1, 1 }, { 0, 2, 11, 1, 1 } }, prices = { [10] = 5, [11] = 7 } })
    local ns = Load()
    SlashCmdList.GULLIMERCHANT("junk item:10")
    eq(ns.db.junk[10], true)
    SlashCmdList.GULLIMERCHANT("junk 10")
    eq(ns.db.junk[10], nil, "a second time takes it off")
    SlashCmdList.GULLIMERCHANT("junk 10")
    GulliToolkit = { IsProtected = function(id) return id == 11 end }
    SlashCmdList.GULLIMERCHANT("junk 11")
    eq(ns.db.junk[11], nil)
    W.Fire("MERCHANT_SHOW")
    W.Drain()
    eq(#W.sold, 1); eq(W.sold[1], 10)
    GulliToolkit = nil
end)

test("an \"always sell\" item in WoW Forever's reagent bag is sold too", function()
    Fake({ slots = { { REAGENT_BAG, 1, 42, 1, 1 } }, prices = { [42] = 9 } })
    local ns = Load()
    ns.J.SetAlways(42, true)
    W.Fire("MERCHANT_SHOW")
    W.Drain()
    eq(#W.sold, 1); eq(W.sold[1], 42, "the reagent bag is one of the bags")
end)

test("both addons share the always-sell list", function()
    Fake({})
    local ns = Load()
    local other = {}
    ns.J.Attach(other)
    ns.J.SetAlways(42, true)
    eq(ns.db.junk[42], true); eq(other[42], true)
    eq(ns.J.IsAlways(42), true)
end)

test("bound gear the class cannot use sells only with its switch", function()
    -- A priest: plate (armour subclass 4) and an axe (weapon subclass 0) are no use; cloth is.
    local info = { [20] = { classID = 4, subclassID = 4, quality = 2 }, [21] = { classID = 2, subclassID = 0, quality = 1 },
                   [22] = { classID = 4, subclassID = 1, quality = 2 }, [23] = { classID = 4, subclassID = 4, quality = 2 } }
    local slots = { { 0, 1, 20, 1, 2 }, { 0, 2, 21, 1, 1 }, { 0, 3, 22, 1, 2 }, { 0, 4, 23, 1, 2 } }
    Fake({ slots = slots, info = info, prices = { [20] = 100, [21] = 50, [22] = 80, [23] = 90 },
           bound = { [1] = true, [2] = true, [3] = true } })
    local ns = Load()
    eq(#ns.Junk(), 0, "off by default")
    ns.db.unusable = true
    local junk = ns.Junk()
    eq(#junk, 2, "the unbound plate can still go to the auction house")
    eq(junk[1].id, 20); eq(junk[2].id, 21)
end)

test("an enchanter keeps gear that is better disenchanted, with its switch", function()
    -- the same priest: two bound green plate pieces of item level 30 (Soul Dust, Greater Astral
    -- Essence, a Large Glimmering Shard)
    local info = { [20] = { classID = 4, subclassID = 4, quality = 2, ilvl = 30, equipLoc = "INVTYPE_CHEST" },
                   [23] = { classID = 4, subclassID = 4, quality = 2, ilvl = 30, equipLoc = "INVTYPE_CHEST" } }
    local function fake()
        Fake({ slots = { { 0, 1, 20, 1, 2 }, { 0, 2, 23, 1, 2 } }, info = info, prices = { [20] = 100, [23] = 5000 },
               bound = { [1] = true, [2] = true } })
        local ns = Load()
        ns.db.unusable = true
        ns.Skin.AuctionPrice = function(id) return ({ [11083] = 400, [11082] = 3000, [11084] = 10000 })[id] end
        return ns
    end
    local ns = fake()
    eq(#ns.Junk(), 2, "no Enchanting: both are sold")
    C_SpellBook = { IsSpellKnown = function(id) return id == 13262 end }
    ns = fake()
    -- one disenchant brings 1850 less the auction's cut: more than 100, less than 5000
    local junk, _, kept = ns.Junk()
    eq(#junk, 1); eq(junk[1].id, 23); eq(kept, 1)
    assert(ns.StatusLine():find(ns.L.KEPT_DE:format(1), 1, true), "the status names what was kept: " .. ns.StatusLine())
    ns.db.deKeep = false
    junk, _, kept = ns.Junk()
    eq(#junk, 2, "the switch off sells it"); eq(kept, 0)
    ns.db.deKeep = true
    ns.Skin.AuctionPrice = function() return nil end
    eq(#ns.Junk(), 2, "without prices nothing is kept")
    ns.Skin.AuctionPrice = function() return 1000 end
    ns.J.SetAlways(20, true)
    eq(#ns.Junk(), 2, "the player's own always-sell list wins")
    ns.J.SetAlways(20, false)
    C_SpellBook = nil
end)

test("WoW Forever's weapon skills: a rogue's axe and a druid's polearm are theirs to use", function()
    local J = (Load()).J
    eq(J.CAN_USE.ROGUE.weapon[0], true, "one-handed axe")
    eq(J.CAN_USE.ROGUE.weapon[1], nil, "no two-handed axe")
    eq(J.CAN_USE.DRUID.weapon[6], true, "polearm")
    eq(J.CAN_USE.SHAMAN.weapon[15], true, "dagger")
end)

test("an item sold by hand twice is suggested, and can be added or dismissed", function()
    Fake({ slots = { { 0, 1, 30, 1, 1 }, { 0, 2, 31, 1, 1 } }, prices = { [30] = 5, [31] = 5 } })
    local ns = Load()
    W.Fire("MERCHANT_SHOW")
    W.hooks.UseContainerItem(0, 1)
    eq(#ns.Suggestions(), 0)
    W.hooks.UseContainerItem(0, 1)
    W.hooks.UseContainerItem(0, 2)
    W.hooks.UseContainerItem(0, 2)
    eq(#ns.Suggestions(), 2)
    ns.J.SetAlways(30, true)
    ns.Dismiss(31)
    eq(#ns.Suggestions(), 0)
    W.Fire("MERCHANT_CLOSED")
    W.hooks.UseContainerItem(0, 1)
    eq(ns.db.manual[31], nil, "away from a vendor a right-click uses the item")
end)

test("a quest item sold at a vendor is never suggested", function()
    Fake({ slots = { { 0, 1, 30, 1, 1 } }, prices = { [30] = 5 }, info = { [30] = { classID = 12, subclassID = 0 } },
        db = { manual = { [30] = 5 } } })
    local ns = Load()
    eq(#ns.Suggestions(), 0, "also one an older version counted")
    W.Fire("MERCHANT_SHOW")
    W.hooks.UseContainerItem(0, 1)
    eq(ns.db.manual[30], 5, "not counted")
end)

test("an unticked row is kept this session", function()
    Fake({ slots = { { 0, 1, 10, 1, 0 }, { 0, 2, 11, 1, 0 } }, prices = { [10] = 5, [11] = 5 } })
    local ns = Load()
    ns.skip[11] = true
    local sell = ns.ToSell()
    eq(#sell, 1); eq(sell[1].id, 10)
    ns.Toggle()
    local rows = ns.Rows()
    eq(#rows, 2)
end)

test("each tab of the window has its own rows", function()
    Fake({ slots = { { 0, 1, 10, 1, 0 }, { 0, 2, 30, 1, 1 }, { 0, 3, 31, 1, 1 } },
           prices = { [10] = 5, [30] = 5, [31] = 5, [32] = 5 } })
    local ns = Load()
    ns.J.SetAlways(30, true)
    ns.J.SetAlways(32, true)
    ns.db.manual[31] = 2
    ns.Toggle()
    local bags = ns.Rows(1)
    eq(#bags, 2, "the gray item and the always-sell item in the bags")
    for _, r in ipairs(bags) do eq(r.kind, "sell") end
    local always = ns.Rows(2)
    eq(#always, 2)
    for _, r in ipairs(always) do
        eq(r.kind, "always")
        eq(r.inBags == true, r.id == 30, "only the one in the bags is marked")
    end
    local sug = ns.Rows(3)
    eq(#sug, 1); eq(sug[1].kind, "suggest"); eq(sug[1].id, 31)
    ns.tab = 3
    ns.Refresh()
    eq(#ns.Rows(), 1, "the shown tab when none is given")
end)

test("the footer says what a sale sells and what to do", function()
    local slots, prices = {}, {}
    for i = 1, 14 do slots[i] = { 0, i, 100 + i, 1, 0 }; prices[100 + i] = 5 end
    Fake({ slots = slots, prices = prices })
    local ns = Load()
    local text, _, n = ns.StatusLine()
    eq(n, 14)
    assert(text:find("Open a vendor", 1, true), text)
    assert(text:find("last 12", 1, true), "more than the vendor buys back: " .. text)
    ns.db.safe = true
    ns.atVendor = true
    text, _, n = ns.StatusLine()
    eq(n, 12)
    assert(text:find("12 of 14", 1, true), text)
    assert(not text:find("Open a vendor", 1, true), text)
    for i = 1, 14 do ns.skip[100 + i] = true end
    text, _, n = ns.StatusLine()
    eq(n, 0); eq(text, ns.L.NO_JUNK)
end)

test("one chat line per visit", function()
    Fake({ slots = { { 0, 1, 10, 1, 0 } }, prices = { [10] = 5 }, repair = { 100 } })
    Load()
    W.Fire("MERCHANT_SHOW")
    W.Drain()
    eq(#W.printed, 1)
    assert(W.printed[1]:find("sold 1 junk", 1, true) and W.printed[1]:find("repaired", 1, true), W.printed[1])
end)

test("no money, no repair", function()
    Fake({ repair = { 5000 }, money = 10 })
    Load()
    W.Fire("MERCHANT_SHOW")
    eq(W.repaired, nil)
    assert(W.printed[#W.printed]:find("not enough money", 1, true))
end)

test("the window shows the junk value", function()
    Fake({ slots = { { 0, 1, 10, 2, 0 } }, prices = { [10] = 12345 } })
    local ns = Load()
    ns.Toggle()
    local _, total = ns.Junk()
    eq(total, 24690)
    eq(ns.Money(total), "2g 46s")
end)

test("the hub gets a summary, a reset and a tip on each switch", function()
    Fake({})
    local reg
    GulliToolkit = { Register = function(t) reg = t end }
    local ns = Load()
    GulliToolkit = nil
    for _, o in ipairs(reg.options) do assert(o.tip, "a tip for " .. o.label) end
    ns.db.sell = false
    reg.reset()
    eq(ns.db.sell, true)
    ns.session.sold, ns.session.value = 3, 120
    assert(reg.summary():find("3", 1, true))
end)

test("paused from the hub it sells nothing until it is started again", function()
    Fake({ slots = { { 0, 1, 10, 3, 0 } }, prices = { [10] = 5 } })
    local reg
    GulliToolkit = { Register = function(t) reg = t end }
    Load()
    GulliToolkit = nil
    reg.pause(true)
    W.Fire("MERCHANT_SHOW")
    W.RunTimers()
    eq(#W.sold, 0, "paused")
    W.Fire("MERCHANT_CLOSED")
    reg.pause(false)
    W.Fire("MERCHANT_SHOW")
    W.RunTimers()
    eq(#W.sold, 1, "started again")
end)

test("bag coins read each slot once, and a burst of updates redraws them once", function()
    local slots = {}
    for s = 1, 16 do slots[s] = { 0, s, 100 + s, 1, s % 2 == 0 and 0 or 1 } end
    local prices = {}
    for s = 1, 16 do prices[100 + s] = 5 end
    Fake({ slots = slots, prices = prices })
    local ns = Load()
    local buttons = {}
    for s = 1, 16 do
        local b = { GetBagID = function() return 0 end, GetID = function() return s end }
        b.CreateTexture = function()
            return { SetTexture = function() end, SetSize = function() end, SetPoint = function() end,
                     SetShown = function(_, v) b.shown = v end }
        end
        buttons[s] = b
    end
    ContainerFrame1 = { IsShown = function() return true end,
                        EnumerateValidItems = function() return ipairs(buttons) end }
    local reads, get = 0, C_Container.GetContainerItemInfo
    C_Container.GetContainerItemInfo = function(...) reads = reads + 1; return get(...) end
    ns.J.UpdateCoins()
    assert(reads <= 2 * 16, "slot reads: " .. reads)
    assert(buttons[2].shown and not buttons[1].shown, "coin on the gray item only")
    W.Drain()
    for _ = 1, 5 do W.Fire("BAG_UPDATE_DELAYED") end
    if W.hooks.ContainerFrame_Update then W.hooks.ContainerFrame_Update() end
    eq(#W.timers, 1, "one redraw queued")
    reads = 0
    W.RunTimers()
    assert(reads > 0 and reads <= 2 * 16, "redraw reads: " .. reads)
    ContainerFrame1 = nil
end)

test("the stat tiles leave out copper once there is gold", function()
    Fake({})
    local ns = Load()
    eq(ns.ShortMoney(25676), "2g 56s")
    eq(ns.ShortMoney(5676), "56s 76c")
    eq(ns.ShortMoney(0), "0c")
end)

-- Random bags at a vendor: only gray items with a price are sold, never a protected one.
test("random bags: sell only gray items with a price", function()
    math.randomseed(20261114)
    local sold = 0
    for round = 1, 200 do
        local slots, prices, quality = {}, {}, {}
        for i = 1, math.random(1, 30) do
            local id = 100 + math.random(40)
            quality[id] = quality[id] or math.random(0, 4)
            prices[id] = prices[id] or (math.random() < 0.8 and math.random(1, 500) or 0)
            slots[#slots + 1] = { math.floor((i - 1) / 16), (i - 1) % 16 + 1, id, 1, quality[id] }
        end
        local protectedId = 100 + math.random(40)
        Fake({ slots = slots, prices = prices })
        local ok, err = pcall(function()
            Load()
            GulliToolkit = { IsProtected = function(id) return id == protectedId end }
            W.Fire("MERCHANT_SHOW")
            for _ = 1, 5 do W.RunTimers() end
            sold = sold + #W.sold
            for _, id in ipairs(W.sold) do
                assert(id ~= protectedId, "sold a protected item")
                assert(quality[id] == 0, "sold item " .. id .. " of quality " .. quality[id])
                assert(prices[id] > 0, "sold item " .. id .. " without a price")
            end
        end)
        GulliToolkit = nil
        if not ok then error("round " .. round .. ": " .. tostring(err), 0) end
    end
    assert(sold > 100, "the rounds sold too little to prove anything: " .. sold)
end)

test("a junk item's tooltip line goes into the Gulli block and warns", function()
    Fake({ slots = { { 0, 1, 10, 3, 0 }, { 0, 2, 11, 1, 1 } }, prices = { [10] = 5, [11] = 100 } })
    local ns = Load()
    ns.J.InstallMarks({ JUNK_TIP = "junk: sold at the vendor", ALWAYS_TIP = "on your \"always sell\" list" })
    ns.J.SetAlways(10, true)
    local l = ns.J.TipLines(10)[1]
    assert(l, "no line for a junk item")
    eq(l.group, "state"); eq(l.color, ns.Skin.WARN)
    assert(l.icon and l.left:match("^%u"), "an icon and a capital: " .. l.left)
    ns.J.SetAlways(10, false)
    eq(#ns.J.TipLines(11), 0, "no line for the rest")
end)

test("junk rules keep gear whose look the player still collects", function()
    Fake({})
    local ns = Load()
    local gray = { id = 77, quality = 0, price = 5, classID = 4, subclassID = 1 }
    eq(ns.J.Tier(gray), 1, "gray gear is junk")
    GulliToolkit = { KeepsAppearance = function(id) return id == 77 end }
    eq(ns.J.Tier(gray), nil, "a new look stays")
    eq(ns.J.Tier({ id = 78, quality = 0, price = 5, classID = 4, subclassID = 1 }), 1, "others still go")
    GulliToolkit = nil
end)

test("a visit keeps what was sold and repaired, and the totals add up", function()
    Fake({ slots = { { 0, 1, 10, 2, 0 } }, prices = { [10] = 50 }, repair = { 300 } })
    UnitName = function(u) if u == "npc" then return "Grubb" end return "Tester" end
    local ns = Load()
    W.Fire("MERCHANT_SHOW")
    W.Drain()
    eq(#ns.db.visits, 1)
    local v = ns.db.visits[1]
    eq(v.who, "Grubb"); eq(v.sold, 1); eq(v.value, 100); eq(v.repair, 300)
    eq(ns.db.total.visits, 1); eq(ns.db.total.value, 100); eq(ns.db.total.repair, 300)
    W.Fire("MERCHANT_CLOSED")
    -- a visit that sells and repairs nothing is not kept
    W.repair = { 0 }
    W.Fire("MERCHANT_SHOW")
    W.Drain()
    eq(#ns.db.visits, 1)
    eq(ns.db.total.visits, 1)
end)

test("a secret vendor name is left out, and the list keeps only the newest visits", function()
    Fake({ repair = { 10 } })
    issecretvalue = function(v) return v == "SECRET" end
    UnitName = function(u) if u == "npc" then return "SECRET" end return "Tester" end
    local ns = Load()
    for _ = 1, ns.VISITS_MAX + 5 do
        W.Fire("MERCHANT_SHOW")
        W.Drain()
        W.Fire("MERCHANT_CLOSED")
    end
    eq(#ns.db.visits, ns.VISITS_MAX)
    eq(ns.db.visits[1].who, nil)
    eq(ns.db.total.visits, ns.VISITS_MAX + 5)
    issecretvalue = nil
end)

test("durability gives the whole gear and its most worn piece", function()
    Fake({})
    local ns = Load()
    eq(ns.Durability(), nil, "no call, no number")
    local dur = { [1] = { 50, 100 }, [5] = { 10, 100 } }
    GetInventoryItemDurability = function(slot) local d = dur[slot]; if d then return d[1], d[2] end end
    local all, low = ns.Durability()
    eq(all, 30); eq(low, 10)
    dur = {}
    eq(ns.Durability(), nil, "nothing that wears")
    GetInventoryItemDurability = nil
end)

test("the window shows the gear, the visits and their times", function()
    Fake({ db = { visits = { { at = 100000 - 7300, who = "Grubb", sold = 2, value = 500, repair = 0 } },
                  total = { visits = 3, sold = 9, value = 2000, repair = 700 } } })
    GetInventoryItemDurability = function(slot) if slot == 5 then return 15, 100 end end
    local ns = Load()
    ns.Toggle()
    eq(ns.Ago(100000 - 30), ns.L.AGO_NOW)
    eq(ns.Ago(100000 - 7300), ns.L.AGO_H:format(2))
    eq(ns.Ago(100000 - 200000), ns.L.AGO_D:format(2))
    assert(ns.GearColor(15) == ns.Skin.BAD and ns.GearColor(60) == ns.Skin.GOOD)
    assert(ns.VisitText(ns.db.visits[1]) ~= "")
    eq(ns.db.total.repair, 700, "older totals are kept")
    GetInventoryItemDurability = nil
end)

test("walking away without MERCHANT_CLOSED ends the visit: nothing is used outside", function()
    local slots, prices = {}, {}
    for i = 1, 16 do slots[i] = { 0, i, 100 + i, 1, 0 }; prices[100 + i] = 1 end
    Fake({ slots = slots, prices = prices })
    local ns = Load()
    W.Fire("MERCHANT_SHOW")
    eq(#W.sold, 12)
    W.Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", ns.Skin.PlaceKind("merchant"))
    eq(ns.atVendor, false); eq(ns.J.atVendor, false)
    W.Drain()
    eq(#W.sold, 12, "the rest stays in the bags")
    assert(W.printed[#W.printed]:find("sold 12 junk", 1, true), "what was sold is still told")
end)

test("a second Sell while a sale runs counts each item once", function()
    local slots, prices = {}, {}
    for i = 1, 16 do slots[i] = { 0, i, 100 + i, 1, 0 }; prices[100 + i] = 1 end
    Fake({ slots = slots, prices = prices })
    local ns = Load()
    W.Fire("MERCHANT_SHOW")
    ns.SellJunk()
    W.Drain()
    eq(#W.sold, 16)
    eq(ns.db.total.sold, 16)
end)

test("a sale another Gulli addon makes is not one by hand", function()
    Fake({ slots = { { 0, 1, 10, 1, 1 } }, prices = { [10] = 5 }, db = { sell = false } })
    local ns = Load()
    W.Fire("MERCHANT_SHOW")
    local byUse = W.hooks.UseContainerItem
    GulliJunkShared.sales = 1
    byUse(0, 1)
    eq(ns.db.manual[10], nil)
    GulliJunkShared.sales = 0
    byUse(0, 1)
    eq(ns.db.manual[10], 1)
    -- our own sale gives the mark back
    ns.J.Sell({ { bag = 0, slot = 1, id = 10, value = 5 } })
    eq(ns.J.Selling(), true)
    W.Drain()
    eq(ns.J.Selling(), false)
end)

test("an empty guild bank does not repair: the own money does", function()
    Fake({ repair = { 50, guild = true }, money = 1000 })
    local ns = Load()
    GetGuildBankMoney = function() return 10 end
    local cost, from = ns.Repair(true)
    eq(cost, 50); eq(from, "own"); eq(W.repaired, "own")
    GetGuildBankMoney = function() return 50 end
    cost, from = ns.Repair(true)
    eq(from, "guild")
    GetGuildBankMoney = nil
end)

test("broken visits, totals and counts of a save do not stop the addon", function()
    Fake({ db = { visits = { "x", { at = "y", value = {}, sold = 2 }, 5 }, total = { sold = "a", value = 0 / 0 },
                  manual = { [10] = "often", x = 4, [11] = 9 } } })
    local ns = Load()
    eq(#ns.db.visits, 1); eq(ns.db.visits[1].sold, 2); eq(ns.db.visits[1].value, 0)
    eq(ns.db.total.sold, 0); eq(ns.db.total.value, 0)
    eq(#ns.Suggestions(), 1)
    ns.CountVisit("sold", 1, 5)
    ns.Toggle()
    Fake({ db = { total = 7, visits = 3 } })
    eq(Load().db.total.visits, 0)
end)

W.finish()
