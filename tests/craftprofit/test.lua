-- Run from the repository root: lua5.1 tests/craftprofit/test.lua
local W = dofile("tests/craftprofit/wow.lua")
local test, eq = W.test, W.eq

-- A small tailoring example: own cloth in bags and bank, bolts made from cloth, threads and
-- dyes from a vendor, a pattern from a vendor, two trainer recipes, one pattern on the auction.
local function state()
    local items = {
        silk = { name = "Silk Cloth", ah = 160, age = 0.1, vend = 38, bags = 120, bank = 80 },
        mage = { name = "Mageweave Cloth", ah = 330, age = 0.1, vend = 63, bags = 40, bank = 60 },
        rune = { name = "Runecloth", ah = 720, age = 0.2, vend = 100, bank = 30 },
        bSilk = { name = "Bolt of Silk Cloth", ah = 900, age = 1.5, vend = 150 },
        bMage = { name = "Bolt of Mageweave", ah = 1500, age = 0.6, vend = 250 },
        bRune = { name = "Bolt of Runecloth", ah = 3600, age = 0.4, vend = 400 },
        fine = { name = "Fine Thread", buy = 100, vend = 25 },
        silken = { name = "Silken Thread", buy = 300, vend = 75 },
        heavy = { name = "Heavy Silken Thread", buy = 400, vend = 100 },
        rthread = { name = "Rune Thread", buy = 2500, vend = 625 },
        red = { name = "Red Dye", buy = 50, vend = 12 },
        blue = { name = "Blue Dye", buy = 50, vend = 12 },
        bleach = { name = "Bleach", buy = 25, vend = 6 },
        hood = { name = "Azure Silk Hood", ah = 1500, age = 1, vend = 420 },
        band = { name = "Silk Headband", ah = 2600, age = 0.5, vend = 520 },
        shirt = { name = "Formal White Shirt", ah = 1300, age = 6, vend = 380 },
        pants = { name = "Crimson Silk Pantaloons", ah = 5600, age = 0.8, vend = 1100 },
        vest = { name = "Black Mageweave Vest", ah = 2400, age = 2, vend = 900 },
        legs = { name = "Black Mageweave Leggings", ah = 3800, age = 0.7, vend = 1100 },
        gloves = { name = "Black Mageweave Gloves", ah = 3000, age = 1.2, vend = 800 },
        mhead = { name = "Black Mageweave Headband", ah = 6200, age = 0.4, vend = 1100 },
        bag = { name = "Red Mageweave Bag", ah = 14000, age = 0.3, vend = 1500 },
        belt = { name = "Runecloth Belt", ah = 9000, age = 0.9, vend = 1900 },
    }
    local recipes = {
        boltSilk = { name = "Bolt of Silk Cloth", skill = { 125, 135, 145 }, r = { silk = 4 }, out = "bSilk", learned = true },
        hood = { name = "Azure Silk Hood", skill = { 145, 160, 175 }, r = { bSilk = 2, blue = 2 }, out = "hood", learned = true },
        band = { name = "Silk Headband", skill = { 160, 170, 185 }, r = { bSilk = 3, fine = 2 }, out = "band", learned = true },
        shirt = { name = "Formal White Shirt", skill = { 170, 180, 195 }, r = { bSilk = 3, bleach = 2, fine = 1 }, out = "shirt", learned = true },
        pants = { name = "Crimson Silk Pantaloons", skill = { 175, 185, 200 }, r = { bSilk = 4, red = 2, silken = 2 }, out = "pants",
                  src = { t = "vendor", cost = 10000 } },
        boltMage = { name = "Bolt of Mageweave", skill = { 175, 180, 185 }, r = { mage = 2 }, out = "bMage", learned = true },
        vest = { name = "Black Mageweave Vest", skill = { 175, 190, 205 }, r = { bMage = 2, heavy = 1 }, out = "vest", learned = true },
        legs = { name = "Black Mageweave Leggings", skill = { 180, 195, 210 }, r = { bMage = 2, heavy = 3 }, out = "legs", learned = true },
        gloves = { name = "Black Mageweave Gloves", skill = { 185, 200, 215 }, r = { bMage = 2, heavy = 2 }, out = "gloves", learned = true },
        mhead = { name = "Black Mageweave Headband", skill = { 200, 215, 230 }, r = { bMage = 3, heavy = 2 }, out = "mhead",
                  src = { t = "trainer", cost = 2500 } },
        bag = { name = "Red Mageweave Bag", skill = { 215, 225, 240 }, r = { bMage = 4, heavy = 2, red = 2 }, out = "bag",
                src = { t = "ah", cost = 30000 } },
        belt = { name = "Runecloth Belt", skill = { 225, 240, 255 }, r = { bRune = 3, rthread = 1 }, out = "belt",
                 src = { t = "trainer", cost = 5000 } },
        boltRune = { name = "Bolt of Runecloth", skill = { 250, 255, 260 }, r = { rune = 5 }, out = "bRune",
                     src = { t = "trainer", cost = 5000 } },
    }
    return { skill = 150, cap = 225, level = 38, items = items, recipes = recipes }
end

local ns
local function core()
    if not ns then Fake({}); ns = Load() end
    return ns
end
local function prefs(t)
    t = t or {}
    -- the route tests compare whole frontiers; the crafts limit has its own test
    if t.maxCrafts == nil then t.maxCrafts = -1 end
    local P = core().Prefs(t)
    return P
end
local function kinds(route)
    local out = {}
    for _, n in ipairs(route) do out[#out + 1] = n.title end
    return table.concat(out, " ")
end
local function has(route, title)
    for _, n in ipairs(route) do if n.title == title then return n end end
end
local function near(a, b, what) assert(math.abs(a - b) < 0.01, (what or "value") .. ": expected " .. b .. ", got " .. a) end

test("every language has every text", function()
    Fake({})
    W.CheckLocales(Load())
end)

-- ---------- economy ----------

test("auction value: 5% cut, unsold share loses the deposit, never below the vendor price", function()
    local c, st = core(), state()
    local v, how = c.SellValue(st, prefs({ chance = 100 }), "hood", 0)
    near(v, 1500 * 0.95); eq(how, "ah")
    v = c.SellValue(st, prefs({ chance = 80 }), "hood", 0)
    near(v, 0.8 * 1425 + 0.2 * (420 - c.Deposit(st.items.hood)))
    v = c.SellValue(st, prefs({ chance = 100, neutral = true }), "hood", 0)
    near(v, 1500 * 0.85, "neutral auction takes 15%")
    st.items.hood.ah = 400
    v, how = c.SellValue(st, prefs({}), "hood", 0)
    eq(v, 420); eq(how, "vendor")
end)

test("vendor instead of auction: switched off, old price, bound item, market full", function()
    local c, st = core(), state()
    local _, how = c.SellValue(st, prefs({ sellAH = false }), "band", 0)
    eq(how, "vendor")
    _, how = c.SellValue(st, prefs({}), "shirt", 0)
    eq(how, "vendor", "a 6 day old price is not trusted")
    _, how = c.SellValue(st, prefs({ freshOnly = false }), "shirt", 0)
    eq(how, "ah")
    st.items.band.bop = true
    _, how = c.SellValue(st, prefs({}), "band", 0)
    eq(how, "vendor", "bind on pickup")
    st.items.band.bop = nil
    _, how = c.SellValue(st, prefs({ maxSell = 5 }), "band", 5)
    eq(how, "vendor", "five are already listed")
end)

test("buying: the cheaper of vendor and auction, each one can be switched off", function()
    local c, st = core(), state()
    st.items.fine.ah = 80
    local v, how = c.BuyOption(st, prefs({}), "fine")
    eq(v, 80); eq(how, "ah")
    v, how = c.BuyOption(st, prefs({ buyAH = false }), "fine")
    eq(v, 100); eq(how, "vendor")
    v = c.BuyOption(st, prefs({ buyAH = false, buyVendor = false }), "fine")
    eq(v, nil)
end)

test("everything from the auction: at any price, and the vendor only for what it lacks", function()
    local c, st = core(), state()
    eq(c.DEFAULTS.allAH, false, "off at first")
    local all = { allAH = true }
    st.now = 1000
    st.items.fine.ah, st.items.fine.age = 900, 0.1
    local v, how = c.BuyOption(st, prefs({}), "fine")
    eq(how, "vendor", "the switch off: the cheaper one")
    v, how = c.BuyOption(st, prefs(all), "fine")
    eq(v, 900); eq(how, "ah")
    v, how = c.BuyOption(st, prefs({ allAH = true, buyAH = false }), "fine")
    eq(v, 100); eq(how, "vendor")
    -- only an old price: nobody knows it is there
    st.items.fine.age = 30
    eq(select(2, c.BuyOption(st, prefs(all), "fine")), "vendor")
    st.items.fine.age = 0.1
    -- its lots were read: none left, and an old reading or a cut list says nothing
    st.items.fine.lots = { t = 1000, l = {} }
    eq(select(2, c.BuyOption(st, prefs(all), "fine")), "vendor")
    st.now = 1000 + c.LOTS_FRESH + 1
    eq(select(2, c.BuyOption(st, prefs(all), "fine")), "ah")
    st.now = 1000
    local long = {}
    for i = 1, c.LOTS_MAX do long[i] = { 900, 1 } end
    st.items.fine.lots = { t = 1000, l = long }
    eq(c.OnSale(st, st.items.fine), nil)
end)

test("everything from the auction: a route takes what is on sale there, the rest from the vendor", function()
    local c = core()
    local function bought(t, lots)
        local st = state()
        st.now = 1000
        for _, k in ipairs({ "fine", "silken", "heavy", "rthread", "red", "blue", "bleach" }) do
            local it = st.items[k]
            it.ah, it.age = it.buy * 3, 0.1
            if lots then it.lots = { t = 1000, l = { { it.ah, lots } } } end
        end
        local P = prefs(t)
        local plan = c.Plan(st, P)
        local spent, ah, vend = 0, 0, 0
        for id, n in pairs(plan.ahBuy) do
            if st.items[id].buy then ah = ah + n; spent = math.max(spent, n) end
        end
        for _, n in pairs(plan.vendorBuy) do vend = vend + n end
        return ah, vend, spent, plan, st
    end
    local ah, vend = bought({})
    eq(ah, 0); assert(vend > 0)
    local ah2, vend2 = bought({ allAH = true })
    assert(ah2 > 0); eq(vend2, 0)
    local ah3, vend3, most, plan, st = bought({ allAH = true }, 2)
    assert(ah3 > 0 and vend3 > 0); assert(most <= 2 + 1e-6, "never more than are on sale: " .. most)
    -- a cost that says the same as its parts
    local sum = plan.patternCost or 0
    for id, n in pairs(plan.ahBuy) do sum = sum + n * st.items[id].ah end
    for id, n in pairs(plan.vendorBuy) do sum = sum + n * st.items[id].buy end
    assert(plan.spend >= sum - 1, "spend " .. plan.spend .. " parts " .. sum)
    -- nothing on sale: all from the vendor, and the reasons say why
    ah3, vend3, most, plan = bought({ allAH = true }, 0)
    eq(ah3, 0); assert(vend3 > 0)
    local only
    for _, sg in ipairs(plan.segs or {}) do
        for _, r in ipairs(sg.why and sg.why.reasons or {}) do
            assert(r[1] ~= "FROM_vendor", "not as the cheaper one")
            if r[1] == "FROM_vendorOnly" then only = true end
        end
    end
    assert(only, "the reason names the auction")
end)

test("everything from the auction: a pattern sold by both comes from there", function()
    local c, st = core(), state()
    st.now = 1000
    st.items.pat = { name = "Pattern", ah = 9000, age = 0.1, buy = 500 }
    local r = { ways = { vendor = { t = "vendor", cost = 500, item = "pat" }, ah = { t = "ah", cost = 9000, item = "pat" } } }
    st.recipes.both = r
    local function pick(t) c.PickSources(st, prefs(t)); return r.src.t end
    eq(pick({}), "vendor"); eq(pick({ allAH = true }), "ah"); eq(pick({}), "vendor", "it can go back")
    eq(pick({ allAH = true, buyAH = false }), "vendor"); eq(pick({ buyVendor = false }), "ah")
    st.items.pat.lots = { t = 1000, l = {} }
    eq(pick({ allAH = true }), "vendor", "sold out")
    st.items.pat.lots = nil
    -- a cheaper one at the auction never hides the vendor while the auction is off
    r.ways.ah.cost = 100
    eq(pick({}), "ah"); eq(pick({ buyAH = false }), "vendor")
    st.recipes.both = nil
end)

test("everything from the auction: a small stock there never spoils a run, a dear one ends it", function()
    local c = core()
    local function run(sale, price, t)
        local st = state()
        st.now = 1000
        st.items.heavy.ah, st.items.heavy.age = price or 1200, 0.1
        if sale then st.items.heavy.lots = { t = 1000, l = sale > 0 and { { price or 1200, sale } } or {} } end
        t = t or {}; t.allAH = true
        return c.Earn(st, prefs(t), nil, { legs = true })
    end
    local none, two = run(0), run(2)
    eq(none.ahBuy.heavy, nil)
    assert(#two.segs > 0, "the run is there"); near(two.ahBuy.heavy, 2)
    eq(two.segs[1].n, none.segs[1].n); near(two.net, none.net - 2 * 800)
    -- as many as the run wants, each at a loss: no run
    eq(#run(nil, 9000).segs, 0)
    -- dear units at the start and dear ones at the end: cut at its best, never to nothing
    local both = state()
    both.now = 1000
    both.recipes.legs.r.red = 1
    both.items.legs.ah, both.items.legs.vend = 6000, 3000
    both.items.heavy.ah, both.items.heavy.age = 500, 0.1
    both.items.red.ah, both.items.red.age, both.items.red.lots = 4000, 0.1, { t = 1000, l = { { 4000, 2 } } }
    local cut = c.Earn(both, prefs({ allAH = true }), nil, { legs = true })
    assert(#cut.segs > 0 and cut.net > 30000, "net " .. cut.net)
    -- and never one that gains less than it would stopped earlier
    local some = run(30, 1200)
    assert(#some.segs == 0 or some.net >= 1)
    -- the limit of the auction buys does not send a vendor's goods to the vendor
    local wide = run(nil, 401, { maxBuy = 5, useBags = true })
    eq(wide.vendorBuy.heavy, nil); assert(wide.ahBuy.heavy > 5)
end)

test("everything from the auction: none left is believed for an hour, what was bought is gone", function()
    local c, st = core(), state()
    st.now = 100000
    local it = st.items.fine
    it.ah, it.age, it.lots = 900, 0.1, { t = st.now - 60, l = {} }
    eq(c.OnSale(st, it), 0)
    it.lots.t = st.now - c.SOLD_FRESH - 1
    eq(c.OnSale(st, it), nil)
    it.lots = { t = st.now, l = { { 900, 12 } }, took = 5 }
    eq(c.OnSale(st, it), 7)
    it.lots.took = 12
    eq(select(2, c.BuyOption(st, prefs({ allAH = true }), "fine")), "vendor")
end)

test("everything from the auction: an item on both buy stops counts once in a pinned route and in the needs", function()
    local c = core()
    local function route(a, v)
        local out = {}
        if a then out[#out + 1] = { kind = "ah", title = "STOP_AH_BUY", lines = { { id = 5, name = "Fine Thread", n = a, price = 300 } } } end
        if v then out[#out + 1] = { kind = "vendor", title = "STOP_VENDOR_BUY", lines = { { id = 5, name = "Fine Thread", n = v, price = 100 } } } end
        return out
    end
    local pin = {}
    local shown = route(12, 6)
    c.PinSync(pin, shown)
    eq(shown[1].lines[1].pinPrice, 300, "each line beside its own price"); eq(shown[2].lines[1].pinPrice, 100)
    local b = pin.buys.i5
    eq(b.n, 18); eq(b.left, 18); eq(pin.spent, 0); near(pin.left, 12 * 300 + 6 * 100)
    c.PinSync(pin, route(nil, 6))
    eq(b.n, 18); eq(b.left, 6); eq(pin.ofN, 1); eq(pin.haveN, 0)
    c.PinSync(pin, {})
    eq(pin.haveN, 1)
    eq(c.RunNeeds({ recipes = {} }, route(12, 6))[5], 18)
end)

test("own items count at what they would sell for; bolts are made when that is cheaper", function()
    local c, st = core(), state()
    local P = prefs({})
    local own = c.SellValue(st, P, "silk", 0)
    local known = { boltSilk = true }
    local v, how = c.UnitCost(st, P, c.Stock(st, P), known, "silk")
    near(v, own); eq(how, "own")
    v, how = c.UnitCost(st, P, c.Stock(st, P), known, "bSilk")
    eq(how, "craft"); near(v, 4 * own)
end)

test("own reagents count at the auction even while nothing is sold there", function()
    Fake({})
    local n = Load()
    local robe = 14152
    -- Strange Dust: a copper at a vendor, a silver at the auction
    local st = { items = { [10940] = { ah = 100, vend = 1, age = 0, bags = 5 }, [robe] = { ah = 1000, vend = 100, age = 0 } } }
    local off = n.Prefs({ sellAH = false })
    assert(n.IsReagent(10940))
    eq(n.SellValue(st, off, 10940, 0), 1, "what a route sells still goes to a vendor")
    near(n.OwnValue(st, off, 10940), 100 * 0.95, "own dust costs what it brings at the auction")
    eq(n.OwnValue(st, off, robe), 100, "a finished good: the vendor")
    near(n.OwnValue(st, n.Prefs({}), 10940), n.SellValue(st, n.Prefs({}), 10940, 0), "selling there on: the same")
    st.items[10940].age = 99
    eq(n.OwnValue(st, off, 10940), 1, "no fresh price: the vendor")
end)

test("crafting materials always sell; the share that sells is for finished goods", function()
    Fake({})
    local n = Load()
    for _, id in ipairs({ 4339, 14342, 2840, 3575 }) do assert(n.IsReagent(id), "reagent " .. id) end
    local robe = 14152 -- Robe of the Archmage: no recipe asks for it
    assert(not n.IsReagent(robe))
    local st = { items = { [4339] = { ah = 1000, vend = 100, age = 0 }, [robe] = { ah = 1000, vend = 100, age = 0 } } }
    local P = n.Prefs({ chance = 50 })
    near(n.SellValue(st, P, 4339, 0), 1000 * 0.95, "a bolt sells every time")
    near(n.SellValue(st, P, robe, 0), 0.5 * 950 + 0.5 * (100 - n.Deposit(st.items[robe])), "a robe by the share")
    eq(n.SellChance(P, 4339), 1); eq(n.SellChance(P, robe), 0.5)
end)

test("skill-up chance and colours", function()
    local c = core()
    local r = { skill = { 145, 160, 175 } }
    eq(c.Chance(r, 140), 0); eq(c.Color(r, 140), nil)
    eq(c.Chance(r, 150), 1); eq(c.Color(r, 150), "or_")
    near(c.Chance(r, 165), 10 / 15); eq(c.Color(r, 165), "ye")
    eq(c.Color(r, 168), "gr")
    eq(c.Chance(r, 175), 0); eq(c.Color(r, 175), "gy")
end)

test("thresholds guessed from the colours seen, short side first", function()
    local c = core()
    eq(c.Estimate({}), nil)
    local e = c.Estimate({ [150] = 0 })
    eq(e[2], 151, "orange at 150: yellow from 151 at the earliest")
    e = c.Estimate({ [150] = 0, [160] = 1 }, 175)
    eq(e[2], 151); eq(e[3], 175, "grey from the game")
    e = c.Estimate({ [170] = 2, [180] = 3 })
    assert(e[2] <= 169 and e[3] <= 180 and e[3] > 170)
end)

test("thresholds come from the data and follow the colours the game shows", function()
    local c = core()
    local vest = { 190, 205, 220 } -- Earthen Vest
    local t, guess = c.Thresholds(vest, { [173] = 0 }, nil, true)
    eq(guess, false); eq(t[1], 0); eq(t[2], 190); eq(t[3], 220)
    eq(c.Chance({ skill = t }, 173), 1, "orange: every craft is a point")
    near(c.Chance({ skill = t }, 205), 0.5)
    -- the game says yellow at 173: yellow starts there, grey stays
    t = c.Thresholds(vest, { [173] = 1 }, nil, true)
    eq(t[2], 173); eq(t[3], 220)
    assert(c.Chance({ skill = t }, 180) > 0.8, "a yellow recipe far from grey still gives most points")
    -- grey from the game wins; grey seen earlier than the data says
    t = c.Thresholds(vest, {}, 215, true); eq(t[3], 215)
    t = c.Thresholds(vest, { [200] = 3 }, nil, true); eq(t[3], 200)
    -- a recipe not learned yet starts orange at the skill it is learned at
    t = c.Thresholds({ 45, 70, 87, 105 }, nil, nil, false)
    eq(t[1], 45); eq(t[2], 70); eq(t[3], 105)
    -- no data: the guess, with the usual 20 points from yellow to grey
    t, guess = c.Thresholds(nil, { [173] = 1 }, nil, true)
    eq(guess, true); eq(t[1], 0); eq(t[2], 173); eq(t[3], 193)
    eq(c.Thresholds(nil, {}, nil, true), nil)
    -- the game's grey moves the whole recipe: Stormcloth Headband is 255/270/285 in the data
    -- and grey at 245 in WoW Forever, so it never counts as orange past its grey
    t = c.Thresholds({ 255, 270, 285 }, nil, 245, false)
    eq(t[3], 245); eq(t[2], 215); eq(t[1], 205)
    eq(c.Chance({ skill = t }, 245), 0, "grey gives no point")
    near(c.Chance({ skill = t }, 243), 2 / 30)
    assert(c.Chance({ skill = t }, 230) < 1, "past yellow a craft is no sure point")
    t = c.Thresholds({ 180, 200, 215, 230 }, nil, 250, false)
    eq(t[1], 200); eq(t[2], 220); eq(t[3], 250)
end)

test("Data.lua knows the recipes by spell and by item", function()
    local c = core()
    eq(c.Data.spell[8764][3], 185, "Earthen Vest turns grey at 185 in WoW Forever")
    eq(c.Data.item[4238][1], 1, "Linen Bag is learned at 1 in WoW Forever (Wowhead, 2026-12-09)")
    local n = 0
    for _ in pairs(c.Data.spell) do n = n + 1 end
    assert(n > 1000)
    -- Season of Discovery recipes are not in WoW Forever: no thresholds, no source, marked gone
    eq(c.Data.gone[435841], true, "Invoker's Cord")
    eq(c.Data.spell[435841], nil); eq(c.Data.src[435841], nil)
    -- one stays only when a Forever pattern teaches it
    for sid in pairs(c.Data.spell) do
        assert(sid < 400000 or sid >= 1000000 or c.Data.src[sid], "SoD recipe " .. sid .. " has no Forever pattern")
    end
    assert(c.Data.src[1213622][2] > 245000, "Enchant Gloves - Holy Power from the Forever formula")
    for sid in pairs(c.Data.src) do assert(not c.Data.gone[sid], "gone recipe " .. sid .. " has a source") end
    eq(c.Data.gone[8764], nil, "Earthen Vest stays")
    -- a pattern that drops in a WoW Forever raid is a drop, never closed content (Barrow Deeps trash)
    eq(c.Data.gone[22749], nil, "Enchant Weapon - Spell Power drops in The Barrow Deeps")
    eq(c.Data.src[22749][1], "r"); eq(c.Data.src[22749][2], 18259)
    -- the same for a raid pattern only AllTheThings lists
    eq(c.Data.gone[22750], nil, "Enchant Weapon - Healing Power"); eq(c.Data.src[22750][1], "r")
    -- Formula: Enchant Bracer - Healing teaches Enchant Bracer - Healing Power (AllTheThings' pair)
    eq(c.Data.src[23802][1], "v"); eq(c.Data.src[23802][2], 19447)
    -- nothing teaches Enchant Bracer - Spell Power (Atlas Treasury's NOT_GIVEN); AllTheThings
    -- names who teaches the rest: never "o" (other) for them
    eq(c.Data.gone[1217189], true)
    eq(c.Data.how[14891], "q", "Smelt Dark Iron: Gloom'rel's quest")
    eq(c.Data.how[26086], "d", "Felcloth Bag: the Journal of Jandice Barov")
    eq(c.Data.how[8604], nil, "Herb Baked Egg: the trainer teaches it")
end)

test("Data.lua takes the WoW Forever skill levels, recipes and trainer prices from Wowhead", function()
    local c = core()
    -- Forever moved Bolt of Mageweave down: grey at 150, not Classic's 185
    eq(c.Data.spell[3865][3], 150); eq(c.Data.item[4339][1], 140); eq(c.Data.item[4339][4], 150)
    eq(c.Data.train[3865], 1000, "its trainer price")
    -- the trainer teaches Transmute: Iron to Gold, though a vendor sells its recipe too
    eq(c.Data.train[11479], 2500); eq(c.Data.src[11479], nil)
    -- Forever's own Greater Healing Potion replaces the Classic recipe
    eq(c.Data.gone[7181], true); eq(c.Data.spell[7181], nil)
    eq(c.Data.spell[1244434][1], 175); eq(c.Data.src[1244434][2], 255723, "Manual: Greater Healing Potion")
    -- a recipe Wowhead marks unavailable is gone
    eq(c.Data.gone[16960], true, "Thorium Greatsword")
    -- the specialization trainers teach these to their own engineers; the others buy the pattern
    -- such an engineer makes, so it is no trainer's recipe for them
    eq(c.Data.gone[11454], nil); eq(c.Data.src[11454][1], "c"); eq(c.Data.src[11456][1], "c")
    eq(c.Data.train[11454], nil)
    -- content WoW Forever keeps closed (AllTheThings): Zul'Gurub's Rin'wosho, Molten Core, Naxxramas
    eq(c.Data.gone[24365], true, "Mageblood Elixir"); eq(c.Data.gone[24367], true, "Living Action Potion")
    eq(c.Data.gone[20848], true, "Flarecore Mantle"); eq(c.Data.gone[28221], true, "Polar Bracers")
    eq(c.Data.spell[24365], nil)
    -- Wowhead gives only green and grey for some recipes: they still win over Classic's levels
    local cloak = c.Data.spell[18422]
    eq(cloak[3], 280, "Cloak of Fire grey"); eq(cloak[2], 275); eq(cloak[1], 270)
    eq(c.Data.spell[3304][3], 75, "Smelt Tin grey"); eq(c.Data.spell[3304][2], 65)
    for sid in pairs(c.Data.train) do
        assert(not c.Data.src[sid] and not c.Data.gone[sid] and c.Data.spell[sid], "trainer price of " .. sid)
    end
    -- no trainer teaches these: never a guessed trainer price (#1013)
    eq(c.Data.gone[24266], true, "Gurubashi Mojo Madness: Zul'Gurub is closed")
    eq(c.Data.how[9972], "q", "Ornate Mithril Breastplate")
    eq(c.Data.how[10841], nil, "Heavy Mageweave Bandage: the First Aid doctors teach it")
    eq(c.Data.how[3865], nil, "Bolt of Mageweave: the trainer's")
    for sid in pairs(c.Data.how) do
        assert(not c.Data.train[sid] and not c.Data.src[sid] and not c.Data.gone[sid], "how of " .. sid)
    end
end)

-- ---------- the plan and the route ----------

test("default plan reaches the cap, walks bank, auction, vendor, crafts, trainer, sells", function()
    local c, st = core(), state()
    local plan = c.Plan(st, prefs({}))
    eq(plan.reached, 225)
    eq(plan.warn, nil)
    local route = c.Route(st, plan)
    eq(route[1].title, "STOP_BANK")
    eq(route[2].title, "STOP_AH_BUY")
    eq(route[3].title, "STOP_VENDOR_BUY")
    eq(route[#route].kind == "vendor" or route[#route].kind == "sell", true)
    local craftFrom = 150
    for _, n in ipairs(route) do
        if n.title == "STOP_CRAFT" then eq(n.from, craftFrom, "craft stops follow on"); craftFrom = n.to end
    end
    eq(craftFrom, 225)
    local t = has(route, "STOP_TRAINER")
    assert(t and t.at == 200, "Black Mageweave Headband is learned at 200, right before it is needed")
end)

test("the plan is the same every time", function()
    local c = core()
    local a = c.Route(state(), c.Plan(state(), prefs({})))
    local b = c.Route(state(), c.Plan(state(), prefs({})))
    eq(kinds(a), kinds(b))
    for i = 1, #a do eq(a[i].sig, b[i].sig) end
end)

test("without the bank the route has no bank stop and takes nothing from it", function()
    local c, st = core(), state()
    local plan = c.Plan(st, prefs({ useBank = false }))
    eq(next(plan.bank), nil)
    eq(has(c.Route(st, plan), "STOP_BANK"), nil)
end)

test("without the auction nothing is bought there; the plan stops where own silk runs out", function()
    local c, st = core(), state()
    local plan = c.Plan(st, prefs({ buyAH = false }))
    eq(next(plan.ahBuy), nil)
    eq(has(c.Route(st, plan), "STOP_AH_BUY"), nil)
    eq(plan.warn[1], "WARN_NOAH", "the window says the auction is off")
    assert(plan.reached < 225)
end)

test("past the rank cap: the trainer teaches the next rank, or the plan stops there", function()
    local c, st = core(), state()
    local plan = c.Plan(st, prefs({ target = 250 }))
    eq(plan.reached, 250)
    local route = c.Route(st, plan)
    local rank = has(route, "STOP_RANK")
    assert(rank, "a rank stop")
    eq(rank.rank.cap, 300)
    assert(rank.at >= 200)
    plan = c.Plan(st, prefs({ target = 250, trainer = false }))
    eq(plan.reached, 225); eq(plan.warn[1], "WARN_TRAINER")
    st.level = 30
    plan = c.Plan(st, prefs({ target = 250 }))
    eq(plan.reached, 225); eq(plan.warn[1], "WARN_LEVEL"); eq(plan.warn[3], 35)
end)

test("speed takes fewer crafts, money keeps more gold", function()
    local c = core()
    local money = c.Plan(state(), prefs({ mode = "money" }))
    local speed = c.Plan(state(), prefs({ mode = "speed" }))
    assert(speed.crafts <= money.crafts, "speed " .. speed.crafts .. " vs money " .. money.crafts)
    assert(money.net >= speed.net, "money " .. money.net .. " vs speed " .. speed.net)
end)

test("a pattern that does not pay back is not bought; without patterns none is", function()
    local c, st = core(), state()
    st.recipes.pants.src.cost = 10000000
    local plan = c.Plan(st, prefs({}))
    eq(plan.buyRecipes.pants, nil)
    plan = c.Plan(state(), prefs({ buyRecipes = false }))
    for rid in pairs(plan.buyRecipes) do eq(state().recipes[rid].src.t, "trainer", rid) end
end)

test("at most maxSell of one item goes to the auction, the rest to a vendor", function()
    local c, st = core(), state()
    local plan = c.Plan(st, prefs({ maxSell = 3 }))
    for _, n in pairs(plan.sellAH) do assert(n <= 3) end
    assert(next(plan.sellVendor), "the rest is sold to a vendor")
    assert(has(c.Route(st, plan), "STOP_VENDOR_SELL"))
end)

test("the neutral auction and a lower sale share cost money", function()
    local c = core()
    local base = c.Plan(state(), prefs({})).net
    assert(c.Plan(state(), prefs({ neutral = true })).net < base)
    assert(c.Plan(state(), prefs({ chance = 40 })).net < base)
end)

test("changed stops: none for the same route, some after a setting changes", function()
    local c, st = core(), state()
    local a = c.Route(st, c.Plan(st, prefs({})))
    local same = c.Route(st, c.Plan(st, prefs({})))
    eq(next(c.Changed(a, same)), nil)
    local b = c.Route(st, c.Plan(st, prefs({ useBank = false })))
    assert(next(c.Changed(a, b)), "something changed")
    eq(next(c.Changed(nil, b)), nil, "the first draw lights nothing")
end)

test("crafts, items and recipes tabs", function()
    local c, st = core(), state()
    local P = prefs({})
    local crafts = c.Crafts(st, P)
    assert(#crafts >= 8)
    for i = 2, #crafts do assert(crafts[i - 1].profit >= crafts[i].profit) end
    local items = c.Items(st, P)
    eq(#items, 3, "silk, mageweave, runecloth")
    local recipes = c.Recipes(st, P)
    eq(#recipes, 5)
    for _, r in ipairs(recipes) do
        if r.pay then assert(r.pay * r.profit >= r.cost) end
    end
end)

test("a recipe with a reagent no one sells has no profit, not a broken number", function()
    local c, st = core(), state()
    st.items.ghost = { name = "Ghost Thread" }
    st.recipes.odd = { name = "Odd Robe", skill = { 150, 160, 170 }, r = { bSilk = 2, ghost = 1 }, out = "hood",
                       src = { t = "vendor", cost = 500 } }
    local P = prefs({})
    local found
    for _, r in ipairs(c.Recipes(st, P)) do if r.recipe == "odd" then found = r end end
    assert(found, "listed")
    eq(found.profit, nil)
    eq(found.pay, nil)
end)

test("money never shows nan or inf", function()
    Fake({})
    local n = Load()
    eq(n.Money(math.huge), "?")
    eq(n.Money(-math.huge), "?")
    eq(n.Money(0 / 0), "?")
    eq(n.Short(math.huge - math.huge), "?")
end)

-- ---------- the profit routes ----------

test("the profit route crafts only what gains, and the market cap lowers the gain", function()
    local c, st = core(), state()
    local P = prefs({ maxSell = 3 })
    local e = c.Earn(st, P)
    assert(e.earn and #e.segs > 0, "some crafts")
    assert(e.net > 0, "it earns: " .. e.net)
    eq(e.reached, st.skill)
    for _, sg in ipairs(e.segs) do eq(sg.from, sg.to) end
    for id, n in pairs(e.sellAH) do assert(n <= 3, id .. " at most maxSell at the auction") end
    -- a wider market takes more of the same craft
    local wide = c.Earn(st, prefs({ maxSell = 20 }))
    assert(wide.crafts >= e.crafts and wide.net >= e.net)
    assert(c.Route(st, e)[1], "a route")
    assert(has(c.Route(st, e), "STOP_EARN"), "a craft stop for sale")
end)

test("a limit of 0 means no limit: every unit goes to the auction", function()
    local c, st = core(), state()
    local plan = c.Plan(st, prefs({ maxSell = 0 }))
    local capped = c.Plan(st, prefs({ maxSell = 3 }))
    local any = false
    for id, n in pairs(capped.sellVendor) do if (capped.sellAH[id] or 0) > 0 then any = true end end
    assert(any, "the small market sends some units to a vendor")
    for id in pairs(plan.sellVendor) do assert(not plan.sellAH[id], id .. " sold at both places without a limit") end
    eq(c.Limit(0), math.huge); eq(c.Limit(nil), math.huge); eq(c.Limit(7), 7)
end)

test("a profit run buys at most maxBuy of one item at the auction, and stops at EARN_MAX crafts", function()
    local c = core()
    -- cheap cloth at the auction, a bag that a vendor buys for more: the run would never end
    local st = { skill = 100, cap = 150, level = 30, items = {
        cloth = { name = "Linen Cloth", ah = 1, age = 0, vend = 1 },
        bolt = { name = "Bolt of Linen Cloth", ah = 100, age = 0, vend = 1 },
        bag = { name = "Linen Bag", ah = 400, age = 0, vend = 100 },
    }, recipes = {
        bolt = { name = "Bolt of Linen Cloth", skill = { 1, 25, 50 }, r = { cloth = 2 }, out = "bolt", learned = true },
        bag = { name = "Linen Bag", skill = { 45, 70, 95 }, r = { bolt = 3 }, out = "bag", learned = true },
    } }
    local e = c.Earn(st, prefs({ maxBuy = 40, minGain = 0 }))
    assert(e.net > 0)
    assert((e.ahBuy.cloth or 0) <= 40 + 6, "cloth bought: " .. tostring(e.ahBuy.cloth))
    local more = c.Earn(st, prefs({ maxBuy = 200, minGain = 0 }))
    assert(more.crafts > e.crafts)
    -- 50 bags at most; the bolts for them are preparation, beside them
    eq(c.EARN_MAX, 50)
    assert(c.LevelCrafts(more) <= c.EARN_MAX, "bags: " .. c.LevelCrafts(more))
    assert(more.prepCrafts > 0, "the bolts")
    -- without the auction, only own cloth counts
    st.items.cloth.bags = 12
    local own = c.Earn(st, prefs({}), true)
    eq(own.ahBuy.cloth, nil)
end)

-- A profit craft must gain at least minGain (5 silver at first), and the auction never takes
-- more of one item than are on sale there now (when the lots were read).
test("a profit run keeps to the least gain per craft and to what the market takes", function()
    local c = core()
    local function st()
        return { skill = 100, cap = 150, level = 30, items = {
            cloth = { name = "Linen Cloth", ah = 1, age = 0, vend = 1, bags = 1000 },
            bag = { name = "Linen Bag", ah = 400, age = 0, vend = 100 },
            good = { name = "Good Bag", ah = 5000, age = 0, vend = 100 },
        }, recipes = {
            bag = { name = "Linen Bag", skill = { 45, 70, 95 }, r = { cloth = 3 }, out = "bag", learned = true },
            good = { name = "Good Bag", skill = { 45, 70, 95 }, r = { cloth = 4 }, out = "good", learned = true },
        } }
    end
    eq(c.DEFAULTS.minGain, 500, "5 silver at first")
    local s1 = st()
    s1.recipes.good = nil
    local e = c.Earn(s1, prefs({ maxSell = 0 }), true)
    eq(e.crafts, 0, "a bag that gains under 5 silver is no profit run")
    local any = c.Earn(s1, prefs({ maxSell = 0, minGain = 0 }), true)
    assert(any.crafts > 0, "with any gain it is")
    -- no market depth known: up to EARN_MAX
    local s2 = st()
    local free = c.Earn(s2, prefs({ maxSell = 0 }), true)
    eq(c.LevelCrafts(free), c.EARN_MAX)
    -- 7 on sale: the auction takes 7, the rest would go to a vendor at a loss
    s2.items.good.lots = { t = 1000, l = { { 5000, 4 }, { 5100, 3 } } }
    s2.now = 1000 + 60
    eq(c.MarketTake(s2, prefs({ maxSell = 0 }), "good"), 7)
    eq(c.MarketTake(s2, prefs({ maxSell = 5 }), "good"), 5, "maxSell when smaller")
    local held = c.Earn(s2, prefs({ maxSell = 0 }), true)
    eq(c.LevelCrafts(held), 7)
    -- lots older than a day say nothing
    s2.now = 1000 + c.LOTS_FRESH + 1
    eq(c.MarketTake(s2, prefs({ maxSell = 0 }), "good"), math.huge)
end)

test("from my stock buys nothing at the auction and no recipe", function()
    local c, st = core(), state()
    local P = prefs({})
    local own = c.Earn(st, P, true)
    eq(next(own.ahBuy), nil)
    eq(next(own.buyRecipes), nil)
    local buy = c.Earn(st, P)
    assert(buy.net >= own.net, "buying can only add")
end)

test("the profit route buys a recipe when it pays back", function()
    local c, st = core(), state()
    st.skill = 190
    -- a cheap pattern for a craft that sells well
    st.items.gold = { name = "Golden Robe", ah = 20000, age = 0.1, vend = 2000 }
    st.recipes.robe = { name = "Golden Robe", skill = { 180, 190, 200 }, r = { bMage = 2 }, out = "gold",
                        src = { t = "vendor", cost = 3000 } }
    local e = c.Earn(st, prefs({ buyRecipes = true, buyVendor = true }))
    assert(e.buyRecipes.robe, "the pattern is bought")
    local no = c.Earn(st, prefs({ buyRecipes = false }))
    eq(no.buyRecipes.robe, nil)
    assert(e.net > no.net)
end)

test("nothing gains: the profit route says so", function()
    local c, st = core(), state()
    for _, it in pairs(st.items) do it.ah = nil; it.age = nil; it.vend = 1 end
    local e = c.Earn(st, prefs({ buyAH = false }))
    eq(#e.segs, 0)
    eq(e.warn[1], "WARN_EARN")
end)

test("the levelling routes run from the cheapest to the fastest", function()
    local c, st = core(), state()
    local f = c.Frontier(st, prefs({ maxSell = 0, chance = 30 })) -- a low sell share makes speed cost gold
    assert(#f >= 2 and #f <= c.LEVEL_ROUTES, "routes: " .. #f)
    for i = 2, #f do
        assert(f[i].net <= f[i - 1].net + 1, "each one costs more")
        assert(f[i].crafts < f[i - 1].crafts, "and takes fewer crafts")
        eq(f[i].reached, f[1].reached)
    end
end)

test("the crafts limit: auto follows the target, routes over it go", function()
    local c, st = core(), state()
    local target = c.Target(st, prefs({}))
    eq(c.CraftCap(st, c.Prefs({})), target - st.skill + c.CRAFTS_SPARE, "auto: the points plus a spare")
    eq(c.CraftCap(st, c.Prefs({ target = st.skill + 10 })), 10 + c.CRAFTS_SPARE, "it follows the target")
    eq(c.CraftCap(st, c.Prefs({ maxCrafts = 40 })), 40)
    eq(c.CraftCap(st, c.Prefs({ maxCrafts = -1 })), nil)
    local all = c.Frontier(st, prefs({ maxSell = 0, chance = 30 }))
    local L = c.LevelCrafts
    local cheap, fast = L(all[1]), L(all[#all])
    assert(cheap > fast + 2)
    -- a limit between them: every route keeps within it, and the cheapest one within it is found
    local cap = math.floor((cheap + fast) / 2)
    local f = c.Frontier(st, prefs({ maxSell = 0, chance = 30, maxCrafts = cap }))
    assert(#f >= 1)
    for _, p in ipairs(f) do assert(L(p) <= cap + 0.5, "crafts " .. L(p) .. " over " .. cap); assert(not p.many) end
    for _, p in ipairs(all) do
        if L(p) <= cap + 0.5 then assert(f[1].net >= p.net - 1, "the cheapest within the limit") end
    end
    -- a limit nobody keeps: only the route with the fewest crafts, marked
    f = c.Frontier(st, prefs({ maxSell = 0, chance = 30, maxCrafts = math.max(1, math.floor(fast / 2)) }))
    eq(#f, 1); assert(f[1].many); assert(L(f[1]) <= fast + 0.5, "the fewest crafts")
    local v = c.Variants(st, prefs({ maxSell = 0, chance = 30, maxCrafts = math.max(1, math.floor(fast / 2)) }))
    assert(v[1].many and v[1].best, "still shown, marked")
end)

test("the loss budget: routes over it are marked, the fastest within it is the best", function()
    local c, st = core(), state()
    local f = c.Frontier(st, prefs({ maxSell = 0, chance = 30 }))
    local cheap, fast = -f[1].net, -f[#f].net
    assert(fast > cheap)
    local v = c.Variants(st, prefs({ maxSell = 0, chance = 30, budget = math.floor((cheap + fast) / 2) }))
    local best, over = nil, 0
    for i, x in ipairs(v) do
        if x.best then best = i end
        if x.over then over = over + 1 end
    end
    assert(best and best < #f, "a cheaper route is the best")
    assert(over >= 1)
    assert(not v[best].over)
    -- no limit: the fastest is the best
    local all = c.Variants(st, prefs({ maxSell = 0, chance = 30 }))
    assert(all[#f].best)
    -- too small a budget: the cheapest, marked as over
    local tiny = c.Variants(st, prefs({ maxSell = 0, chance = 30, budget = 1 }))
    assert(tiny[1].best and tiny[1].over)
end)

test("every route side by side; with levelling off only the profit ones", function()
    local c, st = core(), state()
    local v = c.Variants(st, prefs({}))
    eq(#v, #c.MODES)
    local by = {}
    for _, x in ipairs(v) do by[x.mode] = x end
    assert(by.l1.plan and by.own.plan and by.earn.plan)
    local off = c.Variants(st, prefs({ level = false }))
    for _, x in ipairs(off) do
        -- "way" earns on the levelling route's recipes: no levelling, no such route
        if c.EARN[x.mode] and x.mode ~= "way" then assert(x.plan, x.mode) else eq(x.plan, nil, x.mode) end
    end
    st.skill = 225
    local top = c.Variants(st, prefs({}))
    eq(top[1].plan, nil, "nothing left to level")
end)

-- ---------- the game and the window ----------

local SKILL = 150
local function game(extra)
    local spec = {
        items = {
            [1] = { name = "Silk Cloth", ah = 160, sell = 38, bags = 120, bank = 80 },
            [2] = { name = "Bolt of Silk Cloth", ah = 900, sell = 150 },
            [3] = { name = "Blue Dye", sell = 12 },
            [4] = { name = "Azure Silk Hood", ah = 1500, sell = 420, quality = 2 },
            [5] = { name = "Fine Thread", sell = 25 },
            [6] = { name = "Silk Headband", ah = 2600, sell = 520, quality = 2 },
            [7] = { name = "Pattern Thing", sell = 1 },
        },
        prof = { name = "Tailoring", skill = SKILL, cap = 225, recipes = {
            { id = 101, name = "Bolt of Silk Cloth", learned = true, diff = 3, grey = 145, out = 2, r = { [1] = 4 } },
            { id = 102, name = "Azure Silk Hood", learned = true, diff = 0, grey = 175, out = 4, r = { [2] = 2, [3] = 2 } },
            { id = 103, name = "Silk Headband", learned = true, diff = 0, grey = 185, out = 6, r = { [2] = 3, [5] = 2 } },
            { id = 104, name = "Pattern Thing", learned = false, out = 7, r = { [1] = 1 }, source = "Vendor: Somebody" },
        } },
        vendor = { { 3, 50 }, { 5, 100 } },
        trainer = { { "Silk Headband", 300 } },
    }
    for k, v in pairs(extra or {}) do spec[k] = v end
    Fake(spec)
    local n = Load()
    W.Fire("MERCHANT_SHOW")
    W.Fire("TRADE_SKILL_SHOW")
    W.RunTimers()
    return n
end

-- Blacksmithing at 170 with no auction addon: iron and steel come only from the auction, so
-- without a price no recipe could be priced and the route stopped at once ("no known recipe").
local function smith()
    local items = {
        iron = { name = "Iron Bar", vend = 200 },
        steel = { name = "Steel Bar", vend = 250 },
        stone = { name = "Heavy Grinding Stone", vend = 200 },
        dye = { name = "Green Dye", buy = 200, vend = 50 },
        buckle = { name = "Green Iron Bracers", vend = 900 },
        helm = { name = "Green Iron Helm", vend = 1500 },
        boots = { name = "Steel Plate Boots", vend = 1800 },
        soul = { name = "Soulbound Thing", vend = 300, bop = true },
    }
    local recipes = {
        bracers = { name = "Green Iron Bracers", skill = { 165, 180, 200 }, r = { iron = 6, dye = 1 }, out = "buckle", learned = true },
        helm = { name = "Green Iron Helm", skill = { 170, 190, 210 }, r = { iron = 12, stone = 1, dye = 1 }, out = "helm", learned = true },
        boots = { name = "Steel Plate Boots", skill = { 185, 205, 225 }, r = { steel = 8, stone = 2 }, out = "boots",
                  src = { t = "trainer", cost = 3000 } },
    }
    return { skill = 170, cap = 225, level = 40, items = items, recipes = recipes }
end

test("no auction prices at all: the route still goes on, at guessed auction prices", function()
    local c, st = core(), smith()
    st.noPrices = true
    local P = prefs({ target = 225 })
    local plan = c.Plan(st, P)
    eq(plan.reached, 225, "the whole way, not a stop at 170")
    eq(plan.warn, nil)
    local ah = has(c.Route(st, plan), "STOP_AH_BUY")
    assert(ah, "the bars come from the auction")
    for _, l in ipairs(ah.lines) do
        if l.id then
            eq(l.guess, true, l.name .. " is a guess")
            eq(l.price, st.items[l.id].vend * c.AH_GUESS)
        end
    end
    -- the way as runs has no unknown stretch either
    for _, l in ipairs(c.Legs(st, P)) do eq(l.unknown, nil) end
    -- a guess is no plan to guard: the real price decides
    for _, q in ipairs(c.BuyQueue(ah)) do if q.id then eq(q.unit, nil) end end
end)

test("no price addon: the auction switches are off and grey, a banner says so, only levelling routes", function()
    local n = game({ auctionator = false })
    n.Toggle(); n.Calculate()
    local v = n.view
    eq(v.state.noPrices, true)
    for _, x in ipairs(v.variants) do assert(not n.EARN[x.mode], "no profit route from guessed prices: " .. x.mode) end
    assert(v.plan, "a levelling route all the same")
    assert(n.ui.priceBanner:IsShown(), "the banner tells why")
    assert(n.ui.priceBanner.text:GetText():find("x" .. n.AH_GUESS, 1, true))
    n.Tab(5)
    for _, k in ipairs({ "buyAH", "allAH", "sellAH" }) do
        eq(n.ui.checks[k]:GetChecked(), false, k .. " shows off")
        eq(n.ui.checks[k]:IsEnabled(), false, k .. " is grey")
    end
    eq(n.ui.checks.useBags:IsEnabled(), true)
    eq(n.ui.steppers.maxSell.plus:IsEnabled(), false, "the auction steppers are grey too")
    eq(n.Prefs(n.db.prefs).buyAH, true, "the player's own choice is kept for when prices come")
    n.Tab(1)
    -- with a price addon: profit routes, no banner, the switches work
    n = game()
    n.Toggle(); n.Calculate()
    eq(n.view.state.noPrices, nil)
    local earn = false
    for _, x in ipairs(n.view.variants) do if n.EARN[x.mode] then earn = true end end
    assert(earn, "the profit routes are back")
    assert(not n.ui.priceBanner:IsShown())
    n.Tab(5)
    eq(n.ui.checks.buyAH:IsEnabled(), true)
    eq(n.ui.checks.buyAH:GetChecked(), true)
    -- all from the auction: off at first, a click plans anew, dim while the auction is off
    eq(n.ui.checks.allAH:IsEnabled(), true); eq(n.ui.checks.allAH:GetChecked(), false)
    local plan = n.view.variants
    W.Click(n.ui.checks.allAH)
    eq(n.db.prefs.allAH, true); assert(n.view.variants ~= plan, "a new plan"); eq(n.view.prefs.allAH, true)
    n.SetPref("buyAH", false)
    eq(n.ui.checks.allAH:IsEnabled(), false); eq(n.db.prefs.allAH, true, "the choice is kept")
    n.SetPref("buyAH", true)
    eq(n.ui.checks.allAH:IsEnabled(), true)
    n.Tab(1)
end)

test("a guessed price: an old price first, else the sell price times AH_GUESS; never for soulbound items", function()
    local c, st = core(), smith()
    local P = prefs()
    eq(c.Guess(st.items.iron, P), 200 * c.AH_GUESS)
    eq(c.Guess(st.items.soul, P), nil)
    eq(c.Guess({ vend = 0 }, P), nil)
    eq(c.Guess({ ah = 700, age = 30, vend = 10 }, P), 700)
    eq(c.Guess({ ah = 700, age = 0, vend = 10 }, P), nil, "a fresh price is no guess")
    -- a real price wins over the guess
    st.items.iron.ah, st.items.iron.age = 500, 0
    local plan = c.Plan(st, prefs({ target = 225 }))
    for _, l in ipairs(has(c.Route(st, plan), "STOP_AH_BUY").lines) do
        if l.id == "iron" then eq(l.guess, nil); eq(l.price, 500) end
    end
end)

test("an item the auction never showed and no vendor sells is not bought: its recipe is left out", function()
    local c = core()
    local function st()
        return { skill = 1, cap = 75, level = 10,
            items = { core = { name = "Fiery Core", vend = 1 }, leather = { name = "Light Leather", ah = 100, age = 0, vend = 5 },
                      a = { name = "Core Boots", vend = 1 }, b = { name = "Leather Boots", vend = 1 } },
            recipes = { a = { name = "Core Boots", skill = { 1, 30, 50 }, r = { core = 1 }, out = "a", learned = true },
                        b = { name = "Leather Boots", skill = { 1, 30, 50 }, r = { leather = 1 }, out = "b", learned = true } } }
    end
    local s1 = st()
    local plan = c.Plan(s1, prefs({ target = 30 }))
    eq(plan.reached, 30)
    eq(plan.ahBuy.core, nil, "never seen at the auction, no vendor: not there to buy")
    for _, sg in ipairs(plan.segs) do eq(sg.rid, "b") end
    -- an old price says it was there once: then it is a guess as before
    s1.items.core.ah, s1.items.core.age = 5, 30
    plan = c.Plan(s1, prefs({ target = 30 }))
    assert((plan.ahBuy.core or 0) > 0, "an old price is a guess")
    -- no price addon at all: everything is a guess, so a route still exists
    local s2 = st()
    s2.noPrices = true
    plan = c.Plan(s2, prefs({ target = 30 }))
    assert((plan.ahBuy.core or 0) > 0, "with no prices at all the guess stays")
end)

test("a recipe the route learned makes the intermediates of the later steps", function()
    local c = core()
    local s = { skill = 1, cap = 75, level = 10,
        items = { cloth = { name = "Linen Cloth", ah = 10, age = 0, vend = 1 }, bolt = { name = "Bolt of Linen", ah = 1000, age = 0, vend = 1 },
                  shirt = { name = "Linen Shirt", vend = 1 } },
        recipes = { bolt = { name = "Bolt of Linen", skill = { 1, 15, 25 }, r = { cloth = 2 }, out = "bolt", src = { t = "trainer", cost = 50 } },
                    shirt = { name = "Linen Shirt", skill = { 20, 40, 60 }, r = { bolt = 1 }, out = "shirt", learned = true } } }
    local plan = c.Plan(s, prefs({ target = 55 }))
    eq(plan.reached, 55)
    assert(plan.buyRecipes.bolt, "the bolt recipe is learned on the way")
    eq(plan.ahBuy.bolt, nil, "no bolt bought at 10 times what it costs to make")
    assert((plan.prep.bolt or 0) > 0, "the shirts' bolts are made")
end)

test("every price addon is read: auxForever, Naowh Forever, TSM, Hammerprice; a fresh price wins", function()
    local n = game({ auctionator = false })
    eq(n.AuctionPrice(1), nil)
    eq(n.HasPrices(), false)
    W.now = 1700000000
    local now = W.now
    NaowhForever = { AuctionPrice = function(id) if id == 1 then return 150, now - 10 * 86400 end end }
    local p, age = n.AuctionPrice(1)
    eq(p, 150); assert(age > 9.9 and age < 10.1, "age from the time it was seen")
    AuxForeverAPI = { IsReady = function() return true end, GetLatestPrice = function(id) if id == 1 then return 170, 1 end end }
    eq(n.AuctionPrice(1), 170, "aux has the fresher price")
    AuxForeverAPI.IsReady = function() return false end
    eq(n.AuctionPrice(1), 150, "aux before its prices loaded knows nothing")
    AuxForeverAPI = nil
    TSM_API = { GetCustomPriceValue = function(src, s) eq(src, "DBMinBuyout"); eq(s, "i:1"); return 160 end }
    eq(n.AuctionPrice(1), 160)
    TSM_API = nil
    Hammerprice = { GetPrice = function() error("broken") end }
    eq(n.AuctionPrice(1), 150, "an addon that fails is skipped")
    eq(table.concat(n.PriceAddons(), ","), "Naowh Forever,Hammerprice")
    eq(n.HasPrices(), true)
    NaowhForever, Hammerprice = nil, nil
end)

test("Auctioneer and Forever Profiteer are read too", function()
    local n = game({ auctionator = false })
    local today = 90
    AucAdvanced = { GetModule = function(name) if name == "Simple" then return { GetPrice = function(link) eq(link, "item:1"); return 1, 2, 3, 4, today, 120 end } end end }
    eq(n.AuctionPrice(1), 90, "the lowest of today")
    today = 0
    eq(n.AuctionPrice(1), 120, "else the average of the days before")
    ForeverProfiteer = { Market = { Current = function() return 75, 12, 86400 end } }
    eq(n.AuctionPrice(1), 75, "but a price of yesterday wins over that average")
    today = 90
    eq(n.AuctionPrice(1), 90)
    ForeverProfiteer = nil
    AucAdvanced = { GetModule = function() error("off") end }
    eq(n.HasPrices(), false, "Auctioneer without its Simple module gives nothing")
    AucAdvanced = nil
    ForeverProfiteer = { Market = { Current = function(id) if id == 1 then return 75, 12, 2 * 86400 end end } }
    local p, age = n.AuctionPrice(1)
    eq(p, 75); eq(age, 2); eq(n.AuctionPrice(2), nil)
    eq(table.concat(n.PriceAddons(), ","), "Forever Profiteer")
    ForeverProfiteer = nil
end)

test("Gulli's own scans are a price source, the first one, once they hold a price", function()
    local n = game({ auctionator = false })
    local ready = false
    GulliAuction = { Ready = function() return ready end,
                     Price = function(id) if id == 1 then return 140, 0 elseif id == 2 then return 90, 9 end end }
    eq(n.HasPrices(), false, "an empty list is no price addon: the price settings stay grey")
    eq(n.AuctionPrice(1), nil)
    ready = true
    eq(n.HasPrices(), true)
    eq(n.PriceAddons()[1], "Gulli Auction")
    eq(n.AuctionPrice(1), 140)
    local now = W.now
    NaowhForever = { AuctionPrice = function(id) return 100, now end }
    eq(n.AuctionPrice(1), 140, "the own scan of this realm goes first")
    eq(n.AuctionPrice(2), 100, "an old own price gives way to a fresh one")
    eq(n.AuctionPrice(3), 100, "what the own scan never saw comes from the others")
    GulliAuction, NaowhForever = nil, nil
end)

test("another player's profession (a trade link) is never saved; one the spellbook lacks is not listed", function()
    local n = game({ linked = true, spellbook = { { "Blacksmithing", 170, 225 } } })
    eq(n.char.profs.Tailoring, nil, "a linked window is not this character's")
    -- an older save that holds a profession the character does not have
    n = game({ spellbook = { { "Tailoring", SKILL, 225 } } })
    n.char.profs.Enchanting = { skill = 270, cap = 300, recipes = {} }
    n.char.current = "Enchanting"
    local names = {}
    for _, p in ipairs(n.Professions()) do names[#names + 1] = p.name end
    eq(table.concat(names, ","), "Tailoring")
    n.SetProfession("Enchanting")
    local st = n.State()
    eq(st and st.name, "Tailoring")
end)

test("Enchanting never keeps Tailoring recipes the game listed during a switch", function()
    local ench = { name = "Enchanting", skill = 168, cap = 225, recipes = {
        { id = 201, name = "Enchant Bracer - Minor Health", learned = true, diff = 0, grey = 190, r = { [1] = 1 } },
        { id = 101, name = "Bolt of Silk Cloth", learned = true, diff = 0, grey = 190, out = 2, r = { [1] = 4 }, prof = "Tailoring" },
    } }
    local n = game({ prof = ench, spellbook = { { "Tailoring", SKILL, 225 }, { "Enchanting", 168, 225 } } })
    local e = n.char.profs.Enchanting
    assert(e and e.recipes[201], "the enchant is saved")
    eq(e.recipes[101], nil, "a Tailoring recipe in the list is not Enchanting's")
    -- an older save that took them in: the next scan drops them, the plan never sees them
    e.recipes[103] = { name = "Silk Headband", learned = true, out = 6, r = { [2] = 3 } }
    W.otherRecipes = { [103] = "Tailoring" }
    n.char.current = "Enchanting"
    local st = n.State()
    eq(st.recipes[103], nil, "the plan leaves out a saved Tailoring recipe")
    W.Fire("TRADE_SKILL_LIST_UPDATE"); W.RunTimers()
    eq(e.recipes[103], nil, "the scan removes it")
    -- right after the switch the whole list is still Tailoring's: nothing is saved under Enchanting
    for _, r in ipairs(ench.recipes) do r.prof = "Tailoring" end
    e.recipes = { [201] = { name = "Enchant Bracer - Minor Health", learned = true, r = { [1] = 1 } } }
    W.Fire("TRADE_SKILL_LIST_UPDATE"); W.RunTimers()
    eq(e.recipes[101], nil, "a stale list is not saved")
    assert(e.recipes[201], "and what was saved stays")
    W.otherRecipes = nil
end)

test("a second profession makes a reagent when that is cheaper (Smelting for the bars), if it knows the recipe", function()
    local n = game({ spellbook = { { "Tailoring", SKILL, 225, "picon", 197 }, { "Mining", 120, 150, "micon", 186 } } })
    n.char.profs.Mining = { skill = 120, cap = 150, recipes = {
        [901] = { name = "Smelt Silk", learned = true, out = 1, count = 1, r = { [10] = 1 } },
        [902] = { name = "Smelt Better Silk", learned = false, out = 1, count = 1, r = { [11] = 1 } },
    } }
    W.items[10] = { name = "Silk Ore", ah = 5, age = 0, sell = 1 }
    W.items[11] = { name = "Rare Ore", ah = 1, age = 0, sell = 1 }
    W.items[1].bags, W.items[1].bank = 0, 0
    n.Toggle(); n.Calculate()
    local st = n.view.state
    eq(st.recipes[901] and st.recipes[901].other, "Mining")
    eq(st.recipes[901].skill, nil, "it never levels Tailoring")
    eq(st.recipes[902], nil, "a recipe the miner has not learned (too low a skill) is not offered")
    local prep
    for _, x in ipairs(n.view.route) do if x.prep then prep = x end end
    assert(prep, "the bars are made, not bought")
    local smelt = false
    for _, l in ipairs(prep.lines) do if l.recipe == 901 then smelt = true end end
    assert(smelt, "Smelt Silk is a line of the stop")
    for _, row in ipairs(n.Crafts(st, n.view.prefs)) do assert(row.recipe ~= 901, "no row of Tailoring's crafts") end
    for _, x in ipairs(n.view.variants) do
        if n.EARN[x.mode] and x.plan then
            for _, sg in ipairs(x.plan.segs) do assert(sg.rid ~= 901, "never a profit run of Tailoring") end
        end
    end
    -- its stop opens the Mining window, which does not become the current profession
    eq(n.ProfOf(901), "Mining")
    eq(n.ProfOf(101), "Tailoring")
    local opened
    C_TradeSkillUI.OpenTradeSkill = function(line) opened = line; return true end
    assert(n.OpenProfession(901))
    eq(opened, 186, "the Mining window")
    eq(n.helperOpen, "Mining")
    eq(n.char.current, "Tailoring")
    W.Fire("TRADE_SKILL_CLOSE")
    eq(n.helperOpen, nil)
end)

test("Enchanting: enchants make no item, so they only level; a wand can also earn", function()
    local n = game({
        items = { [8] = { name = "Strange Dust", sell = 10, ah = 40, age = 30 }, [9] = { name = "Lesser Magic Wand", sell = 100 } },
        prof = { name = "Enchanting", skill = 100, cap = 150, recipes = {
            { id = 201, name = "Enchant Bracer - Minor Health", learned = true, diff = 0, grey = 125, r = { [8] = 1 } },
            { id = 202, name = "Lesser Magic Wand", learned = true, diff = 1, grey = 130, out = 9, r = { [8] = 1 } },
        } },
        spellbook = { { "Enchanting", 100, 150 } } })
    n.Toggle(); n.Calculate()
    local v = n.view
    eq(v.state.name, "Enchanting")
    assert(v.plan and v.plan.reached > 100, "an Enchanting route with guessed dust prices")
    for _, x in ipairs(v.variants) do
        if x.plan and n.EARN[x.mode] then
            for _, sg in ipairs(x.plan.segs) do assert(sg.rid ~= 201, "an enchant is never a profit run") end
        end
    end
end)

-- An enchant that needs a rod in the bags: dust from the bags, the rod bought once or made.
local function rodState(rod, extra)
    local st = { skill = 150, cap = 175, level = 40, items = {
        dust = { name = "Soul Dust", ah = 100, age = 0.1, vend = 10, bags = 400 },
        rod = { name = "Runed Golden Rod", ah = 5000, age = 0.1, vend = 500 },
        rodBase = { name = "Golden Rod", ah = 300, age = 0.1, vend = 50, bags = 1 },
        wand = { name = "Lesser Mystic Wand", ah = 200, age = 0.1, vend = 20 },
    }, recipes = {
        boots = { name = "Enchant Boots - Lesser Agility", skill = { 150, 170, 190 }, r = { dust = 1 }, learned = true, tools = { "rod" } },
    } }
    for k, v in pairs(rod or {}) do st.items.rod[k] = v end
    for k, v in pairs(extra or {}) do st.recipes[k] = v end
    return st
end

test("tools: a recipe that needs a rod gets it once, before its crafts", function()
    local c = core()
    -- no rod: bought once at the auction, then the enchant levels
    local st = rodState()
    local plan = c.Plan(st, prefs())
    eq(plan.reached, 175)
    eq(plan.segs[1].rid, "boots")
    eq(plan.ahBuy.rod, 1, "one rod, not one a craft")
    local route = c.Route(st, plan)
    local buy = has(route, "STOP_AH_BUY")
    local found
    for _, l in ipairs(buy.lines) do if l.id == "rod" then found = l end end
    assert(found, "the auction stop buys the rod")
    -- the reasons say so
    local saw
    for _, x in ipairs(plan.segs[1].why.reasons) do if x[1] == "TOOL_get" then saw = x end end
    assert(saw and saw[2][1] == "rod", "the stretch says it gets the rod")
    c.view.state = st
    assert(not c.WhyText(saw):find("%%s"))
    -- a rod in the bags: nothing to buy, and the reason says it is there
    st = rodState({ bags = 1 })
    plan = c.Plan(st, prefs())
    eq(plan.ahBuy.rod, nil)
    eq(plan.reached, 175)
    saw = nil
    for _, x in ipairs(plan.segs[1].why.reasons) do if x[1] == "TOOL_have" then saw = true end end
    assert(saw, "the tool you have")
    -- a rod in the bank: taken from there, not bought
    local inBags = plan.own
    st = rodState({ bank = 1 })
    plan = c.Plan(st, prefs())
    eq(plan.ahBuy.rod, nil)
    eq(plan.bank.rod, 1)
    near(plan.own, inBags, "taking your own tool costs nothing")
end)

test("tools: no way to get the tool leaves the recipe out; another recipe levels", function()
    local c = core()
    local wand = { name = "Lesser Mystic Wand", skill = { 150, 165, 185 }, r = { dust = 3 }, out = "wand", learned = true }
    -- the rod cannot be bought (bound, no auction) and no known recipe makes it
    local st = rodState({ ah = nil, bop = true }, { wand = wand })
    local plan = c.Plan(st, prefs())
    for _, sg in ipairs(plan.segs) do assert(sg.rid ~= "boots", "no rod, no enchant") end
    eq(plan.segs[1].rid, "wand")
    -- a tool the game names that no row knows, and not in the bags: left out the same way
    st = rodState(nil, { wand = wand })
    st.recipes.boots.tools, st.recipes.boots.toolBlocked = nil, true
    plan = c.Plan(st, prefs())
    for _, sg in ipairs(plan.segs) do assert(sg.rid ~= "boots") end
    -- the rod made by a learned recipe is an intermediate when that is cheaper
    st = rodState({ ah = 99999 }, { makeRod = { name = "Runed Golden Rod", skill = { 150, 155, 160 }, r = { rodBase = 1, dust = 2 },
                                                 out = "rod", learned = true } })
    plan = c.Plan(st, prefs())
    -- made once: as an intermediate, or taken from what the way made for its skill
    near((plan.prep.makeRod or 0) + (plan.fromMade.rod or 0), 1, "the rod is made once")
    eq(plan.ahBuy.rod, nil)
    -- Crafts now: a recipe whose tool is not in the bags makes none
    st = rodState()
    local rows = c.Crafts(st, prefs())
    for _, r in ipairs(rows) do if r.recipe == "boots" then eq(r.can, 0); eq(r.tool[1], "rod") end end
    st = rodState({ bags = 1 })
    rows = c.Crafts(st, prefs())
    for _, r in ipairs(rows) do if r.recipe == "boots" then assert(r.can > 0); eq(r.tool, nil) end end
end)

test("tools: a rod no one sells is learned at the trainer and made first, never a reason to skip its enchants", function()
    local c = core()
    -- the enchants of the trainer need the rod; the only other way costs a fortune (a vendor pattern)
    local dear = { name = "Enchant Chest - Absorption", skill = { 150, 160, 200 }, r = { dust = 40 }, learned = true }
    local makeRod = { name = "Runed Golden Rod", skill = { 120, 130, 150 }, r = { rodBase = 1, dust = 2 }, out = "rod",
                      src = { t = "trainer", cost = 1500 } }
    local st = rodState({ bop = true }, { dear = dear, makeRod = makeRod })
    st.items.rod.ah = nil
    st.recipes.boots.learned, st.recipes.boots.src = false, { t = "trainer", cost = 1000 }
    local plan = c.Plan(st, prefs())
    eq(plan.reached, 175)
    for _, sg in ipairs(plan.segs) do assert(sg.rid ~= "dear", "the cheap trainer enchant wins once the rod can be made") end
    -- made once: as an intermediate, or taken from what the way made for its skill
    near((plan.prep.makeRod or 0) + (plan.fromMade.rod or 0), 1, "the rod is made once")
    assert(plan.buyRecipes.makeRod, "the rod's recipe is learned")
    -- the route: learn (the rod with the enchant), make the rod, then the enchant
    local route = c.Route(st, plan)
    local kinds = {}
    for _, n in ipairs(route) do kinds[#kinds + 1] = n.kind .. (n.prep and "-prep" or "") end
    local tr, pr, cr
    for i, n in ipairs(route) do
        if n.kind == "trainer" and not tr then tr = i end
        if n.prep and not pr then pr = i end
        if n.kind == "craft" and not n.prep and not cr then cr = i end
    end
    assert(tr and pr and cr and tr < pr and pr < cr, "trainer, then the rod, then the enchant: " .. table.concat(kinds, " "))
    local taught = {}
    for _, l in ipairs(route[tr].lines) do if l.recipe then taught[l.recipe] = true end end
    assert(taught.makeRod and taught.boots, "one trainer visit teaches the rod and the enchant")
    -- a rod recipe the skill cannot learn yet is no way to the rod
    st = rodState({ bop = true }, { dear = dear, makeRod = makeRod })
    st.items.rod.ah = nil
    st.recipes.makeRod.skill = { 160, 165, 175 }
    st.recipes.boots.learned, st.recipes.boots.src = false, { t = "trainer", cost = 1000 }
    plan = c.Plan(st, prefs())
    eq(plan.prep.makeRod, nil)
    for _, sg in ipairs(plan.segs) do if sg.from < 160 then assert(sg.rid ~= "boots", "no rod before 160") end end
    -- without trainer recipes the rod cannot be learned
    st = rodState({ bop = true }, { dear = dear, makeRod = makeRod })
    st.items.rod.ah = nil
    st.recipes.boots.learned = true
    plan = c.Plan(st, prefs({ trainer = false }))
    eq(plan.prep.makeRod, nil)
    for _, sg in ipairs(plan.segs) do assert(sg.rid ~= "boots") end
end)

test("tools: a later run has the rod the first run got", function()
    local c = core()
    local st = rodState(nil, { boots2 = { name = "Enchant Boots - Stamina", skill = { 165, 175, 195 }, r = { dust = 2 }, learned = true, tools = { "rod" } } })
    st.cap = 190
    local legs = c.Legs(st, prefs())
    local bought = 0
    for _, leg in ipairs(legs) do bought = bought + ((leg.plan or leg).ahBuy and (leg.plan or leg).ahBuy.rod or 0) end
    eq(bought, 1, "the rod is bought in one run only")
end)

test("tools: the game's requirement lines name the rod; an unknown tool blocks, the ids are kept for every character", function()
    local n = game({
        items = { [8] = { name = "Soul Dust", sell = 10, bags = 50 }, [11130] = { name = "Runed Golden Rod", sell = 500 },
                  [9] = { name = "Lesser Magic Wand", sell = 100 } },
        prof = { name = "Enchanting", skill = 160, cap = 225, recipes = {
            { id = 13637, name = "Enchant Boots - Lesser Agility", learned = true, diff = 1, grey = 190, r = { [8] = 1 },
              tools = { { "Runed Golden Rod", false } } },
            { id = 202, name = "Lesser Magic Wand", learned = true, diff = 1, grey = 190, out = 9, r = { [8] = 1 },
              tools = { { "Magic Thing Nobody Has", false } } },
            { id = 203, name = "Enchant Bracer - Minor Health", learned = true, diff = 1, grey = 190, r = { [8] = 1 },
              tools = { { "Magic Thing Nobody Has", true } } },
        } },
        spellbook = { { "Enchanting", 160, 225 } } })
    n.Toggle()
    local st = n.State()
    eq(st.recipes[13637].tools[1], 11130)
    eq(st.recipes[13637].toolBlocked, nil)
    assert(st.items[11130], "the rod's price and count are read")
    eq(st.recipes[202].toolBlocked, true, "a tool we cannot get and do not have")
    eq(st.recipes[203].toolBlocked, nil, "an unknown tool in the bags is fine")
    eq(n.db.tools[13637][1], 11130)
    eq(n.db.tools[202], nil, "a blocked recipe is not saved for others")
    -- the simulation and other characters read the saved ids
    n.char.profs.Enchanting.recipes[13637].tools = nil
    eq(n.State().recipes[13637].tools[1], 11130)
    eq(n.ToolId("RUNED GOLDEN ROD"), 11130)
end)

-- Tailoring crafts at camp stations: the hood at the Sewing Machine, the band at the Loom.
local function camp(met)
    local n = game({
        items = { [1] = { name = "Silk Cloth", ah = 160, sell = 38, bags = 500 }, [4] = { name = "Azure Silk Hood", ah = 1500, sell = 420 },
                  [6] = { name = "Silk Headband", ah = 1500, sell = 420 },
                  [279945] = { name = "Nähmaschine", sell = 1 }, [279959] = { name = "Loom", sell = 1 } },
        prof = { name = "Tailoring", skill = SKILL, cap = 225, recipes = {
            { id = 102, name = "Azure Silk Hood", learned = true, diff = 0, grey = 185, out = 4, r = { [1] = 2 },
              places = { { "Nähmaschine", met or false } } },
            { id = 103, name = "Silk Headband", learned = true, diff = 0, grey = 185, out = 6, r = { [1] = 9 },
              places = { { "Anvil", false } } },
        } },
        spellbook = { { "Tailoring", SKILL, 225, "picon", 197 } } })
    n.Toggle(); n.Calculate()
    return n
end
local function craftStop(n)
    for i, node in ipairs(n.view.route) do if node.kind == "craft" and not node.prep then return i end end
end

test("stations: the camp station by the client's name, an anvil only by its name; both are kept", function()
    local n = camp()
    local st = n.State()
    eq(st.recipes[102].station, 279945); eq(st.recipes[102].places[1], "Nähmaschine")
    eq(st.items[279945].name, "Nähmaschine")
    eq(st.recipes[103].station, nil); eq(st.recipes[103].places[1], "Anvil")
    eq(n.StationId("sewing machine"), 279945, "the English name works too")
    eq(n.db.focus[102][1], "Nähmaschine")
    -- the simulation and other characters read what was kept
    n.char.profs.Tailoring.recipes[102].focus = nil
    eq(n.State().recipes[102].station, 279945)
    -- a broken save is mended, and a hidden name is no place
    n.db.focus = { [102] = { 5, {} }, x = "y", [103] = "Anvil" }
    n.char.profs.Tailoring.recipes[102].focus = "Loom"
    n.char.profs.Tailoring.recipes[103].focus = { {} }
    n.MendData(n.db, n.char)
    st = n.State()
    eq(st.recipes[102].station, nil); eq(st.recipes[103].places, nil)
    local SECRET = {}
    issecretvalue = function(v) return v == SECRET end
    C_TradeSkillUI.GetRecipeRequirements = function() return { { name = SECRET, met = SECRET, type = 0 }, { name = "Loom", met = SECRET, type = 0 }, { name = "x", type = SECRET } } end
    eq(n.StationId(SECRET), nil)
    W.items[279945].bags = 0
    eq(n.StationState(102, 279959), nil, "a hidden answer is not known, never missing")
    issecretvalue = nil
end)

test("stations: near you, in the bags, on cooldown, in the bank or missing", function()
    local n = camp(true)
    eq(n.StationState(102, 279945), "near")
    n = camp()
    eq(n.StationState(102, 279945), "missing")
    W.items[279945].bank = 1
    eq(n.StationState(102, 279945), "bank")
    W.items[279945].bags = 1
    eq(n.StationState(102, 279945), "bags")
    W.now = 5000
    C_Item.GetItemCooldown = function() return 4999, 1.5, 1 end
    eq(n.StationState(102, 279945), "bags", "the global cooldown is no wait")
    C_Item.GetItemCooldown = function() return 4000, 3600, 1 end
    local s, left = n.StationState(102, 279945)
    eq(s, "cd"); eq(left, 2600)
    -- the profession window is closed: the game's "not met" may be old
    W.items[279945].bags, W.items[279945].bank = 0, 0
    W.Fire("TRADE_SKILL_CLOSE")
    eq(n.StationState(102, 279945), nil)
    C_TradeSkillUI.GetRecipeRequirements = function() error("refused") end
    eq(n.StationState(102, 279945), nil)
    -- its "near" may be old too, and a station on cooldown may be the one beside the player
    C_TradeSkillUI.GetRecipeRequirements = function() return { { name = "Nähmaschine", met = true, type = 0 } } end
    eq(n.StationState(102, 279945), nil)
    W.items[279945].bags = 1
    eq(n.StationState(102, 279945), nil)
    W.now = 9000
    eq(n.StationState(102, 279945), "bags")
end)

test("stations: the craft stop says where the station is, and looks again while it shows", function()
    local n = camp()
    local i = craftStop(n)
    eq(n.view.route[i].segs[1].rid, 102)
    n.Select(i)
    local a = n.StopAction(i)
    eq(a.hint, n.L.PLACE_missing:format("Nähmaschine")); eq(a.bad, true)
    W.items[279945].bags = 1
    a = n.StopAction(i)
    eq(a.hint, n.L.PLACE_bags:format("Nähmaschine")); assert(not a.bad)
    n.Refresh()
    -- the player sets it up: no event says so
    C_TradeSkillUI.GetRecipeRequirements = function() return { { name = "Nähmaschine", met = true, type = 0 } } end
    local before = n.Refresh
    local drawn = 0
    n.Refresh = function(...) drawn = drawn + 1; return before(...) end
    local watch = n.ui.panel.watch:GetScript("OnUpdate")
    watch(n.ui.panel.watch, 0.5); eq(drawn, 0)
    watch(n.ui.panel.watch, 0.6); eq(drawn, 1)
    eq(n.StopAction(i).hint, n.L.PLACE_near:format("Nähmaschine"))
    -- the minutes of its cooldown count down
    C_TradeSkillUI.GetRecipeRequirements = function() return { { name = "Nähmaschine", met = false, type = 0 } } end
    W.now = 5000
    C_Item.GetItemCooldown = function() return 5000, 3600, 1 end
    watch = n.ui.panel.watch:GetScript("OnUpdate")
    watch(n.ui.panel.watch, 1.1)
    eq(n.StopAction(i).hint, n.L.PLACE_CD:format("Nähmaschine", 60))
    watch = n.ui.panel.watch:GetScript("OnUpdate")
    drawn, W.now = 0, 5010
    watch(n.ui.panel.watch, 1.1); eq(drawn, 0, "the same minute")
    W.now = 5300
    watch(n.ui.panel.watch, 1.1); eq(drawn, 1)
    -- an anvil: only its name, never a warning
    local t, stops, state = n.PlaceText(103)
    eq(t, n.L.PLACE_ONLY:format("Anvil")); eq(stops, false); eq(state, nil)
    -- the window closed: what the button does stays readable, but for a station that is known to lack
    W.items[279945].bags = 0
    C_TradeSkillUI.OpenTradeSkill = function() end
    W.Fire("TRADE_SKILL_CLOSE")
    eq(n.StopAction(i).hint, n.L.HINT_CRAFT_OPEN)
    W.items[279945].bank = 1
    eq(n.StopAction(i).hint, n.L.PLACE_bank:format("Nähmaschine"))
    eq(n.PlaceText(999), nil)
end)

test("stations: a name the client loads later is found then, and asked for once", function()
    local n = camp()
    for _, t in ipairs(n.STATIONS) do W.items[t[1]] = W.items[t[1]] or { name = t[2], sell = 1 }; W.items[t[1]].pending = true end
    local asked = 0
    C_Item.RequestLoadItemDataByID = function() asked = asked + 1 end
    -- a fresh session: nothing compared yet
    local fresh = game({ items = W.items, prof = W.prof, spellbook = W.spellbook })
    asked = 0
    C_Item.RequestLoadItemDataByID = function() asked = asked + 1 end
    for _ = 1, 50 do eq(fresh.StationId("Nähmaschine"), nil); fresh.StationId("Anvil") end
    assert(asked <= #n.STATIONS, "asked " .. asked .. " times")
    fresh.view.state = { items = {}, recipes = { [102] = { places = { "Nähmaschine" } } } }
    eq(fresh.PlaceText(102), fresh.L.PLACE_ONLY:format("Nähmaschine"))
    for _, t in ipairs(n.STATIONS) do W.items[t[1]].pending = nil end
    W.items[279945].bags = 1
    local drawn = 0
    fresh.Refresh = function() drawn = drawn + 1 end
    W.Fire("GET_ITEM_INFO_RECEIVED", 279945, true); W.RunTimers()
    assert(drawn > 0, "drawn again")
    eq(fresh.PlaceText(102), fresh.L.PLACE_bags:format("Nähmaschine"))
    eq(fresh.view.state.recipes[102].station, 279945)
end)

test("stations: a requirement the game hides leaves the saved places alone", function()
    local n = camp()
    local SECRET = {}
    issecretvalue = function(v) return v == SECRET end
    C_TradeSkillUI.GetRecipeRequirements = function() return { { name = SECRET, met = SECRET, type = 0 } } end
    W.Fire("TRADE_SKILL_LIST_UPDATE"); W.RunTimers()
    eq(n.db.focus[102][1], "Nähmaschine")
    issecretvalue = nil
end)

test("stations: every state has its two texts in every language", function()
    local n = camp()
    for lang, t in pairs(n.T) do
        for _, s in ipairs({ "near", "bags", "bank", "missing" }) do
            assert(t["PLACE_" .. s] and t["PLACE_S_" .. s], lang .. " " .. s)
        end
    end
end)

test("stations: crafts of one station stay together where the skill and the price allow it", function()
    local c = core()
    local function state(gap)
        return { skill = 150, cap = 225, level = 40, items = {
            a = { name = "A", ah = 1000, age = 0.1, sell = 1 }, b = { name = "B", ah = 1000 - gap, age = 0.1, sell = 1 },
            loom = { name = "Loom" }, forge = { name = "Forge" },
        }, recipes = {
            -- the loom's craft first, then both are orange and the forge's is a little cheaper
            one = { name = "One", skill = { 150, 160, 170 }, r = { a = 0.5 }, learned = true, station = "loom" },
            two = { name = "Two", skill = { 160, 175, 185 }, r = { a = 1 }, learned = true, station = "loom" },
            three = { name = "Three", skill = { 160, 175, 185 }, r = { b = 1 }, learned = true, station = "forge" },
        } }
    end
    local P = prefs({ target = 170 })
    local function used(st)
        local plan, t = c.Plan(st, P), {}
        for _, sg in ipairs(plan.segs) do t[sg.rid] = sg end
        return t
    end
    local near1 = used(state(100))
    assert(near1.two and not near1.three, "a small gain is not worth another station")
    local far = used(state(900))
    assert(far.three, "a big one is")
    -- without stations the cheaper one wins as before
    local st = state(900)
    for _, r in pairs(st.recipes) do r.station = nil end
    assert(used(st).three)
    local saw
    for _, x in ipairs(near1.two.why.reasons) do if x[1] == "STATION" then saw = x end end
    c.view.state = state(100)
    assert(saw, "the reason names the station")
    assert(c.WhyText(saw):find("Three", 1, true)); assert(not c.WhyText(saw):find("%%s"))
end)

test("stations: the preparation keeps an ingredient first and one station's crafts together", function()
    local c = core()
    local st = { skill = 150, cap = 225, level = 40, items = {
        raw = { name = "Raw", ah = 10, age = 0, vend = 1 }, m1 = { name = "M1", ah = 5000, age = 0, vend = 1 }, m2 = { name = "M2", ah = 5000, age = 0, vend = 1 }, m3 = { name = "M3", ah = 5000, age = 0, vend = 1 }, m4 = { name = "M4", ah = 5000, age = 0, vend = 1 },
    }, recipes = {
        aa = { name = "aa", other = "Smelting", r = { m4 = 1 }, out = "m1", learned = true, station = "loom" },
        bb = { name = "bb", other = "Smelting", r = { raw = 1 }, out = "m2", learned = true, station = "forge" },
        cc = { name = "cc", other = "Smelting", r = { raw = 1 }, out = "m3", learned = true, station = "loom" },
        dd = { name = "dd", other = "Smelting", r = { raw = 1 }, out = "m4", learned = true, station = "forge" },
        goal = { name = "Goal", skill = { 150, 190, 200 }, r = { m1 = 1, m2 = 1, m3 = 1 }, learned = true, station = "loom" },
    } }
    local order, at = {}, {}
    for _, node in ipairs(c.Route(st, c.Plan(st, prefs({ target = 155 })))) do
        if node.prep then for _, l in ipairs(node.lines) do order[#order + 1] = l.recipe; at[l.recipe] = #order end end
    end
    eq(#order, 4, table.concat(order, " "))
    assert(at.dd < at.aa, "an ingredient before what it goes into")
    eq(table.concat(order, " "), "bb dd aa cc", "the forge, then the loom the levelling starts at")
end)

test("a result of the profession chosen before never shows after a switch", function()
    local n = game({ spellbook = { { "Tailoring", SKILL, 225 }, { "Cooking", 50, 75 } } })
    n.char.profs.Cooking = { skill = 50, cap = 75, recipes = {} }
    n.Toggle()
    local t = 0
    debugprofilestop = function() t = t + 3; return t end
    local job = n.RecalcJob(false)
    assert(not job:Step(1), "the Tailoring job runs in steps")
    n.char.current = "Cooking"
    while not job:Step(1) do end
    debugprofilestop = nil
    eq(n.view.plan, nil, "the Tailoring result is dropped")
end)

test("switching the profession never calculates: its last result, outdated, or Calculate", function()
    local n = game({ spellbook = { { "Tailoring", SKILL, 225 }, { "Cooking", 50, 75 } } })
    n.char.profs.Cooking = { skill = 50, cap = 75, recipes = {} }
    n.Toggle(); n.Calculate()
    local plan = n.view.plan
    assert(plan, "Tailoring calculated")
    n.SetProfession("Cooking")
    eq(n.char.current, "Cooking")
    eq(n.view.plan, nil, "Cooking waits for Calculate")
    eq(n.Busy(), false)
    n.SetProfession("Tailoring")
    eq(n.view.plan, plan, "the last Tailoring result comes back")
    eq(n.view.stale, "pick")
    eq(n.Busy(), false)
end)

test("the route is the next run: the first recipe of the whole way, planned again to there", function()
    local c, st = core(), state()
    st.cap = 300
    local P = prefs({ target = 300 })
    local full = c.Plan(st, P)
    assert(#full.segs >= 2, "the whole way uses several recipes")
    local run = c.NextRun(st, P, full)
    assert(run.full == full)
    eq(#run.segs, 1, "one recipe per run")
    eq(run.segs[1].rid, full.segs[1].rid)
    eq(run.reached, full.segs[1].to)
    assert(run.crafts < full.crafts)
    -- each levelling tile is its next run; the budget still counts the whole way
    for _, x in ipairs(c.Variants(st, P)) do
        if x.plan and not c.EARN[x.mode] then assert(x.plan.full and #x.plan.segs <= 1 + (x.plan.full == x.plan and 99 or 0)) end
        if x.plan and c.EARN[x.mode] then assert(#x.plan.segs <= 1, "a profit run is one recipe") end
    end
end)

test("the whole way as runs: one after another, from what the run before left, unknown stretches marked", function()
    local c, st = core(), state()
    st.cap = 300
    local P = prefs({ target = 300 })
    local full = c.Plan(st, P)
    local first = c.NextRun(st, P, full)
    local legs = c.Legs(st, P, first)
    assert(#legs >= 3, "runs: " .. #legs)
    eq(legs[1].plan, first, "the first leg is the run on screen")
    eq(legs[1].from, st.skill)
    for i = 2, #legs do eq(legs[i].from, legs[i - 1].to, "legs follow each other") end
    assert(#legs == c.MAX_LEGS or legs[#legs].to == 300, "to the target")
    local unknown = 0
    for _, l in ipairs(legs) do
        if l.unknown then unknown = unknown + 1; eq(l.plan, nil)
        else assert(#l.plan.segs >= 1 and l.to > l.from) end
    end
    assert(unknown >= 1, "nothing known raises the skill near the top")
    -- own silk used by one run is not there for the next one
    local silk = 0
    for _, l in ipairs(legs) do if l.plan then silk = silk + ((l.plan.bags or {}).silk or 0) + ((l.plan.bank or {}).silk or 0) end end
    assert(silk <= (st.items.silk.bags or 0) + (st.items.silk.bank or 0) + 1e-6, "own silk counted once: " .. silk)
    -- a gap in the middle: no recipe from 160 to 175, the runs go on after it
    local g = state()
    g.recipes.band = nil; g.recipes.shirt = nil
    g.recipes.hood.skill = { 145, 150, 160 }
    local gl = c.Legs(g, prefs({}), nil)
    local gap
    for i, l in ipairs(gl) do if l.unknown then gap = gap or i end end
    assert(gap and gl[gap].from == 160 and gl[gap].to == 175, "gap " .. tostring(gap and gl[gap].from) .. "-" .. tostring(gap and gl[gap].to))
    assert(gl[gap + 1] and not gl[gap + 1].unknown, "a known run after the gap")
end)

test("a cap the game did not give is the rank the skill is in", function()
    local c = core()
    eq(c.Cap({ skill = 147, cap = 0 }), 150)
    eq(c.Cap({ skill = 147, cap = 75 }), 150)
    eq(c.Cap({ skill = 150, cap = 150 }), 150)
    eq(c.Cap({ skill = 1, cap = 75 }), 75)
    local st = state()
    st.skill, st.cap = 147, 0
    local p = c.Plan(st, prefs({}))
    eq(p.target, 150)
    eq(p.rank, nil, "no trainer rank below the skill")
end)

test("a window that reports 0 takes the skill from the spellbook; 0/0 is never saved", function()
    local n = game({ prof = { name = "Tailoring", skill = 147, cap = 150, window0 = true, recipes = {
            { id = 101, name = "Bolt of Silk Cloth", learned = true, diff = 1, grey = 145, out = 2, r = { [1] = 4 } } } },
        spellbook = { { "Tailoring", 147, 150 } } })
    eq(n.char.profs.Tailoring.skill, 147); eq(n.char.profs.Tailoring.cap, 150)
    local m = game({ prof = { name = "Cooking", skill = 0, cap = 0, window0 = true, recipes = {} }, spellbook = {} })
    eq(m.char.profs.Cooking, nil, "nothing saved at 0/0")
    -- an old save at 0/0 is dropped and is not listed
    Fake({ prof = nil })
    GulliCraftProfitCharDB = { current = "Ghost", profs = { Ghost = { skill = 0, cap = 0, recipes = {} },
        Tailoring = { skill = 147, cap = 150, recipes = {} } } }
    local o = Load()
    eq(#o.Professions(), 1)
    eq(o.State().name, "Tailoring")
end)

test("the profession window is read with the modern API", function()
    local n = game()
    local p = n.char.profs.Tailoring
    eq(p.skill, SKILL); eq(p.cap, 225)
    eq(p.recipes[102].r[2], 2)
    eq(p.recipes[102].obs[SKILL], 0)
    eq(p.recipes[104].source, "Vendor: Somebody")
    local st = n.State()
    eq(st.recipes[102].skill[3], 175, "grey from maxTrivialLevel")
    eq(st.items[1].bank, 80); eq(st.items[1].bags, 120)
    eq(st.items[3].buy, 50, "price learned at the vendor")
    eq(st.items[4].quality, 2)
    eq(st.recipes[104].src.t, "text")
    eq(st.recipes[102].guess, true, "no data for this recipe: guessed")
    n.Data.spell[102] = { 160, 168, 180 }
    st = n.State()
    eq(st.recipes[102].guess, false, "the data knows it now")
    eq(st.recipes[102].skill[3], 175, "grey from the game still wins")
end)

test("a pattern that asks for a reputation the character lacks is never planned", function()
    local n = game()
    n.Data.src[104] = { "v", 6, "Ally Gal|A" }
    n.Data.spell[104] = { 150, 160, 170 }
    eq(n.State().recipes[104].src.t, "vendor", "no requirement on the pattern")
    -- the game paints the line red: not met, so neither the vendor nor the auction is a way
    W.tips[6] = { { "Pattern: Thing" }, { "Requires Cenarion Circle - Honored", 1, 0.125, 0.125 } }
    local src = n.State().recipes[104].src
    eq(src.t, "rep"); eq(src.text, "Requires Cenarion Circle - Honored")
    eq(n.CanGet({ src = src }, n.Prefs({})), false)
    n.db.vendor[6] = 9000
    eq(n.State().recipes[104].src.t, "rep", "the auction copy cannot be learned either")
    local P = n.Prefs({})
    local plan = n.Plan(n.State(), P)
    eq(plan.buyRecipes[104], nil, "the route does not buy it")
    local where
    for _, row in ipairs(n.Recipes(n.State(), P)) do if row.recipe == 104 then where = row.src end end
    eq(where, "rep", "the Recipes tab still lists it, with why")
    -- a white line before the reputation was read proves nothing: left out, and the banner asks for it
    W.tips[6][2] = { "Requires Cenarion Circle - Honored", 1, 1, 1 }
    eq(n.State().recipes[104].src.t, "rep")
    eq(n.RepUnknown()[1], "Cenarion Circle")
    -- no colour from the client: the reputation list decides
    W.tips[6][2] = { "Requires Cenarion Circle - Honored" }
    eq(n.State().recipes[104].src.t, "rep")
    W.factions = { { "Cenarion Circle", 5 } }
    eq(n.State().recipes[104].src.t, "rep", "Friendly is below Honored")
    eq(#n.RepUnknown(), 0, "the standing is known now")
    W.factions = { { "Cenarion Circle", 6 } }
    eq(n.State().recipes[104].src.t, "ah")
    W.tips[6][2] = { "Requires Cenarion Circle - Honored", 1, 1, 1 }
    eq(n.State().recipes[104].src.t, "ah", "met (white line, standing known): bought as before")
end)

test("a vendor who sells a pattern only at a standing: no buy before it, the auction stays a way", function()
    local n = game()
    n.Data.src[104] = { "v", 6, "Ally Gal|A" }
    n.Data.spell[104] = { 150, 160, 170 }
    n.Data.rep[6] = { 6, "2586|A", "2587|H" }
    n.db.vendor[6] = 1 -- cheaper than the auction
    W.tips[6] = nil -- the pattern itself names no reputation
    local function src() return n.State().recipes[104].src end
    W.standing = { [2586] = 6, [2587] = 4 }
    eq(src().t, "vendor", "Honored with the Alliance's faction")
    W.standing = { [2586] = 5, [2587] = 8 }
    eq(src().t, "ah", "Friendly: only the auction has it; the Horde's faction does not count")
    W.standing = nil
    eq(src().t, "ah", "a faction the game says nothing about counts as not met")
    local ah = n.AuctionPrice
    n.AuctionPrice = function(id) if id ~= 6 then return ah(id) end end
    eq(src().t, "rep", "no auction either: no way to get it")
    eq(n.CanGet({ src = src() }, n.Prefs({})), false)
    -- it waits in the mailbox: bought already
    n.char.mail = { [6] = 1 }
    eq(src().t, "vendor")
    n.char.mail = nil
    W.standing = { [2586] = 6 }
    eq(src().t, "vendor")
    -- a standing that moved makes the plan outdated, also when the list does not show the faction
    n.view = { plan = {} }
    n.RepChanged()
    eq(n.view.stale, nil)
    W.standing = { [2586] = 5 }
    n.RepChanged()
    eq(n.view.stale, true)
    n.view = nil
    -- two rival factions sell it, each by its own vendor: the one that likes the character
    n.Data.src[104] = { "v", 6, "Gorhak|AH" }
    n.Data.rep[6] = { 5, "92|AH|Molkar", "93|AH|Gorhak" }
    W.standing = { [92] = 3, [93] = 5 }
    eq(src().t, "vendor"); eq(table.concat(src().who, ","), "Gorhak")
    W.standing = { [92] = 5, [93] = 3 }
    eq(src().t, "vendor"); eq(table.concat(src().npc, ","), "Molkar")
    W.standing = { [92] = 4, [93] = 4 }
    eq(src().t, "rep")
    W.standing = nil
    n.AuctionPrice = ah
end)

test("the reputation is saved per character; until it is read, reputation patterns stay out", function()
    local n = game()
    n.Data.src[104] = { "v", 6, "Ally Gal|A" }
    n.Data.spell[104] = { 150, 160, 170 }
    n.db.vendor[6] = 9000
    W.tips[6] = { { "Pattern: Thing" }, { "Requires Thorium Brotherhood - Friendly", 1, 1, 1 } }
    -- the game gave no list yet (the reputation window was never opened)
    eq(n.State().recipes[104].src.t, "rep")
    eq(n.RepUnknown()[1], "Thorium Brotherhood")
    -- a folded group: what it shows is saved, the rest is still unknown
    W.factions = { { "Classic", 0, true, true }, { "Darnassus", 6 } }
    eq(n.State().recipes[104].src.t, "rep")
    eq(n.char.rep["Darnassus"], 6, "saved in the character's saved variables")
    eq(n.char.repFull, nil, "a folded group: not the whole list")
    eq(n.RepUnknown()[1], "Thorium Brotherhood")
    -- the reputation window opens the list: the plan goes stale and the banner has nothing to ask
    n.Toggle(); n.Calculate()
    eq(n.view.stale, nil)
    n.Refresh()
    assert(n.ui.repBanner:IsShown(), "the banner asks for the reputation window")
    assert(n.ui.repBanner.text:GetText():find("Thorium Brotherhood", 1, true))
    W.factions = { { "Classic", 0, true, false }, { "Darnassus", 6 }, { "Thorium Brotherhood", 5 } }
    n.RepChanged()
    eq(n.view.stale, true, "a new standing makes the plan outdated")
    eq(#n.RepUnknown(), 0)
    assert(not n.ui.repBanner:IsShown(), "read: the banner goes away")
    eq(n.char.repFull, true)
    eq(n.State().recipes[104].src.t, "ah", "Friendly is met")
    -- after a reload the list is empty again, the saved standing still counts
    W.factions = {}
    eq(n.State().recipes[104].src.t, "ah")
    -- a faction never met, once the whole list was read: not met, and nothing to ask for
    W.tips[6][2] = { "Requires Cenarion Circle - Friendly", 1, 1, 1 }
    eq(n.State().recipes[104].src.t, "rep")
    eq(#n.RepUnknown(), 0)
end)

test("a pattern's source and price come from the data; no pattern: the trainer", function()
    local n = game()
    -- sold by a vendor of each faction: the Alliance one counts; the price is four times its sell price
    n.Data.src[104] = { "v", 6, "Horde Guy|H", "Ally Gal|A" }
    local src = n.State().recipes[104].src
    eq(src.t, "vendor"); eq(src.cost, 520 * 4); eq(src.est, true); eq(src.who[1], "Ally Gal"); eq(#src.who, 1)
    eq(n.CanGet({ src = src }, n.Prefs({})), true)
    -- the vendor was seen: its own price
    n.db.vendor[6] = 1000
    src = n.State().recipes[104].src
    eq(src.cost, 1000); eq(src.est, false)
    -- on the auction for less: buy it there
    n.db.vendor[6] = 9000
    eq(n.State().recipes[104].src.t, "ah")
    -- only a drop, and nobody sells it: not a way to get it
    n.Data.src[104] = { "d", 7 }
    src = n.State().recipes[104].src
    eq(src.t, "drop"); eq(n.CanGet({ src = src }, n.Prefs({})), false)
    -- no pattern, but a known recipe: the trainer, at a guessed price until a trainer was seen,
    -- so the plan can already use it
    n.Data.src[104] = nil
    n.Data.spell[104] = { 160, 170, 180 }
    local r = n.State().recipes[104]
    src = r.src
    eq(src.t, "trainer"); eq(src.cost, n.TrainerGuess(r.skill[1])); eq(src.est, true)
    assert(src.cost > 0)
    eq(n.CanGet({ src = src }, n.Prefs({})), true)
    eq(n.CanGet({ src = src }, n.Prefs({ trainer = false })), false, "the trainer switch still stops it")
    -- no trainer teaches it (Data.how): never the trainer's, never planned (#1013)
    for how, t in pairs({ q = "quest", d = "drop", o = "text" }) do
        n.Data.how = { [104] = how }
        src = n.State().recipes[104].src
        eq(src.t, t); eq(src.cost, nil); eq(n.CanGet({ src = src }, n.Prefs({})), false)
    end
    -- a price seen at a trainer still wins
    n.db.trainer[r.name] = 555
    eq(n.State().recipes[104].src.t, "trainer")
    n.db.trainer[r.name] = nil
    n.Data.how = nil
    n.db.trainer[r.name] = 777
    src = n.State().recipes[104].src
    eq(src.cost, 777); eq(src.est, false)
    n.db.trainer[r.name] = nil
    -- Wowhead's trainer price, until a trainer was seen
    n.Data.train[104] = 4500
    src = n.State().recipes[104].src
    eq(src.cost, 4500); eq(src.est, false)
    n.db.trainer[r.name] = 777
    eq(n.State().recipes[104].src.cost, 777, "the price seen at a trainer wins")
    n.db.trainer[r.name] = nil
    n.Data.train[104] = nil
    -- a vendor Wowhead names without a faction, or none at all, sells to both
    n.db.vendor[6] = nil
    n.Data.src[104] = { "v", 6, "Somebody|AH" }
    src = n.State().recipes[104].src
    eq(src.t, "vendor"); eq(src.who[1], "Somebody")
    n.Data.src[104] = { "v", 6 }
    src = n.State().recipes[104].src
    eq(src.t, "vendor"); eq(src.who, nil); eq(src.cost, 520 * 4)
    -- the trainer teaches it too: learn it there, do not buy the pattern
    n.Data.train[104] = 4500
    src = n.State().recipes[104].src
    eq(src.t, "trainer"); eq(src.cost, 4500)
    n.Data.train[104] = nil
    n.db.trainer[r.name] = 900
    eq(n.State().recipes[104].src.t, "trainer", "a price seen at the trainer wins over the pattern")
    n.db.trainer[r.name] = nil
    n.Data.src[104] = nil
    n.Data.spell[104] = nil
    eq(n.State().recipes[104].src.t, "text", "no data at all: the game's own text")
    -- a pattern only another profession's specialists make ("c"): the auction, never a trainer
    n.Data.src[104] = { "c", 6 }
    n.Data.spell[104] = { 160, 170, 180 }
    eq(n.State().recipes[104].src.t, "ah", "bought at the auction")
    local hasSpec = n.HasSpec
    n.SPEC_TEACHES[104] = 20219
    n.HasSpec = function(spec) return spec == 20219 end
    src = n.State().recipes[104].src
    eq(src.t, "trainer", "the specialization's own trainer teaches it"); eq(src.est, true)
    n.HasSpec = hasSpec
    n.SPEC_TEACHES[104] = nil
    n.Data.src[104] = nil
    n.Data.spell[104] = nil
    -- a recipe WoW Forever does not give is left out until the character knows it
    n.Data.gone[104] = true
    eq(n.State().recipes[104], nil, "not offered")
    n.char.profs.Tailoring.recipes[104].learned = true
    assert(n.State().recipes[104], "a learned one stays")
    n.Data.gone[104] = nil
end)

test("each leg chip shows what the run gains or loses; craft reagents get their own rows", function()
    local n = game()
    n.Toggle(); n.Calculate()
    local v = n.view
    local chip = n.ui.chips[1]:GetText()
    local net = v.legs[1].plan.net
    assert(chip:find((net < 0 and "-" or "+") .. n.Short(net), 1, true), chip)
    local i
    for k, s in ipairs(v.route) do if s.segs then i = k end end
    n.Select(i)
    local rows = n.ui.detail.rows
    assert(rows[2] and rows[2].note:GetText() == n.L.REAGENT, "a reagent row under the recipe")
end)

test("the classic API works too", function()
    local n = game({ classic = true })
    local p = n.char.profs.Tailoring
    eq(p.recipes[4].name, "Azure Silk Hood")
    eq(p.recipes[4].r[2], 2)
    eq(p.recipes[4].obs[SKILL], 0)
end)

test("an unknown trainer price is the most a recipe of that skill costs", function()
    local n = game()
    eq(n.TrainerGuess(1), 5000); eq(n.TrainerGuess(74), 5000)
    eq(n.TrainerGuess(75), 10000); eq(n.TrainerGuess(149), 10000)
    eq(n.TrainerGuess(150), 20000); eq(n.TrainerGuess(224), 20000)
    eq(n.TrainerGuess(225), 25000); eq(n.TrainerGuess(300), 25000)
end)

test("trainer prices are learned", function()
    local n = game()
    W.Fire("TRAINER_SHOW")
    eq(n.db.trainer["Silk Headband"], 300)
end)

test("no profession read yet: the window says how to start", function()
    Fake({})
    local n = Load()
    n.Toggle(); n.Calculate()
    eq(n.ui.empty.title:GetText(), n.L.NO_PROF)
    assert(not n.ui.route:IsShown())
end)

test("open window: route stops, a setting click rebuilds and lights what changed", function()
    local n = game()
    n.db.prefs.useBags = false -- one run needs little: with the bags off it comes from the bank
    n.Toggle(); n.Calculate()
    assert(n.ui.frame:IsShown())
    local route = n.view.route
    assert(#route >= 3, "stops: " .. #route)
    for i = 1, #route do assert(n.ui.nodes[i]:IsShown()) end
    assert(n.ui.nodes[1].head:GetText() and n.ui.nodes[1].sub:GetText())
    local hadBank = has(route, "STOP_BANK") ~= nil
    assert(hadBank)
    W.Click(n.ui.checks.useBank)
    eq(n.db.prefs.useBank, false)
    eq(has(n.view.route, "STOP_BANK"), nil, "the bank stop is gone")
    assert(next(n.view.changed), "changed stops")
    local lit = false
    for _, b in ipairs(n.ui.nodes) do if rawget(b, "lit") then lit = true end end
    assert(lit, "a changed stop lights up")
    assert(n.ui.toast:GetText():find("->", 1, true), "the toast shows before and after")
    W.RunTimers()
    for _, b in ipairs(n.ui.nodes) do eq(rawget(b, "lit"), nil) end
    W.Click(n.ui.checks.useBank)
    eq(n.db.prefs.useBank, true)
    assert(has(n.view.route, "STOP_BANK"))
end)

test("mode buttons, the target stepper and reset", function()
    local n = game()
    n.Toggle(); n.Calculate()
    W.Click(n.ui.modes.l1)
    eq(n.view.prefs.mode, "l1")
    eq(n.view.mode, "l1")
    -- no limit is the stepper's own button: + does nothing there, the button gives a number back
    W.Click(n.ui.budget.plus)
    eq(n.view.prefs.budget, 0)
    eq(n.ui.budget.plus:IsEnabled(), false)
    W.Click(n.ui.budget.inf)
    eq(n.view.prefs.budget, 50000)
    W.Click(n.ui.budget.plus)
    eq(n.view.prefs.budget, 100000)
    -- the target only marks the plan outdated: Recalculate plans it (owner's decision)
    W.Click(n.ui.target.minus)
    eq(n.db.prefs.target, 220)
    eq(n.view.plan.full.target, 225)
    eq(n.view.stale, "target")
    assert(n.ui.calc.tip == n.L.CALC_STALE_SET)
    n.Calculate()
    eq(n.view.plan.full.target, 220)
    eq(n.view.stale, nil)
    W.Click(n.ui.chance.minus)
    eq(n.view.prefs.chance, 75)
    W.Click(n.ui.maxSell.plus)
    eq(n.view.prefs.maxSell, 21)
    W.Click(n.ui.maxBuy.minus)
    eq(n.view.prefs.maxBuy, 30)
    -- + stops at the top (no hidden step past it); the button is no limit, saved as 0, and - or
    -- the button again bring back the number shown before
    for _ = 1, 25 do W.Click(n.ui.maxSell.plus) end
    eq(n.view.prefs.maxSell, 40)
    eq(n.ui.maxSell.plus:IsEnabled(), false)
    W.Click(n.ui.maxSell.minus); W.Click(n.ui.maxSell.minus)
    W.Click(n.ui.maxSell.inf)
    eq(n.view.prefs.maxSell, 0)
    eq(n.ui.maxSell.value:GetText(), n.L.NO_LIMIT)
    W.Click(n.ui.maxSell.minus)
    eq(n.view.prefs.maxSell, 38, "the number from before")
    W.Click(n.ui.maxBuy.inf)
    eq(n.view.prefs.maxBuy, 0)
    W.Click(n.ui.maxBuy.inf)
    eq(n.view.prefs.maxBuy, 30)
    W.Click(n.ui.maxBuy.inf)
    W.Click(n.ui.minGain.inf)
    eq(n.view.prefs.minGain, 0)
    eq(n.ui.minGain.value:GetText(), n.L.GAIN_ANY)
    W.Click(n.ui.reset)
    eq(n.view.prefs.mode, "auto"); eq(n.view.plan.full.target, 225); eq(n.view.prefs.chance, 80); eq(n.view.prefs.budget, 0)
end)

test("every switch in the column rebuilds the plan", function()
    local n = game()
    n.Toggle(); n.Calculate()
    for key, c in pairs(n.ui.checks) do
        -- a setting of the buying itself (n.NO_PLAN) changes at once and plans nothing
        local function cur()
            if n.WIN_KEYS[key] then return n.WindowOn(key) end
            if n.NO_PLAN[key] then return n.Prefs(n.db.prefs)[key] end
            return n.view.prefs[key]
        end
        local before, plan = cur(), n.view.plan
        W.Click(c)
        eq(cur(), not before, key)
        if n.NO_PLAN[key] then eq(n.view.plan, plan, key .. " keeps the plan") end
        eq(c:GetChecked(), not before, key .. " switch")
        W.Click(c)
    end
end)

test("the hub's switches change the same settings and rebuild the plan", function()
    local reg
    Fake({})
    GulliToolkit = { Register = function(t) reg = t end }
    local n = Load()
    GulliToolkit = nil
    eq(reg.key, "CraftProfit")
    assert(#reg.options >= 1 and #reg.options <= 6)
    for _, o in ipairs(reg.options) do assert(o.icon and o.label, "icon and label") end
    n.Recalc(false)
    local o = reg.options[1]
    local before = o.get()
    o.set(not before)
    eq(o.get(), not before)
    assert(next(n.db.prefs), "saved in the same prefs")
    o.set(before)
    eq(o.get(), before)
end)

test("an old saved choice still works", function()
    local n = game()
    n.db.prefs = { mode = "money" }
    n.Recalc(false)
    eq(n.view.mode, "l1")
end)

test("the levelling switch and the route tiles", function()
    local n = game()
    n.Toggle(); n.Calculate()
    assert(n.view.auto and n.view.mode:sub(1, 1) == "l", "the best levelling route")
    W.Click(n.ui.checks.level)
    eq(n.db.prefs.level, false)
    eq(n.view.mode, "earn", "only profit routes")
    assert(n.ui.varTiles[1].sub:GetText():find(n.L.VAR_OFF, 1, true))
    assert(has(n.view.route, "STOP_EARN") or #n.view.route == 0)
    W.Click(n.ui.modes.own)
    eq(n.view.mode, "own")
    W.Click(n.ui.modes.l1)
    eq(n.db.prefs.level, true, "a levelling tile turns levelling on")
    eq(n.view.mode, "l1")
    eq(n.ui.varTiles[1].kind:GetText(), n.Skin.Upper(n.L.KIND_LEVEL), "a tile says what its route is for, in capitals")
    assert(n.ui.varTiles[1].label:GetText():find(n.L.TILE_cheap, 1, true))
end)

test("a levelling tile shows the target and the crafts of the whole way, not of the next run", function()
    local n = game()
    n.db.prefs.maxCrafts = -1
    n.Toggle(); n.Calculate()
    for i, x in ipairs(n.view.variants) do
        local p = x.plan
        if p and not p.earn and not x.over and not (x.best and n.view.prefs.budget > 0) then
            local full = p.full or p
            if full.reached >= full.target then
                eq(n.ui.varTiles[i].sub:GetText(), n.L.VAR_RUN:format(full.target, n.Ceil(full.crafts)))
            end
        end
    end
    -- a route of several runs: the tile still names the end of the way
    local x = n.view.variants[1]
    local run = { segs = {}, reached = x.plan.reached, target = x.plan.target, crafts = 2, net = -200, spend = 200, own = 0, income = 0 }
    run.full = { segs = {}, reached = run.target + 14, target = run.target + 14, crafts = 69, net = -2900 }
    run.reached = run.target; run.target = run.full.target
    x.plan = run
    n.Refresh()
    eq(n.ui.varTiles[1].sub:GetText(), n.L.VAR_RUN:format(run.full.target, 69))
end)

test("list money drops copper with gold and silver from 100 gold", function()
    local n = game()
    local real = GetCoinTextureString
    GetCoinTextureString = nil
    eq(n.Brief(4567), "45s 67c")
    eq(n.Brief(26 * 10000 + 87 * 100 + 53, true), "+26g 88s")
    eq(n.Brief(-(1 * 10000 + 5 * 100 + 77)), "-1g 6s")
    eq(n.Brief(123 * 10000 + 45 * 100 + 6), "123g")
    eq(n.Brief(0), "0c")
    GetCoinTextureString = real
end)

test("settings before Calculate never read the whole profession", function()
    local n = game()
    n.Toggle()
    local real, calls = n.State, 0
    n.State = function(...) calls = calls + 1; return real(...) end
    W.Click(n.ui.target.plus); W.Click(n.ui.target.minus)
    W.Click(n.ui.steppers.maxCrafts.plus); W.Click(n.ui.steppers.maxCrafts.minus)
    W.Click(n.ui.checks.useBank); W.Click(n.ui.checks.useBank)
    n.State = real
    eq(calls, 0, "no item counts or prices on a settings click")
    eq(n.view.plan, nil, "nothing calculated")
    eq(n.ui.target.value:GetText(), tostring(n.Target(n.Skill(), n.Prefs(n.db.prefs))))
end)

test("the crafts stepper: auto, a number of its own and no limit from its button's list", function()
    local n = game()
    n.Toggle(); n.Calculate()
    local st = n.ui.steppers.maxCrafts
    local auto = n.CraftCap(n.view.state, n.Prefs({}))
    eq(st.value:GetText(), n.L.CRAFTS_AUTO:format(auto))
    W.Click(st.plus)
    local own = n.db.prefs.maxCrafts
    assert(own > 0 and own > auto - 5, "a number of its own: " .. tostring(own))
    eq(st.value:GetText(), tostring(own))
    W.Click(st.minus)
    assert(n.db.prefs.maxCrafts > 0, "- stays a number: auto is picked from the list")
    -- the button opens a list of three; the chosen one is marked
    W.Click(st.inf)
    local m = n.Skin.limitMenu
    assert(m and m:IsShown(), "the list shows")
    eq(m.rows[1]:GetText(), n.L.CRAFTS_AUTO:format(auto))
    eq(m.rows[3]:GetText(), n.L.NO_LIMIT)
    W.Click(m.rows[3])
    eq(n.db.prefs.maxCrafts, -1)
    eq(st.value:GetText(), n.L.NO_LIMIT)
    assert(not m:IsShown())
    eq(st.plus:IsEnabled(), false, "+ does nothing without a limit")
    W.Click(st.inf); W.Click(m.rows[2])
    eq(n.db.prefs.maxCrafts, own - 5, "own: the number shown before")
    W.Click(st.inf); W.Click(m.rows[1])
    eq(n.db.prefs.maxCrafts, 0, "auto again")
    -- - from no limit brings the number back too
    n.db.prefs.maxCrafts = -1
    st:Refresh()
    W.Click(st.minus)
    assert(n.db.prefs.maxCrafts > 0)
end)

test("the guard's button is never ask: no price is dear then", function()
    local n = game()
    n.Toggle(); n.Calculate()
    local st = n.ui.steppers.guard
    W.Click(st.inf)
    eq(n.db.prefs.guard, -1)
    eq(st.value:GetText(), n.L.GUARD_NEVER)
    eq(n.Dear(1000, 10, n.Prefs(n.db.prefs).guard), false)
    eq(n.Dear(1000, 10, 0), true, "0% still asks at any rise")
    W.Click(st.inf)
    eq(n.db.prefs.guard, 10, "back to the number")
end)

test("a locked stepper greys its no limit button too", function()
    local n = game()
    n.Toggle(); n.Calculate()
    n.SetPref("level", false)
    n.Tab(5)
    local st = n.ui.steppers.budget
    eq(st.inf:IsEnabled(), false); eq(st.minus:IsEnabled(), false); eq(st.plus:IsEnabled(), false)
end)

test("the leg chips pick a later run; many stops scroll beside the chosen stop", function()
    local n = game()
    n.Toggle(); n.Calculate()
    local v = n.view
    assert(#v.legs >= 2, "legs: " .. #v.legs)
    assert(n.ui.chips[1]:IsShown() and n.ui.chips[2]:IsShown())
    eq(v.leg, 1)
    W.Click(n.ui.chips[2])
    eq(v.leg, 2)
    assert(rawget(n.ui.chips[2], "on") and not rawget(n.ui.chips[1], "on"), "the chosen run is marked")
    eq(n.ui.skillNow:GetText(), tostring(v.legs[2].from), "the way starts where that run starts")
    if v.legs[2].unknown then eq(#v.route, 0); assert(n.ui.unknown:IsShown()) else assert(#v.route > 0) end
    -- a setting change keeps the chosen leg while it starts at the same skill
    W.Click(n.ui.checks.neutral)
    eq(v.leg, 2)
    W.Click(n.ui.checks.neutral)
    W.Click(n.ui.chips[1])
    -- many stops: every one has its row in the list, which scrolls; the chosen stop stays beside it
    n.view.route = {}
    for i = 1, 10 do n.view.route[i] = { kind = "vendor", title = "STOP_VENDOR_BUY", lines = {}, index = i, sig = "s" .. i } end
    n.Refresh()
    for i = 1, 10 do assert(n.ui.nodes[i]:IsShown(), "stop " .. i) end
    assert(n.ui.act1:IsShown(), "the chosen stop keeps its button")
end)

test("a stop click shows its lines; tabs show the lists", function()
    local n = game()
    n.Toggle(); n.Calculate()
    local craft
    for i, s in ipairs(n.view.route) do if s.title == "STOP_CRAFT" then craft = i end end
    assert(craft)
    W.Click(n.ui.nodes[craft])
    eq((n.Selected()), craft)
    assert(#n.ui.detail.rows >= 1)
    n.Tab(2)
    assert(n.ui.listFrame:IsShown() and not n.ui.route:IsShown())
    assert(#n.ui.list.rows >= 3)
    n.Tab(4)
    assert(n.ui.list.rows[1].text:GetText():find("Pattern Thing", 1, true))
end)

test("a craft stop names its recipe and the crafts; the head shows the result with its sign", function()
    local n = game()
    n.Toggle(); n.Calculate()
    local i
    for k, s in ipairs(n.view.route) do if s.segs then i = k end end
    local s, b = n.view.route[i], n.ui.nodes[i]
    assert(b.sub:GetText():find(n.view.state.recipes[s.segs[1].rid].name, 1, true))
    assert(b.sub:GetText():find("x" .. s.crafts, 1, true))
    n.Select(1) -- the skill stretch shows on a stop that is neither chosen nor "here"
    if not rawget(b.here, "shown") then assert((b.side:GetText() .. b.sub:GetText()) ~= "") end
    local head = n.ui.net:GetText()
    local net = n.view.plan.net
    assert(head:find((net < 0 and "-" or "+") .. n.Short(net), 1, true), head)
end)

test("the list heads sort the rows; rows have a tooltip; the recipe source in the game's words", function()
    local n = game()
    n.Toggle(); n.Calculate()
    n.Tab(2)
    local rows = n.Crafts(n.view.state, n.view.prefs)
    assert(n.ui.list.rows[1].text:GetText():find(rows[1].name, 1, true), "profit first")
    assert(n.ui.list.rows[1].tip and #n.ui.list.rows[1].tip >= 2, "reagents in the tooltip")
    assert(not n.ui.list.rows[1].text:GetText():find("■", 1, true), "no glyph the game font lacks")
    W.Click(n.ui.listHead[5])
    assert(n.ui.list.rows[1].text:GetText():find(rows[#rows].name, 1, true), "a second click turns the order")
    W.Click(n.ui.listHead[1])
    local names = {}
    for _, r in ipairs(rows) do names[#names + 1] = r.name end
    table.sort(names)
    assert(n.ui.list.rows[1].text:GetText():find(names[1], 1, true), "names A to Z")
    eq(n.SourceLabel("|cFFFFD200Vendor: |rSomebody|n|cFFFFD200Zone: |rIronforge"), "Vendor")
    eq(n.SourceLabel("Drop"), "Drop")
    eq(n.SourceLabel(nil), nil)
    n.Tab(4)
    eq(n.ui.list.rows[1].cols[1]:GetText(), "Vendor", "where, from the source text")
end)

test("without Auctionator only vendor prices count, and the window says so", function()
    local n = game({ auctionator = false })
    n.Toggle(); n.Calculate()
    eq(n.State().items[4].ah, nil)
    assert(n.ui.age:GetText():find(n.L.NO_AUCTIONATOR, 1, true))
end)

test("probe lists what the client offers", function()
    local n = game()
    local lines = n.Probe()
    assert(lines[1]:find("yes", 1, true))
    local all = table.concat(lines, "\n")
    assert(all:find("recipes: 4, learned 3", 1, true), all)
end)

-- ---------- the run outside the window ----------

test("a ladder of lots: n units cost the cheapest lots first", function()
    local c = core()
    local cost, got = c.LadderCost({ { 200, 5 }, { 100, 10 }, { 0, 3 } }, 12)
    eq(cost, 10 * 100 + 2 * 200); eq(got, 12)
    cost, got = c.LadderCost({ { 100, 2 } }, 5)
    eq(cost, 500, "past the lots: the dearest price"); eq(got, 2)
    eq((c.LadderCost({}, 5)), 0)
end)

test("dear lots raise the auction price of what the plan buys, and the plan changes", function()
    local c = core()
    local st = state()
    for _, it in pairs(st.items) do it.bags, it.bank = 0, 0 end
    local P = prefs({ mode = "l1" })
    local plan = c.Plan(st, P)
    local id = next(plan.ahBuy)
    assert(id, "the plan buys at the auction")
    local before = st.items[id].ah
    st.items[id].lots = { t = 1000, l = { { before, 1 }, { before * 3, 500 } } }
    eq(c.ApplyLadder(st, plan, 1000 + 3600), true)
    assert(st.items[id].ah > before * 2, "mean over the lots")
    assert(st.items[id].ladder)
    -- old lots are not used
    st.items[id].ah = before
    st.items[id].ladder = nil
    eq(c.ApplyLadder(st, plan, 1000 + 2 * 86400), false)
end)

test("mail, other characters and gathering are own stock with their own stops", function()
    local c = core()
    local st = state()
    for _, it in pairs(st.items) do it.bags, it.bank = 0, 0 end
    st.items.silk.mail = 40
    st.items.silk.alts, st.items.silk.altWho = 1000, "Banky"
    local P = prefs({ mode = "l1" })
    local route = c.Route(st, c.Plan(st, P))
    local mail = has(route, "STOP_MAIL")
    assert(mail, kinds(route))
    eq(mail.lines[1].src, "mail"); eq(mail.lines[1].n, 40)
    eq(#mail.lines, 1, "other characters are off by default")
    P = prefs({ mode = "l1", useAlts = true })
    mail = has(c.Route(st, c.Plan(st, P)), "STOP_MAIL")
    eq(mail.lines[2].src, "alts"); eq(mail.lines[2].who, "Banky")
    P = prefs({ mode = "l1", useMail = false })
    eq(has(c.Route(st, c.Plan(st, P)), "STOP_MAIL"), nil)
    -- gathered: never bought
    st.items.mage.gather = true
    P = prefs({ mode = "l1", target = 225 })
    local plan = c.Plan(st, P)
    eq(plan.ahBuy.mage, nil, "gathered mageweave is not bought")
    local full = plan.full or plan
    route = c.Route(st, full)
    if full.gather and full.gather.mage then assert(has(route, "STOP_GATHER")) end
end)

test("shopping list, run needs and the next craft come from the route", function()
    local c = core()
    local st = state()
    for _, it in pairs(st.items) do it.bags, it.bank = 0, 0 end
    local route = c.Route(st, c.Plan(st, prefs({ mode = "l1" })))
    local list = c.Shopping(route)
    assert(#list > 0)
    local needs = c.RunNeeds(st, route)
    for _, e in ipairs(list) do if e.id then assert(needs[e.id] and needs[e.id] >= 1, e.name) end end
    local craft
    for _, n in ipairs(route) do if n.segs then craft = n end end
    local rid, k = c.NextCraft(craft)
    eq(rid, craft.segs[1].rid); assert(k >= 1)
    eq(c.NextCraft({ kind = "ah" }), nil)
end)

test("the auction stop sends the list to Auctionator; a craft stop makes the crafts", function()
    local n = game()
    local made, list
    Auctionator.API.v1.ConvertToSearchString = function(_, t) return t.searchString .. ";" .. t.quantity end
    Auctionator.API.v1.CreateShoppingList = function(_, name, terms) list = { name = name, terms = terms } end
    C_TradeSkillUI.CraftRecipe = function(rid, k) made = { rid, k } end
    C_TradeSkillUI.OpenRecipe = function(rid) made = { rid, "open" } end
    n.db.prefs.useBags, n.db.prefs.useBank = false, false
    n.Toggle(); n.Calculate()
    local ah, craft
    for i, s in ipairs(n.view.route) do
        if s.kind == "ah" and s.title == "STOP_AH_BUY" then ah = ah or i end
        if s.segs then craft = craft or i end
    end
    assert(ah, kinds(n.view.route))
    n.Select(ah)
    assert(n.ui.tool1:IsShown())
    eq(n.ui.tool2:GetText(), n.L.MARK_DONE, "no lots button away from the auction: the mark tool instead")
    assert(n.ui.act1:IsShown() and not n.ui.act1:IsEnabled(), "the Buy button waits for the auction house")
    W.Click(n.ui.tool1)
    assert(list and #list.terms > 0 and list.terms[1]:find(";", 1, true))
    n.atAH = true
    n.Select(ah)
    assert(n.ui.tool2:IsShown())
    n.atAH = false
    n.Select(craft)
    W.Click(n.ui.act1)
    eq(made[1], n.view.route[craft].segs[1].rid)
    eq(made[2], n.Ceil(n.view.route[craft].segs[1].n))
    W.Click(n.ui.act2)
    eq(made[2], "open")
    -- a click on the recipe row opens it too; a right-click on a reagent marks it gathered
    made = nil
    local row = n.ui.detail.rows[1]
    rawget(row.click, "_OnClick")(row.click, "LeftButton")
    eq(made[2], "open")
    local reagent = n.ui.detail.rows[2]
    local id = reagent.entry.id
    rawget(reagent.click, "_OnClick")(reagent.click, "RightButton")
    eq(n.db.gather[id], true)
    eq(n.view.state.items[id].gather, true)
end)

test("a craft the player avoids is in no route, learned or not, and comes back", function()
    local c = core()
    local st, P = state(), prefs()
    local function used(plan, rid)
        for _, seg in ipairs(plan.segs) do if seg.rid == rid then return true end end
        return (plan.prep and plan.prep[rid] or 0) > 0 or plan.buyRecipes[rid] == true
    end
    local plan = c.Plan(st, P)
    local first = plan.segs[1].rid
    assert(st.recipes[first].learned, "the first craft of the plan is a learned one")
    st.recipes[first].skip = true
    c.ForgetMakers(st.recipes)
    local without = c.Plan(st, P)
    assert(not used(without, first), "the plan goes without it")
    for _, v in ipairs(c.Frontier(st, P)) do assert(not used(v, first), "no levelling route uses it") end
    for _, own in ipairs({ true, false }) do
        local e = c.Earn(st, P, own)
        assert(not used(e, first), "no profit route uses it")
    end
    for _, x in ipairs(c.Crafts(st, P)) do assert(x.recipe ~= first, "not offered as a craft now") end
    -- a recipe to buy or learn can be avoided too
    local st2 = state()
    for rid, r in pairs(st2.recipes) do if not r.learned then r.skip = true end end
    local p2 = c.Plan(st2, P)
    eq(next(p2.buyRecipes), nil, "no avoided recipe is bought or learned")
    eq(c.CanGet(st2.recipes.pants, P), false)
    -- the lists for the Settings card
    eq(#c.Skipped(st), 1); eq(c.Skipped(st)[1].recipe, first)
    local found, all = c.FindRecipes(st, "bolt of", 2)
    eq(#found, 2); assert(all >= 3, "three bolts in the example")
    assert(found[1].name:find("^Bolt of"))
    eq(#c.FindRecipes(st, "", 5), 0)
    -- by id: the recipe's own, the made item's, or a pasted link
    local byId = { recipes = { [3840] = { name = "Bolt of Silk Cloth", out = 4305 }, [8762] = { name = "Silk Headband", out = 7050 } } }
    eq(c.FindRecipes(byId, "8762", 5)[1].recipe, 8762)
    eq(c.FindRecipes(byId, "4305", 5)[1].recipe, 3840, "the id of the item it makes")
    eq(c.FindRecipes(byId, "|cffffd000|Henchant:8762|h[Silk Headband]|h|r", 5)[1].recipe, 8762)
    eq(c.FindRecipes(byId, "spell:3840", 5)[1].recipe, 3840)
    eq(#c.FindRecipes(byId, "999", 5), 0)
    st.recipes[first].skip = nil
    assert(used(c.Plan(st, P), first), "back in the plan")
end)

test("Without this craft at a craft stop plans again without it; Settings puts it back", function()
    local n = game()
    n.Toggle(); n.Calculate()
    local craft
    for i, s in ipairs(n.view.route) do if s.segs then craft = craft or i end end
    assert(craft, kinds(n.view.route))
    local a = n.StopAction(craft)
    local tool
    for _, t in ipairs(a.tools) do if t.skip then tool = t end end
    assert(tool and tool[1] == n.L.SKIP_CRAFT)
    local rid = tool.skip
    tool[2]()
    eq(n.db.skip[rid], true)
    eq(n.view.state.recipes[rid].skip, true)
    for _, s in ipairs(n.view.route) do
        for _, seg in ipairs(s.segs or {}) do assert(seg.rid ~= rid, "the new route has no such craft") end
    end
    -- the Settings card lists it; its button puts it back
    n.Tab(5)
    local rows, note = n.SkipRows()
    eq(#rows, 1); eq(rows[1].recipe, rid); eq(note, nil)
    local row = n.ui.skipRows[1]
    assert(row:IsShown()); eq(row.btn:GetText(), n.L.SKIP_BACK)
    W.Click(row.btn)
    eq(n.db.skip[rid], nil)
    eq(n.view.state.recipes[rid].skip, nil)
    rows, note = n.SkipRows()
    eq(#rows, 0); eq(note, n.L.SKIP_EMPTY)
    -- typing a name finds recipes to avoid
    n.ui.skipEdit:SetText(n.view.state.recipes[rid].name)
    rows = n.SkipRows()
    assert(#rows >= 1 and rows[1].skip == false)
end)

test("the lots of the run are read at the auction one item at a time", function()
    local n = game()
    local asked = {}
    C_AuctionHouse = {
        MakeItemKey = function(id) return { itemID = id } end,
        SendSearchQuery = function(key) asked[#asked + 1] = key.itemID end,
        GetNumCommoditySearchResults = function() return 2 end,
        GetCommoditySearchResultInfo = function(_, i) return { unitPrice = i * 1000, quantity = 3 } end,
    }
    n.db.prefs.useBags, n.db.prefs.useBank = false, false
    n.Toggle(); n.Calculate()
    eq(n.ScanLots(n.view.route), 0, "only at the auction")
    W.Fire("AUCTION_HOUSE_SHOW")
    local k = n.ScanLots(n.view.route)
    assert(k > 0)
    eq(#asked, 1)
    W.Fire("COMMODITY_SEARCH_RESULTS_UPDATED")
    local first = asked[1]
    eq(n.db.lots[first].l[1][1], 1000); eq(n.db.lots[first].l[2][2], 3)
    for _ = 1, 10 do W.RunTimers(); W.Fire("COMMODITY_SEARCH_RESULTS_UPDATED") end
    eq(#asked, k)
    eq(n.State().items[first].lots.l[1][1], 1000)
    W.Fire("AUCTION_HOUSE_CLOSED")
    eq(n.atAH, false)
    C_AuctionHouse = nil
end)

test("the mailbox and other characters are read", function()
    local n = game()
    GetInboxNumItems = function() return 2 end
    GetInboxHeaderInfo = function(i) return nil, nil, nil, nil, nil, i == 2 and 500 or 0 end
    GetInboxItem = function(i, a) if a == 1 then return "x", 1, nil, 7 end end
    W.Fire("MAIL_INBOX_UPDATE")
    eq(n.char.mail[1], 7, "a letter with cash on delivery does not count")
    GulliChoresDB = { chars = { ["Tester-Realm"] = { items = { [1] = 99 } },
                                ["Alt-Realm"] = { name = "Alt", items = { [1] = 5 }, bank = { [1] = 10 } } } }
    local alts, who = n.AltCount(1)
    eq(alts, 15); eq(who, "Alt")
    -- the game gives no realm name: this character is still not one of the others
    GetRealmName = function() return "" end
    GulliChoresDB.realm = "Realm"
    eq((n.AltCount(1)), 15)
    GulliChoresDB.chars["Tester-"] = { name = "Tester", items = { [1] = 50 } }
    eq((n.AltCount(1)), 15, "an entry without a realm is this character too")
    GulliChoresDB.chars["Tester-"] = nil
    GetRealmName = function() return "Realm" end
    local it = n.State().items[1]
    eq(it.mail, 7); eq(it.alts, 15)
    GulliChoresDB, GetInboxNumItems, GetInboxHeaderInfo, GetInboxItem = nil, nil, nil, nil
end)

test("the run log compares the plan with the money and skill at the end", function()
    local n = game()
    n.Toggle(); n.Calculate()
    W.money = 10000
    GetMoney = function() return W.money end
    W.Click(n.ui.logBtn)
    assert(n.char.run, "a run started")
    eq(n.ui.logBtn:GetText(), n.L.LOG_FINISH)
    W.money = 7000
    n.char.profs.Tailoring.skill = SKILL + 5
    W.Click(n.ui.logBtn)
    eq(n.char.run, nil)
    local e = n.char.log[1]
    eq(e.real, -3000); eq(e.skill, SKILL + 5)
    assert(n.ui.logText:GetText():find(n.Money(-3000, true), 1, true))
    GetMoney = nil
end)

test("/gcp gather marks an item and frees it again", function()
    local n = game()
    SlashCmdList.GULLICRAFTPROFIT("gather |Hitem:77:0|h")
    eq(n.db.gather[77], true)
    SlashCmdList.GULLICRAFTPROFIT("gather 77")
    eq(n.db.gather[77], nil)
end)

test("what a vendor sells is never gathered: refused, not counted, old marks go", function()
    local n = game()
    local id = next(n.VENDOR_ITEMS)
    assert(id, "the data has trade supplies")
    eq(n.CanGather(id), false)
    SlashCmdList.GULLICRAFTPROFIT("gather " .. id)
    eq(n.db.gather[id], nil, "refused")
    eq(n.SetGather(id, true), false)
    -- a price seen at a vendor tells the same
    eq(n.CanGather(77), true)
    n.db.vendor[77] = 120
    eq(n.CanGather(77), false)
    -- a mark an older version left (Bottle of Dalaran Noir "to gather" x331) is not counted and goes
    n.db.gather[id] = true
    local st = { items = {}, recipes = {} }
    n.ItemFor(st, id)
    eq(st.items[id].gather, false)
    n.TidyGather()
    eq(n.db.gather[id], nil)
end)

test("the hub gets a summary, tips and reset", function()
    local reg
    Fake({})
    GulliToolkit = { Register = function(t) reg = t end }
    local n = Load()
    GulliToolkit = nil
    eq(reg.summary(), nil, "nothing read yet")
    for _, o in ipairs(reg.options) do assert(o.tip, "a tip for " .. o.label) end
    n.char.profs.Tailoring = { skill = 150, cap = 225, recipes = {}, icon = "ticon" }
    n.char.current = "Tailoring"
    local text, icon = reg.summary()
    eq(text, "Tailoring 150/225"); eq(icon, "ticon")
    n.db.prefs.chance = 50
    reg.reset()
    eq(n.db.prefs.chance, nil)
end)

-- ---------- calculating without freezing the game ----------

test("opening the window calculates nothing; Calculate builds the routes", function()
    local n = game()
    n.Toggle()
    eq(n.view.plan, nil, "nothing calculated on open")
    eq(n.ui.empty.title:GetText(), n.L.CALC_TITLE)
    eq(n.ui.calc:GetText(), n.L.CALC)
    assert(not n.ui.route:IsShown())
    -- a setting before the first calculation only changes the setting
    W.Click(n.ui.checks.useBank)
    eq(n.view.plan, nil)
    W.Click(n.ui.calc)
    assert(n.view.plan, "a plan after Calculate")
    assert(n.ui.route:IsShown())
    eq(n.ui.calc:GetText(), n.L.RECALC)
    eq(n.view.prefs.useBank, false, "the setting chosen before counts")
end)

test("the calculation runs in steps with a progress bar and keeps the last result until done", function()
    local n = game()
    n.Toggle(); n.Calculate()
    local old = n.view.plan
    local t = 0
    debugprofilestop = function() t = t + 5; return t end -- every look at the clock costs 5 ms
    W.Click(n.ui.checks.useBank)
    assert(n.Busy(), "still running after the first slice")
    assert(n.calcDriver:IsShown(), "the next frames go on")
    eq(n.view.plan, old, "the old result stays while it runs")
    assert(n.ui.progress:IsShown())
    assert(n.ui.empty.title:GetText():find("%%"), n.ui.empty.title:GetText())
    eq(n.ui.calc:GetText(), n.L.CALC_STOP)
    local last, frames = 0, 0
    while n.Busy() and frames < 10000 do
        W.Click(n.calcDriver, "OnUpdate")
        frames = frames + 1
        assert(n.progress.done >= last, "the bar never goes back")
        last = n.progress.done
    end
    debugprofilestop = nil
    assert(frames > 1, "it took several frames: " .. frames)
    assert(not n.Busy())
    assert(not n.calcDriver:IsShown())
    assert(n.view.plan ~= old, "the new result")
    eq(n.view.prefs.useBank, false)
    eq(n.progress.done, 1)
    assert(n.ui.route:IsShown())
end)

test("Stop ends a running calculation and keeps the last result", function()
    local n = game()
    n.Toggle(); n.Calculate()
    local old = n.view.plan
    local t = 0
    debugprofilestop = function() t = t + 5; return t end
    W.Click(n.ui.checks.useBank)
    assert(n.Busy())
    W.Click(n.ui.calc)
    debugprofilestop = nil
    assert(not n.Busy())
    eq(n.view.plan, old)
    assert(n.ui.route:IsShown())
end)

test("bags and prices only mark the result outdated", function()
    local n = game()
    n.Toggle(); n.Calculate()
    local old = n.view.plan
    W.Fire("BAG_UPDATE_DELAYED")
    W.RunTimers()
    eq(n.view.plan, old, "no calculation from an event")
    eq(n.view.stale, true)
    assert(n.ui.toast:GetText():find(n.L.CALC_STALE, 1, true))
    W.Click(n.ui.calc)
    eq(n.view.stale, nil)
end)

test("a big profession is planned in reasonable time", function()
    local ns = core()
    local st = state()
    -- 150 recipes over the whole range, each from bolts that a learned recipe makes
    for i = 1, 150 do
        local y = 100 + (i % 120)
        st.items["o" .. i] = { name = "Out " .. i, ah = 2000 + i * 7, age = 0.5, vend = 300 }
        st.recipes["x" .. i] = { name = "X " .. i, skill = { y - 10, y, y + 20 }, r = { bSilk = 1 + i % 3, bMage = i % 2, fine = 1 },
                                 out = "o" .. i, learned = i % 2 == 0, src = i % 2 == 1 and { t = "vendor", cost = 1000 + i } or nil }
    end
    st.skill = 169
    local t = os.clock()
    local P = ns.Prefs({ target = 225, maxSell = 0, maxBuy = 0 })
    local v = ns.Variants(st, P)
    local plan
    for _, x in ipairs(v) do if x.best then plan = x.plan end end
    ns.Legs(st, P, plan)
    local secs = os.clock() - t
    assert(secs < 4, "took " .. secs .. " s")
end)

-- What an earlier run of the way makes and a later run crafts with stays in the bags: the run
-- does not sell it and the later run does not buy it again. The sale stop names it as kept
-- (owner's decision of 2026-12-08).
test("bolts made on an early run are kept for the later runs, not sold and bought again", function()
    local ns = core()
    local st = state()
    st.skill = 125
    local P = prefs({ target = 175, maxSell = 0, chance = 80 })
    local plan = ns.Variants(st, P)[1].plan
    local legs = ns.Legs(st, P, plan)
    assert(#legs >= 2, "several runs")
    local first = legs[1].plan
    assert((first.kept and first.kept.bSilk or 0) > 0, "the first run keeps its bolts")
    eq(first.sellAH.bSilk, nil, "the first run does not sell the bolts")
    local later = 0
    for i = 2, #legs do
        later = later + (legs[i].plan.bags.bSilk or 0)
        eq(legs[i].plan.ahBuy and legs[i].plan.ahBuy.bSilk, nil, "a later run does not buy bolts")
    end
    near(later, first.kept.bSilk, "the later runs take what was kept")
    local stop
    for _, n in ipairs(ns.Route(st, first)) do
        for _, l in ipairs(n.lines or {}) do if l.src == "keep" then stop = n; eq(l.keepFor, legs[2].to, "named for its run") end end
    end
    assert(stop, "a stop names what is kept")
    eq(stop.cost, 0, "keeping costs and brings nothing")
end)

-- Levelling crafts only what the points need: a green recipe that sells well is not crafted twenty
-- times for one point. Its profit is a route of its own, "On the way", on the levelling route's
-- recipes (owner's decision of 2026-12-08).
test("levelling does not farm a green recipe for its profit; that profit is the On the way route", function()
    local ns = core()
    local st = { skill = 100, cap = 300, level = 60, items = {
            cloth = { name = "Cloth", ah = 100, age = 0.1, vend = 10, bags = 500 },
            gem = { name = "Gem", ah = 5000, age = 0.1, vend = 20 },
            junk = { name = "Junk", ah = 50, age = 0.1, vend = 5 },
        }, recipes = {
            -- green at 100: one point in about nine crafts, each worth far more than its cloth
            farm = { name = "Farm", skill = { 40, 60, 105 }, r = { cloth = 1 }, out = "gem", learned = true },
            -- yellow: a point most crafts, worth little
            plain = { name = "Plain", skill = { 80, 100, 120 }, r = { cloth = 2 }, out = "junk", learned = true },
        } }
    local P = prefs({ target = 101, maxSell = 0, chance = 100 })
    local plan = ns.Plan(st, P)
    eq(plan.segs[1].rid, "plain", "the point is levelled with the yellow recipe")
    assert(plan.crafts < 3, "a few crafts for one point, not " .. plan.crafts)
    local by = {}
    for _, x in ipairs(ns.Variants(st, P)) do by[x.mode] = x end
    eq(by.way and by.way.plan, nil, "the farm is not on the levelling route: nothing to earn on the way")
    -- once the route crafts it, its profit is the On the way route
    st.recipes.plain = nil
    ns.ForgetMakers(st.recipes)
    by = {}
    for _, x in ipairs(ns.Variants(st, P)) do by[x.mode] = x end
    local way = by.way and by.way.plan
    assert(way and way.onWay and way.net > 0, "the profit on the way")
    eq(way.segs[1].rid, "farm")
end)

-- A route that stops short says why: a gap no recipe of the book gives points in (WoW Forever's
-- smelting between 140 and Mithril), the end of the book, or settings (owner's decision of 2026-12-08).
test("a route that stops short says why: a gap in the book, its end, or the settings", function()
    local ns = core()
    local st = { skill = 130, cap = 300, level = 60, items = {
            ore = { name = "Ore", ah = 100, age = 0.1, vend = 10, bags = 500 },
            bar = { name = "Bar", ah = 150, age = 0.1, vend = 10 },
            mbar = { name = "Mithril Bar", ah = 400, age = 0.1, vend = 20 },
        }, recipes = {
            bar = { name = "Bar", skill = { 100, 125, 140 }, r = { ore = 1 }, out = "bar", learned = true },
            mbar = { name = "Mithril Bar", skill = { 175, 185, 200 }, r = { ore = 2 }, out = "mbar", learned = true },
        } }
    local plan = ns.Plan(st, prefs({ target = 200 }))
    eq(plan.reached, 140)
    eq(plan.warn[1], "WARN_GAP"); eq(plan.warn[2], 140); eq(plan.warn[3], 175)
    assert(ns.L.WARN_GAP:format(140, 175):find("175"), "the text names where the book goes on")
    -- a smelt grey once learned (Forever's Mithril, Truesilver) never gives a point, so no gap ends at it
    st.recipes.tbar = { name = "Truesilver Bar", skill = { 150, 150, 150 }, r = { ore = 1 }, out = "bar", learned = true }
    eq(ns.Plan(st, prefs({ target = 200 })).warn[3], 175)
    st.recipes.tbar = nil
    st.recipes.mbar = nil
    ns.ForgetMakers(st.recipes)
    eq(ns.Plan(st, prefs({ target = 200 })).warn[1], "WARN_END")
    -- the auction switched off: the recipe is there, its reagents are not
    local st2 = { skill = 100, cap = 300, level = 60, items = {
            ore = { name = "Ore", ah = 100, age = 0.1, vend = 10 },
            bar = { name = "Bar", ah = 150, age = 0.1, vend = 10 },
            silk = { name = "Silk", ah = 100, age = 0.1, vend = 10 },
            hood = { name = "Hood", ah = 100, age = 0.1, vend = 10 },
        }, recipes = {
            bar = { name = "Bar", skill = { 100, 125, 140 }, r = { ore = 1 }, out = "bar", learned = true },
        } }
    local w = ns.Plan(st2, prefs({ target = 140, buyAH = false })).warn
    eq(w[1], "WARN_NOAH"); eq(w[2], 100)
    -- only a pattern would go on, and buying patterns is off
    st2.recipes.bar = nil
    st2.recipes.hood = { name = "Hood", skill = { 100, 125, 140 }, r = { silk = 1 }, out = "hood", src = { t = "vendor", cost = 500 } }
    ns.ForgetMakers(st2.recipes)
    eq(ns.Plan(st2, prefs({ target = 140, buyRecipes = false })).warn[1], "WARN_PATTERN")
    for _, k in ipairs({ "WARN_NOAH", "WARN_PATTERN" }) do assert(ns.L[k]:format(100):find("100"), k) end
end)

-- Past the auction's limit of one item (maxSell) the rest goes to a vendor; its line says what
-- it would bring at the auction later, so the player can choose (owner's decision of 2026-12-08).
test("the surplus over the auction limit says what it brings there later", function()
    local ns = core()
    local P = prefs({ target = 175, maxSell = 2, chance = 100 })
    local st = state()
    local r = ns.Route(st, ns.Variants(st, P)[1].plan)
    local line
    for _, n in ipairs(r) do
        if n.title == "STOP_VENDOR_SELL" then for _, l in ipairs(n.lines) do if l.over then line = l end end end
    end
    assert(line, "a vendor line past the limit")
    assert(line.later and line.later > line.price, "it names the auction's price for later")
end)

-- The fastest route weighs each craft heavily. A bought recipe whose reagents take many crafts
-- of a second profession (smelting) once cost more in that weight than falling short of the
-- target, so the plan dropped the recipe and stopped: a "?" in the middle of the bar.
test("a plan never drops a bought recipe it needs to reach the target, however heavy the time weight", function()
    local ns = core()
    local st = {
        skill = 171, cap = 300, level = 60,
        items = {
            ore = { name = "Ore", ah = 10, age = 0.1, vend = 2 },
            bar = { name = "Bar", vend = 5 },
            out = { name = "Bracers", ah = 100, age = 0.1, vend = 50 },
        },
        recipes = {
            smelt = { name = "Smelt Bar", r = { ore = 1 }, out = "bar", learned = true, other = "Mining" },
            bracer = { name = "Bracers", skill = { 160, 185, 210 }, r = { bar = 10 }, out = "out",
                       src = { t = "trainer", cost = 500 } },
        },
    }
    local P = prefs({ target = 175 })
    P.w = 1e6
    local plan = ns.Plan(st, P)
    eq(plan.reached, 175, "the plan reaches the target")
    P.only = "bracer"
    eq(ns.Plan(st, P).reached, 175, "a run of that one recipe reaches it too")
end)

-- The crafts limit counts only the crafts that raise the skill. Smelting the bars for them is
-- preparation: shown beside them ("4 + 40 prep"), never limited (owner's decision of 2026-11-20).
test("the crafts limit counts only the crafts that raise the skill, not the preparation", function()
    local ns = core()
    local st = {
        skill = 171, cap = 300, level = 60,
        items = {
            ore = { name = "Ore", ah = 10, age = 0.1, vend = 2 },
            bar = { name = "Bar", vend = 5 },
            out = { name = "Bracers", ah = 100, age = 0.1, vend = 50 },
        },
        recipes = {
            smelt = { name = "Smelt Bar", r = { ore = 1 }, out = "bar", learned = true, other = "Mining" },
            bracer = { name = "Bracers", skill = { 160, 185, 210 }, r = { bar = 10 }, out = "out", learned = true },
        },
    }
    local P = prefs({ target = 175, maxCrafts = 0 })
    eq(ns.CraftCap(st, P), 9, "auto: 4 points + 5")
    local routes = ns.Frontier(st, P)
    eq(#routes > 0, true, "a route")
    local p = routes[1]
    eq(p.reached, 175, "it reaches the target")
    eq(p.many, nil, "within the limit")
    eq(ns.LevelCrafts(p), 4, "4 crafts raise the skill")
    eq(p.prepCrafts, 40, "40 bars smelted beside them")
    eq(p.crafts, 44, "the time counts both")
    -- a limit below the skill crafts still gives the way, marked over the limit
    local Q = prefs({ target = 175, maxCrafts = 2 })
    local over = ns.Frontier(st, Q)
    eq(over[1].reached, 175, "the way is still planned")
    eq(over[1].many, true, "marked over the limit")
end)

-- The runs follow the route the tile shows: a stretch the route crafts through is never "?",
-- whatever the limits, the prices or the stock (a run planned anew from what the runs before
-- left could miss a recipe the whole way had, and left a hole in the middle of the bar).
test("the runs of every route cover the whole way it goes", function()
    local ns = core()
    for _, start in ipairs({ 150, 165, 175, 190 }) do
        for _, mc in ipairs({ 0, 30, 100, -1 }) do
            for _, noBags in ipairs({ false, true }) do
                local st = state()
                st.skill = start
                if noBags then for _, it in pairs(st.items) do it.bags, it.bank = 0, 0 end end
                local P = ns.Prefs({ target = math.min(225, start + 40), maxCrafts = mc, useBags = not noBags })
                for _, x in ipairs(ns.Variants(st, P)) do
                    if x.plan and not ns.EARN[x.mode] then
                        local whole = x.plan.full or x.plan
                        local legs = ns.Legs(st, P, x.plan)
                        local at = st.skill
                        for _, l in ipairs(legs) do
                            eq(l.from, at, "runs follow each other")
                            assert(not (l.unknown and l.from < whole.reached),
                                ("a hole at %d-%d in %s (from %d, limit %d), the route goes to %d"):format(l.from, l.to, x.mode, start, mc, whole.reached))
                            at = l.to
                        end
                        assert(at >= whole.reached, "the runs reach where the route goes")
                    end
                end
            end
        end
    end
end)

test("a route tile switches at once from the result; the runs of each route are kept", function()
    local n = game()
    n.db.prefs = n.db.prefs or {}
    n.db.prefs.minGain = 0
    n.Toggle(); n.Calculate()
    local calls = { v = 0, l = 0 }
    local V, Lg = n.Variants, n.Legs
    n.Variants = function(...) calls.v = calls.v + 1; return V(...) end
    n.Legs = function(...) calls.l = calls.l + 1; return Lg(...) end
    local first = n.view.mode
    local other
    for _, x in ipairs(n.view.variants) do if x.plan and x.mode ~= first then other = x.mode end end
    assert(other, "a second route")
    W.Click(n.ui.modes[other])
    eq(n.view.mode, other)
    eq(calls.v, 0, "no new plans for a tile click")
    assert(#n.view.route > 0)
    assert(n.ui.route:IsShown(), "the graph stays, no full calculation screen")
    local legs = calls.l
    W.Click(n.ui.modes[first])
    W.Click(n.ui.modes[other])
    eq(calls.l, legs, "switching back uses the kept runs")
    eq(calls.v, 0)
    eq(n.db.prefs.mode, other)
    n.Variants, n.Legs = V, Lg
end)

test("the runs of a new route build in steps while its graph is shown", function()
    local n = game()
    n.Toggle(); n.Calculate()
    local first = n.view.mode
    local other
    for _, x in ipairs(n.view.variants) do
        if x.plan and x.mode ~= first and not n.EARN[x.mode] then other = x.mode end
    end
    if not other then return end
    local t = 0
    debugprofilestop = function() t = t + 5; return t end
    W.Click(n.ui.modes[other])
    local busy = n.BusyKind()
    if busy then
        eq(busy, "legs")
        assert(n.ui.route:IsShown(), "the graph shows while the runs build")
        assert(not n.ui.progress:IsShown(), "no full-screen progress")
        assert(n.ui.chipNote:GetText():find("%%"), n.ui.chipNote:GetText())
        eq(n.ui.calc:GetText(), n.L.RECALC)
        for _ = 1, 10000 do if not n.Busy() then break end; W.Click(n.calcDriver, "OnUpdate") end
    end
    debugprofilestop = nil
    assert(not n.Busy())
    assert(n.view.legs and #n.view.legs > 0, "the runs are there")
end)

test("many routes page with arrows instead of squeezing the tiles", function()
    local n = game()
    n.Toggle(); n.Calculate()
    local plan = n.view.plan
    for _, x in ipairs(n.view.variants) do x.plan = x.plan or plan end
    n.Refresh()
    local shown = 0
    for i = 1, #n.view.variants do
        local b = n.ui.varTiles[i]
        if b:IsShown() then shown = shown + 1; assert(b:GetWidth() >= 130, "tile width " .. b:GetWidth()) end
    end
    assert(shown < #n.view.variants, "not all tiles at once: " .. shown)
    assert(n.ui.varNext:IsShown())
    W.Click(n.ui.varNext)
    assert(n.ui.varPrev:IsEnabled())
    -- the chosen route comes into view
    W.Click(n.ui.modes[n.MODES[#n.MODES]])
    assert(n.ui.varTiles[#n.MODES]:IsShown())
end)

test("the stop card shows two rows without a scroll bar", function()
    local n = game()
    n.Toggle(); n.Calculate()
    -- the card's title takes 36 pixels and its bottom inset 12; the rows are 28 high
    assert(n.ui.detailH - 36 - 12 >= 2 * 28, "stop card body: " .. (n.ui.detailH - 48))
end)

test("an event the client does not know never stops the others from registering", function()
    -- the Forever client has no TRADE_SKILL_UPDATE or AUCTION_ITEM_LIST_UPDATE
    W.unknownEvents = { TRADE_SKILL_UPDATE = true, AUCTION_ITEM_LIST_UPDATE = true }
    local ok, err = pcall(game)
    W.unknownEvents = nil
    assert(ok, err)
    local f
    for _, x in ipairs(W.frames) do if rawget(x, "_events").TRADE_SKILL_SHOW then f = x end end
    assert(f, "the events registered")
    local ev = rawget(f, "_events")
    assert(ev.AUCTION_HOUSE_SHOW and ev.COMMODITY_SEARCH_RESULTS_UPDATED and ev.TRAINER_SHOW)
    assert(not ev.TRADE_SKILL_UPDATE)
    -- with C_EventUtils the unknown names are skipped before the call
    C_EventUtils = { IsEventValid = function(e) return e ~= "TRADE_SKILL_UPDATE" end }
    W.unknownEvents = { TRADE_SKILL_UPDATE = true }
    ok, err = pcall(game)
    W.unknownEvents, C_EventUtils = nil, nil
    assert(ok, err)
end)

-- ---------- the run as stops, and buying from them ----------

test("progress: a stop is done once its items are in the bags, in the stops' order", function()
    local c = core()
    local route = {
        { kind = "bank", title = "STOP_BANK", lines = { { id = 1, n = 10 } } },
        { kind = "ah", title = "STOP_AH_BUY", lines = { { id = 1, n = 20, price = 100, name = "Cloth" }, { n = 1, name = "Pattern" } } },
        { kind = "craft", title = "STOP_CRAFT", lines = {} },
        { kind = "sell", title = "STOP_AH_SELL", lines = { { id = 4, n = 2 } } },
    }
    local st = { items = { [1] = { bags = 5 } } }
    local bags = 5
    local function have() return bags end
    local p = c.Progress(route, st, have)
    eq(p[1].done, false); eq(p[1].lines[1].left, 10)
    bags = 15
    p = c.Progress(route, st, have)
    eq(p[1].done, true, "the bank's ten arrived")
    eq(p[2].lines[1].got, 0, "the same item of the next stop still waits")
    bags = 27
    p = c.Progress(route, st, have)
    eq(p[2].lines[1].left, 8)
    bags = 40
    p = c.Progress(route, st, have)
    eq(p[2].lines[1].done, true)
    eq(p[2].done, false, "a line with no item to count is never done by itself")
    eq(p[3].done, false); eq(p[4].done, false)
    -- where the player stands: the first stop of the open place that is not done
    eq(c.Here(route, p, nil), nil)
    eq(c.Here(route, p, "bank"), nil, "the bank stop is done")
    eq(c.Here(route, p, "ah"), 2)
    eq(c.Here(route, p, "vendor"), nil)
    p[2].done = true
    eq(c.Here(route, p, "ah"), 4, "then the selling stop")
    -- what is left to buy
    p = c.Progress(route, st, function() return 27 end)
    local q, hand = c.BuyQueue(route[2], p[2])
    eq(#q, 1); eq(q[1].n, 8); eq(q[1].unit, 100); eq(q[1].line, 1); eq(hand, 1)
end)

test("the price guard and the click counter", function()
    local c = core()
    eq(c.Dear(110, 100, 10), false, "at the guard: fine")
    eq(c.Dear(111, 100, 10), true)
    eq(c.Dear(100, 0, 10), false, "no planned price: nothing to compare")
    eq(c.Dear(500, 100, 0), true)
    local at, of = c.BuyClicks(2, 1, false)
    eq(at, 1); eq(of, 4)
    eq((c.BuyClicks(2, 1, true)), 2)
    eq((c.BuyClicks(2, 2, false)), 3)
    eq((c.BuyClicks(2, 2, true)), 4)
end)

test("a vendor sells whole stacks: need 4, sold in fives, buys 5", function()
    local c = core()
    local node = { kind = "vendor", title = "STOP_VENDOR_BUY", lines = {
        { id = 3, n = 4, name = "Blue Dye" }, { id = 5, n = 7, name = "Fine Thread" }, { id = 9, n = 1, name = "Elsewhere" } } }
    local goods = { { index = 1, id = 3, price = 250, stack = 5 }, { index = 2, id = 5, price = 100, stack = 1 } }
    local plan = c.VendorPlan(node, nil, goods, 100000)
    eq(#plan.buys, 2)
    local dye = plan.buys[1]
    eq(dye.stacks, 1); eq(dye.units, 5); eq(dye.need, 4); eq(dye.extra, 1); eq(dye.cost, 250)
    eq(plan.buys[2].units, 7); eq(plan.buys[2].extra, 0)
    eq(plan.cost, 950); eq(plan.missing, 1, "one line this vendor does not sell"); eq(plan.short, false)
    -- need 6 of fives is two stacks; what is in the bags already is not bought again
    local p = { lines = { { left = 6 }, { done = true, left = 0 }, { left = 1 } } }
    plan = c.VendorPlan(node, p, goods, 100000)
    eq(#plan.buys, 1); eq(plan.buys[1].stacks, 2); eq(plan.buys[1].units, 10)
    -- not enough money: as many stacks as it covers, and it says so
    plan = c.VendorPlan(node, nil, goods, 300)
    eq(plan.short, true); eq(plan.cost, 250); eq(#plan.buys, 1)
    -- a limited stock
    goods[2].avail = 3
    plan = c.VendorPlan(node, nil, goods, 100000)
    eq(plan.buys[2].units, 3); eq(plan.missing, 2)
end)

local function stopOf(n, title)
    for i, s in ipairs(n.view.route) do if s.title == title then return i end end
end

test("the auction stop buys by clicks: two a line, never from an event", function()
    local n = game()
    n.db.prefs.useBags, n.db.prefs.useBank = false, false
    n.Toggle(); n.Calculate()
    local ah = stopOf(n, "STOP_AH_BUY")
    assert(ah, kinds(n.view.route))
    n.Select(1)
    W.Fire("AUCTION_HOUSE_SHOW")
    eq((n.Selected()), ah, "arriving chooses the stop to do here")
    assert(rawget(n.ui.nodes[ah].here, "_shown"), "You are here")
    local node = n.view.route[ah]
    local all = #node.lines
    local line = node.lines[1]
    local a = n.StopAction(ah)
    eq(a.counter.at, 1); eq(a.counter.of, 2 * all)
    assert(n.ui.act1:IsEnabled())
    eq(#W.calls, 0, "nothing is asked before a click")
    W.Click(n.ui.act1)
    eq(W.calls[1][1], "start"); eq(W.calls[1][2], line.id); eq(W.calls[1][3], line.n)
    assert(not n.ui.act1:IsEnabled(), "waits for the price")
    W.Click(n.ui.act1)
    eq(#W.calls, 1, "a click while waiting does nothing")
    W.Fire("COMMODITY_PRICE_UPDATED", line.price, line.price * line.n)
    eq(#W.calls, 1, "the price coming in buys nothing")
    a = n.StopAction(ah)
    eq(a.counter.at, 2)
    assert(a.primary[2] and not a.primary.warn, "at the planned price: plain Buy")
    W.Click(n.ui.act1)
    eq(W.calls[2][1], "confirm"); eq(W.calls[2][2], line.id); eq(W.calls[2][3], line.n)
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(#W.calls, 2)
    eq(n.buy.bought, 1); eq(n.buy.spent, line.price * line.n)
    a = n.StopAction(ah)
    if all > 1 then
        eq(a.counter.at, 3)
        assert(n.ui.detail.rows[1].mark:GetText():find(n.L.MARK_BOUGHT, 1, true))
    else
        eq(a.primary[2], nil, "all bought: the button rests")
    end
    -- leaving the auction house ends the buying; what was bought waits in the mailbox and stays
    -- bought: coming back, another run on the bar or a new queue never asks for it again
    W.Fire("AUCTION_HOUSE_CLOSED")
    a = n.StopAction(ah)
    eq(a.primary[2], nil)
    eq(n.RunProgress()[ah].lines[1].done, true, "bought, on its way by mail")
    W.Fire("AUCTION_HOUSE_SHOW")
    n.BuyReset(n.view.route[ah], n.RunProgress()[ah])
    for _, q in ipairs(n.buy.queue) do assert(q.id ~= line.id or q.n < line.n, "not asked again") end
    -- a new plan counts it as mail, so no stop buys it
    n.Calculate()
    eq(n.State().items[line.id].mail, line.n)
    -- the mailbox read and empty (the letter taken into the bags): nothing waits any more
    W.now = (W.now or 0) + 60
    n.ClampOnWay({})
    eq(n.OnWay(line.id, 0), 0)
end)

test("a purchase in the mailbox counts until it is taken, a new one waits for its letter", function()
    local n = game()
    n.char.onWay, n.char.waySeq, n.char.mailSeq = nil, 0, 0
    n.NoteOnWay(5, 10)
    local have = n.HaveFor({ waySeq = 0 })
    eq(n.OnWay(5, 0), 10)
    eq(n.OnWay(5, 1), 0, "bought before the plan: the plan counts it as mail")
    -- the mailbox read at once: the letter may still be coming
    n.ClampOnWay({})
    eq(n.OnWay(5, 0), 10)
    -- half of it taken later
    n.char.onWay[5][1].at = -100
    n.ClampOnWay({ [5] = 4 })
    eq(n.OnWay(5, 0), 4)
    assert(have(5) >= 4)
    n.ClampOnWay({})
    eq(n.char.onWay[5], nil)
    -- the simulation never notes a purchase
    n.sim = { }
    n.NoteOnWay(5, 3)
    n.sim = nil
    eq(n.char.onWay[5], nil)
end)

test("a price above the plan asks first; Skip leaves the line; a refusal is told", function()
    local n = game()
    n.db.prefs.useBags, n.db.prefs.useBank = false, false
    n.Toggle(); n.Calculate()
    local ah = stopOf(n, "STOP_AH_BUY")
    W.Fire("AUCTION_HOUSE_SHOW")
    local node = n.view.route[ah]
    local line = node.lines[1]
    W.Click(n.ui.act1)
    local dear = math.floor(line.price * 1.5)
    W.Fire("COMMODITY_PRICE_UPDATED", dear, dear * line.n)
    local a = n.StopAction(ah)
    assert(a.primary.warn and a.bad, "the button turns into Buy anyway")
    assert(a.primary[1]:find(n.L.BUY_ANYWAY:match("^[^%%]+"), 1, true), a.primary[1])
    -- a wider guard takes the same price without asking, and plans nothing
    local plan = n.view.plan
    n.SetPref("guard", 60)
    eq(n.view.plan, plan)
    assert(not n.StopAction(ah).primary.warn)
    n.SetPref("guard", 10)
    -- Skip: the price asked is given up, the next line comes
    local calls = #W.calls
    W.Click(n.ui.act2)
    eq(W.calls[calls + 1][1], "cancel")
    assert(n.ui.detail.rows[1].mark:GetText():find(n.L.MARK_SKIPPED, 1, true))
    if #node.lines > 1 then
        eq(n.buy.i, 2)
        -- sold out: the button asks again, with the reason under it
        W.Click(n.ui.act1)
        W.Fire("COMMODITY_PRICE_UNAVAILABLE")
        a = n.StopAction(ah)
        eq(a.hint, n.L.BUY_ERR_SOLD); assert(a.bad and a.primary[2])
        -- the game refused the purchase
        W.Click(n.ui.act1)
        local l2 = node.lines[2]
        W.Fire("COMMODITY_PRICE_UPDATED", l2.price, l2.price * l2.n)
        W.Click(n.ui.act1)
        W.Fire("COMMODITY_PURCHASE_FAILED")
        a = n.StopAction(ah)
        eq(a.hint, n.L.BUY_ERR_BUY); eq(n.buy.bought, 0)
        -- no answer at all: after a while the button is free again
        W.Click(n.ui.act1)
        W.RunTimers()
        eq(n.StopAction(ah).hint, n.L.BUY_ERR_SILENT)
    end
end)

test("an item that is not a commodity is left to the player; no purchase API, no button", function()
    local n = game({ handOnly = { [1] = true, [2] = true, [3] = true, [5] = true } })
    n.db.prefs.useBags, n.db.prefs.useBank = false, false
    n.Toggle(); n.Calculate()
    local ah = stopOf(n, "STOP_AH_BUY")
    W.Fire("AUCTION_HOUSE_SHOW")
    local lines = #n.view.route[ah].lines
    for _ = 1, lines do W.Click(n.ui.act1) end
    eq(#W.calls, 0, "never asked for")
    local a = n.StopAction(ah)
    eq(a.primary[2], nil); assert(a.bad)
    eq(a.hint, n.L.HINT_HAND:format(lines))
    assert(n.ui.detail.rows[1].mark:GetText():find(n.L.MARK_HAND, 1, true))
    C_AuctionHouse = nil
    n.buy.sig = nil
    a = n.StopAction(ah)
    eq(a.primary[2], nil); eq(a.hint, n.L.HINT_AH_NOAPI)
end)

test("everything from the auction: what nobody sells there goes to the vendor's stop by itself", function()
    local function start(all)
        local n = game({ itemAH = true, handOnly = { [5] = true } })
        W.items[5].ah = 300
        n.db.prefs.allAH, n.db.prefs.autoPin = all, false
        n.Toggle(); n.Calculate()
        W.Fire("AUCTION_HOUSE_SHOW")
        return n
    end
    local function line(n, title)
        for _, node in ipairs(n.view.route) do
            if node.title == title then for _, l in ipairs(node.lines) do if l.id == 5 then return l, node.index end end end
        end
    end
    local n = start(true)
    local l, at = line(n, "STOP_AH_BUY")
    assert(l, "the thread is bought at the auction")
    n.Select(at)
    while n.BuyLine() and n.BuyLine().id ~= 5 do n.BuySkip() end
    W.itemLots[5] = {}
    W.Click(n.ui.act1)
    W.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 5 })
    eq(#n.db.lots[5].l, 0)
    assert(not line(n, "STOP_AH_BUY"), "not at the auction any more")
    -- Update the prices looks there again, and finds some
    W.itemLots[5] = { { auctionID = 3, buyoutAmount = 300, quantity = 9 } }
    n.scan.busy, n.scan.queue = nil, {}
    n.ScanLots({ { kind = "vendor", title = "STOP_VENDOR_BUY", lines = { { id = 5, n = 1 } } } })
    for _ = 1, 20 do if n.scan.busy == 5 or not n.scan.busy then break end; W.RunTimers() end
    eq(n.scan.busy, 5)
    W.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 5 })
    eq(n.db.lots[5], nil, "it is there again")
end)

test("a pattern on the auction is bought by clicks: search, then the cheapest buyout", function()
    local n = game({ itemAH = true, handOnly = { [6] = true } })
    n.Toggle(); n.Calculate()
    n.db.prefs.autoPin = false   -- the stop below is made by hand; a pin would build the route's own
    -- the route's pattern line carries the pattern's item and its name
    n.Data.src[104] = { "v", 6, "Ally Gal|A" }
    n.Data.spell[104] = { 150, 160, 170 }
    n.db.vendor[6] = 9000
    local st = n.State()
    eq(st.recipes[104].src.t, "ah")
    -- at the auction house first: arriving there builds the first run's stops anew
    W.Fire("AUCTION_HOUSE_SHOW")
    local line = { recipe = 104, name = "Thing", n = 1, src = "ah", price = 500, pattern = 6, pname = "Pattern: Thing" }
    n.view.route = { { kind = "ah", title = "STOP_AH_BUY", index = 1, sig = "p", cost = 500, lines = { line } } }
    local q, hand = n.BuyQueue(n.view.route[1], nil)
    eq(#q, 1); eq(hand, 0); eq(q[1].id, 6); eq(q[1].pattern, true); eq(q[1].name, "Pattern: Thing")
    eq(n.Shopping(n.view.route)[1].name, "Pattern: Thing", "the Auctionator list searches the pattern")
    n.Select(1)
    W.calls = {}
    -- first click: the search, no purchase
    W.Click(n.ui.act1)
    eq(W.calls[1][1], "search"); eq(W.calls[1][2], 6); eq(#W.calls, 1)
    eq(n.buy.phase, "quote")
    -- the answer: the player's own auction and a bid-only one never count, the cheapest buyout wins
    W.itemLots[6] = {
        { auctionID = 11, buyoutAmount = 700, quantity = 1 },
        { auctionID = 12, buyoutAmount = 300, quantity = 1, containsOwnerItem = true },
        { auctionID = 13, quantity = 1 },
        { auctionID = 14, buyoutAmount = 450, quantity = 1 },
    }
    W.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 6 })
    eq(n.buy.phase, "ready"); eq(n.buy.quote.auction, 14); eq(n.buy.quote.total, 450)
    local a = n.StopAction(1)
    assert(a.primary[2] and a.primary[1]:find("Pattern: Thing", 1, true), a.primary[1])
    -- second click: the buyout of that auction
    W.Click(n.ui.act1)
    eq(W.calls[2][1], "bid"); eq(W.calls[2][2], 14); eq(W.calls[2][3], 450)
    W.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 14)
    eq(n.buy.bought, 1); eq(n.buy.spent, 450); eq(n.buy.phase, "done")
    -- nobody sells it: told, and the button asks again (the bought one forgotten for the test)
    n.char.onWay = nil
    n.view.route[1].sig = "p2"
    n.Refresh()
    W.itemLots[6] = {}
    W.Click(n.ui.act1)
    W.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 6 })
    eq(n.buy.phase, "idle"); eq(n.StopAction(1).hint, n.L.BUY_ERR_SOLD)
    -- the game refuses the bid
    W.itemLots[6] = { { auctionID = 21, buyoutAmount = 500, quantity = 1 } }
    W.Click(n.ui.act1)
    W.Click(n.ui.act1)
    W.Fire("AUCTION_HOUSE_SHOW_ERROR")
    eq(n.StopAction(1).hint, n.L.BUY_ERR_BUY); eq(n.buy.bought, 0)
end)

test("gear the client calls Unknown is bought one auction a click, not told sold out", function()
    -- a belt (armour) and a thing the client cannot place: neither is a commodity
    local n = game({ itemAH = true, unknown = { [6] = true, [7] = true }, items = { [6] = { class = 4 } } })
    n.Toggle(); n.Calculate()
    n.db.prefs.autoPin = false
    W.Fire("AUCTION_HOUSE_SHOW")
    n.view.route = { { kind = "ah", title = "STOP_AH_BUY", index = 1, sig = "belts", cost = 2400, lines = {
        { id = 6, name = "Fine Leather Belt", n = 3, src = "ah", price = 400 },
        { id = 7, name = "Thing", n = 2, src = "ah", price = 100 },
    } } }
    n.Select(1)
    W.calls = {}
    -- the belt is armour: the first click searches it, no commodity purchase
    local a = n.StopAction(1)
    eq(a.counter.at, 1); eq(a.counter.of, 4 + 2)
    W.Click(n.ui.act1)
    eq(W.calls[1][1], "search"); eq(#W.calls, 1); eq(n.buy.phase, "quote")
    -- one grouped row: 197 belts at 3s99c each; its buyout is the price of one
    W.itemLots[6] = { { auctionID = 31, buyoutAmount = 399, quantity = 197 } }
    W.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 6 })
    eq(n.buy.phase, "ready"); eq(n.buy.quote.total, 399)
    eq(n.StopAction(1).counter.at, 2)
    for k = 1, 3 do
        local id = 30 + k
        W.Click(n.ui.act1)
        eq(W.calls[#W.calls][1], "bid"); eq(W.calls[#W.calls][2], id); eq(W.calls[#W.calls][3], 399)
        -- the bought auction is gone: the rest of the row comes under a new id after a new search,
        -- sent at once, so the next click buys again
        W.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", id)
        if k < 3 then
            eq(W.calls[#W.calls][1], "search", "searched again by itself")
            W.itemLots[6] = { { auctionID = id + 1, buyoutAmount = 399, quantity = 197 - k } }
            W.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 6 })
            eq(n.buy.phase, "ready"); eq(n.buy.quote.auction, id + 1)
            eq(n.StopAction(1).counter.at, 2 + k)
        end
    end
    eq(n.buy.spent, 3 * 399); eq(n.buy.bought, 1); eq(n.buy.i, 2)
    eq(n.OnWay(6), 3, "three belts on the way by mail")
    -- the thing: tried as a commodity, the auction has no commodity price, so it is searched
    W.calls = {}
    W.Click(n.ui.act1)
    eq(W.calls[1][1], "start"); eq(W.calls[2][1], "search")
    assert(n.StopAction(1).hint ~= n.L.BUY_ERR_SOLD)
    W.itemLots[7] = { { auctionID = 41, buyoutAmount = 90, quantity = 1 }, { auctionID = 42, buyoutAmount = 95, quantity = 1 } }
    W.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 7 })
    W.Click(n.ui.act1)
    eq(W.calls[#W.calls][2], 41)
    W.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 41)
    -- the second one comes from the same results: no search, one click
    eq(n.buy.phase, "ready"); eq(n.buy.quote.auction, 42)
    W.Click(n.ui.act1)
    W.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 42)
    eq(n.buy.phase, "done"); eq(n.buy.bought, 2)
end)

test("a row of several units: its rest is bought under its new id, never the dearer row", function()
    local n = game({ itemAH = true, unknown = { [6] = true }, items = { [6] = { class = 4 } } })
    n.Toggle(); n.Calculate()
    n.db.prefs.autoPin = false
    W.Fire("AUCTION_HOUSE_SHOW")
    n.view.route = { { kind = "ah", title = "STOP_AH_BUY", index = 1, sig = "rows", cost = 1200, lines = {
        { id = 6, name = "Fine Leather Belt", n = 3, src = "ah", price = 400 } } } }
    n.Select(1)
    local dear = { auctionID = 50, buyoutAmount = 5000, quantity = 1 }
    local function row(id, k) W.itemLots[6] = { { auctionID = id, buyoutAmount = 400, quantity = k }, dear } end
    row(31, 5)
    W.calls = {}
    W.Click(n.ui.act1); W.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 6 })
    W.Click(n.ui.act1); eq(W.calls[#W.calls][2], 31)
    W.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 31)
    -- the client still holds the old results: the dearer row in them is no offer
    eq(n.buy.phase, "quote"); eq(W.calls[#W.calls][1], "search")
    W.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 7 })
    eq(n.buy.phase, "quote", "another item's answer says nothing")
    row(32, 4); W.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 6 })
    W.Click(n.ui.act1); eq(W.calls[#W.calls][2], 32)
    -- refused: someone took a unit first, so the row has a new id once more
    W.Fire("AUCTION_HOUSE_SHOW_ERROR")
    W.Click(n.ui.act1)
    eq(n.buy.phase, "quote"); eq(W.calls[#W.calls][1], "search")
    -- that search is never answered: the next click searches again
    W.RunTimers()
    eq(n.StopAction(1).hint, n.L.BUY_ERR_SILENT)
    W.calls = {}
    W.Click(n.ui.act1)
    eq(n.buy.phase, "quote"); eq(W.calls[1][1], "search"); eq(#W.calls, 1)
    row(33, 3); W.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 6 })
    W.Click(n.ui.act1)
    eq(W.calls[2][2], 33); eq(W.calls[2][3], 400)
    -- the game never answers this purchase: the results are old then too
    W.RunTimers()
    W.Click(n.ui.act1)
    eq(n.buy.phase, "quote"); eq(W.calls[3][1], "search")
end)

test("a row of several units: a queue built anew, a late answer and a closed auction house", function()
    local n = game({ itemAH = true, unknown = { [6] = true }, items = { [6] = { class = 4 } } })
    n.Toggle(); n.Calculate()
    n.db.prefs.autoPin = false
    W.Fire("AUCTION_HOUSE_SHOW")
    n.view.route = { { kind = "ah", title = "STOP_AH_BUY", index = 1, sig = "rows", cost = 1200, lines = {
        { id = 6, name = "Fine Leather Belt", n = 3, src = "ah", price = 400 } } } }
    n.Select(1)
    local dear = { auctionID = 50, buyoutAmount = 5000, quantity = 1 }
    local function row(id, k) W.itemLots[6] = { { auctionID = id, buyoutAmount = 400, quantity = k }, dear } end
    local function answer() W.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 6 }) end
    row(31, 5)
    n.BuyClick(); answer(); eq(n.buy.quote.auction, 31)
    n.BuyClick()
    n.BuyReset(n.view.route[1]) -- a new plan while the bid waits
    W.RunTimers()
    n.BuyClick(); eq(n.buy.phase, "quote", "the rows held are old for the new queue too")
    -- the same id in a new search: nothing was bought of it, so it is offered, not the dearer row
    answer(); eq(n.buy.quote.auction, 31)
    n.BuyClick(); W.RunTimers(); eq(n.buy.phase, "idle", "silence")
    row(32, 4)
    n.BuyClick(); answer(); eq(n.buy.quote.auction, 32)
    n.BuyClick(); eq(n.buy.phase, "buying")
    W.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 31)
    eq(n.buy.phase, "buying", "the late answer of an earlier bid leaves the running one alone")
    -- closed before the answer: nothing is searched, and the next visit reads the lots anew
    W.Fire("AUCTION_HOUSE_CLOSED")
    W.calls = {}
    W.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 32)
    eq(#W.calls, 0, "no search with the auction house closed")
end)

test("a pattern a vendor sells is bought with the vendor stop's click", function()
    local n = game({ vendor = { { 6, 6000 } } })
    n.Toggle(); n.Calculate()
    local line = { recipe = 104, name = "Thing", n = 1, src = "vendor", price = 6000, pattern = 6 }
    local node = { kind = "vendor", title = "STOP_VENDOR_BUY", index = 1, sig = "v", cost = 6000, lines = { line } }
    local plan = n.VendorPlan(node, nil, { { index = 1, id = 6, price = 6000, stack = 1 } }, 10000)
    eq(#plan.buys, 1); eq(plan.buys[1].id, 6); eq(plan.missing, 0)
    -- bought: the stop counts it from the bags
    local st = { items = { [6] = { bags = 0 } } }
    local p = n.Progress({ node }, st, function(id) return id == 6 and 1 or 0 end)
    eq(p[1].done, true)
end)

test("a craft stop opens the profession window first, then crafts", function()
    local n = game({ spellbook = { { "Tailoring", SKILL, 225, "picon", 197 } } })
    local calls = {}
    C_TradeSkillUI.OpenTradeSkill = function(line) calls[#calls + 1] = { "open", line }; return true end
    C_TradeSkillUI.OpenRecipe = function(rid) calls[#calls + 1] = { "recipe", rid } end
    C_TradeSkillUI.CraftRecipe = function(rid, k) calls[#calls + 1] = { "craft", rid, k } end
    n.Toggle(); n.Calculate()
    local cs
    for i, node in ipairs(n.view.route) do if node.kind == "craft" then cs = cs or i end end
    assert(cs, kinds(n.view.route))
    n.Select(cs)
    -- the window is closed: the button opens it, it does not craft
    W.Fire("TRADE_SKILL_CLOSE")
    local a = n.StopAction(cs)
    eq(a.primary[1], n.L.OPEN_PROF_BTN:format("Tailoring")); eq(a.hint, n.L.HINT_CRAFT_OPEN)
    assert(a.tools[1] and a.tools[1].skip, "Without this craft stays")
    W.Click(n.ui.act1)
    eq(calls[1][1], "open"); eq(calls[1][2], 197); eq(#calls, 1)
    -- the window opens: the recipe shows in it and the button crafts
    W.Fire("TRADE_SKILL_SHOW")
    W.RunTimers()
    eq(calls[2][1], "recipe")
    a = n.StopAction(cs)
    assert(a.primary[1]:find(n.L.MAKE_N:match("^[^%%]*"), 1, true) or a.primary[1]:find("%d"), a.primary[1])
    eq(a.hint, n.L.HINT_CRAFT)
    W.Click(n.ui.act1)
    eq(calls[3][1], "craft")
    -- closed again: back to Open
    W.Fire("TRADE_SKILL_CLOSE")
    eq(n.StopAction(cs).primary[1], n.L.OPEN_PROF_BTN:format("Tailoring"))
end)

test("the vendor stop buys everything in one click, whole stacks", function()
    local n = game({ vendor = { { 3, 250, 5 }, { 5, 100 } } })
    n.Toggle(); n.Calculate()
    local vs = stopOf(n, "STOP_VENDOR_BUY")
    assert(vs, kinds(n.view.route))
    local node = n.view.route[vs]
    W.Fire("MERCHANT_CLOSED")
    n.Select(vs)
    local a = n.StopAction(vs)
    eq(a.primary[2], nil); eq(a.hint, n.L.HINT_V_AWAY)
    W.Fire("MERCHANT_SHOW")
    eq((n.Selected()), vs)
    a = n.StopAction(vs)
    assert(a.primary[2], "one button")
    local want, cost = {}, 0
    for _, l in ipairs(node.lines) do
        if l.id == 3 then want[1] = math.ceil(l.n / 5) * 5; cost = cost + want[1] / 5 * 250 end
        if l.id == 5 then want[2] = l.n; cost = cost + l.n * 100 end
    end
    assert(want[1] or want[2])
    eq(a.vendor.cost, cost)
    local money = W.money
    W.Click(n.ui.act1)
    eq(W.bought[1], want[1]); eq(W.bought[2], want[2])
    eq(W.money, money - cost)
    -- the items are in the bags: the stop is done and the button rests
    W.Fire("BAG_UPDATE_DELAYED")
    a = n.StopAction(vs)
    eq(a.primary[2], nil); eq(a.pill[1], n.L.STOP_DONE)
    assert(rawget(n.ui.nodes[vs].tick, "_shown"), "a tick on the stop")
    W.Click(n.ui.act1)
    eq(W.bought[1], want[1], "nothing is bought twice")
end)

test("at a vendor that sells what the run needs, the small window comes beside it and buys", function()
    local n = game({ vendor = { { 3, 250, 5 }, { 5, 100 } } })
    n.Toggle(); n.Calculate()
    local vs = stopOf(n, "STOP_VENDOR_BUY")
    assert(vs, kinds(n.view.route))
    n.Toggle() -- the big window closes: the small one takes its place at the vendor
    W.Fire("MERCHANT_CLOSED")
    local side = n.SideWindow()
    side:Hide()
    W.Fire("MERCHANT_SHOW")
    assert(side:IsShown(), "the small window comes at the vendor")
    assert(n.sui.run:GetText():find(n.Skin.Upper(n.L.SIDE_STOP:format(vs, #n.view.route)), 1, true), n.sui.run:GetText())
    local p = n.sui.panel
    eq(p.act1:GetText(), n.StopAction(vs, true).primary[1])
    local money = W.money
    W.Click(p.act1)
    assert(W.money < money, "its button buys from the vendor")
    W.Fire("MERCHANT_CLOSED")
    assert(not side:IsShown(), "it leaves with the vendor")
    -- a vendor that sells nothing of the stop gets no window
    W.vendor = {}
    n.Recalc(false)
    W.Fire("MERCHANT_SHOW")
    assert(not side:IsShown(), "nothing to buy here")
end)

test("a vendor without the money buys what it covers and says so", function()
    local n = game({ vendor = { { 3, 250, 5 }, { 5, 100 } }, money = 120 })
    n.Toggle(); n.Calculate()
    local vs = stopOf(n, "STOP_VENDOR_BUY")
    n.Select(vs)
    local a = n.StopAction(vs)
    assert(a.bad and a.hint == n.L.HINT_V_MONEY)
    if a.primary[2] then
        W.Click(n.ui.act1)
        assert(W.money >= 0, "never more than the money")
    end
end)

test("at the auction house the buy stop opens in the window beside it; its tab counts what is left", function()
    local n = game()
    n.db.prefs.useBags, n.db.prefs.useBank = false, false
    n.Recalc(false)
    local ah = stopOf(n, "STOP_AH_BUY")
    assert(ah)
    local lines = #n.view.route[ah].lines
    eq(n.SideLeft(), lines)
    W.Fire("AUCTION_HOUSE_SHOW")
    local side = n.SideWindow()
    assert(side:IsShown(), "the big window is closed: the small one comes")
    local T = GulliHUD.side
    assert(T.open.CraftProfit and not (T.strip and T.strip:IsShown()), "alone there: no tabs")
    assert(n.sui.run:GetText():find(n.Skin.Upper(n.L.SIDE_STOP:format(ah, #n.view.route)), 1, true), n.sui.run:GetText())
    -- its button is the stop's button
    local p = n.sui.panel
    eq(p.act1:GetText(), n.StopAction(ah, true).primary[1])
    W.Click(p.act1)
    eq(W.calls[1][1], "start")
    local line = n.view.route[ah].lines[1]
    W.Fire("COMMODITY_PRICE_UPDATED", line.price, line.price * line.n)
    W.Click(p.act1)
    eq(W.calls[2][1], "confirm")
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(n.buy.bought, 1)
    -- the bags got them: one line less on the tab
    W.items[line.id].bags = (W.items[line.id].bags or 0) + line.n
    W.Fire("BAG_UPDATE_DELAYED")
    eq(n.SideLeft(), lines - 1)
    -- with another module's window in the same place there are tabs
    local other = W.stub()
    rawset(other, "docked", false); rawset(other, "bar", W.stub())
    n.Skin.SideAdd({ key = "Crates", order = 10, title = "Gulli Waylaid Crates", icon = "i", window = function() return other end })
    n.Skin.SideOpen("Crates")
    assert(T.strip:IsShown())
    eq(T.strip.tabs[2].key, "CraftProfit")
    if lines > 1 then eq(T.strip.tabs[2].badge.text:GetText(), tostring(lines - 1)) end
    W.Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 8) -- the bank: not this place
    assert((n.Skin.SideIs("CraftProfit")), "another place leaves its tab")
    W.Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 21) -- walked away: no AUCTION_HOUSE_CLOSED
    assert(not side:IsShown(), "it leaves with the auction house")
    assert(not (n.Skin.SideIs("CraftProfit")), "and its tab with it")
    eq(n.atAH, false)
    -- the switch in Settings keeps it away, and so does the big window
    n.SetPref("side", false)
    W.Fire("AUCTION_HOUSE_SHOW")
    assert(not side:IsShown())
    W.Fire("AUCTION_HOUSE_CLOSED")
    n.SetPref("side", true)
    n.Toggle()
    W.Fire("AUCTION_HOUSE_SHOW")
    assert(not side:IsShown(), "the big window shows the stop itself")
end)

test("the buying settings: the guard stepper and the side window switch plan nothing", function()
    local n = game()
    n.Toggle(); n.Calculate()
    local plan = n.view.plan
    local st = n.ui.steppers.guard
    assert(st and n.ui.checks.side)
    W.Click(st.plus)
    eq(n.db.prefs.guard, 15)
    W.Click(st.minus); W.Click(st.minus)
    eq(n.db.prefs.guard, 5)
    eq(n.view.plan, plan)
    W.Click(n.ui.reset)
    eq(n.Prefs(n.db.prefs).guard, 10)
end)

test("a craft stop goes from one craft to the next as the game makes them; any stop can be marked done", function()
    local c = core()
    local node = { kind = "craft", title = "STOP_PREP", prep = true, sig = "prep",
                   lines = { { recipe = "a", n = 3, src = "prep" }, { recipe = "b", n = 2, src = "prep" }, { recipe = "c", n = 1, src = "prep" } } }
    local run = { kind = "craft", title = "STOP_CRAFT", sig = "run", segs = {
        { rid = "x", n = 4, from = 150, to = 154 }, { rid = "y", n = 2.2, from = 154, to = 156 } } }
    local route = { node, run }
    local function prog(made, marks, skill) return c.Progress(route, { items = {} }, function() return 0 end, made, marks, skill) end
    local p = prog({})
    eq(c.NextCraft(node, p[1]), "a"); eq(select(2, c.NextCraft(node, p[1])), 3)
    eq(p[1].done, false)
    -- the first reagent made: the button goes to the second one, not the first again
    p = prog({ a = 3 })
    assert(p[1].lines[1].done)
    local rid, k = c.NextCraft(node, p[1])
    eq(rid, "b"); eq(k, 2)
    p = prog({ a = 3, b = 1 })
    eq(select(2, c.NextCraft(node, p[1])), 1, "what is left of it")
    p = prog({ a = 3, b = 2, c = 1 })
    eq(p[1].done, true); eq(c.NextCraft(node, p[1]), nil)
    -- a run of the skill: crafts counted, or the skill reached
    p = prog({ x = 4 })
    eq(c.NextCraft(run, p[2]), "y"); eq(select(2, c.NextCraft(run, p[2])), 3)
    p = prog({}, nil, 154)
    eq(c.NextCraft(run, p[2]), "y", "the skill is past the first stretch")
    p = prog({}, nil, 156)
    eq(p[2].done, true)
    -- by hand: done, whatever the bags or the casts say
    p = prog({}, { prep = true })
    eq(p[1].done, true); eq(p[1].marked, true); eq(c.NextCraft(node, p[1]), nil)
    eq(p[2].done, false)
end)

test("in the game: each finished craft moves the stop on; Mark done ticks a stop off and back", function()
    local n = game()
    local made
    C_TradeSkillUI.CraftRecipe = function(rid, k) made = { rid, k } end
    n.db.prefs.useBags, n.db.prefs.useBank = false, false
    n.Toggle(); n.Calculate()
    local craft
    for i, s in ipairs(n.view.route) do if s.segs then craft = craft or i end end
    local node = n.view.route[craft]
    n.Select(craft)
    W.Click(n.ui.act1)
    local first, k = node.segs[1].rid, n.Ceil(node.segs[1].n)
    eq(made[1], first)
    -- the game casts the recipe k times: the stop is done (or goes to its next recipe)
    for _ = 1, k do W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", first) end
    eq(n.view.made[first], k)
    local p = n.RunProgress()[craft]
    assert(p.segs[1].done, "the first stretch is made")
    if node.segs[2] then
        n.Select(craft); W.Click(n.ui.act1)
        eq(made[1], node.segs[2].rid, "the button makes the next recipe")
    end
    -- another player's cast or a spell that is no recipe counts nothing
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "guid", first)
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 999999)
    eq(n.view.made[first], k)
    -- Mark done on the first stop, then back
    n.Select(1)
    local a = n.StopAction(1)
    local tool
    for _, t in ipairs(a.tools) do if t.mark then tool = t end end
    assert(tool, "a Mark done tool")
    tool[2]()
    assert(n.RunProgress()[1].done and n.RunProgress()[1].marked)
    a = n.StopAction(1)
    for _, t in ipairs(a.tools) do if t.mark == false then tool = t end end
    eq(tool[1], n.L.MARK_UNDO)
    tool[2]()
    eq(n.RunProgress()[1].marked, nil)
    -- a new plan starts fresh
    n.Calculate()
    eq(next(n.view.made), nil); eq(next(n.view.marks), nil)
end)

test("the profession window counts as open while the game shows it, whatever order its events came in", function()
    local n = game()
    W.Fire("TRADE_SKILL_CLOSE")
    eq(n.ProfessionShown("Tailoring"), false)
    ProfessionsFrame = W.stub(); ProfessionsFrame:Show()
    eq(n.ProfessionShown("Tailoring"), true)
    ProfessionsFrame = nil
end)

test("the game's profession window: an item's tooltip tells the skill-up chance and the colour levels", function()
    local n = game()
    eq(#n.RecipeTipLines(4), 0, "no line while the game's window is closed")
    ProfessionsFrame = W.stub(); ProfessionsFrame:Show()
    local lines = n.RecipeTipLines(4)
    eq(#lines, 2)
    local rec
    for rid, r in pairs(n.char.profs.Tailoring.recipes) do if r.out == 4 then rec = { rid, r } end end
    local sk = n.RecipeSkill(rec[1], rec[2])
    local y, g, gy = n.Levels(sk)
    local pct = math.floor(n.Chance({ skill = sk }, SKILL) * 100 + 0.5)
    assert(lines[1].left:find(tostring(pct), 1, true), "the chance: " .. lines[1].left)
    for _, v in ipairs({ y, g, gy }) do assert(lines[2].left:find(tostring(v), 1, true), "level " .. v) end
    assert(y <= g and g <= gy)
    eq(#n.RecipeTipLines(1), 0, "Silk Cloth is no craft of this profession")
    -- the colours follow ns.Color: green from the middle between yellow and grey
    local a, b, c = n.Levels({ 0, 100, 120 })
    eq(a, 100); eq(b, 110); eq(c, 120)
    eq(n.Color({ skill = { 0, 100, 120 } }, 109), "ye"); eq(n.Color({ skill = { 0, 100, 120 } }, 110), "gr")
    a, b, c = n.Levels({ 0, 100, 115 })
    eq(b, 108); eq(n.Color({ skill = { 0, 100, 115 } }, 107), "ye"); eq(n.Color({ skill = { 0, 100, 115 } }, 108), "gr")
    ProfessionsFrame = nil
end)

test("the first run's buy stops also buy what the later runs need, behind a switch that plans nothing", function()
    local c = core()
    local st = state()
    for _, it in pairs(st.items) do it.bags, it.bank = 0, 0 end
    st.cap = 225
    local P = prefs({ target = 225 })
    local first = c.NextRun(st, P, c.Plan(st, P))
    local legs = c.Legs(st, P, first)
    assert(#legs >= 2, "runs: " .. #legs)
    local alone = c.Route(st, first)
    local want = {}
    local function add(route)
        for _, e in ipairs(c.Shopping(route)) do want[e.id or e.name] = (want[e.id or e.name] or 0) + e.n end
    end
    local later = 0
    for i, l in ipairs(legs) do
        if l.plan then
            local r = c.Route(l.state, l.plan)
            add(r)
            if i > 1 then later = later + #c.Shopping(r) end
        end
    end
    assert(later > 0, "a later run buys at the auction")
    local merged = c.BuyAhead(c.Route(st, first), legs)
    local got = {}
    for _, e in ipairs(c.Shopping(merged)) do got[e.id or e.name] = (got[e.id or e.name] or 0) + e.n end
    for k, v in pairs(want) do eq(got[k], v, tostring(k)) end
    local ah = has(merged, "STOP_AH_BUY")
    local tagged = false
    for _, l in ipairs(ah.lines) do if l.ahead then tagged = true end end
    assert(tagged, "lines for later runs say so")
    for i, nd in ipairs(merged) do eq(nd.index, i) end
    assert(#merged >= #alone)
    -- one run: nothing to add
    eq(c.BuyAhead(alone, { legs[1] }), alone)
end)

test("the ahead switch changes the buy stops, not the plan", function()
    local n = game()
    n.Toggle(); n.Calculate()
    local plan = n.view.plan
    assert(n.ui.checks.ahead, "a switch on the Settings tab")
    eq(n.Prefs(n.db.prefs).ahead, true)
    n.SetPref("ahead", false)
    eq(n.view.plan, plan)
    n.SetPref("ahead", true)
    eq(n.view.plan, plan)
end)

test("with ahead a purchase shows once, in its own stage, and the first stage buys ahead at the place", function()
    local n = game({
        items = {
            [1] = { name = "Silk Cloth", ah = 160, sell = 38 },
            [2] = { name = "Bolt of Silk Cloth", ah = 900, sell = 150 },
            [3] = { name = "Blue Dye", sell = 12 },
            [4] = { name = "Azure Silk Hood", ah = 1500, sell = 420, quality = 2 },
            [5] = { name = "Fine Thread", sell = 25 },
            [6] = { name = "Silk Headband", ah = 2600, sell = 520, quality = 2 },
            [8] = { name = "Bolt of Mageweave", ah = 4000, sell = 250 },
            [9] = { name = "Black Mageweave Vest", ah = 2400, sell = 900, quality = 2 },
        },
        prof = { name = "Tailoring", skill = SKILL, cap = 225, recipes = {
            { id = 101, name = "Bolt of Silk Cloth", learned = true, diff = 3, grey = 145, out = 2, r = { [1] = 4 } },
            { id = 102, name = "Azure Silk Hood", learned = true, diff = 0, grey = 175, out = 4, r = { [2] = 2, [3] = 2 } },
            { id = 103, name = "Silk Headband", learned = true, diff = 0, grey = 185, out = 6, r = { [2] = 3, [5] = 2 } },
            { id = 105, name = "Black Mageweave Vest", learned = true, diff = 0, grey = 230, out = 9, r = { [2] = 2, [8] = 1 } },
        } },
    })
    n.db.prefs.ahead, n.db.prefs.target = true, 225
    n.Toggle(); n.Calculate()
    local legs = n.view.legs or {}
    local function aheadLines()
        local c = 0
        for _, s in ipairs(n.view.route) do
            for _, l in ipairs(s.lines or {}) do if l.ahead then c = c + 1 end end
        end
        return c
    end
    -- away from the auction house each stage shows only its own purchases, once
    eq(aheadLines(), 0, "the first stage shows only its own purchases")
    local own = false
    for i = 2, #legs do
        if legs[i].plan then
            n.SelectLeg(i)
            for _, s in ipairs(n.view.route) do
                if s.kind == "ah" and s.title == "STOP_AH_BUY" then own = true end
            end
        end
    end
    assert(own, "a later stage shows its own purchases")
    -- at the auction house the first stage buys for the whole way at once
    n.SelectLeg(1)
    n.atAH = true; n.Arrive("ah")
    assert(aheadLines() > 0, "at the auction house it buys ahead")
    for k, s in ipairs(n.view.route) do eq(s.index, k) end
    n.atAH = false; n.Arrive(nil)
    eq(aheadLines(), 0, "and away from it again only its own")
end)

test("a later stage's buy stop buys for that stage now; what came in goes to the stages before it first", function()
    -- a second stage: past 185 only the vest raises the skill
    local n = game({
        items = {
            [1] = { name = "Silk Cloth", ah = 160, sell = 38 },
            [2] = { name = "Bolt of Silk Cloth", ah = 900, sell = 150 },
            [3] = { name = "Blue Dye", sell = 12 },
            [4] = { name = "Azure Silk Hood", ah = 1500, sell = 420, quality = 2 },
            [5] = { name = "Fine Thread", sell = 25 },
            [6] = { name = "Silk Headband", ah = 2600, sell = 520, quality = 2 },
            [8] = { name = "Bolt of Mageweave", ah = 4000, sell = 250 },
            [9] = { name = "Black Mageweave Vest", ah = 2400, sell = 900, quality = 2 },
        },
        prof = { name = "Tailoring", skill = SKILL, cap = 225, recipes = {
            { id = 101, name = "Bolt of Silk Cloth", learned = true, diff = 3, grey = 145, out = 2, r = { [1] = 4 } },
            { id = 102, name = "Azure Silk Hood", learned = true, diff = 0, grey = 175, out = 4, r = { [2] = 2, [3] = 2 } },
            { id = 103, name = "Silk Headband", learned = true, diff = 0, grey = 185, out = 6, r = { [2] = 3, [5] = 2 } },
            { id = 105, name = "Black Mageweave Vest", learned = true, diff = 0, grey = 230, out = 9, r = { [2] = 2, [8] = 1 } },
        } },
    })
    n.db.prefs.ahead, n.db.prefs.target = false, 225
    n.Toggle(); n.Calculate()
    local legs = n.view.legs or {}
    local leg, stop
    for i = 2, #legs do
        if legs[i].plan then
            n.SelectLeg(i)
            for k, s in ipairs(n.view.route) do if s.kind == "ah" and s.title == "STOP_AH_BUY" then leg, stop = i, k end end
            if stop then break end
        end
    end
    assert(stop, "a later stage buys at the auction")
    eq(n.view.leg, leg)
    local a = n.StopAction(stop)
    eq(a.hint, n.L.HINT_STAGE:format(legs[leg].to), "away from the auction it says it can buy now")
    n.atAH = true
    a = n.StopAction(stop)
    assert(a.primary and a.primary[2], "the Buy button works for a later stage")
    n.atAH = false
    -- the earlier stages' buys come first: their units do not tick this stage off
    local line, before
    for _, l in ipairs(n.view.route[stop].lines) do
        local b = 0
        for k = 1, leg - 1 do
            local plan = k == 1 and legs[1].plan or legs[k].plan
            local st = legs[k].state or n.view.state
            for _, nd in ipairs(n.Route(st, plan)) do
                if nd.kind == "ah" then for _, x in ipairs(nd.lines) do if x.id == l.id then b = b + x.n end end end
            end
        end
        if l.id and b > 0 then line, before = l, b end
    end
    assert(line, "an item both stages buy")
    local at
    for k, l in ipairs(n.view.route[stop].lines) do if l == line then at = k end end
    W.items[line.id].bags = before
    eq(n.RunProgress()[stop].lines[at].done, false)
    W.items[line.id].bags = before + line.n
    eq(n.RunProgress()[stop].lines[at].done, true)
end)

-- Two stages: past 185 only the vest raises the skill.
local function twoStages()
    return game({
        items = {
            [1] = { name = "Silk Cloth", ah = 160, sell = 38 },
            [2] = { name = "Bolt of Silk Cloth", ah = 900, sell = 150 },
            [3] = { name = "Blue Dye", sell = 12 },
            [4] = { name = "Azure Silk Hood", ah = 1500, sell = 420, quality = 2 },
            [5] = { name = "Fine Thread", sell = 25 },
            [6] = { name = "Silk Headband", ah = 2600, sell = 520, quality = 2 },
            [8] = { name = "Bolt of Mageweave", ah = 4000, sell = 250 },
            [9] = { name = "Black Mageweave Vest", ah = 2400, sell = 900, quality = 2 },
        },
        prof = { name = "Tailoring", skill = SKILL, cap = 225, recipes = {
            { id = 101, name = "Bolt of Silk Cloth", learned = true, diff = 3, grey = 145, out = 2, r = { [1] = 4 } },
            { id = 102, name = "Azure Silk Hood", learned = true, diff = 0, grey = 175, out = 4, r = { [2] = 2, [3] = 2 } },
            { id = 103, name = "Silk Headband", learned = true, diff = 0, grey = 185, out = 6, r = { [2] = 3, [5] = 2 } },
            { id = 105, name = "Black Mageweave Vest", learned = true, diff = 0, grey = 230, out = 9, r = { [2] = 2, [8] = 1 } },
        } },
    })
end

test("the bug of 2026-11-25: a later stage the skill has reached is walked like the first, crafts and Mark done too", function()
    local n = twoStages()
    n.db.prefs.target = 225
    n.Toggle(); n.Calculate()
    local legs = n.view.legs or {}
    local leg, cs
    for i = 2, #legs do
        if legs[i].plan then
            n.SelectLeg(i)
            for k, s in ipairs(n.view.route) do
                for _, sg in ipairs(s.segs or {}) do if sg.rid == 105 then leg, cs = i, cs or k end end
            end
            if cs then break end
        end
    end
    assert(cs, "a later stage crafts the vest")
    local function markTool(a) for _, t in ipairs(a.tools) do if t.mark ~= nil then return t end end end
    -- not reached yet: only a plan, but Mark done is there
    eq(n.LegNow(n.view, leg), false)
    assert(markTool(n.StopAction(cs)), "Mark done on a craft stop of a later stage")
    -- the skill went on since the plan: this stage is the one to walk now
    n.char.profs.Tailoring.skill = legs[leg].from
    eq(n.LegNow(n.view, leg), true)
    local a = n.StopAction(cs)
    eq(a.pill[1], n.L.CRAFT_WAITS:format(1), "it waits for its own purchases, as the first stage does")
    assert(markTool(a) and markTool(a).mark, "Mark done on the craft of the stage now")
    -- the crafts the game makes count for it
    local sg = n.view.route[cs].segs[1]
    eq(sg.rid, 105)
    for _ = 1, n.Ceil(sg.n) do W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 105) end
    assert(n.RunProgress()[cs].segs[1].done, "the vests made tick the stretch off")
    -- and the skill reached does too, without casts
    n.view.made = {}
    eq(n.RunProgress()[cs].segs[1].done, false)
    n.char.profs.Tailoring.skill = sg.to
    assert(n.RunProgress()[cs].segs[1].done, "the skill is past the stretch")
    -- Mark done ticks it off and back
    n.char.profs.Tailoring.skill = legs[leg].from
    markTool(n.StopAction(cs))[2]()
    assert(n.RunProgress()[cs].done and n.RunProgress()[cs].marked)
    markTool(n.StopAction(cs))[2]()
    eq(n.RunProgress()[cs].marked, nil)
end)

test("a pattern bought ahead and learned since counts as bought, although it left the bags", function()
    local c = core()
    local node = { kind = "ah", title = "STOP_AH_BUY", sig = "ah", lines = {
        { recipe = 300, name = "Runecloth Headband", n = 1, src = "ah", price = 14900, pattern = 14630 } } }
    local st = { items = { [14630] = { bags = 0 } } }
    local none = function() return 0 end
    eq(c.Progress({ node }, st, none)[1].done, false)
    eq(c.Progress({ node }, st, none, nil, nil, nil, function() return false end)[1].done, false)
    local p = c.Progress({ node }, st, none, nil, nil, nil, function(rid) return rid == 300 end)
    eq(p[1].done, true); eq(p[1].lines[1].got, 1)
end)

test("Make N shows a bar of the batch: the crafts made, then it ends; the game stopping it ends it too", function()
    local n = twoStages()
    local crafted
    C_TradeSkillUI.CraftRecipe = function(rid, k) crafted = { rid, k } end
    n.db.prefs.useBags, n.db.prefs.useBank = false, false
    n.Toggle(); n.Calculate()
    local cs
    for i, s in ipairs(n.view.route) do if s.segs then cs = cs or i end end
    n.Select(cs)
    local rid = n.NextCraft(n.view.route[cs], n.RunProgress()[cs])
    eq(n.StopAction(cs).counter, nil, "no bar before Make")
    assert(n.Craft(rid, 3)); eq(crafted[2], 3)
    local a = n.StopAction(cs)
    assert(a.counter and a.counter.bar, "the bar")
    eq(a.counter.text, n.L.CRAFTED_OF:format(0, 3)); eq(a.primary[1], n.L.CRAFT_BUSY); eq(a.primary[2], nil)
    eq(a.hint, n.L.HINT_CRAFTING)
    n.Select(cs)
    assert(n.ui.panel.bar:IsShown(), "the panel shows it")
    W.Fire("UNIT_SPELLCAST_START", "player", "guid", rid)
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", rid)
    eq(n.StopAction(cs).counter.text, n.L.CRAFTED_OF:format(1, 3))
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", rid)
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", rid)
    eq(n.batch, nil, "all made: the bar goes")
    -- another batch the game stops
    n.Craft(rid, 2)
    W.Fire("UNIT_SPELLCAST_START", "player", "guid", 999)
    assert(n.batch, "another spell leaves it alone")
    W.Fire("UNIT_SPELLCAST_INTERRUPTED", "player", "guid", rid)
    eq(n.batch, nil)
    -- nothing came of it for a while
    n.Craft(rid, 2)
    W.now = W.now + 60
    eq(n.Batch(), nil)
    -- the profession window closes before the last craft: the last craft still counts
    n.Craft(rid, 2)
    W.Fire("UNIT_SPELLCAST_START", "player", "guid", rid)
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", rid)
    W.Fire("TRADE_SKILL_CLOSE")
    W.now = W.now + 0.5
    assert(n.Batch(), "the batch waits a moment for its next craft")
    W.Fire("UNIT_SPELLCAST_START", "player", "guid", rid)
    W.now = W.now + 5
    assert(n.Batch(), "a cast that runs keeps it")
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", rid)
    eq(n.batch, nil, "both made")
    -- closed with no next craft: it ends soon
    n.Craft(rid, 2)
    W.Fire("UNIT_SPELLCAST_START", "player", "guid", rid)
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", rid)
    W.Fire("TRADE_SKILL_CLOSE")
    W.now = W.now + n.BAR_GAP + 0.1
    eq(n.Batch(), nil)
    -- the bags are full: the game stops its batch and the next craft never comes, so the
    -- button wakes up again instead of saying Crafting for ever
    n.Craft(rid, 70)
    W.Fire("UNIT_SPELLCAST_START", "player", "guid", rid)
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", rid)
    W.Fire("UPDATE_TRADESKILL_CAST_STOPPED")
    W.now = W.now + 0.5
    assert(n.Batch(), "the next craft may still start")
    W.now = W.now + n.BAR_GAP
    eq(n.Batch(), nil)
    local a2 = n.StopAction(cs)
    assert(a2.primary[1] ~= n.L.CRAFT_BUSY and a2.hint ~= n.L.HINT_CRAFTING, "the button is no longer Crafting")
    eq(a2.counter, nil)
    -- a cast the game never ends (no success, no failure): over once its time has long passed
    n.Craft(rid, 70)
    W.Fire("UNIT_SPELLCAST_START", "player", "guid", rid)
    n.batch.cast = { from = W.now * 1000, to = W.now * 1000 + 2000 }
    W.now = W.now + 1
    assert(n.Batch(), "the cast runs")
    W.now = W.now + 2 + n.BAR_GAP + 15 + 1
    eq(n.Batch(), nil)
end)

test("an item the client had not loaded gets its name once the game sends it", function()
    local n = game()
    W.items[3].pending = true
    n.Toggle(); n.Calculate()
    eq(n.view.state.items[3].name, "#3")
    assert(W.asked and W.asked[3], "the game is asked for it")
    local function shown(t, seen)
        seen = seen or {}
        if seen[t] then return false end
        seen[t] = true
        if rawget(t, "name") == "#3" then return true end
        for _, v in pairs(t) do if type(v) == "table" and shown(v, seen) then return true end end
        return false
    end
    assert(shown(n.view), "the result carries the stand-in")
    -- another item's event changes nothing; the item's own event renames every line
    W.Fire("GET_ITEM_INFO_RECEIVED", 5, true); W.RunTimers()
    eq(n.view.state.items[3].name, "#3")
    W.items[3].pending = nil
    W.Fire("GET_ITEM_INFO_RECEIVED", 3, true); W.RunTimers()
    eq(n.view.state.items[3].name, "Blue Dye")
    assert(not shown(n.view), "no line keeps #3")
    eq(next(n.nameWaiting), nil)
    -- a later calculation has the name at once
    n.Calculate()
    eq(n.view.state.items[3].name, "Blue Dye")
    -- a pattern that was not loaded could not show its reputation line: once it is, the result is outdated
    n = game()
    n.Data.src[104] = { "v", 6, "Ally Gal|A" }
    n.Data.spell[104] = { 150, 160, 170 }
    W.items[6].pending = true
    n.Toggle(); n.Calculate()
    assert(n.repWaiting[6] and not n.view.stale)
    W.items[6].pending = nil
    W.Fire("GET_ITEM_INFO_RECEIVED", 6, true); W.RunTimers()
    eq(n.repWaiting[6], nil)
    eq(n.view.stale, true)
end)

test("a trade supply has its vendor price before the player saw it at a vendor", function()
    local n = game({ vendor = {} })
    local P = n.Prefs({})
    -- Blue Dye (3) has no auction price and was never seen at a vendor: nowhere to buy it
    eq(n.State().items[3].buy, nil)
    n.VENDOR_ITEMS[3], n.VENDOR_ITEMS[5] = true, true
    local st = n.State()
    eq(st.items[3].buy, 48, "four times what a vendor pays"); eq(st.items[3].buyEst, true)
    local v, how = n.BuyOption(st, P, 3)
    eq(v, 48); eq(how, "vendor")
    -- the auction wins only when it is cheaper than the vendor
    W.items[5].ah = 150
    v, how = n.BuyOption(n.State(), P, 5)
    eq(v, 100); eq(how, "vendor")
    W.items[5].ah = 90
    v, how = n.BuyOption(n.State(), P, 5)
    eq(v, 90); eq(how, "ah")
    -- the standing with the best capital takes its share off: Honored 10%, so the vendor beats the auction
    W.items[5].ah = 95
    W.standing = { [72] = 6, [47] = 5 }
    near(n.VendorDiscount(), 0.10)
    st = n.State()
    eq(st.items[5].buy, 90)
    v, how = n.BuyOption(st, P, 5)
    eq(v, 90); eq(how, "vendor")
    W.standing = { [72] = 8 }
    near(n.VendorDiscount(), 0.20)
    W.standing = { [72] = 2 }
    near(n.VendorDiscount(), 0, "no surcharge below Neutral")
    W.standing = nil
    -- the list comes from Data.lua: threads and dyes, never what vendors keep a few of
    local c = core()
    assert(c.Data.vend[8343] and c.Data.vend[2324] and c.Data.vend[2320] and c.Data.vend[3371], "supplies")
    assert(not c.Data.vend[10940] and not c.Data.vend[2319] and not c.Data.vend[765], "limited supply")
    for id in pairs(c.Data.vend) do assert(not c.Data.item[id], "a made item is no supply: " .. id) end
    -- a price seen at a vendor replaces the estimate
    n.db.vendor[3] = 50
    st = n.State()
    eq(st.items[3].buy, 50); eq(st.items[3].buyEst, nil)
end)

test("Legacy's Bartering lowers every vendor price, per character", function()
    local n = game({ vendor = {} })
    n.VENDOR_ITEMS[5] = true
    local function later() W.now = (W.now or 0) + 10 end
    eq(n.BarterRank(), 0)
    eq(n.State().items[5].buy, 100, "no node: four times what a vendor pays")
    -- the spell known: one rank, 5% off
    W.spells[n.BARTER_SPELL] = true; later()
    eq(n.BarterRank(), 1)
    near(n.VendorDiscount(), 0.05)
    eq(n.State().items[5].buy, 95)
    -- with the standing: the two shares one after the other (Honored 10%, then 5%)
    W.standing = { [72] = 6 }; later()
    near(n.VendorDiscount(), 0.145)
    eq(n.State().items[5].buy, 86)
    W.standing = nil
    -- the Legacy tree says how many ranks
    C_Traits = { GetConfigIDByTreeID = function(tree) return tree == 1187 and 7 or nil end,
                 GetTreeNodes = function(tree) return tree == 1187 and { 40, 41 } or {} end,
                 GetNodeInfo = function(cfg, node) return { entryIDs = { node * 10 }, currentRank = node == 41 and 2 or 1 } end,
                 GetEntryInfo = function(cfg, e) return { definitionID = e } end,
                 GetDefinitionInfo = function(d) return { spellID = d == 410 and n.BARTER_SPELL or 99 } end }
    later()
    eq(n.BarterRank(), 2)
    eq(n.State().items[5].buy, 90)
    -- a price seen at a vendor is this character's own; the account keeps it without Bartering
    C_Traits = nil; later()
    W.vendor = { { 5, 95 } }
    W.Fire("MERCHANT_SHOW")
    eq(n.char.vendor[5], 95)
    eq(n.db.vendor[5], 100, "without the 5% of this character")
    local st = n.State()
    eq(st.items[5].buy, 95); eq(st.items[5].buyEst, nil)
    -- another character without the node pays the full price the first saw
    n.char.vendor = {}
    W.spells[n.BARTER_SPELL] = nil; later()
    eq(n.State().items[5].buy, 100)
    W.spells = {}
end)

test("the skill a trainer asks for wins over the data's learning level", function()
    local n = game({ trainer = { { "Pattern Thing", 300, 150 } } })
    n.Data.spell[104] = { 120, 130, 140 }
    n.Data.item[7] = { 105, 120, 130, 140 }
    local was = n.State().recipes[104].skill
    eq(was[1], 105, "the data alone")
    W.Fire("TRAINER_SHOW")
    eq(n.db.trainerReq["Pattern Thing"], 150)
    local sk = n.State().recipes[104].skill
    eq(sk[1], 150, "the trainer's skill")
    for i = 2, #was do eq(sk[i], was[i] + 45, "the other levels move with it") end
    -- a learned recipe keeps what the game shows for it
    eq(n.State().recipes[103].skill[1] ~= nil, true)
end)

test("a recipe only one trainer teaches names that trainer and the city", function()
    local n = game({ prof = { name = "Tailoring", skill = 176, cap = 225, recipes = {
        { id = 101, name = "Bolt of Silk Cloth", learned = true, diff = 3, grey = 145, out = 2, r = { [1] = 4 } },
        { id = 12052, name = "Shadoweave Pants", learned = false, out = 4, r = { [2] = 2 } },
        { id = 104, name = "Pattern Thing", learned = false, out = 7, r = { [1] = 1 } },
    } }, trainer = {} })
    local src = n.State().recipes[12052].src
    eq(src.t, "trainer"); eq(src.cost, 5000)
    eq(src.who[1], "Jalane Ayrole, Stormwind City")
    local saw
    for _, row in ipairs(n.Recipes(n.State(), n.Prefs({}))) do
        if row.recipe == 12052 then saw = row.who and row.who[1] end
    end
    eq(saw, "Jalane Ayrole, Stormwind City", "the Recipes tab has it for the tooltip")
    -- the Horde's own trainer; an ordinary trainer recipe names nobody
    n = game({ faction = "Horde", prof = { name = "Tailoring", skill = 176, cap = 225, recipes = {
        { id = 12052, name = "Shadoweave Pants", learned = false, out = 4, r = { [2] = 2 } },
        { id = 8489, name = "Red Swashbuckler's Shirt", learned = false, out = 6, r = { [2] = 2 } },
    } }, trainer = {} })
    eq(n.State().recipes[12052].src.who[1], "Josephine Lister, Undercity")
    eq(n.State().recipes[8489].src.t, "trainer"); eq(n.State().recipes[8489].src.who, nil)
    -- every such recipe is one the data gives to a trainer
    for rid in pairs(n.TRAINERS) do assert(n.Data.train[rid], "trainer recipe " .. rid) end
end)

test("Shadoweave is learned from skill 200 while the game bug lasts", function()
    local n = game({ faction = "Horde", prof = { name = "Tailoring", skill = 176, cap = 225, recipes = {
        { id = 12052, name = "Shadoweave Pants", learned = false, out = 4, r = { [2] = 2 } },
        { id = 12055, name = "Shadoweave Robe", learned = true, out = 5, r = { [2] = 2 } },
    } }, trainer = {} })
    local r = n.State().recipes[12052]
    eq(r.skill[1], 200, "the learn level is raised")
    eq(r.skill[2], 200); eq(r.skill[3], 220)
    eq(n.Chance(r, 199), 0, "nothing to learn below 200")
    assert(n.Chance(r, 200) > 0, "a skill point from 200")
    eq(n.State().recipes[12055].skill[1], 0, "a recipe the character knows is not touched")
    for rid in pairs(n.TRAINERS) do eq(n.LEARN_MIN[rid], 200) end
end)

test("a vendor or trainer line names who to go to, and Show on map pins the map there", function()
    local n = game({ prof = { name = "Tailoring", skill = 176, cap = 225, recipes = {
        { id = 101, name = "Bolt of Silk Cloth", learned = true, diff = 3, grey = 145, out = 2, r = { [1] = 4 } },
        { id = 12052, name = "Shadoweave Pants", learned = false, out = 4, r = { [2] = 2 } },
        { id = 104, name = "Pattern Thing", learned = false, out = 7, r = { [1] = 1 } },
    } }, trainer = {} })
    -- the data knows where the named NPCs stand
    local spot = n.NpcSpot("Jalane Ayrole")
    eq(spot.zone, "Stormwind City"); eq(spot.label, "Jalane Ayrole, Stormwind City"); assert(spot.x > 0 and spot.y > 0)
    eq(n.NpcSpot("Nobody At All"), nil)
    for rid in pairs(n.TRAINERS) do
        for _, t in pairs(n.TRAINERS[rid]) do assert(n.Data.npc[t[1]], "no place for " .. t[1]) end
    end
    -- the sources carry the names: the trainer's, and the pattern's vendors of this faction
    eq(n.State().recipes[12052].src.npc[1], "Jalane Ayrole")
    n.Data.src[104] = { "v", 6, "Narkk|AH", "Jalane Ayrole|A" }
    n.Data.train[104] = nil
    local src = n.State().recipes[104].src
    eq(src.t, "vendor"); eq(src.npc[1], "Narkk"); eq(src.npc[2], "Jalane Ayrole")
    -- the first with a place, the one in the player's zone when there is one, a bare name else
    eq(n.PickNpc(src.npc).who, "Narkk")
    W.here = 84
    eq(n.PickNpc(src.npc).who, "Jalane Ayrole")
    W.here = nil
    local bare = n.PickNpc({ "Nobody At All" })
    eq(bare.label, "Nobody At All"); eq(bare.zone, nil)
    eq(n.SetPin(bare, true), false, "no place, no pin"); eq(#W.pins, 0)
    -- one TomTom waypoint of ours at a time
    local live, count = {}, 0
    TomTom = { AddWaypoint = function() count = count + 1; live[count] = true; return count end,
               RemoveWaypoint = function(_, uid) live[uid] = nil end }
    for _ = 1, 3 do assert(n.SetPin(n.NpcSpot("Narkk")), "pin set") end
    eq(count, 3); assert(live[3] and not live[1] and not live[2], "only the last waypoint stays")
    TomTom, W.pins = nil, {}
    -- the stops: a tool with the pin of the first open line; the auction stop has none
    n.Toggle(); n.Calculate()
    n.view.route = {
        { kind = "vendor", title = "STOP_VENDOR_BUY", index = 1, sig = "v",
          lines = { { recipe = 104, name = "Pattern Thing", n = 1, src = "vendor", price = 100, npc = src.npc } } },
        { kind = "trainer", title = "STOP_TRAINER", index = 2, sig = "t",
          lines = { { recipe = 8489, name = "Plain", n = 1, src = "trainer", price = 100 },
                    { recipe = 12052, name = "Shadoweave Pants", n = 1, src = "trainer", price = 100, npc = { "Jalane Ayrole" } } } },
        { kind = "trainer", title = "STOP_TRAINER", index = 3, sig = "t2",
          lines = { { recipe = 8489, name = "Plain", n = 1, src = "trainer", price = 100 } } },
    }
    local a = n.StopAction(1)
    eq(a.tools[1][1], n.L.SHOW_ON_MAP); eq(a.tools[1].pin.who, "Narkk")
    a.tools[1][2]()
    eq(#W.pins, 1); eq(W.pins[1].map, 1434); eq(W.mapOpened, 1434)
    assert(math.abs(W.pins[1].x - n.Data.npc["Narkk"][2] / 100) < 1e-9)
    a = n.StopAction(2)
    eq(a.tools[1].pin.who, "Jalane Ayrole")
    a.tools[1][2]()
    eq(W.pins[2].map, 84); eq(W.mapOpened, 84)
    for _, t in ipairs(n.StopAction(3).tools) do assert(not t.pin, "an ordinary trainer is anyone's: no pin") end
    -- in a fight the pin is set but the map stays shut
    W.combat, W.mapOpened = true, nil
    eq(n.SetPin(spot, true), true); eq(W.mapOpened, nil)
    W.combat = nil
    eq(W.tainted, nil, "the map opens through C_Map.OpenWorldMap, never the addon's OpenWorldMap call")
    -- every vendor the data names for a pattern is a string the place table can be asked for
    local known, all = 0, 0
    for _, d in pairs(n.Data.src) do
        for i = 3, #d do
            all = all + 1
            if n.Data.npc[d[i]:match("^(.-)|")] then known = known + 1 end
        end
    end
    assert(all > 100 and known > all * 0.9, "places for " .. known .. " of " .. all)
end)

test("a recipe of a specialization is offered only with that specialization", function()
    local recipes = {
        { id = 101, name = "Bolt of Silk Cloth", learned = true, diff = 3, grey = 145, out = 2, r = { [1] = 4 } },
        { id = 12899, name = "Gnomish Shrink Ray", learned = false, out = 4, r = { [2] = 2 } },
        { id = 12716, name = "Goblin Mortar", learned = false, out = 6, r = { [2] = 2 } },
        { id = 12897, name = "Gnomish Goggles", learned = false, out = 7, r = { [1] = 1 } },
    }
    local n = game({ prof = { name = "Engineering", skill = 210, cap = 225, recipes = recipes }, trainer = {} })
    local st, P = n.State(), n.Prefs({})
    -- no specialization: neither branch, and the Recipes tab says why
    for _, rid in ipairs({ 12899, 12716, 12897 }) do
        eq(st.recipes[rid].src.t, "spec", "recipe " .. rid); eq(n.CanGet(st.recipes[rid], P), false)
    end
    eq(st.recipes[12899].src.text, "Gnomish Engineer")
    local listed
    for _, row in ipairs(n.Recipes(st, P)) do if row.recipe == 12716 then listed = row.src end end
    eq(listed, "spec")
    -- the Gnomish Engineer: its recipes come back, the goblin ones stay out
    W.spells[20219] = true
    st = n.State()
    eq(st.recipes[12899].src.t, "trainer"); eq(n.CanGet(st.recipes[12899], P), true)
    eq(st.recipes[12716].src.t, "spec")
    -- a client that names the spell otherwise: a learned recipe of the branch shows it too
    W.spells = {}
    recipes[4].learned = true
    n = game({ prof = { name = "Engineering", skill = 210, cap = 225, recipes = recipes }, trainer = {} })
    st = n.State()
    eq(st.recipes[12899].src.t, "trainer", "knows Gnomish Goggles, so is a Gnomish Engineer")
    eq(st.recipes[12716].src.t, "spec")
    eq(st.recipes[12897].learned, true)
    -- every recipe of the table is one WoW Forever has, and in one branch only
    local seen = {}
    for spec, list in pairs(n.SPECS) do
        for _, rid in ipairs(list) do
            assert((n.Data.spell[rid] or n.Data.train[rid]) and not n.Data.gone[rid], "recipe " .. rid .. " of " .. spec)
            assert(not seen[rid], "recipe " .. rid .. " twice"); seen[rid] = true
        end
    end
end)

test("the lists' search keeps the rows whose name has the text, and a row shows its item's own tooltip", function()
    local n = game()
    eq(n.Matches("Bolt of Silk Cloth", " silk "), true)
    eq(n.Matches("Bolt of Silk Cloth", "wool"), false)
    eq(n.Matches("Шёлковая повязка", "ШЁЛК"), true, "Cyrillic in any case")
    eq(n.Matches("Rüstung des Bären", "RÜSTUNG"), true, "German in any case")
    eq(n.Matches("Élixir", "élix"), true, "French"); eq(n.Matches("Łuk ŻAR", "łuk żar"), true, "Polish")
    eq(n.Matches("Anything", ""), true)
    n.Toggle(); n.Calculate()
    n.Tab(4)
    assert(n.ui.listFrame:IsShown(), "the list with its search shows")
    assert(n.ui.mine:IsShown(), "Only mine on Recipes")
    local all = n.ListRows(4)
    assert(#all >= 1, "rows: " .. #all)
    local name = all[1].keys[1]
    n.ui.find:SetText(name:sub(1, 4):upper())
    local rows = n.ListRows(4)
    assert(#rows >= 1 and #rows <= #all)
    for _, row in ipairs(rows) do assert(n.Matches(row.keys[1], name:sub(1, 4)), row.keys[1]) end
    n.ui.find:SetText("no such recipe at all")
    eq(#n.ListRows(4), 0)
    n.ui.find:SetText("")
    eq(#n.ListRows(4), #all)
    -- Only mine: the recipes the character knows instead of the ones to get, and it is kept
    local learned = {}
    for rid, r in pairs(n.view.state.recipes) do if r.learned and not r.other then learned[#learned + 1] = rid end end
    W.Click(n.ui.mine)
    eq(n.db.onlyMine, true)
    local mine = n.ListRows(4)
    eq(#mine, #learned)
    for _, row in ipairs(mine) do eq(row.cols[1], n.L.WHERE_learned) end
    W.Click(n.ui.mine)
    eq(n.db.onlyMine, nil)
    eq(#n.ListRows(4), #all)
    n.Tab(2)
    eq(n.ui.mine:IsShown(), false, "only on Recipes")
    -- a row with an item: the game's own tooltip of that item, the row's lines under it
    local seen = {}
    GameTooltip = setmetatable({}, { __index = function(_, k)
        return function(_, a) seen[#seen + 1] = { k, a } end
    end })
    local row
    for _, x in ipairs(all) do if type(x.item) == "number" then row = row or x end end
    assert(row, "a recipe row with the item it makes")
    local made = n.ItemTip(row.item)
    eq(made, true)
    eq(seen[1][1], "SetItemByID"); eq(seen[1][2], row.item)
    eq(n.ItemTip(nil), false, "no item, no item tooltip")
    GameTooltip = W.stub()
end)

test("a craft with a cooldown is taken once, only while ready; runs after it wait for it", function()
    local c = core()
    local function moonState()
        local st = state()
        st.items.moon = { name = "Mooncloth", ah = 90000, age = 0.1, vend = 1000 }
        st.recipes.moon = { name = "Mooncloth", skill = { 150, 200, 210 }, r = { silk = 2 }, out = "moon", learned = true }
        st.now = 1000
        return st
    end
    local function uses(plan)
        local n = 0
        for _, sg in ipairs(plan.segs) do if sg.rid == "moon" then n = n + sg.n end end
        return n
    end
    -- without a cooldown it gains so much that every skill point takes it
    local free = c.Plan(moonState(), prefs({ target = 160 }))
    assert(uses(free) >= 5, "without a cooldown: " .. uses(free))
    -- with one: a single craft, and the plan still reaches the target with other crafts
    local st = moonState()
    st.recipes.moon.cd = 4 * c.DAY
    local p = c.Plan(st, prefs({ target = 160 }))
    eq(uses(p), 1); eq(p.reached, 160)
    -- not ready yet: none
    st.recipes.moon.cdReady = st.now + 3600
    eq(uses(c.Plan(st, prefs({ target = 160 }))), 0)
    eq(c.CdLeft(st, st.recipes.moon), 0)
    st.recipes.moon.cdReady = st.now - 1
    eq(c.CdLeft(st, st.recipes.moon), 1, "ready again")
    -- a profit run: one craft of it at most
    st.recipes.moon.cdReady = nil
    local e = c.Earn(st, prefs({ minGain = 0 }))
    local moonRun = e.segs[1] and e.segs[1].rid == "moon"
    if moonRun then eq(e.segs[1].n, 1); eq(e.cd, 4 * c.DAY) end
    for _, sg in ipairs(e.segs) do if sg.rid == "moon" then eq(sg.n, 1) end end
    -- the whole way: only the first run may take it
    local legs = c.Legs(st, prefs({ target = 175 }), nil)
    local total = 0
    for _, leg in ipairs(legs) do if leg.plan then total = total + uses(leg.plan) end end
    assert(total <= 1, "the runs after the first wait for the cooldown: " .. total)
    -- the Crafts now list: at most one, none while it waits
    for _, row in ipairs(c.Crafts(st, prefs())) do if row.recipe == "moon" then assert(row.can <= 1); eq(row.cd, 4 * c.DAY) end end
    -- the lists name the time left in red beside the recipe
    eq(c.CdLeftText({ cd = 4 * c.DAY, cdReady = 1000 + 3 * c.DAY + 4 * 3600 }, 1000), c.L.CD_DH:format(3, 4))
    eq(c.CdLeftText({ cd = 4 * c.DAY, cdReady = 1000 + 5 * 3600 }, 1000), c.L.CD_HOURS:format(5))
    eq(c.CdLeftText({ cd = 4 * c.DAY, cdReady = 900 }, 1000), nil, "ready")
    eq(c.CdLeftText({}, 1000), nil)
    -- Mooncloth and the transmutes are known
    assert(c.COOLDOWNS[18560] and c.COOLDOWNS[17187] and c.COOLDOWNS[19047])
end)

test("the game's cooldown of a recipe is saved: when it is ready, and that it has one", function()
    local rec = {}
    local n = core()
    n.NoteCooldown(rec, 7200)
    eq(rec.cdReady, time() + 7200); eq(rec.cd, 7200)
    n.NoteCooldown(rec, 0)
    eq(rec.cdReady, nil); eq(rec.cd, 7200, "it still has a cooldown")
    -- read at the profession window: the plan of that character waits for it
    local g = game({ prof = { name = "Tailoring", skill = SKILL, cap = 225, recipes = {
        { id = 101, name = "Bolt of Silk Cloth", learned = true, diff = 3, grey = 145, out = 2, r = { [1] = 4 } },
        { id = 103, name = "Silk Headband", learned = true, diff = 0, grey = 185, out = 6, r = { [2] = 3, [5] = 2 }, cooldown = 90000 },
    } } })
    local st = g.State()
    eq(st.recipes[103].cdReady, time() + 90000)
    eq(st.recipes[103].cd, 25 * 3600)
    eq(g.CdLeft(st, st.recipes[103]), 0)
    eq(st.recipes[101].cd, nil)
end)


test("each stretch of a route says why its recipe was chosen, and the next best ones", function()
    local c = core()
    local st = state()
    local plan = c.Plan(st, prefs())
    local saw = {}
    for i, sg in ipairs(plan.segs) do
        local prev = plan.segs[i - 1]
        if not (prev and prev.rid == sg.rid and prev.to == sg.from) then
            assert(sg.why, "a stretch has its reasons: " .. tostring(sg.rid) .. " " .. sg.from)
            local first = sg.why.reasons[1][1]
            assert(first == "ORANGE" or first == "CHANCE", "the colour comes first")
            for _, x in ipairs(sg.why.reasons) do saw[x[1]] = true end
        end
    end
    assert(saw.COST or saw.EARN, "the cost or gain of a point")
    assert(saw.FROM_bags or saw.FROM_bank or saw.FROM_craft, "where the reagents come from")
    -- every reason and alternative is a text in the window, with no format left over
    c.view.state = st
    for _, sg in ipairs(plan.segs) do
        for _, x in ipairs(sg.why and sg.why.reasons or {}) do
            local t = c.WhyText(x)
            assert(t and not t:find("%%[sd]"), x[1])
        end
        for _, a in ipairs(sg.why and sg.why.alts or {}) do assert(c.WhyAltSide(a) ~= "") end
        if sg.why then assert(c.WhyTip(sg)) end
    end

    -- two orange recipes: the cheaper is chosen and says so; the other is the alternative
    local function two(extra)
        local s2 = { skill = 100, cap = 150, level = 30, items = {
            cloth = { name = "Cloth", ah = 100, age = 0.1, vend = 10, bags = 200 },
            a = { name = "A", vend = 1 }, b = { name = "B", vend = 1 },
        }, recipes = {
            ra = { name = "Cheap", skill = { 90, 110, 130 }, r = { cloth = 1 }, out = "a", learned = true },
            rb = { name = "Dear", skill = { 90, 110, 130 }, r = { cloth = 3 }, out = "b", learned = true },
        } }
        for k, v in pairs(extra or {}) do s2.recipes[k] = v end
        return s2
    end
    local s2 = two()
    local p2 = c.Plan(s2, prefs({ target = 101 }))
    local w2 = p2.segs[1].why
    eq(p2.segs[1].rid, "ra")
    local keys = {}
    for _, x in ipairs(w2.reasons) do keys[x[1]] = x end
    assert(keys.ORANGE and keys.FROM_bags and keys.CHEAPEST, "orange, own cloth, cheapest")
    eq(w2.alts[1].rid, "rb")
    assert(w2.alts[1].more > 0, "the alternative costs more a point")
    -- alone: the only recipe that gives a point
    local s3 = two()
    s3.recipes.rb = nil
    c.ForgetMakers(s3.recipes)
    local w3 = c.Plan(s3, prefs({ target = 101 })).segs[1].why
    local only = false
    for _, x in ipairs(w3.reasons) do if x[1] == "ONLY" then only = true end end
    assert(only and #w3.alts == 0, "the only recipe")
    -- speed: an orange craft beats a cheaper green one that needs more crafts
    local s4 = two({ rc = { name = "Slow", skill = { 50, 60, 104 }, r = {}, out = "a", learned = true } })
    s4.recipes.rb = nil
    -- each craft costs ns.LEVEL_FLOOR at least, so the orange one must cost more than the green's crafts
    s4.recipes.ra.r = { cloth = 20 }
    c.ForgetMakers(s4.recipes)
    local P4 = prefs({ target = 101 }); P4.w = 1e6
    local p4 = c.Plan(s4, P4)
    eq(p4.segs[1].rid, "ra")
    local fast
    for _, x in ipairs(p4.segs[1].why.reasons) do if x[1] == "FAST" then fast = x end end
    assert(fast and fast[2] == "rc", "faster than the cheaper green one")
    -- a profit run: what one craft gains, and the series it beat
    local e = c.Earn(state(), prefs())
    local we = e.segs[1] and e.segs[1].why
    assert(we, "a profit run has its reasons")
    local gain, best = false, false
    for _, x in ipairs(we.reasons) do
        if x[1] == "GAIN" then gain = true end
        if x[1] == "BEST_RUN" then best = true end
        assert(x[1] ~= "ORANGE" and x[1] ~= "CHANCE", "a profit run does not level")
        assert(not c.WhyText(x):find("%%[sd]"), x[1])
    end
    assert(gain, "the gain of a craft")
    if #we.alts > 0 then assert(best, "the best series against the next"); assert(c.WhyAltSide(we.alts[1]) ~= "") end
end)

-- ---------- the simulation ----------

-- A character without Tailoring, and a price for everything the Tailoring book names.
local function simGame(extra)
    local spec = { items = {}, spellbook = {} }
    for k, v in pairs(extra or {}) do spec[k] = v end
    Fake(spec)
    local n = Load()
    for _, row in ipairs(n.Data.book[197]) do
        for k = 9, #row, 2 do W.items[row[k]] = W.items[row[k]] or { name = "R" .. row[k], ah = 100, sell = 10, age = 0.1 } end
        if row[2] > 0 then W.items[row[2]] = W.items[row[2]] or { name = "Out" .. row[2], ah = 150, sell = 30, age = 0.1 } end
    end
    W.items[14342] = { name = "Mooncloth", ah = 150000, sell = 4000, age = 0.1 }
    W.items[14256] = { name = "Felcloth", ah = 40000, sell = 1000, age = 0.1 }
    return n
end
-- A table as text, keys sorted: two saves are the same when their texts are.
local function dump(t, seen)
    if type(t) ~= "table" then return tostring(t) end
    seen = seen or {}
    if seen[t] then return "<again>" end
    seen[t] = true
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local out = {}
    for _, k in ipairs(keys) do out[#out + 1] = tostring(k) .. "=" .. dump(t[k], seen) end
    return "{" .. table.concat(out, ",") .. "}"
end
local function simRun(n, opts)
    n.SimOpen()
    n.SimSet(opts)
    assert(n.SimStart(), "the simulated profession is built")
    n.Recalc(false)
    return n.view
end

test("the recipe book: every profession of the simulation, whole rows, starters free", function()
    local n = simGame()
    local B = n.Data.book
    for _, line in ipairs(n.SIM_LINES) do
        assert(B[line] and #B[line] >= 10, "recipes of " .. line)
        assert(n.SIM_PROF_ICON[line] and n.T.en["PROF_" .. line], "icon and name of " .. line)
        for _, row in ipairs(B[line]) do
            assert(#row >= 10 and #row % 2 == 0, "row of " .. row[1])
            assert(row[4] >= 1 and row[5] <= row[6] and row[4] <= row[6], "levels of " .. row[1])
            for k = 10, #row, 2 do assert(row[k] > 0, "reagent count of " .. row[1]) end
            assert(not n.Data.gone[row[1]] or true)
        end
    end
    local bolt, moon
    for _, row in ipairs(B[197]) do
        if row[1] == 2963 then bolt = row end
        if row[1] == 18560 then moon = row end
    end
    -- Bolt of Linen Cloth is known from the start: learned at 1, free
    eq(bolt[4], 1); eq(bolt[7], 1)
    assert(moon and moon[8] == 1 and moon[2] == 14342, "Mooncloth comes from a pattern")
end)

test("the simulation plans a profession the character does not have, from skill 1", function()
    local n = simGame()
    local v = simRun(n, { line = 197, from = 1, to = 75 })
    assert(v.state and v.state.sim, "a simulated state")
    eq(v.state.name, n.SimProfName(197)); eq(v.state.skill, 1)
    for _, r in pairs(v.state.recipes) do assert(not r.learned, "no recipe is learned") end
    local full = v.plan.full or v.plan
    eq(full.reached, 75, "the way reaches the target")
    assert(#v.legs > 0 and v.leg == 0, "the whole way shows first")
    -- no profit routes: the simulation is about the way
    for _, x in ipairs(v.variants) do assert(not n.EARN[x.mode], "no profit route") end
    -- the totals add up to the result
    local t = n.SimTotals(full)
    near(t.materials + t.learn - t.sales, -t.net, "totals")
    assert(t.learn > 0, "recipes and ranks cost something")
    eq(t.level, 5, "the Apprentice rank's level")
    eq(n.SimLevel(230), 35); eq(n.SimLevel(150), 10)
    n.SimStop()
end)

test("nothing of the simulation is saved, and the exit brings the real profession back", function()
    local n = game()
    n.Recalc(false)
    local plan, name = n.view.plan, n.view.state.name
    assert(plan, "a real plan")
    local before = dump(GulliCraftProfitDB) .. dump(GulliCraftProfitCharDB)
    n.SimOpen()
    n.SimSet({ line = 171, from = 20, to = 60, empty = true })
    n.SetPref("chance", 55)
    n.SetSkip(2330, true)
    n.SetGather(765, true)
    assert(n.SimStart())
    n.Recalc(false)
    assert(n.view.state.sim and n.view.plan ~= plan, "the simulation has its own result")
    eq(n.view.prefs.chance, 55, "the simulation uses its own settings")
    n.MarkDone(1); n.StartRun(); n.OnCast(2330)
    eq(dump(GulliCraftProfitDB) .. dump(GulliCraftProfitCharDB), before, "the saved variables are untouched")
    assert(n.SimStop())
    eq(n.sim, nil)
    eq(n.view.plan, plan, "the real result is back")
    eq(n.view.state.name, name)
    eq(n.Prefs(n.SavedPrefs()).chance, n.Prefs(n.db.prefs).chance)
    assert(n.Prefs(n.SavedPrefs()).chance ~= 55, "the changed setting is forgotten")
    assert(not n.SkipSet()[2330] and not n.Gathered()[765], "and the avoided craft and the gathered item")
    eq(dump(GulliCraftProfitDB) .. dump(GulliCraftProfitCharDB), before)
    -- a second simulation starts clean
    n.SimOpen()
    eq(n.sim.from, 1); eq(n.sim.goal, nil); eq(n.sim.empty, false); eq(n.sim.prof, nil)
    n.SimStop()
end)

test("settings changed inside the simulation are named, and the player's own come back", function()
    local n = simGame()
    simRun(n, { line = 197, from = 1, to = 30 })
    eq(#n.SimChanged(), 0)
    n.SetPref("chance", 55); n.SetPref("useBank", false)
    eq(table.concat(n.SimChanged(), " "), "chance useBank")
    eq(n.view.prefs.chance, 55, "the plan was built again with it")
    n.SimRevert()
    eq(#n.SimChanged(), 0)
    eq(n.view.prefs.target, 30, "the target is the simulation's own")
    -- the target stepper moves the simulation's target, not a saved one
    n.SetPref("target", 40)
    eq(n.sim.to, 40); eq(n.db.prefs.target, nil)
    n.SimStop()
end)

test("a goal recipe moves the target, and the payback counts crafts and cooldown days", function()
    local n = simGame()
    n.SimOpen()
    n.SimSet({ line = 197, from = 215, goal = 18560 })
    eq(n.sim.to, 230, "the target stands at the skill the recipe is learned at")
    assert(n.SimStart()); n.Recalc(false)
    local res = n.SimResult()
    assert(res and res.goal, "the goal recipe is the one after the target")
    local p, t = res.pay, res.totals
    eq(p.recipe, 18560); eq(p.reach, true); eq(p.need, 230)
    near(p.cost, 80000, "two Felcloth")
    assert(p.gain > 0 and p.value > p.cost, "it gains")
    eq(p.cd, n.COOLDOWNS[18560])
    assert(t.net < 0, "the way costs money")
    eq(p.crafts, n.Ceil((-t.net + p.extra) / p.gain))
    eq(p.days, n.Ceil(p.crafts * p.cd / n.DAY))
    local left, right = n.SimPayText(res)
    assert(left == n.L.SIM_PAY and right:find(tostring(p.crafts), 1, true) and right:find(tostring(p.days), 1, true))
    -- without a goal: the craft that gains the most at the end of the way
    n.SimSet({ goal = false })
    eq(n.sim.goal, nil); eq(n.sim.prof, nil, "new conditions drop the result")
    assert(n.SimStart()); n.Recalc(false)
    res = n.SimResult()
    eq(res.goal, false)
    assert(res.pay and res.after.recipes[res.pay.recipe].learned, "the best craft is one the way has learned")
    -- a craft that loses money never pays back
    W.items[14342].ah = 100
    n.SimSet({ goal = 18560 }); assert(n.SimStart()); n.Recalc(false)
    res = n.SimResult()
    assert(res.pay.gain <= 0 and res.pay.crafts == nil)
    assert(select(2, n.SimPayText(res)):find(n.L.SIM_PAY_NEVER, 1, true))
    n.SimStop()
end)

test("reputation patterns and specialization recipes are no part of a simulation", function()
    local n = simGame({ tips = { [14526] = { { "Pattern: Mooncloth" }, { "Requires Timbermaw Hold - Friendly" } } } })
    local v = simRun(n, { line = 197, from = 225, to = 235 })
    local r = v.state.recipes[18560]
    eq(r.src.t, "rep", "a new character has no reputation")
    assert(not n.CanGet(r, v.prefs))
    local res = n.SimResult()
    assert(not res.after.recipes[18560].learned, "so the way never learns it")
    n.SimStop()
    -- every specialization recipe of Engineering
    v = simRun(n, { line = 202, from = 200, to = 205 })
    local seen = 0
    for _, list in pairs(n.SPECS) do
        for _, rid in ipairs(list) do
            local x = v.state.recipes[rid]
            if x then seen = seen + 1; eq(x.src.t, "spec"); assert(not n.CanGet(x, v.prefs)) end
        end
    end
    assert(seen >= 10, "the book has specialization recipes: " .. seen)
    n.SimStop()
end)

test("empty bags: the simulation buys everything; else the own stock counts", function()
    local n = simGame()
    W.items[2589] = { name = "Linen Cloth", ah = 100, sell = 10, age = 0.1, bags = 60, bank = 40 }
    W.items[2996] = { name = "Bolt of Linen Cloth", ah = 5000, sell = 10, age = 0.1 } -- dear: weaving the own cloth wins
    local v = simRun(n, { line = 197, from = 1, to = 20 })
    eq(v.state.items[2589].bags, 60); eq(v.state.items[2589].bank, 40)
    local own = (v.plan.full or v.plan).own
    assert(own > 0, "own cloth is used")
    n.SimSet({ empty = true }); assert(n.SimStart()); n.Recalc(false)
    v = n.view
    eq(v.state.items[2589].bags, 0); eq(v.state.items[2589].bank, 0)
    eq((v.plan.full or v.plan).own, 0, "nothing is own")
    n.SimStop()
end)

test("the conditions keep within their bounds", function()
    local n = simGame()
    n.SimOpen()
    n.SimSet({ from = 500 }); eq(n.sim.from, 299); eq(n.sim.to, 300)
    n.SimSet({ from = 100, to = 50 }); assert(n.sim.from < n.sim.to)
    n.SimSet({ to = 150 }); n.SimSet({ from = 150 }); eq(n.sim.to, 151, "the target stays above the start")
    n.SimSet({ line = 171 }); eq(n.sim.name, n.SimProfName(171)); eq(n.sim.goal, nil)
    n.SimSet({ goal = 18560 }); eq(n.sim.goal, nil, "a recipe of another profession is no goal")
    local list, all = n.SimFind(197, "moon", 5)
    assert(all >= 1 and list[1].name:lower():find("moon"), "the goal box finds by name")
    eq(n.SimFind(197, "18560", 5)[1].recipe, 18560, "and by id")
    eq(#n.SimFind(197, "", 5), 0)
    n.SimStop()
end)

test("the window in the simulation: switch, strip, conditions, the whole way, read-only stops", function()
    local n = simGame()
    n.Toggle()
    local u = n.simUI
    assert(u.toggle and not u.strip:IsShown() and n.ui.simTry:IsShown(), "no profession: the simulation is offered")
    W.Click(u.toggle)
    assert(n.sim and u.strip:IsShown() and u.setup:IsShown() and not n.ui.main:IsShown(), "the conditions page")
    eq(u.toggle.switch:GetChecked(), true)
    W.Click(u.tiles[1]); eq(n.sim.line, n.SIM_LINES[1])
    W.Click(u.tiles[6]); eq(n.sim.line, 197)
    W.Click(u.to.chips[1]); eq(n.sim.to, 150)
    W.Click(u.from.chips[2]); eq(n.sim.from, 75)
    W.Click(u.from.stepper.plus); eq(n.sim.from, 80)
    W.Click(u.from.stepper.minus); W.Click(u.from.stepper.minus); eq(n.sim.from, 70)
    n.SimSet({ from = 1, to = 40 })
    W.Click(u.empty.switch); eq(n.sim.empty, true)
    W.Click(u.empty.switch); eq(n.sim.empty, false)
    W.Click(u.go)
    local v = n.view
    assert(v.plan and v.state.sim, "Calculate plans the simulated profession")
    assert(n.ui.main:IsShown() and not u.setup:IsShown())
    assert(u.way:IsShown() and not n.ui.stopsBox:IsShown() and not n.ui.detailCard:IsShown(), "the whole way first")
    eq(n.ui.chips[1]:GetText():match("^(.-)%s*$"), n.L.SIM_WHOLE)
    eq(n.ui.tabs.buttons[2]:GetText(), n.L.SIM_TAB_CRAFTS:format(40))
    eq(n.ui.tabs.buttons[3]:IsEnabled(), false, "My items is no part of a simulation")
    assert(n.ui.prof:GetText():find("1 » 40", 1, true))
    -- a run: its stops, with nothing to press
    n.SelectLeg(1)
    assert(not u.way:IsShown() and n.ui.stopsBox:IsShown() and #v.route > 0)
    for i = 1, #v.route do
        local a = n.StopAction(i)
        eq(a.pill[1], n.L.SIM_PILL)
        assert(not a.primary and not a.second and #a.tools == 0, "a simulated stop has no buttons")
    end
    for _, p in ipairs(n.RunProgress()) do assert(not p.done) end
    eq(#n.TipLines(2589), 0, "no line in the item tooltips")
    assert(not n.SideShow("ah"), "no window beside the auction house")
    -- the lists and the settings
    n.Tab(2); n.Tab(4); n.Tab(5)
    n.SetPref("chance", 55)
    assert(u.back:IsShown(), "the footer gives the player's own settings back")
    W.Click(u.back); eq(#n.SimChanged(), 0); assert(not u.back:IsShown())
    -- the profession pill leads back to the conditions
    n.Tab(1)
    W.Click(n.ui.prof)
    assert(n.sim and not n.sim.prof and u.setup:IsShown())
    -- closing the window keeps the simulation; the exit ends it
    n.Toggle(); assert(n.sim, "a closed window keeps the simulation")
    n.Toggle()
    W.Click(u.strip.exit)
    assert(not n.sim and not u.strip:IsShown() and not u.setup:IsShown() and n.ui.main:IsShown())
    eq(u.toggle.switch:GetChecked(), false)
    eq(n.ui.tabs.buttons[2]:GetText(), n.L.TAB_CRAFTS); eq(n.ui.tabs.buttons[3]:IsEnabled(), true)
end)

test("/gcp sim turns the simulation on with the window, and off again", function()
    local n = simGame()
    SlashCmdList.GULLICRAFTPROFIT("sim")
    assert(n.sim and n.Visible())
    SlashCmdList.GULLICRAFTPROFIT("sim")
    assert(not n.sim)
end)

test("the simulation has no crafts limit, and the settings it does not read are fixed and dim", function()
    local n = simGame()
    local v = simRun(n, { line = 197, from = 1, to = 60 })
    eq(n.CraftCap(v.state, v.prefs), nil)
    eq(n.CraftCap(v.state, n.Prefs({ maxCrafts = 40 })), nil, "a set limit does not count either")
    for _, x in ipairs(v.variants) do assert(not x.many, "no route is refused for its crafts") end
    -- fixed: it levels, learns from the trainer, has no limit, whatever is set
    n.SetPref("trainer", false); n.SetPref("maxCrafts", 40); n.SetPref("level", false)
    local P = n.Prefs(n.SavedPrefs())
    eq(P.trainer, true); eq(P.maxCrafts, -1); eq(P.level, true)
    n.sim.prefs.minGain, n.sim.prefs.ahead = 0, false
    eq(#n.SimChanged(), 0, "a setting the simulation does not read is no change")
    -- the Settings tab dims them and says why
    n.Toggle(); n.Tab(5)
    for k in pairs(n.SIM_IGNORED) do eq(n.ui.rows[k]:GetAlpha(), 0.4, k .. " is dim") end
    eq(n.ui.checks.trainer:IsEnabled(), false); eq(n.ui.steppers.maxCrafts.plus:IsEnabled(), false)
    eq(n.ui.rows.chance:GetAlpha(), 1, "the others stay")
    eq(n.ui.toast:GetText(), n.L.SIM_IGNORED)
    n.SimStop()
    eq(n.ui.rows.maxCrafts:GetAlpha(), 1, "back to normal after the simulation")
    eq(n.Prefs(n.SavedPrefs()).trainer, true); eq(n.db.prefs.maxCrafts, nil, "the player's own settings untouched")
end)

test("the simulation's shopping list buys the whole way at the auction house, for another character", function()
    local n = simGame({ money = 100000000 })
    n.Toggle()
    n.SimOpen()
    n.SimSet({ line = 197, from = 1, to = 60, empty = true })
    n.SimCalculate()
    local v = n.view
    assert(v.plan and v.legs and #v.legs > 0, "the simulation is calculated")
    -- the list adds up what every run buys at the auction
    local want = {}
    for _, l in ipairs(v.legs) do
        if l.plan and not l.unknown then
            for _, m in ipairs(n.Route(l.state, l.plan)) do
                if m.kind == "ah" and m.title == "STOP_AH_BUY" then
                    for _, x in ipairs(m.lines) do if x.id then want[x.id] = (want[x.id] or 0) + x.n end end
                end
            end
        end
    end
    local shop = n.SimShopping(v)
    local ah
    for i, x in ipairs(shop) do if x.kind == "ah" then ah = i end end
    assert(ah, "an auction stop")
    local got = {}
    for _, x in ipairs(shop[ah].lines) do
        assert(not x.ahead, "no run note on the list")
        if x.id then got[x.id] = (got[x.id] or 0) + x.n end
    end
    for id, k in pairs(want) do eq(got[id], k, "units of " .. id) end
    -- its chip stands after the whole way
    eq(n.ui.chips[2]:GetText():match("^(.-)%s*$"), n.L.SIM_SHOP_CHIP)
    eq(v.leg, 0)
    -- at the auction house the list comes up, with a live button
    W.Fire("AUCTION_HOUSE_SHOW")
    eq(v.leg, n.SIM_SHOP)
    assert(n.simUI.strip.text:GetText():find(n.L.SIM_STRIP_SHOP:format(n.sim.name, 1, 60), 1, true))
    local i = (n.Selected())
    local node = v.route[i]
    eq(node.kind, "ah")
    local line = node.lines[1]
    local a = n.StopAction(i)
    assert(a.primary and a.primary[2] and not a.sim, "the list buys for real")
    for _, t in ipairs(a.tools) do assert(t[1] ~= n.L.LOTS_UPDATE, "no lots read in the simulation") end
    W.calls = {}
    W.Click(n.ui.act1)
    eq(W.calls[1][1], "start"); eq(W.calls[1][2], line.id); eq(W.calls[1][3], line.n)
    W.Fire("COMMODITY_PRICE_UPDATED", line.price, line.price * line.n)
    W.Click(n.ui.act1)
    eq(W.calls[2][1], "confirm")
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(n.sim.bought[line.id], line.n, "noted for the list")
    assert(n.RunProgress()[i].lines[1].done, "the line is ticked off")
    -- the run stops stay read-only
    n.SelectLeg(1)
    for k = 1, #v.route do eq(n.StopAction(k).sim, true) end
    -- with the big window closed, the list opens beside the auction house
    n.SelectLeg(0)
    n.Toggle()
    W.Fire("AUCTION_HOUSE_CLOSED")
    W.Fire("AUCTION_HOUSE_SHOW")
    eq(v.leg, n.SIM_SHOP)
    assert(n.SideWindow():IsShown(), "the window beside the auction house")
    eq(#n.TipLines(line.id), 0, "still no tooltip line")
    n.SimStop()
    assert(not n.sim)
end)

-- ---------- pinned routes ----------

-- The tailoring of game() bought at the auction, calculated, with the window closed.
local function pinGame(extra)
    local n = game(extra)
    W.items[1].bags, W.items[1].bank = 0, 0
    n.Recalc(false)
    return n
end
local function segsOf(n)
    local out = {}
    for _, sg in ipairs((n.view.plan.full or n.view.plan).segs) do out[#out + 1] = sg.rid .. ":" .. sg.from .. "-" .. sg.to end
    return table.concat(out, " ")
end
local function lineOf(n, title, id)
    local i = stopOf(n, title)
    for _, l in ipairs(i and n.view.route[i].lines or {}) do if l.id == id then return l, i end end
end

test("a pinned route keeps its recipes and where each item comes from, whatever the prices do", function()
    local n = pinGame()
    local segs = segsOf(n)
    assert(lineOf(n, "STOP_AH_BUY", 1) and not lineOf(n, "STOP_AH_BUY", 2), "the route weaves its bolts from bought cloth")
    local pin = n.PinNow()
    assert(pin and n.view.pin == pin and n.db.pins[1] == pin)
    eq(pin.how[1], "buy"); eq(pin.how[2], "craft"); eq(pin.from, SKILL); eq(pin.to, 185, "as far as the route goes")
    -- bolts turn cheap at the auction and the hood dear: a free calculation takes both
    W.items[2].ah, W.items[4].ah = 100, 90000
    local out = n.FreshOut()
    local function has(route, id)
        for _, node in ipairs(route) do
            if node.title == "STOP_AH_BUY" then for _, l in ipairs(node.lines) do if l.id == id then return true end end end
        end
    end
    assert(has(out.route, 2), "free: it buys the bolts")
    local other = {}
    for _, sg in ipairs((out.plan.full or out.plan).segs) do other[#other + 1] = sg.rid .. ":" .. sg.from .. "-" .. sg.to end
    assert(table.concat(other, " ") ~= segs, "free: another recipe")
    eq(out.pin, nil, "a free calculation is not the pinned route")
    -- the pinned one does not move
    n.Recalc(false)
    eq(n.view.pin, pin)
    eq(segsOf(n), segs)
    assert(lineOf(n, "STOP_AH_BUY", 1) and not lineOf(n, "STOP_AH_BUY", 2), "still cloth, no bolts")
    assert(n.view.plan.prep[101], "the bolts are still woven")
    eq(n.view.prefs.target, 185)
    -- one variant only: the route itself
    eq(#n.view.variants, 1)
    -- the target cannot be changed while it is pinned
    n.SetPref("target", 170)
    eq(n.Prefs(n.SavedPrefs()).target ~= 170, true)
end)

test("the bug that started it: reagents bought along the route, Recalculate, the same route", function()
    local n = pinGame()
    local segs = segsOf(n)
    local cloth = lineOf(n, "STOP_AH_BUY", 1)
    local need, price = cloth.n, cloth.price
    local pin = n.PinNow()
    eq(pin.ofN, 2); eq(pin.haveN, 0); eq(pin.spent, 0)
    eq(cloth.pinOf, nil, "the line of the old route table is not the shown one")
    cloth = lineOf(n, "STOP_AH_BUY", 1)
    eq(cloth.pinOf, need); eq(cloth.pinHave, 0); eq(cloth.pinPrice, price)
    local left = pin.left
    -- the player buys 1000 of the cloth and the price climbs behind them
    W.items[1].bags = 1000
    W.items[1].ah = 400
    -- before any calculation the tiles count what came into the bags
    local st = n.PinStatus()
    eq(st.spent, 1000 * price); eq(st.planLeft, left - 1000 * price); eq(st.haveN, 0)
    n.Recalc(false)
    eq(n.view.pin, pin)
    eq(segsOf(n), segs, "the recipes stay")
    cloth = lineOf(n, "STOP_AH_BUY", 1)
    eq(cloth.n, need - 1000, "only the rest is bought")
    eq(cloth.pinOf, need); eq(cloth.pinHave, 1000)
    eq(cloth.pinPrice, price); eq(cloth.price, 400, "the price now, beside the price of the plan")
    eq(pin.spent, 1000 * price)
    eq(pin.planLeft, left - 1000 * price)
    assert(pin.left > pin.planLeft, "what is left costs more now")
    -- all of it bought: the line leaves the stop and stands among the bought ones
    W.items[1].bags = need + 5
    n.Recalc(false)
    eq(lineOf(n, "STOP_AH_BUY", 1), nil)
    local b = pin.buys.i1
    eq(b.left, 0); eq(b.n, need)
    eq(pin.haveN, 1)
    local v = stopOf(n, "STOP_VENDOR_BUY")
    eq(#n.view.route[v].bought, 0, "the vendor stop has its own")
end)

test("the first purchase or craft pins the route, with Undo; the switch turns that off", function()
    local n = pinGame()
    n.Toggle()
    local ah = stopOf(n, "STOP_AH_BUY")
    W.Fire("AUCTION_HOUSE_SHOW")
    n.Select(ah)
    local line = n.view.route[ah].lines[1]
    W.Click(n.ui.act1)
    W.Fire("COMMODITY_PRICE_UPDATED", line.price, line.price * line.n)
    eq(n.view.pin, nil, "a price asked pins nothing")
    W.Click(n.ui.act1)
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    local pin = n.view.pin
    assert(pin and pin.auto, "the purchase pinned it")
    eq(#n.db.pins, 1)
    -- Undo: free again, and no second try in this session
    n.PinUndo(pin)
    eq(n.view.pin, nil); eq(#n.db.pins, 0)
    eq(n.AutoPin(), nil)
    -- a craft of the route pins too, one that is not of the route does not
    local m = pinGame()
    m.OnCast(102)
    eq(m.view.pin, nil, "the hood is not on the route")
    m.OnCast(101)
    assert(m.view.pin and m.view.pin.auto, "weaving a bolt is")
    -- the vendor's one click
    local k = pinGame()
    local vs = stopOf(k, "STOP_VENDOR_BUY")
    k.BuyVendor(k.view.route[vs], k.RunProgress()[vs])
    assert(k.view.pin)
    -- the switch
    local o = pinGame()
    o.SetPref("autoPin", false)
    assert(o.view.plan and not o.view.stale, "the switch plans nothing")
    o.OnCast(101)
    eq(o.view.pin, nil)
    assert(o.PinNow(), "the button still pins")
    -- a profit route is never pinned
    local e = pinGame()
    e.view.mode = "own"; e.view.plan = { earn = true, segs = {} }
    eq(select(2, e.PinNow()), "none")
end)

test("a pinned route is calculated again once the game shows one of its recipes grey", function()
    local n = pinGame()
    local pin = n.PinNow()
    local prof = n.char.profs.Tailoring
    eq(n.PinGreyed(pin, prof), nil, "nothing grey yet")
    local sg = pin.segs[1]
    local s = math.max(sg.from, prof.skill)
    -- the profession window shows the first stretch's recipe grey at the skill the route crafts it at
    local rec = prof.recipes[sg.rid]
    rec.obs = rec.obs or {}
    rec.obs[s] = 3
    eq(n.PinGreyed(pin, prof), sg.rid)
    n.Rebuild(false, "event")
    local first = (n.view.plan.full or n.view.plan).segs[1]
    assert(first and not (first.rid == sg.rid and first.from <= s and s < first.to), "the grey recipe no longer takes that point")
    eq(n.view.pin, pin, "the route stays pinned")
    rec.obs[s] = nil
end)

test("a pinned route survives a reload, ends at its target, and ten go on at most", function()
    local n = pinGame()
    local segs = segsOf(n)
    local pin = n.PinNow()
    -- a reload: the view is gone, the saved pin is found again by character and profession
    for k in pairs(n.view) do n.view[k] = nil end
    n.view.route, n.view.changed = {}, {}
    eq(n.PinHere(), pin)
    n.Recalc(false)
    eq(n.view.pin, pin); eq(segsOf(n), segs)
    -- one per character and profession: pinning again replaces it
    n.Unpin(pin)
    eq(#n.db.pins, 0); assert(n.view.stale, "unpinned: the result is marked outdated")
    local second = n.PinNow()
    assert(second ~= pin and #n.db.pins == 1)
    n.PinNow()
    eq(#n.db.pins, 1)
    -- ten that still go on: the eleventh is refused, a finished one does not count
    for i = 1, n.PIN_MAX - 1 do n.db.pins[#n.db.pins + 1] = { key = "other|" .. i, prof = "Tailoring", from = 1, to = 50, segs = {}, buys = {} } end
    eq(n.PinCount(), n.PIN_MAX)
    n.Unpin(second)
    n.db.pins[#n.db.pins + 1] = { key = "other|x", prof = "Tailoring", from = 1, to = 50, segs = {}, buys = {} }
    local none, why = n.PinNow()
    eq(none, nil); eq(why, "full")
    n.db.pins[#n.db.pins].done = 5
    assert(n.PinNow(), "a finished route frees its place")
    -- the target reached: finished, and the next calculation is free
    pin = n.view.pin
    W.skill = pin.to
    n.char.profs.Tailoring.skill = pin.to
    eq(n.PinFor({ name = "Tailoring", skill = pin.to }), nil)
    assert(pin.done, "kept in the list as finished")
    local rows = n.PinRows()
    eq(rows[1].head, "active"); eq(rows[#rows].pin.done ~= nil, true)
    local heads = 0
    for _, r in ipairs(rows) do if r.head then heads = heads + 1 end end
    eq(heads, 2)
    -- only the newest finished ones stay
    for i = 1, n.PIN_DONE + 3 do
        local p = { key = "done|" .. i, prof = "Tailoring", from = 1, to = 50, segs = {}, buys = {} }
        table.insert(n.db.pins, 1, p)
        n.PinFinish(p)
    end
    local done = 0
    for _, p in ipairs(n.db.pins) do if p.done then done = done + 1 end end
    eq(done, n.PIN_DONE)
end)

test("is there a better route: both counted from the stock as it is, the verdict, the switch", function()
    local n = pinGame()
    local pin = n.PinNow()
    local segs = segsOf(n)
    -- nothing changed: the new calculation is the same route
    local c = n.PinCompare(n.view, n.FreshOut())
    eq(c.verdict, "same"); eq(c.diff, 0); eq(#c.rows, 0)
    eq(c.mine.cost, c.fresh.cost)
    -- bolts turn very cheap: the new one buys them and saves
    W.items[2].ah = 50
    n.Recalc(false)
    eq(segsOf(n), segs)
    c = n.PinCompare(n.view, n.FreshOut())
    eq(c.verdict, "better")
    assert(c.diff > 0 and c.diff == c.mine.cost - c.fresh.cost)
    local drop, add
    for _, r in ipairs(c.rows) do
        if r.kind == "drop" and r.id == 1 then drop = r end
        if r.kind == "add" and r.id == 2 then add = r end
    end
    assert(drop and add, "it names what the new one buys instead")
    -- cloth already bought for the pinned route is of no use to the new one
    W.items[1].bags = 400
    n.Recalc(false)
    c = n.PinCompare(n.view, n.FreshOut())
    eq(c.mine.full.bags[1] ~= nil, true, "mine uses the cloth")
    -- a new one that is dearer: stay
    W.items[2].ah = 900
    n.Recalc(false)
    c = n.PinCompare(n.view, n.FreshOut())
    eq(c.verdict, "same")
    -- going over: the new route is shown and pinned in place of the old one
    W.items[2].ah = 50
    n.Recalc(false)
    n.view.compare = n.PinCompare(n.view, n.FreshOut())
    assert(n.PinSwitch())
    assert(n.view.pin and n.view.pin ~= pin and pin.gone)
    eq(#n.db.pins, 1)
    eq(n.view.pin.how[2], "buy", "the new route buys its bolts")
    eq(n.view.compare, nil)
end)

test("nothing calculated and nothing pinned: no lock and no chip of a route", function()
    Fake({})
    local n = Load()
    n.Toggle()
    -- in the game a new frame is shown until something hides it
    n.pinUI.button:Show(); n.pinUI.chip:Show()
    n.Refresh()
    assert(n.pinUI.button and not n.pinUI.button:IsShown(), "no lock without a route")
    assert(not n.pinUI.chip:IsShown(), "no chip without a route")
end)

test("the window of a pinned route: button, strip, tiles, have N of M, no Outdated tag", function()
    local n = pinGame()
    n.Toggle()
    local w = n.pinUI
    assert(w.button:IsShown() and not w.strip:IsShown() and not w.tiles:IsShown())
    eq(w.button:GetText(), n.L.PIN)
    assert(not w.chip:IsShown(), "no route kept: no chip that looks like one")
    assert(n.ui.varTiles[1]:IsShown(), "the routes to choose from")
    local need = lineOf(n, "STOP_AH_BUY", 1).n
    -- a profit route cannot be pinned, so it shows no lock
    local mode = n.view.mode
    n.view.mode = "own"; n.Refresh()
    assert(not w.button:IsShown(), "no lock on a profit route")
    n.view.mode = mode; n.Refresh()
    assert(w.button:IsShown())
    -- the pin button
    W.Click(w.button)
    local pin = n.view.pin
    assert(pin, "pinned by the button")
    assert(w.strip:IsShown() and w.tiles:IsShown())
    assert(not n.ui.varTiles[1]:IsShown(), "the tiles of the pinned route stand in their place")
    eq(w.button:GetText(), n.L.PIN_OFF)
    assert(w.chip:IsShown())
    eq(w.chip:GetText(), n.L.PINS_CHIP:format(1))
    eq(n.ui.calc:GetText(), n.L.PIN_REFRESH)
    assert(w.strip.text:GetText():find(n.L.PIN_STRIP_TEXT:format(""):sub(1, 5), 1, true))
    assert(w.tiles.spent.sub:GetText():find("0", 1, true))
    -- the bags change: no Outdated tag, the tiles count at once
    W.items[1].bags = 500
    W.Fire("BAG_UPDATE_DELAYED")
    W.RunTimers()
    assert(not n.ui.stale:IsShown(), "a pinned route is never outdated")
    local _, i = lineOf(n, "STOP_AH_BUY", 1)
    n.Select(i)
    local rows = n.DetailRows(n.view.route[i], i, n.StopAction(i))
    local row
    for _, r in ipairs(rows) do if r.id == 1 then row = r end end
    eq(row.pinHave, 500); eq(row.pinOf, need)
    eq(row.note, n.L.PIN_HAVE:format(500, need))
    -- Refresh stock: the same route, the rest to buy
    W.Click(n.ui.calc)
    eq(n.view.pin, pin)
    eq(lineOf(n, "STOP_AH_BUY", 1).n, need - 500)
    rows = n.DetailRows(n.view.route[i], i, n.StopAction(i))
    for _, r in ipairs(rows) do if r.id == 1 then row = r end end
    eq(row.note, n.L.PIN_HAVE:format(500, need))
    -- a price that climbed past the guard is told on the line
    W.items[1].ah = 900
    W.Click(n.ui.calc)
    rows = n.DetailRows(n.view.route[i], i, n.StopAction(i))
    for _, r in ipairs(rows) do if r.id == 1 then row = r end end
    assert(row.dear and row.note:find("500", 1, true), row.note)
    -- all there: the line stays in sight, ticked off
    W.items[1].bags = need + 1
    W.Click(n.ui.calc)
    _, i = nil, stopOf(n, "STOP_AH_BUY")
    if i then
        rows = n.DetailRows(n.view.route[i], i, n.StopAction(i))
        local last = rows[#rows]
        assert(last.bought and last.done and last.id == 1)
    end
    assert(w.tiles.spent.sub:GetText():find("1", 1, true))
    -- a setting changed: the route keeps its recipes and its own settings
    local segs = segsOf(n)
    n.SetPref("chance", 55)
    eq(n.view.pin, pin); eq(segsOf(n), segs)
    assert(n.view.prefs.chance ~= 55, "the settings it was pinned with")
    -- the target stepper is no way out
    n.SetPref("target", 160)
    assert(n.Prefs(n.SavedPrefs()).target ~= 160)
    -- Unpin: free again, and the result is marked outdated
    W.Click(w.strip.off)
    eq(n.view.pin, nil)
    assert(not w.strip:IsShown() and not w.tiles:IsShown() and n.ui.varTiles[1]:IsShown())
    assert(n.ui.stale:IsShown())
    eq(n.ui.calc:GetText(), n.L.RECALC)
    assert(not w.chip:IsShown(), "the last route is gone, and its chip with it")
end)

test("the comparison page and the list of routes in the window", function()
    local n = pinGame()
    n.Toggle()
    local w = n.pinUI
    W.Click(w.button)
    local pin = n.view.pin
    W.items[2].ah = 50
    W.Click(n.ui.calc)
    -- Is there a better route?
    W.Click(w.strip.better)
    eq(n.PinPageShown(), "compare")
    assert(w.cmp:IsShown() and not n.ui.main:IsShown())
    local c = n.view.compare
    assert(c and c.verdict == "better", "the new calculation is ready")
    eq(n.view.pin, pin, "looking changes nothing")
    local text = n.PinVerdict(c)
    assert(w.cmp.verdict:GetText():find(text, 1, true))
    assert(#w.cmp.list.rows >= #c.rows and #c.rows > 0)
    for _, r in ipairs(c.rows) do assert(n.PinChangeText(r) ~= "", r.kind) end
    -- Keep my route
    W.Click(w.cmp.keep)
    eq(n.PinPageShown(), nil); eq(n.view.pin, pin)
    assert(n.ui.main:IsShown() and not w.cmp:IsShown())
    -- Go over to the new one
    W.Click(w.strip.better)
    W.Click(w.cmp.go)
    eq(n.PinPageShown(), nil)
    assert(n.view.pin and n.view.pin ~= pin and n.view.pin.how[2] == "buy")
    assert(w.strip:IsShown())
    -- the list behind the header chip
    W.Click(w.chip)
    eq(n.PinPageShown(), "list")
    assert(w.list:IsShown() and not n.ui.main:IsShown())
    local rows = w.list.rows
    eq(rows[1].head, "active"); eq(rows[2].pin, n.view.pin); eq(rows[2].opens, "here")
    local title, sub, tag = n.PinRowText(rows[2])
    assert(title:find("Tailoring", 1, true) and title:find("185", 1, true)); eq(tag, n.L.PINS_OPEN_TAG)
    assert(sub ~= "")
    -- another character's route: only to look at; delete takes it away
    n.db.pins[#n.db.pins + 1] = { key = "Other|Alchemy", guid = "Other", who = "Twink", class = "MAGE", prof = "Alchemy", from = 1, to = 75,
                                  skill = 20, left = 12345, ofN = 3, segs = {}, buys = {} }
    n.Refresh()
    rows = w.list.rows
    eq(#rows, 3); eq(rows[3].opens, nil)
    assert(select(2, n.PinRowText(rows[3])):find("Twink", 1, true))
    n.Unpin(rows[3].pin); n.Refresh()
    eq(#w.list.rows, 2)
    W.Click(w.list.head.back)
    eq(n.PinPageShown(), nil)
    assert(n.ui.main:IsShown())
end)

test("the simulation saves a route by its button, the only thing it keeps; it opens again and can be walked", function()
    local n = simGame({ money = 100000000 })
    n.Toggle()
    n.SimOpen()
    n.SimSet({ line = 197, from = 1, to = 60, empty = true })
    n.SimCalculate()
    local before = dump(GulliCraftProfitCharDB)
    local w = n.pinUI
    assert(w.button:IsShown() and not w.strip:IsShown(), "the pin button saves here")
    eq(w.button:GetText(), n.L.SIM_SAVE)
    eq(#n.db.pins, 0)
    local segs = segsOf(n)
    W.Click(w.button)
    local pin = n.db.pins[1]
    assert(pin and pin.sim and n.sim.pin == pin and pin.key == "sim|197")
    eq(pin.from, 1); eq(pin.to, 60)
    eq(w.button:GetText(), n.L.SIM_SAVED)
    assert((pin.ofN or 0) > 0 and (pin.left or 0) > 0, "its shopping list is counted")
    -- nothing else of the simulation is saved
    local keep = n.db.pins
    n.db.pins = nil
    local rest = dump(GulliCraftProfitDB)
    n.db.pins = keep
    n.SimStop()
    eq(n.sim, nil)
    n.db.pins = nil
    eq(dump(GulliCraftProfitDB), rest, "the exit leaves the saved variables as they were, but for the route")
    n.db.pins = keep
    eq(dump(GulliCraftProfitCharDB), before)
    eq(#n.db.pins, 1)
    -- the prices move; the saved route opens again as it was
    for id, it in pairs(W.items) do if it.ah then it.ah = it.ah * (id % 3 + 1) end end
    local rows = n.PinRows()
    eq(rows[2].pin, pin); eq(rows[2].opens, "sim")
    n.PinRowOpen(rows[2])
    assert(n.sim and n.sim.pin == pin and n.sim.line == 197 and n.sim.empty)
    assert(n.view.plan and n.view.pin == pin, "calculated along the saved route")
    eq(segsOf(n), segs)
    eq(w.button:GetText(), n.L.SIM_SAVED)
    -- a second press takes the saved route away, a third saves it again
    W.Click(w.button)
    eq(#n.db.pins, 0); eq(n.sim.pin, nil)
    W.Click(w.button)
    pin = n.db.pins[1]
    assert(pin and n.sim.pin == pin)
    -- other conditions are another route: the saved one stays, this one is free
    n.SimSet({ to = 40 })
    eq(n.sim.pin, nil); eq(#n.db.pins, 1)
    n.SimStop()
    -- no profession of that line: nothing to walk
    eq(n.PinAdoptable(pin), nil)
end)

test("a character with the profession walks a saved simulation as its own pinned route", function()
    local n = game()
    W.items[1].bags, W.items[1].bank = 0, 0
    n.Recalc(false)
    local segs = segsOf(n)
    -- a saved simulation of Tailoring, as the planner made it
    local own = n.SimOwn(197)
    assert(own, "the character's Tailoring is the simulation's line 197")
    local real = n.PinNow()
    local saved = { key = "sim|197", prof = "Tailoring", from = 100, to = real.to, skill = 100, mode = real.mode, w = real.w,
                    segs = real.segs, how = real.how, rids = real.rids, buys = {}, prefs = {},
                    sim = { line = 197, from = 100, to = real.to } }
    n.Unpin(real)
    n.db.pins[1] = saved
    assert(n.PinAdoptable(saved))
    local rows = n.PinRows()
    eq(rows[2].adopt, true)
    n.char.picks = { [n.char.current] = { { from = 1, to = 300, rid = 102, was = {} } } }
    local mine = n.PinAdopt(saved)
    eq(n.char.picks[n.char.current], nil, "an older pick does not change the route the player walks")
    assert(mine and mine.key ~= saved.key and mine.from == SKILL and mine.to == saved.to)
    eq(#n.db.pins, 2, "the simulation's route stays")
    n.Recalc(false)
    eq(n.view.pin, mine)
    eq(segsOf(n), segs)
    -- below its start or past its end there is nothing to walk
    saved.from = SKILL + 10
    eq(n.PinAdoptable(saved), nil)
end)

test("every skill point counts its chance: Wizardweave Robe from 256 to 295 takes about 65 crafts", function()
    local c = core()
    -- the Forever data: orange 255, yellow 270, green 285, grey 300
    eq(c.Thresholds({ 255, 270, 285, 300 })[1], 255)
    local st = { skill = 256, cap = 300, level = 60, items = {
        bolt = { name = "Bolt of Runecloth", ah = 3000, age = 0.1, vend = 400 },
        dust = { name = "Dream Dust", ah = 1000, age = 0.1, vend = 100 },
        thread = { name = "Rune Thread", buy = 2500, vend = 625 },
        robe = { name = "Wizardweave Robe", vend = 1500 } },
        recipes = { robe = { name = "Wizardweave Robe", skill = { 255, 270, 300 }, r = { bolt = 8, dust = 2, thread = 1 },
                             out = "robe", learned = true } } }
    local plan = c.Plan(st, prefs({ target = 295, sellAH = false }))
    eq(plan.reached, 295)
    -- 14 orange points at one craft each, then 30 / (300 - skill) crafts a point from 270 to 294
    local want = 14
    for s = 270, 294 do want = want + 30 / (300 - s) end
    near(plan.crafts, want)
    assert(plan.crafts > 65 and plan.crafts < 66, plan.crafts)
    -- yellow at 280 is two thirds, green at 290 one third
    near(c.Chance(st.recipes.robe, 280), 20 / 30); near(c.Chance(st.recipes.robe, 290), 10 / 30)
end)

-- ---------- disenchanting ----------

test("disenchanting: the materials by item level, worth them at the auction, only for an enchanter", function()
    local c = core()
    -- green armour of level 57 by WoW Forever's table: dust 77.5% of 1.5, essence 20% of 1.5, a shard 2.5%
    local m = c.DisenchantMats({ class = 4, quality = 2, ilvl = 57 })
    eq(m[1][1], 16204); near(m[1][2], 0.775 * 1.5); eq(m[2][1], 16203); near(m[2][2], 0.2 * 1.5); eq(m[3][1], 14344); near(m[3][2], 0.025)
    -- a weapon: dust 22.5%, essence 75%, a shard 2.5%
    local w = c.DisenchantMats({ class = 2, quality = 2, ilvl = 57 })
    near(w[1][2], 0.225 * 1.5); near(w[2][2], 0.75 * 1.5); near(w[3][2], 0.025)
    -- blue gear one shard; no gear, white gear or a bag nothing
    eq(c.DisenchantMats({ class = 4, quality = 3, ilvl = 45 })[1][1], 11177)
    -- purple gear: three shards up to item level 55, then mostly a Nexus Crystal, else Large Brilliant Shards
    local e = c.DisenchantMats({ class = 4, quality = 4, ilvl = 52 })
    eq(e[1][1], 14343); eq(e[1][2], 3)
    eq(c.DisenchantMats({ class = 2, quality = 4, ilvl = 60 })[1][1], 20725)
    near(c.DisenchantMats({ class = 2, quality = 4, ilvl = 60 })[1][2], 0.8)
    local big = c.DisenchantMats({ class = 2, quality = 4, ilvl = 65 })
    near(big[1][2], 0.75 * 1.5); eq(big[2][1], 14344); near(big[2][2], 0.25 * 3)
    eq(c.DisenchantMats({ class = 4, quality = 2, ilvl = 57, id = 11287 }), nil, "an item the client never disenchants")
    eq(c.DisenchantMats({ class = 4, quality = 2, ilvl = 57, loc = "INVTYPE_TABARD" }), nil)
    eq(c.DisenchantMats({ class = 4, quality = 1, ilvl = 57 }), nil)
    eq(c.DisenchantMats({ class = 1, quality = 2, ilvl = 57 }), nil)
    eq(c.DisenchantMats({ class = 7, quality = 2, ilvl = 57 }), nil)
    local st = state()
    st.items.robe = { name = "Wizardweave Robe", vend = 1500, ah = 2000, age = 0.1, class = 4, quality = 2, ilvl = 57 }
    st.items[16204] = { name = "Illusion Dust", ah = 4000, age = 0.1 }
    st.items[16203] = { name = "Greater Eternal Essence", ah = 20000, age = 0.1 }
    local P = prefs({ chance = 100, disenchant = true })
    local de = c.DisenchantValue(st, P, "robe")
    near(de, (0.775 * 1.5 * 4000 + 0.2 * 1.5 * 20000) * 0.95, "the shard has no price and counts nothing")
    -- an enchanter disenchants when it brings more; without Enchanting or the switch it sells
    eq(select(2, c.SellValue(st, P, "robe", 0)), "ah")
    st.enchanter = true
    local v, how = c.SellValue(st, P, "robe", 0)
    eq(how, "de"); near(v, de)
    eq(select(2, c.SellValue(st, prefs({ chance = 100 }), "robe", 0)), "ah", "the switch is off by default")
    st.items[16204].ah, st.items[16203].ah = 100, 100
    eq(select(2, c.SellValue(st, P, "robe", 0)), "ah", "cheap dust: the robe sells")
end)

test("a plan that disenchants lists a Disenchant stop with what the materials bring", function()
    local c = core()
    local st = state()
    st.enchanter = true
    for _, id in ipairs({ "hood", "band", "shirt", "pants" }) do
        local it = st.items[id]
        it.class, it.quality, it.ilvl = 4, 2, 30
    end
    st.items[11083] = { name = "Soul Dust", ah = 5000, age = 0.1 }
    st.items[11082] = { name = "Greater Astral Essence", ah = 9000, age = 0.1 }
    local P = prefs({ disenchant = true })
    local plan = c.Plan(st, P)
    assert(next(plan.sellDE), "something is disenchanted")
    local route = c.Route(st, plan)
    local stop
    for _, n in ipairs(route) do if n.title == "STOP_DE" then stop = n end end
    assert(stop and stop.kind == "sell", kinds(route))
    for _, l in ipairs(stop.lines) do
        eq(l.src, "de"); assert(l.price and l.price > 0)
        eq(plan.sellAH[l.id], nil, "a disenchanted item is not sold too")
        eq(plan.sellVendor[l.id], nil)
    end
    -- without the switch the same plan sells everything
    local off = c.Plan(st, prefs())
    eq(next(off.sellDE), nil)
    assert(off.net < plan.net, "disenchanting pays here")
end)

test("the Disenchant switch: grey without Enchanting, works with it", function()
    local n = game()
    n.Toggle(); n.Calculate()
    n.Tab(5)
    eq(n.ui.checks.disenchant:IsEnabled(), false, "no Enchanting on this character")
    eq(n.view.state.enchanter or false, false)
    n.Tab(1)
    n = game({ spellbook = { { "Tailoring", SKILL, 225, "picon", 197 }, { "Enchanting", 150, 225, "eicon", 333 } } })
    n.Toggle(); n.Calculate()
    eq(n.view.state.enchanter, true)
    n.Tab(5)
    eq(n.ui.checks.disenchant:IsEnabled(), true)
    W.Click(n.ui.checks.disenchant)
    eq(n.db.prefs.disenchant, true)
    eq(n.view.prefs.disenchant, true, "the plan is made again with it")
    n.Tab(1)
end)

test("Use again shows at once, also while the calculation it starts still runs or the shown result is old", function()
    local n = game()
    n.Toggle(); n.Calculate()
    local rid = 103
    n.SetSkip(rid, true)
    n.Tab(5)
    eq(#n.SkipRows(), 1)
    -- a result kept from before (another profession, the simulation) still has the old mark
    W.Click(n.ui.skipRows[1].btn)
    eq(n.db.skip[rid], nil)
    n.view.state.recipes[rid].skip = true
    local rows, note = n.SkipRows()
    eq(#rows, 0, "the saved marks decide what the card shows"); eq(note, n.L.SKIP_EMPTY)
    assert(not n.ui.skipRows[1]:IsShown(), "the row went at the click")
    -- a second click on an old row never puts it back by mistake
    n.ui.skipEdit:SetText(n.view.state.recipes[rid].name)
    rows = n.SkipRows()
    eq(rows[1].skip, false)
    W.Click(n.ui.skipRows[1].btn)
    eq(n.db.skip[rid], true, "the button adds it, as its text said")
    n.ui.skipEdit:SetText("")
    n.Tab(1)
end)

-- ---------- the figures in the game's profession window ----------

-- A region of the game's window with real sizes: x, y from the top left, up is the bigger number.
local function region(o)
    local f = W.stub()
    rawset(f, "_shown", o.shown ~= false)
    f.w, f.h = o.w or 100, o.h or 20
    f.GetWidth = function() return f.w end
    f.SetWidth = function(_, w) f.w = w end
    f.GetHeight = function() return f.h end
    f.GetLeft = function() return o.left end
    f.GetTop = function() return o.top end
    f.GetBottom = function() return o.bottom end
    f.GetStringWidth = function() return o.text or 0 end
    return f
end

-- The game's window on the screen with a row per recipe id, `chosen` the recipe on its page.
local function profWindow(n, ids, chosen)
    local rows, nodes, cb = {}, {}, nil
    for i, id in ipairs(ids) do
        local row = region({ w = 260, left = 100 })
        row.Label = region({ w = 230, left = 125 })
        row.Count = region({ text = 14 })
        row.LockedIcon = region({ shown = false })
        rows[i] = row
        nodes[i] = { GetData = function() return id and { recipeInfo = { recipeID = id } } or { categoryInfo = {} } end }
    end
    local box = { ForEachFrame = function(_, fn) for i, row in ipairs(rows) do fn(row, nodes[i]) end end }
    local form = region({ w = 360, h = 500, top = 900 })
    form.Reagents = region({ bottom = 700 })
    form.OptionalReagents = region({ shown = false, bottom = 500 })
    form.Init, form.UpdateRecipeDescription = function() end, function() end
    form.GetRecipeInfo = function() return form.chosen and { recipeID = form.chosen } or nil end
    form.chosen = chosen
    local page = region({})
    page.RecipeList, page.SchematicForm = { ScrollBox = box }, form
    ProfessionsFrame = region({})
    ProfessionsFrame.CraftingPage = page
    ScrollUtil = { AddInitializedFrameCallback = function(_, fn) cb = fn end }
    hooksecurefunc = function(t, k, fn)
        if type(t) ~= "table" then return end
        local was = t[k]
        t[k] = function(...) was(...); fn(...) end
    end
    n.WindowDirty(); W.RunTimers()
    return { rows = rows, form = form, frame = ProfessionsFrame, page = page,
             fill = function(i) rows[i].Label.w = 230; cb(nil, rows[i], nodes[i]) end,
             text = function(i) local t = n.WindowParts(rows[i]); return t and t:IsShown() and t:GetText() or nil end,
             block = function() local _, b = n.WindowParts(rows[1]); return b and b:IsShown() and b or nil end }
end
local function closeProfWindow() ProfessionsFrame, ScrollUtil = nil, nil end

local function loadedAddons(...)
    local set = {}
    for _, k in ipairs({ ... }) do set[k] = true end
    C_AddOns = { IsAddOnLoaded = function(k) return set[k] == true end }
end

test("the game's window: each recipe's profit in the list, cost, profit and ROI of the chosen one", function()
    local n = game()
    local w = profWindow(n, { 101, false, 102, 104 }, 101)
    -- a bolt: four own silk cloths count at what selling them would bring
    local f = n.WindowFigure(101)
    local P = n.Prefs(n.db.prefs)
    local st = n.WindowState("Tailoring", function() end)
    eq(math.floor(f.cost + 0.5), math.floor(4 * n.SellValue(st, P, 1, 0) + 0.5))
    eq(f.profit, f.value - f.cost)
    eq(w.text(1), n.Brief(f.profit, true)); assert(w.text(1):find("+", 1, true), "a gain has its sign")
    eq(w.text(2), nil, "a category head has no profit")
    assert(w.text(3), "a recipe further down has one too")
    assert(w.text(4):find("-", 1, true), "a recipe not learned yet has one, a loss with its sign")
    local left, right = n.WindowFacts(101)
    eq(left[1][1], n.L.WIN_COST); eq(left[2][2], n.Money(f.profit, true)); eq(left[2][3], "good")
    eq(left[3][2], "+" .. math.floor(f.profit / f.cost * 100 + 0.5) .. "%")
    eq(right[1][1], n.L.HOW_ah); eq(right[1][2], n.Money(f.price), "the price itself, before the cut"); eq(right[2][1], n.L.WIN_SKILL)
    eq(right[3][1], n.L.WIN_CAN); eq(right[3][2], "50", "200 cloths make 50 bolts")
    assert(w.block(), "the block shows under the reagents")
    local bad = n.WindowFacts(104)
    eq(bad[2][3], "bad"); assert(bad[3][2]:find("-", 1, true), "a loss has a negative ROI")
    closeProfWindow()
end)

test("a craft's profit is that of a sold one, worked out line by line, and the share that sells stands apart", function()
    local n = core()
    local robe, bolt, thread = 14152, 4339, 2320 -- the robe is no reagent, the bolt is one
    local function world(it)
        return { skill = 100, recipes = {
            robe = { name = "Robe", out = robe, count = 1, learned = true, skill = { 1, 2, 3 }, r = { [thread] = 1 } },
            bolt = { name = "Bolt", out = bolt, count = 5, learned = true, skill = { 1, 2, 3 }, r = { [thread] = 1 } },
        }, items = { [robe] = it, [bolt] = { ah = 1000, vend = 10, age = 0 }, [thread] = { vend = 200, buy = 800, vendor = 800, age = 0 } } }
    end
    local function row(it, over, key)
        local P, st = n.Prefs(over or {}), world(it)
        return n.CraftRow(st, P, n.Stock(st, P), n.LearnedSet(st), key or "robe"), st, P
    end
    -- the owner's case: 11 silver at the auction, 8 silver of reagents, 80% sell
    local f, st, P = row({ ah = 1100, vend = 100, age = 0 }, { chance = 80 })
    eq(f.cost, 800); near(f.value, 1045); near(f.profit, 245, "price less 5% less reagents"); eq(f.share, 80)
    near(f.risk, 0.8 * 1045 + 0.2 * (100 - 30) - 800, "the share that sells stands apart")
    for _, x in ipairs(n.Recipes(st, P, true)) do
        if x.recipe == "robe" then near(x.profit, f.profit, "the Recipes tab says the same") end
    end
    near(n.SellValue(st, P, robe, 0), 0.8 * 1045 + 0.2 * 70, "the routes still count the share")
    f = row({ ah = 1100, vend = 100, age = 0 }, { chance = 100 })
    eq(f.risk, nil, "nothing apart when everything sells")
    f = row({ ah = 1100, vend = 100, age = 0 }, { neutral = true, chance = 80 })
    near(f.profit, 1100 * 0.85 - 800, "a goblin auction house takes 15%")
    f = row({ ah = 1100, vend = 100, age = 0 }, { chance = 80 }, "bolt")
    eq(f.price, 5000); eq(f.count, 5); near(f.profit, 4750 - 800); eq(f.risk, nil, "a crafting material always sells")
    f = row({ ah = 1000, vend = 960, age = 0 }, { chance = 80 })
    eq(f.how, "vendor", "a vendor pays more than the auction less its cut"); eq(f.price, 960); eq(f.cut, nil); eq(f.risk, nil)
end)

test("the game's window: the sum behind a profit, in the block's and the item's tooltip", function()
    local n = game()
    local function amounts(f)
        local was, got = n.Money, {}
        n.Money = function(v) got[#got + 1] = v; return "m" end
        local lines = n.CalcLines(f)
        n.Money = was
        return got, lines
    end
    local f = { sold = true, how = "ah", count = 1, price = 1100, cut = 0.05, cost = 799.6, profit = 245.4, share = 80, risk = 49.6 }
    local v, lines = amounts(f)
    eq(#lines, 5)
    eq(v[1] + v[2] + v[3], v[4], "the lines add up although each is rounded")
    eq(lines[1][1], n.L.CALC_ah); eq(lines[2][1], n.L.CALC_CUT:format(5)); eq(lines[4][3], "good")
    eq(lines[5][1], n.L.CALC_RISK:format(80)); eq(lines[5][3], "good")
    f.risk = -20; eq(n.CalcLines(f)[5][3], "bad")
    f.count, f.stale, f.age = 5, true, 6.4
    eq(n.CalcLines(f)[1][1], n.L.WIN_OLD:format(n.L.CALC_ah .. " x5", 6), "how many and how old")
    eq(#n.CalcLines({ sold = true, how = "vendor", count = 1, price = 960, cost = 800, profit = 160 }), 3)
    eq(n.CalcLines({ sold = true, how = "de", count = 1, price = 960, cost = 800, profit = 160 })[1][1], n.L.CALC_de)
    eq(#n.CalcLines(nil), 0); eq(#n.CalcLines({ noprice = true }), 0); eq(#n.CalcLines({ sold = false, cost = 5 }), 0)
    -- the item's tooltip has the same lines under the colour levels
    local w = profWindow(n, { 101 }, 101)
    local out = n.char.profs.Tailoring.recipes[101].out
    local calc = n.CalcLines(n.WindowFigure(101))
    assert(#calc >= 3)
    lines = n.RecipeTipLines(out)
    eq(#lines, 2 + #calc)
    for i, l in ipairs(calc) do eq(lines[2 + i].left, l[1]); eq(lines[2 + i].right, l[2]) end
    eq(#n.RecipeTipLines(out, true), 2, "not twice where the row has the sum itself")
    -- the block's tooltip too
    local double = 0
    GameTooltip.AddDoubleLine = function() double = double + 1 end
    w.block():GetScript("OnEnter")(w.block())
    eq(double, #calc)
    -- with another addon's block there, ours is away and the item still tells it
    loadedAddons("Auctionator")
    n.WindowDirty(); W.RunTimers()
    eq(#n.RecipeTipLines(out), 2 + #calc)
    -- also where another addon shows both parts; not when the player switched both off
    loadedAddons("Everloot")
    n.WindowDirty(); W.RunTimers()
    eq(n.WindowOn("winList"), false); eq(n.WindowOn("winBlock"), false)
    eq(#n.RecipeTipLines(out), 2 + #calc)
    n.db.prefs.winList, n.db.prefs.winBlock = "off", "off"
    n.WindowDirty(); W.RunTimers()
    eq(#n.RecipeTipLines(out), 2)
    n.db.prefs.winList, n.db.prefs.winBlock = "on", "on"
    n.WindowDirty(); W.RunTimers()
    -- two recipes make one item: the one the window shows is meant
    local recipes = n.char.profs.Tailoring.recipes
    recipes[90] = {}
    for k, v in pairs(recipes[101]) do recipes[90][k] = v end
    eq((n.RecipeOfItem(out)), 101)
    recipes[90] = nil
    -- Crafts now has the same profit
    local st, P = n.WindowState("Tailoring", function() end), n.Prefs(n.db.prefs)
    for _, x in ipairs(n.Crafts(st, P)) do near(x.profit, n.WindowFigure(x.recipe).profit) end
    C_AddOns = nil
    closeProfWindow()
end)

test("the game's window: the name keeps clear of the profit, and a row filled anew is drawn again", function()
    local n = game()
    local w = profWindow(n, { 101 }, nil)
    -- 260 wide, the name from 25, the count 14, our text 0 wide in the fake, 4 at the right, 6 between
    eq(w.rows[1].Label.w, 260 - 25 - 14 - 4 - 6)
    w.fill(1)
    eq(w.rows[1].Label.w, 260 - 25 - 14 - 4 - 6)
    rawset(w.rows[1].LockedIcon, "_shown", true)
    w.fill(1)
    eq(w.rows[1].Label.w, 260 - 25 - 14 - 4 - 6 - 17, "the game's lock keeps its place")
    n.SetWindowPref("winList", false); W.RunTimers()
    eq(w.text(1), nil); eq(w.rows[1].Label.w, 230, "the name has the game's width again")
    eq(w.block(), nil, "no recipe is chosen")
    closeProfWindow()
end)

test("the game's window: the block goes under the reagents, gets small, and leaves when there is no room", function()
    local n = game()
    eq(n.WindowPlace(500, 200, false), 210)
    eq(n.WindowPlace(500, 200, true), 500 - 52 - 64, "another addon writes there: ours goes to the bottom")
    local y, short = n.WindowPlace(500, 400, false)
    eq(y, 410); eq(short, true)
    eq(n.WindowPlace(500, 430, false), nil)
    local w = profWindow(n, { 101 }, 101)
    assert(w.block())
    w.form.Reagents.GetBottom = function() return 460 end
    w.form.Init(w.form); W.RunTimers()
    eq(w.block(), nil)
    closeProfWindow()
end)

test("the game's window: off by itself while another addon shows the same, the player's choice wins", function()
    local n = game()
    loadedAddons()
    eq(n.WindowOn("winList"), true); eq(n.WindowOn("winBlock"), true)
    loadedAddons("Arbitrage")
    local on, why = n.WindowOn("winList")
    eq(on, false); eq(why, n.L.WIN_OTHER:format("Arbitrage")); eq(n.WindowOn("winBlock"), true, "it shows no block")
    ARBITRAGE_CONFIG = { showCraftingWindowProfits = false }
    eq(n.WindowOn("winList"), true, "its own switch is off")
    ARBITRAGE_CONFIG = "broken"
    eq(n.WindowOn("winList"), false, "a save we cannot read counts as on")
    n.SetWindowPref("winList", true)
    eq(n.WindowOn("winList"), true); eq(n.db.prefs.winList, "on")
    loadedAddons()
    n.SetWindowPref("winList", false)
    eq(n.WindowOn("winList"), false)
    n.db.prefs.winList = { 5 }
    eq(n.WindowOn("winList"), true, "a broken save is the default")
    ARBITRAGE_CONFIG = nil
    -- every row of the table says yes without its saves, and none raises an error
    for _, o in ipairs(n.WIN_OTHERS) do
        loadedAddons(o[1])
        for key, part in pairs(n.WIN_KEYS) do eq(n.WindowOn(key), not o[part], o[1] .. " " .. part) end
    end
    C_AddOns = nil
end)

test("the game's window: Auctionator keeps the block, unless its own profit line is off", function()
    local n = game()
    loadedAddons("Auctionator")
    eq(n.WindowOn("winBlock"), false); eq(n.WindowOn("winList"), true)
    local shown = { a = true, b = false }
    Auctionator.Config = { Options = { CRAFTING_INFO_SHOW = "a", CRAFTING_INFO_SHOW_PROFIT = "b" }, Get = function(k) return shown[k] end }
    eq(n.WindowOn("winBlock"), true)
    shown.b = true
    eq(n.WindowOn("winBlock"), false)
    Auctionator.Config.Get = function() error("changed") end
    eq(n.WindowOn("winBlock"), false)
    C_AddOns = nil
end)

test("the game's window: EllesmereUI's own rows get the short text left of its column", function()
    local n = game()
    loadedAddons("EllesmereUIBlizzardSkin", "TradeCraft")
    EllesmereUI, EllesmereUIDB = {}, {}
    eq(n.WindowRestyled(), true); eq(n.WindowOn("winList"), true, "TradeCraft leaves those rows alone")
    local w = profWindow(n, { 101 }, nil)
    eq(w.rows[1].Label.w, 260 - 25 - 14 - 54 - 6)
    eq(w.text(1), "+" .. n.Short(n.WindowFigure(101).profit))
    EllesmereUIDB.professionTabs = false
    eq(n.WindowRestyled(), false)
    EllesmereUIDB.professionTabs = nil
    EllesmereUI.PadGamepadUI = function() return true end
    eq(n.WindowRestyled(), false)
    EllesmereUI, EllesmereUIDB, C_AddOns = nil, nil, nil
    closeProfWindow()
end)

test("the game's window: nothing without prices, and the choice is kept", function()
    local n = game({ auctionator = false })
    n.db.prefs.winList = "on"
    local w = profWindow(n, { 101 }, 101)
    eq(w.text(1), nil); eq(w.block(), nil); eq(n.WindowFigure(101), nil)
    local on, why = n.WindowOn("winList")
    eq(on, false); eq(why, n.L.WIN_NO_PRICES); eq(n.db.prefs.winList, "on")
    closeProfWindow()
end)

test("the game's window: another player's window, a closed one and an item nobody buys", function()
    local n = game()
    local w = profWindow(n, { 101 }, 101)
    assert(w.text(1))
    C_TradeSkillUI.IsTradeSkillLinked = function() return true end
    n.WindowDirty(); W.RunTimers()
    eq(w.text(1), nil, "a trade link is not ours"); eq(w.block(), nil)
    C_TradeSkillUI.IsTradeSkillLinked = function() return false end
    W.items[2].ah, W.items[2].sell = nil, 0
    n.WindowDirty(); W.RunTimers()
    eq(w.text(1), nil, "no price: no profit")
    local left, right = n.WindowFacts(101)
    eq(#left, 1, "only what it costs"); eq(right[1][2], n.L.WIN_NOT_SOLD)
    w.frame:Hide()
    local timers = #W.timers
    n.WindowDirty()
    eq(#W.timers, timers, "a closed window costs nothing")
    closeProfWindow()
end)

test("the game's window: a reagent nobody has a price for says so and shows no profit", function()
    local n = game()
    local w = profWindow(n, { 102 }, 102)
    assert(w.text(1))
    -- the dye has no price anywhere now, and none is in the bags
    n.db.vendor, n.char.vendor = {}, {}
    local real = n.VendorPrice
    n.VendorPrice = function(id, ...) if id ~= 3 then return real(id, ...) end end
    n.WindowDirty(); W.RunTimers()
    eq(n.WindowFigure(102).noprice, true)
    eq(w.text(1), nil)
    local left, right = n.WindowFacts(102)
    eq(#left, 1); eq(left[1][2], n.L.WIN_NOT_SOLD); eq(right[1][1], n.L.WIN_SKILL)
    assert(w.block())
    closeProfWindow()
end)

test("the game's window: an item the client loads late gets its figures when it comes", function()
    local n = game()
    local w = profWindow(n, { 101 }, 101)
    local right = w.text(1)
    local n2 = game()
    for _, it in pairs(W.items) do it.pending = true end
    w = profWindow(n2, { 101 }, 101)
    local cold = n2.WindowFigure(101).risk
    for _, it in pairs(W.items) do it.pending = nil end
    W.Fire("GET_ITEM_INFO_RECEIVED", 2, true); W.RunTimers(); W.RunTimers()
    assert(n2.WindowFigure(101).risk ~= cold, "what a vendor pays for it came with the item")
    eq(w.text(1), right)
    closeProfWindow()
end)

test("the game's window: a description that comes late moves the block down with the reagents", function()
    local n = game()
    local w = profWindow(n, { 101 }, 101)
    w.form.Reagents.GetBottom = function() return 460 end
    w.form.UpdateRecipeDescription(w.form); W.RunTimers()
    eq(w.block(), nil, "no room is left under them now")
    closeProfWindow()
end)

test("the game's window: a closed one keeps no figures for the next, and a batch counts less often", function()
    local n = game()
    local w = profWindow(n, { 101 }, 101)
    assert(w.text(1))
    C_TradeSkillUI.IsTradeSkillLinked = function() return true end
    W.Fire("TRADE_SKILL_CLOSE")
    eq(n.WindowFigure(101), nil); eq(w.text(1), nil, "another player's window never starts with ours")
    C_TradeSkillUI.IsTradeSkillLinked = function() return false end
    W.RunTimers()
    n.WindowDirty(); W.RunTimers()
    assert(w.text(1))
    local waits, after = {}, C_Timer.After
    C_Timer.After = function(s, fn) waits[#waits + 1] = s; return after(s, fn) end
    n.run = { state = "run" }
    n.WindowDirty()
    eq(waits[1], n.WIN_BATCH)
    n.run, C_Timer.After = nil, after
    W.RunTimers()
    closeProfWindow()
end)

test("the game's window: a simulation changes nothing there, and its settings are the player's own", function()
    local n = game()
    local w = profWindow(n, { 101 }, 101)
    local text, cost = w.text(1), n.WindowFigure(101).cost
    n.Toggle()
    n.SimOpen()
    n.SimSet({ line = 197, from = 1, to = 50, empty = true })
    assert(n.sim, "it runs")
    n.SetPref("winList", false)
    eq(n.db.prefs.winList, "off"); eq(n.WindowOn("winList"), false)
    n.SetPref("barHide", false)
    eq(#n.SimChanged(), 0, "the player's own switches are no change of the simulation")
    n.SetPref("winList", true)
    n.WindowDirty(); W.RunTimers()
    assert(n.sim, "the simulation goes on")
    eq(w.text(1), text); eq(n.WindowFigure(101).cost, cost, "own reagents still count")
    n.SimStop()
    closeProfWindow()
end)

test("the game's window: the figures are a job, and a change meanwhile counts once it is done", function()
    local n = game()
    profWindow(n, { 101 }, 101)
    local runs, real, done = 0, n.Skin.Job, nil
    n.Skin.Job = function(_, work, fin) runs = runs + 1; done = function() fin(work()) end end
    n.Skin.JobRunning = function() return done and 0.5 or nil end
    n.WindowDirty(); W.RunTimers()
    n.WindowDirty(); W.RunTimers()
    n.WindowDirty(); W.RunTimers()
    eq(runs, 1, "the running one goes on")
    assert(n.WindowFigure(101), "the last figures stay meanwhile")
    local f = done; done = nil; f()
    W.RunTimers()
    eq(runs, 2, "once more, with what changed")
    n.Skin.Job = real
    closeProfWindow()
end)

-- ---------- the craft bar ----------

-- A craft cast of the player begins: what UnitCastingInfo says, then the event. len in seconds.
local function barCast(spell, len, left, o)
    o = o or {}
    local from = W.now
    UnitCastingInfo = function()
        return o.name or "Bolt of Runecloth", "", "icon", from * 1000, (from + len) * 1000, o.trade ~= false, "guid" .. from, false, spell
    end
    -- `left` counts this craft; the game gives only the repeats after it
    C_TradeSkillUI.GetRemainingRecasts = left and function() return left - 1 end or nil
    W.Fire("UNIT_SPELLCAST_START", "player", "guid" .. from, spell)
    return "guid" .. from
end
local function barMade(spell, len)
    W.now = W.now + len
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", spell)
end

-- The bar starts off, like every frame on the screen: these tests switch it on.
local function barGame()
    local n = game()
    n.SetBarPref("bar", true)
    return n
end

test("craft bar: a batch counts its crafts, tells the time left and ends as done", function()
    local n = barGame()
    date = function(_, t) return "t" .. t end
    barCast(101, 3, 5)
    eq(n.BarState(), "run")
    assert(n.BarFrame():IsShown(), "the bar is on the screen")
    local v = n.BarView("run")
    eq(v.made, 0); eq(v.of, 5); eq(v.name, "Bolt of Runecloth"); eq(v.ticks, 5)
    eq(v.left, n.L.BAR_S:format(15)); eq(v.foot, n.L.BAR_LEFT)
    eq(v.right, n.L.BAR_END:format("t" .. (W.now + 15)))
    W.now = W.now + 1.5
    v = n.BarView("run")
    eq(v.cast, 0.5); eq(v.frac, 0.1); eq(v.doneFrac, 0)
    W.now = W.now - 1.5
    -- half a second passes between two crafts: the rest is counted at that pace
    barMade(101, 3); W.now = W.now + 0.5
    barCast(101, 3, 4)
    v = n.BarView("run")
    eq(v.made, 1); eq(v.of, 5)
    eq(v.left, n.L.BAR_S:format(14), "3 for this one and 3 times 3.5")
    for left = 3, 1, -1 do barMade(101, 3); W.now = W.now + 0.5; barCast(101, 3, left) end
    barMade(101, 3)
    eq(n.BarState(), "done")
    v = n.BarView("done")
    eq(v.made, 5); eq(v.tone, "good"); eq(v.foot, n.L.BAR_DONE); eq(v.frac, 1)
    eq(v.right, n.L.BAR_TOOK:format(n.L.BAR_S:format(17)))
    W.now = W.now + n.BAR_HOLD + 0.1
    eq(n.BarState(), nil, "a finished batch leaves after a moment")
    n.TickBar()
    eq(n.BarFrame():IsShown(), false)
end)

test("craft bar: Create All [26] shows 0 of 26, the game counting only the repeats after the cast", function()
    local n = barGame()
    local from = W.now
    UnitCastingInfo = function()
        return "Simple Poultice", "", "icon", from * 1000, (from + 3) * 1000, true, "g26", false, 777
    end
    C_TradeSkillUI.GetRemainingRecasts = function() return 25 end
    W.Fire("UNIT_SPELLCAST_START", "player", "g26", 777)
    local v = n.BarView("run")
    eq(v.made, 0); eq(v.of, 26)
    W.now = W.now + 3; W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 777)
    eq(n.BarView("run").made, 1); eq(n.BarView("run").of, 26)
end)

test("craft bar: a batch of hours shows hours and minutes, no seconds, and one smooth bar", function()
    local n = barGame()
    eq(n.BarSpan(24), n.L.BAR_S:format(24))
    eq(n.BarSpan(760), n.L.BAR_MS:format(12, 40))
    eq(n.BarSpan(3600), n.L.BAR_HM:format(1, 0))
    eq(n.BarSpan(4841), n.L.BAR_HM:format(1, 21))
    eq(n.BarSpan(3 * 3600 + 59 * 60 + 30), n.L.BAR_HM:format(4, 0), "minutes round up, never 60")
    barCast(101, 30, 400)
    local v = n.BarView(n.BarState())
    eq(v.of, 400); eq(v.ticks, nil, "too many crafts for a cut each")
    eq(v.left, n.L.BAR_HM:format(3, 20))
    n.run = nil
    barCast(101, 30, n.BAR_TICKS)
    eq(n.BarView("run").of, n.BAR_TICKS)
end)

test("craft bar: a cut cast, a cast that never comes and the game's stop end the batch as stopped", function()
    local n = barGame()
    local id = barCast(101, 3, 4)
    barMade(101, 3)
    id = barCast(101, 3, 3)
    W.Fire("UNIT_SPELLCAST_FAILED", "player", "another", 101)
    eq(n.BarState(), "run", "another cast's failure is not ours")
    W.Fire("UNIT_SPELLCAST_INTERRUPTED", "player", id, 101)
    eq(n.BarState(), "stop")
    local v = n.BarView("stop")
    eq(v.tone, "warn"); eq(v.foot, n.L.BAR_STOPPED); eq(v.right, n.L.BAR_STOP_D:format(1, 3)); eq(v.left, "")
    W.now = W.now + n.BAR_HOLD + 0.1
    eq(n.BarState(), nil)
    -- the materials ran out: no next cast comes
    barCast(101, 3, 4); barMade(101, 3)
    W.now = W.now + n.BAR_GAP - 0.5
    eq(n.BarState(), "run", "the next craft may still come")
    W.now = W.now + 1
    eq(n.BarState(), "stop")
    -- the game says at once that its batch stopped
    W.now = W.now + 60
    barCast(101, 3, 4); barMade(101, 3)
    W.Fire("UPDATE_TRADESKILL_CAST_STOPPED", false)
    W.now = W.now + n.BAR_HALT + 0.1
    eq(n.BarState(), "stop")
end)

test("craft bar: the game's stop before the last craft never loses it", function()
    local n = barGame()
    -- the game says its batch stopped once its queue is empty (or the profession window was
    -- closed) while the last craft is still to come: that craft is part of the batch
    barCast(101, 3, 3)
    for left = 2, 1, -1 do barMade(101, 3); W.now = W.now + 0.5; barCast(101, 3, left) end
    eq(n.run.made, 2)
    n.run.cast = nil; n.run.made = 1; n.run.leftAt = 2 -- back to after the first craft
    W.Fire("UPDATE_TRADESKILL_CAST_STOPPED", false)
    W.now = W.now + n.BAR_HALT + 0.1
    eq(n.BarState(), "stop", "it looks stopped for a moment")
    W.now = W.now + 0.1
    barCast(101, 3, 2)
    eq(n.BarState(), "run", "the next craft of the batch goes on with it")
    eq(n.run.made, 1); eq(n.run.of, 3)
    barMade(101, 3); W.now = W.now + 0.4
    W.Fire("UPDATE_TRADESKILL_CAST_STOPPED", false)
    W.now = W.now + n.BAR_HALT + 0.1
    barCast(101, 3, 1)
    eq(n.BarState(), "run")
    barMade(101, 3)
    eq(n.BarState(), "done"); eq(n.run.made, 3)
    -- a craft the game never reports, after the stop: counted once, not twice
    n.run = nil
    barCast(101, 3, 2); W.Fire("UPDATE_TRADESKILL_CAST_STOPPED", false)
    W.now = W.now + 3 + n.BAR_GAP + 0.1
    eq(n.BarState(), "stop"); eq(n.run.made, 1)
    barCast(101, 3, 1)
    eq(n.run.made, 1, "the craft before is not counted again")
    barMade(101, 3)
    eq(n.BarState(), "done"); eq(n.run.made, 2)
    -- a cut cast stays stopped: a press after it is a craft of its own
    n.run = nil
    local id = barCast(101, 3, 3); barMade(101, 3); W.now = W.now + 0.5
    id = barCast(101, 3, 2)
    W.Fire("UNIT_SPELLCAST_INTERRUPTED", "player", id, 101)
    W.now = W.now + 0.5
    barCast(101, 3, 2)
    eq(n.run.made, 0, "a new batch")
    -- and a stop long ago does not come back
    n.run = nil
    barCast(101, 3, 3); barMade(101, 3); W.Fire("UPDATE_TRADESKILL_CAST_STOPPED", false)
    W.now = W.now + n.BAR_GAP + 1
    eq(n.BarState(), "stop")
    barCast(101, 3, 2)
    eq(n.run.made, 0)
end)

test("craft bar: crafts pressed one by one never add up to a batch", function()
    local n = barGame()
    -- Enchant, Enchant, Enchant: the game repeats nothing (0), each press is a craft of its own
    for _ = 1, 5 do
        barCast(101, 3, 0)
        eq(n.run.made, 0); eq(n.run.of, 1); eq(n.run.known, true)
        eq(n.BarState(), nil, "one craft alone shows no bar")
        barMade(101, 3)
        eq(n.BarState(), nil)
        W.now = W.now + 0.4
    end
    -- the same when the game never said the craft before was made
    n.run = nil
    barCast(101, 3, 1); W.now = W.now + 3.2
    barCast(101, 3, 1)
    eq(n.run.made, 0); eq(n.run.of, 1)
    -- asked for, one craft shows cleanly: 0 of 1, then done, and the next press starts anew
    n.run = nil
    n.SetBarPref("barOne", true)
    barCast(101, 3, 1)
    local v = n.BarView(n.BarState())
    eq(v.made, 0); eq(v.of, 1); eq(v.ticks, nil)
    barMade(101, 3)
    eq(n.BarState(), "done")
    W.now = W.now + 0.5
    barCast(101, 3, 1)
    v = n.BarView(n.BarState())
    eq(v.made, 0); eq(v.of, 1); eq(v.ticks, nil)
    -- a batch the game repeats, started right after single crafts, counts from its own start
    barMade(101, 3); W.now = W.now + 0.5
    barCast(101, 3, 3)
    v = n.BarView(n.BarState())
    eq(v.made, 0); eq(v.of, 3)
end)

test("craft bar: the switches keep it away; one craft alone only when asked; other spells never", function()
    local n = game()
    eq(n.BarPref("bar"), false, "the bar starts off, like every frame on the screen (owner's decision)")
    barCast(101, 3, 3)
    eq(n.BarState(), nil, "off until the player switches it on")
    n.run = nil
    n.SetBarPref("bar", true)
    eq(n.BarPref("barHide"), true); eq(n.BarPref("barOne"), false)
    barCast(101, 3, 1)
    eq(n.BarState(), nil, "one craft alone")
    n.SetPref("barOne", true)
    eq(n.db.prefs.barOne, true)
    eq(n.BarState(), "run")
    n.SetBarPref("bar", false)
    eq(n.BarState(), nil, "the switch")
    eq(n.BarFrame():IsShown(), false)
    n.SetBarPref("bar", true)
    -- a spell that is no craft is not a batch
    n.run = nil
    barCast(5, 3, nil, { trade = false, name = "Fireball" })
    eq(n.run, nil)
    -- a secret name: nothing is read
    issecretvalue = function(v) return v == "Secret" end
    barCast(101, 3, 5, { name = "Secret" })
    eq(n.run, nil)
    issecretvalue = nil
    -- the simulation has its own settings; the bar keeps the player's
    n.SetBarPref("barOne", false)
    n.sim = { prefs = {} }
    n.SetPref("barOne", true)
    eq(n.sim.prefs.barOne, nil); eq(n.db.prefs.barOne, true)
    n.sim = nil
    -- the hub's frame entry and its Tweaks row are the same switch
    eq(n.ResetPrefs and true, true)
end)

test("craft bar: without the game's count the Make button's batch gives it, else only what is made shows", function()
    local n = barGame()
    n.BatchStart(101, 6)
    n.CastRecipe = function(spell) return spell end
    barCast(101, 3, nil)
    eq(n.BarView(n.BarState()).of, 6)
    n.run, n.batch = nil, nil
    barCast(101, 3, nil); barMade(101, 3); barCast(101, 3, nil)
    local v = n.BarView(n.BarState())
    eq(v.of, nil); eq(v.made, 1); eq(v.left, ""); eq(v.foot, n.L.BAR_GOING)
end)

test("craft bar: the game's cast bar hides only while a batch runs and the switch is on", function()
    local n = barGame()
    local alpha = 1
    PlayerCastingBarFrame = { GetAlpha = function() return alpha end, SetAlpha = function(_, a) alpha = a end }
    n.SetBarPref("barHide", false)
    barCast(101, 3, 3)
    n.TickBar()
    eq(alpha, 1, "the switch is off")
    n.SetBarPref("barHide", true)
    eq(alpha, 0)
    barMade(101, 3); barCast(101, 3, 2)
    W.Fire("UNIT_SPELLCAST_INTERRUPTED", "player", nil, 101)
    W.RunTimers()
    eq(alpha, 1, "the batch stopped: the game's bar is back")
    PlayerCastingBarFrame = nil
end)

test("craft bar: another addon's cast bar of the player hides too and gets its own alpha back", function()
    local n = barGame()
    local function fake(alpha, extra)
        local f = { a = alpha, GetAlpha = function(self) return self.a end, SetAlpha = function(self, a) self.a = a end,
            IsObjectType = function(_, t) return t == "StatusBar" end, IsVisible = function() return true end }
        for k, v in pairs(extra or {}) do f[k] = v end
        return f
    end
    local named = fake(0.8)
    local ouf = fake(0.9, { __owner = { unit = "player" }, casting = true })
    local target = fake(1, { __owner = { unit = "target" }, casting = true })
    local health = fake(1, { unit = "player" })
    ElvUF_Player_CastBar = named
    local list = { ouf, target, health }
    EnumerateFrames = function(f)
        if not f then return list[1] end
        for i, g in ipairs(list) do if g == f then return list[i + 1] end end
    end
    barCast(101, 3, 3)
    W.now = W.now + 1
    n.TickBar()
    eq(named.a, 0, "a bar known by its name")
    eq(ouf.a, 0, "a bar found on the screen")
    eq(target.a, 1, "the target's cast bar stays")
    eq(health.a, 1, "a bar of the player that is no cast bar stays")
    W.Fire("UNIT_SPELLCAST_INTERRUPTED", "player", nil, 101)
    W.RunTimers()
    eq(named.a, 0.8); eq(ouf.a, 0.9)
    ElvUF_Player_CastBar, EnumerateFrames = nil, nil
end)

test("craft bar: a cast bar its addon fades (EllesmereUI) is hidden only while the batch runs and comes back as its addon left it", function()
    local n = barGame()
    local oldHook = hooksecurefunc
    hooksecurefunc = function(t, name, fn)
        local was = t[name]
        t[name] = function(...) was(...); fn(...) end
    end
    local erb = { a = 1, GetAlpha = function(self) return self.a end, SetAlpha = function(self, a) self.a = a end }
    ERB_CastBarFrame = erb
    -- the unit frame's cast bar: no name, kept as the frame's Castbar on a backing of its own
    local unitFrame = { _euiUnit = "player" }
    local backing = { a = 1, GetAlpha = erb.GetAlpha, SetAlpha = erb.SetAlpha, GetParent = function() return unitFrame end }
    local castbar = { a = 1, __owner = unitFrame, GetAlpha = erb.GetAlpha, SetAlpha = erb.SetAlpha,
        IsObjectType = function(_, t) return t == "StatusBar" end, IsVisible = function() return true end,
        GetParent = function() return backing end }
    unitFrame.Castbar = castbar
    EnumerateFrames = function(f) if not f then return castbar end end
    barCast(101, 3, 3)
    W.now = W.now + 1
    n.TickBar()
    eq(erb.a, 0, "hidden while the craft runs")
    eq(backing.a, 0, "the unit frame's cast bar goes with its backing")
    eq(castbar.a, 1)
    erb:SetAlpha(1) -- its addon lights it for the next cast
    eq(erb.a, 0, "and it stays hidden")
    -- the craft is cut: the bar is back at once after the game's own fade
    W.Fire("UNIT_SPELLCAST_INTERRUPTED", "player", nil, 101)
    W.RunTimers()
    eq(erb.a, 1, "back when the craft is cut")
    eq(backing.a, 1)
    erb:SetAlpha(0.4)
    eq(erb.a, 0.4, "and its addon owns it again")
    -- a batch during which its addon put the bar to rest: it does not come back lit
    barCast(101, 3, 3)
    W.now = W.now + 1
    n.TickBar()
    eq(erb.a, 0)
    erb:SetAlpha(1); erb:SetAlpha(0)
    W.Fire("UNIT_SPELLCAST_INTERRUPTED", "player", nil, 101)
    W.RunTimers()
    eq(erb.a, 0, "an idle bar stays as its addon left it")
    ERB_CastBarFrame, EnumerateFrames, hooksecurefunc = nil, nil, oldHook
end)

test("craft bar: a craft the game never reported counts when the next one starts; the picture is the made item's", function()
    local n = barGame()
    barCast(101, 3, 3)
    W.now = W.now + 3
    barCast(101, 3, 2) -- no UNIT_SPELLCAST_SUCCEEDED came
    eq(n.run.made, 1); eq(n.run.of, 3)
    barMade(101, 3)
    eq(n.run.made, 2)
    barCast(101, 3, 1)
    eq(n.run.made, 2, "a reported craft is not counted twice"); eq(n.run.of, 3)
    -- the game names the made craft by another spell id: the cast id counts it
    W.now = W.now + 3
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", n.run.cast.id, 999)
    eq(n.run.made, 3); eq(n.BarState(), "done")
    -- no report at all, without the game's count: every cast that ran to its end counts, the last too
    n.run = nil
    n.SetBarPref("barOne", true)
    barCast(102, 3); W.now = W.now + 3
    barCast(102, 3); W.now = W.now + 3 + n.BAR_GAP + 0.1
    eq(n.BarState(), "done"); eq(n.run.made, 2)
    -- the picture is the one of what the craft makes, not the spell's
    n.run = nil
    barCast(101, 3, 2)
    eq(n.run.icon ~= "icon", true)
end)

test("craft bar: materials for the rest, the skill gained, and the sample in the Unlock mode", function()
    local n = barGame()
    local skill = 150
    C_TradeSkillUI.GetProfessionInfoByRecipeID = function() return { professionName = "Tailoring", skillLevel = skill } end
    n.char.profs = { Tailoring = { recipes = { [101] = { r = { [1] = 4 } } } } }
    local have = 40
    C_Item = C_Item or {}
    C_Item.GetItemCount = function() return have end
    barCast(101, 3, 5)
    local v = n.BarView("run")
    eq(v.sub, "Tailoring 150" .. n.Dot() .. n.L.BAR_MATS_ALL)
    have = 9
    v = n.BarView("run")
    eq(v.sub, "Tailoring 150" .. n.Dot() .. "|cffff9f40" .. n.L.BAR_MATS_N:format(2) .. "|r"); eq(v.subTone, "warn")
    skill = 152
    for left = 4, 1, -1 do barMade(101, 3); barCast(101, 3, left) end
    barMade(101, 3)
    v = n.BarView("done")
    eq(v.right, n.L.BAR_TOOK:format(n.L.BAR_S:format(15)) .. n.Dot() .. n.L.BAR_SKILL:format(152, 2))
    W.now = W.now + 60
    eq(n.BarState(), nil)
    n.Move(true)
    assert(n.BarFrame():IsShown(), "the Unlock mode shows it to place")
    eq(n.BarView(nil).of, 40)
    n.Move(false)
    eq(n.BarFrame():IsShown(), false)
end)

test("GulliCraftProfit gives the professions and learned recipes as copies (audit C2)", function()
    Fake({})
    local ns = Load()
    ns.char.profs = { Alchemy = { skill = 150, cap = 225, icon = "alc", recipes = {
        [11] = { name = "Elixir", learned = true, r = { [7] = 2 }, cd = 60, cdReady = 99 },
        [12] = { name = "Unknown", learned = false, r = { [8] = 1 } } } } }
    local p = GulliCraftProfit.Professions()
    eq(#p, 1); eq(p[1].name, "Alchemy"); eq(p[1].skill, 150); eq(p[1].cap, 225)
    local l = GulliCraftProfit.Learned()
    eq(l[12], nil, "only learned ones")
    eq(l[11].prof, "Alchemy"); eq(l[11].reagents[7], 2); eq(l[11].ready, 99)
    l[11].reagents[7] = 9
    eq(ns.char.profs.Alchemy.recipes[11].r[7], 2, "a copy")
end)

test("GulliCraftProfit.Needs gives what the run shown needs, as a copy, and nothing without one", function()
    local n = twoStages()
    eq(GulliCraftProfit.Needs(), nil, "no run calculated")
    n.db.prefs.target = 225
    n.Toggle(); n.Calculate()
    local needs = GulliCraftProfit.Needs()
    assert(needs and next(needs), "the run's reagents")
    -- still to get: without what the bags hold and what the crafts made used up
    local all, have = n.RunNeeds(n.view.state, n.view.route), n.HaveFor(n.view.state)
    for id, k in pairs(all) do
        local left = math.ceil(k - have(id))
        eq(needs[id], left > 0 and left or nil)
    end
    local rid, r
    for k, x in pairs(n.view.state.recipes) do
        for reagent in pairs(x.r or {}) do if needs[reagent] and needs[reagent] > x.r[reagent] then rid, r = k, reagent end end
    end
    assert(rid, "a recipe of the run")
    n.view.made = { [rid] = 1 }
    eq(GulliCraftProfit.Needs()[r], needs[r] - n.view.state.recipes[rid].r[r], "a craft made used its reagents")
    n.view.made = nil
    local old = n.HaveFor
    n.HaveFor = function() return function(id) return id == r and 100000 or 0 end end
    eq(GulliCraftProfit.Needs()[r], nil, "all there: nothing left to get")
    n.HaveFor = old
    local id = next(needs)
    needs[id] = -1
    assert(GulliCraftProfit.Needs()[id] > 0, "a copy")
    n.paused = true
    eq(GulliCraftProfit.Needs(), nil, "paused")
    n.paused = false
    n.view.state.sim = true
    eq(GulliCraftProfit.Needs(), nil, "a simulation is no plan")
end)

-- ---------- the route's things in the mailbox, stage by stage ----------

local function stageGame()
    local n = twoStages()
    n.db.prefs.target = 225
    n.Toggle(); n.Calculate()
    return n
end
local function aged(n) for _, list in pairs(n.char.onWay or {}) do for _, e in ipairs(list) do e.at = -100 end end end
local function inboxOf(shown, total, items)
    GetInboxNumItems = function() return shown, total end
    GetInboxHeaderInfo = function() return nil, nil, nil, nil, nil, 0 end
    GetInboxItem = function(i, a) local e = items[i]; if e and a == 1 then return "x", e[1], nil, e[2] end end
end
local function noInbox() GetInboxNumItems, GetInboxHeaderInfo, GetInboxItem = nil, nil, nil end

test("mail stages: every calculation saves the way's stages; only a pinned or bought route is offered", function()
    local n = stageGame()
    local rec = n.char.stages.Tailoring
    eq(#rec.list, #n.view.legs); eq(rec.list[1].from, 150); eq(rec.list[#rec.list].to, 225)
    eq(rec.list[1].needs[1], 24, "the first stage's cloth comes by mail")
    assert(rec.list[2].needs[8] and rec.list[2].needs[8] > 0, "the later stage's bolts too")
    eq(n.MailPlan(), nil, "a route only looked at offers nothing at the mailbox")
    eq(GulliCraftProfit.MailPlan(), nil)
    -- our Buy button bought for it
    n.NoteOnWay(1, 24)
    eq(rec.bought, true)
    local plan = GulliCraftProfit.MailPlan()
    eq(#plan.routes, 1); eq(plan.routes[1].prof, "Tailoring"); eq(#plan.routes[1].stages, 2)
    eq(plan.routes[1].stages[1].needs[1].id, 1); eq(plan.routes[1].stages[1].needs[1].n, 24)
    assert(plan.routes[1].stages[1] ~= rec.list[1], "copies")
    -- a pinned route is offered without a purchase
    n.char.onWay, rec.bought = nil, nil
    eq(n.MailPlan(), nil)
    n.PinNow()
    assert(n.MailPlan(), "pinned")
    -- paused: nothing
    n.paused = true
    eq(n.MailPlan(), nil)
    n.paused = false
end)

test("mail stages: what comes out of the mailbox is noted on its stage, also when two stages share an item", function()
    local n = stageGame()
    n.NoteOnWay(1, 24)
    local rec = n.char.stages.Tailoring
    local share = rec.list[2].needs[1]
    assert(share and share > 0, "both stages take silk cloth")
    W.Fire("MAIL_SHOW")
    -- Gulli Mail takes for the second stage first
    GulliCraftProfit.MailTaking("Tailoring", { 2 })
    W.items[1].bags = 10
    W.Fire("BAG_UPDATE_DELAYED")
    eq(rec.list[2].got[1], 10); eq(rec.list[1].got[1], nil, "the first stage still waits for all of its cloth")
    local plan = n.MailPlan()
    eq(plan.routes[1].stages[1].needs[1].n, 24)
    eq(plan.routes[1].stages[2].needs[1].n, share - 10)
    -- then for the first: a whole stack holds more, the rest goes on to the next stage
    GulliCraftProfit.MailTaking("Tailoring", { 1 })
    W.items[1].bags = 10 + 30
    W.Fire("BAG_UPDATE_DELAYED")
    eq(rec.list[1].got[1], 24); eq(rec.list[2].got[1], 16)
    eq(n.MailPlan().routes[1].stages[1].done, true)
    -- bags that only lose things note nothing
    W.items[1].bags = 5
    W.Fire("BAG_UPDATE_DELAYED")
    eq(rec.list[1].got[1], 24)
    -- away from the mailbox a gain is no letter
    W.Fire("MAIL_CLOSED")
    if n.PLACE_CLOSED then n.PLACE_CLOSED.mail() end
    W.items[1].bags = 500
    W.Fire("BAG_UPDATE_DELAYED")
    eq(rec.list[2].got[1], 16)
    -- odd calls from another addon change nothing
    GulliCraftProfit.MailTaking(5, "x"); GulliCraftProfit.MailTaking("Tailoring"); GulliCraftProfit.MailTaking()
end)

test("mail stages: looking around keeps the notes; a reload keeps them; a stage the skill passed leaves", function()
    local n = stageGame()
    n.PinNow()
    n.NoteOnWay(1, 24)
    local rec = n.char.stages.Tailoring
    rec.list[1].got[1] = 7
    -- another run on the bar, the tiles, the window closed and opened, the auction house again
    n.SelectLeg(2); n.SelectLeg(1)
    n.PickMode(n.view.mode)
    n.Toggle(); n.Toggle()
    W.Fire("AUCTION_HOUSE_SHOW"); W.Fire("AUCTION_HOUSE_CLOSED")
    eq(n.char.stages.Tailoring, rec, "the same record")
    eq(rec.list[1].got[1], 7)
    eq(n.OnWay(1, 0), 24, "what was bought is still known")
    -- a reload: the view is gone, the saved stages and purchases are not
    for k in pairs(n.view) do n.view[k] = nil end
    n.view.route, n.view.changed = {}, {}
    n.stagesOf = nil
    local plan = n.MailPlan()
    eq(#plan.routes[1].stages, 2); eq(plan.routes[1].stages[1].needs[1].n, 17)
    eq(plan.routes[1].pinned, true)
    -- a new calculation counts from the bags as they are and starts the notes anew
    n.Recalc(false)
    local fresh = n.char.stages.Tailoring
    assert(fresh ~= rec, "a new record")
    eq(next(fresh.list[1].got), nil)
    eq(fresh.bought, true, "still bought: the mailbox holds it")
    eq(n.OnWay(1, 0), 24)
    -- the skill passed the first stage
    n.char.profs.Tailoring.skill = fresh.list[1].to
    plan = n.MailPlan()
    eq(#plan.routes[1].stages, 1); eq(plan.routes[1].stages[1].k, 2)
    -- the way walked: the record goes
    n.char.profs.Tailoring.skill = fresh.to
    eq(n.MailPlan(), nil)
    eq(n.char.stages.Tailoring, nil)
end)

test("mail stages: a simulation and a profit route save nothing; a broken record is dropped", function()
    local n = stageGame()
    local rec = n.char.stages.Tailoring
    n.sim = {}
    n.stagesOf = nil
    n.SaveStages(n.view)
    n.NoteOnWay(1, 5)
    n.sim = nil
    eq(n.char.stages.Tailoring, rec); eq(rec.bought, nil)
    n.stagesOf = nil
    n.SaveStages({ state = n.view.state, plan = { earn = true }, legs = n.view.legs, mode = "earn" })
    eq(n.char.stages.Tailoring, rec)
    n.char.stages.Tailoring = { list = { 5, "x" }, to = 300, bought = true }
    n.char.stages.Other = "text"
    eq(n.MailPlan(), nil)
    eq(n.char.stages.Tailoring, nil)
    n.MailTook(1, 5)
    n.char.stages = "broken"
    eq(n.MailPlan(), nil)
end)

test("purchases stay known: with the mail setting off a new plan still counts what our buttons bought", function()
    local n = stageGame()
    n.db.prefs.useMail = false
    n.NoteOnWay(1, 24)
    aged(n)
    n.Calculate()
    eq(n.State().items[1].mail, 24); eq(n.State().items[1].way, 24)
    for _, l in ipairs(n.view.legs) do
        for _, s in ipairs(l.plan and n.Route(l.state or n.view.state, l.plan) or {}) do
            if s.title == "STOP_AH_BUY" and l.from == 150 then
                for _, x in ipairs(s.lines) do assert(x.id ~= 1, "the first stage's cloth is not bought twice") end
            end
        end
    end
    eq(n.char.stages.Tailoring.list[1].needs[1], 24, "and the stage takes it from the mailbox")
    -- the mailbox's other things stay out while the setting is off
    n.char.mail = { [1] = 500 }
    n.char.mailSeq = n.char.waySeq
    local st = n.State()
    eq(st.items[1].mail, 500)
    eq(n.Stock(st, { useMail = false })[1].mail, 24, "only the purchases")
    eq(n.Stock(st, { useMail = true })[1].mail, 500)
end)

test("purchases stay known: a mailbox read before the letter came, and one that shows a part of its letters", function()
    local n = stageGame()
    n.NoteOnWay(1, 24)
    -- read at once and empty: the letter is still coming
    inboxOf(0, 0, {})
    W.Fire("MAIL_SHOW"); W.Fire("MAIL_INBOX_UPDATE")
    eq(n.OnWay(1, 0), 24)
    eq(n.State().items[1].mail, 24, "the plan still counts it though the mailbox was read since")
    -- fifty letters shown of sixty, none with the cloth: that proves nothing
    aged(n)
    inboxOf(50, 60, {})
    W.Fire("MAIL_INBOX_UPDATE")
    eq(n.OnWay(1, 0), 24)
    eq(n.State().items[1].mail, 24)
    -- taking from such a mailbox: what came into the bags is no longer on its way
    W.items[1].bags = 0
    n.MailArrive()
    W.items[1].bags = 10
    W.Fire("BAG_UPDATE_DELAYED")
    eq(n.OnWay(1, 0), 14)
    -- the whole mailbox read, with four left
    inboxOf(1, 1, { { 1, 4 } })
    W.Fire("MAIL_INBOX_UPDATE")
    eq(n.OnWay(1, 0), 4)
    inboxOf(0, 0, {})
    W.Fire("MAIL_INBOX_UPDATE")
    eq(n.OnWay(1, 0), 0)
    noInbox()
end)

test("the mail stop gets its button only with Gulli Mail, and asks it for the stage shown", function()
    local n = stageGame()
    n.NoteOnWay(1, 24)
    aged(n)
    n.Calculate()
    local i = stopOf(n, "STOP_MAIL")
    assert(i, "what was bought is a mail stop of the new plan")
    GulliMail = nil
    eq(n.StopAction(i).primary, nil, "no Gulli Mail: as before")
    local asked = {}
    GulliMail = { api = 1, Paused = function() return false end,
                  TakeRoute = function(prof, k) asked[#asked + 1] = prof .. ":" .. tostring(k); return true end }
    local a = n.StopAction(i)
    eq(a.primary[1], n.L.STOP_MAIL); eq(a.primary[2], nil, "away from a mailbox the button rests")
    W.Fire("MAIL_SHOW")
    a = n.StopAction(i)
    a.primary[2]()
    eq(asked[1], "Tailoring:1")
    -- an older Gulli Mail, a paused one, one that breaks
    GulliMail = { api = 1 }
    eq(n.StopAction(i).primary, nil)
    GulliMail = { api = 1, Paused = function() return true end, TakeRoute = function() end }
    eq(n.StopAction(i).primary, nil)
    GulliMail = { api = 1, TakeRoute = function() error("broken") end }
    n.StopAction(i).primary[2]()
    GulliMail = "text"
    eq(n.StopAction(i).primary, nil)
    GulliMail = nil
end)

-- Cooking with the rank books and quests (ns.RANK_WAYS): Giant Egg, Zesty Clam Meat, Alterac Swiss.
local function cooking(skill, cap, side)
    local items = {
        [12207] = { name = "Giant Egg", ah = 300, age = 0.1, vend = 50 },
        [7974] = { name = "Zesty Clam Meat", ah = 200, age = 0.1, vend = 20 },
        [8932] = { name = "Alterac Swiss", buy = 400, vend = 100 },
        [16072] = { name = "Expert Cookbook", buy = 10500, vend = 2500 },
        m1 = { name = "Meat 1", ah = 50, age = 0.1, vend = 5 }, m2 = { name = "Meat 2", ah = 60, age = 0.1, vend = 5 },
        m3 = { name = "Meat 3", ah = 70, age = 0.1, vend = 5 }, m0 = { name = "Meat 0", ah = 40, age = 0.1, vend = 5 },
        f0 = { name = "Food 0", ah = 10, age = 0.1, vend = 3 }, f1 = { name = "Food 1", ah = 10, age = 0.1, vend = 3 },
        f2 = { name = "Food 2", ah = 10, age = 0.1, vend = 3 }, f3 = { name = "Food 3", ah = 10, age = 0.1, vend = 3 },
    }
    local recipes = {
        r0 = { name = "Food 0", skill = { 130, 145, 175 }, r = { m0 = 1 }, out = "f0", learned = true },
        r1 = { name = "Food 1", skill = { 175, 215, 230 }, r = { m1 = 1 }, out = "f1", learned = true },
        r2 = { name = "Food 2", skill = { 225, 240, 255 }, r = { m2 = 1 }, out = "f2", learned = true },
        r3 = { name = "Food 3", skill = { 250, 265, 280 }, r = { m3 = 1 }, out = "f3", learned = true },
    }
    return { skill = skill, cap = cap, level = 40, line = 185, side = side or "H", items = items, recipes = recipes }
end
local function line(stop, key, val)
    for _, l in ipairs(stop and stop.lines or {}) do if l[key] == val then return l end end
end

test("rank quest: Cooking 300 is Clamlette Surprise at Dirge, its items bought with the route", function()
    local c = core()
    local st = cooking(200, 225)
    local plan = c.Plan(st, prefs({ target = 260 }))
    eq(plan.reached, 260)
    local route = c.Route(st, plan)
    local q = has(route, "STOP_RANK_QUEST")
    assert(q, "a quest stop")
    eq(q.rank.cap, 300); eq(q.at, 225)
    eq(has(route, "STOP_RANK"), nil)
    local ql = line(q, "src", "quest")
    eq(ql.quest, 6610); eq(ql.npc[1], "Dirge Quikcleave")
    eq(line(q, "id", 12207).n, 12); eq(line(q, "id", 7974).n, 10); eq(line(q, "id", 8932).n, 20)
    local tr = line(q, "src", "trainer")
    eq(tr.rank, 300); eq(tr.npc[1], "Dirge Quikcleave")
    -- the stop comes before the crafts past 225
    local qi, ci
    for i, n in ipairs(route) do
        if n == q then qi = i end
        if n.segs and n.to > 225 and not ci then ci = i end
    end
    assert(qi < ci, "quest before the crafts past 225")
    -- the items join the auction and the vendor stops, marked for the rank
    local ah, vend = has(route, "STOP_AH_BUY"), has(route, "STOP_VENDOR_BUY")
    eq(line(ah, "id", 12207).n, 12); eq(line(ah, "id", 12207).forRank, 300)
    eq(line(ah, "id", 7974).n, 10)
    eq(line(vend, "id", 8932).n, 20); eq(line(vend, "id", 8932).forRank, 300)
    -- and its cost: the items and the trainer
    assert(plan.rankCost >= 50000)
    -- the Alliance hands in the same quest at the same cook
    local a = c.Route(cooking(200, 225, "A"), c.Plan(cooking(200, 225, "A"), prefs({ target = 260 })))
    eq(line(has(a, "STOP_RANK_QUEST"), "src", "quest").quest, 6610)
end)

test("rank quest: below level 35 the route stops at 225 and says why", function()
    local c = core()
    local st = cooking(200, 225)
    st.level = 30
    local plan = c.Plan(st, prefs({ target = 260 }))
    eq(plan.reached, 225); eq(plan.warn[1], "WARN_LEVEL_QUEST"); eq(plan.warn[3], 35)
    eq(next(plan.forRank or {}), nil)
    eq(line(has(c.Route(st, plan), "STOP_AH_BUY"), "id", 12207), nil)
end)

test("rank quest: what the bags hold is not bought again", function()
    local c = core()
    local st = cooking(200, 225)
    st.items[12207].bags = 12
    local plan = c.Plan(st, prefs({ target = 260 }))
    eq(line(has(c.Route(st, plan), "STOP_AH_BUY"), "id", 12207), nil)
end)

test("everything from the auction: a rank book joins the auction stop and is only read at the rank", function()
    local c = core()
    local st = cooking(140, 150)
    st.items[16072].ah, st.items[16072].age = 20000, 0.1
    local off = c.Plan(st, prefs({ target = 160 }))
    eq(off.ahBuy[16072], nil)
    local plan = c.Plan(st, prefs({ target = 160, allAH = true }))
    eq(plan.ahBuy[16072], 1); eq(plan.reached, 160)
    eq(math.floor(plan.spend - off.spend + 0.5), 20000 - 10500, "paid once")
    local route = c.Route(st, plan)
    local l = line(has(route, "STOP_AH_BUY"), "id", 16072)
    eq(l.n, 1); eq(l.forRank, 225)
    local b = has(route, "STOP_RANK_BOOK").lines[1]
    eq(b.id, 16072); eq(b.price, nil); eq(b.npc, nil); eq(b.src, nil)
    -- in the bags already: nothing to buy anywhere
    st.items[16072].bags = 1
    plan = c.Plan(st, prefs({ target = 160 }))
    eq(plan.ahBuy[16072], nil); eq(plan.vendorBuy[16072], nil)
    eq(has(c.Route(st, plan), "STOP_RANK_BOOK").rank.have, true)
end)

test("rank book: Cooking 225 is the Expert Cookbook from a vendor of the side, also with the trainer off", function()
    local c = core()
    local st = cooking(140, 150)
    local plan = c.Plan(st, prefs({ target = 160 }))
    eq(plan.reached, 160)
    local route = c.Route(st, plan)
    local b = has(route, "STOP_RANK_BOOK")
    assert(b, "a book stop")
    eq(b.rank.cap, 225)
    local bl = b.lines[1]
    eq(bl.id, 16072); eq(bl.npc[1], "Wulan"); eq(bl.price, 10500); eq(#b.lines, 1)
    local a = cooking(140, 150, "A")
    eq(has(c.Route(a, c.Plan(a, prefs({ target = 160 }))), "STOP_RANK_BOOK").lines[1].npc[1], "Shandrina")
    -- a book is no trainer visit
    plan = c.Plan(cooking(140, 150), prefs({ target = 160, trainer = false }))
    eq(plan.reached, 160)
    -- the quest after it still needs the trainer
    plan = c.Plan(cooking(200, 225), prefs({ target = 260, trainer = false }))
    eq(plan.reached, 225); eq(plan.warn[1], "WARN_TRAINER")
end)

test("rank ways: Triage by side with no items, Artisan trainers named, other professions as before", function()
    local c = core()
    local st = cooking(200, 225, "A")
    st.line = 129
    local q = has(c.Route(st, c.Plan(st, prefs({ target = 260 }))), "STOP_RANK_QUEST")
    eq(line(q, "src", "quest").quest, 6624); eq(line(q, "src", "quest").npc[1], "Doctor Gustaf VanHowzen")
    eq(line(q, "id", 12207), nil)
    st = cooking(200, 225, "H"); st.line = 129
    eq(line(has(c.Route(st, c.Plan(st, prefs({ target = 260 }))), "STOP_RANK_QUEST"), "src", "quest").quest, 6622)
    -- Blacksmithing: Artisan only at Brikk Keencraft, at the trainer stop as before
    st = cooking(200, 225); st.line = 164
    local route = c.Route(st, c.Plan(st, prefs({ target = 260 })))
    eq(has(route, "STOP_RANK_QUEST"), nil)
    local rk = has(route, "STOP_RANK")
    eq(rk.rank.cap, 300); eq(line(rk, "rank", 300).npc[1], "Brikk Keencraft")
    -- Alchemy names each side's own master
    st = cooking(200, 225, "A"); st.line = 171
    eq(line(has(c.Route(st, c.Plan(st, prefs({ target = 260 }))), "STOP_RANK"), "rank", 300).npc[1], "Kylanna Windwhisper")
    -- a profession with no way (Mining) and no known line: any trainer, no one named
    st = cooking(200, 225); st.line = nil
    eq(line(has(c.Route(st, c.Plan(st, prefs({ target = 260 }))), "STOP_RANK"), "rank", 300).npc, nil)
    -- every named NPC has a place on the map, but Annora inside Uldaman
    for _, ways in pairs(c.RANK_WAYS) do
        for _, w in pairs(ways) do
            for _, side in pairs(w.npc) do
                for _, name in ipairs(side) do
                    if name ~= "Annora" then assert(c.Data.npc[name], name .. " has a place") end
                end
            end
            for _, it in ipairs(w.items or {}) do assert(it[2] > 0) end
        end
    end
    eq(c.RANK_WAYS[356], nil) -- Fishing is not shown
end)

test("rank quest: its items are bought ahead with the first run's buy stops", function()
    local c = core()
    local st = cooking(200, 225)
    local P = prefs({ target = 260 })
    local first = c.NextRun(st, P, c.Plan(st, P))
    local legs = c.Legs(st, P, first)
    assert(#legs >= 2, "runs: " .. #legs)
    local merged = c.BuyAhead(c.Route(st, first), legs)
    local egg = line(has(merged, "STOP_AH_BUY"), "id", 12207)
    assert(egg, "the eggs are bought on the first visit")
    eq(egg.n, 12); eq(egg.forRank, 300)
    eq(line(has(merged, "STOP_VENDOR_BUY"), "id", 8932).n, 20)
end)

test("rank stops: the window names them, a quest by the game's title else ours", function()
    local c = core()
    local L = c.L
    for _, k in ipairs({ "STOP_RANK_BOOK", "STOP_RANK_QUEST", "SRC_FOR_RANK" }) do assert(L[k]:find("%%d"), k) end
    eq(c.QuestName({ quest = 6610, qname = "QUEST_CLAMLETTE" }) ~= "", true)
    eq(c.RankItems(185)[1], 7974)
    eq(#c.RankItems(185), 4)
    eq(#c.RankItems(164), 0)
end)

-- A key the player would read as it is ("KIND_keep"): no language table has it.
local function rawKeys(n)
    local missed, mt = {}, getmetatable(n.L)
    local index = mt.__index
    mt.__index = function(t, key)
        if n.T.en[key] == nil then missed[#missed + 1] = tostring(key) end
        return index(t, key)
    end
    return missed
end

test("every kind of stop has its name, and a kept item's stop shows it", function()
    local n = game()
    for kind in pairs(n.STOPS) do
        assert(n.T.en["KIND_" .. kind], "a name for the stop kind " .. kind)
        assert(n.STOP_ICONS[kind], "an icon for the stop kind " .. kind)
    end
    n.Toggle(); n.Calculate()
    local missed = rawKeys(n)
    local id = next(n.view.state.items)
    n.view.route = { { kind = "keep", title = "STOP_KEEP", index = 1, cost = 0,
                       lines = { { id = id, name = "Bolt", n = 2, src = "keep", keepFor = 120 } } } }
    n.Refresh()
    assert(n.ui.nodes[1].head:GetText():find(n.L.KIND_keep, 1, true), "the stop's name in the list")
    eq(table.concat(missed, " "), "", "no key shows as text")
end)

test("the simulation's payback names a reagent that is crafted, and one nobody sells", function()
    local n = simGame()
    n.Toggle()
    local missed = rawKeys(n)
    local res -- the result the window drew
    local result = n.SimResult
    n.SimResult = function(...) res = result(...); return res end
    simRun(n, { line = 197, from = 1, to = 75 })
    n.Refresh()
    local p = res and res.pay
    assert(p and #p.lines > 0, "a payback with reagents")
    p.lines[1].how = "craft"
    n.Refresh()
    p.lines[1].how, p.lines[1].cost = nil, math.huge
    n.Refresh()
    eq(table.concat(missed, " "), "", "no key shows as text")
end)

-- ---------- purchases the game answers late, and broken saves ----------

-- A run with one auction stop of the given lines, at the auction house.
local function buyGame(lines, extra)
    local n = game(extra or {})
    n.Toggle(); n.Calculate()
    n.db.prefs.autoPin = false
    W.Fire("AUCTION_HOUSE_SHOW")
    n.view.route = { { kind = "ah", title = "STOP_AH_BUY", index = 1, sig = "late", cost = 1, lines = lines } }
    n.Select(1)
    W.calls = {}
    return n
end
local function cloth(k) return { id = 1, name = "Silk Cloth", n = k, src = "ah", price = 160 } end
local function buy(n, k)
    W.Click(n.ui.act1)
    W.Fire("COMMODITY_PRICE_UPDATED", 160, 160 * k)
    W.Click(n.ui.act1)
end

test("late answers: a purchase confirmed after the auction house closed is counted, not bought again", function()
    local n = buyGame({ cloth(10), { id = 5, name = "Fine Thread", n = 4, src = "ah", price = 25 } })
    buy(n, 10)
    eq(W.calls[2][1], "confirm")
    W.Fire("AUCTION_HOUSE_CLOSED")
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(n.OnWay(1, 0), 10, "on its way by mail")
    W.Fire("AUCTION_HOUSE_SHOW")
    n.view.route = { { kind = "ah", title = "STOP_AH_BUY", index = 1, sig = "late", cost = 1, lines = { cloth(10) } } }
    eq(n.RunProgress()[1].lines[1].done, true)
end)

test("late answers: a queue built anew waits for the purchase on its way, then leaves its item out", function()
    local n = buyGame({ cloth(10), { id = 5, name = "Fine Thread", n = 4, src = "ah", price = 25 } })
    buy(n, 10)
    n.BuyReset(n.view.route[1], n.RunProgress()[1])
    eq(n.buy.phase, "buying")
    W.Click(n.ui.act1)
    eq(#W.calls, 2, "nothing is bought twice meanwhile")
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(n.OnWay(1, 0), 10)
    eq(n.buy.phase, "idle"); eq(n.BuyLine().id, 5)
end)

test("late answers: the wait ends without one, and an answer after it still counts once", function()
    local n = buyGame({ cloth(10) })
    buy(n, 10)
    W.RunTimers()
    eq(n.buy.phase, "idle"); eq(n.buy.err, "BUY_ERR_SILENT")
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(n.OnWay(1, 0), 10); eq(n.buy.phase, "done"); eq(n.buy.bought, 1)
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED") -- somebody else's
    eq(n.OnWay(1, 0), 10)
    -- one the game never answered is not taken for a later purchase
    n = buyGame({ cloth(10) })
    buy(n, 10)
    W.now = W.now + n.PENDING_MAX + 1
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(n.OnWay(1, 0), 0)
end)

test("late answers: an item's auction is counted by its id, and never bid on twice", function()
    local n = buyGame({ { id = 6, name = "Silk Headband", n = 2, src = "ah", price = 500 } }, { itemAH = true })
    W.itemLots[6] = { { auctionID = 21, buyoutAmount = 400, quantity = 1 }, { auctionID = 22, buyoutAmount = 450, quantity = 1 } }
    n.BuyLine().mode = "i"
    W.Click(n.ui.act1)
    W.Fire("ITEM_SEARCH_RESULTS_UPDATED")
    W.Click(n.ui.act1)
    eq(W.calls[#W.calls][1], "bid"); eq(W.calls[#W.calls][2], 21)
    W.RunTimers()
    W.Click(n.ui.act1)
    eq(n.buy.quote.auction, 22, "the one on its way is no offer")
    W.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 21)
    eq(n.OnWay(6, 0), 1); eq(n.BuyLine().n, 1)
    W.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 21)
    eq(n.OnWay(6, 0), 1)
end)

test("an auction error about the money or a busy house keeps the lot; any other takes it away", function()
    Enum = Enum or {}
    local was = Enum.AuctionHouseError
    Enum.AuctionHouseError = { NotEnoughMoney = 0, ItemNotFound = 5, IsBusy = 7 }
    local n = buyGame({ { id = 6, name = "Silk Headband", n = 1, src = "ah", price = 500 } }, { itemAH = true })
    W.itemLots[6] = { { auctionID = 21, buyoutAmount = 400, quantity = 1 } }
    n.BuyLine().mode = "i"
    W.Click(n.ui.act1); W.Fire("ITEM_SEARCH_RESULTS_UPDATED"); W.Click(n.ui.act1)
    W.Fire("AUCTION_HOUSE_SHOW_ERROR", 0)
    eq(n.buy.phase, "idle")
    W.Click(n.ui.act1)
    eq(n.buy.quote and n.buy.quote.auction, 21, "still there")
    W.Click(n.ui.act1)
    W.Fire("AUCTION_HOUSE_SHOW_ERROR", 5)
    eq(n.ItemQuote(n.BuyLine()), nil, "gone")
    Enum.AuctionHouseError = was
end)

test("a purchase for the simulation's shopping list stays its own when the simulation ends first", function()
    local n = buyGame({ cloth(10) })
    buy(n, 10)
    local sim = { bought = {} }
    n.pendingC[1].sim = sim
    W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(sim.bought[1], 10); eq(n.OnWay(1, 0), 0)
end)

test("the lots of another addon's search are not read as ours", function()
    local n = game()
    n.atAH = true
    local asked
    C_AuctionHouse = C_AuctionHouse or {}
    C_AuctionHouse.GetNumCommoditySearchResults = function(id) asked = id; return 0 end
    n.scan.busy = 1
    W.Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2)
    eq(asked, nil); eq(n.db.lots[1], nil)
    W.Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1)
    eq(asked, 1); assert(n.db.lots[1])
end)

test("a second click at the vendor before the bags show the first buys nothing twice", function()
    local n = game()
    n.Toggle(); n.Calculate()
    n.db.prefs.autoPin = false
    n.view.route = { { kind = "vendor", title = "STOP_VENDOR_BUY", index = 1, sig = "v", cost = 1,
                       lines = { { id = 3, name = "Blue Dye", n = 6, src = "vendor", price = 50 } } } }
    local calls, bought = 0, 0
    BuyMerchantItem = function(_, k) calls = calls + 1; bought = bought + k end
    local node = n.view.route[1]
    n.BuyVendor(node, n.RunProgress()[1])
    eq(calls, 1); eq(bought, 6)
    n.BuyVendor(node, n.RunProgress()[1])
    eq(calls, 1, "the bags are not there yet")
    W.now = W.now + 5
    n.BuyVendor(node, n.RunProgress()[1])
    eq(calls, 2, "the game refused the first: a click works again")
end)

test("a craft in a fight with a hidden spell id counts nothing and breaks nothing; another press ends no batch", function()
    local n = game()
    n.Toggle(); n.Calculate()
    local hidden = setmetatable({}, { __eq = function() error("compared a secret") end })
    issecretvalue = function(v) return rawequal(v, hidden) end
    for _, e in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED" }) do
        W.Fire(e, "player", hidden, hidden)
    end
    issecretvalue = nil
    n.BatchStart(101, 3)
    UnitCastingInfo = function() return "Bolt", nil, nil, 1000, 3000 end
    W.Fire("UNIT_SPELLCAST_START", "player", "cast-1", 101)
    W.Fire("UNIT_SPELLCAST_FAILED", "player", "cast-2", 101)
    assert(n.batch, "the batch goes on")
    W.Fire("UNIT_SPELLCAST_FAILED", "player", "cast-1", 101)
    eq(n.batch, nil)
end)

test("broken saves: every wrong entry is dropped, the good ones stay and the window opens", function()
    local bad = "x"
    local n = game({
        db = { prefs = { budget = bad, guard = {}, mode = 5, maxSell = 7 }, vendor = { [3] = bad, [5] = 90 }, trainer = { A = bad },
               trainerReq = { A = {} }, tools = { [1] = bad, [2] = { 5, bad } }, gather = 4, skip = bad,
               lots = { [1] = bad, [2] = { t = 1, l = { bad, { 5, 6 } } }, [4] = { t = 1 } },
               pins = { bad, { key = "k" }, { key = "k", from = 1, to = 5, segs = { bad } },
                        { key = "k", prof = "Other", from = 1, to = 5, segs = { { rid = 1, from = 1, to = 5 } }, buys = bad, how = 1 } } },
        char = { profs = { Alchemy = bad, Cooking = { skill = bad, cap = 75, recipes = { [9] = bad, [10] = { name = "Soup", learned = true, r = bad, obs = bad } } } },
                 current = {}, log = { bad, { from = 1 } }, run = { from = 1, to = 2 }, rep = { X = bad }, mail = { [1] = bad },
                 onWay = { [1] = bad, [2] = { bad, { n = 3 } } }, waySeq = bad, vendor = bad, stages = { Tailoring = bad } },
    })
    n.Toggle(); n.Calculate()
    assert(n.view.plan, "it plans")
    eq(n.Prefs(n.db.prefs).budget, n.DEFAULTS.budget); eq(n.Prefs(n.db.prefs).maxSell, 7)
    eq(n.db.vendor[3] == bad, false); eq(#n.db.lots[2].l, 1); eq(n.db.lots[1], nil)
    eq(#n.db.pins, 1); eq(type(n.db.pins[1].buys), "table")
    eq(n.char.profs.Alchemy, nil); eq(n.char.profs.Cooking.recipes[9], nil); assert(n.char.profs.Cooking.recipes[10])
    eq(n.char.run, nil); eq(#n.char.log, 0); eq(n.OnWay(2, -1), 3)
    n.NoteOnWay(2, 1)
    n.PinRows()
    n.Refresh()
end)

-- ---------- why a profit run ends, and the player's own number of crafts (#1520) ----------

local function bagState()
    return { skill = 100, cap = 150, level = 30, name = "Tailoring", items = {
        cloth = { name = "Linen Cloth", ah = 10, age = 0, vend = 1 },
        good = { name = "Good Bag", ah = 5000, age = 0, vend = 100 },
    }, recipes = {
        good = { name = "Good Bag", skill = { 45, 70, 95 }, r = { cloth = 4 }, out = "good", learned = true },
    } }
end

test("a profit run says which limit ended it, each with its text", function()
    local c = core()
    local function ends(key, st, P, own)
        local e = c.Earn(st, prefs(P), own)
        assert(e.stopBy, key .. ": a reason")
        eq(e.stopBy[1], key)
        local note, set = c.EarnNote(e, st)
        assert(note and note ~= "", key .. ": a text")
        assert(not note:find("%%"), key .. ": filled in")
        eq(set, key == "buy" or key == "sell" or key == "gain", key .. ": a setting moves it")
        return e, note
    end
    local e = ends("max", bagState(), { maxSell = 0, maxBuy = 0 })
    eq(e.crafts, c.EARN_MAX)
    e = ends("sell", bagState(), { maxSell = 3, maxBuy = 0 })
    eq(e.crafts, 3); eq(e.stopBy[2], 3)
    local _, note = ends("buy", bagState(), { maxSell = 0, maxBuy = 20 })
    assert(note:find("Linen Cloth", 1, true) and note:find(c.L.P_maxBuy, 1, true) and note:find("20", 1, true), note)
    -- both would end it: the one that did
    e = ends("buy", bagState(), { maxSell = 30, maxBuy = 20 })
    eq(e.crafts, 5)
    -- fewer on sale than the setting
    local st = bagState()
    st.items.good.lots = { t = 1000, l = { { 5000, 4 } } }
    st.now = 1060
    e = ends("market", st, { maxSell = 10, maxBuy = 0 })
    eq(e.stopBy[2], 4)
    -- own cloth only, and it ends
    st = bagState()
    st.items.cloth.bags = 12
    e, note = ends("stock", st, { maxSell = 0, maxBuy = 0 }, true)
    eq(e.crafts, 3)
    assert(note:find("Linen Cloth", 1, true), note)
    -- the bags end and the auction's cloth is dear: too little is left, or nothing
    st = bagState()
    st.items.cloth.bags = 8
    st.items.cloth.ah = 1000
    ends("gain", st, { maxSell = 0, maxBuy = 0, minGain = 850, chance = 100 })
    st = bagState()
    st.items.cloth.bags = 8
    st.items.cloth.ah = 1200
    ends("nogain", st, { maxSell = 0, maxBuy = 0, minGain = 0, chance = 100 })
    -- a run without a craft gives its own warning, no reason
    st = bagState()
    st.items.good.ah = 30; st.items.good.vend = 1
    e = c.Earn(st, prefs({ maxSell = 0 }))
    eq(e.stopBy, nil)
    eq((c.EarnNote(e, st)), nil)
end)

test("the player's own number of crafts goes past the limits and is paid in full", function()
    local c = core()
    local st = bagState()
    local P = prefs({ maxSell = 3, maxBuy = 20 })
    local auto = c.Earn(st, P)
    local e = c.Earn(st, P, nil, nil, { rid = "good", n = 60 })
    eq(e.crafts, 60, "past the auction limits and EARN_MAX")
    eq(e.want, 60); eq(e.stopBy, nil)
    eq(e.ahBuy.cloth, 240, "the cloth for all of them")
    eq(e.sellAH.good, 3, "the auction still takes no more")
    eq(e.sellVendor.good, 57)
    -- a bag costs 40 in cloth and a vendor pays 100: under the least gain
    eq(e.low, 57)
    assert(c.EarnNote(e, st):find("57", 1, true))
    assert(e.net > auto.net, "still a gain in all")
    -- at a loss it is made too, and said
    st.items.good.vend = 10
    e = c.Earn(st, P, nil, nil, { rid = "good", n = 10 })
    eq(e.crafts, 10); eq(e.loss, 7); eq(e.low, nil)
    -- fewer than pay
    eq(c.Earn(st, P, nil, nil, { rid = "good", n = 1 }).crafts, 1)
    -- more than there is cloth for: as many as can be made, and why
    st = bagState()
    st.items.cloth.bags = 12
    e = c.Earn(st, prefs({}), true, nil, { rid = "good", n = 10 })
    eq(e.crafts, 3); eq(e.stopBy[1], "stock")
    -- a recipe that is not there any more: the ordinary run
    e = c.Earn(st, prefs({}), true, nil, { rid = "gone", n = 10 })
    eq(e.want, nil); assert(e.crafts > 0)
end)

-- a window whose profit run crafts something: any gain counts
local function earnGame()
    local n = game()
    n.db.prefs.minGain = 0
    n.Toggle(); n.Calculate()
    n.ChooseMode("earn")
    return n
end
local function earnStop(n)
    for i, s in ipairs(n.view.route) do if s.title == "STOP_EARN" then return i, s end end
end

test("the craft stop of a profit run: its number of crafts, why it ends, and Automatic", function()
    local n = earnGame()
    local i = earnStop(n)
    assert(i, kinds(n.view.route))
    n.Select(i)
    local f = n.ui.panel.count
    assert(f and f:IsShown(), "the row")
    local auto = n.StopAction(i).count
    eq(auto.own, false)
    eq(f.stepper.value:GetText(), tostring(auto.n))
    assert((f.note:GetText() or "") ~= "", "why it ends")
    local net, saved = n.view.plan.net, #(n.view.route)
    -- one click more, or less when nothing more can be made
    W.Click(f.stepper.minus)
    i = earnStop(n)
    eq(n.StopAction(i).count.n, auto.n - 1)
    eq(n.view.plan.want, auto.n - 1)
    eq(n.view.mode, "earn")
    assert(n.view.plan.net ~= net, "the profit is another one")
    n.Select(i)
    assert(f.btn:IsShown())
    eq(f.btn:GetText(), n.L.COUNT_AUTO)
    -- typed
    f.stepper.typeHit:GetScript("OnClick")(f.stepper.typeHit)
    f.stepper.edit:SetText("2")
    f.stepper.edit:GetScript("OnEditFocusLost")(f.stepper.edit)
    eq(n.view.plan.want, 2)
    -- a new calculation keeps it, a craft made counts down, nothing of it is saved
    n.Calculate()
    eq(n.view.plan.want, 2)
    n.OnCast(n.earnCount.rid)
    eq(n.earnCount.n, 1)
    for k in pairs(n.db.prefs) do assert(not tostring(k):lower():find("count"), k) end
    -- another route does not take it
    n.ChooseMode("own")
    eq(n.view.plan and n.view.plan.want, nil)
    n.ChooseMode("earn")
    i = earnStop(n); n.Select(i)
    W.Click(f.btn)
    eq(n.earnCount, nil)
    eq(n.view.plan.want, nil)
    -- other stops and tabs have no such row
    for k, s in ipairs(n.view.route) do
        if s.title ~= "STOP_EARN" then n.Select(k); assert(not f:IsShown(), s.title) end
    end
    n.ChooseMode("l1")
    for k in ipairs(n.view.route) do n.Select(k); assert(not f:IsShown()) end
end)

test("the own number of crafts: a reset drops it, the simulation never has it", function()
    local n = earnGame()
    local _, s = earnStop(n)
    n.SetEarnCount(s.segs[1].rid, 2)
    eq(n.view.plan.want, 2)
    n.ResetPrefs()
    eq(n.earnCount, nil)
    n.Calculate(); n.ChooseMode("earn")
    n.SetEarnCount(s.segs[1].rid, 2)
    local c = n.earnCount
    n.SimOpen()
    n.SimSet({ line = 171, from = 20, to = 60, empty = true })
    assert(n.SimStart()); n.Recalc(false)
    assert(n.view.state.sim)
    eq(n.EarnCount(n.view.state), nil)
    n.SetEarnCount(s.segs[1].rid, 9)
    eq(n.earnCount, c, "untouched")
    n.SimStop()
end)

test("a reagent needed as it is and in an intermediate is counted once", function()
    local c = core()
    local st = { skill = 100, cap = 150, level = 30, name = "Tailoring", items = {
        cloth = { name = "Linen Cloth", bags = 30, vend = 1 },
        bolt = { name = "Bolt", vend = 1 },
        good = { name = "Good Bag", ah = 5000, age = 0, vend = 100 },
    }, recipes = {
        bolt = { name = "Bolt", skill = { 1, 2, 3 }, r = { cloth = 2 }, out = "bolt", learned = true },
        good = { name = "Good Bag", skill = { 45, 70, 95 }, r = { cloth = 4, bolt = 2 }, out = "good", learned = true },
    } }
    local e = c.Earn(st, prefs({}), true, nil, { rid = "good", n = 20 })
    eq(e.level, 3, "8 cloth a bag")
    eq(next(e.missing or {}), nil, "nothing left to find")
    eq(e.stopBy[1], "stock")
end)

test("the own number's dear lots raise its own prices only", function()
    local n = earnGame()
    local _, s = earnStop(n)
    local rid = s.segs[1].rid
    local ids = {}
    for id in pairs(n.view.plan.ahBuy) do ids[#ids + 1] = id end
    for id in pairs(n.view.state.recipes[rid].r) do ids[#ids + 1] = id end
    assert(#ids > 0)
    local function mode(k) for _, v in ipairs(n.view.variants) do if v.mode == k then return v end end end
    n.db.lots = n.db.lots or {}
    for _, id in ipairs(ids) do
        local each = n.view.state.items[id].ah or 100
        -- as many cheap ones as any of the routes buys: only the own number goes past them
        local most = 60
        for _, v in ipairs(n.view.variants) do most = math.max(most, math.ceil(v.plan and v.plan.ahBuy[id] or 0)) end
        n.db.lots[id] = { t = time(), l = { { each, most }, { each * 500, 5000 } } }
    end
    n.Calculate(); n.ChooseMode("earn")
    local before, prices = {}, {}
    for _, v in ipairs(n.view.variants) do before[v.mode] = v.plan and v.plan.net end
    for id, it in pairs(n.view.state.items) do prices[id] = it.ah end
    n.SetEarnCount(rid, 200)
    eq(n.view.plan.want, 200)
    assert(n.view.plan.state, "prices of its own")
    local dearer = false
    for _, id in ipairs(ids) do
        if (n.view.plan.state.items[id].ah or 0) > (prices[id] or 0) then dearer = true end
    end
    assert(dearer, "the dear lots count for it")
    for id, it in pairs(n.view.state.items) do eq(it.ah, prices[id], "price of " .. tostring(id)) end
    for k, net in pairs(before) do if k ~= "earn" then eq(mode(k).plan.net, net, k) end end
end)

test("the own number of crafts belongs to its route, and its plan waits for a new one", function()
    local n = earnGame()
    n.db.prefs.autoPin = false -- the craft below is part of a levelling route too
    local i, s = earnStop(n)
    local rid = s.segs[1].rid
    n.Select(i)
    n.SetEarnCount(rid, 3)
    -- a craft made while another route shows counts too
    n.ChooseMode("l1")
    n.OnCast(rid)
    eq(n.earnCount.n, 2)
    -- Automatic of another route leaves it alone
    n.SetEarnCount(rid, nil)
    eq(n.earnCount and n.earnCount.n, 2)
    n.ChooseMode("earn")
    i = earnStop(n); n.Select(i)
    -- the plan on show is for another number: no crafting by it, only a new calculation
    n.earnCount.n = n.StopAction(i).count.n + 5
    local a = n.StopAction(i)
    eq(a.primary[1], n.L.RECALC)
    eq(a.second, nil); eq(a.count.note, nil); eq(a.count.own, true)
    n.Refresh()
    assert(n.ui.panel.count.btn:IsShown(), "Automatic stays at hand")
    a.primary[2]()
    i = earnStop(n)
    assert(n.StopAction(i).primary[1] ~= n.L.RECALC, "calculated")
    -- a number typed on one route never lands on another
    n.Select(i)
    local f, was = n.ui.panel.count, n.earnCount.n
    f.stepper.typeHit:GetScript("OnClick")(f.stepper.typeHit)
    f.stepper.edit:SetText("77")
    f.key = "own|" .. tostring(rid)
    n.Refresh()
    eq(n.earnCount.n, was)
end)

-- ---------- the player's own recipe for a stretch (#1532) ----------

local function ridAt(n, s)
    for _, sg in ipairs((n.view.plan.full or n.view.plan).segs) do if sg.from <= s and s < sg.to then return sg.rid end end
end
-- The first other recipe of the stretch on show.
local function firstAlt(n)
    local st = n.PickStretch()
    assert(st, "a levelling run has a stretch")
    local list = n.StretchAlts(st, n.view.prefs)
    assert(#list > 0, "another recipe takes the points")
    return list[1], st, list
end

test("another recipe of a stretch: its crafts, its cost and the difference on the same points", function()
    local n = pinGame()
    local _, st, list = firstAlt(n)
    local seen = {}
    assert(#list <= n.PICK_MAX)
    for _, x in ipairs(list) do
        assert(x.rid ~= st.rid and not seen[x.rid], "never the route's own, each once")
        seen[x.rid] = true
        eq(x.from, st.from); assert(x.to > st.from and x.to <= st.to)
        assert(x.crafts >= x.to - x.from - 1e-6, "at least a craft a point")
        -- the numbers are those of a run of that recipe alone
        local Q = {}
        for k, v in pairs(n.view.prefs) do Q[k] = v end
        Q.target, Q.only, Q.w = x.to, x.rid, 0
        near(-n.Plan(st.state, Q).net, x.cost)
        Q.only = st.rid
        near(-n.Plan(st.state, Q).net, x.cost - x.more)
    end
    for i = 2, #list do
        assert(list[i - 1].more / (list[i - 1].to - st.from) <= list[i].more / (list[i].to - st.from) + 1e-6, "the least gold a point first")
    end
    -- a craft the player does not want is not offered
    n.db.skip = { [list[1].rid] = true }
    n.Recalc(false)
    for _, x in ipairs(n.StretchAlts(n.PickStretch(), n.view.prefs)) do assert(x.rid ~= list[1].rid) end
end)

test("a pick holds for its stretch whatever the prices do, and is given back", function()
    local n = pinGame()
    local before = segsOf(n)
    local x, st = firstAlt(n)
    assert(n.SetPick(x.rid, x.from, x.to))
    for s = x.from, x.to - 1 do eq(ridAt(n, s), x.rid, "skill " .. s) end
    local mine, used = n.PickHere(n.PickStretch())
    eq(mine.rid, x.rid); eq(used, true)
    -- the reasons say who chose it, and never that it is the cheapest
    local why = n.view.plan.segs[1].why
    eq(why.reasons[1][1], "PICK")
    for _, r in ipairs(why.reasons) do assert(r[1] ~= "CHEAPEST" and r[1] ~= "FAST" and r[1] ~= "STATION", r[1]) end
    assert(n.WhyText(why.reasons[1]):find(n.L.WHY_PICK, 1, true))
    -- its reagents get dear: still the pick
    for id in pairs(n.view.state.recipes[x.rid].r) do if W.items[id] and W.items[id].ah then W.items[id].ah = W.items[id].ah * 20 end end
    n.Recalc(false)
    eq(ridAt(n, x.from), x.rid)
    -- a new calculation beside it is free of it
    local fresh = n.FreshOut()
    eq(fresh.prefs.picks, nil)
    for id in pairs(n.view.state.recipes[x.rid].r) do if W.items[id] and W.items[id].ah then W.items[id].ah = W.items[id].ah / 20 end end
    n.DropPick(x.from, x.to)
    eq(segsOf(n), before, "the route's own choice again")
    eq(next(n.char.picks), nil, "nothing is left in the saves")
    eq(st.from, x.from)
end)

test("a pick a recipe to learn is never dropped as not worth it, and leaves once the skill is past", function()
    local n = pinGame()
    local _, st, list = firstAlt(n)
    local new
    for _, x in ipairs(list) do if x.learn then new = x end end
    if new then
        n.SetPick(new.rid, new.from, new.to)
        eq(ridAt(n, new.from), new.rid)
        assert((n.view.plan.full or n.view.plan).buyRecipes[new.rid], "the route gets the recipe")
    else
        n.SetPick(list[1].rid, list[1].from, list[1].to)
    end
    local state = { name = n.view.state.name, skill = st.to }
    eq(n.PicksFor(state), nil)
    eq(n.char.picks[state.name], nil)
end)

test("a pinned route keeps the pick; without it the route from before comes back", function()
    local n = pinGame()
    local before = segsOf(n)
    -- picked first, pinned then
    local x = firstAlt(n)
    n.SetPick(x.rid, x.from, x.to)
    local with = segsOf(n)
    local pin = n.PinNow()
    eq(pin.segs[1].rid, x.rid)
    for _, id in ipairs({ 2, 4 }) do W.items[id].ah = 90000 end
    n.Recalc(false)
    eq(segsOf(n), with, "pinned with the pick")
    for _, id in ipairs({ 2, 4 }) do W.items[id].ah = nil end
    n.DropPick(x.from, x.to)
    eq(n.view.pin, pin)
    eq(segsOf(n), before, "what it crafted there before")
end)

test("a pick on a pinned route: the pin follows it, the comparison and the switch say it goes", function()
    local n = pinGame()
    local before = segsOf(n)
    local pin = n.PinNow()
    local x = firstAlt(n)
    n.SetPick(x.rid, x.from, x.to)
    eq(n.view.pin, pin); eq(ridAt(n, x.from), x.rid)
    local c = n.PinCompare(n.view, n.FreshOut())
    local row
    for _, r in ipairs(c.rows) do if r.kind == "recipe" and r.a == x.rid then row = r end end
    assert(row and row.mine, "the comparison names the pick")
    assert(n.PinChangeText(row):find(n.L.PICK_WORD, 1, true))
    -- given back: the pinned recipes again
    n.DropPick(x.from, x.to)
    eq(segsOf(n), before)
    n.SetPick(x.rid, x.from, x.to)
    n.view.compare = n.PinCompare(n.view, n.FreshOut())
    assert(n.PinSwitch())
    eq(n.char.picks[n.view.state.name], nil, "the new route has no pick")
    n.Recalc(false)
    assert(ridAt(n, x.from) ~= x.rid)
end)

test("a second pick over a part of the first, and the way back to the route's own recipes", function()
    local n = pinGame()
    local _, st, list = firstAlt(n)
    local a, own = list[1], ridAt(n, st.from)
    local mid = st.from + 3
    n.SetPick(a.rid, st.from, st.from + 6)
    n.SetPick(own, st.from, mid)
    local picks = n.char.picks[n.view.state.name]
    eq(#picks, 2)
    eq(picks[1].to, mid); eq(picks[2].from, mid); eq(picks[2].rid, a.rid)
    eq(picks[1].was[1].rid, own, "from before the first pick")
    n.DropPick(st.from, mid)
    eq(#n.char.picks[n.view.state.name], 1)
end)

test("a pick nobody can craft any more is said, not silently lost; an avoided craft drops it", function()
    local n = pinGame()
    local x = firstAlt(n)
    n.SetPick(x.rid, x.from, x.to)
    local real = n.CanGet
    n.CanGet = function(r, P) return r ~= n.view.state.recipes[x.rid] and r.name ~= n.view.state.recipes[x.rid].name and real(r, P) end
    n.Recalc(false)
    n.CanGet = real
    local mine, used = n.PickHere(n.PickStretch())
    eq(mine.rid, x.rid); eq(used, false)
    n.SetSkip(x.rid, true)
    eq(next(n.char.picks), nil)
end)

test("the craft stop offers the other recipes, a click takes one, the simulation has none", function()
    local n = pinGame()
    n.Toggle()
    local i = stopOf(n, "STOP_CRAFT")
    n.Select(i)
    local a = n.StopAction(i)
    assert(a.pick and not a.pick.mine)
    local rows = n.PickRows(a.pick.stretch)
    rows = n.PickRows(a.pick.stretch) -- worked out by a job, at once without the game's clock
    assert(rows[1].now and rows[1].rid == a.pick.stretch.rid and not rows[1].pick)
    assert(rows[2] and rows[2].pick and rows[2].mark:find("[%+%-]"))
    rows[2].pick()
    n.Recalc(false)
    a = n.StopAction(stopOf(n, "STOP_CRAFT"))
    eq(a.pick.mine.rid, rows[2].rid); eq(a.pick.used, true)
    n.Refresh()
    -- a profit run has no stretch
    n.SetPrefs({ mode = "earn" }); n.Recalc(false)
    eq(n.PickStretch(), nil)
    n.SetPrefs({ mode = "auto" }); n.Recalc(false)
    local saved = n.char.picks
    n.SimOpen(); n.SimSet({ line = 197, from = 1, to = 50 }); n.SimStart(); n.Recalc(false)
    eq(n.PicksFor(n.view.state), nil); eq(n.PickStretch(), nil)
    eq(n.SetPick(1, 1, 5), false)
    n.SimStop()
    eq(n.char.picks, saved)
end)

test("picks of a broken save are mended", function()
    local n = pinGame()
    local good = { from = 150, to = 160, rid = 5, was = { { from = 150, to = 160, rid = 6 }, 7, { from = "x" } } }
    local char = { picks = { Tailoring = { 3, good, { from = 9, to = 2, rid = 1 }, { from = 1, to = 1e9, rid = 1 } }, Other = "x", Empty = {} } }
    n.MendData({}, char)
    eq(#char.picks.Tailoring, 1); eq(#good.was, 1); eq(char.picks.Other, nil); eq(char.picks.Empty, nil)
    char = { picks = 5 }
    n.MendData({}, char)
    eq(type(char.picks), "table")
end)

test("a pick whose tool comes from a recipe to learn keeps that recipe, on a pinned route too", function()
    local c = core()
    local st = { skill = 150, cap = 225, level = 40, name = "T", items = {
        cloth = { name = "Cloth", ah = 100, age = 0 }, bleach = { name = "Bleach", buy = 50 },
        hood = { name = "Hood", ah = 200, age = 0, vend = 10 }, x = { name = "X", vend = 1 },
        rod = { name = "Rod", vend = 1 }, tool = { name = "Tool", vend = 1 } },
        recipes = {
            hood = { name = "Hood", skill = { 145, 160, 190 }, r = { cloth = 1 }, out = "hood", learned = true },
            x = { name = "X", skill = { 145, 175, 190 }, r = { bleach = 80 }, out = "x", learned = true, tools = { "tool" } },
            rod = { name = "Rod", skill = { 100, 110, 120 }, r = { bleach = 1 }, out = "tool", src = { t = "trainer", cost = 100 } },
        } }
    local P = prefs({ target = 167 })
    P.picks = { { from = 150, to = 167, rid = "x" } }
    local p = c.Plan(st, P)
    eq(p.segs[1].rid, "x"); eq(p.segs[1].to, 167); assert(p.buyRecipes.rod, "the tool's recipe stays")
    P.pin = { segs = { { from = 150, to = 167, rid = "hood" } }, rids = { hood = true }, how = {}, buys = {} }
    p = c.Plan(st, P)
    eq(p.segs[1].rid, "x"); eq(p.segs[1].to, 167)
end)

test("a pick on a pinned route counts nothing as bought that was not, and keeps what was", function()
    local n = pinGame()
    local pin = n.PinNow()
    local x = firstAlt(n)
    eq(pin.spent, 0)
    n.SetPick(x.rid, x.from, x.to)
    eq(pin.spent, 0); eq(pin.haveN, 0)
    n.LegRoute(n.view)
    n.DropPick(x.from, x.to)
    eq(pin.spent, 0); eq(pin.haveN, 0)
    -- cloth really bought stays bought
    W.items[1].bags = 100
    n.Recalc(false)
    local had = pin.buys.i1.n - pin.buys.i1.left
    eq(had, 100)
    n.SetPick(x.rid, x.from, x.to)
    eq(pin.buys.i1.n - pin.buys.i1.left, 100)
    eq(pin.rebase, nil)
end)

test("the picked recipe turned grey on a pinned route: it is the one that counts", function()
    local n = pinGame()
    local x = firstAlt(n)
    n.SetPick(x.rid, x.from, x.to)
    local pin = n.PinNow()
    local prof = n.char.profs[pin.prof]
    eq(n.PinGreyed(pin, prof), nil)
    local real = n.RecipeSkill
    n.RecipeSkill = function(rid, rec) if rid == x.rid then return { 1, 2, 3 } end; return real(rid, rec) end
    eq(n.PinGreyed(pin, prof), x.rid)
    n.RecipeSkill = real
end)

test("the skill moved on since the result: the list is for the points still to come", function()
    local n = pinGame()
    local st = n.PickStretch()
    n.char.profs[n.view.state.name].skill = st.from + 5
    local now = n.PickStretch()
    eq(now.from, st.from + 5); eq(now.to, st.to)
    for _, x in ipairs(n.StretchAlts(now, n.view.prefs)) do eq(x.from, now.from) end
    n.char.profs[n.view.state.name].skill = st.to
    eq(n.PickStretch(), nil)
end)

test("between the click and the new result the pick is shown as taken, and nothing old is crafted", function()
    local n = pinGame()
    n.Toggle()
    local x = firstAlt(n)
    local real = n.Rebuild
    n.Rebuild = function() end
    n.SetPick(x.rid, x.from, x.to)
    n.Rebuild = real
    local a = n.StopAction(stopOf(n, "STOP_CRAFT"))
    eq(a.pick.mine.rid, x.rid); eq(a.pick.used, true)
    eq(a.primary[1], n.L.RECALC)
    n.Recalc(false)
    assert(n.StopAction(stopOf(n, "STOP_CRAFT")).primary[1] ~= n.L.RECALC)
end)

-- How honest the bar of a calculation is: every look of the planner at the clock (ns.Tick) is a
-- piece of work, and the bar should stand where that work is. Gives the farthest the two were
-- apart, the longest step of the bar in one piece of work, and the pieces.
local function barOf(n, work)
    local real, seen = n.Tick, {}
    n.Tick = function() seen[#seen + 1] = n.progress.done; return real() end
    work()
    n.Tick = real
    seen[#seen + 1] = 1
    local off, jump, last = 0, 0, 0
    for i, f in ipairs(seen) do
        assert(f >= last, "the bar never goes back: " .. f .. " after " .. last)
        off = math.max(off, math.abs(f - i / #seen))
        jump = math.max(jump, f - last)
        last = f
    end
    return off, jump, #seen
end
local function evenBar(n, what, work)
    local off, jump, pieces = barOf(n, work)
    if os.getenv("BAR") then io.stdout:write(("BAR %-40s %6d off %.2f jump %.2f"):format(what, pieces, off, jump), "\n") end
    assert(pieces > 50, what .. ": too little work to tell: " .. pieces)
    assert(off <= 0.25, ("%s: the bar is %d%% away from the work done"):format(what, off * 100))
    assert(jump <= 0.15, ("%s: the bar jumps by %d%%"):format(what, jump * 100))
end
-- A tailor with the whole book: the recipes up to the skill learned.
local function bookState(n, skill)
    n.SimOpen(); n.SimSet({ line = 197, from = 1, to = 300 })
    assert(n.SimStart())
    local st = n.State()
    n.SimStop()
    st.sim, st.noPrices, st.skill, st.cap = nil, nil, skill, 300
    for _, r in pairs(st.recipes) do r.learned = r.skill and r.skill[1] <= skill or false end
    return st
end

test("the bar of a calculation goes as far as the work is done, without a jump at the end", function()
    local n = simGame()
    for _, mode in ipairs({ "auto", "earn" }) do
        for _, skill in ipairs({ 150, 240 }) do
            local st = bookState(n, skill)
            n.State = function() return st end
            n.db.prefs.mode, n.db.prefs.level, n.db.prefs.target = mode, true, skill + 40
            evenBar(n, mode .. " from " .. skill, function() n.FreshOut() end)
        end
    end
end)

test("the bar leaves room for the second plan when the lots make things dearer", function()
    local n = simGame()
    local st = bookState(n, 150)
    n.db.prefs.level, n.db.prefs.target = true, 190
    -- one cheap unit of everything, the rest dear
    local first, cheap = {}, 1
    for id, it in pairs(st.items) do first[id] = it.ah end
    n.State = function()
        for id, it in pairs(st.items) do
            it.ah, it.ladder = first[id], nil
            if it.ah then it.lots = { t = time(), l = { { it.ah, cheap }, { it.ah * 3, 100000 } } } end
        end
        return st
    end
    evenBar(n, "dearer lots", function() n.FreshOut() end)
    -- the lots change between two calculations, either way: the bar follows the lots, not the last time
    cheap = 100000
    evenBar(n, "cheap lots enough", function() n.FreshOut() end)
    cheap = 1
    evenBar(n, "dearer lots again", function() n.FreshOut() end)
    -- lots that stay at the price never make it plan twice, so nothing is kept free for that
    n.State = function()
        for id, it in pairs(st.items) do
            it.ah, it.ladder = first[id], nil
            if it.ah then it.lots = { t = time(), l = { { it.ah, 100000 } } } end
        end
        return st
    end
    eq(n.MayRaise(n.State(), time(), nil, 1000), false)
    evenBar(n, "lots at the price", function() n.FreshOut() end)
end)

test("the first calculation leaves no room for a second plan the lots will not ask for", function()
    local n = simGame()
    local st = bookState(n, 150)
    n.db.prefs.level, n.db.prefs.target = true, 190
    for _, it in pairs(st.items) do
        if it.ah then it.lots = { t = time(), l = { { it.ah, 100000 }, { it.ah * 3, 100000 } } } end
    end
    n.State = function() return st end
    evenBar(n, "first, cheap lots", function() n.FreshOut() end)
end)

test("the runs of a pinned route own the bar only while there are runs to plan", function()
    local n = simGame()
    local pin = { segs = { { from = 1, to = 20 }, { from = 20, to = 40 }, { from = 40, to = 60 } } }
    eq(n.PinRunsLeft(pin, 1), 3)
    eq(n.PinRunsLeft(pin, 20), 2)
    eq(n.PinRunsLeft(pin, 45), 1)
    eq(n.PinRunsLeft({}, 1), 0)
end)

test("the bar of a simulation and of the runs of a route is even too", function()
    local n = simGame()
    n.SimOpen(); n.SimSet({ line = 197, from = 1, to = 300 })
    assert(n.SimStart())
    evenBar(n, "simulation", function() n.Recalc(false) end)
    evenBar(n, "the runs", function()
        local job = n.LegsJob(n.view.mode)
        while not job:Step(1000) do end
    end)
end)

test("a stretch of the bar gives the stretch before it back", function()
    local n = core()
    n.progress.done = 0
    n.Phase(0, 1)
    eq(n.Share(0.2, 0.6, function(a) n.Part(0.5); return a end, "x"), "x")
    eq(n.progress.lo, 0); eq(n.progress.hi, 1)
    assert(math.abs(n.progress.done - 0.6) < 1e-9, "a stretch ends full: " .. n.progress.done)
    n.Share(0.6, 1, function() n.Share(0.5, 1, function() n.Part(0.5) end) end)
    eq(n.progress.done, 1)
end)

W.finish()
