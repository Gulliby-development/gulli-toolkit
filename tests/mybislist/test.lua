-- Run from the repository root: lua5.1 tests/mybislist/test.lua
local W = dofile("tests/mybislist/wow.lua")
local test, eq = W.test, W.eq

-- Small lists of our own on WARRIOR_ARMS L40, so the rules do not hang on the weekly data.
-- Items: 1xx head, 2xx rings, 3xx main hand, 4xx off hand. 102 is Horde only, 301 a two-hander.
local function fakeData(ns, mainTwoHand)
    local D = ns.Data
    local function it(slot, side) return { slot, 3, 30, 30, 1, side, "Item" } end
    D.item[101], D.item[102], D.item[103] = it("head"), it("head", "H"), it("head")
    D.item[201], D.item[202], D.item[203] = it("finger"), it("finger"), it("finger")
    D.item[301], D.item[302], D.item[401] = it(mainTwoHand and "2h" or "mh"), it("mh"), it("oh")
    D.lists.WARRIOR_ARMS.L40 = { head = { 101, 102, 103 }, finger1 = { 201, 202 }, finger2 = { 202, 203 },
                                 main = { 301, 302 }, off = { 401 } }
    D.ench.WARRIOR_ARMS = {}
    D.src[1] = { "boss", "Boss", "SM" }
end
local REF = "site:WARRIOR_ARMS:L40"
local function row(rows, slot) for _, r in ipairs(rows) do if r.slot == slot then return r end end end

test("every language has every text", function()
    Fake({})
    W.CheckLocales(Load())
end)

test("the data: every spec has every stage, at most ten known items a slot, and its texts", function()
    Fake({})
    local ns = Load()
    local D = ns.Data
    eq(#D.specs, 30, "specs")
    assert(ns.SpecName("HUNTER_SURVIVALMELEE") and ns.SpecName("PALADIN_SHOCKADIN"), "the specs wowtbc.gg added")
    for _, s in ipairs(D.specs) do
        assert(ns.SpecName(s[1]), "no name for " .. s[1])
        assert(ns.ROLE_ICON[s[3]], "no role icon for " .. s[1])
        assert(ns.SPEC_ICON[s[1]], "no spec icon for " .. s[1])
        for _, stage in ipairs(D.stages) do
            local l = D.lists[s[1]] and D.lists[s[1]][stage]
            assert(l, s[1] .. " has no " .. stage)
            assert(ns.StageName(stage), "no name for " .. stage)
            for slot, ids in pairs(l) do
                assert(ns.INV[slot], "unknown slot " .. slot)
                assert(#ids <= 10, s[1] .. " " .. stage .. " " .. slot .. " has more than ten")
                for _, id in ipairs(ids) do
                    local item = D.item[id]
                    assert(item, "unknown item " .. id)
                    assert(D.src[item[5]], "item " .. id .. " has no source")
                end
            end
        end
    end
    for class, tabs in pairs(ns.TABS) do
        for _, key in ipairs(tabs) do assert(ns.SpecInfo(key)[2] == class, key) end
    end
    for _, slot in ipairs(D.slots) do assert(ns.L["SLOT_" .. slot], "no text for slot " .. slot) end
    for _, src in ipairs(D.src) do assert(ns.SRC_ICON[src[1]], "no icon for source " .. src[1]) end
end)

test("the data: every enchant has a spell, a name, a known kind and a slot", function()
    Fake({})
    local ns = Load()
    local n = 0
    for spec, stages in pairs(ns.Data.ench) do
        assert(ns.SpecInfo(spec), "unknown spec " .. spec)
        for stage, slots in pairs(stages) do
            for slot, e in pairs(slots) do
                n = n + 1
                assert(ns.INV[slot], "unknown slot " .. slot)
                assert(type(e[1]) == "number" and type(e[2]) == "string" and e[2] ~= "", spec .. " " .. slot)
                assert(ns.ENCH_ICON[e[3]], "unknown kind " .. tostring(e[3]))
                if e[3] ~= "other" then assert(rawget(ns.T.en, "ENCH_SRC_" .. e[3]:upper()), "no text for " .. e[3]) end
            end
        end
    end
    assert(n > 100, "the lists have enchants")
end)

test("the shoulder enchant of the lists shows its item's picture", function()
    Fake({})
    local ns = Load()
    local e = ns.Enchant(ns.Resolve("site:WARRIOR_ARMS:PRE"), "shoulder")
    eq(e.id, 22599, "Chromatic Mantle of the Dawn")
    eq(e.icon, "icon18182", "the item's picture, not the spell's plain one")
end)

test("a slot's enchant: the client's name, else English, and whether the worn item has one", function()
    Fake({ worn = { [1] = 101, [16] = 301 }, enchanted = { [16] = 1900 }, spells = { [20034] = "Рыцарь" } })
    local ns = Load()
    fakeData(ns)
    ns.Data.ench.WARRIOR_ARMS = { L40 = { head = { 15397, "Lesser Arcanum of Voracity", "arcanum" },
                                          main = { 20034, "Enchant Weapon - Crusader", "ench" },
                                          finger1 = { 5, "Ring Thing", "new kind" } } }
    local list = ns.Resolve(REF)
    local head, main, ring = ns.Enchant(list, "head"), ns.Enchant(list, "main"), ns.Enchant(list, "finger1")
    eq(head.name, "Lesser Arcanum of Voracity", "English until the client knows the spell")
    eq(head.icon, "icon11645", "an arcanum shows its item's picture, not the spell's plain one")
    eq(head.state, "none", "worn without an enchant")
    eq(main.name, "Рыцарь", "the client's name")
    eq(main.icon, "spell20034", "the spell's icon")
    eq(main.state, "on", "worn with an enchant")
    eq(ring.state, nil, "nothing worn")
    eq(ring.kind, "other", "an unknown kind")
    eq(ns.Enchant(list, "off"), nil, "a slot without an enchant")
    local have, of = ns.EnchantProgress(list)
    eq(have, 1, "enchanted"); eq(of, 3, "slots with an enchant")
    -- the window: the badge on the slot and the row under the list
    ns.Window():Show()
    ns.ViewList("WARRIOR_ARMS", "L40")
    local gear = ns.Parts()
    eq(gear.slots.head.noEnch:IsShown(), true, "the red tag on a slot whose worn item has no enchant")
    eq(gear.slots.head.okEnch:IsShown(), false, "and no tick there")
    eq(gear.slots.head.enchant.state, "none", "its state")
    eq(gear.slots.main.okEnch:IsShown(), true, "a tick where the worn item is enchanted")
    eq(gear.slots.main.noEnch:IsShown(), false, "and no tag there")
    eq(gear.slots.finger1.noEnch:IsShown() or gear.slots.finger1.okEnch:IsShown(), false, "no mark with nothing worn")
    eq(gear.slots.off.noEnch:IsShown() or gear.slots.off.okEnch:IsShown(), false, "no mark without an enchant")
    eq(gear.enchCount:IsShown(), true, "the enchant counter")
    eq(gear.enchCount.count:GetText(), "1/3", "one of three slots enchanted")
    eq(#gear.enchCount.missing, 2, "the tooltip names the two others")
    ns.slot = "main"; ns.Refresh()
    eq(gear.card.ench:IsShown(), true, "the row")
    eq(gear.card.ench.enchant.id, 20034, "of the chosen slot")
    ns.slot = "finger2"; ns.Refresh()
    eq(rawget(gear.card.ench, "enchant"), nil, "no enchant of the list for this slot")
end)

test("the tooltip names the best enchant of a list item and what the worn one has", function()
    Fake({ worn = { [1] = 103, [16] = 999 }, enchanted = { [1] = 77 }, db = { tooltip = true } })
    local ns = Load()
    fakeData(ns)
    ns.Data.ench.WARRIOR_ARMS = { L40 = { head = { 15397, "Lesser Arcanum of Voracity", "arcanum" },
                                          main = { 20034, "Enchant Weapon - Crusader", "ench" } } }
    ns.SetMain(REF)
    local function find(lines, text) for _, l in ipairs(lines or {}) do if l.left == text or l.right == text then return l end end end
    local L = ns.L
    local lines = ns.TipLines(101)
    assert(find(lines, "Lesser Arcanum of Voracity"), "a list item names the enchant")
    local function state(ls) for _, l in ipairs(ls or {}) do if l.state then return l.state end end end
    local head = find(lines, "Lesser Arcanum of Voracity")
    eq(head.group, "enchant", "in the enchant's own block")
    eq(state(lines), nil, "no state for an item that is not worn")
    eq(state(ns.TipLines(103)), "on", "the worn item is enchanted")
    for _, l in ipairs(ns.TipLines(103)) do
        if l.state then assert(l.big and l.right:find(L.ENCH_HAS, 1, true), "a big icon and a word for the state") end
    end
    lines = ns.TipLines(999)
    assert(find(lines, "Enchant Weapon - Crusader"), "what is worn and not on the list gets the enchant too")
    eq(state(lines), "none", "and that it has none")
    ns.tipNoEnch = true
    eq(find(ns.TipLines(101) or {}, "Lesser Arcanum of Voracity"), nil, "the window draws the enchant itself")
    ns.tipNoEnch = nil
    eq(ns.TipLines(888), nil, "an item that is neither listed nor worn")
    ns.SetPref("tooltip", false)
    eq(ns.TipLines(101), nil, "switch off")
end)

test("the other faction's items leave the list and the rest move up", function()
    Fake({ faction = "Alliance" })
    local ns = Load()
    fakeData(ns)
    eq(table.concat(ns.Resolve(REF).slots.head, ","), "101,103", "alliance")
    Fake({ faction = "Horde" })
    ns = Load()
    fakeData(ns)
    eq(table.concat(ns.Resolve(REF).slots.head, ","), "101,102,103", "horde")
end)

test("a rare Premier PvP piece shows only to the side whose vendor sells it", function()
    local HORDE, ALLIANCE = 272495, 273363
    Fake({ faction = "Alliance" })
    eq(table.concat(Load().Filter({ HORDE, ALLIANCE }), ","), tostring(ALLIANCE), "alliance")
    Fake({ faction = "Horde" })
    eq(table.concat(Load().Filter({ HORDE, ALLIANCE }), ","), tostring(HORDE), "horde")
end)

test("a slot's state against what is worn and carried", function()
    Fake({ worn = { [1] = 103, [16] = 302 }, items = { [103] = 1, [302] = 1, [401] = 1 } })
    local ns = Load()
    fakeData(ns)
    local rows = ns.SlotRows(ns.Resolve(REF))
    eq(row(rows, "head").state, "rank", "head worn, not the first")
    eq(row(rows, "head").rank, 2, "head rank after the filter")
    eq(row(rows, "main").state, "rank", "main")
    eq(row(rows, "off").state, "bag", "off hand in the bags")
    eq(row(rows, "off").have, 401, "which")
    eq(row(rows, "finger1").state, "miss", "no ring")
    eq(row(rows, "neck").state, "none", "no list")
    eq(row(rows, "neck").counted, false, "not counted")
    W.worn[1] = 101
    eq(row(ns.SlotRows(ns.Resolve(REF)), "head").state, "bis", "the first worn")
    W.items[101] = 1
    W.worn[1] = 103
    eq(row(ns.SlotRows(ns.Resolve(REF)), "head").state, "bag", "a better one in the bags")
end)

test("a worn ring counts in the slot where it ranks best", function()
    -- 203 sits in the first finger and 201 in the second: swapped, both are the first of their list
    Fake({ worn = { [11] = 203, [12] = 201 }, items = { [201] = 1, [203] = 1 } })
    local ns = Load()
    fakeData(ns)
    local rows = ns.SlotRows(ns.Resolve(REF))
    eq(row(rows, "finger1").worn, 201, "first finger")
    eq(row(rows, "finger1").state, "bis", "first finger state")
    eq(row(rows, "finger2").state, "rank", "second finger state")
end)

test("a ring or trinket worn in one slot of a pair is had for the other slot too", function()
    -- 202 is on both finger lists; worn in one finger, it is never wanted for the other (Unique-Equipped)
    Fake({ hub = true, worn = { [11] = 202 }, items = { [202] = 1 }, cdb = { main = REF } })
    local ns = Load()
    fakeData(ns)
    local list = ns.Resolve(REF)
    local rows = ns.SlotRows(list)
    eq(row(rows, "finger2").state, "bis", "it counts where it ranks best")
    local other = row(rows, "finger1")
    eq(other.worn, nil, "the other finger is empty")
    local seen
    for _, it in ipairs(ns.CardItems(list, other)) do if it.id == 202 then seen = it end end
    eq(seen and seen.worn, true, "the other finger's card shows it worn, not missing")
    eq(ns.Wanted(202), nil, "a worn ring is not wanted again")
    for _, w in ipairs(GulliMyBisList.Wants({ all = true })) do
        assert(w.item ~= 202, "a worn ring is never listed for the other finger")
    end
    local want201
    for _, w in ipairs(GulliMyBisList.Wants()) do if w.item == 201 then want201 = w end end
    eq(want201 and want201.slot, "finger1", "the other finger still wants its own first ring")
    -- the same item first on both lists: the other slot's first is worn, not missing
    ns.Data.lists.WARRIOR_ARMS.L40.finger1 = { 202, 201 }
    local both = ns.SlotRows(ns.Resolve(REF))
    eq(row(both, "finger1").worn, 202, "a tie keeps it in its own finger")
    eq(row(both, "finger2").topAt, "worn", "worn in the other finger, not missing")
end)

test("a two-hander as the first weapon leaves the off hand out of the count", function()
    Fake({})
    local ns = Load()
    fakeData(ns, true)
    local list = ns.Resolve(REF)
    local off = row(ns.SlotRows(list), "off")
    eq(off.state, "covered", "off hand")
    eq(off.counted, false, "not counted")
    local _, of = ns.Progress(list)
    eq(of, 4, "head, two fingers, main")
end)

test("progress counts the slots whose first item is worn", function()
    Fake({ worn = { [1] = 101, [16] = 301, [11] = 201 } })
    local ns = Load()
    fakeData(ns)
    local have, of = ns.Progress(ns.Resolve(REF))
    eq(have, 3, "have")
    eq(of, 5, "of")
end)

test("the stage follows the level, and the realistic switch at the top", function()
    Fake({ level = 60 })
    local ns = Load()
    eq(ns.AutoStage(20), "L20", "20")
    eq(ns.AutoStage(21), "L30", "21")
    eq(ns.AutoStage(50), "L50", "50")
    eq(ns.AutoStage(51), "PRE", "51")
    local _, stage, auto = ns.ParseRef("auto")
    eq(stage, "PRE", "auto at 60")
    eq(auto, true, "auto")
    ns.SetPref("real", true)
    _, stage = ns.ParseRef("auto")
    eq(stage, "REAL", "realistic")
    eq(ns.ParseRef("site:NOPE:L20"), nil, "unknown spec")
    eq(ns.ParseRef("site:WARRIOR_ARMS:L99"), nil, "unknown stage")
end)

test("the spec: the game's specialization, else the talent tab with most points, else the first", function()
    Fake({ class = "PALADIN", spec = 66 })
    eq(Load().DetectSpec(), "PALADIN_PROTECTION", "specialization")
    Fake({ class = "PRIEST", tabs = { 5, 0, 31 } })
    eq(Load().DetectSpec(), "PRIEST_SHADOW", "talent points")
    -- two sets of talents: the list follows the one played, and the switch
    local W = Fake({ class = "PALADIN" })
    local T = dofile("tests/talents.lua")({ active = 2, sets = { { 0, 0, 31 }, { 0, 31, 0 } } })
    local two = Load()
    W.Fire("PLAYER_LOGIN")
    eq(two.DetectSpec(), "PALADIN_PROTECTION", "the set played, not the first one")
    W.now = W.now + 1
    W.RunTimers()
    local quiet, check = nil, two.CheckBags
    two.CheckBags = function(first) quiet = first; return check(first) end
    local drawn, refresh = 0, two.Refresh
    two.Refresh = function() drawn = drawn + 1 end
    two.cdb.spec = "PALADIN_HOLY" -- picked in an older version
    T.active = 1
    W.Fire("ACTIVE_TALENT_GROUP_CHANGED", 1, 2)
    eq(two.MySpec(), "PALADIN_RETRIBUTION", "the switch ends an older pick")
    W.now = W.now + 1
    W.RunTimers()
    eq(drawn, 1, "the switch draws the window again")
    eq(quiet, true, "what the bags hold for the other set is no news")
    eq(two.DetectSpec(), "PALADIN_RETRIBUTION", "the other set")
    two.Refresh = refresh
    T.Restore()
    Fake({ class = "MAGE" })
    local ns = Load()
    eq(ns.DetectSpec(), "MAGE_ARCANE", "first")
    ns.SetMySpec("MAGE_FROST")
    eq(ns.MySpec(), "MAGE_FROST", "the player's pick")
    ns.SetMySpec("WARRIOR_NOPE")
    eq(ns.MySpec(), "MAGE_FROST", "an unknown spec is refused")
end)

test("the star and the main list are apart", function()
    Fake({})
    local ns = Load()
    ns.SetFav(REF, true)
    ns.SetFav("auto", true)
    eq(#ns.Favs(), 1, "one favourite")
    eq(ns.IsFav("auto"), false, "auto is never a favourite")
    eq(ns.MainRef(), "auto", "the star does not change the main list")
    ns.SetMain(REF)
    eq(ns.Main().ref, REF, "main")
    ns.SetFav(REF, false)
    eq(#ns.Favs(), 0, "taken off")
    eq(ns.MainRef(), REF, "the main list stays")
end)

test("tooltip lines: the item's place on the main list and what is worn", function()
    Fake({ worn = { [1] = 103 }, cdb = { main = REF } })
    local ns = Load()
    fakeData(ns)
    W.Fire("PLAYER_LOGIN")
    assert(W.tips.MyBisList, "provider")
    local lines = W.tips.MyBisList(101)
    eq(#lines, 1, "one line")
    eq(lines[1].group, "note", "group")
    assert(lines[1].left:find("1"), "rank")
    eq(lines[1].right, ns.L.TIP_YOURS:format(2), "what is worn")
    eq(W.tips.MyBisList(103)[1].right, ns.L.TIP_WORN, "worn")
    eq(W.tips.MyBisList(999999), nil, "unknown item")
    ns.SetPref("tooltip", false)
    eq(W.tips.MyBisList(101), nil, "switch off")
    ns.SetPref("tooltip", true)
    ns.Pause(true)
    eq(W.tips.MyBisList(101), nil, "paused")
end)

test("a better list item in the bags is told once, never on the first look", function()
    Fake({ hub = true, worn = { [1] = 103 }, items = { [103] = 1 }, cdb = { main = REF } })
    local ns = Load()
    fakeData(ns)
    W.items[101] = 1
    eq(ns.CheckBags(true), 0, "first look is quiet")
    eq(#W.toasts, 0, "no toast")
    Fake({ hub = true, worn = { [1] = 103 }, items = { [103] = 1 }, cdb = { main = REF } })
    ns = Load()
    fakeData(ns)
    ns.CheckBags(true)
    W.items[101] = 1
    eq(ns.CheckBags(false), 1, "news")
    eq(#W.toasts, 1, "toast")
    eq(#W.notes, 1, "hub feed")
    eq(ns.CheckBags(false), 0, "told once")
    eq(#W.toasts, 1, "still one toast")
    W.items[201] = 1
    ns.SetPref("notify", false)
    ns.CheckBags(false)
    eq(#W.toasts, 1, "notify off: no toast")
    eq(#W.notes, 2, "but the feed")
    ns.Pause(true)
    W.items[202] = 1
    eq(ns.CheckBags(false), 0, "paused")
end)

test("several better items at once: a line each in the hub, one notice that names them", function()
    Fake({ hub = true, worn = { [1] = 103 }, items = { [103] = 1 }, cdb = { main = REF } })
    local ns = Load()
    fakeData(ns)
    ns.CheckBags(true)
    local rows = {}
    for i, id in ipairs({ 101, 201, 202 }) do
        rows[i] = { counted = true, state = "bag", have = id, haveRank = i, slot = "head", ids = {} }
    end
    ns.SlotRows = function() return rows end
    eq(ns.CheckBags(false), 3, "all three are news")
    eq(#W.notes, 3, "a line each")
    eq(#W.toasts, 1, "one notice")
    eq(W.toasts[1].text, ns.L.NEW_BAGS:format(ns.ItemName(101) .. ", " .. ns.ItemName(201) .. ", ..."))
    rows[3].have = 102
    eq(ns.CheckBags(false), 1)
    eq(W.toasts[2].text, ns.L.NEW_BAG:format(ns.ItemName(102), 3, ns.L.SLOT_head), "one alone keeps its sentence")
end)

test("the hub: summary, options, pause and reset", function()
    Fake({ hub = true, worn = { [1] = 101 }, cdb = { main = REF } })
    local ns = Load()
    fakeData(ns)
    local r = W.registered
    eq(r.key, "MyBisList", "key")
    eq(r.slash, "/gbis", "slash")
    assert(r.window and r.pause and r.reset and r.summary, "fields")
    eq(#r.options, 6, "options")
    local line, _, tile = r.summary()
    assert(line, "line")
    eq(tile.value, "1/5", "tile")
    ns.SetPref("notify", false)
    r.reset()
    eq(ns.db.notify, true, "reset")
    r.pause(true)
    eq(r.summary(), nil, "paused")
    Fake({})
    ns = Load()
    assert(ns.alone and ns.alone.key == "MyBisList", "alone")
end)

test("the window builds and shows a slot", function()
    Fake({ worn = { [1] = 103 }, items = { [103] = 1 } })
    local ns = Load()
    fakeData(ns)
    assert(ns.Window(), "window")
    ns.Show("head")
    ns.Refresh()
    ns.Slash("help")
    assert(#W.printed > 0, "help")
end)

test("an own list: a copy of a site list the player edits", function()
    Fake({ faction = "Alliance" })
    local ns = Load()
    fakeData(ns)
    local ref = ns.CopyList(REF)
    eq(ref, "own:1", "ref")
    local list = ns.Resolve(ref)
    eq(list.own, 1, "own")
    eq(list.spec, "WARRIOR_ARMS", "spec")
    eq(list.stage, "L40", "stage")
    eq(table.concat(list.slots.head, ","), "101,103", "the copy is of what the character can take")
    eq(ns.ListName(list), ns.L.OWN_NAME:format(ns.ListName(ns.Resolve(REF))), "name")
    eq(ns.RefOf(list), ref, "ref of")
    -- edits
    eq(ns.OwnAdd(ref, "head", 101), false, "no item twice")
    eq(ns.OwnAdd(ref, "head", 102, 1), true, "added")
    eq(table.concat(ns.Resolve(ref).slots.head, ","), "102,101,103", "at the place")
    eq(ns.OwnMove(ref, "head", 102, 1), true, "down")
    eq(ns.OwnMove(ref, "head", 103, 1), false, "the last goes no lower")
    eq(table.concat(ns.Resolve(ref).slots.head, ","), "101,102,103", "moved")
    eq(ns.OwnRemove(ref, "head", 102), true, "removed")
    for id = 1, ns.OWN_MAX do ns.OwnAdd(ref, "head", 500 + id) end
    eq(#ns.Resolve(ref).slots.head, ns.OWN_MAX, "full")
    eq(ns.OwnAdd(ref, "head", 600), false, "no more than OWN_MAX")
    eq(ns.OwnAdd(ref, "neck", 201), true, "a slot the site list did not have")
    eq(ns.RenameOwn(ref, "  Tank set  "), true, "rename")
    eq(ns.ListName(ns.Resolve(ref)), "Tank set", "new name")
    eq(ns.RenameOwn(ref, "   "), false, "no empty name")
    eq(ns.OwnAdd(REF, "head", 600), false, "a site list stays as it is")
    -- the site list is untouched
    eq(table.concat(ns.Resolve(REF).slots.head, ","), "101,103", "site")
    eq(#ns.OwnLists(), 1, "listed")
    eq(ns.PickItems()[1].head, ns.L.PICK_OWN, "the picker shows own lists first")
end)

test("deleting an own list lets the main list and the star go, and Undo brings all back", function()
    Fake({})
    local ns = Load()
    fakeData(ns)
    local ref = ns.CopyList(REF)
    ns.SetMain(ref)
    ns.SetFav(ref, true)
    eq(ns.Main().ref, ref, "main")
    local undo = ns.DeleteOwn(ref)
    eq(ns.Resolve(ref), nil, "gone")
    eq(ns.MainRef(), "auto", "main back to auto")
    eq(ns.IsFav(ref), false, "star")
    ns.RestoreOwn(undo)
    eq(ns.Resolve(ref).own, 1, "back")
    eq(ns.MainRef(), ref, "main again")
    eq(ns.IsFav(ref), true, "star again")
    eq(ns.CopyList(ref), "own:2", "a copy of an own list")
    eq(ns.db.own[2].from, REF, "keeps the site list it came from")
end)

test("an own list tells when the site's first item of a slot changed", function()
    Fake({})
    local ns = Load()
    fakeData(ns)
    local ref = ns.CopyList(REF)
    eq(#ns.SiteNews(ref), 0, "nothing new")
    ns.Data.lists.WARRIOR_ARMS.L40.head = { 103, 101 }
    local news = ns.SiteNews(ref)
    eq(#news, 1, "one slot")
    eq(news[1], "head", "head")
    ns.AckNews(ref)
    eq(#ns.SiteNews(ref), 0, "seen")
end)

test("the items that fit a slot: armour and weapons of the class, the spec's own first", function()
    Fake({ class = "PRIEST" })
    local ns = Load()
    local D = ns.Data
    local function it(slot, kind, ilvl, side) return { slot, 3, ilvl or 30, 30, 1, side, "Name" .. slot .. kind, kind } end
    D.item[901], D.item[902], D.item[903] = it("head", "plate"), it("head", "cloth", 20), it("head", "cloth", 40)
    D.item[904], D.item[905], D.item[906] = it("oh", "shield"), it("held", ""), it("1h", "dagger")
    D.item[907], D.item[908] = it("mh", "axe"), it("mh", "mace")
    D.item[909] = it("head", "cloth", 10, "H")
    eq(ns.Fits("PRIEST", "head", 901), false, "no plate")
    eq(ns.Fits("PRIEST", "head", 902), true, "cloth")
    eq(ns.Fits("PRIEST", "off", 904), false, "no shield")
    eq(ns.Fits("PRIEST", "off", 905), true, "held in off hand")
    eq(ns.Fits("PRIEST", "off", 906), false, "no dual wield")
    eq(ns.Fits("ROGUE", "off", 906), true, "a rogue's off hand dagger")
    eq(ns.Fits("PRIEST", "main", 907), false, "no axe")
    eq(ns.Fits("PRIEST", "main", 908), true, "mace")
    eq(ns.Fits("WARRIOR", "off", 904), true, "a warrior's shield")
    -- WoW Forever: rogues learn one-handed axes, never a two-hander.
    D.item[910], D.item[911], D.item[912] = it("1h", "axe"), it("2h", "axe"), it("2h", "sword")
    eq(ns.Fits("ROGUE", "main", 910), true, "a rogue's one-handed axe")
    eq(ns.Fits("ROGUE", "off", 910), true, "in the off hand too")
    eq(ns.Fits("ROGUE", "main", 911), false, "no two-handed axe for a rogue")
    eq(ns.Fits("MAGE", "main", 912), false, "no two-handed sword for a mage")
    eq(ns.Fits("WARRIOR", "main", 911), true, "a warrior's two-handed axe")
    eq(ns.Fits("DRUID", "main", 911), false, "no axe for a druid")
    eq(ns.Fits("PRIEST", "finger2", 201), ns.Data.item[201] ~= nil, "a ring for anyone")
    D.lists.PRIEST_SHADOW.L40 = { head = { 902 } }
    local ref = ns.CopyList("site:PRIEST_SHADOW:L40")
    local ids = ns.Candidates(ref, "head", "")
    local pos = {}
    for i, id in ipairs(ids) do pos[id] = i end
    eq(pos[902], nil, "not what the slot has")
    eq(pos[901], nil, "not plate")
    eq(pos[909], nil, "not the other faction")
    assert(pos[903], "cloth found")
    local found = ns.Candidates(ref, "head", "namehead")
    for _, id in ipairs(found) do assert(D.item[id][7]:lower():find("namehead"), "the search") end
    eq(#ns.Candidates(ref, "head", "nothing like this"), 0, "no match")
    -- the spec's own site items come first
    D.lists.PRIEST_SHADOW.PRE = D.lists.PRIEST_SHADOW.PRE or {}
    D.lists.PRIEST_SHADOW.PRE.neck = { 903 }
    D.item[910] = it("head", "cloth", 99)
    pos = {}
    for i, id in ipairs(ns.Candidates(ref, "head", "")) do pos[id] = i end
    assert(pos[903] < pos[910], "the spec's item before a better one no list has")
    -- a search shows what the slot has too, with its place, so it never seems to miss an item
    local got, onList = ns.Candidates(ref, "head", D.item[902][7]:sub(1, 6):upper() .. "  ")
    local at
    for _, id in ipairs(got) do if id == 902 then at = onList[id] end end
    eq(at, 1, "an item of the slot is found by its name, with its place")
    eq(onList[903], nil, "another item is not on the list")
    -- a class set's piece is the class's on either side (Soulforge reads as Alliance)
    D.item[911] = it("head", "cloth", 10, "H")
    D.sets = D.sets or {}
    table.insert(D.sets, { 9911, "Test set", "t05", "PRIEST", "cloth", "H", false, { 911 }, { 2 } })
    pos = {}
    for i, id in ipairs(ns.Candidates(ref, "head", "")) do pos[id] = i end
    assert(pos[911], "a class set's piece of the other side")
    eq(pos[909], nil, "still not another item of the other side")
end)

test("the window shows an own list with its tools", function()
    Fake({ worn = { [1] = 103 } })
    local ns = Load()
    fakeData(ns)
    local ref = ns.CopyList(REF)
    ns.Window():Show()
    ns.ViewRefSet(ref)
    eq(ns.ShownRef(), ref, "shown")
    local items = ns.CardItems(ns.Shown(), { slot = "head", ids = { 101, 103 }, worn = 103 })
    eq(items[1].ref, ref, "a row knows its list")
    eq(items[2].last, true, "last")
    eq(#ns.AddItems(""), math.min(60, #ns.Candidates(ref, "head", "")), "the search's rows")
    ns.OpenAdd(ns.Window())
    ns.ViewList("WARRIOR_ARMS", "L40")
    eq(ns.CardItems(ns.Shown(), { slot = "head", ids = { 101 } })[1].ref, nil, "a site row has no tools")
end)

test("the slot shows the list's first item and where it is: worn, carried, not found", function()
    Fake({ worn = { [1] = 103, [11] = 201 }, items = { [301] = 1 } })
    local ns = Load()
    fakeData(ns)
    local rows = ns.SlotRows(ns.Resolve(REF))
    eq(row(rows, "head").top, 101, "the first item")
    eq(row(rows, "head").topAt, "alt", "the first not found, but the list's second is worn")
    eq(row(rows, "head").alt, 103, "which one")
    eq(row(rows, "head").altRank, 2, "its place (102 is Horde)")
    eq(row(rows, "head").altAt, "worn", "worn")
    eq(row(rows, "finger2").topAt, "miss", "nothing of the list")
    eq(#ns.AtLines(row(rows, "head")), 3, "not found, what is had instead, where")
    eq(#ns.AtLines(row(rows, "finger2")), 1, "not found only")
    eq(row(rows, "finger1").topAt, "worn", "worn")
    eq(row(rows, "main").topAt, "bag", "in the bags or the bank")
    local text = ns.TopText(row(rows, "head"))
    assert(text:find("Item101"), "the slot names the first item")
    -- another item of the list in the bags or the bank counts too
    W.worn[1], W.items[103] = 999, 1
    local carried = row(ns.SlotRows(ns.Resolve(REF)), "head")
    eq(carried.topAt, "alt", "a list item carried")
    eq(carried.altAt, "bag", "in the bags or the bank")
    W.items[103] = nil
    -- the card: the top five, then what is worn under a line when it is not on the list
    W.worn[1] = 999
    local r = row(ns.SlotRows(ns.Resolve(REF)), "head")
    local items = ns.CardItems(ns.Resolve(REF), r)
    eq(#items, 3, "two of the list (102 is Horde) and the worn one")
    eq(items[3].id, 999, "worn last")
    eq(items[3].sep, true, "under a line")
    eq(items[3].rank, nil, "without a place")
end)

test("My target: a site list makes its own copy once, main and shown; an own list moves the item up", function()
    Fake({ worn = { [1] = 999 } })
    local ns = Load()
    fakeData(ns)
    ns.Window():Show()
    ns.ViewRefSet(REF)
    local mine = ns.SetTarget(REF, "head", 103)
    assert(mine and mine:match("^own:"), "an own list")
    eq(ns.MainRef(), mine, "it is the main list")
    eq(ns.ShownRef(), mine, "and the one shown")
    eq(table.concat(ns.Resolve(mine).slots.head, ","), "103,101", "the target first")
    eq(ns.SetTarget(REF, "head", 999), mine, "the same copy the next time")
    eq(table.concat(ns.Resolve(mine).slots.head, ","), "999,103,101", "what is worn can be the target")
    eq(#ns.OwnLists(), 1, "one copy")
    for i = 1, ns.OWN_MAX do ns.OwnAdd(mine, "head", 700 + i) end
    ns.SetTarget(mine, "head", 800)
    eq(#ns.Resolve(mine).slots.head, ns.OWN_MAX, "a full slot lets its last go")
    eq(ns.Resolve(mine).slots.head[1], 800, "first")
end)

test("adding any item by id or link, also from a site list", function()
    Fake({})
    local ns = Load()
    fakeData(ns)
    eq(ns.ParseId("12345"), 12345, "an id")
    eq(ns.ParseId("|cff0070dd|Hitem:19019::::|h[Thunderfury]|h|r"), 19019, "a link")
    eq(ns.ParseId("helm"), nil, "a name is no id")
    eq(ns.Candidates(REF, "head", "55555")[1], 55555, "an unknown id is offered first")
    eq(#ns.Candidates(REF, "head", "|Hitem:55555|h[x]|h"), 1, "a link offers that item alone")
    local ok, mine = ns.AddTo(REF, "head", 55555)
    eq(ok, true, "added")
    eq(ns.Resolve(mine).slots.head[3], 55555, "at the end of its own copy")
    eq(table.concat(ns.Resolve(REF).slots.head, ","), "101,103", "the site list stays")
    ns.Window():Show()
    ns.OpenAdd(ns.Window())
end)

test("what the main list still wants, for other addons: better than worn, not carried, best place first", function()
    Fake({ hub = true, worn = { [1] = 103 }, cdb = { main = REF } })
    local ns = Load()
    fakeData(ns)
    eq(GulliMyBisList.api, 1)
    local wants = GulliMyBisList.Wants()
    local head
    for _, w in ipairs(wants) do
        assert(w.item ~= 103, "what is worn is not wanted")
        if w.item == 101 then head = w end
    end
    assert(head, "the head's first item is wanted")
    eq(head.slot, "head")
    eq(head.rank, 1)
    assert(type(head.slotName) == "string" and head.slotName ~= "", "the slot's name in the client's language")
    for i = 2, #wants do assert(wants[i - 1].rank <= wants[i].rank, "the best place first") end
    assert(type(GulliMyBisList.ListName()) == "string", "the list's name")
    W.items[101] = 1
    for _, w in ipairs(GulliMyBisList.Wants()) do assert(w.item ~= 101, "an item in the bags is not wanted") end
    ns.paused = true
    eq(#GulliMyBisList.Wants(), 0, "a paused module says nothing")
    ns.paused = nil
end)

test("items of the list on sale at the auction: upgrades only, never bound on pickup or carried, cheapest first", function()
    Fake({ hub = true, worn = { [1] = 103 }, cdb = { main = REF } })
    local ns = Load()
    fakeData(ns)
    local prices = {}
    Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(_, id) return prices[id] end,
                                   GetAuctionAgeByItemID = function() return 0 end } } }
    eq(#ns.AuctionWants(), 0, "no prices: nothing")
    prices[101], prices[201], prices[202], prices[103] = 90000, 50000, 20000, 900
    local got = {}
    for _, w in ipairs(ns.AuctionWants()) do got[#got + 1] = w.item end
    eq(table.concat(got, ","), "202,201,101", "the worn item never, the cheapest first")
    eq(ns.OnAuction(101), 90000)
    W.bind = { [202] = 1 }
    eq(ns.OnAuction(202), nil, "binds when picked up")
    W.bind = nil
    W.items[101] = 1
    eq(ns.OnAuction(101), nil, "in the bags")
    W.items[101] = nil
    ns.Window():Show()
    ns.Refresh()
    Auctionator = nil
    eq(#ns.AuctionWants(), 0, "the price addon gone: nothing")
end)

test("Wants{ level = true }: the main list's spec at the stage of the character's level", function()
    Fake({ hub = true, level = 38, worn = { [1] = 103 }, cdb = { main = "site:WARRIOR_ARMS:L20" } })
    local ns = Load()
    fakeData(ns)
    ns.Data.lists.WARRIOR_ARMS.L20 = { head = { 103 } }
    eq(#GulliMyBisList.Wants(), 0, "the L20 list has nothing better than what is worn")
    local head
    for _, w in ipairs(GulliMyBisList.Wants({ level = true })) do if w.item == 101 then head = w end end
    assert(head, "at level 38 the L40 list of the same spec counts")
    W.level = 18
    eq(#GulliMyBisList.Wants({ level = true }), 0, "back at L20 the main list's own stage")
end)

test("Wants: only what beats what the character has; with all the rest marked worse", function()
    Fake({ hub = true, worn = { [1] = 103 }, cdb = { main = REF } })
    local ns = Load()
    fakeData(ns)
    ns.Data.item[104] = { "head", 3, 30, 30, 1, nil, "Item" }
    ns.Data.lists.WARRIOR_ARMS.L40.head = { 101, 103, 104 }
    local ids = {}
    for _, w in ipairs(GulliMyBisList.Wants()) do ids[w.item] = w end
    assert(ids[101], "place 1 beats the head worn at place 2")
    eq(ids[104], nil, "place 3 does not")
    ids = {}
    local all = GulliMyBisList.Wants({ all = true })
    for _, w in ipairs(all) do ids[w.item] = w end
    eq(ids[104] and ids[104].worse, true, "with all it comes, marked worse")
    eq(ids[101].worse, nil)
    eq(ids[103], nil, "what is worn is never listed")
    eq(all[#all].worse, true, "the upgrades first")
    -- a better one in the bags: nothing under it is wanted
    W.items[101] = 1
    for _, w in ipairs(GulliMyBisList.Wants({ all = true })) do
        assert(w.item ~= 101, "an item in the bags is not listed")
        if w.slot == "head" then eq(w.worse, true, "the bags hold better") end
    end
    W.items[101] = nil
    -- worn off the list: an item of a lower item level is not better
    ns.Data.item[999] = { "head", 3, 40, 40, 1, nil, "Worn" }
    W.worn[1] = 999
    ids = {}
    for _, w in ipairs(GulliMyBisList.Wants({ all = true })) do ids[w.item] = w end
    eq(ids[101].worse, true, "item level 30 under the worn 40")
end)

test("a wanted item in the loot or a roll rings once, behind its switch", function()
    Fake({ hub = true, worn = { [1] = 103 }, cdb = { main = REF }, loot = { 101, 555 }, rolls = { [7] = 101 } })
    local ns = Load()
    fakeData(ns)
    eq(ns.Wanted(101), "head", "better than what is worn")
    eq(ns.Wanted(103), nil, "what is worn is not wanted")
    W.Fire("LOOT_READY")
    eq(W.sounds, 1, "a sound")
    eq(#W.toasts, 1, "a notice")
    eq(#W.notes, 1, "the hub's feed")
    W.Fire("START_LOOT_ROLL", 7)
    eq(W.sounds, 1, "once a minute per item")
    ns.dropAt = nil
    ns.SetPref("drop", false)
    W.Fire("START_LOOT_ROLL", 7)
    eq(W.sounds, 1, "the switch stops it")
    ns.SetPref("drop", true)
    W.items[101] = 1
    eq(ns.CheckDrop({ "|Hitem:101|h" }), 0, "carried already")
    W.items[101] = nil
    ns.Pause(true)
    eq(ns.CheckDrop({ "|Hitem:101|h" }), 0, "paused")
end)

test("two drop notices: the pick on by default, the rest of the list behind its own switch", function()
    Fake({ hub = true, cdb = { main = REF }, loot = { 103 } })
    local ns = Load()
    fakeData(ns)
    eq(ns.db.drop, true, "the pick's notice starts on")
    eq(ns.db.dropTop, false, "the rest of the list starts off")
    eq(ns.DropKind(101), "mine", "the slot's first item is the pick")
    eq(ns.DropKind(103), nil, "the second item waits for its switch")
    W.Fire("LOOT_READY")
    eq(W.sounds or 0, 0, "no sound for the rest while its switch is off")
    ns.SetPref("dropTop", true)
    eq(ns.DropKind(103), "top", "the second item with its switch on")
    W.Fire("LOOT_READY")
    eq(W.sounds, 1, "a sound for it now")
    assert(W.toasts[1].text:find("#2", 1, true), "its place on the list")
    ns.dropAt = nil
    ns.SetPref("drop", false)
    eq(ns.DropKind(101), nil, "the pick's switch stops the pick")
    eq(ns.DropKind(103), "top", "and leaves the rest")
    eq(ns.CheckDrop({ "|Hitem:101|h" }), 0, "no notice for the pick")
end)

test("a site list keeps ten items a slot, and a copy takes all ten", function()
    Fake({})
    local ns = Load()
    assert(ns.COPY_MAX >= 10 and ns.OWN_MAX >= ns.COPY_MAX, "a copy fits its own list")
    local most = 0
    for _, stages in pairs(ns.Data.lists) do
        for _, slots in pairs(stages) do
            for _, ids in pairs(slots) do if #ids > most then most = #ids end end
        end
    end
    eq(most, 10, "ten items on the longest slot")
end)

-- Sets ------------------------------------------------------------------------------------------------

-- Two small sets of our own: 9001 a tier 0 set (head 101, a ring 201) and 9002 the tier 0.5 set
-- made from it, with two head variants (501, 502: slots only from the game) and a ring.
local function fakeSets(ns)
    local D = ns.Data
    D.item[503] = { "finger", 3, 60, 0, 1, nil, "Ring of Sets" }
    D.sets = {
        { 9001, "Old Set", "t0", "WARRIOR", "plate", false, false, { 101, 201 }, { 2 } },
        { 9002, "New Set", "t05", "WARRIOR", "plate", false, 9001, { 501, 502, 503 }, { 2, 3 } },
        { 9003, "Mage Set", "t1", "MAGE", "cloth", false, false, { 101, 201 }, { 2 } },
        { 9004, "Warrior Craft", "t1", "WARRIOR", "plate", false, false, { 101, 201 }, { 2 } },
    }
    D.setSteps = { "First Quest", "Second Quest" }
    D.setStep = { [501] = 2, [502] = 2, [503] = 1 }
    D.names = { [501] = "Helm of Sets" }
end
local SET_EQUIP = { [501] = "INVTYPE_HEAD", [502] = "INVTYPE_HEAD" }

test("the data: every set has a known kind, pieces, bonus counts and a class or an armour", function()
    Fake({})
    local ns = Load()
    local D = ns.Data
    local kinds, ids, t05 = {}, {}, 0
    for _, g in ipairs(ns.SET_GROUPS) do
        assert(ns.L["SETS_" .. g[1]] ~= "SETS_" .. g[1], "no text for the group " .. g[1])
        for k in pairs(g[2]) do
            kinds[k] = true
            assert(ns.L["SET_KIND_" .. k:upper()] ~= "SET_KIND_" .. k:upper(), "no text for the kind " .. k)
        end
    end
    assert(#D.sets >= 36, "sets")
    for _, r in ipairs(D.sets) do
        assert(not ids[r[1]], "a set twice: " .. r[2])
        ids[r[1]] = r
        assert(kinds[r[3]], r[2] .. ": unknown kind " .. tostring(r[3]))
        assert(#r[8] >= 2, r[2] .. " has no pieces")
        assert(#r[9] >= 1, r[2] .. " has no bonuses")
        assert(r[4] == false or ns.ARMOR[r[4]], r[2] .. ": unknown class")
        assert(r[5] == "" or ns.ARMOR.WARRIOR[r[5]], r[2] .. ": unknown armour")
        for _, piece in ipairs(r[8]) do
            assert(D.item[piece] or D.names[piece], r[2] .. ": a piece without a name, " .. piece)
        end
        assert(r[4], r[2] .. " names no class")
    end
    for _, r in ipairs(D.sets) do
        if r[3] == "t05" then
            t05 = t05 + 1
            local from = ids[r[7]]
            assert(from and from[3] == "t0" and from[4] == r[4], r[2] .. " is made from no tier 0 set of its class")
            for _, piece in ipairs(r[8]) do
                assert(D.setSteps[D.setStep[piece]], r[2] .. ": a piece without its quest, " .. piece)
            end
        end
    end
    eq(t05, 9, "a tier 0.5 set per class")
    for _, class in ipairs(ns.CLASSES) do
        local n = 0
        for _, it in ipairs(ns.SetList(class)) do if it.set then n = n + 1 end end
        assert(n >= 3, class .. " has too few sets: " .. n)
    end
end)

test("the tier 1 sets: six raid pieces from tokens and four crafted ones, every class, raid and crafted apart", function()
    Fake({ class = "PALADIN", faction = "Horde" })
    local ns = Load()
    local D = ns.Data
    local per = {}
    for _, r in ipairs(D.sets) do
        if r[3] == "t1" then
            per[r[4]] = (per[r[4]] or 0) + 1
            local kinds = {}
            for _, piece in ipairs(r[8]) do
                local it = D.item[piece]
                assert(it and it[5], r[2] .. ": a piece without an item row, " .. piece)
                local text, kind = ns.SourceText(piece)
                kinds[kind] = (kinds[kind] or 0) + 1
                assert(text ~= "", r[2] .. ": a piece without a source line")
            end
            eq(kinds.token, 6, r[2] .. ": a raid piece for every place")
            eq(kinds.craft, 4, r[2] .. ": legs, hands, shoulders and feet crafted")
            local info = ns.SetInfo(r[1])
            eq(info.of, 6, r[2] .. ": six raid places")
            for _, g in ipairs(info.groups) do eq(#g.ids, 1, r[2] .. ": a raid place has no crafted variant") end
            local made = ns.SetInfo(-r[1])
            eq(made.kind, "t1c", r[2] .. ": the crafted set is a set of its own")
            eq(made.of, 4, r[2] .. ": four crafted places")
            eq(made.name, info.name, r[2] .. ": with the set's name")
            local chain = ns.SetChain(info)
            assert(chain and chain.token and chain.quest ~= "", r[2] .. ": the token of the first place")
        end
    end
    for _, class in ipairs(ns.CLASSES) do assert(per[class], class .. " has no tier 1 set") end
    for _, src in ipairs(D.src) do
        if src[1] == "craft" then
            assert(ns.L["PROF_" .. src[2]] ~= "PROF_" .. src[2], "no text for the trade " .. src[2])
        elseif src[1] == "token" then
            assert(D.dungeons[src[4]], "the token quest's dungeon has no name: " .. tostring(src[4]))
            assert(ns.SourcePlace ~= nil)
        end
    end
    eq(per.PALADIN, 3, "Justice comes in three")
    eq(per.DRUID, 4, "Grovekeeper comes in four")
    local got = {}
    for _, it in ipairs(ns.SetList("PALADIN")) do
        if it.head then got[#got + 1] = it.head end
    end
    eq(table.concat(got, ","), "TIER0,TIER05,TIER1,TIER1C", "tier 0, tier 0.5, tier 1 raid and crafted, nothing else")
    local n = 0
    for _, it in ipairs(ns.SetList("PALADIN")) do
        if it.set and D.sets then
            for _, r in ipairs(D.sets) do if r[1] == it.set and r[3] == "t1" then n = n + 1 end end
        end
    end
    eq(n, 3, "a Horde paladin sees the three Justice sets")
    n = 0
    for _, it in ipairs(ns.SetList("PALADIN")) do if it.set and it.set < 0 then n = n + 1 end end
    eq(n, 3, "and the three crafted Justice sets, apart")
end)

test("the sets of a class: only its own tier 0, tier 0.5 and tier 1, on either side", function()
    Fake({ class = "WARRIOR", faction = "Alliance" })
    local ns = Load()
    fakeData(ns)
    fakeSets(ns)
    local got = {}
    for _, it in ipairs(ns.SetList("WARRIOR")) do got[#got + 1] = it.head or it.set end
    eq(table.concat(got, ","), "TIER0,9001,TIER05,9002,TIER1,9004", "a warrior's sets, group by group")
    got = {}
    for _, it in ipairs(ns.SetList("MAGE")) do got[#got + 1] = it.head or it.set end
    eq(table.concat(got, ","), "TIER1,9003", "a group without a set has no head")
    ns.Data.sets[2][6] = "H"
    ns.Data.sets[#ns.Data.sets + 1] = { 9008, "PvP Set", "pvp", "WARRIOR", "plate", "A", false, { 101, 201 }, { 2 } }
    got = {}
    for _, it in ipairs(ns.SetList("WARRIOR")) do got[#got + 1] = it.head or it.set end
    eq(table.concat(got, ","), "TIER0,9001,TIER05,9002,TIER1,9004",
       "a tier set is the class's on either side, and no other kind of set shows")
end)

test("a set against what is worn: places, variants, the tier 0 piece, bonuses and the chain", function()
    Fake({ class = "WARRIOR", worn = { [11] = 503 }, items = { [503] = 1, [101] = 1 }, equip = SET_EQUIP,
           setOf = { [503] = 77 }, setNames = { [77] = "Neues Set" },
           tipLines = { [501] = { "Helm", "|cff808080(2) Set: +10 Armor.|r", "(3) Set: +5 Strength." } } })
    local ns = Load()
    fakeData(ns)
    fakeSets(ns)
    local info = ns.SetInfo(9002)
    eq(info.name, "Neues Set", "the game's name, asked through a piece")
    eq(info.of, 2, "two head variants are one place")
    eq(info.worn, 1, "the ring is worn")
    local head, ring = info.groups[1], info.groups[2]
    eq(head.code, "head", "the slot comes from the game")
    eq(#head.ids, 2, "variants")
    eq(head.id, 501, "the first variant")
    eq(head.from, 101, "made from the tier 0 helm")
    eq(head.fromHave, true, "which is in the bags")
    eq(ring.worn, true, "worn")
    eq(ring.fromHave, false, "no tier 0 ring")
    ns.SetTurn(9002, "head", 2)
    eq(ns.SetInfo(9002).groups[1].id, 502, "the next variant")
    W.items[501] = 1
    eq(ns.SetInfo(9002).groups[1].id, 501, "a carried variant wins")
    W.items[501] = nil
    ns.setPick = {}
    eq(ns.SetInfo(9002, { slots = { head = { 502 } } }).groups[1].id, 502, "the variant of the list shown")
    local b = ns.SetBonuses(info)
    eq(#b, 2, "bonuses from the tooltip")
    eq(b[1].count, 2, "count")
    eq(b[1].text, "+10 Armor.", "text without colour codes")
    eq(b[1].on, false, "one piece is not two")
    W.tipLines[501] = { "Set: +10 Armor." }
    b = ns.SetBonuses(info)
    eq(b[1].count, 2, "an active bonus takes the data's count")
    W.tipLines[501] = nil
    b = ns.SetBonuses(info)
    eq(b[1].text, "+10 Armor.", "what the game told once is kept")
    eq(ns.bonusWait, 9002, "and the game is asked again")
    ns.db.bonusLang = "deDE"
    b = ns.SetBonuses(info)
    eq(#b, 2, "the data's counts until the game shows the bonuses")
    eq(b[1].text, nil, "no text made up, none of another client language")
    local chain = ns.SetChain(info)
    eq(chain.step, 2, "the ring's quest is done, the helm's is next")
    eq(chain.quest, "Second Quest", "its quest")
    eq(chain.codes[1], "head", "its slot")
    eq(ns.SetChain(ns.SetInfo(9001)), nil, "only tier 0.5 has a chain")
    W.worn[1] = 501
    eq(ns.SetChain(ns.SetInfo(9002)), nil, "every piece is there")
    eq(ns.SetBonuses(ns.SetInfo(9002))[1].on, true, "two pieces worn")
    eq(ns.SetName(9001), "Old Set", "the English name without the game's")
end)

test("the set bonuses: no scrolling, they come by themselves and stay over a login", function()
    Fake({ class = "WARRIOR", worn = { [11] = 503 }, items = { [503] = 1 }, equip = SET_EQUIP, cdb = { main = REF } })
    local ns = Load()
    fakeData(ns)
    fakeSets(ns)
    local h, lines = ns.BonusLayout(5, 177)
    assert(h * 5 <= 177 and h >= 28, "five rows share the room")
    eq(lines, 2, "with two lines each")
    h, lines = ns.BonusLayout(3, 177)
    assert(h * 3 <= 177 and lines == 3, "three rows have room for three lines")
    h, lines = ns.BonusLayout(6, 177)
    assert(h * 6 <= 177 and lines == 2, "six rows share the room")
    h, lines = ns.BonusLayout(8, 177)
    assert(h * 8 <= 177 and lines == 1, "eight rows take one line each")
    ns.Window():Show()
    ns.ShowTab(2)
    ns.setId = 9002
    ns.Refresh()
    local _, _, _, _, sets = ns.Parts()
    local box = sets.card.bonuses
    eq(box.n, 2, "the data's counts")
    eq(box.rows[1].item.text, nil, "the game has not told yet")
    eq(ns.bonusWait, 9002, "the page waits for it")
    -- the client loads the piece: the page draws itself again
    W.tipLines[501] = { "(2) Set: +10 Armor.", "(3) Set: +5 Strength.", "(4) Set: +1.", "(5) Set: +2.", "(6) Set: +3." }
    W.Fire("TOOLTIP_DATA_UPDATE")
    W.now = W.now + 1
    W.RunTimers()
    eq(box.n, 5, "five bonuses, all shown")
    eq(box.rows[5]:IsShown(), true, "the fifth row")
    eq(box.rows[6]:IsShown(), false, "no sixth")
    eq(box.rows[1].item.text, "+10 Armor.", "its text")
    eq(ns.bonusWait, nil, "nothing to wait for")
    eq(#GulliMyBisListDB.bonus[9002], 5, "kept in the saved variables")
    -- a paused module does not listen
    ns.bonusWait = 9002
    ns.Pause(true)
    W.Fire("TOOLTIP_DATA_UPDATE")
    eq(ns.pending, nil, "paused: no refresh")
    ns.Pause(false)
    -- after a login the client has nothing loaded: the saved texts show at once
    local saved = GulliMyBisListDB
    Fake({ class = "WARRIOR", worn = { [11] = 503 }, items = { [503] = 1 }, equip = SET_EQUIP, cdb = { main = REF },
           db = saved })
    ns = Load()
    fakeData(ns)
    fakeSets(ns)
    local b = ns.SetBonuses(ns.SetInfo(9002))
    eq(#b, 5, "five bonuses from the save")
    eq(b[3].text, "+1.", "with their texts")
end)

test("a menu is a frame of the screen in the tooltip strata, never a child of the window", function()
    Fake({ class = "WARRIOR", worn = { [11] = 503 }, items = { [503] = 1 }, equip = SET_EQUIP, cdb = { main = REF } })
    local ns = Load()
    fakeData(ns)
    fakeSets(ns)
    local win = ns.Window()
    win:Show()
    ns.ShowTab(2)
    local gear, _, _, _, sets = ns.Parts()
    sets.chip._OnClick(sets.chip)
    ns.ShowTab(1)
    gear.chip._OnClick(gear.chip)
    ns.OpenAdd(gear.chip)
    eq(#ns.menus, 3, "the class menu, the list picker and the adder")
    eq(ns.MENU_STRATA, "TOOLTIP", "the strata over the hub's FULLSCREEN_DIALOG")
    for i, menu in ipairs(ns.menus) do
        eq(rawget(menu, "_parent"), UIParent, "menu " .. i .. " hangs on the screen, so the hub's levels never reach it")
        -- as in the game: a fixed strata or level ignores a change, and the first show fixed them
        local got = { fixed = true, fixedLevel = true }
        rawset(menu, "SetFrameStrata", function(_, v) if not got.fixed then got.strata = v end end)
        rawset(menu, "SetFixedFrameStrata", function(_, v) got.fixed = v end)
        rawset(menu, "SetFrameLevel", function(_, v) if not got.fixedLevel then got.level = v end end)
        rawset(menu, "SetFixedFrameLevel", function(_, v) got.fixedLevel = v end)
        rawset(menu, "SetScale", function(_, v) got.scale = v end)
        rawset(win, "GetEffectiveScale", function() return 0.9 end)
        rawset(UIParent, "GetEffectiveScale", function() return 0.6 end)
        menu._OnShow(menu)
        eq(got.strata, "TOOLTIP", "menu " .. i .. " over every window on each show")
        eq(got.fixed, true, "and nothing moves its strata")
        eq(got.level, ns.MENU_LEVEL, "at its own level")
        eq(got.fixedLevel, true, "which stays")
        assert(math.abs(got.scale - 1.5) < 1e-9, "at the window's own scale")
    end
    -- the window going away closes them, since they are no longer its children
    local hidden = 0
    for _, menu in ipairs(ns.menus) do rawset(menu, "Hide", function() hidden = hidden + 1 end) end
    win._OnHide(win)
    eq(hidden, 3, "all three close with the window")
end)

test("the sets page: a class's list, the chosen set and its pieces on the list", function()
    Fake({ class = "WARRIOR", worn = { [11] = 503 }, items = { [503] = 1 }, equip = SET_EQUIP, cdb = { main = REF } })
    local ns = Load()
    fakeData(ns)
    fakeSets(ns)
    ns.Window():Show()
    ns.ShowTab(2)
    local _, _, _, _, sets = ns.Parts()
    eq(ns.ShownSet(), 9001, "the class's first set")
    ns.setId = 9002
    ns.Refresh()
    eq(sets.info.id, 9002, "the chosen set")
    eq(sets.card.rows[1]:IsShown(), true, "a piece")
    eq(sets.card.rows[3]:IsShown(), false, "two places")
    eq(sets.card.chain:IsShown(), true, "the chain's step")
    eq(sets.card.add:IsEnabled(), true, "the card's own button, since the window has no footer")
    assert(ns.PieceLine(sets.info.groups[1]):find("Item101"), "a tier 0.5 piece names the tier 0 one")
    eq(ns.AddShownSet(), 1, "the helm goes on the list, the worn ring does not")
    local mine = ns.MainRef()
    assert(mine:find("^own:"), "into the own copy of the site list")
    local head = ns.Resolve(mine).slots.head
    eq(head[#head], 501, "at the end of its slot")
    eq(ns.AddShownSet(), 0, "not twice")
    ns.PickSetClass("MAGE")
    eq(ns.ShownSet(), 9003, "another class")
    ns.Refresh()
    eq(sets.card.add:IsEnabled(), false, "another class's set cannot go on the list")
    eq(ns.AddShownSet(), 0, "and does not")
    eq(not rawget(ns.Window(), "footer"), true, "the window has no footer on any page")
end)

-- Stats: hit, crit, attack power or spell damage, healing -------------------------------------------

-- Worn: head 103, ring 203, main 302, off 401 (inventory slots 1, 11, 16, 17).
local STATS = {
    [101] = { ITEM_MOD_STRENGTH_SHORT = 20, ITEM_MOD_HIT_RATING_SHORT = 10 },
    [103] = { ITEM_MOD_STRENGTH_SHORT = 10 },
    [201] = { ITEM_MOD_AGILITY_SHORT = 20 },
    [202] = { ITEM_MOD_CRIT_RATING_SHORT = 14 },
    [301] = { ITEM_MOD_STRENGTH_SHORT = 30 },
    [302] = { ITEM_MOD_STRENGTH_SHORT = 10 },
    [401] = { ITEM_MOD_STRENGTH_SHORT = 5 },
}
local function statOf(sum, key) for _, st in ipairs(sum.stats) do if st.key == key then return st end end end
local function keys(sum)
    local t = {}
    for i, st in ipairs(sum.stats) do t[i] = st.key end
    return table.concat(t, ",")
end

test("stats: a warrior's hit, crit and attack power now and with the list, through the game's conversions", function()
    Fake({ worn = { [1] = 103, [11] = 203, [16] = 302, [17] = 401 }, stats = STATS,
           char = { hit = 2, crit = 10.5, ap = 900, heal = 0 } })
    local ns = Load()
    fakeData(ns)
    local sum = ns.StatSummary(ns.Resolve(REF))
    eq(sum.kind, "melee", "kind")
    eq(keys(sum), "hit,crit,ap", "no healing without healing")
    eq(statOf(sum, "hit").now, 2, "hit now")
    eq(statOf(sum, "hit").gain, 1, "the head's +1% hit")
    eq(statOf(sum, "hit").cap, ns.HIT_CAP.melee, "a cap for hit")
    eq(statOf(sum, "crit").gain, 2, "20 agility is 1%, and a ring's 1%")
    eq(statOf(sum, "ap").now, 900, "attack power now")
    eq(statOf(sum, "ap").gain, 60, "10 and 20 strength more, two AP each; the off hand stays")
    eq(sum.items.ap[1].id, 301, "the biggest change first")
    eq(sum.items.ap[1].gain, 60, "the main hand against the worn one")
    local total = 0
    for _, it in ipairs(sum.items.ap) do total = total + it.gain end
    eq(total, 60, "the items add up to the change")
    -- the list takes a two-hander: the off hand comes off
    Fake({ worn = { [1] = 103, [11] = 203, [16] = 302, [17] = 401 }, stats = STATS, char = { ap = 900 } })
    ns = Load()
    fakeData(ns, true)
    eq(statOf(ns.StatSummary(ns.Resolve(REF)), "ap").gain, 50, "the worn off hand's 5 strength go")
end)

test("stats: which stats a spec shows, healing only where it says more", function()
    Fake({ class = "PRIEST", char = { shit = 3, scrit = 6, sd = 200, heal = 200 } })
    local ns = Load()
    eq(ns.StatKind("PRIEST_SHADOW"), "spell", "shadow")
    eq(ns.StatKind("PRIEST_HOLY"), "heal", "holy")
    eq(ns.StatKind("HUNTER_MARKSMANSHIP"), "ranged", "hunter")
    eq(ns.StatKind("HUNTER_SURVIVALMELEE"), "melee", "melee hunter")
    eq(ns.StatKind("PALADIN_SHOCKADIN"), "spell", "shockadin")
    for _, s in ipairs(ns.Data.specs) do assert(ns.STAT_ORDER[ns.StatKind(s[1])], s[1]) end
    eq(keys(ns.StatSummary(ns.Resolve("site:PRIEST_SHADOW:PRE"))), "hit,crit,sd", "healing equal to damage: not shown")
    W.char.heal = 260
    eq(keys(ns.StatSummary(ns.Resolve("site:PRIEST_SHADOW:PRE"))), "hit,crit,sd,heal", "more healing: shown")
    eq(keys(ns.StatSummary(ns.Resolve("site:PRIEST_HOLY:PRE"))), "crit,heal,sd", "a healer")
    W.char.sd = 0
    W.stats = {}
    ns.itemStats = {}
    ns.Data.enchEffect = {} -- the list's enchants give some
    eq(keys(ns.StatSummary(ns.Resolve("site:PRIEST_HOLY:PRE"))), "crit,heal", "a healer without spell damage")
    -- the best school: +shadow damage counts for a shadow priest
    W.char.schools = { [6] = 150 }
    eq(ns.StatNow("spell").sd, 150, "the best school")
    -- a melee list with healing on it shows healing too
    W.char.heal = 30
    eq(keys(ns.StatSummary(ns.Resolve("site:WARRIOR_FURY:PRE"))), "hit,crit,ap,heal", "healing as the fifth")
end)

test("stats: WoW Forever's own keys, one hit and crit for all, school damage for the spec's school", function()
    -- a shadow priest swaps a +1% crit, 68 spell power blade for one with +88 Shadow damage
    Fake({ class = "PRIEST", worn = { [16] = 302 }, char = { shit = 1, scrit = 6, schools = { [6] = 268, [3] = 200 } },
           stats = { [302] = { ITEM_MOD_SPELL_POWER_SHORT = 68, ITEM_MOD_CRIT_CHANCE_SHORT = 14 },
                     [301] = { ITEM_MOD_SHADOW_DAMAGE_SHORT = 88, ITEM_MOD_HIT_CHANCE_SHORT = 10 } } })
    local ns = Load()
    eq(ns.StatOfKey("ITEM_MOD_SHADOW_DAMAGE_SHORT"), "school6", "shadow damage by its words")
    eq(ns.StatOfKey("ITEM_MOD_FIRE_RESISTANCE_SHORT"), nil, "a resistance is no damage")
    eq(ns.StatOfKey("ITEM_MOD_CRIT_CHANCE_SHORT"), "crit", "crit chance")
    eq(ns.StatOfKey("ITEM_MOD_HEALING_DONE_SHORT"), "heal", "healing")
    eq(ns.StatOfKey("ITEM_MOD_STAMINA_SHORT"), nil, "not shown")
    ns.Data.item[301], ns.Data.item[302] = { "mh", 3, 30, 30, 1, nil, "New" }, { "mh", 3, 30, 30, 1, nil, "Old" }
    ns.Data.lists.PRIEST_SHADOW.PRE = { main = { 301 } }
    local sum = ns.StatSummary(ns.Resolve("site:PRIEST_SHADOW:PRE"))
    eq(statOf(sum, "sd").now, 268, "shadow, not the best school by chance")
    eq(statOf(sum, "sd").gain, 88 - 68, "the new blade's shadow damage counts, the old one's spell power goes")
    eq(statOf(sum, "crit").gain, -1, "the old blade's crit counts for spells too")
    eq(statOf(sum, "hit").gain, 1, "one hit for all")
    eq(statOf(sum, "hit").cap, 17 - 5, "17% for spells, less Shadow Focus, which the game's number leaves out")
    eq(statOf(sum, "hit").talentSchool, 6, "the talent is for Shadow only")
    eq(ns.HIT_CAP.melee, 8, "8% for attacks")
    -- a fire mage gets nothing from shadow damage
    ns.Data.lists.MAGE_FIRE.PRE = { main = { 301 } }
    eq(statOf(ns.StatSummary(ns.Resolve("site:MAGE_FIRE:PRE")), "sd").gain, -68, "another school's damage is not counted")
end)

test("stats: each spec's hit cap, talents and schools from the WoW Forever guides", function()
    Fake({ class = "MAGE", char = { shit = 3, scrit = 6, schools = { [5] = 300, [3] = 120, [7] = 100 } } })
    local ns = Load()
    local function hit(spec) return statOf(ns.StatSummary(ns.Resolve("site:" .. spec .. ":PRE")), "hit") end
    -- every caster spec needs 17% in all, every attack spec 8%
    for _, sp in ipairs(ns.Data.specs) do
        local kind = ns.StatKind(sp[1])
        local h = hit(sp[1])
        if kind == "heal" then
            eq(h, nil, sp[1] .. ": a heal never misses, no hit shown")
        else
            local t = ns.SPEC_HIT[sp[1]]
            local want = ns.HIT_CAP[kind] - ((t and t[2]) and t[1] or 0)
            eq(h.cap, want, sp[1] .. ": the cap")
            eq(ns.HIT_CAP[kind], kind == "spell" and 17 or 8, sp[1] .. ": 17 or 8")
        end
        local sc = ns.SPEC_SCHOOL[sp[1]]
        if kind == "spell" and sp[1] ~= "PALADIN_SHOCKADIN" then assert(sc and #sc > 0, sp[1] .. " has a school") end
    end
    -- a frost mage: Frost damage is its spell damage, Precision is in the game's number
    local sum = ns.StatSummary(ns.Resolve("site:MAGE_FROST:PRE"))
    eq(statOf(sum, "sd").now, 300, "frost spell damage")
    eq(statOf(sum, "hit").cap, 17, "Precision counts for every spell: the full 17")
    eq(statOf(sum, "hit").talent, 6, "Precision 6%")
    eq(statOf(ns.StatSummary(ns.Resolve("site:MAGE_FIRE:PRE")), "sd").now, 120, "fire for a fire mage")
    -- destruction is a Fire caster in WoW Forever, Balance the best of Arcane and Nature
    eq(ns.SPEC_SCHOOL.WARLOCK_DESTRUCTION[1], 3, "destruction: fire first")
    eq(statOf(ns.StatSummary(ns.Resolve("site:WARLOCK_DESTRUCTION:PRE")), "sd").now, 120, "fire, not frost")
    W.char.schools[4] = 140
    eq(statOf(ns.StatSummary(ns.Resolve("site:DRUID_BALANCE:PRE")), "sd").now, 140, "balance: nature over arcane")
    -- an item's damage of one school counts when it is any of the spec's schools
    eq(ns.StatValue("spell", { school4 = 30 }, ns.SPEC_SCHOOL.DRUID_BALANCE).sd, 30, "+nature damage for balance")
    eq(ns.StatValue("spell", { school5 = 30 }, ns.SPEC_SCHOOL.DRUID_BALANCE).sd, 0, "+frost damage is not")
    -- two weapons: a note for the white hits
    eq(hit("ROGUE_COMBAT").dual, ns.DUAL_CAP, "dual wield")
    eq(hit("WARRIOR_ARMS").dual, nil, "a two-hander")
    -- feral attack power counts only for a feral druid
    eq(ns.StatOfKey("ITEM_MOD_FERAL_ATTACK_POWER_SHORT"), "fap", "feral attack power")
    eq(ns.StatValue("melee", { fap = 100 }, nil, true).ap, 100, "for a feral druid")
    eq(ns.StatValue("melee", { fap = 100 }).ap, 0, "not for anyone else")
end)

test("stats: an item not loaded yet waits, a value the game hides shows as unknown", function()
    Fake({ worn = { [1] = 103 }, stats = STATS, notLoaded = { [101] = true }, char = {} })
    local ns = Load()
    fakeData(ns)
    W.char.hit = W.SECRET
    local sum = ns.StatSummary(ns.Resolve(REF))
    eq(sum.wait, true, "waits for the head")
    eq(statOf(sum, "hit").now, nil, "a hidden value is no number")
    assert(ns.StatCell(statOf(sum, "hit")):find("?", 1, true), "the cell says it does not know")
    W.notLoaded[101] = nil
    sum = ns.StatSummary(ns.Resolve(REF))
    eq(sum.wait, false, "loaded")
    eq(statOf(sum, "ap").gain, 20 + 60 + 10, "now counted: head, main and off hand against nothing")
end)

test("stats: the bar beside the page tabs, only on the Gear page, with the cap in the tooltip", function()
    Fake({ worn = { [1] = 103, [11] = 203, [16] = 302, [17] = 401 }, stats = STATS,
           char = { hit = 2, crit = 10.5, ap = 900 } })
    local ns = Load()
    fakeData(ns)
    ns.Window():Show()
    ns.ShowTab(1)
    ns.StatRoom = function() return 500 end   -- the fake frames have no real widths
    ns.ViewList("WARRIOR_ARMS", "L40")
    local bar = ns.StatBar()
    eq(bar:IsShown(), true, "on the Gear page")
    eq(bar.shown, 3, "three stats")
    local cell = bar.cells[1].text:GetText()
    assert(cell:find("3.0%", 1, true), "hit as it will be: 2% now and 1% more")
    assert(cell:find("(+1.0)", 1, true), "the change in brackets")
    assert(cell:find("Art\\Up", 1, true), "an arrow up")
    -- each way a stat can go: up green, down red, the same plain
    local up, down, same = ns.StatResult("ap", 900, 60), ns.StatResult("ap", 900, -40), ns.StatResult("ap", 900, 0)
    assert(up:find("960", 1, true) and up:find("(+60)", 1, true) and up:find("Up", 1, true), "up: " .. up)
    assert(up:find(ns.Skin.Hex(ns.Skin.GOOD), 1, true), "up is green")
    assert(down:find("860", 1, true) and down:find("(-40)", 1, true) and down:find("Down", 1, true), "down: " .. down)
    assert(down:find(ns.Skin.Hex(ns.Skin.BAD), 1, true), "down is red")
    assert(same:find("900", 1, true) and not same:find("(", 1, true) and not same:find("|T", 1, true), "same: " .. same)
    eq(ns.StatResult("crit", 10.5, -0.5):find("10.0%", 1, true) ~= nil, true, "a percent stat falls")
    local lines = ns.StatTipLines(bar.cells[1].sum, bar.cells[1].st)
    local capped
    for _, l in ipairs(lines) do if l[1] == ns.L.STATS_CAP:format("8%") then capped = l[2] end end
    assert(capped and capped:find(ns.L.STATS_CAP_LEFT:format("5.0%"), 1, true), "the cap line: 3% of 8%")
    ns.ShowTab(2)
    eq(bar:IsShown(), false, "not on the Sets page")
    ns.ShowTab(1)
    eq(bar:IsShown(), true, "back on Gear")
    -- too narrow a row: the last stats give way
    ns.PaintStats(bar, ns.Shown(), -1)
    eq(bar.shown, 0, "nothing fits")
end)


test("stats: WoW Forever's ratings on gear are converted by the game, not read as percent", function()
    -- the owner's report: +81% hit where gear gives 8.1%; a priest's robe of +1% crit is 14 rating
    Fake({ class = "PRIEST", worn = { [16] = 302 }, char = { scrit = 5.4, sd = 200, heal = 500 },
           stats = { [302] = { ITEM_MOD_SPELL_HEALING_DONE_SHORT = 127, ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 42 },
                     [301] = { ITEM_MOD_SPELL_HEALING_DONE_SHORT = 135, ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 45,
                               ITEM_MOD_CRIT_RATING_SHORT = 14 } } })
    local ns = Load()
    ns.Data.item[301], ns.Data.item[302] = { "mh", 3, 30, 30, 1, nil, "New" }, { "mh", 3, 30, 30, 1, nil, "Old" }
    ns.Data.lists.PRIEST_HOLY.PRE = { main = { 301 } }
    local sum = ns.StatSummary(ns.Resolve("site:PRIEST_HOLY:PRE"))
    eq(statOf(sum, "crit").gain, 1, "14 crit rating is 1%")
    eq(statOf(sum, "heal").gain, 8, "the main hand counts: 135 against 127")
    eq(statOf(sum, "sd").gain, 3, "and its damage")
    eq(ns.StatValue("melee", { hit = 81 }).hit, 8.1, "81 hit rating is 8.1%")
    -- a client without the conversion and without a rating of its own reads the number as percent
    GetCombatRatingBonusForCombatRatingValue = nil
    eq(ns.StatValue("melee", { hit = 1 }).hit, 1, "classic rule")
end)

test("stats: an item the client loads later is counted once it is there, not kept as empty", function()
    Fake({ worn = { [1] = 103 }, stats = STATS, notLoaded = { [101] = true }, char = { ap = 900 } })
    local ns = Load()
    fakeData(ns)
    local first = ns.StatSummary(ns.Resolve(REF))
    eq(first.wait, true, "waits")
    eq(ns.itemStats[101], nil, "the empty answer is not kept")
    W.notLoaded[101] = nil
    local again = ns.StatSummary(ns.Resolve(REF))
    eq(again.wait, false, "loaded")
    eq(statOf(again, "hit").gain, 1, "its hit counts now")
end)

-- A paladin tank's list of two set pieces (set 2108: +7 defense at 2, 1.2% expertise at 4).
local function setList(ns, opts)
    local D = ns.Data
    for id = 901, 906 do D.item[id] = { "head", 3, 30, 30, 1, nil, "Piece" } end
    D.lists.PALADIN_PROTECTION.PRE = opts.slots
    D.ench.PALADIN_PROTECTION = { PRE = opts.ench or {} }
    return ns.StatSummary(ns.Resolve("site:PALADIN_PROTECTION:PRE"))
end

test("stats: the set bonuses the list completes and breaks, pieces kept counted too", function()
    local SETS = { [901] = 2108, [902] = 2108, [903] = 2108, [904] = 2108, [905] = 124, [906] = 124 }
    -- one piece worn, one more from the list: +7 defense comes
    Fake({ class = "PALADIN", worn = { [1] = 901 }, setOf = SETS, char = { def = 400 }, setNames = { [2108] = "Justice" } })
    local ns = Load()
    local sum = setList(ns, { slots = { head = { 901 }, shoulder = { 902 } } })
    eq(statOf(sum, "def").gain, 7, "two pieces with the list")
    eq(sum.items.def[1].set, 2108, "the set is named")
    eq(sum.items.def[1].was .. ">" .. sum.items.def[1].pieces, "1>2", "from one piece to two")
    local lines, found = ns.StatTipLines(sum, statOf(sum, "def")), false
    for _, l in ipairs(lines) do if l[1] and l[1]:find(ns.L.STATS_SET:format("Justice", 1, 2), 1, true) then found = true end end
    assert(found, "the tooltip says which set")
    -- both worn already: the game's number has it, nothing changes
    W.worn = { [1] = 901, [3] = 902 }
    eq(statOf(setList(ns, { slots = { head = { 901 }, shoulder = { 902 } } }), "def").gain, 0, "already in the number now")
    -- the list takes a piece of another set off: the +3 of Deathbone goes, the +7 comes
    W.worn = { [1] = 905, [3] = 906 }
    sum = setList(ns, { slots = { head = { 901 }, shoulder = { 902 } } })
    eq(statOf(sum, "def").gain, 4, "+7 and -3")
    -- four pieces: the 2 and the 4 piece bonus, the 4 piece one is expertise
    W.worn = {}
    sum = setList(ns, { slots = { head = { 901 }, shoulder = { 902 }, chest = { 903 }, legs = { 904 } } })
    eq(statOf(sum, "def").gain, 7, "still +7")
    assert(math.abs(statOf(sum, "exp").gain - 1.2) < 1e-6, "1.2% expertise at four")
    -- one piece in both slots of a pair counts once
    sum = setList(ns, { slots = { finger1 = { 901 }, finger2 = { 901 } } })
    eq(statOf(sum, "def").gain, 0, "one item is one piece")
    -- a piece the client has not loaded: said, and asked again once it is there
    local real = C_Item.GetItemInfo
    C_Item.GetItemInfo = function(id) if id ~= 903 then return real(id) end end
    ns = Load()
    sum = setList(ns, { slots = { head = { 901 }, chest = { 903 } } })
    eq(sum.wait, true, "still loading")
    C_Item.GetItemInfo = real
    sum = setList(ns, { slots = { head = { 901 }, chest = { 903 } } })
    eq(sum.wait, false, "loaded")
    eq(statOf(sum, "def").gain, 7, "and counted")
end)

test("stats: the list's enchants and armor kits against the ones worn, and what stays", function()
    -- spells: 1306907 Wild Leather Armor Kit (+4 defense), 1248665 Superior Deflection (+9 defense);
    -- effects: 8719 the kit, 923 Deflection (+7 defense)
    local KIT, DEFL = { 1306907, "Wild Leather Armor Kit", "kit" }, { 1248665, "Enchant Bracer - Superior Deflection", "ench" }
    Fake({ class = "PALADIN", worn = { [5] = 903, [9] = 904 }, char = { def = 400 } })
    local ns = Load()
    local slots = { chest = { 903 }, wrist = { 904 } }
    local function gain(enchanted, ench, s)
        W.enchanted = enchanted
        local sum = setList(ns, { slots = s or slots, ench = ench })
        return statOf(sum, "def").gain, sum
    end
    local g, sum = gain({}, { chest = KIT, wrist = DEFL })
    eq(g, 13, "a kit and an enchant that are missing")
    eq(#sum.items.def, 1, "one row for all of them")
    assert(sum.items.def[1].ench, "the enchants' row")
    eq(gain({ [5] = 8719 }, { chest = KIT, wrist = DEFL }), 9, "the kit is on already")
    eq(gain({ [9] = 923 }, { wrist = DEFL }), 2, "+9 in place of +7")
    eq(gain({ [9] = 923 }, {}), 0, "the list names none: the worn one stays")
    eq(gain({ [9] = 923 }, {}, { wrist = { 901 } }), 0, "and goes over to the list's item")
    eq(gain({ [9] = 99999 }, { wrist = DEFL }), 0, "an enchant nobody knows: the slot stays as it is")
    eq(gain({}, { finger1 = DEFL }), 0, "no item in the slot, no enchant")
    -- the player's "no enchant" on an own list takes the worn one off
    W.enchanted = { [9] = 923 }
    setList(ns, { slots = { wrist = { 904 } } })
    local ref = ns.CopyList("site:PALADIN_PROTECTION:PRE")
    ns.SetEnchant(ref, "wrist", false)
    eq(statOf(ns.StatSummary(ns.Resolve(ref)), "def").gain, -7, "no enchant")
end)

test("stats: a weapon enchant counts only on an item that can carry it", function()
    local SPELL2H = { 1219580, "Enchant 2H Weapon - Spellblasting", "ench" }  -- +65 spell power
    local function sd(equip, worn, enchanted, ench)
        Fake({ class = "PALADIN", worn = worn, enchanted = enchanted, equip = equip })
        local ns = Load()
        return statOf(setList(ns, { slots = { main = { 901 } }, ench = ench }), "sd").gain
    end
    eq(sd({ [901] = "INVTYPE_2HWEAPON" }, {}, {}, { main = SPELL2H }), 65, "a two-hander takes it")
    eq(sd({ [901] = "INVTYPE_WEAPON" }, {}, {}, { main = SPELL2H }), 0, "a one-hander does not")
    local both = { [901] = "INVTYPE_WEAPON", [902] = "INVTYPE_2HWEAPON" }
    eq(sd(both, { [16] = 902 }, { [16] = 7662 }), -65, "the worn staff's enchant goes with the staff")
    both[901] = "INVTYPE_2HWEAPON"
    eq(sd(both, { [16] = 902 }, { [16] = 7662 }), 0, "another staff can have it")
end)

test("stats: set and enchant numbers of the data, one hit for all, weapon and spell crit apart", function()
    Fake({})
    local ns = Load()
    for spec, stages in pairs(ns.Data.ench) do for stage, slots in pairs(stages) do for slot, e in pairs(slots) do
        local effect = ns.Data.enchEffect[e[1]]
        assert(effect and ns.EnchantStats(effect), "the enchant " .. e[1] .. " of " .. spec .. " " .. stage .. " " .. slot)
    end end end
    eq(ns.SetBonusStats(2108, 1).pct, nil, "nothing at one piece")
    eq(ns.SetBonusStats(2108, 2).pct.def, 7, "the paladin's tier 1 tank set")
    eq(ns.SetBonusStats(999999, 8).pct, nil, "a set without a stat bonus")
    -- Blood Tiger Harness: +1% weapon crit and +1% spell crit at two
    local tiger = ns.SetBonusStats(442, 2)
    eq(ns.StatValue("melee", tiger).crit, 1, "weapon crit alone")
    eq(ns.StatValue("spell", tiger).crit, 1, "spell crit alone")
    eq(ns.StatValue("spell", ns.EnchantStats(8720)).crit, 0, "a scope is for ranged only")
    eq(ns.StatValue("ranged", ns.EnchantStats(8720)).crit, 2, "2% ranged crit")
    eq(ns.StatValue("melee", ns.SetBonusStats(143, 2)).hit, 2, "Devilsaur: 2% hit, not a rating")
    eq(ns.StatOfKey("ITEM_MOD_EXPERTISE_RATING_SHORT"), "exp", "expertise on an item")
    eq(ns.StatValue("melee", { exp = 15 }, nil, nil, true).exp, 1.5, "10 rating a percent")
end)

test("stats: tanks see their defense first, with the raid boss cap", function()
    Fake({ worn = { [1] = 103 }, char = { hit = 2, crit = 5, ap = 900, def = 400, defMod = 20 },
           stats = { [103] = { ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 5 },
                     [101] = { ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 15, ITEM_MOD_HIT_RATING_SHORT = 10 } } })
    local ns = Load()
    for spec in pairs(ns.TANK) do assert(ns.Data.lists[spec], "a tank spec of the data: " .. spec) end
    ns.Data.item[101], ns.Data.item[103] = { "head", 3, 30, 30, 1, nil, "New" }, { "head", 3, 30, 30, 1, nil, "Old" }
    ns.Data.lists.WARRIOR_PROTECTION.PRE = { head = { 101 } }
    local sum = ns.StatSummary(ns.Resolve("site:WARRIOR_PROTECTION:PRE"))
    eq(keys(sum), "def,exp,hit,crit,ap", "defense first, then expertise")
    eq(statOf(sum, "def").now, 420, "skill and what gear and talents add")
    eq(statOf(sum, "def").gain, 10, "15 against 5")
    eq(statOf(sum, "def").cap, 440, "uncrittable at 440")
    eq(ns.StatOfKey("ITEM_MOD_DEFENSE_SKILL_SHORT"), "def", "defense by its words")
    local lines = ns.StatTipLines(sum, statOf(sum, "def"))
    local capped
    for _, l in ipairs(lines) do if l[1] == ns.L.STATS_DEF_CAP:format("440") then capped = l[2] end end
    assert(capped and capped:find(ns.L.STATS_CAP_LEFT:format("10"), 1, true), "10 to go")
    eq(ns.StatNumber("def", 430), "430", "a whole number, no percent")
    -- expertise: the character window's percent, the dodge cap and where parries end
    W.char.exp = 2.5
    sum = ns.StatSummary(ns.Resolve("site:WARRIOR_PROTECTION:PRE"))
    eq(statOf(sum, "exp").now, 2.5, "expertise now")
    local text = ""
    for _, l in ipairs(ns.StatTipLines(sum, statOf(sum, "exp"))) do text = text .. tostring(l[1]) .. tostring(l[2]) .. "\n" end
    assert(text:find(ns.L.STATS_EXP_HOW, 1, true), "what it does")
    eq(statOf(sum, "exp").cap, nil, "no number to reach")
    -- a paladin tank: spell damage in place of attack power, the Holy one, and never healing
    W.char.heal, W.char.schools = 300, { [2] = 55 }
    ns.Data.lists.PALADIN_PROTECTION.PRE = { head = { 101 } }
    ns.Data.ench.PALADIN_PROTECTION = { PRE = { head = { 1213622, "Enchant Gloves - Holy Power", "ench" } } }
    sum = ns.StatSummary(ns.Resolve("site:PALADIN_PROTECTION:PRE"))
    eq(keys(sum), "def,exp,hit,crit,sd", "a paladin tank")
    eq(statOf(sum, "sd").now, 55, "Holy damage now")
    eq(statOf(sum, "sd").gain, 20, "+20 Holy damage counts")
    eq(ns.StatFull("melee", "sd"), ns.L.STAT_SD, "its full name")
    eq(keys(ns.StatSummary(ns.Resolve("site:WARRIOR_PROTECTION:PRE"))), "def,exp,hit,crit,ap", "no healing for a warrior tank")
    W.char.heal = 0
    -- other specs see no defense
    ns.Data.lists.WARRIOR_ARMS.PRE = { head = { 101 } }
    eq(keys(ns.StatSummary(ns.Resolve("site:WARRIOR_ARMS:PRE"))), "hit,crit,ap", "an arms warrior")
    -- the tank's five stats on a narrow row drop the brackets before a stat gives way
    ns.Window():Show()
    ns.ShowTab(1)
    ns.ViewList("WARRIOR_PROTECTION", "PRE")
    local bar = ns.StatBar()
    ns.PaintStats(bar, ns.Shown(), 40)   -- the fake texts have no width: four gaps are 64
    eq(bar.compact, true, "compact cells")
    assert(not bar.cells[1].text:GetText():find("(", 1, true), "no change in brackets")
    ns.PaintStats(bar, ns.Shown(), 500)
    eq(bar.compact, false, "room enough: the changes show")
    eq(bar.shown, 5, "all five")
end)

test("the tooltip event is heard only while a set waits for its bonus texts", function()
    Fake({ class = "WARRIOR", worn = { [11] = 503 }, items = { [503] = 1, [101] = 1 }, equip = SET_EQUIP,
           setOf = { [503] = 77 }, setNames = { [77] = "Neues Set" },
           tipLines = { [501] = { "Helm", "(2) Set: +10 Armor." } } })
    local ns = Load()
    fakeData(ns)
    fakeSets(ns)
    eq(ns.ListeningTips(), false, "nothing waits after the login")
    W.tipLines[501] = nil
    ns.db.bonus = {}
    ns.SetBonuses(ns.SetInfo(9002))
    eq(ns.bonusWait, 9002, "the set waits")
    eq(ns.ListeningTips(), true, "so the tooltips are heard")
    W.tipLines[501] = { "Helm", "(2) Set: +10 Armor." }
    ns.SetBonuses(ns.SetInfo(9002))
    eq(ns.bonusWait, nil, "the texts came")
    eq(ns.ListeningTips(), false, "and the tooltips are not heard any more")
end)


-- The redesign of 2026-12-12: two versions in a copy, own enchants, notices from both --------------

-- Pre-raid and Realistic lists of our own: 103 is only on the Realistic one's head.
local function fakeTwo(ns)
    fakeData(ns)
    local D = ns.Data
    D.lists.WARRIOR_ARMS.PRE = { head = { 101, 102 }, finger1 = { 201 }, main = { 302 } }
    D.lists.WARRIOR_ARMS.REAL = { head = { 103, 101 }, finger1 = { 202 }, main = { 302 } }
    for spec in pairs(D.ench) do D.ench[spec] = nil end
    D.ench.WARRIOR_ARMS = { PRE = { head = { 15397, "Lesser Arcanum of Voracity", "arcanum" },
                                    main = { 20034, "Enchant Weapon - Crusader", "ench" } },
                            REAL = { head = { 15397, "Lesser Arcanum of Voracity", "arcanum" } } }
    D.ench.WARRIOR_FURY = { PRE = { main = { 13898, "Enchant Weapon - Fiery Weapon", "ench" } } }
    D.ench.MAGE_FROST = { PRE = { main = { 22749, "Enchant Weapon - Spell Power", "ench" } } }
end
local PRE, REAL = "site:WARRIOR_ARMS:PRE", "site:WARRIOR_ARMS:REAL"

test("Copy to mine takes both versions, and the Realistic switch works on the copy", function()
    Fake({ faction = "Alliance" })
    local ns = Load()
    fakeTwo(ns)
    local ref = ns.CopyList(REAL)
    local list = ns.Resolve(ref)
    eq(list.two, true, "a copy of two versions")
    eq(list.stage, "REAL", "copied from the Realistic list, it shows that one")
    eq(table.concat(list.slots.head, ","), "103,101", "the Realistic items")
    eq(table.concat(ns.Resolve(ref, true).slots.head, ","), "101", "the other version: pre-raid, without the Horde item")
    eq(ns.SetOwnReal(ref, false), true, "the switch")
    eq(ns.Resolve(ref).stage, "PRE", "now the pre-raid version")
    eq(table.concat(ns.Resolve(ref).slots.head, ","), "101", "its items")
    -- an edit goes into the version shown only
    eq(ns.OwnAdd(ref, "head", 302), true, "added to the pre-raid version")
    eq(table.concat(ns.Resolve(ref).slots.head, ","), "101,302", "there")
    ns.SetOwnReal(ref, true)
    eq(table.concat(ns.Resolve(ref).slots.head, ","), "103,101", "the Realistic version is as it was")
    -- a copy of the copy keeps both
    local again = ns.CopyList(ref)
    eq(ns.Resolve(again).two, true, "both versions again")
    eq(ns.Resolve(again).stage, "REAL", "and what its switch showed")
    -- a level list has one version, and its copy no switch
    local one = ns.CopyList(REF)
    eq(ns.Resolve(one).two, nil, "one version")
    eq(ns.Resolve(one, true), nil, "no other version")
    eq(ns.SetOwnReal(one, true), false, "no switch for it")
    -- My target from either site version lands in the same copy, on that version
    eq(ns.OwnFor(PRE), ns.OwnFor(REAL), "one copy for both site versions")
    -- the site's change of either version is told
    ns.AckNews(ref)
    eq(#ns.SiteChanges(ref), 0, "nothing new")
    ns.Data.lists.WARRIOR_ARMS.REAL.finger1 = { 201, 202 }
    local ch = ns.SiteChanges(ref)
    eq(#ch, 1, "one change")
    eq(ch[1].stage, "REAL", "of the Realistic version"); eq(ch[1].slot, "finger1", "its slot")
    eq(ch[1].was, 202, "what was first"); eq(ch[1].now, 201, "what is first now")
    ns.AckNews(ref)
    eq(#ns.SiteNews(ref), 0, "seen")
end)

test("an own list saved by an older version, or broken, still opens", function()
    Fake({ db = { own = { [1] = { name = "Old", spec = "WARRIOR_ARMS", stage = "L40", slots = { head = { 101 } },
                                  from = REF, snap = { head = 101 } },
                          [2] = { name = "Bad", spec = "WARRIOR_ARMS", stage = "L40", slots = "x", ench = 5, snap = 7 },
                          [3] = "junk" }, ownNext = 4 } })
    local ns = Load()
    fakeTwo(ns)
    local old = ns.Resolve("own:1")
    eq(old.two, nil, "one version, as saved")
    eq(table.concat(old.slots.head, ","), "101", "its items")
    eq(ns.Enchant(old, "head"), nil, "the L40 lists have no enchant")
    eq(#ns.OwnLists(), 2, "the junk entry is not listed")
    eq(ns.OwnAdd("own:2", "head", 101), true, "a broken list is mended when it is edited")
    eq(#ns.SiteNews("own:2"), 0, "and tells nothing")
    eq(ns.SetEnchant("own:2", "main", false), "own:2", "its enchants too")
    ns.Window():Show()
    ns.OpenList("own:2")
    ns.ShowTab(3)
    assert(#ns.ListRows() == 3, "the lists card: auto and the two lists")
end)

test("my own enchant for a slot: a pick, no enchant, and back to the list's", function()
    Fake({ worn = { [16] = 302 }, cdb = { main = PRE } })
    local ns = Load()
    fakeTwo(ns)
    local site = ns.Resolve(PRE)
    eq(ns.Enchant(site, "main").id, 20034, "the list's pick")
    local rows = ns.EnchantChoices(site, "main")
    eq(rows[1].head, "REC", "the list's pick first")
    eq(rows[2].id, 20034, "it"); eq(rows[2].picked, true, "marked")
    eq(rows[3].head, "CLASS", "then the class's other specs")
    eq(rows[4].id, 13898, "Fiery of Fury"); eq(rows[4].who, ns.SpecName("WARRIOR_FURY"), "named by its spec")
    eq(rows[5].head, "ALL", "then every other enchant of the slot")
    eq(rows[6].id, 22749, "a mage's")
    eq(rows[#rows].none, true, "and no enchant last")
    eq(#ns.EnchantChoices(site, "main", "fiery"), 3, "a search: the head, the enchant, no enchant")
    eq(#ns.EnchantChoices(site, "neck"), 1, "a slot without enchants offers only none")
    -- a pick on a site list goes into the own copy
    local ref = ns.SetEnchant(PRE, "main", 13898)
    assert(ref and ref:find("^own:"), "the own copy")
    eq(#ns.OwnLists(), 1, "one copy")
    local mine = ns.Resolve(ref)
    eq(ns.Enchant(mine, "main").id, 13898, "my pick"); eq(ns.Enchant(mine, "main").mine, true, "marked as mine")
    eq(ns.Enchant(mine, "main", true).id, 20034, "the list's own is still known")
    eq(ns.Enchant(ns.Resolve(PRE), "main").id, 20034, "the site list is untouched")
    eq(ns.SetEnchant(ref, "main", 999999), nil, "an enchant the data lacks is refused")
    -- the same pick counts on both versions of the copy
    ns.SetOwnReal(ref, true)
    eq(ns.Enchant(ns.Resolve(ref), "main").id, 13898, "also on the Realistic version")
    ns.SetOwnReal(ref, false)
    -- no enchant
    ns.SetEnchant(ref, "main", false)
    mine = ns.Resolve(ref)
    eq(ns.Enchant(mine, "main"), nil, "none"); eq(ns.EnchantOff(mine, "main"), true, "by the player's word")
    local _, of = ns.EnchantProgress(mine)
    eq(of, 1, "the counter leaves that slot out (the head stays)")
    local last = ns.EnchantChoices(mine, "main")
    eq(last[#last].picked, true, "no enchant is the pick")
    -- back to the list's
    ns.SetEnchant(ref, "main", nil)
    eq(ns.Enchant(ns.Resolve(ref), "main").id, 20034, "the list's again")
    eq(ns.Enchant(ns.Resolve(ref), "main").mine, nil, "not mine")
    ns.SetEnchant(ref, "main", 20034)
    eq(ns.db.own[1].ench.main, nil, "picking the list's own keeps no note")
    -- the window's menu picks through the same call
    ns.Window():Show()
    ns.OpenList(ref)
    ns.slot = "main"; ns.Refresh()
    ns.PickEnchant({ id = 13898 })
    eq(ns.Enchant(ns.Resolve(ref), "main").id, 13898, "a click in the menu")
    ns.PickEnchant({ none = true })
    eq(ns.EnchantOff(ns.Resolve(ref), "main"), true, "no enchant from the menu")
end)

test("the enchant in tooltips: behind its switch, my pick or the list's", function()
    Fake({ worn = { [16] = 999 }, db = { tooltip = true } })
    local ns = Load()
    fakeTwo(ns)
    local ref = ns.SetEnchant(PRE, "main", 13898)
    ns.SetMain(ref)
    local function has(lines, text) for _, l in ipairs(lines or {}) do if l.left == text or l.right == text then return true end end end
    assert(has(ns.TipLines(302), "Enchant Weapon - Fiery Weapon"), "my pick")
    ns.SetPref("enchMine", false)
    local theirs = ns.Enchant(ns.Resolve(PRE), "main").name
    assert(has(ns.TipLines(302), theirs), "the list's pick with the switch off")
    ns.SetPref("ench", false)
    assert(not has(ns.TipLines(302), theirs), "no enchant line at all")
end)

test("notices count the items of both versions of the tracked list, behind their switch", function()
    Fake({ hub = true, worn = { [1] = 999 }, loot = { 103 } })
    local ns = Load()
    fakeTwo(ns)
    local ref = ns.CopyList(PRE)
    ns.SetMain(ref)
    eq(#ns.NoticeLists(), 2, "the version shown and the other one")
    eq(ns.Wanted(103), "head", "an item of the Realistic version only is wanted")
    W.Fire("LOOT_READY")
    eq(W.sounds, 1, "and its drop rings")
    ns.SetPref("both", false)
    eq(#ns.NoticeLists(), 1, "the switch off: only the version shown")
    eq(ns.Wanted(103), nil, "not wanted then")
    eq(ns.Wanted(101), "head", "the shown version's item still is")
    ns.SetPref("both", true)
    -- a better item in the bags, from the other version
    ns.CheckBags(true)
    W.items[103] = 1
    eq(ns.CheckBags(false), 1, "told")
    eq(ns.CheckBags(false), 0, "once")
    -- a list of one version has nothing to add
    ns.SetMain(REF)
    eq(#ns.NoticeLists(), 1, "one list")
end)

test("a new empty list, the lists card and what the window opens", function()
    Fake({ level = 40 })
    local ns = Load()
    fakeTwo(ns)
    local ref = ns.NewList("WARRIOR_ARMS")
    assert(ref and ref:find("^own:"), "an own list")
    eq(ns.ListName(ns.Resolve(ref)), ns.L.OWN_NEW:format(ns.SpecName("WARRIOR_ARMS")), "named after the spec")
    eq(next(ns.Resolve(ref).slots), nil, "empty")
    local two = ns.CopyList(PRE)
    ns.SetMain(two)
    ns.Data.lists.WARRIOR_ARMS.PRE.head = { 103, 101 }
    local rows = ns.ListRows()
    eq(rows[1].ref, "auto", "the list by level first"); eq(rows[1].main, false, "not tracked")
    eq(rows[2].ref, ref, "then the own lists"); eq(rows[2].own, true, "own")
    assert(rows[2].sub:find(ns.L.LIST_OWN_SUB, 1, true), "made by the player")
    eq(rows[3].main, true, "the tracked one")
    assert(rows[3].sub:find(ns.L.VER_TWO, 1, true), "two versions")
    eq(rows[3].news, 1, "the site changed a slot")
    ns.Window():Show()
    ns.OpenList(two)
    eq(ns.ShownRef(), two, "shown on the gear page")
    eq(ns.ShownIsMain(), true, "the tracked list")
    ns.OpenList(ref)
    eq(ns.ShownIsMain(), false, "another one")
    ns.OpenList("auto")
    eq(ns.view, nil, "auto is no pick")
end)

test("where to get: the strip's words, the Wowhead link and the Journal only when it can open", function()
    Fake({ worn = { [1] = 103 } })
    local ns = Load()
    fakeTwo(ns)
    eq(ns.WowheadURL("item", 101), "https://www.wowhead.com/forever/item=101", "an item's page")
    local w = ns.Where(101)
    eq(w.id, 101, "the item"); eq(w.kind, "boss", "its kind")
    assert(w.text:find("Boss", 1, true), "its source")
    eq(w.journal, nil, "no Journal button without Dungeon Journal")
    eq(ns.OpenJournal(101), false, "and nothing opens")
    local opened
    GulliDungeonJournal = { Name = function(key) return key == "SM" and "Scarlet Monastery" or nil end }
    eq(ns.JournalKey(101), nil, "an older Dungeon Journal cannot open a dungeon")
    GulliDungeonJournal.Open = function(key) opened = key; return true end
    eq(ns.JournalKey(101), "SM", "the dungeon's key")
    eq(ns.Where(101).journal, "SM", "on the strip")
    eq(ns.OpenJournal(101), true, "opened")
    eq(opened, "SM", "that dungeon")
    GulliDungeonJournal.Open = function() error("broken") end
    eq(ns.OpenJournal(101), false, "a broken Dungeon Journal breaks nothing")
    GulliDungeonJournal = nil
    -- a click on a row shows the strip, a second click closes it
    ns.Window():Show()
    ns.Show("head")
    assert(ns.Where(nil) == nil, "nothing for no item")
end)

test("the sets page: the tier filter", function()
    Fake({ class = "WARRIOR" })
    local ns = Load()
    fakeData(ns)
    fakeSets(ns)
    local all = ns.SetRows("WARRIOR")
    local n = 0
    for _, tier in ipairs(ns.SET_TIERS) do
        if tier ~= ns.SET_TIERS[1] then
            local rows = ns.SetRows("WARRIOR", tier)
            for _, r in ipairs(rows) do if not r.head then n = n + 1 end end
        end
    end
    local sets = 0
    for _, r in ipairs(all) do if not r.head then sets = sets + 1 end end
    assert(sets > 0, "sets")
    eq(n, sets, "every set is in exactly one tier")
    ns.Window():Show()
    ns.ShowTab(2)
    ns.PickSetTier(ns.SET_TIERS[2])
    ns.PickSetTier(ns.SET_TIERS[1])
end)

test("the pages are built when they first show, and the window has no footer", function()
    Fake({})
    local ns = Load()
    fakeTwo(ns)
    local made = 0
    local old = CreateFrame
    CreateFrame = function(...) made = made + 1; return old(...) end
    eq(made, 0, "loading builds nothing")
    ns.Window():Show()
    local gearOnly = made
    assert(gearOnly > 0, "the gear page")
    local _, _, _, _, sets, conf = ns.Parts()
    eq(rawget(sets, "card"), nil, "no sets page yet")
    eq(rawget(conf, "page"), nil, "no settings page yet")
    ns.ShowTab(2)
    assert(made > gearOnly and rawget(sets, "card"), "the sets page on its first show")
    local withSets = made
    ns.ShowTab(3)
    assert(made > withSets and rawget(conf, "page"), "the settings page on its first show")
    CreateFrame = old
end)

test("the control row keeps its places on every stage, and the enchant menu closes with its slot", function()
    Fake({ worn = { [1] = 101 } })
    local ns = Load()
    fakeData(ns)
    ns.Data.lists.WARRIOR_ARMS.REAL = { head = { 103, 101 } }
    ns.Data.ench.WARRIOR_ARMS = { PRE = { head = { 15404, "Lesser Arcanum of Voracity", "arcanum" } } }
    ns.Data.ench.WARRIOR_FURY = { PRE = { head = { 15406, "Lesser Arcanum of Voracity", "arcanum" } } }
    ns.Window():Show()
    ns.ViewList("WARRIOR_ARMS", "L40")
    local gear = ns.Parts()
    eq(gear.real:IsShown(), true, "a level list keeps the switch's place")
    eq(gear.real:IsEnabled(), false, "switched off there")
    local words = gear.copyWords
    ns.ViewList("WARRIOR_ARMS", "PRE")
    eq(gear.real:IsShown(), true, "at 60 the switch")
    eq(gear.real:IsEnabled(), true, "works")
    -- its tooltip says why only while it is off: a working switch shows none, and no error
    rawset(GameTooltip, "_title", nil)
    gear.real:GetScript("OnEnter")(gear.real)
    eq(rawget(GameTooltip, "_title"), nil, "no tooltip on a working switch")
    eq(gear.copyWords, words, "and Copy looks the same on both")
    -- two enchants of one name are told apart by the game's stat name
    for i, n in ipairs({ "Strength", "Agility", "Stamina", "Intellect", "Spirit" }) do _G["SPELL_STAT" .. i .. "_NAME"] = n end
    local names = {}
    for _, it in ipairs(ns.EnchantChoices(ns.Shown(), "head")) do
        if it.id then
            assert(not names[it.name], "one name twice: " .. it.name)
            names[it.name] = true
        end
    end
    assert(names["Lesser Arcanum of Voracity - Intellect"] and names["Lesser Arcanum of Voracity - Spirit"], "the stats")
    for i = 1, 5 do _G["SPELL_STAT" .. i .. "_NAME"] = nil end
    ns.slot = "head"; ns.Refresh()
    local menu = ns.OpenEnchant(gear.card.ench.change)
    eq(menu:IsShown(), true, "the menu")
    ns.Refresh()
    eq(menu:IsShown(), true, "stays on a redraw of its slot")
    ns.slot = "main"; ns.Refresh()
    eq(menu:IsShown(), false, "another slot closes it")
end)

test("the book: alone the window wears its cover, in the hub it looks like every module", function()
    Fake({})
    local ns = Load()
    fakeData(ns)
    eq(ns.BookParts(), nil, "loading builds no cover")
    local f = ns.Window()
    f:Show()
    ns.Refresh()
    eq(ns.IsBook(), true, "alone it is a book")
    local book = ns.BookParts()
    eq(book.stud:IsShown(), true, "the stud closes it")
    eq(f.close:IsShown(), false, "in place of the cross")
    eq(book.bands[1]:IsShown(), true, "the cover")
    eq(#book.tabs, 3, "a bookmark per page")
    assert(#ns.BOOK_RIBBONS >= #book.tabs, "each with its colour")
    for _, tab in ipairs(book.tabs) do eq(tab:IsShown(), true, "the bookmarks show") end
    local gear = ns.Parts()
    ns.ViewList("WARRIOR_ARMS", "PRE"); ns.slot = "head"; ns.Refresh()
    eq(gear.card.band.on, true, "the table's head lies on parchment")
    assert(ns.PageTop() < 20, "the page starts right under the header, with no row left for tabs")
    ns.BookTab(2):GetScript("OnClick")(ns.BookTab(2))
    local _, _, _, _, sets = ns.Parts()
    assert(rawget(sets, "card"), "a bookmark opens its page")
    ns.ShowTab(1)
    -- in the hub: no cover, no bookmarks, the skin's own look
    f.docked = true
    ns.Refresh()
    eq(ns.IsBook(), false, "docked it is no book")
    eq(book.stud:IsShown(), false, "no stud")
    eq(book.bands[1]:IsShown(), false, "no cover")
    for _, tab in ipairs(book.tabs) do eq(tab:IsShown(), false, "no bookmarks") end
    eq(gear.card.band.on, false, "no parchment")
    assert(ns.PageTop() >= 30, "under the page tabs")
    f.docked = false
    ns.Refresh()
    eq(ns.IsBook(), true, "and alone again it is a book")
    eq(book.stud:IsShown(), true, "with its stud")
end)

test("the tier 1 list: a stage of its own after pre-raid, with its enchants and no Realistic version", function()
    Fake({ worn = { [1] = 101 } })
    local ns = Load()
    local D = ns.Data
    eq(D.stages[#D.stages], "T1", "the last stage")
    local n = 0
    for spec, lists in pairs(D.lists) do
        local t1 = lists.T1
        assert(t1 and t1.head and t1.main, spec .. " has a tier 1 list")
        n = n + 1
    end
    eq(n, #D.specs, "every spec")
    assert(D.ench.WARRIOR_FURY and D.ench.WARRIOR_FURY.T1, "its enchants")
    assert(ns.StageName("T1") and ns.L.STAGE_TAB_T1, "its texts")
    fakeData(ns)
    D.lists.WARRIOR_ARMS.PRE = { head = { 101 } }
    D.lists.WARRIOR_ARMS.REAL = { head = { 103 } }
    D.lists.WARRIOR_ARMS.T1 = { head = { 102, 101 } }
    D.ench.WARRIOR_ARMS = { T1 = { head = { 15404, "Lesser Arcanum of Voracity", "arcanum" } } }
    ns.Window():Show()
    ns.ViewList("WARRIOR_ARMS", "T1")
    local list = ns.Shown()
    eq(list.stage, "T1", "the list shown")
    eq(list.ench.head and list.ench.head[1], 15404, "with its enchant")
    local gear = ns.Parts()
    eq(gear.stages.buttons[6]:IsEnabled(), true, "its tab")
    eq(gear.real:IsEnabled(), false, "no Realistic version")
    local ref = ns.CopyList(ns.Ref("WARRIOR_ARMS", "T1"))
    local own = ns.Resolve(ref)
    eq(own.stage, "T1", "a copy keeps its stage")
    eq(own.two, nil, "one version")
    eq(ns.AutoStage(60), "PRE", "the automatic list stays pre-raid")
end)

test("Wants{ raids = true }: the raid lists (T1 and any later tab) at the top level, with the token of a tier 1 piece", function()
    Fake({ hub = true, level = 60, worn = { [1] = 103 }, cdb = { main = "site:WARRIOR_ARMS:PRE" } })
    local ns = Load()
    fakeData(ns)
    local D = ns.Data
    D.item[104] = { "head", 4, 70, 60, 1, nil, "Item" }
    D.lists.WARRIOR_ARMS.PRE = { head = { 103 } }
    D.lists.WARRIOR_ARMS.REAL = { head = { 103 } }
    D.lists.WARRIOR_ARMS.T1 = { head = { 101, 103 } }
    D.token = { [101] = 999 }
    eq(#GulliMyBisList.Wants({ level = true }), 0, "the pre-raid list has nothing better than what is worn")
    local got = {}
    for _, w in ipairs(GulliMyBisList.Wants({ level = true, raids = true })) do got[w.item] = w end
    assert(got[101], "the tier 1 list's head counts")
    eq(got[101].raid, true, "marked as a raid list's")
    eq(got[101].stage, "T1")
    eq(got[101].token, 999, "with the token its boss drops")
    -- a tab the site adds after T1 joins by itself
    D.stages[#D.stages + 1] = "T2"
    D.lists.WARRIOR_ARMS.T2 = { head = { 104, 101, 103 } }
    got = {}
    for _, w in ipairs(GulliMyBisList.Wants({ level = true, raids = true })) do got[w.item] = w end
    eq(got[104] and got[104].stage, "T2", "the new tab's items come too")
    eq(got[101].rank, 1, "an item keeps its best place")
    W.level = 50
    for _, w in ipairs(GulliMyBisList.Wants({ level = true, raids = true })) do
        eq(w.raid, nil, "below the top level no raid list")
    end
    table.remove(D.stages)
end)

test("the data: raid drops point at Dungeon Journal's raids, tier 1 pieces name their token", function()
    Fake({ worn = { [1] = 101 } })
    local ns = Load()
    local D = ns.Data
    local raids = {}
    for _, s in ipairs(D.src) do
        if s[1] == "boss" then raids[s[3]] = true end
        assert(s[1] ~= "zone" or (s[3] ~= "Hyjal Summit" and s[3] ~= "Barrow Deeps" and s[3] ~= "Onyxia's Lair"),
            "a raid is no zone: " .. tostring(s[2]))
    end
    assert(raids.HYJAL and raids.BARROW and raids.ONYXIA, "the three raids are boss sources")
    eq(D.dungeons.HYJAL, "Hyjal Summit")
    local n = 0
    for piece, token in pairs(D.token) do
        n = n + 1
        assert(D.item[piece] and token >= 279024 and token <= 279042, "a piece and its token")
    end
    assert(n > 0, "the tokens are there")
    eq(D.token[280455], 279031, "the mage's crown: the Warden's helm token")
    eq(ns.DungeonOf(280455), "ONYXIA", "the journal opens on the raid of its token")
    -- gloves and leggings (2026-12-17): their tokens drop in the prison of Barrow Deeps
    local gloves, legs = 0, 0
    for _, token in pairs(D.token) do
        if token >= 279034 and token <= 279036 then gloves = gloves + 1 end
        if token >= 279037 and token <= 279039 then legs = legs + 1 end
    end
    assert(gloves > 0 and legs > 0, "the gloves and leggings pieces name their tokens")
    local piece
    for p, token in pairs(D.token) do if token == 279034 then piece = p end end
    eq(ns.DungeonOf(piece), "BARROW", "a gloves piece opens the journal on Barrow Deeps")
end)

test("an imported list is never written over: the next number is past every list there is", function()
    -- the hub's import brings `own` without the counter
    local mine = { name = "Mine", spec = "WARRIOR_ARMS", stage = "L40", slots = { head = { 103 } }, snap = {} }
    Fake({ db = { own = { [1] = mine, [4] = { name = "Four", spec = "WARRIOR_ARMS", stage = "L40", slots = {}, snap = {} } } } })
    local ns = Load()
    fakeData(ns)
    eq(ns.CopyList(REF), "own:5", "a copy gets a free number")
    eq(ns.NewList("WARRIOR_ARMS"), "own:6", "a new list too")
    eq(ns.db.own[1].name, "Mine", "the imported list is still there")
    eq(ns.db.own[4].name, "Four", "and the other one")
end)

test("an item the server refuses is asked for once and never keeps the window redrawing", function()
    Fake({})
    local ns = Load()
    fakeData(ns)
    local asks = {}
    C_Item.GetItemNameByID = function() return nil end
    C_Item.RequestLoadItemDataByID = function(id)
        asks[id] = (asks[id] or 0) + 1
        W.Fire("GET_ITEM_INFO_RECEIVED", id, false)
    end
    ns.SetMain(REF)
    ns.Window():Show()
    for _ = 1, 20 do W.now = W.now + 1; W.RunTimers() end
    for _ = 1, 20 do W.now = W.now + 60; ns.Refresh(); W.RunTimers() end
    local n = 0
    for id, c in pairs(asks) do n = n + 1; assert(c == 1, "item " .. id .. " asked for " .. c .. " times") end
    assert(n > 0, "the window asked for names")
end)

test("another addon's item names never make the module look through the bags", function()
    Fake({})
    local ns = Load()
    fakeData(ns)
    local looks, draws = 0, 0
    ns.CheckBags = function() looks = looks + 1 end
    W.RunTimers()
    looks = 0
    for id = 1, 50 do W.Fire("GET_ITEM_INFO_RECEIVED", id, true) end
    eq(#W.timers, 0, "nothing waits while the window is closed")
    ns.Window():Show()
    W.RunTimers()
    looks = 0
    local refresh = ns.Refresh
    ns.Refresh = function() draws = draws + 1; refresh() end
    for id = 1, 50 do W.Fire("GET_ITEM_INFO_RECEIVED", id, true) end
    W.now = W.now + 1; W.RunTimers()
    eq(draws, 1, "an open window draws once for all of them")
    eq(looks, 0, "and the bags are left alone")
end)

test("a broken save: every entry of another kind goes and the window still opens", function()
    Fake({ db = { fav = { [5] = true, [REF] = true }, ownNext = "x", bonusLang = "enUS",
                  bonus = { [1] = 5, [2] = { 7 }, [3] = { { 2, "text" } } },
                  own = { a = {}, [1] = { spec = {}, name = 5 },
                          [2] = { name = {}, spec = "WARRIOR_ARMS", stage = 7, from = 5, slots = { head = 5, main = { "x", 301 } },
                                  real = 5, snap = { head = {} }, realSnap = 7, ench = { head = 5, main = { "x" }, off = false } } } },
           cdb = { main = {}, spec = 5, told = 7 } })
    local ns = Load()
    fakeData(ns)
    eq(ns.cdb.main, "auto", "the main list"); eq(ns.cdb.spec, nil, "the spec")
    eq(ns.db.own.a, nil, "a list with an odd key")
    eq(#ns.OwnLists(), 1, "a list without a spec is not listed")
    eq(#ns.Favs(), 1, "the good star stays")
    eq(ns.db.bonus[1], nil); eq(ns.db.bonus[2], nil); eq(#ns.db.bonus[3], 1, "a good text stays")
    eq(table.concat(ns.Resolve("own:2").slots.main, ","), "301", "its good item stays")
    eq(ns.db.own[2].ench.off, false, "no enchant is a pick and stays")
    ns.Window():Show()
    ns.OpenList("own:2")
    for t = 1, 3 do ns.ShowTab(t) end
    eq(ns.CopyList(REF), "own:3", "a copy still works")
end)

test("an own list copied by the other faction's character has no news", function()
    Fake({ faction = "Horde" })
    local ns = Load()
    fakeData(ns)
    ns.Data.lists.WARRIOR_ARMS.L40.head = { 102, 101, 103 } -- 102 is Horde only
    local ref = ns.CopyList(REF)
    eq(ns.db.own[1].snap.head, 102, "the Horde's first item")
    UnitFactionGroup = function() return "Alliance" end
    eq(#ns.SiteNews(ref), 0, "the Alliance's first item is no change of the site")
    ns.Data.lists.WARRIOR_ARMS.L40.head = { 103, 102, 101 }
    eq(#ns.SiteNews(ref), 1, "a real change is still told")
end)

W.finish()
