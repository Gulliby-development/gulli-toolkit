-- Run from the repository root: lua5.1 tests/treasury/test.lua
local W = dofile("tests/treasury/wow.lua")
local test, eq = W.test, W.eq

local TAILORING, ENCHANTING, ALCHEMY = 197, 333, 171
local CAMP_A, CAMP_H, FAVOR = 2586, 2587, 3402

local function find(list, fn)
    for _, x in ipairs(list) do if fn(x) then return x end end
end
-- A camp pattern of the standing, with its recipe.
local function campRecipe(ns, camp, standing)
    for _, e in ipairs(ns.repRows[camp]) do
        if e.spell > 0 and e.standing == standing and ns.bySpell[e.spell] and ns.bySpell[e.spell].kind == "rep" then
            return e, ns.bySpell[e.spell]
        end
    end
end

test("every language has every text", function()
    Fake({})
    W.CheckLocales(Load())
end)

test("the data: every recipe has a slot, a kind and levels; every faction item a standing", function()
    Fake({})
    local ns = Load()
    local D = ns.Data
    eq(#D.lines, 9, "professions")
    local n = 0
    for _, line in ipairs(D.lines) do
        assert(#D.recipes[line] > 10, "recipes of " .. line)
        assert(ns.LINE_ICON[line], "icon of " .. line)
        assert(ns.T.en["PROF_" .. line], "name of " .. line)
        for _, r in ipairs(ns.lineRows[line]) do
            n = n + 1
            assert(r.slot, "slot of " .. r.spell)
            assert(r.kind, "kind of " .. r.spell)
            assert(r.learn >= 1 and r.learn <= 375, "learn of " .. r.spell)
            assert(#r.reagents >= 1, "reagents of " .. r.spell)
        end
    end
    assert(n > 2000, "recipes in all")
    for _, key in ipairs(D.slots) do
        assert(ns.SLOT_ICON[key], "icon of slot " .. key)
        assert(ns.T.en["SLOT_" .. key:upper()], "text of slot " .. key)
    end
    for _, kind in ipairs(ns.KINDS) do
        assert(ns.KIND_ICON[kind], "icon of kind " .. kind)
        assert(ns.T.en["SRC_" .. kind:upper()], "text of kind " .. kind)
    end
    for _, f in ipairs(D.factions) do
        assert(ns.T.en["GROUP_" .. f[4]:upper()], "group text " .. f[4])
        for _, e in ipairs(ns.repRows[f[1]]) do
            assert(e.standing >= 4 and e.standing <= 8, "standing of " .. e.item)
            assert(e.slot, "slot of " .. e.item)
            if e.spell > 0 then assert(ns.bySpell[e.spell], "recipe of pattern " .. e.item) end
            if e.npc ~= "" and e.npc ~= 0 then assert(D.npc[e.npc], "npc of " .. e.item) end
        end
    end
    -- an enchant goes where its name says
    eq(ns.bySpell[7418].slot, "wrist", "Enchant Bracer - Minor Health")
    eq(ns.bySpell[23800].slot, "weapon", "Enchant Weapon - Agility")
end)

test("the trade camps: both sides, patterns at several standings, paid in Merchant's Favor", function()
    Fake({})
    local ns = Load()
    for _, camp in ipairs({ CAMP_A, CAMP_H }) do
        local at, recipes = {}, 0
        for _, e in ipairs(ns.repRows[camp]) do
            at[e.standing] = (at[e.standing] or 0) + 1
            if e.spell > 0 then recipes = recipes + 1 end
            if e.cost > 0 then eq(e.cur, FAVOR, "currency of " .. e.item) end
        end
        assert(at[4] and at[5] and at[6], "three standings of " .. camp)
        assert(recipes > 100, "patterns of " .. camp)
    end
end)

test("each side sees its own trade camp, for the same pattern", function()
    for _, s in ipairs({ { "Alliance", CAMP_A, CAMP_H }, { "Horde", CAMP_H, CAMP_A } }) do
        Fake({ faction = s[1] })
        local ns = Load()
        local e = campRecipe(ns, CAMP_A, 5)
        eq(ns.Entry(e.item).faction, s[2], "camp of " .. s[1])
        local ids = {}
        for _, f in ipairs(ns.Factions()) do ids[f.id] = true end
        assert(ids[s[2]] and not ids[s[3]], "faction list of " .. s[1])
    end
end)

test("a recipe's state: no profession, skill, known, can, reputation, hunt", function()
    Fake({})
    local ns = Load()
    local trainer = find(ns.lineRows[TAILORING], function(r) return r.kind == "trainer" and r.learn >= 100 and r.learn <= 200 end)
    eq(ns.RecipeState(trainer), "noprof", "no tailoring")

    Fake({ profs = { [TAILORING] = 50 } })
    ns = Load()
    trainer = ns.bySpell[trainer.spell]
    local state, need = ns.RecipeState(trainer)
    eq(state, "skill", "skill too low")
    eq(need, trainer.learn, "the skill it asks for")
    local starter = find(ns.lineRows[TAILORING], function(r) return r.kind == "starter" end)
    eq(ns.RecipeState(starter), "known", "a starter recipe")

    Fake({ profs = { [TAILORING] = 300 }, known = { [trainer.spell] = true } })
    ns = Load()
    eq(ns.RecipeState(ns.bySpell[trainer.spell]), "known", "learned")
    local other = find(ns.lineRows[TAILORING], function(r) return r.kind == "trainer" and r.spell ~= trainer.spell end)
    eq(ns.RecipeState(other), "can", "the trainer has it")
    local drop = find(ns.lineRows[TAILORING], function(r) return r.kind == "drop" end)
    eq(ns.RecipeState(drop), "hunt", "a drop")
end)

test("a reputation pattern waits for the standing, then can be taken", function()
    Fake({})
    local ns = Load()
    local e, r = campRecipe(ns, CAMP_A, 6)
    assert(e, "a camp pattern at Honored")
    local spec = { profs = { [r.line] = 300 }, rep = { [CAMP_A] = { 5, 4000 } } }
    Fake(spec)
    ns = Load()
    r = ns.bySpell[r.spell]
    local state, entry = ns.RecipeState(r)
    eq(state, "rep", "Friendly is short of Honored")
    eq(entry.standing, 6, "the standing it asks for")
    eq(ns.RepState(ns.Entry(e.item)), "rep", "the same on the faction's page")
    local src = ns.Source(r)
    eq(src.kind, "rep", "source kind")
    eq(src.faction, CAMP_A, "source faction")

    spec.rep[CAMP_A] = { 6, 9500 }
    spec.currency = { [FAVOR] = 0 }
    Fake(spec)
    ns = Load()
    eq(ns.RecipeState(ns.bySpell[r.spell]), "can", "Honored")
    local e2 = ns.Entry(e.item)
    eq(ns.RepState(e2), e2.cost > 0 and "cost" or "can", "no Favor")
    spec.currency = { [FAVOR] = 100000 }
    Fake(spec)
    ns = Load()
    eq(ns.RepState(ns.Entry(e.item)), "can", "with Favor")
    spec.profs = {}
    Fake(spec)
    ns = Load()
    eq(ns.RepState(ns.Entry(e.item)), "noprof", "a pattern of a profession the character lacks")
end)

test("the slot filter: counts per slot, and only that slot's recipes", function()
    Fake({ profs = { [ENCHANTING] = 300 } })
    local ns = Load()
    local all, slots, total = ns.Recipes(ENCHANTING, {})
    eq(#all, total, "all rows")
    eq(total, #ns.lineRows[ENCHANTING], "nothing filtered")
    local sum = 0
    for _, s in ipairs(ns.SlotList(slots)) do sum = sum + s.count end
    eq(sum, total, "the slots add up")
    assert(slots.wrist and slots.weapon and slots.chest, "enchant slots")
    local wrist, slots2 = ns.Recipes(ENCHANTING, { slot = "wrist" })
    eq(#wrist, slots.wrist, "wrist rows")
    eq(slots2.weapon, slots.weapon, "counts stay while a slot is picked")
    for _, r in ipairs(wrist) do eq(r.slot, "wrist", "slot of " .. r.spell) end
    -- sorted by the skill they ask for, highest first
    for i = 2, #all do assert(all[i - 1].learn >= all[i].learn, "order") end
end)

test("the filters: missing leaves out what is known, can keeps what a trainer or vendor has", function()
    local known = {}
    Fake({ profs = { [ALCHEMY] = 150 } })
    local ns = Load()
    for i, r in ipairs(ns.lineRows[ALCHEMY]) do if i % 2 == 0 then known[r.spell] = true end end
    Fake({ profs = { [ALCHEMY] = 150 }, known = known })
    ns = Load()
    local miss = ns.Recipes(ALCHEMY, { filter = "miss" })
    assert(#miss > 0 and #miss < #ns.lineRows[ALCHEMY], "missing is a part")
    for _, r in ipairs(miss) do assert(r.state ~= "known", "known in missing") end
    local can = ns.Recipes(ALCHEMY, { filter = "can" })
    assert(#can > 0, "something to learn now")
    for _, r in ipairs(can) do
        eq(r.state, "can", "state")
        assert(r.learn <= 150, "skill")
    end
    local found = ns.Recipes(ALCHEMY, { find = "spell" .. miss[1].spell })
    eq(#found, 1, "search by name")
end)

test("search: every word, Cyrillic in any case", function()
    Fake({})
    local ns = Load()
    assert(ns.Matches("Enchant Bracer - Minor Health", "minor bracer"), "two words")
    assert(not ns.Matches("Enchant Bracer - Minor Health", "minor cloak"), "a word that is not there")
    assert(ns.Matches("Чары для наручей", "ЧАРЫ наруч"), "Cyrillic")
    assert(ns.Matches("anything", ""), "empty")
end)

test("the ladder: standings in order, open, next and closed, and where the character is", function()
    Fake({ faction = "Alliance", profs = { [TAILORING] = 300 }, rep = { [CAMP_A] = { 5, 4000 } } })
    local ns = Load()
    local list, profs, shown = ns.Ladder(CAMP_A, {})
    local heads, here, items = {}, nil, 0
    for i, x in ipairs(list) do
        if x.head then heads[#heads + 1] = x
        elseif x.here then here = i
        else items = items + 1 end
    end
    eq(items, shown, "items shown")
    eq(shown, #ns.repRows[CAMP_A], "nothing filtered")
    eq(heads[1].head, 4, "Neutral first")
    eq(heads[1].band, "open", "Neutral is open")
    eq(heads[2].band, "open", "Friendly is open")
    eq(heads[3].head, 6, "Honored")
    eq(heads[3].band, "next", "Honored is next")
    eq(heads[3].need, 5000, "reputation to Honored")
    if heads[4] then eq(heads[4].band, "closed", "Revered is closed") end
    assert(here and list[here + 1].head == 6, "the mark stands before Honored")
    assert(#profs >= 5, "professions of the camp")
    local tail, _, n = ns.Ladder(CAMP_A, { line = TAILORING })
    assert(n > 0 and n < shown, "only tailoring")
    for _, x in ipairs(tail) do
        if x.item then eq(x.line, TAILORING, "line of " .. x.item) end
    end
    eq(ns.StandingShare(5, 6000), 0.5, "half of Friendly")
    eq(ns.StandingShare(8, 42000), 1, "Exalted")
end)

test("a faction the character never met counts as Neutral and not met", function()
    Fake({})
    local ns = Load()
    local st = ns.Standing(609)
    eq(st.reaction, 4, "reaction")
    eq(st.met, false, "met")
    eq(st.name, "Cenarion Circle", "the data's name")
end)

test("the wish list: groups by what stands in the way, one wish for a pattern on both pages", function()
    Fake({})
    local ns = Load()
    local e, r = campRecipe(ns, CAMP_A, 6)
    Fake({ faction = "Alliance", profs = { [r.line] = 300 }, rep = { [CAMP_A] = { 5, 4000 } }, hub = true })
    ns = Load()
    r = ns.bySpell[r.spell]
    e = ns.Entry(e.item)
    eq(ns.WishKey(r), ns.WishKey(e), "one wish")
    local trainer = find(ns.lineRows[r.line], function(x) return x.kind == "trainer" end)
    local drop = find(ns.lineRows[r.line], function(x) return x.kind == "drop" end)
    eq(ns.Summary(), nil, "no wishes, no line")
    ns.SetWish(r, true)
    ns.SetWish(trainer, true)
    ns.SetWish(drop, true)
    assert(ns.Wished(e), "wished from the faction's page too")
    local list, counts, total = ns.Wishes()
    eq(total, 3, "three wishes")
    eq(counts.can, 1, "the trainer's")
    eq(counts.grow, 1, "the reputation one")
    eq(counts.hunt, 1, "the drop")
    eq(list[1].head, "can", "what can be taken comes first")
    local line, _, tile = ns.Summary()
    assert(line and tile.tone == "good" and tile.value == "1", "the hub's line")
    ns.SetWish(trainer, false)
    eq(select(3, ns.Wishes()), 2, "a wish taken away")
    W.known[drop.spell] = true
    ns.Invalidate()
    eq(select(2, ns.Wishes()).got, 1, "learned since")
    ns.Reset()
    eq(next(ns.cdb.want), nil, "reset clears the wishes")
end)

test("another character's recipe shows for a profession this one lacks", function()
    local db = { chars = { ["Alt-Realm"] = { name = "Alt", class = "MAGE", skills = { [TAILORING] = 300 }, known = { [12086] = true } } } }
    Fake({ db = db })
    local ns = Load()
    local state, who, class = ns.RecipeState(ns.bySpell[12086])
    eq(state, "alt", "state")
    eq(who, "Alt", "who")
    eq(class, "MAGE", "class")
end)

test("what the game said once about a recipe stays for the next session", function()
    local db = {}
    Fake({ db = db, profs = { [TAILORING] = 300 }, known = { [12086] = true } })
    local ns = Load()
    eq(ns.RecipeState(ns.bySpell[12086]), "known", "the game says so")
    Fake({ db = db, profs = { [TAILORING] = 300 } })
    ns = Load()
    eq(ns.RecipeState(ns.bySpell[12086]), "known", "saved")
    eq(db.chars["Tester-Realm"].skills[TAILORING], 300, "the skill is saved")
end)

test("an empty realm name: the saved realm is used, and a Name- entry is merged", function()
    local db = { realm = "Realm", chars = {
        ["Tester-Realm"] = { name = "Tester", skills = { [TAILORING] = 100 }, known = {} },
        ["Tester-"] = { name = "Tester", skills = { [TAILORING] = 200 }, known = { [12086] = true } } } }
    Fake({ db = db, realm = "" })
    local ns = Load()
    eq(ns.CharKey(), "Tester-Realm", "key")
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    eq(db.chars["Tester-"], nil, "the realmless entry is gone")
    eq(db.chars["Tester-Realm"].known[12086], true, "its recipes moved")
    eq(db.chars["Tester-Realm"].skills[TAILORING], 200, "the higher skill wins")
end)

test("where a recipe comes from, and the pin on the map", function()
    Fake({ faction = "Horde" })
    local ns = Load()
    local vendor
    for _, line in ipairs(ns.Data.lines) do
        vendor = vendor or find(ns.lineRows[line], function(r)
            return r.kind == "vendor" and ns.Source(r).npc ~= nil end)
    end
    assert(vendor, "a vendor recipe with a place")
    local src = ns.Source(vendor)
    local spot = ns.Spot(src.npc)
    assert(spot and spot.x > 0 and spot.zone, "the spot")
    W.zoneName = spot.zone
    assert(ns.SetPin(spot, true), "pin set")
    eq(#W.pins, 1, "one pin")
    eq(#W.maps, 1, "the map opened through C_Map")
    eq(W.tainted, nil, "never the global OpenWorldMap")
    W.combat = true
    ns.SetPin(spot, true)
    eq(#W.maps, 1, "no map in a fight")
    local lines = ns.SkillLines(vendor)
    eq(lines[1][2], tostring(vendor.learn), "the tooltip names the skill")
    assert(ns.WowheadURL("spell", 5):find("forever/spell=5", 1, true), "wowhead link")
end)

test("an item name: the client's, else the data's while it loads, else its id once refused", function()
    Fake({})
    local ns = Load()
    C_Item.GetItemNameByID = function() return nil end
    local id = next(ns.Data.names)
    eq(ns.ItemName(id), ns.Data.names[id], "the data's name")
    eq(W.asked[1], id, "asked once")
    ns.ItemName(id)
    eq(#W.asked, 1, "not asked again at once")
    eq(ns.ItemName(999999999), "...", "loading")
    assert(ns.OnItemInfo(999999999, false), "ours")
    assert(ns.ItemName(999999999):find("999999999", 1, true), "its id")
    eq(ns.OnItemInfo(5, true), false, "not ours")
end)

test("events come in bursts: one redraw", function()
    Fake({ profs = { [TAILORING] = 10 } })
    local ns = Load()
    local n = 0
    ns.Refresh = function() n = n + 1 end
    for _ = 1, 5 do W.Fire("BAG_UPDATE_DELAYED") end
    W.Fire("UPDATE_FACTION")
    eq(n, 0, "nothing yet")
    W.now = W.now + 1
    W.RunTimers()
    eq(n, 1, "one redraw")
end)

test("the window: builds, has one of the two widths, its pages and filters switch", function()
    Fake({ faction = "Alliance", profs = { [TAILORING] = 200, [ENCHANTING] = 150 }, rep = { [CAMP_A] = { 5, 4000 } } })
    local ns = Load()
    local frame = ns.Window()
    assert(frame, "window")
    eq(ns.Window(), frame, "built once")
    ns.Toggle()
    for i = 1, 3 do ns.ShowPage(i) end
    ns.ShowPage(1)
    ns.PickLine(ENCHANTING)
    ns.PickSlot("wrist")
    ns.PickSlot(nil)
    ns.SetFind("minor")
    ns.SetFind("")
    for _, f in ipairs(ns.FILTERS) do ns.SetPref("filter", f) end
    ns.ShowPage(2)
    ns.PickFaction(CAMP_A)
    ns.PickRepLine(TAILORING)
    ns.PickRepLine(nil)
    ns.PickFaction(609)
    ns.ShowPage(3)
    ns.SetWish(ns.lineRows[TAILORING][1], true)
    ns.Slash("rep")
    ns.Slash("want")
    ns.Slash("reset")
    eq(ns.db.filter, "all", "reset puts the filter back")
end)

test("every profession at once: one list, the same filters, sorted by skill", function()
    Fake({ faction = "Alliance", profs = { [TAILORING] = 200 } })
    local ns = Load()
    local all, slots, total = ns.Recipes(0, {})
    local sum = 0
    for _, line in ipairs(ns.Data.lines) do sum = sum + #ns.lineRows[line] end
    eq(#all, sum, "every recipe of every profession")
    eq(total, sum, "the total")
    for i = 2, #all do assert(all[i - 1].learn >= all[i].learn, "highest skill first") end
    local wrists = ns.Recipes(0, { slot = "wrist" })
    eq(#wrists, slots.wrist, "the slot's count")
    local lines = {}
    for _, r in ipairs(wrists) do
        eq(r.slot, "wrist", "only that slot")
        lines[r.line] = true
    end
    assert(lines[ENCHANTING] and lines[TAILORING], "bracers and their enchants from several professions")
end)

test("the list: blocks of three cells a line, frames only for what is in sight, and it scrolls", function()
    Fake({ faction = "Alliance", profs = { [TAILORING] = 200 }, rep = { [CAMP_A] = { 5, 4000 } } })
    local ns = Load()
    ns.Toggle()
    ns.PickLine(0)
    local _, P, _, drops, _, insp = ns.Parts()
    local g = P.list
    assert(#P.views > 1000, "the whole book is listed")
    assert(#P.blocks > 5, "in blocks by slot")
    local n = 0
    for _, b in ipairs(P.blocks) do
        n = n + #b.views
        eq(b.lines, math.ceil(#b.views / 3), "three cells a line")
        assert(b.title and b.title ~= "", "a block has a head")
    end
    eq(n, #P.views, "every row is in one block")
    assert(g.shown > 0 and g.shown < 120, "a screen of cells, not one per recipe: " .. g.shown)
    assert(#g.cells < 120, "the pool stays small")
    eq(g.cells[1].view, P.views[1], "the first cell")
    eq(g.cells[2].view, P.views[2], "the second cell beside it")
    g:Scroll(300)
    eq(g.offset, 300, "scrolled by pixels")
    assert(g.cells[1].view ~= P.views[1], "the same frames show later rows")
    g:Scroll(1e9)
    eq(g.offset, g.total - g:ViewH(), "never past the end")
    assert(#g.cells < 120, "still a small pool")
    g:Scroll(0)
    -- a click opens the row in the panel under the list, a second one closes it
    local cell = g.cells[1]
    local view, before = cell.view, g:ViewH()
    cell:GetScript("OnClick")(cell, "LeftButton")
    eq(P.selected, view.key, "chosen")
    eq(insp.shown.key, view.key, "the panel shows it")
    assert(#ns.InspectFacts(insp.shown) >= 2, "its facts")
    assert(g:ViewH() < before, "the panel takes room from the list")
    ns.ClickRow(P, view, "LeftButton")
    eq(P.selected, nil, "a second click closes it")
    eq(rawget(insp, "shown"), nil, "the panel is gone")
    -- the right button is the wish, Shift sends a link to the chat
    ns.ClickRow(P, view, "RightButton")
    assert(ns.Wished(view.recipe), "a right-click wishes it")
    eq(P.selected, nil, "and chooses nothing")
    ns.ClickRow(P, view, "RightButton")
    assert(not ns.Wished(view.recipe), "again takes the wish away")
    W.shift = true
    ns.ClickRow(P, view, "LeftButton")
    W.shift = false
    eq(#W.linked, 1, "a Shift-click links it")
    eq(P.selected, nil, "and chooses nothing")
    -- the drop-down lists: every profession, the states
    local items = drops[1].items()
    eq(#items, #ns.Data.lines + 1, "all professions and each one")
    assert(items[1].on, "all professions is chosen")
    items[1 + 3].pick()
    local _, P2 = ns.Parts()
    eq(P2.line, ns.Data.lines[3], "a pick changes the profession")
    eq(#drops[2].items(), #ns.FILTERS, "the states")
    eq(drops[3], nil, "the slot is no drop-down list any more")
    ns.OpenMenu(drops[2], drops[2].items())
    ns.CloseMenu()
end)

test("the slot chips: all and each slot with its count, a pick cuts the list into tiers", function()
    Fake({ faction = "Alliance", profs = { [ENCHANTING] = 150 } })
    local ns = Load()
    ns.Toggle()
    ns.PickLine(ENCHANTING)
    local _, P = ns.Parts()
    local chips = P.chips.items
    assert(P.chipsOn and #chips > 3, "the chips show")
    assert(chips[1].all and chips[1].on, "All is chosen at first")
    eq(chips[1].count, #P.views, "with the count of the whole list")
    assert(P.chips.level >= 1 and P.chips.level <= 4, "a fit level")
    local wrist = find(chips, function(c) return c.key == "wrist" end)
    assert(wrist and wrist.count > 3, "the bracer enchants")
    wrist.pick()
    eq(P.slot, "wrist", "picked")
    eq(#P.views, wrist.count, "only that slot")
    local tiers = {}
    for _, b in ipairs(P.blocks) do
        tiers[#tiers + 1] = b.title
        for _, v in ipairs(b.views) do eq(v.recipe.slot, "wrist", "a bracer enchant") end
    end
    assert(#tiers >= 2, "by skill tier: " .. table.concat(tiers, ", "))
    assert(find(P.chips.items, function(c) return c.key == "wrist" end).on, "the chip is lit")
    P.chips.items[1].pick()
    eq(P.slot, nil, "All goes back")
    -- a state filter that leaves the slot empty goes back to every slot
    ns.PickSlot("wrist")
    ns.SetPref("filter", "can")
    local _, P2 = ns.Parts()
    assert(P2.slot == nil or #P2.views > 0, "never an empty slot")
    ns.SetPref("filter", "all")
end)

test("blocks: by slot, by tier for one slot, by profession for a search or every profession", function()
    Fake({ faction = "Alliance", profs = { [TAILORING] = 200 } })
    local ns = Load()
    eq(ns.BlockMode(TAILORING, nil, ""), "slot", "a profession: by slot")
    eq(ns.BlockMode(TAILORING, "chest", ""), "tier", "one slot: by tier")
    eq(ns.BlockMode(0, "chest", ""), "line", "every profession and a slot: by profession")
    eq(ns.BlockMode(TAILORING, nil, "silk"), "line", "a search: by profession")
    eq(ns.TierOf(1), "apprentice")
    eq(ns.TierOf(75), "apprentice")
    eq(ns.TierOf(76), "journeyman")
    eq(ns.TierOf(225), "expert")
    eq(ns.TierOf(300), "artisan")
    eq(ns.TierOf(301), "master")
    local rows = ns.Recipes(TAILORING, {})
    local n, last = 0, 0
    for _, b in ipairs(ns.RecipeBlocks(rows, "slot")) do
        eq(b.kind, "slot")
        local at = find(ns.Data.slots, function(k) return k == b.key end)
        assert(at, "a known slot")
        for _, r in ipairs(b.rows) do eq(r.slot, b.key, "its rows") end
        n = n + #b.rows
        local i = 0
        for j, k in ipairs(ns.Data.slots) do if k == b.key then i = j end end
        assert(i > last, "in window order")
        last = i
    end
    eq(n, #rows, "no row is lost")
    local tiers = ns.RecipeBlocks(rows, "tier")
    assert(#tiers >= 3, "tiers")
    local top = 1e9
    for _, b in ipairs(tiers) do
        assert(b.from < top, "the highest tier first")
        top = b.from
        for _, r in ipairs(b.rows) do
            assert(r.learn >= b.from or b.key == "apprentice", "above the tier's start")
            if b.to then assert(r.learn <= b.to, "under the next tier") end
        end
    end
    local all = ns.Recipes(0, { slot = "chest" })
    local lines = ns.RecipeBlocks(all, "line", TAILORING)
    eq(lines[1].key, TAILORING, "the chosen profession leads")
    assert(#lines > 1, "then the others")
    -- known recipes are counted per block
    local trained = find(rows, function(r) return r.state == "known" end)
    if trained then
        local b = find(ns.RecipeBlocks(rows, "slot"), function(x) return x.key == trained.slot end)
        assert(b.known > 0, "the block counts what is known")
    end
end)

test("short names: an enchant drops the words its block's head says", function()
    Fake({ faction = "Alliance", profs = { [ENCHANTING] = 300 },
           spellNames = { [7418] = "Enchant Bracer - Minor Health", [7420] = "Enchant Chest - Minor Health",
                          [1219577] = "Enchant Off-Hand - Intellect" } })
    local ns = Load()
    local rest, prefix = ns.NameParts("Enchant Bracer - Minor Health")
    eq(rest, "Minor Health")
    eq(prefix, "Enchant Bracer")
    rest, prefix = ns.NameParts("Chant de bracelets : Vie mineure")
    eq(rest, "Vie mineure", "a colon")
    rest, prefix = ns.NameParts("Чары для наручей (Здоровье)")
    eq(rest, "Здоровье", "brackets")
    rest, prefix = ns.NameParts("Runecloth Bag")
    eq(rest, "Runecloth Bag", "a plain name stays whole")
    eq(prefix, nil)
    local r = ns.bySpell[7418]
    assert(ns.IsEnchant(r), "an enchant")
    local name, extra = ns.ShortName(r, "Enchant Bracer")
    eq(name, "Minor Health", "the shared beginning is gone")
    eq(extra, nil)
    name, extra = ns.ShortName(r, false)
    eq(name, "Minor Health")
    eq(extra, ns.L.SLOT_WRIST, "without a slot's list the slot is named")
    name, extra = ns.ShortName(ns.bySpell[1219577], "Enchant Shield")
    eq(name, "Intellect")
    eq(extra, "Off-Hand", "the words that differ stay")
    eq(ns.MainPrefix({ r }), "Enchant Bracer", "the beginning most rows share")
    -- an item recipe keeps its name
    local bag = find(ns.lineRows[TAILORING], function(x) return x.item > 0 end)
    name, extra = ns.ShortName(bag, "Enchant Bracer")
    eq(name, ns.RecipeName(bag))
    eq(extra, nil)
    -- the window shows the short name, the panel the full one
    ns.Toggle()
    ns.PickLine(ENCHANTING)
    ns.PickSlot("wrist")
    local _, P, _, _, _, insp = ns.Parts()
    local v = find(P.views, function(x) return x.recipe.spell == 7418 end)
    ns.ClickRow(P, v, "LeftButton")
    assert(not v.label:find("Enchant Bracer", 1, true), "the row: " .. v.label)
    assert(v.label:find("Minor Health", 1, true), "what it gives")
    assert(v.full:find("Enchant Bracer", 1, true), "the panel keeps the whole name")
    eq(insp.shown.key, v.key)
    assert(insp.shown.full:find("Enchant Bracer", 1, true), "the whole name in the panel")
end)

test("enchants: an icon by what they give, the off hand a slot of its own", function()
    Fake({ faction = "Alliance" })
    local ns = Load()
    local n = 0
    for spell, fx in pairs(ns.Data.fx) do
        n = n + 1
        assert(ns.FX_ICON[fx], "an icon for " .. fx)
        local r = ns.bySpell[spell]
        assert(r and ns.IsEnchant(r), "an enchant: " .. spell)
        eq(ns.RecipeIcon(r), ns.FX_ICON[fx], "its icon")
    end
    assert(n > 100, "most enchants have one: " .. n)
    for _, spell in ipairs({ 1219577, 1219578, 1219579 }) do
        eq(ns.bySpell[spell].slot, "offhand", "an off-hand enchant")
    end
    assert(ns.SLOT_ICON.offhand and ns.L.SLOT_OFFHAND, "the slot has its icon and name")
    for _, t in ipairs(ns.TIERS) do assert(ns.L["TIER_" .. t.key:upper()], "a tier's name") end
end)

test("marks: a state shows by its shape, and the legend names what the rows show", function()
    Fake({ faction = "Alliance", profs = { [TAILORING] = 200 }, rep = { [CAMP_A] = { 5, 4000 } } })
    local ns = Load()
    eq(ns.MarkOf("known"), "check")
    eq(ns.MarkOf("have"), "check")
    eq(ns.MarkOf("alt"), "check")
    eq(ns.MarkOf("can"), "dot")
    eq(ns.MarkOf("skill"), "ring")
    eq(ns.MarkOf("rep"), "ring")
    eq(ns.MarkOf("cost"), "ring")
    eq(ns.MarkOf("hunt"), nil, "nothing to say about a drop")
    eq(ns.MarkOf("noprof"), nil)
    ns.Toggle()
    ns.PickLine(TAILORING)
    local _, P = ns.Parts()
    local texts = {}
    for _, e in ipairs(P.legend.entries) do if e.text then texts[e.text] = true end end
    assert(texts[ns.L.S_KNOWN] and texts[ns.L.S_CAN] and texts[ns.L.LEG_LOCKED], "the three marks are always named")
    -- a search looks through every profession
    ns.SetFind("Spell")
    local _, F = ns.Parts()
    local lines = {}
    for _, v in ipairs(F.views) do lines[v.recipe.line] = true end
    assert(lines[TAILORING] and lines[ENCHANTING] and lines[ALCHEMY], "every profession")
    eq(F.blocks[1].title, ns.LineName(TAILORING), "the chosen profession's block first")
    ns.SetFind("no such thing at all")
    eq(#F.views, 0, "nothing")
    ns.SetFind("")
end)

test("a faction: a block per standing, open, next and closed, and the wish list with its notes", function()
    Fake({ faction = "Alliance", profs = { [TAILORING] = 200 }, rep = { [CAMP_A] = { 5, 4000 } } })
    local ns = Load()
    ns.ShowPage(2)
    ns.PickFaction(CAMP_A)
    local _, R, _, drops = ns.Parts()
    assert(#R.blocks >= 3, "a block per standing")
    local open = find(R.blocks, function(b) return b.rmark == "check" end)
    local nxt = find(R.blocks, function(b) return b.share ~= nil end)
    local closed = find(R.blocks, function(b) return b.rmark == "lock" end)
    assert(open and open.right == ns.L.BAND_OPEN, "an open standing")
    assert(nxt and nxt.accent, "the next one with its bar")
    assert(closed and closed.dimmed, "a closed one, dim with a padlock")
    for _, b in ipairs(R.blocks) do
        assert(b.disc, "a standing's disc")
        for _, v in ipairs(b.views) do assert(v.entry, "a faction's item") end
    end
    assert(R.chipsOn, "the pattern professions as chips")
    local chip = find(R.chips.items, function(c) return c.key == TAILORING end)
    assert(chip, "tailoring patterns")
    chip.pick()
    eq(R.line, TAILORING)
    for _, v in ipairs(R.views) do eq(v.entry.line, TAILORING, "only its patterns") end
    R.chips.items[1].pick()
    eq(R.line, nil)
    local heads = 0
    for _, it in ipairs(drops[1].items()) do if it.head then heads = heads + 1 end end
    assert(heads >= 2, "the factions in groups")
    -- the wish list: empty with a way to the professions, then blocks by what a wish waits for
    ns.ShowPage(3)
    local _, Wp = ns.Parts()
    eq(#Wp.views, 0, "empty")
    assert(Wp.empty:IsShown(), "the empty state")
    local _, r = campRecipe(ns, CAMP_A, 5)
    local _, far = campRecipe(ns, CAMP_A, 7)
    ns.SetWish(r, true)
    if far then ns.SetWish(far, true) end
    ns.Refresh()
    assert(#Wp.views >= 1, "the wishes")
    for _, v in ipairs(Wp.views) do
        assert(v.note and v.note ~= "", "a wish says what it waits for")
    end
    if far then
        local list = ns.Wishes()
        local w = find(list, function(x) return x.recipe == far end)
        local note = ns.WishNote(w)
        assert(note:find(ns.StandingName(7), 1, true), "the standing still to reach: " .. note)
    end
    Wp.empty.go:GetScript("OnClick")(Wp.empty.go)
    local _, back = ns.Parts()
    assert(back.list and back.cols == 3, "the button leads to the professions")
end)

test("the factions: the trade camp first with a star, crafting, world, PvP and cities, high level first", function()
    Fake({ faction = "Alliance" })
    local ns = Load()
    local list = ns.Factions()
    eq(list[1].id, CAMP_A, "the trade camp is on top")
    assert(list[1].fav and list[1].group == "fav", "with the star")
    local place, by = {}, {}
    for i, g in ipairs(ns.FACTION_GROUPS) do place[g] = i end
    for i, f in ipairs(list) do
        by[f.id] = f
        if i > 1 then
            local p = list[i - 1]
            assert(place[p.group] <= place[f.group], "groups in order")
            if p.group == f.group then assert(p.level >= f.level, "the higher level first: " .. f.name) end
        end
    end
    eq(by[730].group, "pvp", "Stormpike Guard is a battleground's")
    eq(by[509].group, "pvp", "the League of Arathor too")
    eq(by[72].group, "city", "Stormwind is a city")
    eq(by[576].group, "craft", "Timbermaw Hold sells recipes")
    eq(by[529].group, "world", "the Argent Dawn does not live on recipes")
    assert(by[609].level > by[93].level, "Cenarion Circle is for a higher level than the Magram")
    -- the star is the player's: off the trade camp, onto another faction
    ns.SetFav(CAMP_A, false)
    ns.SetFav(576, true)
    list = ns.Factions()
    eq(list[1].id, 576, "the starred faction is on top")
    for _, f in ipairs(list) do if f.id == CAMP_A then eq(f.group, "craft", "the camp goes to its group") end end
    ns.Reset()
    eq(ns.Factions()[1].id, CAMP_A, "a reset gives the star back")
end)

test("it registers with the hub, and alone keeps its own entry", function()
    Fake({ hub = true })
    local ns = Load()
    local r = W.registered
    eq(r.key, "Treasury", "key")
    eq(r.slash, "/gtr", "slash")
    assert(r.window() == ns.Window(), "window")
    assert(type(r.open) == "function" and type(r.reset) == "function" and type(r.summary) == "function", "functions")
    Fake({})
    ns = Load()
    eq(ns.alone.key, "Treasury", "alone")
    assert(SlashCmdList.GULLITREASURY, "slash command")
end)

W.finish()
