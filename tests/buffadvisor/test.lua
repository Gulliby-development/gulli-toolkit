-- Tests of Gulli-BuffAdvisor: lua5.1 tests/buffadvisor/test.lua
local W = dofile("tests/buffadvisor/wow.lua")
local test, eq = W.test, W.eq

local function entry(ns, slot)
    for _, r in ipairs(ns.Kit()) do if r.slot == slot then return r end end
end
local function enter(ns)
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    return ns
end
-- A warrior with nothing: what the kit picks, to build other states from.
local function picks(spec)
    spec = spec or {}
    spec.class = spec.class or "WARRIOR"
    Fake(spec)
    local ns = enter(Load())
    local out = {}
    for _, r in ipairs(ns.Kit()) do out[r.slot] = r.pick end
    out.fed = ns.AuraNames().food
    return out
end

test("every language has every text", function()
    Fake({})
    local ns = Load()
    W.CheckLocales(ns)
    for _, slot in ipairs(ns.SLOTS) do assert(ns.L["SLOT_" .. slot], "a name for " .. slot) end
    for _, c in ipairs(ns.CONTEXTS) do assert(ns.L["CTX_" .. c:upper()], "a name for " .. c) end
    for _, raid in ipairs(ns.RAIDS) do assert(ns.L["RAID_" .. raid.key], raid.key) end
end)

test("the data: every item has a slot of the kit and a name, every class three specs", function()
    Fake({})
    local ns = Load()
    local D = ns.Data()
    local slots = { elixir = true }
    for _, s in ipairs(ns.SLOTS) do slots[s] = true end
    local n = 0
    for id, it in pairs(D.items) do
        n = n + 1
        assert(type(it.name) == "string" and it.name ~= "", "a name for " .. id)
        assert(type(it.slot) == "string", "a slot for " .. id)
    end
    assert(n > 300, "the whole list: " .. n)
    for _, class in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }) do
        eq(#D.weights[class], 3, class)
    end
    for item, row in pairs(D.recipes) do
        assert(type(row.r) == "table" and #row.r > 0, "reagents of " .. item)
    end
end)

test("loading and entering the game cost nothing: no data, no window, no button, no timer", function()
    Fake({ class = "WARRIOR", hub = true })
    local ns = Load()
    local frames = #W.frames
    W.calls = 0
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    for _ = 1, 10 do
        W.Fire("BAG_UPDATE_DELAYED")
        W.Fire("UNIT_AURA", "player")
        W.Fire("GET_ITEM_INFO_RECEIVED", 13510, true)
    end
    W.now = W.now + 5
    W.RunTimers()
    eq(ns.data, nil, "the data is not built")
    eq(W.calls, 0, "no game call about an item or an aura")
    eq(#W.frames, frames, "no frame made after the files ran")
    eq(#W.timers, 0, "no timer waits")
    eq((ns.Parts()).page, nil, "the window is not built")
    eq(ns.BookParts(), nil, "nor its cover")
    eq(GulliBuffAdvisorHud, nil)
    eq(ns.HudShown(), false, "the satchel starts hidden")
end)

test("the kit: a slot's state follows the bags and the buffs", function()
    local p = picks()
    assert(p.flask and p.elixir1 and p.food, "a warrior's kit has a flask, an elixir and food")
    Fake({ class = "WARRIOR", instance = "party", items = { [p.elixir1] = 3, [p.food] = 20 },
           auras = { player = { { name = p.fed, left = 1500 } } } })
    local ns = enter(Load())
    local e = entry(ns, "elixir1")
    eq(e.state, "bag"); eq(e.use, p.elixir1); eq(e.count, 3)
    local f = entry(ns, "food")
    eq(f.state, "on"); eq(f.left, 1500)
    eq(entry(ns, "elixir2").state, "none", "nothing in the bags")
    eq(entry(ns, "flask").state, "idle", "a flask is optional outside a raid")
    eq(ns.Next().slot, "elixir1", "the next thing to use")
    local act = ns.UseAction(ns.Next())
    eq(act.type, "item"); eq(act.item, "item:" .. p.elixir1)
    local on, of, missing = ns.KitTotals()
    eq(on, 1); eq(missing >= 1, true)
    assert(of >= 3, "the slots that count")
    -- the buff's last minutes
    W.auras.player[1].left = 60
    ns.Invalidate("auras")
    eq(entry(ns, "food").state, "soon")
    -- and gone
    W.auras.player = {}
    ns.Invalidate("auras")
    eq(entry(ns, "food").state, "bag")
    eq(ns.Next().slot, "elixir1", "the kit's order")
end)

test("what is read is kept until its event", function()
    local p = picks()
    Fake({ class = "WARRIOR", items = { [p.food] = 5 } })
    local ns = enter(Load())
    ns.Kit()
    W.calls = 0
    for _ = 1, 20 do ns.Kit(); ns.Next(); ns.KitTotals() end
    eq(W.calls, 0, "asked once")
    W.items[p.food] = 0
    eq(entry(ns, "food").state, "bag", "until the bags say so")
    W.Fire("BAG_UPDATE_DELAYED")
    ns.Invalidate("bags")
    eq(entry(ns, "food").state, "none")
end)

test("a weapon slot is used onto its hand", function()
    Fake({})
    local ns = enter(Load())
    local act = ns.UseAction({ slot = "main", use = 12404 })
    eq(act.type, "macro")
    eq(act.macrotext, "/use item:12404\n/use 16")
    eq(ns.UseAction({ slot = "off", use = 12404 }).macrotext, "/use item:12404\n/use 17")
    eq(ns.UseAction({ slot = "food" }), nil, "nothing in the bags, nothing to click")
end)

test("the context: auto follows where the character is, the player's pick wins", function()
    Fake({ class = "WARRIOR", level = 30 })
    local ns = enter(Load())
    eq(ns.Context(), "farm", "out in the world")
    W.instance = "pvp"; eq(ns.Context(), "pvp")
    W.instance = "raid"; eq(ns.Context(), "raid")
    W.instance = "party"; eq(ns.Context(), "dungeon")
    W.level = 60; ns.Invalidate("picks")
    ns.SetPref("context", "raid")
    eq(ns.Context(), "raid")
    eq(entry(ns, "flask").optional, false, "in a raid the flask counts")
end)

test("the pick is the strongest item, the player's own wins; budgeting and the evening are gone", function()
    Fake({ class = "WARRIOR", db = { budget = true, budgetGold = 5, evening = 6, protBoss = 2 } })
    local ns = enter(Load())
    for _, k in ipairs({ "budget", "budgetGold", "evening", "protBoss" }) do
        eq(ns.db[k], nil, "an older version's setting is dropped: " .. k)
    end
    for _, k in ipairs({ "BudgetPicks", "BudgetGold", "EveningOf", "Evening", "Stock", "EveningRestock", "Source" }) do
        eq(ns[k], nil, "no " .. k)
    end
    for _, r in ipairs(ns.Kit()) do
        eq(r.pick, r.best, "without an own pick the slot holds the strongest: " .. r.slot)
        eq(r.over, nil)
    end
    local e = entry(ns, "elixir1")
    local other = e.list[2] and e.list[2].id
    if other then
        ns.PinItem("elixir1", other)
        eq(entry(ns, "elixir1").pick, other, "the player's own item")
        eq(entry(ns, "elixir1").best, e.best, "and the strongest is still named")
    end
end)

test("an item with charges counts by its charges: three oils of five are 15", function()
    local oil = 20747
    Fake({ class = "PRIEST", items = { [oil] = 3 } })
    W.charges = { [oil] = 5 }
    local ns = enter(Load())
    eq(ns.ItemCount(oil), 15)
    eq(ns.ItemCount(oil, false, true), 3, "the items themselves")
    eq(ns.PerItem(oil), 5)
    W.items[oil] = nil
    eq(ns.PerItem(oil), ns.OIL_CHARGES, "none held: an oil's usual charges")
    local it = ns.Item(oil)
    assert(it and it.slot == "weapon", "a weapon oil of the data")
    W.charges = nil
end)

test("the slot's card: one line of why, what to replace the item with, no switch", function()
    local p = picks()
    Fake({ class = "WARRIOR", items = { [p.flask or p.elixir1] = 2 } })
    local ns = enter(Load())
    local kit, env = ns.Kit()
    for _, r in ipairs(kit) do
        local rows = ns.DetailRows(r, env)
        local heads, switches, alts, prev = 0, 0, 0, nil
        assert(type(rows[1].text) == "string" and rows[1].text ~= "", "the why line comes first in " .. r.slot)
        for _, row in ipairs(rows) do
            if row.head then heads = heads + 1 end
            if row.gap then assert(prev and not prev.gap, "never two gaps in a row") end
            if row.switch then switches = switches + 1 end
            if row.alt then
                alts = alts + 1
                eq(type(row.count), "number", "an item says how many the bags hold")
                eq(row.info, nil, "no price and no strength bar")
            end
            assert(not (row.stock or row.reagent or row.hoursHead), "no stock by time and no crafts")
            prev = row
        end
        assert(not rows[1].gap and not rows[#rows].gap, "no gap at an end")
        eq(heads, 1, "one head: what to replace it with, in " .. r.slot)
        eq(switches, 0, "no switch: a slot is never taken out (owner, 2026-12-17)")
        assert(alts >= 1 and alts <= 6, "the items of the slot")
    end
    -- the overview: what the kit gives, nothing about an evening or an hour's cost
    for _, row in ipairs(ns.OverviewRows(kit, env, false)) do
        assert(not (row.stock or row.hoursHead), "no stock in the overview")
    end
    -- the footer names what the bags lack
    local _, _, missing, lacks = ns.KitTotals()
    eq(#lacks, missing)
    assert(missing > 0, "this warrior lacks things")
    for _, id in ipairs(lacks) do eq(ns.ItemCount(id), 0, "only what is not there at all") end
    -- the library's blocks carry their effect, for the head's picture
    for _, b in ipairs((ns.LibraryBlocks({ type = "all" }))) do
        assert(b.key ~= nil and type(ns.LibIcon(b.key)) == "string", "a block's key and picture")
    end
    eq(ns.LibValue({ stats = { CRIT = 2 } }, "CRIT") ~= nil, true)
    eq(ns.LibValue({ stats = {} }, "CRIT"), nil)
end)

test("the spec: the talent tab with the most points, else the player's pick", function()
    Fake({ class = "WARRIOR", tabs = { 5, 31, 15 } })
    local ns = enter(Load())
    eq(ns.SpecIndex(), 2)
    ns.SetSpec(3)
    eq(ns.SpecIndex(), 3)
    eq(GulliBuffAdvisorCharDB.spec, 3)
    eq(ns.SpecName(2), "Tab2", "the game's name")
    -- two sets of talents: the kit is for the set played, and follows the switch
    local W = Fake({ class = "PALADIN" })
    local T = dofile("tests/talents.lua")({ active = 2, sets = { { 0, 0, 31 }, { 0, 31, 0 } } })
    ns = enter(Load())
    eq(ns.SpecIndex(), 2, "the set played, not the first one")
    T.active = 1
    W.Fire("ACTIVE_TALENT_GROUP_CHANGED", 1, 2)
    W.RunTimers()
    eq(ns.SpecIndex(), 3, "the other set")
    -- a pick is for the set it was made in
    ns.SetSpec(1)
    eq(ns.SpecIndex(), 1, "picked")
    T.active = 2
    W.Fire("ACTIVE_TALENT_GROUP_CHANGED", 2, 1)
    W.RunTimers()
    eq(ns.SpecIndex(), 2, "the pick does not go along")
    ns.SetSpec(2)
    eq(GulliBuffAdvisorCharDB.spec, nil, "the spec played is no pick")
    -- a pick of an older version holds until the next switch
    ns.cdb.spec, ns.cdb.specSet = 1, nil
    eq(ns.SpecIndex(), 1, "an older pick")
    T.active = 1
    W.Fire("ACTIVE_TALENT_GROUP_CHANGED", 1, 2)
    W.RunTimers()
    eq(ns.SpecIndex(), 3, "and is left behind by it")
    T.Restore()
end)

test("a raid boss in the target becomes the kit's boss", function()
    Fake({ class = "WARRIOR", instance = "raid", target = 256409 })
    local ns = enter(Load())
    W.Fire("PLAYER_TARGET_CHANGED")
    local b = ns.Boss()
    eq(b[1], 256409); eq(b[3], "nature")
    local e = entry(ns, "boss")
    assert(e, "a protection slot")
    local it = ns.Item(e.pick)
    assert(it.school == "nature" or it.school == nil or it.absorbs, "for the boss's school")
end)

test("a hidden aura is never read as missing", function()
    local p = picks()
    Fake({ class = "WARRIOR", items = { [p.food] = 5 }, combat = true, hiding = true,
           auras = { player = { W.SECRET } } })
    local ns = enter(Load())
    eq(entry(ns, "food").state, "unsure")
    eq(ns.Next(), nil, "nothing is offered while the game hides buffs")
    eq(ns.StateText(entry(ns, "food")), ns.L.ST_UNSURE)
end)

test("one item serves one slot: an elixir is never asked for twice", function()
    local p = picks({ instance = "raid" })
    assert(p.elixir1 and p.elixir2, "a raid kit has two elixirs")
    for _, n in ipairs({ 1, 3 }) do
        Fake({ class = "WARRIOR", instance = "raid", items = { [p.elixir2] = n } })
        local ns = enter(Load())
        local a, b = entry(ns, "elixir1"), entry(ns, "elixir2")
        eq(b.use, p.elixir2, "the slot whose pick it is keeps it")
        eq(b.state, "bag")
        assert(a.use ~= p.elixir2, "the other elixir slot does not take the same item")
        eq(a.state, "none")
        local seen = {}
        for _, m in ipairs(ns.Missing and ns.Missing() or {}) do
            assert(not seen[m.item], "one reminder per item"); seen[m.item] = true
        end
    end
    -- the other slot's own pick in the bags still goes to it
    Fake({ class = "WARRIOR", instance = "raid", items = { [p.elixir1] = 1, [p.elixir2] = 1 } })
    local ns = enter(Load())
    eq(entry(ns, "elixir1").use, p.elixir1); eq(entry(ns, "elixir2").use, p.elixir2)
end)

test("an own pick not in the bags stays not in bags, never another item", function()
    local p = picks({ instance = "raid" })
    Fake({ class = "WARRIOR", instance = "raid" })
    local list = entry(enter(Load()), "elixir1").list
    local own = list[2] and list[2].id
    assert(own, "a second elixir to pick")
    -- every other elixir is in the bags, the player's own pick is not
    local items = {}
    for _, c in ipairs(list) do if c.id ~= own then items[c.id] = 1 end end
    Fake({ class = "WARRIOR", instance = "raid", items = items })
    local ns = enter(Load())
    ns.PinItem("elixir1", own)
    local a = entry(ns, "elixir1")
    eq(a.pick, own, "the own pick is the slot's pick")
    eq(a.use, nil, "it is not replaced by what the bags hold")
    eq(a.state, "none")
    for _, m in ipairs(GulliBuffAdvisor.Missing()) do
        assert(m.slot ~= "elixir1", "nothing else is offered for the own pick's slot")
    end
    ns.PinItem("elixir1", nil) -- the choice given back
    assert(entry(ns, "elixir1").use, "without an own pick the slot uses what the bags hold")
end)

test("a buff slot asks for its best item until the player picks another; Juju Might has its own place (owner's report of 2026-12-16)", function()
    local function kit(items)
        Fake({ class = "PALADIN", level = 60, instance = "raid", items = items })
        local ns = enter(Load()); ns.SetSpec(2); ns.SetPref("context", "raid")
        return ns
    end
    -- Firewater and a weaker health elixir in the bags, no Phalanx: the place still asks for it
    local ns = kit({ [12820] = 5, [250334] = 2 })
    local e = entry(ns, "elixir1")
    eq(ns.Item(e.pick).name, "Elixir of the Phalanx")
    eq(e.use, nil, "nothing stands in for the best item")
    eq(e.state, "none")
    for _, m in ipairs(GulliBuffAdvisor.Missing()) do
        assert(m.item ~= 250334, "a weaker elixir is not offered by itself")
    end
    -- the player picks what the bags hold: then it is used
    ns.PinItem("elixir1", 250334)
    e = entry(ns, "elixir1")
    eq(e.use, 250334); eq(e.state, "bag")
    -- a tank's attack power place: Juju Might, never beside Firewater
    ns = kit({ [12820] = 5, [12460] = 3 })
    local ap, firewater = 0, 0
    for _, r in ipairs(ns.Kit()) do
        if r.slot:match("^elixir") then
            if r.pick == 12460 then ap = ap + 1; eq(r.use, 12460, "Juju Might is used by its own place") end
            if r.pick == 12820 or r.use == 12820 then firewater = firewater + 1 end
        end
    end
    eq(ap, 1, "a Protection paladin gets an attack power elixir")
    eq(firewater, 0, "never Firewater beside Juju Might")
    -- a fight slot still takes whatever potion of its kind the bags hold
    Fake({ class = "PALADIN", level = 60, instance = "raid" })
    local list = entry(enter(Load()), "health").list
    assert(list[2], "a second healing potion")
    ns = kit({ [list[2].id] = 3 })
    eq(entry(ns, "health").use, list[2].id, "a weaker healing potion stands in")
end)

test("the profile goes back to the advice, and Undo gives the player's picks back", function()
    Fake({ class = "PALADIN", level = 60, instance = "raid" })
    local ns = enter(Load()); ns.SetSpec(2); ns.SetPref("context", "raid")
    local alt = entry(ns, "elixir1").list[2].id
    ns.PinItem("elixir1", alt)
    assert(ns.ProfileEdited("raid"))
    local was = ns.ResetProfile("raid")
    assert(not ns.ProfileEdited("raid"), "reset")
    assert(entry(ns, "elixir1").pick ~= alt, "the advice again")
    ns.RestoreProfile("raid", was)
    eq(entry(ns, "elixir1").pick, alt, "Undo gives the own pick back")
    ns.RestoreProfile("raid", "broken") -- a broken answer changes nothing
    eq(entry(ns, "elixir1").pick, alt)
end)

test("the raid: who lacks food, elixirs and protection; in a fight the last reading stays", function()
    Fake({ class = "WARRIOR", instance = "raid", raid = {
        { name = "Anna", class = "PRIEST", group = 1, me = true }, { name = "Bob", class = "MAGE", group = 1 },
        { name = "Cid", class = "ROGUE", group = 2 }, { name = "Dee", class = "DRUID", group = 2 } } })
    local ns = enter(Load())
    local names = ns.AuraNames()
    local flask, elixir = next(names.flask), next(names.elixir)
    assert(flask and elixir and names.food, "the buff names")
    W.auras.raid1 = { { name = names.food, left = 600 }, { name = elixir, left = 600 } }
    W.auras.raid2 = { { name = elixir, left = 600 } }
    W.auras.raid3 = { { name = names.food, left = 600 } }
    W.auras.raid4 = { W.SECRET }
    local raid = ns.RaidScan()
    eq(raid.total, 4); eq(raid.ready, 1); eq(raid.noFood, 1); eq(raid.hidden, 1)
    eq(#ns.RaidRows("all"), 4); eq(#ns.RaidRows("no"), 2); eq(#ns.RaidRows("mine"), 2)
    local lines = ns.RaidLines(raid, false)
    local text = table.concat(lines, "\n")
    assert(text:find("Bob", 1, true), "Bob has no food")
    assert(text:find("Cid", 1, true), "Cid has no elixir")
    assert(not text:find("Dee", 1, true), "a hidden member is never blamed")
    assert(not text:find("Anna", 1, true), "a ready one neither")
    for _, l in ipairs(lines) do assert(#l <= ns.CHAT_MAX, "a line fits the chat") end
    eq(ns.MemberVerdict({ food = true, elixirs = 1, flask = false }, nil, true), "no", "a flask when the leader wants one")
    eq(ns.MemberVerdict({ food = true, elixirs = 0, flask = true }, "fire", false), "no", "no protection")
    -- in a fight
    W.combat = true
    W.auras.raid2 = {}
    eq(ns.RaidScan(), raid, "the old reading")
end)

test("the Raid page follows the group while it shows: names that load late, auras, Check again", function()
    Fake({ class = "WARRIOR", instance = "raid", raid = {
        { name = "Anna", class = "PRIEST", group = 1, me = true }, { name = "Bob", class = "MAGE", group = 1 } } })
    local ns = Load()
    -- the elixir's buff name is not told yet
    local elixir
    for id, it in pairs(ns.Data().items) do if it.slot == "elixir" then elixir = id; break end end
    W.noSpell = { [elixir] = true }
    enter(ns)
    local food = ns.AuraNames().food
    W.auras.raid1 = { { name = food, left = 600 }, { name = "Buff" .. elixir, left = 600 } }
    ns.Toggle()
    ns.ShowPage(2)
    eq(ns.RaidShown(), true)
    eq(ns.raid.ready, 0, "the elixir is not known yet")
    local _, raid = ns.Parts()
    eq(raid.status:GetText(), ns.L.RAID_LOADING:format(ns.AuraNames().of - 1, ns.AuraNames().of))
    -- the name comes: the page reads the group again by itself
    W.noSpell = nil
    W.Fire("GET_ITEM_INFO_RECEIVED", elixir, true)
    W.now = W.now + 2
    W.RunTimers()
    eq(ns.raid.ready, 1, "read again without a tab switch")
    -- a member's aura changes while the page shows
    W.auras.raid2 = { { name = food, left = 600 }, { name = "Buff" .. elixir, left = 600 } }
    W.Fire("UNIT_AURA", "raid2")
    W.now = W.now + 2
    W.RunTimers()
    eq(ns.raid.ready, 2, "live")
    -- Check again reads at once and says so
    W.auras.raid2 = {}
    raid.check:GetScript("OnClick")(raid.check)
    eq(ns.raid.ready, 1, "at once")
    eq(raid.status:GetText(), ns.L.RAID_CHECKED:format(1, 2))
    W.now = W.now + 4
    W.RunTimers()
    eq(raid.status:GetText(), ns.RaidStatus(ns.raid), "the plain status after a moment")
    assert(raid.status:GetText():find("1/2", 1, true), "ready of total")
    ns.Toggle()
end)

test("posting: only out of a fight, in a group, not twice in a row; never while paused", function()
    Fake({ class = "WARRIOR", instance = "raid", raid = { { name = "Anna", me = true }, { name = "Bob" } } })
    local ns = enter(Load())
    local list = ns.Post(true)
    assert(list and #list >= 1, "sent")
    eq(#W.chat, #list); eq(W.chat[1][2], "RAID")
    local again, why = ns.Post(true)
    eq(again, nil); eq(why, "wait")
    W.now = W.now + ns.POST_GAP + 1
    W.combat = true
    again, why = ns.Post(true)
    eq(again, nil); eq(why, "combat")
    W.combat = false
    local n = #W.chat
    assert(ns.Post(false), "only to me")
    eq(#W.chat, n, "says nothing to the group")
    ns.Pause(true)
    eq(ns.Post(true), nil)
    eq(#W.chat, n)
    -- alone
    Fake({ class = "WARRIOR" })
    ns = enter(Load())
    again, why = ns.Post(true)
    eq(again, nil); eq(why, "alone")
    eq(#W.chat, 0)
end)

test("the library: every item once, by type, new ones and a search", function()
    Fake({ class = "WARRIOR" })
    local ns = enter(Load())
    local rows, counts, total = ns.Library({})
    assert(total > 300, "all of them")
    local seen, n = {}, 0
    for _, r in ipairs(rows) do
        if r.id then
            assert(not seen[r.id], "once: " .. r.id)
            seen[r.id] = true
            n = n + 1
        end
    end
    eq(n, total)
    local _, _, fresh = ns.Library({ new = true })
    assert(fresh > 0 and fresh < total, "new in WoW Forever")
    local found = ns.Library({ find = "mightfish" })
    local hit
    for _, r in ipairs(found) do if r.id == 13934 then hit = true end end
    assert(hit, "a search by name, in any case")
    local _, _, none = ns.Library({ find = "zzzzqq" })
    eq(none, 0)
    for _, t in ipairs(ns.TYPES) do assert(ns.L["T_" .. t] or t == "all", "a name for " .. t) end
    assert(counts, "the counts")
end)

test("the public answer for other addons: copies, nothing while paused", function()
    local p = picks()
    Fake({ class = "WARRIOR", items = { [p.food] = 4 } })
    local ns = enter(Load())
    eq(GulliBuffAdvisor.api, 1)
    local list = GulliBuffAdvisor.Missing()
    eq(#list, 1)
    eq(list[1].slot, "food"); eq(list[1].item, p.food); eq(list[1].count, 4); eq(list[1].unsure, false)
    eq(list[1].icon, "icon" .. p.food)
    list[1].slot = "x"
    eq(GulliBuffAdvisor.Missing()[1].slot, "food", "a copy")
    eq(GulliBuffAdvisor.Context(), "farm")
    ns.Pause(true)
    eq(#GulliBuffAdvisor.Missing(), 0)
end)

test("the tooltip line of a kit item", function()
    local p = picks()
    Fake({ class = "WARRIOR" })
    local ns = enter(Load())
    local lines = ns.TipLines(p.food)
    assert(#lines >= 1, "a line")
    assert(lines[1].group and lines[1].left, "of the Gulli block")
    eq(#(ns.TipLines(1) or {}), 0, "nothing for another item")
    ns.SetPref("tooltip", false)
    eq(#(ns.TipLines(p.food) or {}), 0, "behind its switch")
end)

test("a buff that ends soon is told once, only in a dungeon or raid", function()
    local p = picks()
    Fake({ class = "WARRIOR", items = { [p.food] = 4 }, instance = "raid",
           auras = { player = { { name = p.fed, left = 90 } } } })
    local ns = enter(Load())
    ns.CheckSoon(); ns.CheckSoon()
    eq(#W.toasts, 1, "once")
    ns.SetPref("notify", false)
    ns.told = nil
    ns.CheckSoon()
    eq(#W.toasts, 1, "behind its switch")
    Fake({ class = "WARRIOR", items = { [p.food] = 4 }, auras = { player = { { name = p.fed, left = 90 } } } })
    ns = enter(Load())
    ns.CheckSoon()
    eq(#W.toasts, 0, "not in town")
end)

test("the window: four pages, each built when it first shows; a click on a slot shows its card", function()
    local p = picks()
    Fake({ class = "WARRIOR", items = { [p.food] = 4 }, hub = true })
    local ns = enter(Load())
    ns.Toggle()
    eq(ns.Shown(), true)
    local kit, raid, lib, conf, tabs = ns.Parts()
    assert(kit.page, "the kit page")
    eq(raid.page, nil, "the raid page waits"); eq(lib.page, nil); eq(conf.page, nil)
    eq(#kit.rows, #ns.Kit(), "a row per slot")
    assert(#kit.detailRows > 0, "the chosen slot's card")
    for i = 2, 4 do ns.ShowPage(i) end
    assert(raid.page and lib.page and conf.page, "every page builds")
    assert(#lib.rows > 300, "the library lists the data")
    ns.ShowPage(1)
    ns.kitSlot = "food"; ns.Refresh()
    local rows = kit.detailRows
    assert(#rows > 0)
    assert(tabs, "the page tabs")
    -- the profile is one list, not a row of buttons; no Best / Budget
    eq(kit.mode, nil); eq(kit.hours, nil)
    assert(kit.ctx and kit.ctx.GetText and kit.ctx:GetText():find(ns.L.CTX_RAID, 1, true) == nil, "the profile button")
    ns.SetPref("context", "raid")
    assert(kit.ctx:GetText():find(ns.L.CTX_RAID, 1, true), "names the profile")
    eq(kit.boss:IsShown(), true, "the boss only in the raid profile")
    ns.SetPref("context", "farm")
    eq(kit.boss:IsShown(), false)
    assert(kit.status:GetText():find(ns.ItemName(p.flask or p.elixir1), 1, true) or kit.status:GetText() ~= "", "the footer says what is missing")
    -- a redraw in a fight changes no secure frame
    W.combat = true
    ns.Refresh()
    eq(#W.blocked, 0, "nothing the game refuses")
    eq(kit.use:IsEnabled(), false, "the use button waits for the fight's end")
    W.combat = false
    -- paused: the window does not open
    ns.Toggle()
    ns.Pause(true)
    ns.Toggle()
    eq(ns.Shown(), false)
end)

test("the settings: every cell has its name, and the mouse on one raises no error", function()
    Fake({ class = "PRIEST", hub = true })
    local ns = enter(Load())
    ns.Toggle()
    ns.ShowPage(4)
    local _, _, _, conf = ns.Parts()
    local cells = conf.grid.cells
    assert(#cells >= 6, "the cells")
    for _, c in ipairs(cells) do
        if c.text then
            local t = c.text:GetText()
            assert(type(t) == "string" and t ~= "", "a cell without a name")
        end
        local on = c:GetScript("OnEnter")
        if on then on(c) end
    end
    eq(ns.db.hudDir, "right")
    -- the button's own card: its cells, and the picture follows the layout without an error
    assert(#conf.hudGrid.cells >= 2, "the button's cells")
    assert(conf.preview and conf.pvMain and #conf.pvIcons >= 3, "the picture of the list")
    for _, k in ipairs(ns.HUD_LAYOUTS) do
        for _, d in ipairs(ns.HUD_DIRS) do
            ns.SetPref("hudLayout", k); ns.SetPref("hudDir", d); ns.Refresh()
        end
    end
    eq(ns.db.hud, false, "and no show switch for the button here")
end)

test("another class's spec is only looked at: the own kit and the satchel stay", function()
    local p = picks()
    Fake({ class = "WARRIOR", items = { [p.food] = 4 }, hub = true })
    local ns = enter(Load())
    local own = ns.Kit()
    eq(ns.View(), nil)
    eq(ns.ShownKit(), own, "no view: the own kit")
    assert(#ns.CLASSES >= 9)
    for _, class in ipairs(ns.CLASSES) do
        eq(#ns.Specs(class), 3, class)
        for i = 1, 3 do
            assert(ns.SpecIcon(i, class), class .. " spec icon")
            local n = ns.SpecName(i, class)
            assert(type(n) == "string" and n ~= "", class .. " spec name")
        end
    end
    ns.SetView("PRIEST", 1)
    local view = ns.ShownKit()
    assert(view ~= own)
    assert(#view > 0)
    for _, r in ipairs(view) do eq(r.state, "view"); eq(r.use, nil) end
    local now = ns.Kit()
    eq(#now, #own)
    for i, r in ipairs(own) do eq(now[i].pick, r.pick, "the own kit is the character's"); eq(now[i].state, r.state) end
    eq(#GulliBuffAdvisor.Missing(), 1, "the public answer stays the character's")
    ns.Toggle()
    eq(#W.blocked, 0)
    local kit = ns.Parts()
    eq(#kit.rows, #view)
    -- the own class again
    ns.SetView("WARRIOR", 2)
    eq(ns.View(), nil)
    eq(ns.SpecIndex(), 2)
    -- the menu: own specs first, with icons, then the other classes
    local items = ns.SpecItems(kit.spec)
    for i = 1, 3 do assert(items[i].icon, "an own spec's icon") end
    eq(#items, 3 + #ns.CLASSES - 1)
end)

test("the use overlay: aimed out of a fight only", function()
    local p = picks()
    Fake({ class = "WARRIOR", items = { [p.food] = 4 } })
    local ns = enter(Load())
    ns.Toggle()
    local kit = ns.Parts()
    local act = ns.UseAction(ns.Next())
    eq(ns.UseOver(kit.use, act), true)
    local o = ns.UseOverlay()
    eq(o:GetAttribute("type1"), "item")
    eq(o:GetAttribute("item1"), "item:" .. p.food)
    eq(o:IsShown(), true)
    W.combat = true
    eq(ns.UseOver(kit.use, { type = "item", item = "item:1" }), false, "refused in a fight")
    eq(o:GetAttribute("item1"), "item:" .. p.food, "and left as it was")
    eq(#W.blocked, 0)
end)

test("the satchel: a plain button, its list flies out under the mouse and uses only by a click on an icon", function()
    local p = picks()
    Fake({ class = "WARRIOR", items = { [p.food] = 4, [p.elixir1] = 2 } })
    local ns = enter(Load())
    eq(ns.HudShown(), false)
    ns.SetPref("hud", true)
    eq(ns.HudShown(), true)
    local hud = ns.HudFrame()
    eq(hud:IsShown(), true)
    eq(hud.main:GetAttribute("type1"), nil, "a click on the satchel uses nothing")
    eq(hud.main:GetAttribute("item1"), nil)
    eq(#ns.HudRows(), 2)
    eq(hud.icons[1]:GetAttribute("item1"), "item:" .. p.elixir1)
    eq(hud.icons[2]:GetAttribute("item1"), "item:" .. p.food)
    eq(hud.icons[1].state, "need")
    eq(hud.list:IsShown(), false, "closed until the mouse comes")
    -- the mouse on the satchel opens the list; off both for a moment closes it
    ns.hudMouse = true
    hud.main:GetScript("OnEnter")(hud.main)
    eq(ns.HudIsOpen(), true)
    ns.HudTick(1)
    eq(ns.HudIsOpen(), true, "open while the mouse is on it")
    ns.hudMouse = false
    ns.HudTick(0.1)
    eq(ns.HudIsOpen(), true, "a short way off keeps it")
    ns.HudTick(0.3)
    eq(ns.HudIsOpen(), false)
    -- the side it flies out to
    local side = ns.HudDir
    eq(side(), "right", "to the right at first")
    ns.SetPref("hudDir", "left");  eq(side(), "left")
    ns.SetPref("hudDir", "down");  eq(side(), "down")
    ns.SetPref("hudDir", "up");    eq(side(), "up")
    ns.db.hudDir = "sideways"
    ns.ShowHud();                  eq(side(), "right", "a broken save flies right")
    ns.SetPref("hudDir", "right")
    -- how it unfolds
    eq(ns.HudLayout(), "line", "a line at first")
    for _, k in ipairs(ns.HUD_LAYOUTS) do ns.SetPref("hudLayout", k); eq(ns.HudLayout(), k) end
    ns.db.hudLayout = 7
    ns.ShowHud();                  eq(ns.HudLayout(), "line", "a broken save is a line")
    ns.SetPref("hudLayout", "line")
    -- a fight: the list never opens by itself at the pull (owner's report of 2026-12-20)
    eq(hud.main:GetAttribute("gba-n"), 2, "the snippet knows there is something to show")
    W.Fire("PLAYER_REGEN_DISABLED")
    W.combat = true
    eq(hud.list:IsShown(), false, "closed at the pull")
    ns.HudTick(5)
    eq(hud.list:IsShown(), false)
    -- the mouse on the satchel opens it through the secure snippet, as out of a fight
    ns.hudMouse = true
    W.Enter(hud.main)
    eq(hud.list:IsShown(), true, "open under the mouse in a fight")
    eq(rawget(hud.list, "_autohide"), 0.3, "on the game's auto hide")
    eq(rawget(hud.list, "_autohideWith"), true, "with the satchel")
    ns.HudTick(5)
    eq(hud.list:IsShown(), true, "our own close stays out of a fight")
    ns.HudOpen(false)
    eq(hud.list:IsShown(), true, "insecure code never closes it in a fight")
    ns.hudMouse = false
    W.AutoHide(hud.list)
    eq(hud.list:IsShown(), false, "the game hides it once the mouse left")
    W.Enter(hud.main)
    eq(hud.list:IsShown(), true, "and the mouse opens it again")
    W.auras.player = { { name = "Buff" .. p.elixir1, left = 3000 } }
    W.Fire("UNIT_AURA", "player")
    ns.Invalidate("auras")
    ns.RefreshHud()
    ns.SetPref("hud", false)
    eq(#W.blocked, 0, "nothing the game refuses")
    eq(hud:IsShown(), true, "it stays until the fight ends")
    eq(hud.icons[1]:GetAttribute("item1"), "item:" .. p.elixir1)
    -- after it
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    eq(rawget(hud.list, "_autohide"), nil, "back to our own close")
    eq(hud:IsShown(), false, "then the switch counts")
    ns.SetPref("hud", true)
    eq(hud.icons[1].state, "ok", "the elixir runs")
    eq(hud.icons[1].time:GetText(), "50m", "and shows the time it has left")
    eq(hud.icons[2].time:GetText(), "", "nothing on an item that waits")
    -- the hub's Unlock mode shows it with its list for placing and aims nothing
    ns.SetPref("hud", false)
    ns.MoveHud(true)
    eq(hud:IsShown(), true)
    eq(hud.list:IsShown(), true)
    eq(hud.icons[1]:GetAttribute("type1"), nil, "no click while it is placed")
    ns.MoveHud(false)
    eq(hud:IsShown(), false)
    -- paused
    ns.SetPref("hud", true)
    ns.Pause(true)
    eq(hud:IsShown(), false)
    eq(#W.blocked, 0)
end)

test("the satchel's layouts: no icon and no time lies over another, whatever the count", function()
    Fake({ class = "PRIEST", hub = true })
    local ns = enter(Load())
    local B = ns.HUD_BOX
    local function boxes(cells)
        local out = {}
        -- the satchel itself
        out[#out + 1] = { -B.main / 2, B.main / 2, -B.main / 2, B.main / 2 }
        for _, c in ipairs(cells) do
            out[#out + 1] = { c.x - B.size / 2, c.x + B.size / 2, c.y - B.size / 2, c.y + B.size / 2 }
            local h = B.h / 2
            local w = c.tiny and B.low or B.side
            if c.cap == "RIGHT" then out[#out + 1] = { c.x + B.size / 2 + 4, c.x + B.size / 2 + w, c.y - h, c.y + h }
            elseif c.cap == "LEFT" then out[#out + 1] = { c.x - B.size / 2 - w, c.x - B.size / 2 - 4, c.y - h, c.y + h }
            elseif c.cap == "TOP" then out[#out + 1] = { c.x - B.low / 2, c.x + B.low / 2, c.y + B.size / 2 + 2, c.y + B.size / 2 + B.h }
            elseif c.cap == "BOTTOM" then out[#out + 1] = { c.x - B.low / 2, c.x + B.low / 2, c.y - B.size / 2 - B.h, c.y - B.size / 2 - 2 }
            else error("a cell without a side for its time") end
        end
        return out
    end
    local function over(a, b)
        return a[1] < b[2] - 0.01 and b[1] < a[2] - 0.01 and a[3] < b[4] - 0.01 and b[3] < a[4] - 0.01
    end
    local seen = 0
    for _, layout in ipairs(ns.HUD_LAYOUTS) do
        for _, d in ipairs(ns.HUD_DIRS) do
            for _, side in ipairs({ "RIGHT", "LEFT" }) do
                for n = 0, ns.HUD_MAX do
                    local cells, box = ns.HudPlaces(n, layout, d, side)
                    eq(#cells, n)
                    local all = boxes(cells)
                    local what = layout .. " " .. d .. " " .. n
                    for i = 1, #all do
                        for j = i + 1, #all do
                            assert(not over(all[i], all[j]), what .. ": two things lie over each other")
                        end
                        -- the list's own box holds everything, so the mouse never leaves it on its way
                        local r = all[i]
                        assert(r[1] >= box.x - box.w / 2 - 0.01 and r[2] <= box.x + box.w / 2 + 0.01
                            and r[3] >= box.y - box.h / 2 - 0.01 and r[4] <= box.y + box.h / 2 + 0.01, what .. ": outside the box")
                    end
                    seen = seen + 1
                end
            end
        end
    end
    assert(seen > 300)
    -- an upright line writes the time on the free side, a row under its icons
    eq(ns.HudPlaces(3, "line", "down", "LEFT")[2].cap, "LEFT")
    eq(ns.HudPlaces(3, "line", "down", "RIGHT")[2].cap, "RIGHT")
    eq(ns.HudPlaces(3, "line", "right", "RIGHT")[2].cap, "BOTTOM")
    -- a double list: two columns, the times outside both
    local two = ns.HudPlaces(4, "double", "down", "RIGHT")
    eq(two[1].cap, "LEFT"); eq(two[2].cap, "RIGHT"); eq(two[1].y, two[2].y); eq(two[3].y < two[1].y, true)
end)

test("profiles: four fixed ones, each with its own pick and its slots off; a reset gives the advice back", function()
    local p = picks({ instance = "party" })
    Fake({ class = "WARRIOR", instance = "party" })
    local ns = enter(Load())
    eq(#ns.CONTEXTS, 5, "auto and the four profiles")
    local e = entry(ns, "elixir1")
    local other
    for _, c in ipairs(e.list) do if c.id ~= e.pick then other = c.id break end end
    assert(other, "another elixir to pin")
    eq(ns.ProfileEdited(), false)
    ns.PinItem("elixir1", other)
    e = entry(ns, "elixir1")
    eq(e.pick, other, "the player's own item"); eq(e.pinned, true)
    eq(ns.ProfileEdited(), true)
    -- another profile knows nothing of it
    ns.SetPref("context", "farm")
    eq(entry(ns, "elixir1").pick, p.elixir1, "farm keeps the advice")
    eq(ns.ProfileEdited(), false)
    ns.SetPref("context", "dungeon")
    eq(entry(ns, "elixir1").pick, other)
    ns.ResetProfile()
    eq(entry(ns, "elixir1").pick, p.elixir1); eq(entry(ns, "elixir1").pinned or false, false)
    -- a slot taken out by an older version comes back: no slot is ever off (owner, 2026-12-17)
    ns.cdb.profiles.dungeon.off = { food = true }
    ns.Invalidate()
    eq(ns.Profile().off, nil)
    for _, r in ipairs(ns.Kit()) do assert(r.state ~= "off", "never off") end
    eq(ns.ProfileEdited(), false)
    -- a broken save
    ns.cdb.profiles = 5
    eq(type(ns.Profile().pins), "table")
    ns.cdb.profiles = { dungeon = { pins = "x", off = 3 } }
    ns.Invalidate()
    assert(entry(ns, "elixir1"), "the kit still builds")
end)

test("the fight slots: health, the class's resource and a pre-pot; optional, with a cooldown, never the next thing", function()
    local p = picks({ instance = "raid", raid = { { name = "Tester", me = true } } })
    assert(p.health and p.resource and p.prepot, "all three have a pick")
    Fake({ class = "WARRIOR", instance = "raid", raid = { { name = "Tester", me = true } },
           items = { [p.health] = 5 }, cooldowns = { [p.health] = { 100000 - 30, 120 } } })
    local ns = enter(Load())
    local h = entry(ns, "health")
    eq(h.fight, true); eq(h.optional, true); eq(h.use, p.health)
    eq(h.cd, 90, "the cooldown left"); eq(h.cdDur, 120)
    local next = ns.Next()
    assert(not next or not ns.FIGHT[next.slot], "a fight potion is never the next thing to drink")
    for _, r in ipairs(ns.Lacks()) do assert(not ns.FIGHT[r.slot]) end
    -- the satchel: no ring, a shade of the cooldown's share
    local look = ns.HudLook(h)
    eq(look.ring, nil); eq(look.cd, 90); eq(look.shade, 0.75)
    -- ready again
    W.now = W.now + 100
    W.Fire("BAG_UPDATE_COOLDOWN")
    h = entry(ns, "health")
    eq(h.cd, 0)
    eq(ns.HudLook(h).shade, 0)
    -- a buff: the shade is what ran out, and it breathes when it ends
    eq(ns.HudLook({ state = "on", left = 900, at = W.now, pick = p.elixir1 }).ring, "ok")
    local soon = ns.HudLook({ state = "soon", left = 60, at = W.now, pick = p.elixir1 })
    eq(soon.ring, "soon"); eq(soon.pulse, true)
    assert(soon.shade > 0.9, "almost run out")
    eq(ns.HudLook(nil).shade, 0)
end)

test("what the kit gives: the stats added up by the spec's weights", function()
    Fake({ class = "WARRIOR" })
    local ns = enter(Load())
    local D = ns.Data()
    local a, b
    for id, it in pairs(D.items) do
        if it.stats and next(it.stats) and (tonumber(it.dur) or 0) > 0 then
            if not a then a = id elseif not b and id ~= a then b = id end
        end
    end
    local kit = { { slot = "elixir1", pick = a, state = "none" }, { slot = "elixir2", pick = b, state = "none" },
                  { slot = "boss", pick = a, state = "none" },
                  { slot = "drink", pick = a, state = "idle", optional = true } }
    local stat = next(D.items[a].stats)
    local sum = ns.KitStats(kit, { w = { [stat] = 5 } })
    eq(sum.slots, 2, "only what counts")
    eq(sum.stats[1].stat, stat, "the heaviest for the spec first")
    eq(sum.stats[1].value, D.items[a].stats[stat] + (D.items[b].stats[stat] or 0))
    eq(sum.hour, nil, "no cost of an hour")
end)

test("the boss picks itself: the boss of the fight, then the next one alive; only with the setting, only in a raid", function()
    Fake({ class = "WARRIOR", instance = "raid", raid = { { name = "Tester", me = true } }, boss = 250076 })
    local ns = enter(Load())
    local hyjal
    for _, raid in ipairs(ns.RAIDS) do if raid.key == "HYJAL" then hyjal = raid end end
    W.Fire("ENCOUNTER_START", 1, "x", 1, 40)
    eq(ns.cdb.boss, 250076, "the boss of the boss frames")
    W.Fire("ENCOUNTER_END", 1, "x", 1, 40, 0)
    eq(ns.cdb.boss, 250076, "a wipe changes nothing")
    W.Fire("ENCOUNTER_END", 1, "x", 1, 40, 1)
    eq(ns.cdb.boss, hyjal.bosses[3][1], "the next boss of the raid")
    -- the last boss goes back to the first one still alive
    ns.cdb.boss = hyjal.bosses[#hyjal.bosses][1]
    eq(ns.OnEncounterEnd(1), hyjal.bosses[1][1])
    -- a secret guid, an unknown creature, the setting off, outside a raid
    ns.cdb.boss = nil
    UnitGUID = function() return W.SECRET end
    eq(ns.EngagedBoss(), nil)
    UnitGUID = function() return "Creature-0-1-2-3-5-0000000000" end
    eq(ns.EngagedBoss(), nil); eq(ns.cdb.boss, nil)
    UnitGUID = function() return "Creature-0-1-2-3-250076-0000000000" end
    ns.SetPref("autoBoss", false)
    eq(ns.EngagedBoss(), nil)
    ns.SetPref("autoBoss", true)
    W.instance = "party"
    eq(ns.EngagedBoss(), nil)
    eq(ns.cdb.boss, nil)
end)

test("a ready check: a card of what the character lacks; the raid is told only by the setting and only by who started it", function()
    local p = picks({ instance = "raid", raid = { { name = "Tester", me = true }, { name = "Bob" } } })
    local function start(db)
        Fake({ class = "WARRIOR", instance = "raid", raid = { { name = "Tester", me = true }, { name = "Bob" } },
               items = { [p.elixir1] = 2 }, db = db })
        return enter(Load())
    end
    local ns = start(nil)
    W.Fire("READY_CHECK", "Tester", 30)
    eq(#W.toasts, 1, "one card")
    eq(W.toasts[1].key, "ready")
    assert(W.toasts[1].text:find(ns.SlotLabel(ns.KitEntry("elixir1")), 1, true), "names the place by its stat")
    eq(#W.chat, 0, "the raid is not told by itself")
    -- the setting on: my own check tells the raid, another player's never
    ns = start({ readyPost = true })
    W.Fire("READY_CHECK", "Bob", 30)
    eq(#W.chat, 0)
    W.Fire("READY_CHECK", "Tester", 30)
    assert(#W.chat >= 1, "told")
    eq(W.chat[1][2], "RAID")
    -- the card off, a fight, a pause, a secret name
    ns = start({ readyCard = false, readyPost = true })
    W.Fire("READY_CHECK", W.SECRET, 30)
    eq(#W.toasts, 0); eq(#W.chat, 0)
    ns = start({ readyPost = true })
    W.combat = true
    W.Fire("READY_CHECK", "Tester", 30)
    eq(#W.toasts, 0); eq(#W.chat, 0)
    W.combat = false
    ns.Pause(true)
    W.Fire("READY_CHECK", "Tester", 30)
    eq(#W.toasts, 0); eq(#W.chat, 0)
    -- nothing lacks: no card
    ns = start({ context = "farm" })
    ns.Lacks = function() return {} end
    W.Fire("READY_CHECK", "Tester", 30)
    eq(#W.toasts, 0)
end)

test("a whisper: one line of what a player lacks, only by the click, never in a fight, to yourself or twice", function()
    Fake({ class = "WARRIOR", instance = "raid", raid = { { name = "Anna", me = true }, { name = "Bob", class = "MAGE" } } })
    local ns = enter(Load())
    local L = ns.L
    eq(ns.WhisperLine({ food = true, elixirs = 1 }, nil, false), nil, "nothing to say")
    eq(ns.WhisperLine({ hidden = true }, "fire", true), nil, "a hidden member is never blamed")
    local line = ns.WhisperLine({ food = false, elixirs = 0 }, "fire", false)
    assert(line:find(L.W_FOOD, 1, true) and line:find(L.W_ELIXIR, 1, true) and line:find(L.SCHOOL_fire, 1, true))
    assert(ns.WhisperLine({ food = true, elixirs = 2 }, nil, true):find(L.W_FLASK, 1, true), "a flask when it is asked for")
    eq(ns.WhisperLine({ food = true, elixirs = 0, flask = true }, nil, false), nil, "a flask stands for the elixirs")
    ns.RaidScan()
    local bob, me
    for _, r in ipairs(ns.raid.rows) do if r.name == "Bob" then bob = r elseif r.me then me = r end end
    local text = ns.Whisper(bob)
    assert(text, "sent")
    eq(#W.chat, 1); eq(W.chat[1][2], "WHISPER"); eq(W.chat[1][3], "Bob")
    assert(#W.chat[1][1] <= ns.CHAT_MAX)
    local again, why = ns.Whisper(bob)
    eq(again, nil); eq(why, "wait")
    eq(select(2, ns.Whisper(me)), "none")
    W.now = W.now + ns.WHISPER_GAP + 1
    W.combat = true
    eq(select(2, ns.Whisper(bob)), "combat")
    W.combat = false
    ns.Pause(true)
    eq(ns.Whisper(bob), nil)
    eq(#W.chat, 1)
    -- every language has the line
    for _, tag in ipairs(ns.TAGS) do assert(ns.T[tag].WHISPER:find("%%s"), tag) end
end)

test("after a death: one notice of what fell off, none with the setting off", function()
    local p = picks({ instance = "party" })
    local function start(db)
        Fake({ class = "WARRIOR", instance = "party", db = db, items = { [p.elixir1] = 2, [p.food] = 5 },
               auras = { player = { { name = p.fed, left = 1500 } } } })
        local ns = enter(Load())
        ns.Kit()
        return ns
    end
    local ns = start(nil)
    eq(ns.wasOn.food ~= nil, true, "food was on")
    W.dead = true
    W.Fire("PLAYER_DEAD")
    W.auras.player = {}
    W.Fire("PLAYER_ALIVE")
    eq(#W.toasts, 0, "still a ghost")
    W.dead = false
    W.Fire("PLAYER_UNGHOST")
    W.now = W.now + 2
    W.RunTimers()
    eq(#W.toasts, 1); eq(W.toasts[1].key, "death")
    assert(W.toasts[1].text:find(ns.L.SLOT_food, 1, true), "names what fell off")
    assert(not W.toasts[1].text:find(ns.L.SLOT_elixir1, 1, true), "never what was not on")
    W.Fire("PLAYER_UNGHOST")
    W.now = W.now + 2
    W.RunTimers()
    eq(#W.toasts, 1, "once")
    -- the buff survived: nothing
    ns = start(nil)
    W.Fire("PLAYER_DEAD"); W.Fire("PLAYER_UNGHOST")
    W.now = W.now + 2; W.RunTimers()
    eq(#W.toasts, 0)
    -- the setting off
    ns = start({ deathNote = false })
    W.Fire("PLAYER_DEAD"); W.auras.player = {}; W.Fire("PLAYER_UNGHOST")
    W.now = W.now + 2; W.RunTimers()
    eq(#W.toasts, 0)
end)

test("the library as blocks in columns; two items side by side", function()
    Fake({ class = "WARRIOR" })
    local ns = enter(Load())
    local blocks, _, total = ns.LibraryBlocks({})
    local n = 0
    for _, b in ipairs(blocks) do
        assert(type(b.title) == "string" and #b.rows > 0, "a block has a head and rows")
        n = n + #b.rows
    end
    eq(n, total)
    local placed, tall = ns.LibraryColumns(blocks, 3, 0.5)
    eq(#placed, #blocks)
    local bottom = {}
    for _, pl in ipairs(placed) do
        assert(pl.col >= 1 and pl.col <= 3)
        assert(pl.top >= (bottom[pl.col] or 0) - 1e-9, "no block over another")
        bottom[pl.col] = pl.top + 1 + #pl.block.rows + 0.5
        assert(bottom[pl.col] <= tall + 1e-9)
    end
    assert(bottom[1] and bottom[2] and bottom[3], "all three columns are used")
    -- a comparison
    local D = ns.Data()
    local a, b
    for id, it in pairs(D.items) do
        if (tonumber(it.dur) or 0) > 0 then
            if not a then a = id elseif not b and it.dur ~= D.items[a].dur then b = id end
        end
    end
    local c = ns.Compare(a, b, function(id) return id == a and 100 or 300 end)
    eq(#c.rows, 5); eq(type(c.clash), "boolean")
    local by = {}
    for _, row in ipairs(c.rows) do by[row.key] = row end
    eq(by.dur.win, D.items[a].dur > D.items[b].dur and "a" or "b", "the longer one")
    eq(by.price.win, "a", "the cheaper one")
    eq(ns.Compare(a, -1), nil, "an unknown item")
    eq(ns.Compare(a, a, function() return 5 end).rows[3].win, nil, "the same is no winner")
    -- the page's picks: two at most, a third starts anew, a click on a picked one lets go
    ns.LibClick(a); ns.LibClick(b)
    eq(#ns.libPick, 2)
    ns.LibClick(a)
    eq(#ns.libPick, 1); eq(ns.libPick[1], b)
    ns.LibClick(a); ns.LibClick(-5)
    eq(#ns.libPick, 1); eq(ns.libPick[1], -5)
    ns.LibClick(-5)
    eq(ns.libPick, nil)
end)

test("the raid by groups: a cell per buff, the odd groups left and the even right, a hidden one has none", function()
    Fake({ class = "WARRIOR", instance = "raid", raid = {
        { name = "Anna", class = "PRIEST", group = 2, me = true }, { name = "Bob", class = "MAGE", group = 1 },
        { name = "Cid", class = "ROGUE", group = 2 } } })
    local ns = enter(Load())
    local names = ns.AuraNames()
    W.auras.raid1 = { { name = names.food, left = 600 }, { name = (next(names.elixir)), left = 600 } }
    ns.RaidScan()
    local groups = ns.RaidGroups("all")
    eq(#groups, 2); eq(groups[1].group, 1); eq(groups[2].group, 2)
    eq(#groups[2].rows, 2); eq(groups[2].ready, 1); eq(groups[1].ready, 0)
    -- the fixed places come first, then the elixirs
    eq(ns.RAID_FIXED[1], "food"); eq(ns.RAID_FIXED[2], "flask"); eq(ns.RAID_FIXED[3], "prot")
    local cells = ns.MemberCells({ food = true, elixirs = 1 }, nil, false)
    eq(cells[1].state, "on"); eq(cells[2].state, "dim"); eq(cells[3].state, "none")
    eq(cells[4].kind, "elixir"); eq(cells[4].state, "on"); eq(#cells, 4)
    cells = ns.MemberCells({ food = false, elixirs = 0 }, "fire", true)
    eq(cells[1].state, "no"); eq(cells[2].state, "no"); eq(cells[3].state, "no")
    eq(#cells, 3, "with a flask asked for, no elixir is asked for")
    cells = ns.MemberCells({ food = false, elixirs = 0 }, nil, false)
    eq(cells[4].kind, "elixir"); eq(cells[4].state, "no", "no elixir and no flask")
    eq(#ns.MemberCells({ flask = true, elixirs = 0, food = true }, nil, false), 3, "a flask stands for the elixirs")
    eq(ns.MemberCells({ hidden = true }, "fire", true), nil)
    -- the columns: odd groups left, even right, each in order and without holes
    local left, right = ns.RaidColumns({ { group = 1 }, { group = 2 }, { group = 4 }, { group = 5 }, { group = 7 }, { group = 8 } })
    eq(#left, 3); eq(left[1].group, 1); eq(left[2].group, 5); eq(left[3].group, 7)
    eq(#right, 3); eq(right[1].group, 2); eq(right[2].group, 4); eq(right[3].group, 8)
    ns.raidPick = "Bob"
    eq(ns.RaidPicked().name, "Bob")
    ns.raidPick = "Nobody"
    eq(ns.RaidPicked(), nil, "a member who left is not picked")
end)

test("the raid's exact buffs: which elixirs, flask and food each member has, what they give and how long", function()
    Fake({ class = "WARRIOR", instance = "raid", raid = {
        { name = "Anna", class = "PRIEST", group = 1, me = true }, { name = "Bob", class = "MAGE", group = 1 },
        { name = "Cid", class = "ROGUE", group = 2 }, { name = "Dee", class = "DRUID", group = 2 } } })
    local ns = enter(Load())
    ns.db.soonMin = 2
    local names = ns.AuraNames()
    local items = ns.Data().items
    -- a buff name leads to its item
    local flaskName, flaskId = next(names.flask)
    eq(type(flaskId), "number"); eq(items[flaskId].slot, "flask")
    local elixirs = {}
    for name, id in pairs(names.elixir) do elixirs[#elixirs + 1] = { name = name, id = id } end
    table.sort(elixirs, function(a, b) return a.id < b.id end)
    assert(#elixirs >= 10, "elixirs to drink")
    local bob = { { name = names.food, left = 1500, icon = 136000 }, { name = flaskName, left = 3000 } }
    for i = 1, 10 do bob[#bob + 1] = { name = elixirs[i].name, left = i == 2 and 60 or 900, icon = 1000 + i } end
    W.auras.raid2 = bob
    W.auras.raid3 = { { name = elixirs[1].name } }
    W.auras.raid4 = { W.SECRET, { name = names.food, left = 600 } }
    local raid = ns.RaidScan()
    local row = {}
    for _, r in ipairs(raid.rows) do row[r.name] = r end
    eq(row.Bob.elixirs, 10); eq(#row.Bob.buffs, 12)
    local cells = ns.MemberCells(row.Bob, nil, false)
    eq(#cells, 3 + ns.RAID_ELIXIRS, "at most eight elixirs in a row")
    eq(cells[1].buff.icon, 136000, "the game's own picture")
    eq(cells[1].buff.id, nil, "the dish is not known")
    eq(cells[2].buff.id, flaskId)
    eq(cells[4].buff.id, elixirs[1].id); eq(cells[4].buff.icon, 1001)
    eq(cells[4].soon, false); eq(cells[5].soon, true, "a minute left is about to end")
    local left, soon = ns.BuffLeft(cells[2].buff)
    eq(left, 3000); eq(soon, false)
    -- a buff without an end never counts as about to end
    local c = ns.MemberCells(row.Cid, nil, false)
    eq(c[1].state, "no"); eq(c[4].state, "on"); eq(c[4].soon, false)
    eq((ns.BuffLeft(c[4].buff)), nil)
    -- what a buff gives: the item's stats, the biggest first
    local gives = ns.BuffGives(elixirs[1].id)
    local n = 0
    for _ in pairs(items[elixirs[1].id].stats or {}) do n = n + 1 end
    eq(#gives, n)
    for i = 2, #gives do
        assert(gives[i - 1].pct == gives[i].pct and gives[i - 1].value >= gives[i].value or (gives[i].pct and not gives[i - 1].pct), "sorted")
    end
    eq(#ns.BuffGives(nil), 0)
    -- the card of the clicked member
    local card = ns.MemberCard(row.Bob, nil, false)
    eq(card.name, "Bob"); eq(card.group, 1); eq(card.elixirs, 10); eq(card.hidden, false)
    eq(#card.cells, 2 + ns.RAID_ELIXIRS); eq(card.cells[1].kind, "food"); eq(card.cells[2].id, flaskId)
    eq(card.cells[4].soon, true); eq(card.cells[4].left, 60)
    -- a member the game hides has no cells and is never called missing
    eq(row.Dee.verdict, "hidden"); eq(ns.MemberCells(row.Dee, nil, false), nil)
    card = ns.MemberCard(row.Dee, nil, false)
    eq(card.hidden, true); eq(#card.cells, 0)
    -- the page draws it: the picked member's card, and the counters in the footer
    ns.raidPick = "Bob"
    ns.Toggle()
    ns.ShowPage(2)
    local _, page = ns.Parts()
    assert(page.who:IsShown(), "the card shows")
    assert(page.who.name:GetText():find("Bob", 1, true), "the card names the member")
    eq(page.who.count:GetText(), ns.L.RAID_ELIXIRS:format(10))
    W.now = W.now + 4
    ns.Refresh()
    local status = page.status:GetText()
    assert(status:find(ns.L.R_HIDDEN, 1, true) and status:find(ns.L.R_NOFOOD, 1, true), "the counters: " .. status)
    -- in a fight nothing is read again
    local calls, last = W.calls, ns.raid
    W.combat = true
    W.auras.raid2 = {}
    eq(ns.RaidScan(), last, "the last reading stays")
    eq(W.calls, calls, "no aura is asked for in a fight")
    W.combat = false
    ns.Toggle()
end)

test("two items with one buff name: the name leads to the higher one", function()
    Fake({ class = "WARRIOR" })
    local ns = Load()
    local a, b
    for id, it in pairs(ns.Data().items) do
        if it.slot == "elixir" then
            if not a then a = id elseif (it.level or 0) ~= (ns.Data().items[a].level or 0) then b = id; break end
        end
    end
    local orig = C_Item.GetItemSpell
    C_Item.GetItemSpell = function(id) if id == a or id == b then return "Same Buff" end return orig(id) end
    enter(ns)
    local items = ns.Data().items
    local want = ((items[a].level or 0) > (items[b].level or 0)) and a or b
    eq(ns.AuraNames().elixir["Same Buff"], want)
    C_Item.GetItemSpell = orig
end)

test("the satchel's flight: the icons fly out along the list's shape, land at their places, and never move in a fight", function()
    local p = picks()
    Fake({ class = "WARRIOR", items = { [p.food] = 4, [p.elixir1] = 2 } })
    local ns = enter(Load())
    eq(ns.db.hudAnim, true, "on at first")
    -- the flight as plain numbers: it ends at the cell, starts near the satchel, whole only at the end
    for _, layout in ipairs(ns.HUD_LAYOUTS) do
        for _, d in ipairs(ns.HUD_DIRS) do
            for n = 1, ns.HUD_MAX do
                local cells = ns.HudPlaces(n, layout, d, "RIGHT")
                local total = ns.HudFlightTime(n)
                for i = 1, n do
                    local x, y, a = ns.HudFlight(cells, layout, d, i, total)
                    assert(math.abs(x - cells[i].x) < 0.001 and math.abs(y - cells[i].y) < 0.001, layout .. " ends at its place")
                    eq(a, 1)
                    local x0, y0, a0 = ns.HudFlight(cells, layout, d, i, 0)
                    local far = math.sqrt(cells[i].x ^ 2 + cells[i].y ^ 2)
                    assert(math.sqrt(x0 * x0 + y0 * y0) < far * 0.36, layout .. " starts at the satchel")
                    eq(a0, 0)
                end
            end
        end
    end
    eq(ns.HudFlight({}, "line", "right", 1, 0), nil)
    -- a ring starts at the top, a fan at the middle of its side
    local ring = ns.HudPlaces(4, "ring", "right", "RIGHT")
    local x0, y0 = ns.HudFlight(ring, "ring", "right", 3, 0)
    assert(math.abs(x0) < 0.001 and y0 > 0, "from the top")
    local fan = ns.HudPlaces(5, "fan", "left", "RIGHT")
    local fx, fy = ns.HudFlight(fan, "fan", "left", 1, 0)
    assert(fx < 0 and math.abs(fy) < 0.001, "from the middle of the left side")
    -- in the game: the mouse opens the list, the icons fly and land
    ns.SetPref("hud", true)
    local hud = ns.HudFrame()
    ns.hudMouse = true
    hud.main:GetScript("OnEnter")(hud.main)
    eq(ns.HudFlying(), true)
    eq(hud.icons[1].fade, 0)
    ns.HudTick(0.05)
    eq(ns.HudFlying(), true)
    assert(hud.icons[1].fade > 0 and hud.icons[1].fade < 1, "on its way")
    ns.HudTick(1)
    eq(ns.HudFlying(), false)
    eq(hud.icons[1].fade, 1)
    eq(hud.icons[2].fade, 1)
    -- a fight that starts in the middle of a flight lands them first; nothing is refused
    ns.hudMouse = false
    ns.HudTick(1)
    eq(ns.HudIsOpen(), false)
    ns.hudMouse = true
    hud.main:GetScript("OnEnter")(hud.main)
    ns.HudTick(0.05)
    eq(ns.HudFlying(), true)
    W.Fire("PLAYER_REGEN_DISABLED")
    W.combat = true
    eq(ns.HudFlying(), false, "landed before the lockdown")
    eq(hud.icons[1].fade, 1)
    eq(hud.list:IsShown(), true, "a list open under the mouse stays open")
    eq(rawget(hud.list, "_autohide"), 0.3, "and goes on the game's auto hide")
    ns.HudTick(0.05)
    ns.HudFly(0.05)
    eq(#W.blocked, 0)
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    ns.hudMouse = false
    ns.HudTick(1)
    -- the switch takes the motion away: the list opens at once
    ns.SetPref("hudAnim", false)
    ns.hudMouse = true
    hud.main:GetScript("OnEnter")(hud.main)
    eq(ns.HudIsOpen(), true)
    eq(ns.HudFlying(), false)
    eq(hud.icons[1].fade, 1)
    -- and so does Reduce motion
    ns.hudMouse = false
    ns.HudTick(1)
    ns.SetPref("hudAnim", true)
    GulliToolkitDB = GulliToolkitDB or {}
    GulliToolkitDB.calm = true
    ns.hudMouse = true
    hud.main:GetScript("OnEnter")(hud.main)
    eq(ns.HudFlying(), false, "calm: no flight")
    GulliToolkitDB.calm = nil
end)

test("faces and pictures: a spec's own picture, a boss's display id, a stat's icon", function()
    Fake({ class = "PRIEST" })
    local ns = enter(Load())
    eq(ns.SpecIcon(2, "PRIEST"), "Interface\\Icons\\Spell_Holy_GuardianSpirit", "Holy is not the paladin's bolt")
    assert(ns.SpecIcon(2, "PRIEST") ~= ns.SpecIcon(1, "PALADIN"))
    -- the game's own picture of the specialization wins
    GetSpecializationInfoByID = function(id) return id, "Holy", "", 237542 end
    eq(ns.SpecIcon(2, "PRIEST"), 237542)
    GetSpecializationInfoByID = nil
    local seen = {}
    for _, raid in ipairs(ns.RAIDS) do
        for _, b in ipairs(raid.bosses) do
            -- a boss no source has a display id for yet (Umbrinoth) shows the plain boss icon
            assert(b[4] == nil or (type(b[4]) == "number" and b[4] > 0), b[2] .. " has a face or none")
            if b[4] then
                assert(not seen[b[4]], b[2] .. " shares no face")
                seen[b[4]] = true
            end
            assert(b[3] == nil or type(b[3]) == "string")
        end
    end
    local list, env = ns.ShownKit()
    local n = 0
    for _, row in ipairs(ns.OverviewRows(list, env, true)) do
        if row.kv and row.pic then
            n = n + 1
            assert(row.pic:find("^Interface\\Icons\\"), "a game icon")
        end
    end
    assert(n > 0, "the stats have pictures")
    for stat in pairs(ns.Data().weights.PRIEST[2].w or {}) do
        assert(ns.STAT_ICON[stat], stat .. " has an icon")
    end
end)

test("the hub: registered with its window, its frame and its pause", function()
    Fake({ class = "WARRIOR", hub = true })
    local ns = enter(Load())
    local r = W.registered
    eq(r.key, "BuffAdvisor"); eq(r.slash, "/gba")
    assert(r.window and r.pause and r.reset and r.move and r.export and r.summary, "the contract")
    eq(r.frames[1].key, "hud")
    eq(r.frames[1].get(), false, "the frame starts hidden")
    r.frames[1].set(true)
    eq(ns.db.hud, true)
    r.reset()
    eq(ns.db.hud, false)
    local w = r.window()
    assert(w, "the window for the hub")
    assert(w.size, "one of the two widths")
    local text = r.summary()
    assert(text == nil or type(text) == "string")
    eq(r.export()[1].db, "GulliBuffAdvisorDB")
end)

test("broken saved variables start clean", function()
    Fake({ class = "WARRIOR", db = { context = 5, soonMin = "x", hudPoint = "bad" }, cdb = { spec = 9, boss = "z" } })
    local ns = enter(Load())
    eq(ns.db.context, "auto")
    eq(ns.SpecIndex() >= 1 and ns.SpecIndex() <= 3, true)
    eq(ns.Boss(), nil)
    ns.SetPref("hud", true)
    eq(ns.HudShown(), true, "a broken place falls back to the default one")
    -- the right kind with nonsense inside
    Fake({ class = "WARRIOR", db = { context = "nowhere", soonMin = 0 / 0, hudPoint = { "MIDDLE", "CENTER", 1, 2 }, notify = "yes" } })
    ns = enter(Load())
    eq(ns.db.context, "auto"); eq(ns.db.soonMin, 2); eq(ns.db.hudPoint, nil); eq(ns.db.notify, true)
    Fake({ class = "WARRIOR", db = { soonMin = 5, hudPoint = { "TOP", "CENTER", 10, -20 }, notify = false } })
    ns = enter(Load())
    eq(ns.db.soonMin, 5); eq(ns.db.hudPoint[4], -20); eq(ns.db.notify, false, "a good save stays")
end)

test("the raid: a member out of sight or offline is hidden, never without food", function()
    Fake({ class = "WARRIOR", instance = "raid", raid = {
        { name = "Anna", me = true, sight = false }, { name = "Far", sight = false }, { name = "Off", offline = true },
        { name = "Odd", sight = W.SECRET }, { name = "Near" } } })
    local ns = enter(Load())
    local raid = ns.RaidScan()
    local by = {}
    for _, r in ipairs(raid.rows) do by[r.name] = r.verdict end
    eq(by.Far, "hidden"); eq(by.Off, "hidden"); eq(by.Odd, "hidden", "an empty list the game cannot vouch for")
    eq(by.Near, "no"); eq(by.Anna, "no", "the player is always in sight")
    local text = table.concat(ns.RaidLines(raid, false), "\n")
    assert(not text:find("Far", 1, true) and not text:find("Off", 1, true) and not text:find("Odd", 1, true), text)
    W.auras.raid4 = { { name = ns.AuraNames().food, left = 600 } }
    for _, r in ipairs(ns.RaidScan().rows) do if r.name == "Odd" then eq(r.verdict, "no", "buffs that show count") end end
end)

test("the raid page: a change in a fight is read after it, and a queued group is told on its channel", function()
    Fake({ class = "WARRIOR", instance = "raid", raid = { { name = "Anna", me = true }, { name = "Bob" } } })
    local ns = enter(Load())
    ns.Toggle(); ns.ShowPage(2)
    local before = ns.raid
    W.combat = true
    W.raid[3] = { name = "Cid" }
    W.Fire("GROUP_ROSTER_UPDATE")
    W.now = W.now + 2; W.RunTimers()
    eq(ns.raid, before, "not in the fight")
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    W.now = W.now + 2; W.RunTimers()
    eq(ns.raid.total, 3, "read after it")
    ns.Toggle()
    W.queued = true
    assert(ns.Post(true))
    W.queued = nil
    eq(W.chat[1][2], "INSTANCE_CHAT")
end)

test("another character with my first name does not start my ready check", function()
    Fake({ class = "WARRIOR", instance = "raid", name = "Bullet", db = { readyPost = true },
           raid = { { name = "Bullet Rainy", me = true }, { name = "Bullet Storm" } } })
    NameUtil = { GetUnmodifiedUnitFullName = function(u) return u == "player" and "Bullet Rainy" or nil end }
    local ns = enter(Load())
    W.Fire("READY_CHECK", "Bullet Storm", 30)
    eq(#W.chat, 0, "someone else's")
    W.Fire("READY_CHECK", "Bullet Rainy", 30)
    NameUtil = nil
    assert(#W.chat >= 1, "mine")
end)

test("secret weapon buffs and a secret answer about hiding are unsure, never an error", function()
    Fake({ class = "WARRIOR", instance = "raid", worn = { [16] = 1 }, weapon = { main = 100 } })
    local ns = enter(Load())
    W.weapon.main = W.SECRET
    ns.Invalidate()
    eq(entry(ns, "main").state, "unsure")
    W.hiding = W.SECRET
    eq(ns.AurasHidden(), true)
    W.hiding = nil
end)

test("buffs that end soon: a burst looks once, a fight not at all, its end does, and the next buff is planned", function()
    local p = picks({ instance = "raid" })
    Fake({ class = "WARRIOR", items = { [p.food] = 4, [p.elixir1] = 4 }, instance = "raid",
           auras = { player = { { name = p.fed, left = 300 }, { name = "Buff" .. p.elixir1, left = 600 } } } })
    local ns = enter(Load())
    W.now = W.now + 1; W.RunTimers()
    local looks, check = 0, ns.CheckSoon
    ns.CheckSoon = function() looks = looks + 1; check() end
    for _ = 1, 20 do W.Fire("UNIT_AURA", "player") end
    W.now = W.now + 1; W.RunTimers()
    eq(looks, 1, "one look for the burst")
    W.combat = true
    local timers = #W.timers
    for _ = 1, 20 do W.Fire("UNIT_AURA", "player") end
    eq(#W.timers, timers, "no timer in a fight")
    -- the food enters its last minutes in the fight
    W.auras.player = { { name = p.fed, left = 60 }, { name = "Buff" .. p.elixir1, left = 360 } }
    W.now = W.now + 240; W.RunTimers()
    eq(#W.toasts, 0)
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    W.now = W.now + 1; W.RunTimers()
    eq(#W.toasts, 1, "told after the fight")
    W.auras.player = { { name = "Buff" .. p.elixir1, left = 110 } }
    W.now = W.now + 250; W.RunTimers()
    eq(#W.toasts, 2, "the next buff without another event")
end)

test("after a death: buffs a boss fight hid, and a revive in the fight", function()
    local p = picks({ instance = "raid" })
    Fake({ class = "WARRIOR", instance = "raid", items = { [p.food] = 5 },
           auras = { player = { { name = p.fed, left = 1500 } } } })
    local ns = enter(Load())
    ns.Kit()
    -- the boss hides the buffs, the kit is read again
    W.combat, W.hiding = true, true
    W.auras.player = {}
    W.Fire("UNIT_AURA", "player")
    eq(ns.KitEntry("food").state, "unsure")
    W.dead = true; W.Fire("PLAYER_DEAD")
    W.dead = false; W.Fire("PLAYER_ALIVE")
    W.now = W.now + 2; W.RunTimers()
    eq(#W.toasts, 0, "nothing in the fight")
    W.combat, W.hiding = false, nil
    W.Fire("PLAYER_REGEN_ENABLED")
    W.now = W.now + 2; W.RunTimers()
    eq(#W.toasts, 1, "told after it"); eq(W.toasts[1].key, "death")
end)

test("the book: alone the window wears its cover, in the hub it looks like every module", function()
    Fake({ class = "WARRIOR" })
    local ns = enter(Load())
    eq(ns.BookParts(), nil, "loading builds no cover")
    local f = ns.Window()
    f:Show()
    ns.Refresh()
    eq(ns.IsBook(), true, "alone it is a book")
    local book = ns.BookParts()
    eq(book.stud:IsShown(), true, "the stud closes it")
    eq(f.close:IsShown(), false, "in place of the cross")
    eq(book.bands[1]:IsShown(), true, "the cover")
    eq(#book.tabs, 4, "a bookmark per page")
    assert(#ns.BOOK_RIBBONS >= #book.tabs, "each with its colour")
    for _, tab in ipairs(book.tabs) do eq(tab:IsShown(), true, "the bookmarks show") end
    assert(ns.PageTop() < 20, "the page starts right under the header")
    ns.BookTab(3):GetScript("OnClick")(ns.BookTab(3))
    local _, _, lib = ns.Parts()
    assert(lib.page, "a bookmark opens its page")
    ns.ShowPage(1)
    f.docked = true
    ns.Refresh()
    eq(ns.IsBook(), false, "docked it is no book")
    eq(book.stud:IsShown(), false, "no stud")
    eq(book.bands[1]:IsShown(), false, "no cover")
    for _, tab in ipairs(book.tabs) do eq(tab:IsShown(), false, "no bookmarks") end
    assert(ns.PageTop() >= 30, "under the page tabs")
    f.docked = false
    ns.Refresh()
    eq(ns.IsBook(), true, "and alone again it is a book")
end)

test("the shopping list: what the kit lacks, only with Auctionator", function()
    Fake({ class = "WARRIOR" })
    local ns = enter(Load())
    eq(ns.CanList(), false)
    eq(ns.ExportList(), nil)
    Fake({ class = "WARRIOR", auctionator = true })
    ns = enter(Load())
    eq(ns.CanList(), true)
    local n = ns.ExportList()
    assert(n and n > 0, "the missing items")
    eq(#W.lists[1][2], n)
end)

test("the rogue's elixirs are the stacking report's: agility, strength, attack power (owner's report of 2026-12-16)", function()
    for _, tabs in ipairs({ { 31, 0, 0 }, { 0, 31, 0 }, { 0, 0, 31 } }) do
        Fake({ class = "ROGUE", instance = "raid", tabs = tabs })
        local ns = enter(Load())
        local got = {}
        for _, r in ipairs(ns.Kit()) do if r.slot:match("^elixir") then got[#got + 1] = ns.Item(r.pick).name end end
        eq(table.concat(got, ", ", 1, 3), "Elixir of the Mongoose, Juju Power, Juju Might", "the rogue's elixirs")
    end
    -- every spec of every class has a plan of two to four places; at 60 the block is full: every
    -- place holds an elixir, as many as stack (owner's word of 2026-12-16)
    for _, class in ipairs({ "WARRIOR", "ROGUE", "MAGE", "PRIEST", "WARLOCK", "HUNTER", "DRUID", "SHAMAN", "PALADIN" }) do
        Fake({ class = class, instance = "raid" })
        local ns = enter(Load())
        for i, spec in ipairs(ns.Specs(class)) do
            ns.cdb.spec = i
            ns.Invalidate()
            local plan = ns.ElixirPlan(class, spec.key)
            assert(plan and #plan >= 2 and #plan <= 4, class .. " " .. spec.key .. " has a plan")
            local n, kept = 0, 0
            for _, r in ipairs(ns.Kit()) do if r.slot:match("^elixir") then n = n + 1; kept = kept + 1 end end
            -- the places under the threshold still stack: shown under the elixirs, not asked for
            for _, r in ipairs(ns.Kit().extra) do n = n + 1; assert(r.slot:match("^elixir"), "only elixirs fold") end
            assert(n >= 5 and n <= #ns.ELIXIR_SLOTS, class .. " " .. spec.key .. " elixirs: " .. n)
            assert(kept >= 2, class .. " " .. spec.key .. " keeps its plan's places: " .. kept)
        end
    end
end)

test("the kit list in parts: a head before each part, in the order of the slots", function()
    Fake({ class = "ROGUE", instance = "raid" })
    local ns = enter(Load())
    local rows = ns.KitBlocks(ns.Kit())
    local heads, seen = {}, {}
    for i, r in ipairs(rows) do
        if r.head then
            assert(not seen[r.head], "one head per part")
            seen[r.head] = true
            heads[#heads + 1] = r.head
            assert(ns.L["KIT_GROUP_" .. r.head:upper()], "a name for " .. r.head)
            assert(rows[i + 1] and not rows[i + 1].head, "a head has rows")
        else
            eq(ns.SlotGroup(r.slot), heads[#heads], r.slot .. " under its head")
        end
    end
    local order = {}
    for i, g in ipairs(ns.KIT_GROUPS) do order[g.key] = i end
    for i = 2, #heads do assert(order[heads[i]] > order[heads[i - 1]], "the parts in order") end
    eq(heads[1] .. " " .. heads[2] .. " " .. heads[#heads], "flask elixirs fight", "the parts")
    for _, slot in ipairs(ns.SLOTS) do assert(ns.SlotGroup(slot), slot .. " has a part") end
end)

test("the natural flasks say what the game's tooltip says: 30 Stamina, 2% (owner's report of 2026-12-16)", function()
    Fake({})
    local ns = Load()
    for _, id in ipairs({ 274273, 274274, 274275, 274276 }) do
        local it = ns.Item(id)
        eq(it.stats.STAMINA, 30, it.name .. " stamina")
        for k, v in pairs(it.stats) do if k ~= "STAMINA" then eq(v, 2, it.name .. " " .. k) end end
    end
end)

test("the elixir block: never one stat twice, crit counted once, the plan's stats first, every place asked for in a raid", function()
    local function kit(spec)
        Fake(spec)
        local ns = enter(Load())
        return ns, ns.Kit()
    end
    for _, spec in ipairs({
        { class = "WARRIOR", instance = "raid", tabs = { 0, 31, 0 } },
        { class = "WARRIOR", instance = "raid", tabs = { 0, 0, 31 } },
        { class = "MAGE", instance = "raid", tabs = { 0, 31, 0 } },
        { class = "ROGUE", instance = "raid", tabs = { 0, 31, 0 } },
        { class = "HUNTER", instance = "raid", tabs = { 0, 31, 0 } },
        { class = "PRIEST", instance = "raid", tabs = { 0, 31, 0 } },
    }) do
        local ns, list = kit(spec)
        local elixirs, first = {}, nil
        for _, r in ipairs(list) do
            if r.slot:match("^elixir") then
                local it = ns.Item(r.pick)
                for _, o in ipairs(elixirs) do
                    assert(not ns.Shares(it, o, true), spec.class .. ": two elixirs give one stat")
                end
                elixirs[#elixirs + 1] = it
                if r.slot == "elixir1" then first = r.list[1].score end
                eq(r.optional, false, "every elixir that stacks is asked for in a raid")
                assert(first, "a first elixir")
                local env = ns.Env()
                local plan = ns.ElixirPlan(env.class, env.spec)
                local at = tonumber(r.slot:match("%d"))
                if plan[at] then
                    assert(it.stats[plan[at]], spec.class .. " " .. r.slot .. " gives its plan's stat")
                else
                    assert(r.list[1].score > 0, spec.class .. " " .. r.slot .. " helps the spec")
                end
            end
        end
        -- with the folded ones (under the threshold) the block holds every elixir that stacks
        local folded = #(list.extra or {})
        -- five at least: the Stamina, Intellect and Spirit of elixirs count for nothing beside the raid's buffs
        assert(#elixirs + folded >= 5 and #elixirs + folded <= #ns.ELIXIR_SLOTS, spec.class .. " fills the block")
    end
    -- Juju Might and Firewater are one place: never both
    for _, tabs in ipairs({ { 0, 31, 0 }, { 31, 0, 0 } }) do
        local ns, list = kit({ class = "WARRIOR", instance = "raid", tabs = tabs })
        local ap = 0
        for _, r in ipairs(list) do
            local it = r.slot:match("^elixir") and ns.Item(r.pick)
            if it and it.stats.ATTACK_POWER then ap = ap + 1 end
        end
        assert(ap <= 1, "one attack power elixir")
    end
    -- a pinned elixir keeps the later ones off its stat
    Fake({ class = "WARRIOR", instance = "raid", tabs = { 0, 31, 0 } })
    local ns = enter(Load())
    ns.PinItem("elixir1", 12460)
    for _, r in ipairs(ns.Kit()) do
        if r.slot ~= "elixir1" and r.slot:match("^elixir") then
            assert(not ns.Item(r.pick).stats.ATTACK_POWER, "no Firewater beside Juju Might")
        end
    end
end)

test("explosives: for every role; an engineer's own only with the skill", function()
    local function bomb(spec)
        Fake(spec)
        local ns = enter(Load())
        local e = entry(ns, "bomb")
        return e, ns
    end
    local e, ns = bomb({ class = "WARRIOR", tabs = { 0, 31, 0 } })
    assert(e, "a warrior has the slot")
    eq(ns.Item(e.pick).eng, nil, "without Engineering only what anyone can throw")
    eq(e.optional, true); eq(e.fight, true)
    assert(not ns.NOT_NEXT or ns.NOT_NEXT.bomb, "never the next thing")
    e = bomb({ class = "WARRIOR", tabs = { 0, 31, 0 }, eng = 300 })
    eq(e.pick, 10646, "an engineer throws a sapper")
    e, ns = bomb({ class = "WARRIOR", tabs = { 0, 31, 0 }, eng = 150 })
    eq(ns.Item(e.pick).eng, nil, "below a sapper's skill: what anyone can throw")
    -- the skill is read again when it changes
    W.eng = 210
    W.Fire("SKILL_LINES_CHANGED")
    eq(entry(ns, "bomb").pick, 10646, "the sapper at 205")
    assert(bomb({ class = "PRIEST", tabs = { 0, 31, 0 } }), "a healer throws too")
    assert(bomb({ class = "WARRIOR", tabs = { 0, 0, 31 } }), "a tank throws too")
end)

test("rune or tea: a rune for mana, tea for energy, a root for a warrior", function()
    local function rune(class, tabs)
        Fake({ class = class, tabs = tabs or { 31, 0, 0 } })
        local ns = enter(Load())
        local e = entry(ns, "rune")
        return e and e.pick, ns
    end
    eq((rune("ROGUE")), 7676, "Thistle Tea")
    eq((rune("DRUID", { 0, 31, 0 })), 7676, "a cat drinks tea too")
    eq((rune("WARRIOR")), 11951, "Whipper Root")
    local mage = rune("MAGE")
    assert(mage == 12662 or mage == 20520, "a rune for mana")
    local _, ns = rune("MAGE")
    eq(entry(ns, "rune").fight, true)
    eq(entry(ns, "rune").state ~= "on", true, "never asked for as a buff")
end)

test("a weapon holds an imbue and an oil or stone: both are read from its tooltip", function()
    Fake({ class = "ROGUE", tabs = { 0, 31, 0 }, worn = { [16] = 1, [17] = 2 } })
    local ns = enter(Load())
    local imbue, imbue2, main, off = entry(ns, "imbue"), entry(ns, "imbue2"), entry(ns, "main"), entry(ns, "off")
    assert(imbue and imbue2 and main and off, "a rogue has poisons and stones on both hands")
    eq(ns.Item(imbue.pick).family, "Instant"); eq(ns.Item(imbue2.pick).family, "Deadly")
    assert(not ns.Item(main.pick).own, "a stone, not a poison")
    for _, c in ipairs(off.list) do assert(not c.it.oil, "no oil on the off hand") end
    eq(ns.UseAction({ slot = "imbue2", use = imbue2.pick }).macrotext, "/use item:" .. imbue2.pick .. "\n/use 17")
    -- the poison alone: the poison is on, the stone is not
    local function read(weapon, enchants)
        Fake({ class = "ROGUE", tabs = { 0, 31, 0 }, worn = { [16] = 1, [17] = 2 }, weapon = weapon, enchants = enchants })
        local n = enter(Load())
        return entry(n, "imbue").state, entry(n, "main").state
    end
    local poison = ns.Item(imbue.pick).name
    local a, b = read({ main = 1500 }, { [16] = { poison } })
    eq(a, "on"); eq(b, "none")
    a, b = read({ main = 1500 }, { [16] = { poison, "Sharpened (+8 Damage)" } })
    eq(a, "on"); eq(b, "on", "two lines: both are on")
    a, b = read({ main = 1500 }, { [16] = { "Sharpened (+8 Damage)" } })
    eq(a, "unsure"); eq(b, "unsure", "a line that names neither is never called missing")
    a, b = read({ main = 1500 }, nil)
    eq(a, "on"); eq(b, "on", "a tooltip the game does not give: as before")
    -- a shaman puts an oil or stone beside the spell; a hunter never gets an oil
    Fake({ class = "SHAMAN", tabs = { 0, 31, 0 }, worn = { [16] = 1 } })
    ns = enter(Load())
    assert(entry(ns, "main"), "a shaman's weapon takes a stone or oil")
    Fake({ class = "SHAMAN", tabs = { 0, 31, 0 }, worn = { [16] = 1 }, weapon = { main = 1500 }, enchants = { [16] = { "Rockbiter 9" } } })
    ns = enter(Load())
    eq(entry(ns, "main").state, "unsure", "the spell's line is not the stone")
    Fake({ class = "HUNTER", tabs = { 0, 31, 0 }, worn = { [16] = 1 } })
    ns = enter(Load())
    for _, c in ipairs((entry(ns, "main") or { list = {} }).list) do assert(not c.it.oil, "no oil for a hunter") end
    Fake({ class = "DRUID", tabs = { 0, 31, 0 }, worn = { [16] = 1 } })
    ns = enter(Load())
    eq(entry(ns, "main"), nil, "a cat's weapon does not swing")
end)

test("Blasted Lands, chili and the zone flasks", function()
    Fake({ class = "WARRIOR", instance = "raid", tabs = { 0, 31, 0 } })
    local ns = enter(Load())
    eq(entry(ns, "blasted").pick, 8410, "R.O.I.D.S. for a warrior")
    eq(entry(ns, "blasted").optional, false, "everything that stacks is asked for")
    eq(entry(ns, "chili").pick, 12217); eq(entry(ns, "chili").optional, false)
    Fake({ class = "WARRIOR", instance = "none", tabs = { 0, 31, 0 } })
    ns = enter(Load())
    ns.SetPref("context", "farm")
    eq(entry(ns, "blasted").optional, true, "farming goes light")
    Fake({ class = "MAGE", instance = "raid", tabs = { 0, 31, 0 } })
    ns = enter(Load())
    eq(entry(ns, "chili"), nil, "a caster does not melee")
    -- a Blasted Lands buff stacks with the raid's buffs, so Cerebral Cortex keeps its Intellect
    -- beside Arcane Intellect (Raidfold, Wowhead; 1.8.0 left the mage without one)
    eq(entry(ns, "blasted").pick, 8423, "Cerebral Cortex Compound for a mage")
    eq(entry(ns, "blasted").optional, false)
    for _, c in ipairs(entry(ns, "flask").list) do assert(not c.it.melee, "no melee flask for a caster") end
    -- outside a raid a zone flask is only its stamina
    Fake({ class = "WARRIOR", instance = "party", tabs = { 0, 31, 0 } })
    ns = enter(Load())
    for _, c in ipairs(entry(ns, "flask").list) do
        if c.it.zone then
            local w = ns.Env().w
            eq(c.score, ns.Score({ stats = { STAMINA = c.it.stats.STAMINA } }, w))
        end
    end
    -- in the raid for Onyxia too
    Fake({ class = "WARRIOR", instance = "raid", tabs = { 0, 31, 0 }, db = { context = "raid" } })
    ns = enter(Load())
    ns.SetBoss(10184)
    eq(ns.Env().zoneRaid, false, "Onyxia's lair is no zone of these flasks")
    assert(not ns.Item(entry(ns, "flask").pick).zone, "a plain flask for Onyxia")
    ns.SetBoss(249790)
    eq(ns.Env().zoneRaid, true)
    -- the drink slot is alcohol only: Firewater is an elixir
    for _, c in ipairs(entry(ns, "drink") and entry(ns, "drink").list or {}) do eq(c.it.slot, "drink") end
    -- effects in words
    local fx = ns.Effect(ns.Item(7676)); assert(fx:find("100"), fx)
    assert(ns.Effect(ns.Item(10646)):find("600"))
    assert(ns.Effect(ns.Item(274276)):find("%%"), "haste in percent")
end)

test("elixir places are named by the stat they aim for", function()
    -- a holy priest: the plan's stats in order, MP5 short
    Fake({ class = "PRIEST", instance = "raid", tabs = { 0, 31, 0 } })
    local ns = enter(Load())
    local by = {}
    for _, r in ipairs(ns.Kit()) do by[r.slot] = r end
    eq(by.elixir1.aim, "MP5"); eq(ns.SlotLabel(by.elixir1), "MP5")
    eq(by.elixir2.aim, "HEALING"); eq(ns.SlotLabel(by.elixir2), ns.L.STAT_HEALING)
    eq(by.elixir3.aim, "CRIT", "the crit: Intellect is Arcane Intellect's")
    for slot, r in pairs(by) do
        if slot:match("^elixir") then assert(r.aim and ns.STAT_ICON[r.aim], slot .. " has a stat with a picture")
        else
            eq(r.aim, nil, slot)
            eq(ns.SlotLabel(r), ns.L["SLOT_" .. slot])
        end
    end
    -- the plan's stat when the item gives it, else the heaviest for the spec; crit only on its carrier
    local w = { STAMINA = 1, INTELLECT = 0.5, CRIT = 20 }
    eq(ns.Aim({ stats = { INTELLECT = 10, STAMINA = 30 } }, "INTELLECT", w), "INTELLECT")
    eq(ns.Aim({ stats = { INTELLECT = 10, STAMINA = 30 } }, "MP5", w), "STAMINA")
    eq(ns.Aim({ stats = { SPIRIT = 0, CRIT = 2, INTELLECT = 1 } }, nil, w), "INTELLECT")
    eq(ns.Aim({ stats = { SPIRIT = 0, CRIT = 2, INTELLECT = 1 } }, nil, w, true), "CRIT")
    eq(ns.Aim(nil, "MP5", w), nil)
    -- another class looked at gets its labels too
    ns.SetView("WARLOCK", 1)
    local first
    for _, r in ipairs(ns.ShownKit()) do if r.slot == "elixir1" then first = r end end
    eq(first.aim, "SPELL_DAMAGE")
end)

test("crit once: one elixir carries the crit, the others give way to plain or cheaper equals", function()
    local CRIT = { [13452] = true, [250337] = true, [250338] = true, [250348] = true, [250351] = true }
    local function block(ns)
        local by, crits = {}, 0
        for _, r in ipairs(ns.Kit()) do
            if r.slot:match("^elixir") then
                by[r.pick] = r
                if CRIT[r.pick] then crits = crits + 1 end
            end
        end
        return by, crits
    end
    -- a retribution paladin: the Grizzly carries the crit, Agility comes from a plain elixir, not the Mongoose
    Fake({ class = "PALADIN", instance = "raid", tabs = { 0, 0, 31 } })
    local ns = enter(Load())
    local by, crits = block(ns)
    eq(crits, 1, "one crit elixir")
    assert(by[250351], "the Grizzly carries the crit")
    assert(not by[13452], "no Mongoose beside it")
    local r
    for _, e in pairs(by) do if e.critOnce then r = e end end
    if r then
        assert(CRIT[r.critOnce] and by[r.critOnce], "a swap names the elixir that gives the crit")
        local why = ns.Why(r, ns.Env())
        assert(why:find(ns.ItemName(r.critOnce), 1, true), why)
        eq(r.list[1].id, r.pick, "the pick heads its list")
    end
    for id, e in pairs(by) do
        for _, o in pairs(by) do
            if o ~= e then assert(not ns.Shares(ns.Item(id), ns.Item(o.pick), true), "no stat twice") end
        end
    end
    -- a caster: every crit elixir is only its crit (its Intellect or Spirit is the raid's), so one of them
    Fake({ class = "MAGE", instance = "raid", tabs = { 0, 31, 0 } })
    ns = enter(Load())
    by, crits = block(ns)
    eq(crits, 1, "one crit elixir for a mage")
    -- with prices, the cheaper of two equal elixirs wins (Cunning's Intellect counts for nothing:
    -- it is Greater Agility for a paladin)
    for _, case in ipairs({ { 9187, 250328 }, { 250328, 9187 } }) do
        Fake({ class = "PALADIN", instance = "raid", tabs = { 0, 0, 31 }, auctionator = true,
               prices = { [case[1]] = 50000, [case[2]] = 20000 } })
        ns = enter(Load())
        by, crits = block(ns)
        eq(crits, 1)
        assert(by[case[2]] and not by[case[1]], "the cheaper Agility elixir")
    end
    -- a spec with one crit elixir keeps it
    Fake({ class = "WARLOCK", instance = "raid", tabs = { 0, 0, 31 } })
    ns = enter(Load())
    by, crits = block(ns)
    eq(crits, 1, "a warlock keeps its one crit elixir")
    -- the player's own pick is never swapped, and it carries the crit
    Fake({ class = "PALADIN", instance = "raid", tabs = { 0, 0, 31 } })
    ns = enter(Load())
    ns.PinItem("elixir2", 13452)
    by, crits = block(ns)
    assert(by[13452] and by[13452].pinned, "the pinned Mongoose stays")
    eq(crits, by[250351] and 2 or 1, "the Grizzly gives way unless nothing plain is as strong")
end)

test("prices: a Juju costs what its E'ko does, and the kit's one-time cost adds one of each", function()
    Fake({ class = "WARRIOR", instance = "raid", tabs = { 0, 31, 0 }, auctionator = true,
           prices = { [12431] = 15000, [12436] = 9000, [12460] = 30000, [13452] = 40000 } })
    local ns = enter(Load())
    eq(ns.Price(12451), 15000, "Juju Power = Winterfall E'ko")
    eq(ns.Price(12460), 9000, "Juju Might = Frostmaul E'ko, the lower of the two")
    eq(ns.Price(13452), 40000)
    eq(ns.Price(9206), nil, "no price, no number")
    assert(ns.PriceText(12451), "a short money text")
    eq(ns.PriceText(9206), nil)
    -- one of each priced pick, the others counted
    local list = ns.Kit()
    local want, priced, unknown = 0, 0, 0
    for _, e in ipairs(list) do
        local p = ns.Price(e.pick)
        if p then want, priced = want + p, priced + 1 else unknown = unknown + 1 end
    end
    assert(priced > 0)
    local total, n, miss = ns.KitCost(list)
    eq(total, want); eq(n, priced); eq(miss, unknown)
    local seen
    for _, row in ipairs(ns.OverviewRows(list, ns.Env(), false)) do
        if row.head == ns.L.SEC_COST then seen = row.value end
    end
    assert(seen, "the overview has the cost")
    -- without a price addon: nothing
    Fake({ class = "WARRIOR", instance = "raid", tabs = { 0, 31, 0 } })
    ns = enter(Load())
    eq((ns.KitCost((ns.Kit()))), nil)
    eq(ns.PriceText(12451), nil)
    for _, row in ipairs(ns.OverviewRows(ns.Kit(), ns.Env(), false)) do
        assert(row.head ~= ns.L.SEC_COST, "no cost row without prices")
    end
end)


test("a potion against the boss's creature type: Beast Slaying on Chillhowl, never on a humanoid", function()
    -- the types live in Buff Advisor's own data, no other module is read
    Fake({ class = "ROGUE", level = 60, instance = "raid", target = 259867, tabs = { 0, 31, 0 } })
    local ns = enter(Load())
    for _, raid in ipairs(ns.RAIDS) do
        for _, b in ipairs(raid.bosses) do
            assert(type(b[5]) == "number" and b[5] >= 1 and b[5] <= 12, b[2] .. " has a creature type")
        end
    end
    -- every slaying item names its type, gives a stat and has its words in every language
    for id, it in pairs(ns.Data().items) do
        if it.kind == "slaying" then
            assert(it.vs and it.stats and next(it.stats), it.name .. " has a type and stats")
            for lang, t in pairs(ns.T) do
                assert(t["VS_" .. it.vs] and t["CTYPE_" .. it.vs], lang .. " names type " .. it.vs)
            end
        end
    end
    W.Fire("PLAYER_TARGET_CHANGED")
    eq(ns.Boss()[1], 259867)
    local e = entry(ns, "prepot")
    eq(e.pick, 250955, "Beast Slaying beats the 30-second Major Frenzy Potion on a beast")
    assert(ns.Why(e, ns.Env()):find("Chillhowl", 1, true), "the why line names the boss")
    assert(ns.Effect(ns.Item(250955)):find(ns.L.VS_1, 1, true), "the effect says against beasts")
    -- a humanoid boss: the short potion again
    ns.SetBoss(259904)
    eq(entry(ns, "prepot").pick, 250943, "Major Frenzy Potion on Elder Tangleclaw")
    -- a caster on an elemental gets Elemental Purging, a melee never does
    ns.SetBoss(259866)
    eq(entry(ns, "prepot").pick, 250943, "attack power for the rogue on the Well of Sorrow")
    Fake({ class = "MAGE", level = 60, instance = "raid", target = 259866, tabs = { 0, 31, 0 } })
    ns = enter(Load())
    W.Fire("PLAYER_TARGET_CHANGED")
    eq(entry(ns, "prepot").pick, 250954, "Elemental Purging for a mage on an elemental")
    -- outside a raid there is no boss and no slaying potion
    Fake({ class = "ROGUE", level = 60, tabs = { 0, 31, 0 } })
    ns = enter(Load())
    eq(entry(ns, "prepot").pick, 250943)
    -- the library keeps them under one head
    local found
    for _, r in ipairs(ns.Library({ type = "potion" })) do
        if r.head and r.key == "slaying" then found = r.n end
    end
    eq(found, 3, "three potions against a creature type")
end)

test("an elixir place offers only what gives its stat, and never a scroll", function()
    Fake({ class = "PALADIN", level = 60, instance = "raid", tabs = { 0, 31, 0 } })
    local ns = enter(Load()); ns.SetSpec(2); ns.SetPref("context", "raid")
    local seen = 0
    for _, r in ipairs(ns.Kit()) do
        for _, c in ipairs(r.list or {}) do
            eq((ns.Item(c.id) or {}).slot ~= "scroll", true, "no scroll in " .. r.slot)
        end
        if r.aim then
            for _, row in ipairs(ns.DetailRows(r, ns.Env())) do
                if row.alt and row.alt.id ~= r.pick then
                    seen = seen + 1
                    assert(ns.Item(row.alt.id).stats[r.aim], "gives " .. r.aim .. " in " .. r.slot)
                end
            end
        end
    end
    assert(seen > 0, "some alternatives")
end)

test("the elixir places follow the threshold and the player's picks (owner's go of 2026-12-17)", function()
    -- a priest: an elixir that gives the spec next to nothing folds, never attack power as a place
    Fake({ class = "PRIEST", level = 60, instance = "raid", tabs = { 0, 31, 0 } })
    local ns = enter(Load()); ns.SetPref("context", "raid")
    local top = 0
    for _, r in ipairs(ns.Kit()) do
        if r.slot:match("^elixir") then
            assert(not ns.Item(r.pick).stats.ATTACK_POWER, "no attack power place for a priest")
            assert(not r.extra, "a place of the kit is no extra")
        end
    end
    for _, e in ipairs(ns.Picks(ns.Env())) do if e.value and e.value > top then top = e.value end end
    for _, e in ipairs(ns.Picks(ns.Env())) do
        if e.extra then assert(e.value < top * ns.PLACE_MIN, "an extra gives less than the threshold") end
    end
    -- the folded ones stand after the elixirs as one line, their rows only while it is open
    local kit = ns.Kit()
    if #kit.extra > 0 then
        local closed, open = ns.KitBlocks(kit, kit.extra, false), ns.KitBlocks(kit, kit.extra, true)
        local more
        for i, r in ipairs(closed) do if r.more then more = i; eq(r.more, #kit.extra); eq(r.open, false) end end
        assert(more, "a line for the folded elixirs")
        assert(closed[more - 1].slot:match("^elixir"), "right after the elixirs")
        eq(#open, #closed + #kit.extra, "open shows each of them")
        -- a pick of one makes it a place of the kit
        local x = kit.extra[1]
        ns.PinItem(x.slot, x.pick)
        local got = entry(ns, x.slot)
        assert(got and got.pick == x.pick and got.pinned, "the own pick is a place")
        ns.PinItem(x.slot, nil)
    end
    -- a Protection paladin picks Elixir of Cunning (Agility and Intellect): no other place gives
    -- either of them, and taking it back brings the places back
    Fake({ class = "PALADIN", level = 60, instance = "raid", tabs = { 0, 31, 0 } })
    ns = enter(Load()); ns.SetSpec(2); ns.SetPref("context", "raid")
    local function places()
        local n, out = 0, {}
        for _, r in ipairs(ns.Kit()) do
            if r.slot:match("^elixir") then n = n + 1; out[#out + 1] = r end
        end
        return n, out
    end
    local before = places()
    local slot = "elixir" .. before
    ns.PinItem(slot, 250328)
    local n, list = places()
    local cunning = 0
    for _, r in ipairs(list) do
        local st = ns.Item(r.pick).stats
        if r.pick == 250328 then cunning = cunning + 1
        else assert(not st.INTELLECT and not st.AGILITY, "no second Intellect or Agility place") end
    end
    eq(cunning, 1, "the own pick holds its place")
    for _, r in ipairs(list) do
        for _, o in ipairs(list) do
            if r ~= o then assert(not ns.Shares(ns.Item(r.pick), ns.Item(o.pick), true), "nothing clashes") end
        end
    end
    ns.PinItem(slot, nil)
    eq(places(), before, "the places come back")
    assert(n > 0)
end)

test("Stamina, Intellect and Spirit come from the raid's buffs: elixirs count only for the rest", function()
    -- the stats Power Word: Fortitude, Arcane Intellect and Divine Spirit give count for nothing in
    -- an elixir; the plain Intellect line gives nothing at all
    Fake({})
    local ns = Load()
    local counted, lost = ns.Counted(ns.Item(13453))
    eq(counted.STRENGTH, 18, "Brute Force keeps its Strength"); eq(counted.STAMINA, nil, "but not its Stamina")
    eq(lost[1], "STAMINA")
    eq(next((ns.Counted(ns.Item(9179)))), nil, "Greater Intellect gives nothing")
    eq((ns.Counted(ns.Item(250338))).CRIT, 2, "the Elixir of Sages keeps its crit")
    eq((ns.Counted(ns.Item(274274))).STAMINA, 30, "a flask is not an elixir")
    eq(ns.Item(13453).stats.STAMINA, 18, "the data stays whole")
    local PURE = { [3383] = true, [250353] = true, [250354] = true, [9179] = true, [13447] = true }
    for _, cls in ipairs({ { "MAGE", { 0, 31, 0 } }, { "PRIEST", { 31, 0, 0 } }, { "WARLOCK", { 0, 0, 31 } },
                           { "DRUID", { 0, 0, 31 } }, { "PALADIN", { 31, 0, 0 } }, { "SHAMAN", { 0, 0, 31 } },
                           { "WARRIOR", { 0, 0, 31 } }, { "HUNTER", { 0, 31, 0 } } }) do
        for _, where in ipairs({ "raid", "party", "none" }) do
            Fake({ class = cls[1], instance = where, tabs = cls[2] })
            ns = enter(Load())
            local k = ns.Kit()
            for _, list in ipairs({ k, k.extra or {} }) do
                for _, r in ipairs(list) do
                    local tag = cls[1] .. " " .. where .. " " .. r.slot
                    assert(not (r.pick and PURE[r.pick]), tag)
                    for _, o in ipairs(r.list or {}) do assert(not PURE[o.id], "not offered either") end
                    if r.slot:match("^elixir") then
                        assert(not ns.COVERED[r.aim or ""], tag .. " aims for a stat the raid gives")
                        -- the Brute Force is never there for its Stamina
                        if r.pick == 13453 then eq(r.aim, "STRENGTH", tag) end
                    end
                end
            end
        end
    end
    -- the why line says what the raid's buff takes away
    Fake({ class = "WARRIOR", instance = "raid", tabs = { 0, 0, 31 } })
    ns = enter(Load())
    ns.PinItem("elixir3", 13453)
    local r = entry(ns, "elixir3")
    eq(r.pick, 13453)
    local why = ns.Why(r, ns.Env())
    assert(why:find(ns.L.STAT_STAMINA, 1, true) and why:find(ns.CoveredBy("STAMINA"), 1, true), why)
    -- what the kit gives leaves out what the raid gives
    local gives = ns.KitStats(ns.Kit(), ns.Env())
    for _, st in ipairs(gives.stats) do
        assert(not (st.stat == "INTELLECT" or st.stat == "SPIRIT"), "no Intellect or Spirit from the kit")
    end
    -- the Library still lists them whole
    Fake({ class = "MAGE", instance = "raid", tabs = { 0, 31, 0 } })
    ns = enter(Load())
    local seen = false
    for _, row in ipairs(ns.Library({ type = "all" })) do if row.id == 9179 then seen = true end end
    assert(seen, "Greater Intellect stays in the Library")
end)


test("Firewater is melee attack power: never for a shooting hunter (Raidfold's stack checker)", function()
    for _, cls in ipairs({ { "HUNTER", { 0, 31, 0 } }, { "HUNTER", { 31, 0, 0 } } }) do
        Fake({ class = cls[1], instance = "raid", tabs = cls[2] })
        local ns = enter(Load())
        local k = ns.Kit()
        for _, list in ipairs({ k, k.extra or {} }) do
            for _, r in ipairs(list) do
                assert(not (r.pick and ns.Item(r.pick).slot == "firewater"), "no Firewater picked")
                for _, o in ipairs(r.list or {}) do assert(ns.Item(o.id).slot ~= "firewater", "nor offered") end
            end
        end
    end
    -- a melee class still gets it offered
    Fake({ class = "WARRIOR", instance = "raid", tabs = { 0, 31, 0 } })
    local ns = enter(Load())
    local seen = false
    for _, r in ipairs(ns.Kit()) do
        for _, o in ipairs(r.list or {}) do if ns.Item(o.id).slot == "firewater" then seen = true end end
        if r.pick and ns.Item(r.pick).slot == "firewater" then seen = true end
    end
    assert(seen, "a warrior sees Firewater")
    -- a Survival hunter fights in melee, so he sees it too
    Fake({ class = "HUNTER", instance = "raid", tabs = { 0, 0, 31 } })
    ns = enter(Load())
    seen = false
    for _, r in ipairs(ns.Kit()) do
        for _, o in ipairs(r.list or {}) do if ns.Item(o.id).slot == "firewater" then seen = true end end
        if r.pick and ns.Item(r.pick).slot == "firewater" then seen = true end
    end
    assert(seen, "a Survival hunter sees Firewater")
end)

test("only elixirs give way to the raid's buffs: Blasted Lands buffs and drinks keep every stat", function()
    -- Raidfold: a Blasted Lands buff stacks with elixirs and Jujus of the same stat; Wowhead: it
    -- stacks with every other category, and alcohol with raid buffs of the same stat. 1.8.0 counted
    -- nothing of the Blasted Lands buffs' Stamina, Intellect and Spirit (#1325).
    Fake({})
    local ns = Load()
    local function whole(id, stat, v, what)
        local counted, lost = ns.Counted(ns.Item(id))
        eq(counted[stat], v, what); eq(lost, nil, what .. ": nothing lost")
    end
    whole(8411, "STAMINA", 25, "Lung Juice Cocktail beside Fortitude")
    whole(8423, "INTELLECT", 25, "Cerebral Cortex Compound beside Arcane Intellect")
    whole(8424, "SPIRIT", 25, "Gizzard Gum beside Divine Spirit")
    whole(21151, "STAMINA", 15, "Rumsey Rum Black Label")
    whole(18269, "STAMINA", 10, "Gordok Green Grog")
    whole(18284, "SPIRIT", 25, "Kreeg's Stout Beatdown")
    -- every spec has a Blasted Lands buff and a drink in a raid, and the why line blames no raid buff
    local want = { MAGE = 8423, PRIEST = 8423, WARLOCK = 8423 }
    for _, cls in ipairs({ { "MAGE", { 0, 31, 0 } }, { "PRIEST", { 0, 31, 0 } }, { "WARLOCK", { 0, 0, 31 } },
                           { "DRUID", { 0, 0, 31 } }, { "PALADIN", { 31, 0, 0 } }, { "SHAMAN", { 0, 0, 31 } },
                           { "WARRIOR", { 0, 0, 31 } }, { "HUNTER", { 0, 31, 0 } }, { "ROGUE", { 0, 31, 0 } } }) do
        Fake({ class = cls[1], instance = "raid", tabs = cls[2] })
        ns = enter(Load())
        local b, d = entry(ns, "blasted"), entry(ns, "drink")
        assert(b and b.pick, cls[1] .. " has a Blasted Lands buff")
        assert(d and d.pick, cls[1] .. " has a drink")
        if want[cls[1]] then eq(b.pick, want[cls[1]], cls[1] .. " takes the Intellect one") end
        for _, r in ipairs({ b, d }) do
            local _, lost = ns.Counted(ns.Item(r.pick))
            eq(lost, nil, cls[1] .. " " .. r.slot)
            for stat in pairs(ns.COVERED) do
                assert(not ns.Why(r):find(ns.CoveredBy(stat), 1, true), cls[1] .. " " .. r.slot .. ": no raid buff in the why line")
            end
        end
    end
    -- a tank's Blasted Lands buff is Stamina, on top of Fortitude
    Fake({ class = "WARRIOR", instance = "raid", tabs = { 0, 0, 31 } })
    ns = enter(Load())
    eq(entry(ns, "blasted").pick, 8411, "Lung Juice Cocktail for a tank")
    -- and the Blasted Lands buff does not push the same stat's elixir out: they stack
    Fake({ class = "WARRIOR", instance = "raid", tabs = { 0, 31, 0 } })
    ns = enter(Load())
    eq(entry(ns, "blasted").pick, 8410, "R.O.I.D.S. for Fury")
    local strength = false
    for _, r in ipairs(ns.Kit()) do if r.slot:match("^elixir") and r.aim == "STRENGTH" then strength = true end end
    assert(strength, "a Strength elixir beside R.O.I.D.S.")
end)

test("two drink places: a Stamina drink beside Kreeg's, never two drinks of one stat (owner's choice of 2026-12-20)", function()
    -- Raidfold's stack checker, Food and alcohol: one Stamina drink (Rumsey Rum or Gordok Green
    -- Grog) and Kreeg's Stout Beatdown stack with each other; Rum beside Grog likely do not.
    local RUM, GROG, KREEG = 21151, 18269, 18284
    local function start(class, tabs, more)
        local spec = { class = class, instance = "raid", tabs = tabs }
        for k, v in pairs(more or {}) do spec[k] = v end
        Fake(spec)
        return enter(Load())
    end
    -- who had Kreeg's as the one drink keeps it and gets a Stamina drink on top
    for _, c in ipairs({ { "PRIEST", { 0, 31, 0 } }, { "PRIEST", { 31, 0, 0 } }, { "PALADIN", { 31, 0, 0 } },
                         { "SHAMAN", { 0, 0, 31 } }, { "DRUID", { 0, 0, 31 } } }) do
        local ns = start(c[1], c[2])
        local d, d2 = entry(ns, "drink"), entry(ns, "drink2")
        eq(d and d.pick, KREEG, c[1] .. ": Kreeg's first")
        eq(d2 and d2.pick, RUM, c[1] .. ": the strongest Stamina drink beside it")
        eq(d.optional, false); eq(d2.optional, false, "asked for in a raid")
        for _, x in ipairs(d2.list) do
            assert(ns.Item(x.id).stats.STAMINA and x.id ~= KREEG, "the second place offers Stamina drinks only: " .. x.id)
            assert(not ns.Shares(ns.Item(x.id), ns.Item(d.pick)), "nothing of the first drink's stats")
        end
        local has = {}
        for _, x in ipairs(d2.list) do has[x.id] = true end
        assert(has[GROG], "Grog can stand in for the Rum")
        assert(ns.L["SLOT_" .. d2.slot] ~= ns.L.SLOT_drink, "its own name")
        eq(ns.SlotGroup("drink2"), "table", "in the part of food and extras")
    end
    -- everybody else keeps the one Stamina drink: Kreeg's costs 5 Intellect and is never the second place by itself
    for _, c in ipairs({ { "WARRIOR", { 0, 31, 0 } }, { "WARRIOR", { 0, 0, 31 } }, { "ROGUE", { 0, 31, 0 } }, { "HUNTER", { 0, 31, 0 } },
                         { "MAGE", { 0, 31, 0 } }, { "WARLOCK", { 0, 0, 31 } }, { "PALADIN", { 0, 0, 31 } }, { "SHAMAN", { 0, 31, 0 } } }) do
        local ns = start(c[1], c[2])
        eq(entry(ns, "drink").pick, RUM, c[1] .. ": Rum")
        eq(entry(ns, "drink2"), nil, c[1] .. ": no second drink")
    end
    -- never Rum and Grog together, whatever the player picks
    local ns = start("WARRIOR", { 0, 0, 31 })
    ns.PinItem("drink", GROG)
    eq(entry(ns, "drink").pick, GROG); eq(entry(ns, "drink2"), nil, "no Rum beside the Grog")
    ns.PinItem("drink", nil)
    -- a player who wants Kreeg's picks it as the drink and keeps a Stamina drink
    ns = start("MAGE", { 0, 31, 0 })
    ns.PinItem("drink", KREEG)
    eq(entry(ns, "drink").pick, KREEG); eq(entry(ns, "drink2").pick, RUM, "the Rum moves to the second place")
    ns.PinItem("drink", nil)
    eq(entry(ns, "drink").pick, RUM); eq(entry(ns, "drink2"), nil)
    -- a healer's own pick of the second place: Grog, and a clashing pick counts for nothing
    ns = start("PRIEST", { 0, 31, 0 })
    ns.PinItem("drink2", GROG)
    eq(entry(ns, "drink2").pick, GROG); eq(entry(ns, "drink2").pinned, true)
    ns.PinItem("drink2", KREEG)
    eq(entry(ns, "drink2").pick, RUM, "Kreeg's cannot be in both places")
    ns.PinItem("drink2", nil)
    -- a healer who picks the Rum as the drink has no Kreeg's place left, and never two Stamina drinks
    ns.PinItem("drink", RUM)
    eq(entry(ns, "drink").pick, RUM); eq(entry(ns, "drink2"), nil)
    ns.PinItem("drink", nil)
    -- one unit serves one place, and a buff of one place never marks the other as on
    ns = start("PRIEST", { 0, 31, 0 }, { items = { [KREEG] = 1, [RUM] = 2 } })
    eq(entry(ns, "drink").use, KREEG); eq(entry(ns, "drink2").use, RUM)
    eq(entry(ns, "drink").state, "bag"); eq(entry(ns, "drink2").state, "bag")
    W.auras.player = { { name = "Buff" .. RUM, left = 600 } }
    W.Fire("UNIT_AURA", "player"); ns.Invalidate("auras")
    eq(entry(ns, "drink").state, "bag", "the Rum's buff is not Kreeg's")
    eq(entry(ns, "drink2").state, "on")
    W.auras.player = { { name = "Buff" .. GROG, left = 600 } }
    W.Fire("UNIT_AURA", "player"); ns.Invalidate("auras")
    eq(entry(ns, "drink2").state, "on", "the Grog holds the Stamina place")
    eq(entry(ns, "drink2").by, GROG)
    W.auras.player = { { name = "Buff" .. KREEG, left = 600 }, { name = "Buff" .. RUM, left = 600 } }
    W.Fire("UNIT_AURA", "player"); ns.Invalidate("auras")
    eq(entry(ns, "drink").state, "on"); eq(entry(ns, "drink2").state, "on", "both at once")
    -- hidden auras: unsure, never missing
    W.auras.player = { W.SECRET }
    W.Fire("UNIT_AURA", "player"); ns.Invalidate("auras")
    eq(entry(ns, "drink2").state, "unsure")
    -- other addons get both places, the satchel too
    W.auras.player = {}
    W.Fire("UNIT_AURA", "player"); ns.Invalidate("auras")
    local got = {}
    for _, m in ipairs(GulliBuffAdvisor.Missing()) do got[m.slot] = m.item end
    eq(got.drink, KREEG); eq(got.drink2, RUM)
    -- the farm profile asks for neither
    ns.SetPref("context", "farm")
    eq(entry(ns, "drink").optional, true); eq(entry(ns, "drink2").optional, true)
    -- a broken save
    ns.SetPref("context", "raid")
    ns.cdb.profiles = { raid = { pins = { drink = "x", drink2 = {} } } }
    ns.Invalidate("picks")
    eq(entry(ns, "drink").pick, KREEG); eq(entry(ns, "drink2").pick, RUM)
end)

W.finish()
