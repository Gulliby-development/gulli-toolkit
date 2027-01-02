-- Run from the repository root: lua5.1 tests/questcleaner/test.lua
local W = dofile("tests/questcleaner/wow.lua")
local failed, count = 0, 0

local function test(name, fn)
    count = count + 1
    local ok, err = pcall(fn)
    if ok then
        io.write("ok   ", name, "\n")
    else
        failed = failed + 1
        io.write("FAIL ", name, "\n     ", tostring(err), "\n")
    end
end

local function eq(a, b, what)
    if a ~= b then error((what or "value") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

local function names(list)
    local t = {}
    for _, x in ipairs(list) do t[#t + 1] = x.name or x.title end
    table.sort(t)
    return table.concat(t, ",")
end

local QUESTS = {
    { title = "Zone", isHeader = true },
    { title = "Wolf Pelts", level = 5, questID = 101, objectives = { { text = "Wolf Pelt: 3/10" } } },
    { title = "Deliver Letter", level = 8, questID = 102, description = "Bring the Sealed Letter to Bob." },
    { title = "Ogres", level = 30, questID = 103, objectives = { { text = "Ogre Tooth: 1/5" } } },
}
local function bag()
    return {
        { id = 1, name = "Wolf Pelt", class = 12, count = 3 },
        { id = 2, name = "Sealed Letter", class = 12 },
        { id = 3, name = "Ogre Tooth", class = 12 },
        { id = 4, name = "Old Note", class = 12 },
        { id = 16309, name = "Drakefire Amulet", class = 12 },
        { id = 5, name = "Linen Cloth", class = 7 },
        { id = 6, name = "Done Starter", class = 15, starts = 55 },
        { id = 7, name = "Open Starter", class = 15, starts = 56 },
    }
end

test("quests at or below the level are planned, headers are not", function()
    Fake { quests = QUESTS, bag = bag() }
    local ns = Load()
    eq(names(ns.PlanQuests(10)), "Deliver Letter,Wolf Pelts")
    eq(#ns.PlanQuests(4), 0, "quests at level 4")
end)

test("items: leftovers go, items of quests that stay and permanent items stay", function()
    Fake { quests = QUESTS, bag = bag(), done = { [55] = true } }
    local ns = Load()
    local items = ns.PlanItems(ns.PlanQuests(10))
    eq(names(items), "Done Starter,Old Note,Sealed Letter,Wolf Pelt")
    for _, it in ipairs(items) do
        if it.name == "Wolf Pelt" then eq(it.links[1].title, "Wolf Pelts", "Wolf Pelt link") end
        if it.name == "Sealed Letter" then eq(it.links[1].title, "Deliver Letter", "letter link (found in the description)") end
        if it.name == "Old Note" then eq(#it.links, 0, "Old Note links"); eq(it.why, "WHY_NO_QUEST") end
        if it.name == "Done Starter" then eq(it.why, "WHY_DONE") end
    end
end)

test("an item protected in Gulli Toolkit is never offered", function()
    Fake { quests = QUESTS, bag = bag(), done = { [55] = true } }
    local ns = Load()
    GulliToolkit = { IsProtected = function(id) return id == 4 end }
    local items = ns.PlanItems(ns.PlanQuests(10))
    GulliToolkit = nil
    eq(names(items), "Done Starter,Sealed Letter,Wolf Pelt")
end)

test("unticking a quest keeps its items", function()
    Fake { quests = QUESTS, bag = bag() }
    local ns = Load()
    local quests = ns.PlanQuests(10)
    local items = ns.PlanItems(quests)
    for _, q in ipairs(quests) do if q.title == "Deliver Letter" then q.checked = false end end
    for _, it in ipairs(items) do
        eq(ns.ItemGoes(it), it.name ~= "Sealed Letter", it.name .. " goes")
    end
end)

test("OK abandons ticked quests and deletes ticked items only", function()
    local w = Fake { quests = QUESTS, bag = bag() }
    local ns = Load()
    local quests = ns.PlanQuests(10)
    local items = ns.PlanItems(quests)
    for _, it in ipairs(items) do if it.name == "Old Note" then it.checked = false end end
    local a, d = ns.Run(quests, items)
    eq(a, 2, "abandoned")
    eq(d, 1, "one delete per click")
    eq(w.abandoned[101] and w.abandoned[102] and not w.abandoned[103], true, "abandoned the right quests")
    eq(ns.ToDelete(select(2, ns.Leftover(quests, items))), 1, "one left to delete")
    w.Click()
    a, d = ns.Run(quests, items)
    eq(d, 1, "the second click deletes the next one")
    for _, it in ipairs(w.bag) do
        local gone = it.name == "Wolf Pelt" or it.name == "Sealed Letter"
        eq(it.gone == true, gone, it.name .. " deleted")
    end
end)

test("a refused delete leaves the item to be offered again", function()
    local w = Fake { quests = QUESTS, bag = bag() }
    local ns = Load()
    local quests = ns.PlanQuests(10)
    local items = ns.PlanItems(quests)
    w.refuseDelete = true
    ns.Run(quests, items)
    eq(w.cursor, nil, "cursor cleared")
    local _, left = ns.Leftover(quests, items)
    eq(#left, #items, "items left")
end)

test("each OK deletes one item, never a second (blocked) one, even when the cursor clears late", function()
    local w = Fake { quests = QUESTS, bag = bag(), done = { [55] = true } }
    local ns = Load()
    local quests = ns.PlanQuests(10)
    local items = ns.PlanItems(quests)
    w.slowCursor = true
    local _, left = ns.Leftover(quests, items)
    local n = #left
    assert(n > 1, "the test needs several items")
    for i = 1, n do
        w.Click()
        local _, d = ns.Run(quests, items)
        eq(d, 1, "click " .. i)
        eq(w.cursor, nil, "cursor cleared")
    end
    _, left = ns.Leftover(quests, items)
    eq(#left, 0, "items left after one OK per item")
    w.Click()
    eq(select(2, ns.Run(quests, items)), 0, "nothing more to delete")
end)

test("nothing happens in combat", function()
    local w = Fake { quests = QUESTS, bag = bag() }
    local ns = Load()
    w.combat = true
    local quests = ns.PlanQuests(10)
    local a, d = ns.Run(quests, ns.PlanItems(quests))
    eq(a + d, 0, "changes in combat")
end)

test("the window: Clear, then OK, cleans and reports", function()
    local w = Fake { quests = QUESTS, bag = bag(), level = 18 }
    local ns = Load()
    ns.Toggle()
    Find(function(f) return rawget(f, "_OnShow") end)._OnShow()
    Find(function(f) return TextOf(f) == ns.L.CLEAR and rawget(f, "_OnClick") end)._OnClick()
    local ok = Find(function(f) return TextOf(f) == ns.L.OK and rawget(f, "_OnClick") end)
    ok._OnClick()
    eq(w.abandoned[101] and w.abandoned[102], true, "abandoned")
    eq(#w.printed, 0, "not done after the first click: one delete per click")
    for _ = 1, 5 do
        if #w.printed > 0 then break end
        w.Click()
        ok._OnClick()
    end
    eq(w.printed[#w.printed]:find("2 quests abandoned, 3 item stacks", 1, true) ~= nil, true, "done message: " .. tostring(w.printed[#w.printed]))
end)

test("the addon speaks the client's language and falls back to English", function()
    Fake { locale = "ruRU" }
    eq(Load().L.CLEAR, "Очистить")
    Fake { locale = "deDE" }
    eq(Load().L.CLEAR, "Aufräumen")
    Fake { locale = "koKR" }
    eq(Load().L.CLEAR, "Clear")
end)

test("quests keep their zone and the plan is grouped by zone in log order", function()
    Fake { quests = {
        { title = "Westfall", isHeader = true },
        { title = "Stew", level = 14, questID = 1 },
        { title = "Elwynn Forest", isHeader = true },
        { title = "Wolves", level = 6, questID = 2 },
        { title = "Kobolds", level = 4, questID = 3 },
        { title = "Westfall", isHeader = true },
        { title = "Murlocs", level = 12, questID = 4 },
    } }
    local ns = Load()
    local zones = ns.Zones(ns.PlanQuests(20))
    eq(#zones, 2, "zones")
    eq(zones[1].name, "Westfall")
    eq(names(zones[1].quests), "Murlocs,Stew", "Westfall quests")
    eq(zones[2].name, "Elwynn Forest")
    eq(zones[2].quests[1].title, "Kobolds", "lower level first")
end)

test("a zone row ticks and unticks all of its quests", function()
    Fake { quests = QUESTS, bag = bag(), level = 18 }
    local ns = Load()
    ns.Toggle()
    Find(function(f) return rawget(f, "_OnShow") end)._OnShow()
    Find(function(f) return TextOf(f) == ns.L.CLEAR and rawget(f, "_OnClick") end)._OnClick()
    local zoneRow = Find(function(f) local d = rawget(f, "data"); return d and d.quests end)
    assert(zoneRow, "no zone row")
    zoneRow._OnClick()
    for _, q in ipairs(rawget(zoneRow, "data").quests) do eq(q.checked, false, q.title .. " after one click") end
    zoneRow._OnClick()
    for _, q in ipairs(rawget(zoneRow, "data").quests) do eq(q.checked, true, q.title .. " after two clicks") end
end)

test("every language has every key, with the same %d placeholders", function()
    Fake {}
    local ns = Load()
    local en = ns.T.en
    for i, tag in ipairs(ns.TAGS) do
        do
            local t = ns.T[tag]
            assert(t, "no table for " .. tag)
            for key, text in pairs(en) do
                assert(t[key], tag .. " is missing " .. key)
                local _, a = text:gsub("%%d", "")
                local _, b = t[key]:gsub("%%d", "")
                assert(a == b, tag .. "." .. key .. " has " .. b .. " %d, English has " .. a)
            end
            for key in pairs(t) do assert(en[key], tag .. " has unknown key " .. key) end
        end
    end
end)

-- Small quest data in place of the generated Data.lua.
local function fakeData(ns, d)
    ns.Data = { need = d.need or {}, quest = d.quest or {}, keep = d.keep or {},
                itemStart = d.itemStart or {}, chain = d.chain or {}, class = d.class or {},
                start = d.start or {}, giver = d.giver or {} }
end

local function planned(ns, level)
    local quests = ns.PlanQuests(level)
    local items, future = ns.PlanItems(quests, level)
    return quests, items, future
end

local function has(list, name)
    for _, x in ipairs(list) do if (x.name or x.title) == name then return x end end
end

test("an item for a quest above the level the player can still take stays", function()
    Fake { quests = QUESTS, bag = bag() }
    local ns = Load()
    fakeData(ns, { need = { [4] = { 900 } }, quest = { [900] = { 35, 0, 0, 0 } } })
    local _, items, future = planned(ns, 10)
    eq(has(items, "Old Note"), nil, "Old Note offered")
    eq(has(future, "Old Note") ~= nil, true, "Old Note kept for a future quest")
end)

test("an item for a future quest goes when that quest is done, closed, low or not for this race", function()
    local cases = {
        { done = { [900] = true }, quest = { 35, 0, 0, 0 } },
        { done = { [901] = true }, quest = { 35, 0, 0, 0, { 901 } } },
        { quest = { 8, 0, 0, 0 } },
        { quest = { 35, 8589934770, 0, 0 } }, -- Horde races and a Forever race past 2^32
        { quest = { 35, 0, 1, 0 } },          -- warriors only
        { quest = { 35, 0, 0, 30 } },         -- up to level 30, player is 40
    }
    for i, c in ipairs(cases) do
        Fake { quests = QUESTS, bag = bag(), done = c.done }
        local ns = Load()
        fakeData(ns, { need = { [4] = { 900 } }, quest = { [900] = c.quest } })
        local _, items = planned(ns, 10)
        eq(has(items, "Old Note") ~= nil, true, "case " .. i .. ": Old Note offered")
    end
end)

test("a Forever race mask past 2^32 still matches its race", function()
    Fake { quests = QUESTS, bag = bag(), race = 34 }
    local ns = Load()
    fakeData(ns, { need = { [4] = { 900 } }, quest = { [900] = { 35, 8589934770, 0, 0 } } })
    local _, _, future = planned(ns, 10)
    eq(has(future, "Old Note") ~= nil, true, "kept for race 34")
end)

test("a quest for every old Horde race is open to a race WoW Forever added", function()
    Fake { quests = QUESTS, bag = bag(), race = 10 }
    UnitFactionGroup = function() return "Horde" end
    local ns = Load()
    fakeData(ns, { need = { [4] = { 900 } }, quest = { [900] = { 35, 8589934770, 0, 0 } } })
    local _, _, future = planned(ns, 10)
    eq(has(future, "Old Note") ~= nil, true, "kept for a blood elf")
    fakeData(ns, { need = { [4] = { 900 } }, quest = { [900] = { 35, 2, 0, 0 } } })
    _, _, future = planned(ns, 10)
    eq(has(future, "Old Note"), nil, "an orcs-only quest is not")
    UnitFactionGroup = nil
end)

test("the data links items to quests in the log even when no text names them", function()
    Fake { quests = QUESTS, bag = bag() }
    local ns = Load()
    fakeData(ns, { need = { [4] = { 103 }, [3] = { 101 } } })
    local _, items = planned(ns, 10)
    eq(has(items, "Old Note"), nil, "Old Note stays for Ogres")
    -- Ogre Tooth: the text names Ogres (stays), so it stays whatever the data says.
    eq(has(items, "Ogre Tooth"), nil, "Ogre Tooth")
    fakeData(ns, { need = { [4] = { 101 } } })
    local note = has(select(2, planned(ns, 10)), "Old Note")
    eq(note.links[1].title, "Wolf Pelts", "Old Note linked by the data")
end)

test("quest items that stay useful after their quest are never offered", function()
    Fake { quests = QUESTS, bag = bag() }
    local ns = Load()
    fakeData(ns, { keep = { [4] = 1 } })
    eq(has(select(2, planned(ns, 10)), "Old Note"), nil, "Old Note")
end)

test("the real data loads and knows a reward key and an item a quest asks for", function()
    Fake {}
    local ns = Load()
    eq(ns.Data.keep[22057], 1, "Brazier of Invocation kept")
    eq(ns.Data.need[752][1], 18, "Red Burlap Bandana for Brotherhood of Thieves")
    eq(ns.Data.quest[18][1], 4, "Brotherhood of Thieves level")
    eq(ns.Data.itemStart[2], 1, "Sharptalon's Claw starts a quest")
end)

test("class, dungeon and elite quests are protected, and each switch turns that off", function()
    Fake { quests = QUESTS, bag = bag(), tags = { [102] = { tagID = 81 } } }
    local ns = Load()
    fakeData(ns, { class = { [101] = 1 } })
    eq(#ns.PlanQuests(10), 0, "planned with protection")
    ns.db().keepClass, ns.db().keepDungeon = false, false
    eq(#ns.PlanQuests(10), 2, "planned without protection")
    Fake { quests = QUESTS, bag = bag(), tags = { [101] = { tagID = 0, isElite = true } } }
    ns = Load()
    fakeData(ns, {})
    eq(names(ns.PlanQuests(10)), "Deliver Letter", "elite quest kept")
end)

test("a quest an item started starts unticked; a chain quest is marked", function()
    Fake { quests = QUESTS, bag = bag() }
    local ns = Load()
    fakeData(ns, { itemStart = { [101] = 1 }, chain = { [102] = 1 } })
    local q = ns.PlanQuests(10)
    local wolf, letter = has(q, "Wolf Pelts"), has(q, "Deliver Letter")
    eq(wolf.checked, false, "item quest ticked")
    eq(wolf.warn, "TAG_ITEM")
    eq(letter.checked, true, "chain quest ticked")
    eq(letter.warn, "TAG_CHAIN")
end)


test("finished quests stay by default; failed quests are offered at any level", function()
    Fake { quests = QUESTS, bag = bag(), complete = { [101] = true }, failed = { [103] = true } }
    local ns = Load()
    fakeData(ns, {})
    local q = ns.PlanQuests(10)
    eq(names(q), "Deliver Letter,Ogres", "Wolf Pelts is done, Ogres failed")
    eq(has(q, "Ogres").warn, "TAG_FAILED")
    ns.db().keepComplete = false
    eq(#ns.PlanQuests(10), 3)
    ns.db().offerFailed = false
    eq(names(ns.PlanQuests(10)), "Deliver Letter,Wolf Pelts")
end)

test("a quest item that sells at the auction is offered unticked and kept", function()
    Fake { quests = QUESTS, bag = {
        { id = 8393, name = "Scorpok Pincer", class = 12, count = 9 },
        { id = 21, name = "Bound Thing", class = 12, bind = 1 },
        { id = 22, name = "Quest Bound", class = 12, bind = 4 },
        { id = 23, name = "Unpriced", class = 12 },
        { id = 24, name = "Vendor More", class = 12, price = 900 },
        { id = 1, name = "Wolf Pelt", class = 12 },
    } }
    local ns = Load()
    fakeData(ns, {})
    local prices = { [8393] = 5000, [21] = 5000, [22] = 5000, [24] = 940, [1] = 700 }
    ns.Skin.AuctionPrice = function(id) return prices[id] end
    local by = {}
    for _, it in ipairs((ns.PlanItems(ns.PlanQuests(10)))) do by[it.name] = it end
    for _, n in ipairs({ "Scorpok Pincer", "Wolf Pelt" }) do
        eq(by[n].checked, false, n); eq(by[n].why, "WHY_AUCTION", n); eq(ns.ItemGoes(by[n]), false, n)
    end
    for _, n in ipairs({ "Bound Thing", "Quest Bound", "Unpriced", "Vendor More" }) do eq(by[n].checked, true, n) end
    eq(ns.ItemVerdict(8393, "Scorpok Pincer")[1], "WHY_AUCTION", "the tooltip says the same")
    eq(ns.ItemVerdict(23, "Unpriced")[1], "TT_OFFER")
    -- OK leaves it and remembers it, so it stays also when the price is gone
    ns.Toggle()
    Find(function(f) return rawget(f, "_OnShow") end)._OnShow()
    Find(function(f) return TextOf(f) == ns.L.CLEAR and rawget(f, "_OnClick") end)._OnClick()
    local ok = Find(function(f) return TextOf(f) == ns.L.OK and rawget(f, "_OnClick") end)
    for _ = 1, 8 do W.Click(); ok._OnClick() end
    eq(W.bag[1].gone, nil, "the organs stay"); eq(W.bag[2].gone, true, "the bound one goes")
    prices = {}
    for _, it in ipairs((ns.PlanItems(ns.PlanQuests(10)))) do assert(it.itemID ~= 8393, "offered again") end
end)

test("an unticked quest stays locked after OK until /gqc reset", function()
    Fake { quests = QUESTS, bag = bag() }
    local ns = Load()
    fakeData(ns, {})
    ns.db().keepQuests[101] = "Wolf Pelts"
    eq(names(ns.PlanQuests(10)), "Deliver Letter")
    SlashCmdList.GULLIQUESTCLEANER("reset")
    eq(#ns.PlanQuests(10), 2)
end)

test("group quests have their own switch; old saves follow the elite switch", function()
    local quests = { QUESTS[1], { title = "Group", level = 5, questID = 110, suggestedGroup = 3 } }
    Fake { quests = quests, bag = {} }
    local ns = Load()
    fakeData(ns, {})
    eq(#ns.PlanQuests(10), 0, "kept by default")
    ns.db().keepElite = false
    eq(#ns.PlanQuests(10), 1, "an old save with elite off")
    ns.db().keepElite, ns.db().keepGroup = true, false
    eq(#ns.PlanQuests(10), 1)
end)

test("only the zone I am in, and the green level", function()
    local quests = { QUESTS[1], QUESTS[2], { title = "Other", isHeader = true }, { title = "Far", level = 6, questID = 120 } }
    Fake { quests = quests, bag = {}, level = 20 }
    local ns = Load()
    fakeData(ns, {})
    eq(names(ns.PlanQuests(10, { zone = "Other" })), "Far")
    eq(#ns.PlanQuests(10), 2)
    eq(ns.GreenLevel(), 17)
end)

test("quest items in the open bank are offered too and never sold", function()
    Fake { quests = QUESTS, bag = {}, bank = { { id = 4, name = "Old Note", class = 12, price = 5 } } }
    local ns = Load()
    fakeData(ns, {})
    eq(#ns.PlanItems(ns.PlanQuests(10), 10), 0, "bank closed")
    Fire("BANKFRAME_OPENED")
    local items = ns.PlanItems(ns.PlanQuests(10), 10)
    eq(#items, 1); eq(items[1].bank, true); eq(items[1].bag, -1)
    Fire("MERCHANT_SHOW")
    ns.Run({}, items)
    eq(W.sold["Old Note"], nil, "a bank item is deleted, not sold")
end)

test("where to take a quest again comes from the data and goes into /gqc last", function()
    Fake { quests = QUESTS, bag = bag(), areas = { [12] = "Elwynn Forest" } }
    local ns = Load()
    fakeData(ns, { start = { [101] = 240 }, giver = { [240] = { "Marshal Dughan", 12 } } })
    eq(ns.WhereToTake(101), "Marshal Dughan (Elwynn Forest)")
    eq(ns.WhereToTake(102), nil)
    local quests = ns.PlanQuests(10)
    ns.Run(quests, {})
    SlashCmdList.GULLIQUESTCLEANER("last")
    assert(table.concat(W.printed, "\n"):find("Marshal Dughan", 1, true))
end)

test("the tooltip says why an item stays or goes", function()
    Fake { quests = QUESTS, bag = bag(), titles = { [900] = "Later Quest" } }
    local ns = Load()
    fakeData(ns, { need = { [3] = { 103 }, [9] = { 900 } }, quest = { [900] = { 50, 0, 0, 0 } } })
    eq(ns.ItemVerdict(3, "Ogre Tooth")[2], "Ogres")
    eq(ns.ItemVerdict(1, "Wolf Pelt")[1], "TT_NEEDED", "found by the objective text")
    eq(ns.ItemVerdict(4, "Old Note")[1], "TT_OFFER")
    eq(ns.ItemVerdict(16309, "Drakefire Amulet")[1], "TT_KEPT")
    eq(ns.ItemVerdict(5, "Linen Cloth"), nil, "not a quest item")
    eq(ns.ItemVerdict(9, "Future")[2], "Later Quest")
    local line = ns.TipLines(4)[1]
    eq(line.group, "state"); eq(line.color, ns.Skin.WARN, "an offered item warns")
    eq(line.left:sub(1, 1), "N", "the phrase starts the line with a capital")
    line = ns.TipLines(3)[1]
    eq(line.group, "quest"); eq(line.unless, "quest", "steps back for the quest's own line")
    eq(#ns.TipLines(5), 0, "not a quest item: no line")
end)

test("the quest log button, the gamepad and the hub fields", function()
    Fake { quests = QUESTS, bag = bag() }
    local reg
    GulliToolkit = { Register = function(t) reg = t end, Notify = function() end }
    QuestLogFrame = W.frames[1] or CreateFrame("Frame")
    local ns = Load()
    fakeData(ns, {})
    GulliQuestCleanerDB = { key = "CTRL-Q" } -- an older save with the removed key
    Fire("ADDON_LOADED", "Gulli-QuestCleaner")
    Fire("PLAYER_LOGIN")
    assert(ns.logButton, "a button on the quest log")
    eq(ns.db().key, nil, "the old key is dropped")
    eq(W.bindings["CTRL-Q"], nil, "no key opens the window")
    eq(ns.ApplyKey, nil)
    ns.OpenForZone("Zone")
    eq(ns.Pad("PADDDOWN"), true)
    ns.Pad("PAD1")
    eq(ns.Pad("PADLSHOULDER"), false)
    assert(reg.options and #reg.options == 2)
    eq(reg.summary(), nil, "the log is not full")
    ns.db().keepComplete = false
    reg.reset()
    eq(ns.db().keepComplete, nil)
    GulliToolkit, QuestLogFrame = nil, nil
end)

test("the gray level", function()
    Fake { level = 40, greenRange = 8 }
    eq(Load().GrayLevel(), 31, "with the client's range")
    Fake { level = 40 }
    eq(Load().GrayLevel(), 31, "Vanilla rule at 40")
    Fake { level = 20 }
    eq(Load().GrayLevel(), 13, "Vanilla rule at 20")
    Fake { level = 4 }
    eq(Load().GrayLevel(), 0, "nothing is gray at 4")
    Fake { level = 45, greenRange = 5 }
    eq(Load().GrayLevel(), 35, "WoW Forever's range of 5 at 45 would call green quests gray")
    Fake { level = 45, greenRange = 12 }
    eq(Load().GrayLevel(), 32, "a longer range only keeps more")
end)

test("the gray level never takes a green quest", function()
    Fake { level = 45, greenRange = 5, quests = {
        { isHeader = true, title = "Zone" },
        { questID = 1, title = "Gray", level = 34 }, { questID = 2, title = "Green", level = 39 },
        { questID = 3, title = "Green in the log", level = 33 } } }
    local ns = Load()
    local function names(level)
        local out = {}
        for _, q in ipairs(ns.PlanQuests(level)) do out[#out + 1] = q.title end
        table.sort(out)
        return table.concat(out, ",")
    end
    eq(names(ns.GrayLevel()), "Gray,Green in the log", "the client does not tell")
    C_PlayerInfo = { GetContentDifficultyQuestForPlayer = function(id) return id == 1 and 0 or 1 end }
    Enum = Enum or {}
    Enum.RelativeContentDifficulty = { Trivial = 0, Easy = 1 }
    eq(names(ns.GrayLevel()), "Gray", "what the quest log shows in green stays")
    eq(names(39), "Gray,Green,Green in the log", "a level of the player's own takes what it says")
    C_PlayerInfo, Enum.RelativeContentDifficulty = nil, nil
    -- A level the old Gray button saved is put right once; one the player types later stays.
    ns.charDB().level = 39
    eq(ns.SavedLevel(), 35)
    ns.charDB().level = 39
    eq(ns.SavedLevel(), 39)
    ns.charDB().grayFixed, ns.charDB().level = nil, 42
    eq(ns.SavedLevel(), 42, "the green level was no mistake")
    ns.charDB().grayFixed, ns.charDB().level = nil, nil
    eq(ns.SavedLevel(), nil)
    ns.charDB().level = 39
    eq(ns.SavedLevel(), 39, "the first level of a new player is their own")
    -- Nothing is gray at 5; the button then says 1.
    Fake { level = 5, quests = { { questID = 3, title = "Green", level = 1 } } }
    C_PlayerInfo = { GetContentDifficultyQuestForPlayer = function() return 1 end }
    Enum.RelativeContentDifficulty = { Trivial = 0, Easy = 1 }
    eq(#Load().PlanQuests(1), 0)
    C_PlayerInfo, Enum.RelativeContentDifficulty = nil, nil
end)

test("at a merchant, items with a price are sold instead of deleted", function()
    local b = bag()
    b[4].price = 25
    local w = Fake { quests = QUESTS, bag = b }
    local ns = Load()
    fakeData(ns, {})
    Fire("MERCHANT_SHOW")
    local quests, items = planned(ns, 10)
    eq(ns.ToDelete(items), 2, "to delete at the merchant")
    local _, deleted, sold = ns.Run(quests, items)
    eq(sold, 1, "sold")
    eq(w.sold["Old Note"], true, "Old Note sold")
    eq(deleted, 1, "deleted, one per click")
    Fire("MERCHANT_CLOSED")
    eq(ns.atMerchant, false, "merchant closed")
end)

test("the last cleaning is saved per character and /gqc last prints it", function()
    local w = Fake { quests = QUESTS, bag = bag() }
    local ns = Load()
    fakeData(ns, {})
    local quests, items = planned(ns, 10)
    ns.Run(quests, items)
    for _ = 1, 2 do w.Click(); ns.Run(quests, items) end
    local last = GulliQuestCleanerCharDB.last
    eq(#last.quests, 2, "quests saved")
    eq(#last.items, 3, "items saved")
    SlashCmdList.GULLIQUESTCLEANER("last")
    eq(w.printed[#w.printed - 5]:find("2 quests, 3 items", 1, true) ~= nil, true, "last: " .. tostring(w.printed[#w.printed - 5]))
end)

test("the level is per character and starts from the old account-wide one", function()
    Fake { db = { level = 12 } }
    local ns = Load()
    eq(ns.charDB().level, 12, "migrated")
    ns.charDB().level = 20
    eq(ns.db().level, 12, "account value untouched")
end)

test("a nearly full log gets one chat hint", function()
    local w = Fake { quests = QUESTS, bag = bag(), maxQuests = 5, charDB = { level = 10 } }
    local ns = Load()
    fakeData(ns, {})
    local before = #w.printed
    Fire("QUEST_ACCEPTED", 1)
    eq(#w.printed, before + 1, "hint printed")
    eq(w.printed[#w.printed]:find("3 of 5", 1, true) ~= nil, true, "hint: " .. w.printed[#w.printed])
    Fire("QUEST_ACCEPTED", 2)
    eq(#w.printed, before + 1, "only once")
end)

test("registers with Gulli Toolkit when it is loaded, works without it", function()
    Fake { quests = QUESTS, bag = bag() }
    local got
    GulliToolkit = { Register = function(info) got = info end }
    local ns = Load()
    GulliToolkit = nil
    assert(got, "registered")
    eq(got.key, "QuestCleaner")
    eq(got.slash, "/gqc")
    eq(type(got.open), "function")
    Fake { quests = QUESTS, bag = bag() }
    assert(Load().PlanQuests, "loads without the toolkit")
end)

test("an item is not offered while its name is not loaded, or a hidden quest needs it", function()
    local quests = { { title = "Zone", isHeader = true },
                     { title = "Hidden", level = 5, questID = 201, isHidden = true, objectives = { { text = "Odd Rune: 0/1" } } } }
    Fake { quests = quests, bag = { { id = 21, name = "Odd Rune", class = 12 }, { id = 22, name = "", class = 12 } } }
    local ns = Load()
    fakeData(ns, {})
    local quest, items = planned(ns, 10)
    eq(#quest, 0, "a hidden quest is never planned")
    eq(#items, 0)
    eq(ns.ItemVerdict(22, nil), nil, "the tooltip says nothing about an item without a name")
end)

test("a Cyrillic item name is found whatever its first letter", function()
    Fake { quests = { { title = "Q", level = 40, questID = 202, description = "Принеси мне волчий клык." } },
           bag = { { id = 23, name = "Волчий клык", class = 12 } } }
    local ns = Load()
    fakeData(ns, {})
    eq(#select(2, planned(ns, 10)), 0)
end)

test("an item for a quest with no level of its own stays", function()
    Fake { quests = {}, bag = { { id = 24, name = "Coin", class = 12 } } }
    local ns = Load()
    fakeData(ns, { need = { [24] = { 203 } }, quest = { [203] = { -1, 0, 0, 0 } } })
    local _, items, future = planned(ns, 10)
    eq(#items, 0); eq(#future, 1)
end)

test("OK looks again: a quest taken or an item protected since the preview keeps its item", function()
    local w = Fake { quests = {}, bag = { { id = 4, name = "Old Note", class = 12 } } }
    local ns = Load()
    fakeData(ns, {})
    local quests, items = planned(ns, 10)
    eq(#items, 1)
    w.quests = { { title = "New", level = 30, questID = 204, objectives = { { text = "Old Note: 1/1" } } } }
    eq(select(2, ns.Run(quests, items)), 0)
    eq(#select(2, ns.Leftover(quests, items)), 0, "nothing left to ask for")
    w.quests = {}
    GulliToolkit = { IsProtected = function(id) return id == 4 end }
    eq(select(2, ns.Run(quests, items)), 0)
    GulliToolkit = nil
    eq(select(2, ns.Run(quests, items)), 1)
end)

test("a quest the game will not abandon keeps its items, and never another quest goes", function()
    local w = Fake { quests = { QUESTS[1], QUESTS[2] }, bag = { { id = 1, name = "Wolf Pelt", class = 12 } }, stuck = { [101] = true } }
    local ns = Load()
    fakeData(ns, {})
    local quests, items = planned(ns, 10)
    local a, d = ns.Run(quests, items)
    eq(a, 0); eq(d, 0); eq(next(w.abandoned), nil)
    w = Fake { quests = QUESTS, bag = {}, aimed = 103 }
    ns = Load()
    fakeData(ns, {})
    eq((ns.Run(ns.PlanQuests(5), {})), 0)
    eq(next(w.abandoned), nil, "the game aimed at another quest")
end)

test("walking away from a vendor or the bank counts as closed", function()
    local w = Fake { quests = {}, bag = { { id = 4, name = "Old Note", class = 12, price = 5 } } }
    local ns = Load()
    fakeData(ns, {})
    Fire("MERCHANT_SHOW"); Fire("BANKFRAME_OPENED")
    eq(ns.atMerchant, true); eq(ns.atBank, true)
    Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", ns.Skin.PlaceKind("merchant"))
    Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", ns.Skin.PlaceKind("bank"))
    eq(ns.atMerchant, false); eq(ns.atBank, false)
    ns.Run(planned(ns, 10))
    eq(w.sold["Old Note"], nil, "never used by hand")
end)

test("a quiver's free slots do not count, and a broken save opens", function()
    Fake { quests = QUESTS, bag = bag(), free = 3, quiver = 10,
           db = { keep = "x", keepQuests = 5, level = {} }, charDB = { level = "a", last = { quests = 1 } } }
    local ns = Load()
    eq(ns.FreeSlots(), 3)
    eq(type(ns.db().keep), "table"); eq(type(ns.db().keepQuests), "table")
    eq(ns.charDB().level, nil); eq(ns.charDB().last, nil)
    SlashCmdList.GULLIQUESTCLEANER("last")
    ns.PlanItems(ns.PlanQuests(10))
end)

-- Random quest logs and bags: whatever the plan, an item a staying quest names is never offered,
-- a protected item never is, and an item goes only when every quest linked to it goes.
test("random logs: never offer an item a quest that stays needs", function()
    local POOL = { "Bone Chip", "Murloc Fin", "Sealed Crate", "Ogre Tooth", "Red Feather", "Gnoll Paw",
                   "Old Map", "Silk Pouch", "Iron Key Part", "Kobold Candle", "Glowing Shard", "Bat Wing" }
    math.randomseed(20261114)
    local offered = 0
    for round = 1, 300 do
        local quests, header = {}, 0
        for i = 1, math.random(1, 14) do
            if math.random() < 0.2 then
                header = header + 1
                quests[#quests + 1] = { title = "Zone " .. header, isHeader = true }
            end
            local q = { title = "Quest " .. i, level = math.random(1, 40), questID = 990000 + i }
            local item = POOL[math.random(#POOL)]
            local r = math.random(4)
            if r == 1 then q.objectives = { { text = item .. ": 1/" .. math.random(2, 10) } }
            elseif r == 2 then q.description = "Bring me the " .. item .. ", please."
            elseif r == 3 then q.summary = "Find a " .. item .. "." end
            quests[#quests + 1] = q
        end
        local bagItems = {}
        for i, name in ipairs(POOL) do
            if math.random() < 0.6 then bagItems[#bagItems + 1] = { id = 900000 + i, name = name, class = 12 } end
        end
        local protectedId = 900000 + math.random(#POOL)
        Fake { quests = quests, bag = bagItems }
        GulliToolkit = { IsProtected = function(id) return id == protectedId end }
        local ok, err = pcall(function()
            local ns = Load()
            local level = math.random(1, 45)
            local planned = ns.PlanQuests(level)
            local goes = {}
            for _, q in ipairs(planned) do goes[q.questID] = true end
            local items = ns.PlanItems(planned, level)
            offered = offered + #items
            for _, it in ipairs(items) do
                assert(it.id ~= protectedId, "offered a protected item")
                for _, q in ipairs(quests) do
                    if q.questID and not goes[q.questID] then
                        local text = (q.description or "") .. (q.summary or "")
                        for _, o in ipairs(q.objectives or {}) do text = text .. o.text end
                        assert(not text:find(it.name, 1, true),
                            it.name .. " offered while " .. q.title .. " (level " .. q.level .. ") stays at level " .. level)
                    end
                end
                for _, l in ipairs(it.links or {}) do
                    assert(goes[l.questID], it.name .. " linked to a quest that stays")
                end
            end
        end)
        GulliToolkit = nil
        if not ok then error("round " .. round .. ": " .. tostring(err), 0) end
    end
    assert(offered > 100, "the rounds offered too little to prove anything: " .. offered)
end)

io.write(count - failed, "/", count, " passed\n")
os.exit(failed == 0 and 0 or 1)
