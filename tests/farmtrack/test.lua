-- Run from the repository root: lua5.1 tests/farmtrack/test.lua
local W = dofile("tests/farmtrack/wow.lua")
local test, eq = W.test, W.eq
local function near(a, b, msg) if type(a) ~= "number" or math.abs(a - b) > 1e-6 then error((msg or "value") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end end

local CLOTH, ORE = 4338, 2772

test("every language has every text", function()
    Fake({})
    W.CheckLocales(Load())
end)

test("what comes into the bags counts, what was there before does not", function()
    Fake({ bags = { [CLOTH] = 5 }, now = 0 })
    local ns = Load()
    W.now = 60; W.Loot(CLOTH, 3)
    W.now = 120; W.Loot(ORE, 2)
    eq(ns.s.items[CLOTH], 3)
    eq(ns.s.items[ORE], 2)
    W.Loot(CLOTH, -4) -- used or destroyed: no minus, and looting again counts again
    W.Loot(CLOTH, 2)
    eq(ns.s.items[CLOTH], 5)
end)

test("an item in the hand does not count when it goes back", function()
    Fake({ bags = { [CLOTH] = 20 } })
    local ns = Load()
    W.cursor = CLOTH; W.bags[CLOTH] = 0; W.Fire("CURSOR_CHANGED")
    W.cursor = nil; W.bags[CLOTH] = 20; W.Fire("CURSOR_CHANGED")
    eq(ns.s.items[CLOTH], nil)
end)

test("vendors, mail, bank, auction house and trade do not count", function()
    for _, ev in ipairs({ { "MERCHANT_SHOW", "MERCHANT_CLOSED" }, { "MAIL_SHOW", "MAIL_CLOSED" },
                          { "BANKFRAME_OPENED", "BANKFRAME_CLOSED" }, { "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED" },
                          { "TRADE_SHOW", "TRADE_CLOSED" } }) do
        Fake({ now = 100 })
        local ns = Load()
        W.Fire(ev[1])
        W.Loot(ORE, 10)
        W.Fire(ev[2])
        W.Loot(ORE, 1) -- still settling right after closing
        eq(ns.s.items[ORE], nil, ev[1])
        W.now = 110
        W.Loot(ORE, 2)
        eq(ns.s.items[ORE], 2, ev[1] .. " later")
    end
end)

test("a close event that never came does not stop the counting", function()
    Fake({ now = 100 })
    local ns = Load()
    -- the game knows the vendor window is shut
    W.Fire("MERCHANT_SHOW")
    MerchantFrame = W.stub(); MerchantFrame:Hide()
    W.now = 110
    W.Loot(ORE, 3)
    eq(ns.s.items[ORE], 3, "a hidden window does not keep the counter deaf")
    W.Money(500)
    eq(ns.s.money, 500)
    MerchantFrame = nil
    -- the interaction manager says the mailbox is over
    W.Fire("MAIL_SHOW")
    C_PlayerInteractionManager = { IsInteractingWithNpcOfType = function() return false end }
    Enum = { PlayerInteractionType = { MailInfo = 17, Merchant = 5, Banker = 8, Auctioneer = 21, TradePartner = 1 } }
    W.now = 120
    W.Loot(ORE, 1)
    eq(ns.s.items[ORE], 4)
    -- while it is still open, nothing counts
    C_PlayerInteractionManager.IsInteractingWithNpcOfType = function(k) return k == 8 end
    W.Fire("BANKFRAME_OPENED")
    W.Loot(ORE, 5)
    eq(ns.s.items[ORE], 4, "the bank is open")
    C_PlayerInteractionManager, Enum = nil, nil
    -- no way to ask the game: looting proves the window is gone
    W.Fire("TRADE_SHOW")
    W.Loot(ORE, 1)
    eq(ns.s.items[ORE], 4)
    W.Fire("LOOT_READY")
    W.now = 130
    W.Loot(ORE, 2)
    eq(ns.s.items[ORE], 6, "after looting it counts again")
    ns.Slash("debug")
end)

test("what comes out of the bank is never farmed, also when the bank window looks shut", function()
    Fake({ now = 100, bags = { [ORE] = 2 } })
    local ns = Load()
    local EPIC = 19288
    -- the bank: the old bank container (-1), readable only while the bank is open
    local bank, open = { [EPIC] = 1, [CLOTH] = 20 }, false
    local bags = C_Container
    C_Container = {
        GetContainerNumSlots = function(b)
            if b == -1 then return open and 28 or 0 end
            return bags.GetContainerNumSlots(b)
        end,
        GetContainerItemInfo = function(b, s)
            if b ~= -1 then return bags.GetContainerItemInfo(b, s) end
            local ids = {}
            for id, n in pairs(bank) do if n > 0 then ids[#ids + 1] = id end end
            table.sort(ids)
            local id = ids[s]
            return id and { itemID = id, stackCount = bank[id] } or nil
        end,
    }
    local function take(id, n) bank[id] = bank[id] - n; W.Loot(id, n) end
    open = true
    W.Fire("BANKFRAME_OPENED")
    -- a bank addon hides the game's frame and the interaction manager says no: the flag goes
    BankFrame = W.stub(); BankFrame:Hide()
    C_PlayerInteractionManager = { IsInteractingWithNpcOfType = function() return false end }
    Enum = { PlayerInteractionType = { MailInfo = 17, Merchant = 5, Banker = 8, Auctioneer = 21, TradePartner = 1 } }
    W.now = 110
    take(EPIC, 1)
    take(CLOTH, 5)
    eq(ns.busy.bank, nil, "the window looked shut")
    eq(ns.s.items[EPIC], nil, "an epic taken out of the bank")
    eq(ns.s.items[CLOTH], nil, "cloth taken out of the bank")
    -- disenchanted at the bank: what goes back in is not used up, what comes out is not made
    W.recipes[13262] = true
    W.Fire("UNIT_SPELLCAST_START", "player", "cast", 13262)
    bank[CLOTH] = bank[CLOTH] + 3; W.bags[CLOTH] = W.bags[CLOTH] - 3
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 13262)
    W.Fire("BAG_UPDATE_DELAYED")
    eq((ns.s.used or {})[CLOTH], nil, "put back into the bank, not used")
    -- a real gain at the bank still counts once the bank is shut
    open = false
    W.Fire("BANKFRAME_CLOSED")
    BankFrame, C_PlayerInteractionManager, Enum = nil, nil, nil
    W.now = 200
    W.Loot(ORE, 3)
    eq(ns.s.items[ORE], 3, "looting after the bank counts")
    eq(ns.bankWas, nil)
    C_Container = bags
end)

test("gear that is put on and taken off is never farmed", function()
    local GLOVES, OTHER, BAG, KNIFE = 501, 502, 503, 504
    local items = { [GLOVES] = { quality = 2, sell = 900, class = 4 }, [OTHER] = { quality = 2, sell = 700, class = 4 } }
    Fake({ now = 100, items = items, worn = { [10] = GLOVES, [31] = BAG, [18] = KNIFE }, bags = { [OTHER] = 1 } })
    W.wornCount[18] = 80
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", false, true)
    for _ = 1, 3 do -- off and on again, right away and after a while
        W.now = W.now + 1; W.Wear(10, nil)
        W.now = W.now + 1; W.Wear(10, GLOVES)
        W.now = W.now + 60
    end
    W.Wear(10, OTHER); W.Wear(10, GLOVES) -- one for the other
    W.Wear(31, nil); W.Wear(18, nil)      -- a bag out of its slot, a stack of throwing knives
    eq(next(ns.s.items), nil, "nothing was looted")
    eq(ns.SessionValue(), 0)
    -- the game tells of the slot first and of the bag a moment later
    W.now = W.now + 60
    W.worn[10] = nil; W.Fire("BAG_UPDATE_DELAYED")
    W.now = W.now + 1; W.Loot(GLOVES, 1)
    eq(ns.s.items[GLOVES], nil, "a late bag")
    -- the same gloves from a mob count, also with a pair on and right after a change
    W.now = W.now + 60; W.Loot(GLOVES, 1)
    eq(ns.s.items[GLOVES], 1, "a second pair is loot")
    W.Wear(10, GLOVES)
    W.Wear(10, nil, true); W.Loot(GLOVES, 1)
    eq(ns.s.items[GLOVES], 2, "one came off, one is loot")
    W.Wear(10, GLOVES); W.Wear(10, nil)
    eq(ns.s.items[GLOVES], 2, "looted, then worn and taken off: still once")
    -- off at a vendor whose window closes before the bags are looked at: nothing is owed any more
    W.Wear(10, GLOVES)
    W.now = W.now + 60
    W.Fire("MERCHANT_SHOW"); W.Wear(10, nil, true); W.Fire("MERCHANT_CLOSED")
    W.now = W.now + 1.5; W.Loot(GLOVES, 1)
    eq(ns.s.items[GLOVES], 3, "loot right after a vendor")
end)

test("throwing weapons used up are not owed to the bags", function()
    local KNIFE = 504
    Fake({ now = 100, worn = { [18] = KNIFE } })
    W.wornCount[18] = 80
    local ns = Load()
    W.wornCount[18] = 60 -- thrown, without a bag event
    W.now = 110; W.Loot(KNIFE, 20)
    eq(ns.s.items[KNIFE], 20)
end)

test("changing gear at the auction house or while crafting is no buy and no craft", function()
    local GLOVES, RING = 501, 505
    Fake({ now = 100, worn = { [10] = GLOVES }, bags = { [RING] = 1, [CLOTH] = 5 }, recipes = { [3275] = true } })
    local ns = Load()
    W.Fire("UNIT_SPELLCAST_START", "player", "cast", 3275)
    W.Wear(10, nil); W.Wear(11, RING)
    eq(next(ns.s.made), nil, "taken off, not made")
    eq(next(ns.s.used), nil, "put on, not used up")
    W.Fire("UNIT_SPELLCAST_STOP", "player", "cast", 3275)
    W.now = 200
    W.Fire("AUCTION_HOUSE_SHOW")
    W.Wear(11, nil)
    eq(ns.visit.got[RING], nil, "not bought")
end)

test("worn gear the client does not tell, or hides, changes nothing", function()
    local GLOVES = 501
    Fake({ now = 100, worn = {} })
    local ns = Load() -- at the login the slots may still be empty
    W.worn[10] = GLOVES; W.Fire("PLAYER_ENTERING_WORLD", true, false)
    W.now = 110; W.Wear(10, nil)
    eq(ns.s.items[GLOVES], nil)
    W.now = 120
    local HIDDEN = {}
    issecretvalue = function(v) return v == HIDDEN end
    W.worn[10] = HIDDEN; W.Loot(ORE, 1)
    W.worn[10] = nil; W.Loot(ORE, 1)
    issecretvalue = nil
    eq(ns.s.items[ORE], 2)
    GetInventoryItemID = nil
    W.now = 130; W.Loot(ORE, 1)
    eq(ns.s.items[ORE], 3)
end)

test("a quest item players trade counts at the auction, a bound one at nothing", function()
    local LUNG, BOUND, QUESTBOUND, NOPRICE = 8392, 602, 603, 604
    local items = { [LUNG] = { class = 12, bind = 0 }, [BOUND] = { class = 12, bind = 1 },
                    [QUESTBOUND] = { class = 12, bind = 4 }, [NOPRICE] = { class = 12, bind = 0, sell = 20 } }
    Fake({ now = 0, items = items, ah = { [LUNG] = 5000, [BOUND] = 9000, [QUESTBOUND] = 9000 } })
    local ns = Load()
    W.now = 60
    W.Loot(LUNG, 3); W.Loot(BOUND, 1); W.Loot(QUESTBOUND, 1); W.Loot(NOPRICE, 1)
    local v, how = ns.ItemValue(LUNG)
    eq(v, 5000); eq(how, "auction")
    for _, id in ipairs({ BOUND, QUESTBOUND, NOPRICE }) do
        v, how = ns.ItemValue(id)
        eq(v, 0, id); eq(how, "quest", id)
    end
    eq(ns.SessionValue(), 15000)
    eq(ns.Stats(60).est, 15000)
    eq((GulliFarmTrack.Worth({ [LUNG] = 2 })), 10000, "for Dungeon Journal too")
    -- a click counts it at the vendor's price, which is nothing, and a second one gives it back
    eq(#ns.WorthItems(), 1)
    ns.ToggleVendor(LUNG)
    eq(ns.SessionValue(), 0)
    local rows = ns.WorthItems()
    eq(#rows, 1, "the row stays, so the click can be taken back"); eq(rows[1].how, "forced"); assert(rows[1].click)
    ns.ToggleVendor(LUNG)
    eq(ns.SessionValue(), 15000)
    ns.SetPref("vendorOnly", true)
    eq(ns.SessionValue(), 0, "a vendor pays nothing for it")
    items[LUNG].sell = 30
    ns.Dirty()
    v, how = ns.ItemValue(LUNG)
    eq(v, 30); eq(how, "vendor")
    ns.SetPref("vendorOnly", false)
    items[LUNG].sell = 6000 -- a vendor that pays more wins
    v, how = ns.ItemValue(LUNG)
    eq(v, 6000); eq(how, "vendor")
end)

test("the bank read ends with a loot or a loading screen", function()
    Fake({ now = 100 })
    local ns = Load()
    local bags = C_Container
    C_Container = {
        GetContainerNumSlots = function(b) if b == -1 then return 28 end return bags.GetContainerNumSlots(b) end,
        GetContainerItemInfo = function(b, s) if b == -1 then return nil end return bags.GetContainerItemInfo(b, s) end,
    }
    W.Fire("BANKFRAME_OPENED")
    eq(type(ns.bankWas), "table")
    W.Fire("LOOT_READY")
    eq(ns.bankWas, nil, "looting ends it")
    W.Fire("BANKFRAME_OPENED")
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    eq(ns.bankWas, nil, "a loading screen ends it")
    C_Container = bags
end)

test("looted gold counts; vendor sales only with their switch; mail never", function()
    Fake({ money = 1000 })
    local ns = Load()
    W.Money(250)
    eq(ns.s.money, 250)
    W.Money(-100)
    eq(ns.s.money, 250, "spending does not take it away")
    W.Fire("MERCHANT_SHOW"); W.Money(500); W.Fire("MERCHANT_CLOSED")
    eq(ns.s.money, 750, "sales count by default")
    ns.SetPref("sales", false)
    W.Fire("MERCHANT_SHOW"); W.Money(500); W.Fire("MERCHANT_CLOSED")
    eq(ns.s.money, 750, "the switch stops it")
    ns.SetPref("sales", true)
    W.Fire("MAIL_SHOW"); W.Money(10000); W.Fire("MAIL_CLOSED")
    eq(ns.s.money, 750, "mail is not farmed")
end)

test("mail and the auction house count only with their switch", function()
    Fake({ now = 100, money = 1000 })
    local ns = Load()
    eq(ns.db.mail, false, "off by default")
    -- a letter taken through another addon's mail window: the game's frame is hidden
    W.Fire("MAIL_SHOW")
    MailFrame = W.stub(); MailFrame:Hide()
    ns.MailTake()
    W.Loot(ORE, 4); W.Money(5000)
    eq(ns.s.items[ORE], nil, "items from a letter")
    eq(ns.s.money, 0, "gold from a letter")
    MailFrame = nil
    W.Fire("MAIL_CLOSED")
    -- looting while the game still says the auction house is open keeps it closed off
    C_PlayerInteractionManager = { IsInteractingWithNpcOfType = function(k) return k == 21 end }
    Enum = { PlayerInteractionType = { MailInfo = 17, Merchant = 5, Banker = 8, Auctioneer = 21, TradePartner = 1 } }
    W.now = 120
    W.Fire("AUCTION_HOUSE_SHOW"); W.Fire("LOOT_READY")
    W.Loot(ORE, 2)
    eq(ns.s.items[ORE], nil, "an auction buy")
    W.Fire("AUCTION_HOUSE_CLOSED")
    C_PlayerInteractionManager, Enum = nil, nil
    -- with the switch, both count
    ns.SetPref("mail", true)
    W.now = 130
    W.Fire("MAIL_SHOW"); ns.MailTake()
    W.Loot(ORE, 3); W.Money(700)
    eq(ns.s.items[ORE], 3, "letters count with the switch")
    eq(ns.s.money, 700)
    W.Fire("MAIL_CLOSED")
    W.Fire("AUCTION_HOUSE_SHOW"); W.Loot(ORE, 1); W.Fire("AUCTION_HOUSE_CLOSED")
    eq(ns.s.items[ORE], 4, "auction buys count with the switch")
    -- the bank stays out either way
    W.Fire("BANKFRAME_OPENED"); W.Loot(ORE, 5); W.Fire("BANKFRAME_CLOSED")
    eq(ns.s.items[ORE], 4, "the bank never counts")
end)

test("the loot's worth: vendor, auction, disenchant, and the gold looted", function()
    local GREY, TOOTH, CLOTH2, BLUE, BLUE_BOP, GREEN, QUEST, UNKNOWN = 1, 2, 3, 4, 5, 6, 7, 8
    local items = {
        [GREY] = { quality = 0, sell = 100, class = 4 },
        [TOOTH] = { quality = 1, sell = 20, class = 15 },              -- plain white: vendor
        [CLOTH2] = { quality = 1, sell = 50, class = 7 },              -- trade goods: auction
        [BLUE] = { quality = 3, sell = 1000, class = 4, bind = 2 },    -- BoE blue: auction
        [BLUE_BOP] = { quality = 3, sell = 900, class = 2, bind = 1 }, -- bound: vendor
        [GREEN] = { quality = 2, sell = 300, class = 4, bind = 2, ilvl = 33 },
        [QUEST] = { quality = 1, sell = 0, class = 12 },
        [9] = { quality = 1, sell = 1, class = 15 },                   -- a writ: no vendor worth
        [10] = { quality = 1, sell = 1, class = 15, bind = 1 },        -- bound: stays at the vendor
    }
    Fake({ items = items, ah = { [9] = 25000, [10] = 25000, [CLOTH2] = 400, [BLUE] = 50000, [BLUE_BOP] = 99999, [TOOTH] = 9999,
                                 [11083] = 400, [11134] = 1500 } })
    local ns = Load()
    W.Loot(GREY, 2); W.Loot(TOOTH, 3); W.Loot(CLOTH2, 10); W.Loot(BLUE, 1); W.Loot(BLUE_BOP, 1)
    W.Loot(GREEN, 1); W.Loot(QUEST, 1); W.Loot(UNKNOWN, 1)
    W.Money(777)
    eq(select(2, ns.ItemValue(TOOTH)), "vendor", "a white tooth goes to a vendor, not the auction")
    eq(select(2, ns.ItemValue(CLOTH2)), "auction")
    eq(select(2, ns.ItemValue(BLUE)), "auction")
    eq(select(2, ns.ItemValue(BLUE_BOP)), "vendor")
    eq(select(2, ns.ItemValue(GREEN)), "vendor", "no Enchanting: a vendor")
    eq(ns.ItemValue(9), 25000, "a tradeable item a vendor pays nothing for goes to the auction")
    eq(ns.ItemValue(10), 1)
    local total, unknown = ns.SessionValue()
    eq(unknown, 1, "an item the client does not know yet")
    eq(total, 777 + 200 + 60 + 4000 + 50000 + 900 + 300)
    -- with Enchanting gear is worth its disenchant, when that beats the vendor: a green of 33 on
    -- WoW Forever's table (75% of 3.5 Soul Dust, 20% of 1.5 Lesser Mystic Essence, the shard unpriced)
    Fake({ items = items, enchanter = true, ah = { [11083] = 400, [11134] = 1000, [14344] = 20000, [BLUE] = 50000 } })
    ns = Load()
    near(ns.ItemValue(GREEN, true), 0.75 * 3.5 * 400 + 0.2 * 1.5 * 1000)
    eq(select(2, ns.ItemValue(GREEN, true)), "disenchant")
    -- the player's switch: an enchanter who does not disenchant the loot
    ns.SetPref("disenchant", false)
    local off = select(2, ns.ItemValue(GREEN, true))
    if off == "disenchant" then error("the switch stops the disenchant count") end
    ns.SetPref("disenchant", true)
    eq(select(2, ns.ItemValue(GREEN, true)), "disenchant")
    eq(select(2, ns.ItemValue(BLUE_BOP, true)), "vendor", "a bound blue with no shard price: the vendor")
    W.ah[11134] = 50; W.ah[11083] = 50
    eq(ns.ItemValue(GREEN, true), 300, "the vendor when it pays more")
    -- without Auctionator everything counts at the vendor
    Fake({ items = items })
    ns = Load()
    eq(ns.ItemValue(BLUE), 1000)
    -- vendor only: no auction and no disenchanting, every item at the vendor's price
    Fake({ items = items, enchanter = true, ah = { [9] = 25000, [CLOTH2] = 400, [BLUE] = 50000, [11137] = 2000, [11134] = 1500 } })
    ns = Load()
    ns.SetPref("vendorOnly", true)
    eq(ns.ItemValue(BLUE), 1000)
    eq(select(2, ns.ItemValue(CLOTH2)), "vendor")
    eq(select(2, ns.ItemValue(GREEN, true)), "vendor", "no disenchanting with vendor only")
    eq(select(2, ns.ItemValue(9)), "vendor")
    eq(select(2, ns.ItemValue(QUEST)), "quest")
    ns.SetPref("vendorOnly", false)
    eq(select(2, ns.ItemValue(BLUE)), "auction", "back to the auction when it goes off")
end)

test("the Session tab shows how the estimate is made, item by item", function()
    local GREY, CLOTH, NOPRICE, QUEST, UNKNOWN = 1, 2, 3, 4, 5
    local items = {
        [GREY] = { quality = 0, sell = 100, class = 4 },
        [CLOTH] = { quality = 1, sell = 50, class = 7 },
        [NOPRICE] = { quality = 1, sell = 30, class = 7 },
        [QUEST] = { quality = 1, sell = 0, class = 12 },
    }
    Fake({ items = items, ah = { [CLOTH] = 400 } })
    local ns = Load()
    W.Loot(GREY, 2); W.Loot(CLOTH, 10); W.Loot(NOPRICE, 3); W.Loot(QUEST, 1); W.Loot(UNKNOWN, 1)
    W.Money(1000)
    W.Fire("MERCHANT_SHOW"); W.Loot(GREY, -2); W.Money(200); W.Fire("MERCHANT_CLOSED")
    local rows = ns.WorthRows()
    eq(rows[1].id, CLOTH, "the most worth first"); eq(rows[1].total, 4000); eq(rows[1].how, "auction")
    eq(rows[2].how, "vendor"); eq(rows[2].total, 200)
    eq(rows[3].how, "noprice", "an auction item without a price counts at the vendor"); eq(rows[3].total, 90)
    eq(rows[4].how, "quest"); eq(rows[4].total, 0)
    eq(rows[5].how, "unknown", "not known yet: last")
    local p = ns.WorthParts()
    eq(p.gold, 1000, "the vendor sale is not gold looted")
    eq(p.sold, 200)
    eq(p.by.auction, 4000); eq(p.by.vendor, 200); eq(p.by.noprice, 90)
    eq(p.total, ns.SessionValue(), "the parts make the panel's worth")
    eq(p.total, 1000 + 4000 + 200 + 90)
    local lines, note = ns.WorthLines()
    eq(#lines, 6)
    assert(note:find("200", 1, true) or note:find("2s", 1, true), note)
    assert(note:find(ns.L.NOTE_NOPRICE, 1, true), "says why some items count at the vendor")
    eq(#ns.WorthItems(), 3, "items that add nothing are left off the list")
    ns.Toggle()
    local _, _, tabs, pages = ns.Parts()
    eq(#pages, 5, "Session, Farm, Gold, Places, Settings")
    for i = 2, 5 do tabs:Select(i); ns.Refresh() end
    tabs:Select(1)
    ns.Refresh()
end)

test("the hub's session card gets the worth of the looted items", function()
    Fake({ items = { [9] = { quality = 0, sell = 100 } } })
    local ns = Load()
    eq(ns.Session(), nil, "nothing looted")
    W.Money(500)
    eq(ns.Session(), nil, "gold is the hub's own number")
    W.Loot(9, 3)
    local d = ns.Session()
    eq(d.worth, 300, "the items only, without the gold")
    eq(d.tile, nil)
    eq(ns.ItemsWorth(), 300)
    eq(ns.SessionValue(), 800)
end)

test("other addons read the session's items and the worth of a list", function()
    local W = Fake({ items = { [1] = { quality = 0, sell = 100 }, [2] = { quality = 1, sell = 50, class = 7 } } })
    local ns = Load()
    W.Loot(1, 3)
    local got = GulliFarmTrack.Items()
    eq(got[1], 3)
    got[1] = 99
    eq(ns.s.items[1], 3, "a copy")
    eq((GulliFarmTrack.Worth({ [1] = 2, [2] = 1 })), 250)
    local total, unknown = GulliFarmTrack.Worth({ [77] = 1 })
    eq(total, 0); eq(unknown, 1, "an item the client does not know counts as nothing")
    eq(GulliFarmTrack.Worth("x"), nil)
end)

test("the panel shows by itself once the session has income, and sales are not counted twice", function()
    Fake({ items = { [9] = { quality = 0, sell = 100 } } })
    local ns = Load()
    ns.SetPref("panel", true)
    ns.Refresh()
    assert(not ns.Parts(), "no panel: no target and no income yet")
    assert(not ns.PanelShown())
    W.Loot(9, 2)
    ns.Refresh()
    local panel = ns.Parts()
    assert(panel and panel:IsShown(), "income alone shows the panel")
    assert(ns.WorthText():find("2s"), ns.WorthText())
    W.Fire("MERCHANT_SHOW"); W.Loot(9, -2); W.Money(200); W.Fire("MERCHANT_CLOSED")
    eq(ns.s.money, 200, "the sale counts as gold")
    eq(ns.SessionValue(), 200, "but the worth counts the loot only once")
    -- New on the panel: the player asked for the session, so the panel stays with its zeros
    panel.btns.new:GetScript("OnClick")(panel.btns.new)
    assert(not ns.HasIncome(), "a new session has no income")
    assert(ns.PanelShown() and panel:IsShown(), "the panel stays after New")
    -- a session the game started (a login after leaving) waits for income again
    ns.Start()
    assert(not ns.PanelShown(), "no panel before the first loot of a session nobody asked for")
    ns.Start(nil, true)
    ns.SetPref("panel", false)
    assert(not ns.PanelShown(), "the hub's switch hides it")
end)

test("crafting counts only the end product, less what the reagents cost at the auction", function()
    local SMELT, FORGE, BAR, SWORD = 1001, 1002, 3860, 7941
    local items = {
        [ORE] = { quality = 1, sell = 5, class = 7 }, [BAR] = { quality = 1, sell = 20, class = 7 },
        [SWORD] = { quality = 2, sell = 50000, class = 2, ilvl = 40 },
    }
    Fake({ items = items, ah = { [ORE] = 150, [BAR] = 300 }, money = 100000, recipes = { [SMELT] = true, [FORGE] = true } })
    local ns = Load()
    -- 20 ore bought at the auction for 2000 copper (100 each, under the auction's price now)
    W.Fire("AUCTION_HOUSE_SHOW")
    W.Money(-2000); W.Loot(ORE, 20)
    W.Fire("AUCTION_HOUSE_CLOSED")
    eq(ns.s.items[ORE], nil, "an auction buy is not loot")
    eq(ns.s.lots[ORE].n, 20); eq(ns.s.lots[ORE].copper, 2000)
    -- smelted: two ore a bar
    W.now = W.now + 10
    for _ = 1, 10 do W.Craft(SMELT, { [ORE] = 2 }, { [BAR] = 1 }) end
    eq(ns.s.items[BAR], nil, "a crafted bar is not loot")
    eq(ns.s.made[BAR], 10); eq(ns.s.used[ORE], 20)
    eq(ns.CraftWorth(), 10 * 300 - 2000, "the bars less what the ore cost")
    eq(ns.SessionValue(), 1000)
    -- the bars into a sword, sold to a vendor: the bars count once, the sword once
    W.Craft(FORGE, { [BAR] = 10 }, { [SWORD] = 1 })
    eq(ns.CraftWorth(), 50000 - 2000, "the end product less what was bought")
    W.now = W.now + 10
    W.Fire("MERCHANT_SHOW"); W.Loot(SWORD, -1); W.Money(50000); W.Fire("MERCHANT_CLOSED")
    eq(ns.s.money, 50000, "the sale is gold")
    eq(ns.SessionValue(), 48000, "and the sword's worth counts only once")
    local p = ns.WorthParts()
    eq(p.craft, 48000); eq(p.items, 0); eq(p.total, ns.SessionValue())
    local lines, note = ns.WorthLines()
    eq(#lines, 6)
    assert(note:find(ns.L.NOTE_CRAFT, 1, true), note)
    local used
    for _, r in ipairs(ns.WorthItems()) do if r.how == "used" then used = r end end
    assert(used and used.total < 0, "a used reagent takes off on the list")
    -- the hub gets the same worth, also below zero
    eq(ns.Session().worth, 48000)
    -- later loot counts again as loot
    W.now = W.now + 10
    W.Loot(ORE, 3)
    eq(ns.s.items[ORE], 3)
end)

test("farmed ore smelted counts as the bars, a disenchant as its dust", function()
    local SMELT, BAR, GREEN, DUST = 1001, 3860, 5, 11137
    local items = {
        [ORE] = { quality = 1, sell = 5, class = 7 }, [BAR] = { quality = 1, sell = 20, class = 7 },
        [GREEN] = { quality = 2, sell = 900, class = 4, ilvl = 35 }, [DUST] = { quality = 1, sell = 10, class = 7 },
    }
    Fake({ items = items, ah = { [ORE] = 150, [BAR] = 400, [DUST] = 2000, [11083] = 400, [11134] = 1000 }, recipes = { [SMELT] = true },
           enchanter = true })
    local ns = Load()
    W.Loot(ORE, 4)
    W.now = W.now + 10
    W.Craft(SMELT, { [ORE] = 2 }, { [BAR] = 1 }); W.Craft(SMELT, { [ORE] = 2 }, { [BAR] = 1 })
    eq(ns.SessionValue(), 800, "4 ore looted, now 2 bars")
    -- disenchanting a looted green: the item goes at the cast, the dust comes with the loot
    W.now = W.now + 10
    W.Loot(GREEN, 1)
    near(ns.SessionValue(), 800 + 0.75 * 3.5 * 400 + 0.2 * 1.5 * 1000, "the green at its disenchant")
    W.Fire("UNIT_SPELLCAST_START", "player", "cast", 13262)
    W.bags[GREEN] = 0
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 13262)
    W.Fire("BAG_UPDATE_DELAYED")
    W.Fire("LOOT_READY")
    W.now = W.now + 20 -- the loot window waits for a click
    W.Loot(DUST, 1)
    W.Fire("LOOT_CLOSED")
    eq(ns.s.items[DUST], nil, "the dust is not new loot")
    eq(ns.SessionValue(), 800 + 2000, "the green became its dust")
    W.now = W.now + 10
    W.Loot(DUST, 1)
    eq(ns.s.items[DUST], 1, "after the craft, loot counts again")
end)

test("a cast that is no craft changes nothing, and crafting needs no open window", function()
    Fake({ items = { [ORE] = { quality = 1, sell = 5, class = 7 } } })
    local ns = Load()
    W.Fire("UNIT_SPELLCAST_START", "player", "cast", 133) -- a fireball
    W.Fire("UNIT_SPELLCAST_STOP", "player", "cast", 133)
    W.Loot(ORE, 2)
    eq(ns.s.items[ORE], 2)
    eq(ns.Crafting(), false)
    W.Fire("UNIT_SPELLCAST_START", "party1", "cast", 13262)
    eq(ns.Crafting(), false, "another unit's cast")
    issecretvalue = function() return true end
    eq(ns.IsCraft(13262), false, "a secret spell id")
end)

test("gathering is loot: skinning, mining and herbs count, and so does the mob's loot after them", function()
    local LEATHER, MEDIUM, TOOTH = 2318, 2319, 5470
    local items = { [LEATHER] = { quality = 1, sell = 15, class = 7 }, [MEDIUM] = { quality = 1, sell = 25, class = 7 },
                    [TOOTH] = { quality = 0, sell = 40, class = 15 } }
    -- the game lists Skinning as a recipe that gathers; a Forever rank by its flag alone
    Fake({ items = items, recipes = { [8617] = true, [990001] = { gather = true } } })
    local ns = Load()
    local function skin(spell, id, n)
        W.Fire("UNIT_SPELLCAST_START", "player", "cast", spell)
        W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", spell)
        W.Fire("UNIT_SPELLCAST_STOP", "player", "cast", spell)
        W.Fire("LOOT_READY")
        W.Loot(id, n)
        W.Fire("LOOT_CLOSED")
    end
    skin(8617, LEATHER, 2)
    eq(ns.s.items[LEATHER], 2, "skinned leather is farmed")
    eq(ns.s.made[LEATHER], nil, "and was not made")
    eq(ns.Crafting(), false)
    W.Loot(TOOTH, 1) -- the next mob's loot right after
    eq(ns.s.items[TOOTH], 1)
    skin(990001, MEDIUM, 1)
    eq(ns.s.items[MEDIUM], 1, "a gathering recipe the list does not name")
    eq(ns.IsCraft(2575), false, "mining")
    eq(ns.IsCraft(2366), false, "herb gathering")
end)

test("a spell that is no recipe never starts a craft", function()
    local BOLT, SKIN, OIL, OILED, WATER, SMELT = 116, 1240963, 20749, 25122, 8079, 1001
    Fake({ items = { [CLOTH] = { quality = 1, sell = 150, class = 7 } }, bags = { [OIL] = 1, [WATER] = 5 },
           recipes = { [BOLT] = { ability = true }, [SKIN] = { ability = true }, [SMELT] = true } })
    local ns = Load()
    local shown = W.stub(); shown:Hide()
    ProfessionsFrame = shown
    local function cast(spell)
        W.Fire("UNIT_SPELLCAST_START", "player", "cast", spell)
        W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", spell)
    end
    local n = 0
    local function clean(spell, what)
        W.now = W.now + 10
        cast(spell)
        eq(ns.Crafting(), false, what)
        W.Loot(CLOTH, 1); n = n + 1
        eq(ns.s.items[CLOTH], n, what .. ": the cloth right after it is loot")
        eq(ns.s.made[CLOTH], nil, what)
    end
    clean(BOLT, "a combat spell the game has in its table of abilities")
    clean(SKIN, "a skinning rank no list of ours names")
    clean(OILED, "oil put on a weapon")
    W.Loot(OIL, -1); W.Loot(WATER, -1)
    eq(ns.s.used[OIL], nil, "the oil was used up, not crafted with"); eq(ns.s.used[WATER], nil)
    -- a profession window that is shown (or only says so) makes no craft of other spells
    shown:Show()
    clean(BOLT, "a combat spell with the window shown"); clean(OILED, "oil with the window shown")
    -- a craft the game gives no recipe for, but calls a trade skill
    W.now = W.now + 10
    UnitCastingInfo = function() return "Craft", "", 1, 0, 1000, true, "cast", false, 777 end
    cast(777)
    eq(ns.Crafting(), true, "the game's own trade skill mark")
    eq(ns.IsCraft(BOLT), false)
    UnitCastingInfo, ProfessionsFrame = nil, nil
    eq(ns.IsCraft(SMELT), true, "a real recipe")
    -- smelting is of the Mining skill line, and still a craft: ore and bars never count twice
    W.recipes[2657] = true
    C_TradeSkillUI.GetProfessionInfoByRecipeID = function() return { professionID = 2575, parentProfessionID = 186 } end
    eq(ns.IsCraft(2657), true, "smelting copper")
    -- no category to read: only the game's trade skill mark counts
    C_TradeSkillUI.GetRecipeInfo = function(id) return { recipeID = id } end
    eq(ns.IsCraft(BOLT), false, "an answer without a category")
end)

-- A loot window with these slots: { id, count, guid, guid's count, ... }. `take`: the bags get it.
local function Window(slots)
    GetNumLootItems = function() return #slots end
    GetLootSlotLink = function(i) return slots[i] and ("|Hitem:%d:|h[x]|h"):format(slots[i][1]) end
    GetLootSlotInfo = function(i) if slots[i] then return 1, "x", slots[i][2] end end
    GetLootSourceInfo = function(i) if slots[i] then return unpack(slots[i], 3) end end
    W.Fire("LOOT_READY")
end
local function CloseWindow()
    W.Fire("LOOT_CLOSED")
    GetNumLootItems, GetLootSlotLink, GetLootSlotInfo, GetLootSourceInfo = nil, nil, nil, nil
end
local function Disenchant()
    W.Fire("UNIT_SPELLCAST_START", "player", "cast", 13262)
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 13262)
end

test("a mob looted right after a craft is loot, and never keeps the crafting going", function()
    local SMELT, BAR, DUST, GUN = 1001, 3860, 11137, 4372
    Fake({ items = { [CLOTH] = { quality = 1, sell = 150, class = 7 }, [DUST] = { quality = 1, sell = 10, class = 7 },
                     [GUN] = { quality = 2, sell = 6400, class = 2, ilvl = 40 }, [BAR] = { quality = 1, sell = 20, class = 7 },
                     [ORE] = { quality = 1, sell = 5, class = 7 } }, recipes = { [SMELT] = true } })
    local ns = Load()
    Disenchant()
    Window({ { DUST, 2, "Item-1-0-1", 2 } })
    W.now = W.now + 5
    W.Loot(DUST, 2); CloseWindow()
    eq(ns.s.made[DUST], 2, "the disenchant's dust")
    -- corpse after corpse, each a second after the last
    for i = 1, 6 do
        W.now = W.now + 1
        Window({ { CLOTH, 3, "Creature-0-1-0-0-7-" .. i, 3 } })
        W.Loot(CLOTH, 3); CloseWindow()
    end
    eq(ns.s.items[CLOTH], 18, "the mobs' cloth is loot")
    eq(ns.s.made[CLOTH], nil, "and none of it was made")
    eq(ns.Crafting(), false, "the craft ended on its own time")

    -- the bags may tell only after the window closed; the window may be told twice
    W.now = W.now + 10
    Disenchant()
    local slots = { { GUN, 1, "Creature-0-1-0-0-7-9", 1 } }
    Window(slots); Window(slots); CloseWindow()
    W.Loot(GUN, 1)
    eq(ns.s.items[GUN], 1); eq(ns.s.made[GUN], nil)
    W.Loot(GUN, 1)
    eq(ns.s.made[GUN], 1, "what the corpse did not hold is the craft's")

    -- told again once a slot is cleared, before the bags say so: both things are still loot
    W.now = W.now + 10
    Disenchant()
    Window({ { CLOTH, 3, "Creature-0-1-0-0-7-11", 3 }, { GUN, 1, "Creature-0-1-0-0-7-11", 1 } })
    Window({ { GUN, 1, "Creature-0-1-0-0-7-11", 1 } })
    W.Loot(CLOTH, 3); W.Loot(GUN, 1); CloseWindow()
    eq(ns.s.items[CLOTH], 21); eq(ns.s.items[GUN], 2)

    -- opening clams after smelting is loot too: smelting opens no window
    W.now = W.now + 10
    W.Craft(SMELT, {}, {})
    for i = 1, 3 do
        Window({ { CLOTH, 1, "Item-1-0-" .. i, 1 } })
        W.Loot(CLOTH, 1); CloseWindow(); W.now = W.now + 1
    end
    eq(ns.s.items[CLOTH], 24); eq(ns.s.made[CLOTH], nil)

    -- what a craft makes after a corpse's window is still made
    W.now = W.now + 10
    Window({ { BAR, 1, "Creature-0-1-0-0-7-10", 1 } })
    W.Loot(BAR, 1); CloseWindow()
    W.Loot(ORE, 2)
    W.Craft(SMELT, { [ORE] = 2 }, { [BAR] = 1 })
    eq(ns.s.items[BAR], 1); eq(ns.s.made[BAR], 1); eq(ns.s.used[ORE], 2)
end)

test("loot whose source the game hides is the craft's only after a disenchant", function()
    local SMELT = 1001
    Fake({ items = { [CLOTH] = { quality = 1, sell = 150, class = 7 } }, recipes = { [SMELT] = true } })
    local ns = Load()
    W.Craft(SMELT, {}, {})
    issecretvalue = function(v) return v == "hidden" end
    Window({ { CLOTH, 2, "hidden", 2 } })
    W.now = W.now + 5
    W.Loot(CLOTH, 2); CloseWindow()
    eq(ns.s.items[CLOTH], 2, "smelting opens no loot window")
    W.now = W.now + 10
    Disenchant()
    Window({ { CLOTH, 1, "hidden", 1 } })
    W.now = W.now + 5
    W.Loot(CLOTH, 1); CloseWindow()
    eq(ns.s.made[CLOTH], 1, "a disenchant does")
    for _ = 1, 4 do -- one window a cast: the next ones are not the disenchant's
        W.now = W.now + 1
        Window({ { CLOTH, 1, "hidden", "hidden" } })
        W.Loot(CLOTH, 1); CloseWindow()
    end
    eq(ns.s.made[CLOTH], 1); eq(ns.s.items[CLOTH], 6)
    -- a window whose close was never told ends at a loading screen
    W.now = W.now + 10
    Disenchant()
    Window({ { CLOTH, 1, "Item-1-0-1", 1 } })
    W.now = W.now + 60
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    eq(ns.Crafting(), false)
    CloseWindow()
    issecretvalue = nil
end)

test("with the mail switch, auction buys count as farmed and their cost goes off", function()
    Fake({ items = { [ORE] = { quality = 1, sell = 5, class = 7 } }, ah = { [ORE] = 150 }, money = 10000 })
    local ns = Load()
    ns.SetPref("mail", true)
    W.Fire("AUCTION_HOUSE_SHOW")
    W.Money(-1000); W.Loot(ORE, 10)
    W.Fire("AUCTION_HOUSE_CLOSED")
    eq(ns.s.items[ORE], 10)
    eq(ns.s.spent, 1000)
    eq(ns.s.lots, nil, "no lots: the ore is loot already")
    eq(ns.SessionValue(), 1500 - 1000)
    eq(ns.WorthParts().spent, 1000)
end)

test("targets: at most three, one per item, gold once", function()
    Fake({})
    local ns = Load()
    assert(ns.AddTarget("item", CLOTH, 100))
    assert(ns.AddTarget("item", CLOTH, 40), "the same item sets its goal")
    eq(#ns.Targets(), 1)
    eq(ns.Targets()[1].goal, 40)
    assert(ns.AddTarget("gold"))
    assert(ns.AddTarget("item", ORE))
    assert(not ns.AddTarget("item", 999), "full")
    assert(ns.Tracked("gold"))
    ns.RemoveTarget(2)
    assert(not ns.Tracked("gold"))
    eq(ns.Targets()[2].id, ORE)
end)

test("the hub's session card gets the first item target that gained as a tile", function()
    Fake({ now = 0 })
    local got
    GulliToolkit = { Register = function(m) got = m end }
    local ns = Load()
    eq(got.session(), nil, "no target")
    ns.AddTarget("gold")
    ns.AddTarget("item", ORE)
    ns.AddTarget("item", CLOTH)
    eq(got.session(), nil, "nothing gained yet")
    ns.Gain("gold", 5000, 10)
    eq(got.session(), nil, "gold is the hub's own number")
    W.now = 60; W.Loot(CLOTH, 86)
    local s = got.session()
    eq(s.value, nil, "a tile only: it never leads the card")
    eq(s.tile.value, "86")
    eq(s.tile.label, ns.ItemName(CLOTH))
    eq(#s.tip.rows, 2, "every target that gained is a line of the tooltip")
    GulliToolkit = nil
end)

test("rate, goal and time to the goal", function()
    Fake({ now = 0 })
    local ns = Load()
    ns.AddTarget("item", CLOTH, 100)
    W.now = 1800; W.Loot(CLOTH, 25)
    local i = ns.Info(ns.Targets()[1], 1800)
    eq(i.gained, 25)
    eq(i.rate, 25 * 3600 / ns.IDLE, "30 minutes before the first loot count as a 10 minute break")
    eq(i.pct, 0.25)
    eq(i.eta, math.floor(75 / i.rate * 3600))
    assert(not i.done)
end)

test("a reached goal tells once, with a notice and the hub's feed", function()
    Fake({ now = 0 })
    local notes = {}
    GulliToolkit = { Register = function() end, Notify = function(k, t) notes[#notes + 1] = k .. ": " .. t end }
    local ns = Load()
    local toasts = 0
    ns.OnGoal = function() toasts = toasts + 1 end
    ns.AddTarget("item", CLOTH, 10)
    W.now = 300; W.Loot(CLOTH, 8)
    eq(#notes, 0)
    W.Loot(CLOTH, 4)
    W.Loot(CLOTH, 4)
    eq(#notes, 1)
    eq(toasts, 1)
    assert(notes[1]:find("Item4338", 1, true), notes[1])
    ns.SetPref("alert", false)
    ns.AddTarget("gold", nil, 100)
    W.Money(200)
    eq(#notes, 2, "the feed always gets it")
    eq(toasts, 1, "the switch stops the notice")
end)

test("a /reload keeps the session, a new login starts one; targets stay", function()
    Fake({ now = 0 })
    local ns = Load()
    ns.AddTarget("item", CLOTH)
    W.Loot(CLOTH, 7)
    local db, cdb = GulliFarmTrackDB, GulliFarmTrackCharDB
    Fake({ now = 50, db = db, cdb = cdb, bags = { [CLOTH] = 7 } })
    ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", false, true)
    eq(ns.s.items[CLOTH], 7)
    W.Fire("PLAYER_LOGOUT")
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    eq(ns.s.items[CLOTH], 7, "a quick relog keeps the session")
    W.now = W.now + ns.Skin.RELOG_KEEP + 1
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    eq(ns.s.items[CLOTH], nil)
    eq(#ns.Targets(), 1)
end)

test("slash commands add items by link or id, gold with a goal in gold", function()
    Fake({})
    local ns = Load()
    ns.Slash("add |cffffffff|Hitem:4338::::::::20:::::|h[Mageweave Cloth]|h|r 60")
    eq(ns.Targets()[1].id, CLOTH)
    eq(ns.Targets()[1].goal, 60)
    ns.Slash("add 2772")
    eq(ns.Targets()[2].id, ORE)
    ns.Slash("gold 5")
    eq(ns.Targets()[3].goal, 50000)
    ns.Slash("clear")
    eq(#ns.Targets(), 0)
end)

test("the Farm tab adds an item typed as an id, a link or a name", function()
    Fake({})
    local ns = Load()
    ns.Window():Show()
    local box = W.stub()
    box:SetText("4338")
    eq(ns.AddTyped(box), true)
    eq(ns.Targets()[1].id, CLOTH)
    eq(box:GetText(), "", "the box empties after an add")
    box:SetText("|cffffffff|Hitem:2772::::::::20:::::|h[Iron Ore]|h|r")
    ns.AddTyped(box)
    eq(ns.Targets()[2].id, ORE)
    ns.Slash("clear")
    W.Loot(ORE, 3)
    box:SetText("  item2772 ")
    eq(ns.AddTyped(box), true, "a name of an item in the bags, any case")
    eq(ns.Targets()[1].id, ORE)
    box:SetText("no such thing")
    eq(ns.AddTyped(box), false)
    eq(#ns.Targets(), 1)
    eq(ns.ParseItem(""), nil)
end)

test("the panel shows with a target, or in the Unlock mode to place it", function()
    Fake({})
    local ns = Load()
    eq(ns.db.panel, false, "it starts hidden")
    ns.SetPref("panel", true)
    ns.Refresh()
    local panel = ns.Parts()
    assert(not panel, "no panel without a target")
    ns.Move(true)
    panel = ns.Parts()
    assert(panel and panel:IsShown(), "the Unlock mode shows it")
    eq(rawget(panel, "mover"):IsShown(), true)
    ns.Move(false)
    assert(not panel:IsShown())
    ns.AddTarget("item", CLOTH, 20)
    assert(panel:IsShown())
    ns.SetPref("panel", false)
    assert(not panel:IsShown(), "the switch hides it")
    ns.Move(true)
    assert(panel:IsShown(), "/gulli move shows it")
end)

test("the window draws targets and loot", function()
    Fake({ now = 0 })
    local ns = Load()
    ns.AddTarget("item", CLOTH, 20)
    ns.AddTarget("gold", nil, 10000)
    W.now = 600; W.Loot(CLOTH, 4); W.Loot(ORE, 9); W.Money(1234)
    ns.Window():Show()
    ns.Refresh()
    local rows = ns.LootRows()
    eq(rows[1].kind, "gold")
    eq(rows[2].id, ORE)
    eq(rows[3].id, CLOTH)
    local text = ns.Summary()
    eq(text, "Item4338: 4 of 20, 24/h")
end)

test("the hub gets the module's window and switches", function()
    Fake({})
    local got
    GulliToolkit = { Register = function(m) got = m end }
    local ns = Load()
    eq(got.key, "FarmTrack")
    assert(got.window() == ns.Window())
    eq(#got.options, 4, "the panel's show switch is the hub's, in Frames on screen")
    got.options[1].set(false)
    eq(ns.db.sales, false)
    local fr = got.frames[1]
    eq(fr.key, "panel"); eq(fr.get(), false)
    assert(fr.frame(), "the hub gets the panel")
    fr.set(true)
    eq(ns.db.panel, true)
end)

test("older saves hide the panel once and lose the lock", function()
    Fake({ db = { panel = true, locked = false } })
    local ns = Load()
    eq(ns.db.panel, false); eq(ns.db.locked, nil)
    ns.SetPref("panel", true)
    ns.Reset()
    eq(ns.db.hudHidden, true, "a reset does not hide it again later")
end)

test("GulliFarmTrack.Goal gives what the session looted against the item's goal (audit C2)", function()
    Fake({ bags = {}, now = 0 })
    local ns = Load()
    ns.cdb.targets = { { kind = "item", id = CLOTH, goal = 20 } }
    W.now = 60; W.Loot(CLOTH, 3)
    local got, goal = GulliFarmTrack.Goal(CLOTH)
    eq(got, 3); eq(goal, 20)
    eq(GulliFarmTrack.Goal(ORE), nil, "no goal")
end)

-- The money side of a farm ----------------------------------------------------------------------

local A = dofile("tests/fakeapis.lua")
local JUNK, SWORD, POTION = 9, 50, 60
local FARM = { [JUNK] = { quality = 0, sell = 100 }, [CLOTH] = { quality = 1, sell = 50, class = 7 },
               [SWORD] = { quality = 3, sell = 5000, class = 2, bind = 2, ilvl = 40 },
               [POTION] = { quality = 1, sell = 25, class = 0 } }

test("a pause by hand stops the clock and the counting; away and resting pause by themselves", function()
    Fake({ now = 0, items = FARM })
    local ns = Load()
    W.now = 100; W.Loot(JUNK, 1)
    eq(ns.Active(), 100)
    ns.TogglePause()
    eq(ns.Paused(), "manual")
    W.now = 400; W.Loot(JUNK, 5); W.Money(300)
    eq(ns.s.items[JUNK], 1, "nothing counts while paused by hand")
    eq(ns.s.money, 0)
    eq(ns.Active(), 100, "the clock waits")
    W.afk = true; W.Fire("PLAYER_FLAGS_CHANGED", "player")
    eq(ns.Paused(), "manual", "an automatic reason never replaces the player's own pause")
    W.afk = false
    ns.TogglePause()
    eq(ns.Paused(), nil)
    W.now = 460; W.Loot(JUNK, 1)
    eq(ns.s.items[JUNK], 2)
    eq(ns.Active(), 160)
    -- away: the clock waits, and loot means the player is back
    W.afk = true; W.Fire("PLAYER_FLAGS_CHANGED", "player")
    eq(ns.Paused(), "afk")
    W.now = 1000
    eq(ns.Active(), 160)
    W.Loot(JUNK, 1)
    eq(ns.Paused(), nil, "loot ends the away pause")
    eq(ns.s.items[JUNK], 3)
    W.afk = false
    -- resting: a sale in town counts, the clock still waits
    W.resting = true; W.Fire("PLAYER_UPDATE_RESTING")
    eq(ns.Paused(), "resting")
    W.Fire("MERCHANT_SHOW"); W.Loot(JUNK, -3); W.Money(300); W.Fire("MERCHANT_CLOSED")
    eq(ns.s.money, 300)
    eq(ns.Paused(), "resting")
    W.resting = false; W.Fire("PLAYER_UPDATE_RESTING")
    eq(ns.Paused(), nil)
    -- the switch
    ns.SetPref("autoPause", false)
    W.resting = true; W.Fire("PLAYER_UPDATE_RESTING")
    eq(ns.Paused(), nil, "auto pause is off")
    ns.SetPref("autoPause", true)
    eq(ns.Paused(), "resting")
    ns.SetPref("autoPause", false)
    eq(ns.Paused(), nil, "switching it off ends an automatic pause")
end)

test("a capital city pauses like an inn", function()
    Fake({ now = 0, zone = "Tanaris" })
    local ns = Load()
    W.Enter(nil, "Orgrimmar")
    eq(ns.Paused(), "resting")
    W.Enter(nil, "Durotar")
    eq(ns.Paused(), nil)
end)

test("time and loot belong to the place farmed, and join the numbers kept when the session ends", function()
    Fake({ now = 0, zone = "Tanaris", items = FARM, ah = { [CLOTH] = 400 } })
    local ns = Load()
    W.now = 100; W.Loot(JUNK, 2); W.Money(500)
    W.Enter(nil, "Un'Goro Crater")
    W.now = 300; W.Loot(CLOTH, 3)
    local p = ns.Places({}, 300)
    eq(p.places, 2)
    eq(#p.zones, 2)
    eq(p.zones[1].name, "Un'Goro Crater", "the most gold first")
    eq(p.zones[1].total, 1200); eq(p.zones[1].confirmed, 0, "an auction price is an estimate")
    eq(p.zones[1].elapsed, 200)
    eq(p.zones[2].total, 700); eq(p.zones[2].confirmed, 700, "coins and vendor prices are safe")
    eq(p.zones[2].elapsed, 100)
    eq(p.total, 1900); eq(p.confirmed, 700); eq(p.ahEst, 1200)
    eq(p.zones[2].gph, math.floor(700 * 3600 / 100 + 0.5))
    eq(#ns.Places({ filter = "inst" }, 300).zones, 0)
    eq(#ns.Places({ filter = "zone" }, 300).zones, 2)
    eq(ns.Places({ sort = "total", asc = true }, 300).zones[1].name, "Tanaris")
    eq(GulliFarmTrackDB.life, nil, "nothing is kept before the session ends")
    ns.Start(300)
    local lt = GulliFarmTrackDB.life["Player-1-0001"]
    eq(lt.zones["world:Tanaris"].raw, 500); eq(lt.zones["world:Tanaris"].vendor, 200)
    eq(lt.zones["world:Un'Goro Crater"].est, 1200)
    eq(lt.sec, 300)
    local again = ns.Places({}, 300)
    eq(again.total, 1900, "the same numbers after the commit")
    ns.Start(300)
    eq(ns.Places({}, 300).total, 1900, "a second commit adds nothing")
end)

test("a vendor sale is no coin of the place: its loot counted already", function()
    Fake({ now = 0, items = FARM })
    local ns = Load()
    W.now = 60; W.Loot(JUNK, 2)
    W.Fire("MERCHANT_SHOW"); W.Loot(JUNK, -2); W.Money(200); W.Fire("MERCHANT_CLOSED")
    eq(ns.Places({}, 60).total, 200)
end)

test("a dungeon run is timed with Instance Limit's entry, a walk out and back goes on with it", function()
    Fake({ now = 0, items = FARM })
    local st = { run = nil, status = { hour = 2, limit = 5, nextFree = 600 } }
    local ns = Load()
    GulliInstanceLimit = A.InstanceLimit(st)
    local ZF = { name = "Zul'Farrak", id = 209 }
    W.now = 100; st.run = { t = 100 }; W.Enter(ZF)
    eq(ns.s.run.key, "inst:209")
    W.now = 400; W.Loot(JUNK, 3); W.Money(1000)
    local r = ns.RunState(400)
    eq(r.n, 1); eq(r.elapsed, 300); eq(r.pace, "first"); eq(r.copper, 1300); eq(r.name, "Zul'Farrak")
    -- out and back into the same entry: the same run, the time outside not counted
    W.now = 500; W.Enter(nil, "Tanaris")
    eq(ns.RunState(500), nil, "outside there is no run to show")
    assert(ns.s.run, "but it waits")
    W.now = 560; W.Enter(ZF)
    eq(ns.RunState(660).elapsed, 500)
    eq(ns.RunState(660).n, 1)
    -- a reset: Instance Limit counts a new entry
    W.now = 700; W.Enter(nil, "Tanaris")
    W.now = 720; st.run = { t = 720 }; W.Enter(ZF)
    local lz = GulliFarmTrackDB.life["Player-1-0001"].zones["inst:209"]
    eq(lz.runs, 1); eq(lz.best, 540); eq(lz.last, 540)
    eq(#lz.samples, 1); eq(lz.samples[1].copper, 1300); eq(lz.samples[1].confirmed, 1300)
    local r2 = ns.RunState(820)
    eq(r2.n, 2); eq(r2.pb, 540); eq(r2.pace, "ahead"); eq(r2.delta, 100 - 540)
    eq(ns.RunState(1400).pace, "behind")
    -- a look inside without loot is no run
    W.now = 1500; W.Enter(nil, "Tanaris")
    W.now = 1520; st.run = { t = 1520 }; W.Enter(ZF)
    eq(lz.runs, 1, "a run without loot does not count")
    -- the limit line
    local l = ns.LimitLine()
    eq(l.used, 2); eq(l.limit, 5); eq(l.wait, 600)
    -- a pause stops the run clock too
    W.now = 1600; ns.TogglePause()
    eq(ns.RunState(1900).elapsed, 80); assert(ns.RunState(1900).paused)
    W.now = 2000; ns.TogglePause()
    eq(ns.RunState(2010).elapsed, 90)
    -- staying out longer than the wait ends the run
    W.now = 2100; W.Loot(JUNK, 1)
    W.now = 2200; W.Enter(nil, "Tanaris")
    W.now = 2200 + ns.RUN_BACK + 5; W.Fire("ZONE_CHANGED_NEW_AREA")
    eq(ns.s.run, nil)
    eq(lz.runs, 2)
end)

test("without Instance Limit a run ends once the player is outside alive, a ghost goes on", function()
    Fake({ now = 0, items = FARM })
    local ns = Load()
    local ZF = { name = "Zul'Farrak", id = 209 }
    W.now = 100; W.Enter(ZF)
    W.now = 200; W.Loot(JUNK, 1)
    eq(ns.LimitLine(), nil)
    W.dead = true; W.now = 300; W.Enter(nil, "Tanaris")
    assert(ns.s.run, "a ghost runs back")
    W.dead = false; W.now = 360; W.Enter(ZF)
    eq(ns.RunState(400).elapsed, 240)
    W.now = 500; W.Enter(nil, "Tanaris")
    eq(ns.s.run, nil, "alive outside: over")
    eq(GulliFarmTrackDB.life["Player-1-0001"].zones["inst:209"].runs, 1)
    -- a /reload inside goes on with the run
    W.now = 600; W.Enter(ZF)
    W.now = 700; W.Loot(JUNK, 1)
    W.Fire("PLAYER_LOGOUT")
    W.now = 720; W.Fire("PLAYER_ENTERING_WORLD", false, true); W.RunTimers()
    assert(ns.s.run and not ns.s.run.leftAt, "the same run")
    eq(ns.RunState(820).elapsed, 200)
    -- an answer that is broken counts as no Instance Limit
    GulliInstanceLimit = { Run = function() error("x") end, Status = function() return "?" end }
    eq(ns.LimitLine(), nil)
    W.now = 900; W.Fire("ZONE_CHANGED_NEW_AREA")
    assert(ns.s.run)
end)

test("the typical run is the median of the last runs, from three runs on", function()
    Fake({})
    local ns = Load()
    eq(ns.Typical({}), nil)
    local two = ns.Typical({ { copper = 100, confirmed = 50, sec = 60 }, { copper = 900, confirmed = 60, sec = 90 } })
    eq(two.n, 2); eq(two.typical, nil, "two runs say nothing yet")
    local five = ns.Typical({ { copper = 100, confirmed = 10, sec = 600 }, { copper = 90000, confirmed = 30, sec = 500 },
                              { copper = 300, confirmed = 20, sec = 700 }, { copper = 200, confirmed = 40, sec = 400 },
                              { copper = 250, confirmed = 25, sec = 650 } })
    eq(five.typical, 250, "one expensive drop does not decide")
    eq(five.confirmed, 25); eq(five.sec, 600); eq(five.low, 100); eq(five.high, 90000)
    local four = ns.Typical({ { copper = 100 }, { copper = 200 }, { copper = 400 }, { copper = 800 } })
    eq(four.typical, 300)
    -- the places keep the newest runs only
    local runs = {}
    for i = 1, 7 do runs[i] = { at = i, copper = i * 100, confirmed = i * 10, sec = 60 } end
    GulliFarmTrackDB.life = { ["Player-1-0001"] = { zones = { ["inst:1"] = { name = "Deadmines", inst = true, raw = 2800,
        vendor = 0, est = 0, runs = 7, sec = 420, runSec = 420, measuredRuns = 7, measuredCopper = 2800, measuredSec = 420,
        best = 55, samples = runs } } } }
    local z = ns.Places({}).zones[1]
    eq(#z.samples, ns.SAMPLE); eq(z.typical, 500); eq(z.avgPerRun, 400); eq(z.best, 55); eq(z.runs, 7)
    assert(z.isInstance)
end)

test("repairs and used consumables are costs, each behind its switch", function()
    Fake({ now = 0, money = 100000, items = FARM, bags = { [POTION] = 5 } })
    local ns = Load()
    W.now = 600; W.Loot(JUNK, 10)
    eq(ns.Stats(600).total, 1000)
    W.repair = 300
    W.Fire("MERCHANT_SHOW")
    W.repair = 0; W.Money(-300)
    eq(ns.s.repair, 300)
    W.Money(-5000) -- a purchase is no repair
    W.RunTimers()
    eq(ns.s.repair, 300)
    W.Fire("MERCHANT_CLOSED")
    ns.Dirty()
    local st = ns.Stats(600)
    eq(st.repair, 300); eq(st.costs, 300); eq(st.total, 700); eq(st.gross, 1000)
    eq(st.gph, math.floor(700 * 3600 / 600 + 0.5))
    ns.SetPref("deductRepairs", false)
    eq(ns.Stats(600).total, 1000)
    -- the durability told a moment after the money
    ns.SetPref("deductRepairs", true)
    W.repair = 200; W.Fire("MERCHANT_SHOW")
    W.Money(-200)
    eq(ns.s.repair, 300, "the quote has not fallen yet")
    W.repair = 0; W.Fire("UPDATE_INVENTORY_DURABILITY")
    eq(ns.s.repair, 500)
    W.Fire("MERCHANT_CLOSED")
    -- a potion drunk in the field
    W.now = 700; W.Loot(POTION, -2)
    eq(ns.s.consumable, 50)
    eq(ns.Stats(700).consumable, 0, "off at first")
    ns.SetPref("deductConsumables", true)
    eq(ns.Stats(700).consumable, 50)
    eq(ns.Stats(700).total, 1000 - 500 - 50)
    W.Loot(JUNK, -1)
    eq(ns.s.consumable, 50, "junk that left the bags is no consumable")
end)

test("a slow seller counts at the vendor, and a click counts any item at the vendor", function()
    Fake({ now = 0, items = FARM, ah = { [SWORD] = 90000, [CLOTH] = 400 }, ahAge = { [SWORD] = 2.5 } })
    local ns = Load()
    local v, how = ns.ItemValue(SWORD)
    eq(v, 5000); eq(how, "slow")
    ns.SetPref("slow", false)
    v, how = ns.ItemValue(SWORD)
    eq(v, 90000); eq(how, "auction")
    ns.SetPref("slow", true)
    W.ahAge[SWORD] = 1
    eq(select(2, ns.ItemValue(SWORD)), "auction", "a fresh price is believed")
    -- the click
    W.now = 60; W.Loot(CLOTH, 2)
    eq(ns.Stats(60).est, 800); eq(ns.Stats(60).safe, 0)
    local row = ns.WorthItems()[1]
    assert(row.click, "an auction item can be counted at the vendor")
    ns.ToggleVendor(CLOTH)
    assert(ns.VendorForced(CLOTH))
    v, how = ns.ItemValue(CLOTH)
    eq(v, 50); eq(how, "forced")
    local st = ns.Stats(60)
    eq(st.safe, 100); eq(st.est, 0); eq(st.total, 100)
    eq(ns.WorthItems()[1].how, "forced")
    ns.ToggleVendor(CLOTH)
    eq(select(2, ns.ItemValue(CLOTH)), "auction")
    eq(GulliFarmTrackDB.vendorItems[CLOTH], nil)
    -- the window's row takes the click
    ns.Toggle()
    local lines, note = ns.WorthLines()
    assert(note:find(ns.L.NOTE_CLICK, 1, true), "the note says a click changes it")
    assert(#lines > 0)
end)

test("a valuable drop tells once, from the amount the player set", function()
    Fake({ now = 0, items = FARM, ah = { [SWORD] = 250000, [CLOTH] = 400 } })
    local ns = Load()
    ns.Skin.Toast = function(t) W.toasts[#W.toasts + 1] = t end
    W.now = 10; W.Loot(CLOTH, 1)
    eq(#W.toasts, 0)
    W.Loot(SWORD, 1)
    eq(#W.toasts, 1)
    eq(W.toasts[1].key, "FarmTrack:drop")
    ns.SetPref("dropGold", 50)
    W.Loot(SWORD, 1)
    eq(#W.toasts, 1, "under the amount")
    ns.SetPref("dropGold", 20); ns.SetPref("drop", false)
    W.Loot(SWORD, 1)
    eq(#W.toasts, 1, "the switch stops it")
end)

test("the panel's numbers: safe and estimate, wallet and bags, the run and the limit", function()
    Fake({ now = 0, items = FARM, ah = { [CLOTH] = 400 } })
    local st = { run = { t = 0 }, status = { hour = 5, limit = 5, nextFree = 754 } }
    local ns = Load()
    GulliInstanceLimit = A.InstanceLimit(st)
    ns.SetPref("panel", true)
    W.Enter({ name = "Zul'Farrak", id = 209 })
    W.now = 600; W.Loot(JUNK, 6); W.Loot(CLOTH, 1); W.Money(1000)
    local v = ns.PanelView(600)
    eq(v.stats.safe, 1600); eq(v.stats.est, 400); eq(v.stats.total, 2000)
    eq(v.stats.received, 1000); eq(v.stats.left, 1000)
    eq(v.safeShare, 0.8)
    eq(v.run.elapsed, 600); eq(v.limit.used, 5)
    assert(not v.compact)
    local tx = ns.PanelTexts(v)
    assert(tx.rate and tx.total and tx.safe and tx.est)
    eq(tx.run.time, "10:00")
    assert(tx.run.name:find("Zul'Farrak", 1, true))
    assert(tx.limit:find("5/5", 1, true), tx.limit)
    assert(tx.wait and tx.wait:find("12:34", 1, true), tostring(tx.wait))
    assert(#tx.lines >= 2)
    ns.Refresh()
    local panel = ns.Parts()
    assert(panel and panel:IsShown())
    -- the switches of its lines
    ns.SetPref("runLine", false); ns.SetPref("limitLine", false)
    v = ns.PanelView(600)
    eq(v.run, nil); eq(v.limit, nil)
    eq(ns.PanelTexts(v).run, nil)
    -- folded to one line, and paused
    ns.SetPref("compact", true)
    ns.TogglePause()
    v = ns.PanelView(600)
    assert(v.compact); eq(v.paused, "manual")
    tx = ns.PanelTexts(v)
    assert(tx.mini and tx.tag == ns.L.PAUSE_MANUAL)
    ns.Refresh()
    eq(ns.Clock(59), "0:59"); eq(ns.Clock(3730), "1:02:10")
end)

-- The panel as a frame with a height and a place: W.Top() is where its top edge stands on a
-- screen 768 high, W.Drag(point, relPoint, x, y) a drag that ended with the point the game chose.
local function realPanel(spec)
    Fake(spec)
    local create, at, high, panel = CreateFrame, nil, 0, nil
    CreateFrame = function(kind, name, ...)
        local f = create(kind, name, ...)
        if name == "GulliFarmTrackPanel" then
            panel = f
            rawset(f, "SetSize", function(_, _, h) high = h end)
            rawset(f, "SetHeight", function(_, h) high = h end)
            rawset(f, "GetHeight", function() return high end)
            rawset(f, "ClearAllPoints", function() at = nil end)
            rawset(f, "SetPoint", function(_, p, rel, rp, x, y) at = { p, rel, rp, x, y } end)
            rawset(f, "GetPoint", function() return at[1], at[2], at[3], at[4], at[5] end)
        end
        return f
    end
    local function up(p) return p:find("TOP") and 1 or p:find("BOTTOM") and 0 or 0.5 end
    function W.Top() return 768 * up(at[3]) + at[5] + high * (1 - up(at[1])) end
    function W.Drag(p, rp, x, y)
        at = { p, UIParent, rp, x, y }
        local top = W.Top()
        panel.mover.opts.save(p, rp, x, y)
        return top
    end
    function W.High() return high end
    local ns = Load()
    ns.SetPref("panel", true)
    W.Money(1000); ns.Refresh()
    return ns, function() return panel end
end

local POINTS = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }

test("the panel folds to its top edge, wherever it was dragged", function()
    local ns = realPanel({ now = 0 })
    for _, compact in ipairs({ false, true }) do
        for _, p in ipairs(POINTS) do
            ns.SetPref("compact", compact); ns.Refresh()
            local top = W.Drag(p, p, 10, 20)
            near(W.Top(), top, p .. " after the drag")
            local was = W.High()
            ns.SetPref("compact", not compact); ns.Refresh()
            assert(W.High() ~= was, "the height did not change")
            near(W.Top(), top, p .. " after the fold")
            ns.SetPref("compact", compact); ns.Refresh()
            near(W.Top(), top, p .. " and back")
            -- a line more under it: the head stays too
            ns.AddTarget("gold"); ns.Refresh()
            near(W.Top(), top, p .. " with a target")
            ns.RemoveTarget(1); ns.Refresh()
        end
    end
end)

test("a place of an older version stands where it stood, and then folds to its top", function()
    for _, compact in ipairs({ false, true }) do
        for _, p in ipairs(POINTS) do
            local ns = realPanel({ now = 0, db = { hudHidden = true, runCardOn = true, compact = compact, point = { p, "CENTER", 5, -30 } } })
            local share = p:find("TOP") and 0 or p:find("BOTTOM") and 1 or 0.5
            local top = 768 / 2 - 30 + W.High() * share
            near(W.Top(), top, p .. " after the update")
            ns.SetPref("compact", not compact); ns.Refresh()
            near(W.Top(), top, p .. " after the fold")
            -- a reload while it is folded the other way
            local db = ns.db
            local again = realPanel({ now = 0, db = db })
            near(W.Top(), top, p .. " after a reload")
            again.SetPref("compact", compact); again.Refresh()
            near(W.Top(), top, p .. " unfolded after it")
        end
    end
end)

test("the default place folds to its top too, also after a right click put it back", function()
    local ns, panel = realPanel({ now = 0 })
    local top = 768 / 2 + 120 + W.High() / 2
    near(W.Top(), top, "the default place")
    ns.SetPref("compact", true); ns.Refresh()
    near(W.Top(), top, "folded")
    ns.SetPref("compact", false); ns.Refresh()
    W.Drag("BOTTOMLEFT", "BOTTOMLEFT", 10, 20)
    panel().mover.opts.reset()
    near(W.Top(), top, "put back")
    ns.SetPref("compact", true); ns.Refresh()
    near(W.Top(), top, "put back and folded")
end)

test("the Places tab: built when first shown, filtered, sorted, a place removed and brought back", function()
    Fake({ now = 0, zone = "Tanaris", items = FARM })
    local ns = Load()
    GulliFarmTrackDB.life = {
        ["Player-1-0001"] = { name = "Tester", sec = 7200, zones = {
            ["inst:209"] = { name = "Zul'Farrak", inst = true, raw = 50000, vendor = 30000, est = 20000, runs = 4, sec = 3600,
                runSec = 3600, measuredRuns = 4, measuredCopper = 100000, measuredSec = 3600, best = 800, bestAt = 5,
                samples = { { at = 4, copper = 30000, confirmed = 20000, sec = 900 }, { at = 3, copper = 20000, confirmed = 20000, sec = 800 },
                            { at = 2, copper = 25000, confirmed = 20000, sec = 950 }, { at = 1, copper = 25000, confirmed = 20000, sec = 950 } } },
            ["world:Tanaris"] = { name = "Tanaris", raw = 1000, vendor = 2000, est = 0, runs = 0, sec = 3600 } } },
        ["Player-1-0002"] = { name = "Alt", sec = 600, zones = {
            ["world:Tanaris"] = { name = "Tanaris", raw = 500, vendor = 0, est = 0, runs = 0, sec = 600 } } },
    }
    ns.Skin.Toast = function(t) W.toasts[#W.toasts + 1] = t end
    ns.Toggle()
    local _, _, tabs, pages = ns.Parts()
    local before = #W.frames
    tabs:Select(4)
    assert(#W.frames > before, "the page is built when its tab first shows")
    local view = ns.PlaceView(0)
    eq(#view.zones, 2); eq(view.zones[1].name, "Zul'Farrak")
    eq(view.zones[2].total, 3500, "both characters' Tanaris")
    local row = ns.PlaceRow(view.zones[1])
    assert(row.runs and row.typical and row.gph and row.total)
    assert(#ns.PlaceCard(view.zones[1]) > 0)
    assert(#ns.PlaceCard(view.zones[2]) > 0)
    ns.SortPlaces("runs")
    eq(ns.PlaceState().sort, "runs")
    ns.SortPlaces("runs")
    assert(ns.PlaceState().asc, "a second click turns the order")
    eq(ns.PlaceView(0).zones[1].name, "Tanaris")
    ns.SortPlaces("total")
    -- this character only
    eq(ns.Places({ mine = true }).zones[2].total, 3000)
    -- remove one, with Undo
    local n = #W.toasts
    ns.RemovePlaceRow(view.zones[2])
    eq(#ns.PlaceView(0).zones, 1)
    eq(#W.toasts, n + 1)
    local undo = W.toasts[#W.toasts].buttons[1]
    eq(undo.text, ns.L.UNDO)
    undo.onClick()
    eq(#ns.PlaceView(0).zones, 2)
    eq(ns.PlaceView(0).zones[2].total, 3500)
    -- clear all, with Undo
    ns.ClearPlaceRows()
    eq(#ns.PlaceView(0).zones, 0)
    eq(GulliFarmTrackDB.life, nil)
    W.toasts[#W.toasts].buttons[1].onClick()
    eq(#ns.PlaceView(0).zones, 2)
    ns.SortPlaces("time"); eq(ns.PlaceView(0).zones[2].name, "Zul'Farrak", "the longer time first")
    ns.SortPlaces("name"); eq(ns.PlaceView(0).zones[1].name, "Tanaris")
    tabs:Select(5); tabs:Select(4)
    ns.Refresh()
end)

test("a broken save of the places and the vendor list is dropped, and the old worth switch goes", function()
    Fake({ db = { life = "x", vendorItems = 5, value = true, hudHidden = true, panel = true },
           cdb = { s = { t = 1, zones = "x", zone = 7, run = "x" } } })
    local ns = Load()
    eq(GulliFarmTrackDB.life, nil); eq(GulliFarmTrackDB.vendorItems, nil); eq(GulliFarmTrackDB.value, nil)
    W.Fire("PLAYER_ENTERING_WORLD", false, true); W.RunTimers()
    W.Loot(CLOTH, 1)
    assert(ns.Places({}))
    assert(ns.PanelView())
    eq(ns.RunState(), nil)
    ns.Refresh()
end)

test("a sale's money that comes just after the vendor closed is still the sale's", function()
    Fake({ now = 0, money = 1000, items = FARM })
    local ns = Load()
    ns.SetPref("sales", false)
    W.Loot(JUNK, 3)
    W.Fire("MERCHANT_SHOW"); W.Loot(JUNK, -3); W.Fire("MERCHANT_CLOSED")
    W.Money(300)
    eq(ns.s.money, 0, "sales are off: no looted gold")
    W.now = 10; W.Money(40)
    eq(ns.s.money, 40, "a corpse later")
    ns.SetPref("sales", true)
    W.Fire("MERCHANT_SHOW"); W.Fire("MERCHANT_CLOSED")
    W.Money(200)
    eq(ns.s.money, 240); eq(ns.s.sold, 200, "counted as a sale")
    W.now = 20
    W.Fire("TRADE_SHOW"); W.Fire("TRADE_CLOSED")
    W.Money(500)
    eq(ns.s.money, 240, "a trade's gold is never farmed")
end)

test("a pause by hand stops crafting and what the auction costs too", function()
    Fake({ now = 0, money = 10000, items = FARM, recipes = { [1001] = true }, bags = { [ORE] = 4 } })
    local ns = Load()
    ns.SetPref("mail", true)
    ns.Pause()
    W.Fire("UNIT_SPELLCAST_START", "player", "g", 1001)
    W.Loot(ORE, -2); W.Loot(3860, 2)
    eq(next(ns.s.made), nil); eq(next(ns.s.used), nil)
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 1001)
    W.Fire("AUCTION_HOUSE_SHOW"); W.Money(-700); W.Fire("AUCTION_HOUSE_CLOSED")
    eq(ns.s.spent, nil)
    ns.Continue()
    W.Fire("UNIT_SPELLCAST_START", "player", "g", 1001)
    W.Loot(ORE, -2); W.Loot(3860, 2)
    eq(ns.s.made[3860], 2); eq(ns.s.used[ORE], 2)
end)

test("a repair the guild paid is not taken from the next purchase", function()
    Fake({ now = 0, money = 100000, items = FARM })
    local ns = Load()
    W.repair = 300; W.Fire("MERCHANT_SHOW")
    W.repair = 0; W.Fire("UPDATE_INVENTORY_DURABILITY")
    W.now = 30; W.Money(-5000)
    W.RunTimers()
    eq(ns.s.repair or 0, 0)
    W.Fire("MERCHANT_CLOSED")
    -- our own money, told just after the durability
    W.repair = 200; W.Fire("MERCHANT_SHOW")
    W.repair = 0; W.Fire("UPDATE_INVENTORY_DURABILITY")
    W.Money(-200)
    eq(ns.s.repair, 200)
end)

test("every bank tab WoW Forever has is read", function()
    Fake({ now = 0 })
    local ns = Load()
    local idx = {}
    for i = 1, 9 do idx["CharacterBankTab_" .. i], idx["AccountBankTab_" .. i] = 5 + i, 14 + i end
    local enum, bags = Enum, C_Container
    Enum = setmetatable({ BagIndex = idx }, { __index = enum })
    C_Container = { GetContainerNumSlots = function(b) return b >= 6 and 1 or 0 end,
                    GetContainerItemInfo = function(b) return { itemID = 1000 + b, stackCount = 1 } end }
    local got = ns.ReadBank()
    Enum, C_Container = enum, bags
    for b = 6, 23 do eq(got[1000 + b], 1, "container " .. b) end
end)

test("saved numbers of the wrong shape are mended, the good ones stay", function()
    Fake({ db = { hudHidden = true, panel = true, point = { 1, {}, "x" } },
           cdb = { targets = { "x", { kind = "honor" }, { kind = "item" }, { kind = "item", id = CLOTH, goal = "y" } },
                   s = { t = 1, items = { [CLOTH] = 3, [ORE] = "x", y = 1 }, made = 5, used = { [1] = {} }, money = "a",
                         active = 0 / 0, lots = { [ORE] = 4 }, zones = { a = { items = 6 }, b = 7 }, reached = 1, sold = {},
                         run = { key = "inst:1", items = "z", elapsed = {}, resumedAt = "q" } } } })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", false, true); W.RunTimers()
    eq(#ns.Targets(), 1); eq(ns.Targets()[1].id, CLOTH); eq(ns.Targets()[1].goal, nil)
    eq(ns.s.items[CLOTH], 3); eq(ns.s.items[ORE], nil); eq(ns.s.money, 0)
    eq(ns.db.point[1], "TOPRIGHT"); eq(ns.db.point[3], ns.PANEL_POINT[3]) -- the default place, kept by its top
    W.Loot(CLOTH, 1); W.Money(5)
    ns.Window():Show(); ns.Refresh()
    assert(ns.Stats()); assert(ns.Summary()); assert(ns.WorthParts())
end)

test("a goal typed into a row goes to its own target when the row moves", function()
    Fake({ now = 0 })
    local ns = Load()
    local edits, edit = {}, ns.Skin.Edit
    ns.Skin.Edit = function(...) local e = edit(...); edits[#edits + 1] = e; return e end
    ns.AddTarget("item", ORE); ns.AddTarget("item", CLOTH); ns.AddTarget("gold", nil, 12345)
    ns.Window():Show(); ns.Refresh()
    local goals = {}
    for _, e in ipairs(edits) do if rawget(e, "hint") and rawget(e, "_OnEditFocusGained") and #goals < 3 then goals[#goals + 1] = e end end
    local second = goals[2]
    second:GetScript("OnEditFocusGained")(second)
    second:SetText("40")
    ns.RemoveTarget(1)
    second:GetScript("OnEditFocusLost")(second)
    eq(ns.Targets()[1].id, CLOTH); eq(ns.Targets()[1].goal, 40)
    eq(ns.Targets()[2].goal, 12345, "gold keeps its own goal")
    -- a look into the gold box and out changes nothing
    ns.Refresh()
    second:SetText("1")
    second:GetScript("OnEditFocusGained")(second)
    second:GetScript("OnEditFocusLost")(second)
    eq(ns.Targets()[2].goal, 12345)
end)

test("Shift+click on an item reaches the box through the client's own link call", function()
    Fake({})
    local hooked
    ChatFrameUtil = { InsertLink = function() end }
    ChatEdit_InsertLink = ChatFrameUtil.InsertLink
    hooksecurefunc = function(t, name) if t == ChatFrameUtil and name == "InsertLink" then hooked = true end end
    local ns = Load()
    ns.Window()
    ChatEdit_InsertLink, ChatFrameUtil = nil, nil
    eq(hooked, true)
end)

-- The ledger (Ledger.lua). Letters: { sender, subject, money, cod, returned, invoice = { kind, item, bid, deposit, cut, count } }.
local DAY = 86400
local function Letters(list)
    W.hooks = {}
    hooksecurefunc = function(a, b, c)
        if type(a) == "table" then W.hooks[b] = c else W.hooks[a] = b end
    end
    GetInboxHeaderInfo = function(i)
        local m = list[i]
        return "icon", "paper", m.sender, m.subject, m.money or 0, m.cod or 0, 20, 1, false, m.returned or false
    end
    GetInboxInvoiceInfo = function(i)
        local v = list[i].invoice
        if v then return v[1], v[2], "Buyer", v[3], v[3], v[4], v[5], 0, 0, 0, v[6] end
    end
    TakeInboxMoney, TakeInboxItem, AutoLootMailItem, SendMail, TakeTaxiNode, BuyTrainerService =
        function() end, function() end, function() end, function() end, function() end, function() end
    C_AuctionHouse = { PostItem = function() end, PlaceBid = function() end }
    AUCTION_SOLD_MAIL_SUBJECT, AUCTION_OUTBID_MAIL_SUBJECT = "Auction successful: %s", "Outbid on %s"
    GetSendMailPrice = function() return 30 end
    GetSendMailMoney = function() return list.sending or 0 end
end
local function NoLetters()
    hooksecurefunc = function() end
    GetInboxHeaderInfo, GetInboxInvoiceInfo, TakeInboxMoney, TakeInboxItem, AutoLootMailItem = nil, nil, nil, nil, nil
    SendMail, TakeTaxiNode, BuyTrainerService, C_AuctionHouse, GetSendMailPrice, GetSendMailMoney = nil, nil, nil, nil, nil, nil
end
-- what a view holds for a reason
local function sum(rows, key) for _, r in ipairs(rows) do if r.key == key then return r.copper end end return 0 end
local function settle() W.now = W.now + 4; W.RunTimers() end

test("the ledger knows why gold came and went", function()
    Fake({ money = 100000, now = 30 * DAY })
    local list = {
        { sender = "Auction House", subject = "Auction successful: Wool", money = 9600, invoice = { "seller", "", 10000, 100, 500, 20 } },
        { sender = "Friend", subject = "hi", money = 70 },
        { sender = "Auction House", subject = "Outbid on Wool", money = 11 },
        { sender = "Seller", subject = "cod", cod = 40 },
    }
    Letters(list)
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    W.Fire("CHAT_MSG_MONEY", "You loot 5 Silver"); W.Money(500); settle()
    W.Fire("QUEST_TURNED_IN", 5, 100, 1200); W.Money(1200); settle()
    W.Fire("MERCHANT_SHOW"); W.Money(300); W.Money(-80); settle(); W.Fire("MERCHANT_CLOSED"); settle()
    W.hooks.TakeTaxiNode(3); W.now = W.now + 5; W.Money(-55); settle()
    W.Fire("TRAINER_SHOW"); W.Money(-900); W.Fire("TRAINER_CLOSED"); settle()
    W.Fire("AUCTION_HOUSE_SHOW"); W.hooks.PlaceBid(); W.Money(-2000); settle()
    W.hooks.PostItem({}); W.Money(-25); settle(); W.Fire("AUCTION_HOUSE_CLOSED"); settle()
    W.Fire("MAIL_SHOW")
    -- letters taken faster than the purse tells: two at once
    W.hooks.TakeInboxMoney(1); W.hooks.TakeInboxMoney(2); W.Money(9670)
    W.hooks.AutoLootMailItem(3); W.Money(11)
    W.hooks.TakeInboxItem(4); W.Money(-40)
    W.hooks.SendMail("Friend"); W.Money(-30)
    settle(); W.Fire("MAIL_CLOSED")
    local v = ns.GoldView("today", true)
    eq(sum(v.inRows, "loot"), 500); eq(sum(v.inRows, "quest"), 1200); eq(sum(v.inRows, "vendor"), 300)
    eq(sum(v.inRows, "ah"), 9600); eq(sum(v.inRows, "mail"), 70); eq(sum(v.inRows, "other"), 11, "a bid that came back")
    eq(sum(v.outRows, "vendor"), 80); eq(sum(v.outRows, "flight"), 55); eq(sum(v.outRows, "trainer"), 900)
    eq(sum(v.outRows, "ah"), 2000); eq(sum(v.outRows, "fees"), 55); eq(sum(v.outRows, "other"), 40)
    eq(v.net, W.money - 100000, "everything the purse did is in it")
    eq(ns.GoldView("session").net, v.net, "the session has the same")
    local rows, all = ns.Sales({ period = "month" })
    eq(#rows, 1); eq(rows[1].name, "Wool", "the item from the subject"); eq(rows[1].n, 20)
    eq(rows[1].total, 9500, "net of the cut"); eq(rows[1].each, 475); eq(all.cut, 500); eq(all.lots, 1)
    NoLetters()
end)

test("a window whose close never came explains nothing, a retried letter is one sale, clearing gives way to Undo", function()
    Fake({ money = 100000, now = 30 * DAY })
    local list = { { sender = "Auction House", subject = "Auction successful: Wool", money = 95, invoice = { "seller", "", 100, 100, 5, 1 } } }
    Letters(list)
    GetInboxNumItems = function() return #list, #list end
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    local function out(key) return sum(ns.GoldView("today").outRows, key) end
    W.Fire("TRAINER_SHOW"); W.Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 7); settle()
    W.Money(-10); settle()
    eq(out("trainer"), 0, "only the interaction ended"); eq(out("other"), 10)
    W.Fire("TRAINER_SHOW"); W.Fire("PLAYER_ENTERING_WORLD", false, false); settle()
    W.Money(-10); settle()
    eq(out("trainer"), 0, "a loading screen ends it"); eq(out("other"), 20)
    W.Fire("MERCHANT_SHOW")
    MerchantFrame = { IsShown = function() return false end }
    W.now = W.now + 10
    W.Money(-10); settle()
    eq(out("vendor"), 0, "the vendor's window is gone"); eq(out("other"), 30)
    MerchantFrame = nil
    W.Fire("MERCHANT_CLOSED"); settle()
    -- the first take is refused, the second one brings it; then gold of the same amount falls
    W.Fire("MAIL_SHOW")
    W.hooks.TakeInboxMoney(1); W.hooks.TakeInboxMoney(1); W.Money(95)
    W.Fire("MAIL_CLOSED"); W.now = W.now + 5
    W.Fire("CHAT_MSG_MONEY", ""); W.Money(95); settle()
    eq(#ns.db.sold, 1); eq(sum(ns.GoldView("today").inRows, "loot"), 95)
    local saved = ns.ClearGold()
    W.Fire("CHAT_MSG_MONEY", ""); W.Money(7); settle()
    ns.NoteSale({ name = "Silk", n = 1, price = 10, cut = 1 })
    ns.RestoreGold(saved)
    eq(sum(ns.GoldView("today").inRows, "loot"), 102, "what came in between stays")
    eq(sum(ns.GoldView("session").inRows, "loot"), 102)
    eq(#ns.db.sold, 2); eq(ns.db.sold[1].name, "Silk")
    -- the names of what was put up do not pile up for ever
    C_Item.GetItemID, C_Item.GetItemName = function(l) return l end, function(l) return "Item " .. l end
    for i = 1, ns.SALES_MAX + 5 do ns.GoldPosted(i) end
    local n = 0
    for _ in pairs(ns.db.saleIds) do n = n + 1 end
    eq(n <= ns.SALES_MAX, true); eq(ns.db.saleIds["Item " .. ns.SALES_MAX + 5], ns.SALES_MAX + 5)
    GetInboxNumItems = nil
    NoLetters()
end)

test("a repair is told from a purchase at the same vendor", function()
    Fake({ money = 100000, now = 30 * DAY })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    W.repair = 700
    W.Fire("MERCHANT_SHOW")
    W.repair = 0; W.Money(-700); W.Fire("UPDATE_INVENTORY_DURABILITY")
    W.Money(-90)
    settle()
    local v = ns.GoldView("today")
    eq(sum(v.outRows, "repair"), 700); eq(sum(v.outRows, "vendor"), 90)
end)

test("gold between own characters is neither earned nor spent", function()
    local days = { [os.date("%Y%m%d", 30 * DAY)] = { i = { loot = 7 } } }
    Fake({ money = 100000, now = 30 * DAY, db = { gold = { ["Player-1-0002"] = { name = "Alt Rainy", days = days } } } })
    local list = { { sender = "Alt Rainy", subject = "", money = 5000 }, { sender = "Somebody", subject = "back", money = 60, returned = true }, sending = 1000 }
    Letters(list)
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    W.hooks.SendMail("Alt"); W.Money(-1030)
    W.hooks.TakeInboxMoney(1); W.Money(5000)
    W.hooks.TakeInboxMoney(2); W.Money(60)
    settle()
    local v = ns.GoldView("today", true)
    eq(v.income, 0); eq(v.spent, 30, "the postage"); eq(v.own, 1000, "only the sender's side")
    eq(ns.GoldView("today", false).income, 7, "every character")
    NoLetters()
end)

test("the ledger by day: old days go, a reset keeps it, a pause by hand stops only the session's", function()
    local days = {}
    for i = 1, 100 do days[os.date("%Y%m%d", (400 - i) * DAY)] = { i = { loot = 1 }, o = "broken" } end
    Fake({ money = 0, now = 400 * DAY, db = { gold = { ["Player-1-0001"] = { days = days }, bad = 5, worse = { days = 3 } },
        sold = { 5, { name = "X" }, { t = 400 * DAY, name = "Ore", n = 0, price = 5 }, { t = 400 * DAY, name = "Ore", n = 2, price = 50, cut = "x", who = "Player-1-0001" } } } })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    ns.Pause("manual")
    W.Fire("CHAT_MSG_MONEY", ""); W.Money(9); settle()
    eq(ns.GoldView("today").income, 9); eq(ns.GoldView("session").income, 0)
    eq(ns.GoldView("week").income, 9 + 6)
    local n = 0
    for _ in pairs(ns.db.gold["Player-1-0001"].days) do n = n + 1 end
    eq(n, ns.GOLD_KEEP)
    local chart = ns.GoldDays(true)
    eq(#chart, ns.GOLD_CHART); eq(chart[#chart].income, 9); eq(chart[1].income, 1)
    local rows = ns.Sales({ period = "today" })
    eq(#rows, 1); eq(rows[1].each, 25)
    ns.Reset()
    eq(ns.GoldView("today").income, 9, "a reset is for the settings")
    local saved = ns.ClearGold()
    eq(ns.GoldView("today").income, 0); eq(#ns.Sales({}), 0)
    ns.RestoreGold(saved)
    eq(ns.GoldView("today").income, 9)
end)

test("what waits is booked at logout, and hidden values are left alone", function()
    Fake({ money = 100, now = 30 * DAY })
    local list = { { sender = "S", subject = "S", money = "S" } }
    Letters(list)
    issecretvalue = function(v) return v == "S" end
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    W.hooks.TakeInboxMoney(1)
    W.Fire("QUEST_TURNED_IN", 5, 100, "S")
    W.Money(44)
    W.Fire("PLAYER_LOGOUT")
    eq(ns.GoldView("today").income, 44)
    local cdb, db = GulliFarmTrackCharDB, GulliFarmTrackDB
    issecretvalue = nil
    NoLetters()
    Fake({ money = 144, now = 30 * DAY + 60, db = db, cdb = cdb })
    ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", false, true)
    eq(ns.GoldView("session").income, 44, "a reload keeps the session's book")
end)

-- Runs, mobs and ways -----------------------------------------------------------------------------

local ZF2 = { name = "Zul'Farrak", id = 209, kind = "party" }
local tick, auras, group, spot, loot -- what the game shows while Live() is on

-- The game's answers the looks need; Dark() takes them away again.
local function Live()
    tick, auras, group, spot, loot = nil, {}, false, nil, nil
    local After = C_Timer.After
    C_Timer = { After = After, NewTimer = C_Timer.NewTimer,
                NewTicker = function(_, fn) local t = {}; t.Cancel = function() if tick == t then tick = nil end end; t.fn = fn; tick = t; return t end }
    IsInGroup = function() return group end
    C_UnitAuras = { GetBuffDataByIndex = function(_, i) return auras[i] end }
    C_Map = { GetBestMapForUnit = function() return 81 end,
              GetMapInfo = function(id) if id == 81 then return { mapType = 5, parentMapID = 80 } end return { mapType = 3, parentMapID = 12 } end,
              GetPlayerMapPosition = function(map) eq(map, 80, "the zone's own map"); return spot and { x = spot[1], y = spot[2] } end }
    GetNumLootItems = function() return loot and #loot or 0 end
    GetLootSlotType = function(i) return loot[i].gold and 2 or 1 end
    GetLootSlotLink = function(i) return loot[i].id and ("|Hitem:%d:|h[x]|h"):format(loot[i].id) end
    GetLootSourceInfo = function(i) return unpack(loot[i].from) end
    IsFishingLoot = function() return loot.fishing end
end
local function Dark()
    IsInGroup, C_UnitAuras, C_Map, GetNumLootItems, GetLootSlotType, GetLootSlotLink, GetLootSourceInfo, IsFishingLoot, issecretvalue =
        nil, nil, nil, nil, nil, nil, nil, nil, nil
end
-- Time goes by with the looks going.
local function Pass(sec)
    local to = W.now + sec
    while W.now < to do
        W.now = math.min(to, W.now + 3)
        if tick then tick.fn(tick) end
    end
end
local function place(ns) return ns.Places({ filter = "inst" }).zones[1] end
local function Run(ns, sec, copper)
    W.Enter(ZF2)
    Pass(sec / 2); W.Money(copper); Pass(sec / 2)
    W.Enter(nil, "Tanaris")
end

test("runs alone and in a group are kept apart, and a run is set beside the usual one", function()
    Fake({ now = 1000 }); Live()
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    local told = {}
    ns.OnResult = function(r) told[#told + 1] = r end
    ns.SetPref("runCard", false)
    Run(ns, 600, 1000)
    eq(#told, 0, "no card while it is switched off")
    ns.SetPref("runCard", true)
    Run(ns, 660, 1200); Run(ns, 630, 1100)
    eq(#told, 2); eq(told[2].usual, nil, "two runs before it say nothing yet"); eq(told[2].runs, 3)
    Run(ns, 480, 1100)
    local r = told[3]
    eq(r.group, false); eq(r.record, true); eq(r.usual.sec, 630); near(r.dSec, (480 - 630) / 630); eq(r.dCopper, 0); eq(r.dHour > 0, true)
    group = true
    Run(ns, 300, 9000); Run(ns, 300, 9000); Run(ns, 300, 9000)
    eq(told[4].group, true); eq(told[4].runs, 1)
    local z = place(ns)
    eq(z.kinds.s.runs, 4); eq(z.kinds.g.runs, 3); eq(z.kinds.s.best, 480); eq(z.kinds.g.best, 300)
    eq(z.kinds.g.usual.sec, 300)
    eq(ns.BetterKind(z.kinds), "g")
    W.Enter(ZF2); Pass(120); W.Money(5)
    ns.CommitSession(W.now)
    eq(#told, 6, "a run the end of the session cuts has no card")
    Dark()
end)

test("a best time from before the kinds were apart gives way to the first run of either kind", function()
    Fake({ now = 1000 }); Live()
    local ns = Load()
    local z = { best = 300, bestAt = 5 }
    eq(ns.KindBest(z, {}), 300)
    group = true
    ns.KeepRun(z, { key = "x" }, 200, 10, 10, 1000)
    group = false
    eq(z.by.g.runs + (z.by.s and z.by.s.runs or 0), 1)
    local mine, other = ns.KindBest({ best = 200, by = { g = { runs = 1, best = 200 } } }, {})
    eq(other, false); eq(mine, nil, "the group's best is not the best alone")
    eq(ns.KeepRun({ best = 200, by = { g = { runs = 1, best = 200, log = {} } } }, { key = "x" }, 250, 10, 10, 1000).record, false, "nothing to beat yet")
    Dark()
end)

test("do buffs help: by the time they were on, a hidden list says nothing", function()
    Fake({ now = 1000 }); Live()
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    local function food() auras = { { spellId = 5005, duration = 1800, expirationTime = W.now + 1800 },
                                    { spellId = 5006, duration = 20, expirationTime = W.now + 20 } } end
    for _ = 1, 3 do food(); Run(ns, 600, 1000) end
    auras = {}
    for _ = 1, 3 do Run(ns, 900, 1000) end
    issecretvalue = function(v) return v == "S" end
    auras = { { spellId = "S" } }
    Run(ns, 60, 1000)
    local log = place(ns).kinds.s.log
    eq(#log, 7); eq(log[1].b, nil, "hidden all the way")
    local list, wait = ns.BuffEffect(log)
    eq(#list, 1, "the short one is no help of a run"); eq(list[1].id, 5005); eq(list[1].with, 600); eq(list[1].without, 900); eq(list[1].d, -300)
    eq(wait, 0)
    Dark()
end)

test("a buff that ran out early in the run was not on", function()
    Fake({ now = 1000 }); Live()
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    auras = { { spellId = 5005, duration = 1800, expirationTime = W.now + 100 } }
    W.Enter(ZF2); Pass(60); W.Money(500)
    Pass(39); auras = {}; Pass(501)
    W.Enter(nil, "Tanaris")
    eq(place(ns).kinds.s.log[1].b, "")
    Dark()
end)

test("nothing ticks without a run or a way", function()
    Fake({ now = 1000 }); Live()
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    eq(tick, nil)
    W.Enter(ZF2); eq(tick ~= nil, true)
    W.Enter(nil, "Tanaris"); Pass(6)
    eq(tick, nil, "the looks ended with the run")
    ns.db.ways = false
    W.Loot(CLOTH, 1); eq(tick, nil, "ways are off")
    Dark()
end)

local function corpse(npc, n) return ("Creature-0-1-2-3-%d-%010d"):format(npc, n) end

test("gold per mob: a corpse counts once, coins are shared, an average waits for ten", function()
    Fake({ now = 1000 }); Live()
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    local a, b = corpse(100, 1), corpse(200, 2)
    loot = { { gold = true, from = { a, 30, b, 10 } }, { id = CLOTH, from = { a, 2, b, 1 } } }
    W.Fire("LOOT_READY"); W.Fire("LOOT_READY")
    W.Money(40); W.Loot(CLOTH, 3)
    local rows, all = ns.Mobs({})
    eq(#rows, 2); eq(all.corpses, 2)
    local by = {}
    for _, r in ipairs(rows) do by[r.npc] = r end
    eq(by[100].coins, 30); eq(by[200].coins, 10); eq(by[100].items[CLOTH], 2); eq(by[200].items[CLOTH], 1)
    eq(by[100].each, nil); eq(by[100].left, 9)
    for i = 10, 18 do
        loot = { { gold = true, from = { corpse(100, i), 10 } } }
        W.Fire("LOOT_READY"); W.Money(10); W.now = W.now + 5
    end
    rows = ns.Mobs({})
    eq(rows[1].npc, 100, "the one with an average leads"); eq(rows[1].corpses, 10)
    eq(rows[1].each, math.floor(rows[1].total / 10 + .5))
    eq(ns.MobDrops(rows[1])[1].share, 0.1)
    -- what waits in the letterbox, is fished or stands in a chest is no mob's
    loot = { fishing = true, { id = CLOTH, from = { corpse(300, 1), 1 } } }
    W.Fire("LOOT_READY"); W.Loot(CLOTH, 1)
    loot = { { id = CLOTH, from = { "GameObject-0-1-2-3-55-0000000001", 1 } } }
    W.Fire("LOOT_READY"); W.Loot(CLOTH, 1)
    eq(#ns.Mobs({}), 2)
    issecretvalue = function(v) return v == "S" end
    loot = { { id = CLOTH, from = { "S", "S" } }, { gold = true, from = { corpse(400, 1), "S" } } }
    W.Fire("LOOT_READY")
    eq(ns.Mobs({ find = "" })[1] ~= nil, true)
    local was = ns.ClearMobs()
    eq(#ns.Mobs({}), 0)
    ns.RestoreMobs(was)
    eq(#ns.Mobs({}), 3)
    Dark()
end)

test("an item goes to the last corpse that had it, a corpse counts it once, coins come after a pickpocket too", function()
    Fake({ now = 1000 }); Live()
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    local function mobs() local by = {}; for _, r in ipairs(ns.Mobs({})) do by[r.npc] = r end; return by end
    -- left behind on the first corpse, taken from the second
    loot = { { id = CLOTH, from = { corpse(100, 1), 1 } } }
    W.Fire("LOOT_READY"); W.Fire("LOOT_CLOSED"); W.now = W.now + 2
    loot = { { id = CLOTH, from = { corpse(200, 1), 1 } } }
    W.Fire("LOOT_READY"); W.Loot(CLOTH, 1); W.Fire("LOOT_CLOSED")
    eq(mobs()[200].items[CLOTH], 1); eq(mobs()[100].items[CLOTH], nil)
    W.now = W.now + 20
    W.Loot(CLOTH, 1)
    eq(mobs()[100].items[CLOTH], nil, "long after the window closed it is no corpse's")
    -- the group rolls for it: the winner's bags get it later
    group = true
    GetLootSlotInfo = function() return 1, "x", 1, nil, 2 end
    loot = { { id = CLOTH, from = { corpse(300, 1), 1 } } }
    W.Fire("LOOT_READY"); W.Fire("LOOT_CLOSED"); W.now = W.now + 60; W.Loot(CLOTH, 1)
    eq(mobs()[300].items[CLOTH], 1)
    group, GetLootSlotInfo = false, nil
    -- two slots of one item on one corpse
    loot = { { id = CLOTH, from = { corpse(400, 1), 1 } }, { id = CLOTH, from = { corpse(400, 1), 1 } } }
    W.Fire("LOOT_READY"); W.Loot(CLOTH, 2); W.Fire("LOOT_CLOSED")
    eq(mobs()[400].items[CLOTH], 2); eq(mobs()[400].had[CLOTH], 1)
    -- robbed first, killed and looted after
    loot = { { gold = true, from = { corpse(500, 1), 3 } } }
    W.Fire("LOOT_READY"); W.Money(3); W.Fire("LOOT_CLOSED"); W.now = W.now + 30
    loot = { { gold = true, from = { corpse(500, 1), 40 } } }
    W.Fire("LOOT_READY"); W.Fire("LOOT_READY"); W.Money(40); W.Fire("LOOT_CLOSED")
    eq(mobs()[500].coins, 43); eq(mobs()[500].corpses, 1)
    -- Undo after a clear keeps what was looted since
    local was = ns.ClearMobs()
    loot = { { gold = true, from = { corpse(500, 2), 5 } } }
    W.Fire("LOOT_READY"); W.Money(5)
    ns.RestoreMobs(was)
    eq(mobs()[500].coins, 48); eq(mobs()[500].corpses, 2); eq(mobs()[200].items[CLOTH], 1)
    Dark()
end)

test("a way in an open zone is kept with its finds, a short one is not", function()
    Fake({ now = 1000, zone = "Tanaris", items = { [CLOTH] = { quality = 1, sell = 50, class = 7 } } }); Live()
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    W.Enter(nil, "Tanaris")
    spot = { .5, .5 }
    W.Loot(CLOTH, 1); Pass(30)
    W.Enter(nil, "Durotar")
    eq(ns.db.routes, nil, "half a minute is no way")
    W.Enter(nil, "Tanaris")
    W.Money(500)
    for i = 1, 40 do
        spot = { .3 + i * .005, .4 }; Pass(12)
        if i == 20 then W.Loot(CLOTH, 4) end
    end
    spot = { .9, .9 }; Pass(3) -- a flight
    spot = { .905, .9 }; Pass(3)
    W.Enter(nil, "Durotar")
    eq(#ns.db.routes, 1)
    local zones, all = ns.WayZones(true)
    eq(zones[1].name, "Tanaris"); eq(all.n, 1); eq(zones[1].sec >= 480, true)
    local w = ns.Ways(zones[1].zone, true)[1]
    eq(w.ref.pts:find(";") ~= nil, true, "the flight is no line")
    local lines, start = ns.WayLines(w.ref)
    eq(#lines > 10, true); near(start[2], .5) -- where the first find was
    for _, l in ipairs(lines) do eq(math.abs(l[1] - l[3]) < .1, true) end
    local drops, best = ns.WayDrops(w.ref)
    eq(#drops, 2); eq(best[1].id, CLOTH); eq(best[1].best, true)
    local was = ns.RemoveWay(w.ref)
    eq(#ns.WayZones(), 0); ns.RestoreWay(was); eq(#ns.WayZones(), 1)
    Dark()
end)

test("a flight and the way back as a ghost are no part of a way", function()
    Fake({ now = 1000, zone = "Tanaris" }); Live()
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    W.Enter(nil, "Tanaris")
    spot = { .5, .5 }; W.Money(50); Pass(30)
    local sec, pts = ns.s.way.sec, #ns.s.way.pts
    UnitOnTaxi = function() return true end
    for i = 1, 5 do spot = { .5 + i * .01, .5 }; Pass(3) end -- too slow for a jump
    UnitOnTaxi = function() return false end
    eq(ns.s.way.sec, sec); eq(#ns.s.way.pts, pts)
    spot = { .56, .5 }; Pass(3)
    eq(#ns.s.way.pts, pts + 4); eq(ns.s.way.pts[pts + 1], false, "the way breaks there")
    pts = #ns.s.way.pts
    W.dead = true
    spot = { .6, .5 }; Pass(9)
    W.dead = nil
    eq(#ns.s.way.pts, pts)
    UnitOnTaxi = nil
    Dark()
end)

test("a long way stays small, and a zone keeps its last ways", function()
    Fake({ now = 1000, zone = "Tanaris" }); Live()
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    for lap = 1, 7 do
        W.Enter(nil, "Tanaris")
        spot = { .1, .1 }
        for i = 1, lap == 1 and 1500 or 110 do
            spot = { .5 + .4 * math.cos(i / 20), .5 + .4 * math.sin(i / 20) }
            if i % 10 == 1 then W.Loot(CLOTH, 1); W.Money(5) end
            Pass(3)
        end
        if lap == 1 then eq(#ns.s.way.pts <= 802, true); eq(#ns.s.way.drops <= 60, true) end
        W.Enter(nil, "Durotar")
    end
    eq(#ns.db.routes, ns.WAYS_ZONE)
    Dark()
end)

test("a way outlives a reload, and broken saves are mended", function()
    Fake({ now = 1000, zone = "Tanaris" }); Live()
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    W.Enter(nil, "Tanaris")
    spot = { .5, .5 }; W.Loot(CLOTH, 2); W.Money(5); Pass(200)
    local db, cdb = GulliFarmTrackDB, GulliFarmTrackCharDB
    Fake({ now = W.now, db = db, cdb = cdb, zone = "Tanaris", bags = { [CLOTH] = 2 } }); Live()
    ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", false, true)
    W.Enter(nil, "Tanaris")
    spot = { .52, .5 }; W.Loot(CLOTH, 1); Pass(200)
    ns.SetPref("ways", false)
    eq(#ns.db.routes, 1, "the switch ends the way"); eq(ns.db.routes[1].sec >= 390, true)
    local key = ns.CharKey()
    for _, bad in ipairs({ 5, "x", { 1, "y", { pts = 3 } }, { [key] = 7 }, { [key] = { [5] = "x", x = 1, [6] = { c = "a", i = 3, k = 2 }, [7] = { c = 1, n = 5, w = {}, i = { x = 1, [CLOTH] = "q" } } } } }) do
        Fake({ now = 1000, db = { ways = true, routes = bad, mobs = bad, life = { [key] = { zones = { ["inst:209"] = { by = bad, runs = 1 }, ["world:X"] = { by = { s = { runs = 2, log = { 1, "x", { sec = "a" } } }, g = 4 } } } } } },
               cdb = { s = { way = bad, run = { key = "inst:209", look = bad, resumedAt = 1 }, items = {}, money = 0 } } }); Live()
        ns = Load()
        W.Fire("PLAYER_ENTERING_WORLD", false, true)
        W.Enter(ZF2); Pass(60); W.Money(50); W.Enter(nil, "Tanaris")
        spot = { .5, .5 }; loot = { { id = CLOTH, from = { corpse(6, 1), 1 } } }
        W.Fire("LOOT_READY"); W.Loot(CLOTH, 1); Pass(9)
        ns.Mobs({}); ns.WayZones(); ns.Ways("world:Tanaris")
        for _, z in ipairs(ns.Places({}).zones or {}) do ns.BuffEffect(z.kinds and z.kinds.s and z.kinds.s.log) end
    end
    Dark()
end)

-- The pages ---------------------------------------------------------------------------------------

test("the Gold page: ledger and sales, a price now against the usual one", function()
    Fake({ now = 30 * DAY, money = 100000 }); Live()
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    ns.Toggle()
    local _, _, tabs = ns.Parts()
    local before = #W.frames
    tabs:Select(3)
    assert(#W.frames > before, "built when it first shows")
    local g = ns.GoldState()
    for i = 1, 3 do ns.NoteSale({ name = "Wool", n = 10, price = 1000 * i, cut = 50 * i }, W.now - i * 100) end
    for part = 1, 2 do g.part = part; ns.Refresh() end
    local rows = ns.SaleView()
    eq(#rows, 1); eq(rows[1].n, 30)
    local card = ns.SaleCard(rows[1])
    eq(card.word, nil, "no price addon: no word about the price"); eq(card.now[2].note, ns.L.SL_NOPRICE)
    ns.SortSales("n"); eq(ns.GoldState().sort, "n"); ns.SortSales("n"); eq(#ns.SaleView(), 1)
    eq((ns.SaleWord(1.02)), ns.L.SL_SAME)
    eq((ns.SaleWord(1.08)), ns.L.SL_UP:format(8)); eq((ns.SaleWord(0.9)), ns.L.SL_DOWN:format(10))
    g.find = "nothing like it"; ns.Refresh(); eq(#ns.SaleView(), 0)
    eq(ns.PriceSource():find(ns.L.PRICES_NONE, 1, true) ~= nil, true)
    Dark()
end)

test("the Mobs and Routes parts draw what is kept, and a route comes back with Undo", function()
    Fake({ now = 1000, zone = "Tanaris", items = { [CLOTH] = { quality = 1, sell = 50, class = 7 } } }); Live()
    local ns = Load()
    local toast
    ns.Skin.Toast = function(t) toast = t end
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    ns.Toggle()
    local _, _, tabs = ns.Parts()
    tabs:Select(4)
    for part = 1, 3 do ns.PlaceState().part = part; ns.Refresh() end -- empty
    ns.SetPref("ways", true)
    W.Enter(nil, "Tanaris")
    for i = 1, 30 do
        spot = { .3 + i / 100, .5 }
        loot = { { id = CLOTH, from = { corpse(100, i), 1 } } }
        W.Fire("LOOT_READY"); W.Loot(CLOTH, 1); Pass(15)
    end
    ns.SetPref("ways", false)
    for part = 1, 3 do ns.PlaceState().part = part; ns.Refresh() end
    local rows = ns.MobView()
    eq(#rows, 1); eq(#ns.MobLines(rows[1]), 1)
    ns.SortMobs("corpses"); ns.SortMobs("corpses"); ns.SortMobs("name")
    local v = ns.WayView()
    eq(#v.list, 1); assert(v.way and v.zone)
    ns.RemoveWayRow(v.list[1]); eq(#ns.WayView().list, 0)
    toast.buttons[1].onClick(); eq(#ns.WayView().list, 1)
    Dark()
end)

test("the map fits the way: never farther than whole, never past its edges", function()
    Fake({}); local ns = Load()
    local s, x, y = ns.MapFit(500, 300, 1000, 600, 0, 0, 1, 1)
    near(s, 0.5); near(x, 0); near(y, 0)
    s, x, y = ns.MapFit(500, 300, 1000, 600, .9, .9, .95, .95)
    near(s, 1.5, "three times the whole map at most")
    eq(x >= 500 - 1500 and x <= 0, true); eq(y >= 300 - 900 and y <= 0, true)
    near(x, -1000); near(y, -600)
    s, x, y = ns.MapFit(500, 500, 1000, 600, 0, 0, 1, 1)
    near(y, 100, "a low map stands in the middle")
end)

test("a ghost in a city keeps the run, and a run ends by its timer with no event", function()
    local st = { run = { t = 100 } }
    Fake({ now = 0, items = FARM })
    GulliInstanceLimit = { api = 1, Status = function() return {} end, Run = function() return st.run end }
    local ns = Load()
    local told = {}
    ns.OnResult = function(r) told[#told + 1] = r end
    local ZF = { name = "Zul'Farrak", id = 209 }
    W.now = 100; W.Enter(ZF)
    W.now = 200; W.Loot(JUNK, 1)
    local entry = st.run
    W.dead, W.resting, st.run = true, true, nil
    W.now = 300; W.Enter(nil, "Stormwind City"); W.Fire("PLAYER_UPDATE_RESTING")
    assert(ns.s.run, "the ghost's run goes on"); eq(#told, 0)
    W.dead, W.resting, st.run = false, false, entry
    W.now = 360; W.Enter(ZF); W.RunTimers()
    assert(ns.s.run and not ns.s.run.leftAt, "the same run"); eq(#told, 0)
    st.run = nil
    W.now = 500; W.Enter(nil, "Tanaris"); eq(#told, 0)
    W.now = 500 + ns.RUN_BACK + 1; W.RunTimers()
    eq(#told, 1, "the timer ends it"); eq(ns.s.run, nil)
    GulliInstanceLimit = nil
end)

test("the run's card: the first one is not built in a fight", function()
    Fake({ now = 1000 }); local ns = Load()
    local r = { name = "Zul'Farrak", runs = 1, sec = 480, copper = 5000, hour = 37500 }
    W.combat = true
    local before = #W.frames
    ns.OnResult(r)
    for i = before + 1, #W.frames do assert(not rawget(W.frames[i], "mover"), "nothing built in a fight") end
    W.combat = false; W.Fire("PLAYER_REGEN_ENABLED")
    assert(ns.ResultFrame():IsShown(), "it shows after the fight")
end)

test("the run's card: on at first, its words, a broken place, a sample while frames are unlocked", function()
    Fake({ now = 1000, db = { resultPoint = { 5, "x" } } })
    local ns = Load()
    eq(ns.db.runCard, true, "on at first")
    ns.SetPref("runCard", false)
    local r = { name = "Zul'Farrak", group = false, runs = 4, sec = 480, copper = 5000, hour = 37500, record = true,
                usual = { sec = 600, copper = 4000 }, dSec = -0.2, dCopper = 0.25, dHour = 0.56 }
    local before = #W.frames
    ns.OnResult(r); eq(#W.frames, before, "nothing is built while it is off")
    local t = ns.ResultTexts(r)
    assert(t.timeSub:find(ns.L.RS_FASTER:format(20), 1, true), t.timeSub)
    assert(t.goldSub:find(ns.L.RS_MORE:format(25), 1, true)); assert(t.hourSub:find("+56%", 1, true))
    eq(t.badge, ns.L.RS_RECORD); assert(t.foot:find("10:00", 1, true))
    r.usual, r.dSec, r.dCopper, r.dHour, r.record = nil, nil, nil, nil, nil
    t = ns.ResultTexts(r)
    eq(t.badge, nil); eq(t.timeSub, ns.L.RS_TIME); eq(t.foot, ns.L.RS_LATER:format(4))
    ns.SetPref("runCard", true)
    ns.OnResult(r)
    local f = ns.ResultFrame()
    assert(f:IsShown())
    W.now = W.now + 61; W.RunTimers(); ns.RefreshResult()
    assert(not f:IsShown(), "it goes by itself")
    ns.OnResult(r); assert(f:IsShown())
    ns.SetPref("runCard", false); assert(not f:IsShown(), "the switch takes it away")
end)

test("the run's card: older saves turn it on once, the player's own switch stays", function()
    local db = { hudHidden = true, runCard = false } -- the default until 1.22.0
    Fake({ db = db }); local ns = Load()
    eq(ns.db.runCard, true, "on once after the update")
    ns.SetPref("runCard", false)
    Fake({ db = db }); ns = Load()
    eq(ns.db.runCard, false, "switched off stays off after a reload")
    ns.Reset()
    eq(ns.db.runCard, true, "a reset gives the default back")
    ns.SetPref("runCard", false)
    Fake({ db = db }); ns = Load()
    eq(ns.db.runCard, false, "and the old step does not run again after it")
    Dark()
end)

test("what is kept can be cleared from the settings, with Undo", function()
    Fake({ now = 30 * DAY }); Live()
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    ns.NoteSale({ name = "Wool", n = 10, price = 1000, cut = 50 }, W.now)
    local toast
    ns.Skin.Toast = function(t) toast = t end
    ns.Kit.Undo(ns.ClearGold(), ns.L.CLEARED, ns.RestoreGold)
    eq(#ns.SaleView(), 0)
    toast.buttons[1].onClick(); eq(#ns.SaleView(), 1)
    Dark()
end)

W.finish()
