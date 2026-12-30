-- Run from the repository root: lua5.1 tests/treasury/test.lua
local G = "Player-1-0000000A" -- the fake client's GUID of this character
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
            -- a trainer's price, or 0 where only AllTheThings' trainer lists name the trainer
            if r.kind == "trainer" then assert(r.ref >= 0, "trainer price of " .. r.spell) end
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
            -- 0: an officer sells it and the data does not name the standing
            assert(e.standing == 0 or (e.standing >= 4 and e.standing <= 8), "standing of " .. e.item)
            assert(e.slot, "slot of " .. e.item)
            if e.spell > 0 then assert(ns.bySpell[e.spell], "recipe of pattern " .. e.item) end
            if e.npc ~= "" and e.npc ~= 0 then assert(D.npc[e.npc], "npc of " .. e.item) end
        end
    end
    -- an enchant goes where its name says
    eq(ns.bySpell[7418].slot, "wrist", "Enchant Bracer - Minor Health")
    eq(ns.bySpell[23800].slot, "weapon", "Enchant Weapon - Agility")
    -- Gurubashi Mojo Madness (Zul'Gurub) has no known source: not the trainer's
    eq(ns.bySpell[24266].kind, "other", "Gurubashi Mojo Madness")
end)

test("raid drops: a pattern of a WoW Forever raid is a drop with its raid, never closed content", function()
    Fake({ profs = { [ENCHANTING] = 300 } })
    local ns = Load()
    -- Formula: Enchant Weapon - Spell Power was Molten Core's; it drops in the Barrow Deeps now
    local r = ns.bySpell[22749]
    assert(r, "the recipe is listed")
    eq(r.kind, "drop", "a drop")
    eq(ns.Gone(r), nil, "not closed content")
    local where = ns.Source(r).where
    local both = ns.L.SRC_TRASH:format(ns.AreaName(16597) .. ", " .. ns.AreaName(16871))
    assert(where and #where == 1, "one line")
    eq(where[1], both, "the ordinary enemies of Hyjal Summit and the Barrow Deeps")
    -- only AllTheThings lists these two, Wowhead's loot lacks them
    for _, spell in ipairs({ 22750, 22757 }) do
        eq(ns.Gone(ns.bySpell[spell]), nil, "not closed content: " .. spell)
        eq(ns.Source(ns.bySpell[spell]).where[1], both, "with its raids: " .. spell)
    end
    eq(ns.Data.rdrop.areas[16871], "The Barrow Deeps", "with its English name for a client that lacks it")
    local rows = ns.Recipes(ENCHANTING, { source = "drop" })
    assert(find(rows, function(x) return x.spell == 22749 end), "under the drops")
    -- every raid pattern of the data is a drop with a place, none is left as "other"
    local n = 0
    for item in pairs(ns.Data.rdrop.drops) do
        n = n + 1
        local rr = ns.RecipeOfPattern and ns.RecipeOfPattern(item)
        if rr then eq(rr.kind, "drop", "kind of " .. item) end
        assert(ns.RaidWhere(item)[1] ~= "", "a place for " .. item)
    end
    assert(n >= 20, "the raids' patterns: " .. n)
    eq(ns.RaidWhere(16203), nil, "no place for what drops in no raid")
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

-- #1440: a quest's reward at a standing said "can get now" and never a word of the quest, and an
-- item that teaches nothing said so again after its quest was done.
test("a quest's reward: do its quest, then the pattern in the bags, then known; a done quest gives nothing", function()
    local spec = { profs = { [333] = 320 }, rep = { [2765] = { 5, 4000 } }, items = {} }
    Fake(spec)
    local ns = Load()
    local L = ns.L
    local r, e, seal = ns.bySpell[1219578], ns.Entry(274392), ns.Entry(274020)
    eq(e.quest, 96422, "Dust to Dust")
    local state, arg = ns.RecipeState(r)
    eq(state, "can", "the standing is there")
    eq(ns.StateText(state, arg), L.S_QUEST, "the recipe says to do the quest")
    eq(ns.StateText(ns.RepState(seal), seal), L.S_QUEST, "and so does an item that teaches nothing")
    eq(ns.StateText("can", ns.Entry(20732)), L.S_CAN, "a vendor's ware does not")
    eq(ns.Source(r).quest, 96422, "its source is the quest")
    ns.Toggle()
    ns.ShowPage(2)
    -- the quest is handed in and the pattern comes: a moment later the states follow
    W.Fire("QUEST_TURNED_IN", 96422)
    eq((ns.RecipeState(r)), "questdone", "done, nothing in the bags")
    eq(ns.StateText("questdone", e), L.S_QUESTDONE, "in words")
    local before = ns.cache.states
    W.items[1] = 1
    W.Fire("BAG_UPDATE_DELAYED")
    eq(ns.cache.states, before, "another item in the bags keeps the recipe states")
    W.items[274392] = 1
    W.Fire("BAG_UPDATE_DELAYED")
    eq((ns.RecipeState(r)), "learn", "the pattern in the bags waits to be learned")
    eq(ns.RepState(e), "learn", "the same on the faction's page")
    W.items[274392] = nil
    W.known[1219578] = true
    W.Fire("NEW_RECIPE_LEARNED")
    W.Fire("BAG_UPDATE_DELAYED")
    eq((ns.RecipeState(r)), "known", "learned")
    -- the game's own answer after a login; an item in the bags is had, one that is gone is done
    spec.quests = { [seal.quest] = true }
    Fake(spec)
    ns = Load()
    eq(ns.RepState(ns.Entry(274020)), "questdone", "not \"can get now\" again after the quest")
    spec.items = { [274020] = 1 }
    Fake(spec)
    ns = Load()
    eq(ns.RepState(ns.Entry(274020)), "have", "the item in the bags")
    -- a repeatable quest gives it again; a client that cannot tell keeps the plain state
    local again
    for _, rows in pairs(ns.repRows) do
        for _, e2 in ipairs(rows) do
            if e2.quest and e2.quest < 0 and e2.spell == 0 and not again then again = e2 end
        end
    end
    assert(again, "a repeatable quest in the data")
    spec.rep[again.faction], spec.quests = { 8, 999 }, { [-again.quest] = true }
    Fake(spec)
    ns = Load()
    W.Fire("QUEST_TURNED_IN", -again.quest)
    eq(ns.RepState(ns.Entry(again.item)), "can", "a repeatable quest is never done")
    spec.items = {}
    Fake(spec)
    C_QuestLog = nil
    ns = Load()
    eq(ns.RepState(ns.Entry(274020)), "can", "no answer from the game")
end)

test("a quest reward whose giver AllTheThings does not name leads to the giver of QuestieDB", function()
    -- the tabard quests 98916 and 98917 (QUEST_GIVERS in the generator)
    for side, want in pairs({ Alliance = { 276504, 275273, 98917 }, Horde = { 276502, 275276, 98916 } }) do
        Fake({ faction = side, rep = {}, items = {}, quests = {} })
        local ns = Load()
        local e = ns.Entry(want[1])
        assert(e, side .. ": the tabard is listed")
        eq(e.npc, want[2], side .. ": who gives its quest")
        eq(e.quest, want[3])
        assert(ns.Data.npc[e.npc][3] > 0, side .. ": and the giver has a place on the map")
    end
end)

test("a reward two quests give: the pattern not chosen comes again at a higher standing", function()
    -- 96414 at Friendly gives one of two schematics, 96415 at Honored the other one
    local spec = { profs = { [202] = 300 }, rep = { [2765] = { 5, 4000 } }, items = {}, quests = { [96414] = true } }
    Fake(spec)
    local ns = Load()
    local L = ns.L
    local e = ns.Entry(274389)
    local r = ns.bySpell[e.spell]
    eq(e.quest, 96414)
    eq(ns.RepState(e), "rep", "the first quest is done, the second asks for more")
    local state, arg = ns.RecipeState(r)
    eq(state, "rep", "the Professions page too")
    eq(ns.StateText(state, arg), L.S_REP:format(ns.StandingName(6)), "and it names Honored")
    eq(ns.StateText("rep", e), L.S_REP:format(ns.StandingName(6)))
    eq(ns.Source(r).standing, 6, "its source as well")
    spec.rep[2765] = { 6, 9000 }
    Fake(spec)
    ns = Load()
    eq(ns.RepState(ns.Entry(274389)), "can", "Honored: the second quest")
    eq((ns.RecipeState(ns.bySpell[e.spell])), "can")
    spec.quests[96415] = true
    Fake(spec)
    ns = Load()
    eq(ns.RepState(ns.Entry(274389)), "questdone", "both are done")
    -- a second quest that repeats is never done
    Fake({ rep = { [609] = { 7, 21000 } }, items = {}, quests = { [8341] = true, [8342] = true } })
    ns = Load()
    eq(ns.RepState(ns.Entry(20451)), "can", "a repeatable quest gives the ring again")
    -- the pattern in the bags waits for the skill on both pages alike
    Fake({ profs = { [202] = 1 }, rep = { [2765] = { 5, 4000 } }, items = { [274389] = 1 } })
    ns = Load()
    e = ns.Entry(274389)
    r = ns.bySpell[e.spell]
    assert(r.learn > 1, "it asks for a skill")
    eq((ns.RecipeState(r)), "skill")
    eq(ns.RepState(e), "skill")
    eq(ns.StateText("skill", e), ns.L.S_SKILL:format(r.learn), "with the rank it asks for")
end)

test("what the game does not have yet: hidden at first, a switch shows it, a wish of it stays", function()
    Fake({ faction = "Alliance", profs = { [TAILORING] = 300, [164] = 300 } })
    local ns = Load()
    eq(ns.db.showGone, false, "off at first")
    local vest = ns.bySpell[24091]   -- Bloodvine Vest: its pattern comes from Zul'Gurub, not open
    eq(ns.Gone(vest), 1, "a raid that is not open")
    eq(ns.Gone(ns.bySpell[20848]), 2, "Lokhtos is not in Blackrock Depths yet")
    eq(ns.Gone(ns.bySpell[22921]), nil, "Dire Maul's patterns are only unconfirmed: shown as usual")
    -- a Season of Discovery pattern no source gives in WoW Forever (owner, 2026-12-12)
    eq(ns.Gone(ns.bySpell[1231164]), 3, "Enchant Weapon - Grand Sorcerer")
    eq(ns.Gone(ns.bySpell[1224636]), 3, "Scarlet Soldier's Grips")
    eq(ns.Gone(ns.bySpell[1244421]), nil, "Distilled Firewater has a vendor: shown")
    eq(ns.Gone(ns.bySpell[22749]), nil, "Spell Power drops in the Barrow Deeps: shown")
    assert(ns.L.GONE_3, "its reason has a text")
    -- a pattern whose name is not its recipe's (Formula: Enchant Bracer - Healing): AllTheThings
    -- pairs them, so the recipe is the Argent Dawn's, never "Other source"
    local heal = ns.bySpell[23802]
    eq(heal.kind, "rep"); eq(heal.ref, 19447)
    -- nothing in the game teaches Enchant Bracer - Spell Power: hidden (owner, 2026-12-12)
    eq(ns.Gone(ns.bySpell[1217189]), 4, "Enchant Bracer - Spell Power")
    assert(ns.L.GONE_4, "its reason has a text")
    -- the sources the sweep found, none of them "Other source" any more
    eq(ns.bySpell[1252330].kind, "rep", "Plans: Officer's Wristguard, the trade camp's")
    eq(ns.bySpell[1252330].ref, 251433)
    eq(ns.bySpell[16992].kind, "drop", "Plans: Frostguard drops from Foreman Marcrid")
    eq(ns.bySpell[18630].kind, "trainer", "Heavy Runecloth Bandage: the First Aid trainer")
    eq(ns.bySpell[11456].kind, "trainer", "Goblin Rocket Fuel: a trainer besides the crafted pattern")
    eq(ns.bySpell[14891].kind, "quest", "Smelt Dark Iron: Gloom'rel's quest")
    eq(ns.bySpell[26086].kind, "drop", "Felcloth Bag: the Journal of Jandice Barov")
    eq(ns.bySpell[23486].kind, "trainer", "Dimensional Ripper - Everlook: Zap Farflinger")
    eq(ns.Gone(ns.bySpell[24366]), 1, "Greater Dreamless Sleep: its pattern is Zul'Gurub's")
    local function has(rows, spell)
        for _, r in ipairs(rows) do if r.spell == spell then return true end end
        return false
    end
    local rows, _, total = ns.Recipes(TAILORING, {})
    assert(not has(rows, 24091), "hidden from the list")
    assert(not has(ns.Recipes(0, { find = "Bloodvine Vest" }), 24091), "and from a search")
    ns.SetWish(vest, true)
    local _, _, wishes = ns.Wishes()
    eq(wishes, 1, "the wish stays on the list")
    local facts = ns.FactsOf({ recipe = vest, state = "hunt" })
    assert(find(facts, function(f) return f[1] == ns.L.F_GONE and f[2] == ns.L.GONE_1 end), "the tooltip says why")
    ns.SetPref("showGone", true)
    local all, _, more = ns.Recipes(TAILORING, {})
    assert(has(all, 24091), "the switch shows it")
    assert(more > total, "and counts it")
    ns.SetPref("showGone", false)
    assert(not has(ns.Recipes(TAILORING, {}), 24091), "and hides it again")
    local n = 0
    for _ in pairs(ns.Data.gone.s) do n = n + 1 end
    assert(n >= 80 and n <= 130, "about ninety recipes are sure: " .. n)
end)

test("the slot filter: counts per slot, and only that slot's recipes", function()
    Fake({ profs = { [ENCHANTING] = 300 } })
    local ns = Load()
    local all, slots, total = ns.Recipes(ENCHANTING, {})
    eq(#all, total, "all rows")
    local shown = 0
    for _, r in ipairs(ns.lineRows[ENCHANTING]) do if not ns.Gone(r) then shown = shown + 1 end end
    eq(total, shown, "nothing filtered but what the game does not have yet")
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

test("high-end, new in WoW Forever and the source: each cuts the list, and counts what it would leave", function()
    Fake({ profs = { [ENCHANTING] = 300 } })
    local ns = Load()
    local all, slots, total, extra = ns.Recipes(ENCHANTING, {})
    local high, forever, src = 0, 0, {}
    for _, r in ipairs(all) do
        if r.learn >= ns.HIGH_SKILL then high = high + 1 end
        if ns.IsForever(r) then forever = forever + 1 end
        src[ns.SourceOf(r)] = (src[ns.SourceOf(r)] or 0) + 1
    end
    assert(high > 0 and high < total, "a part is high-end: " .. high)
    assert(forever > 0 and forever < total, "a part is WoW Forever's own: " .. forever)
    eq(extra.high, high, "the count of the high-end ones")
    eq(extra.forever, forever, "the count of Forever's own")
    eq(extra.any, total, "any source")
    for _, key in ipairs(ns.SOURCES) do eq(extra.sources[key] or 0, src[key] or 0, "the count of " .. key) end
    eq(src.starter, nil, "a starter recipe counts as the trainer's")
    -- only the high-end ones
    local rows, slots2, total2, extra2 = ns.Recipes(ENCHANTING, { high = true })
    eq(#rows, high, "high-end rows")
    eq(total2, high, "and the total")
    for _, r in ipairs(rows) do assert(r.learn >= ns.HIGH_SKILL, "skill of " .. r.spell) end
    local sum = 0
    for _, n in pairs(slots2) do sum = sum + n end
    eq(sum, high, "the slots count only them")
    eq(extra2.high, high, "its own count stays")
    assert(extra2.forever < forever, "the other filter counts inside it")
    -- only WoW Forever's own, and both together
    rows = ns.Recipes(ENCHANTING, { forever = true })
    eq(#rows, forever, "Forever rows")
    for _, r in ipairs(rows) do assert(ns.IsForever(r), "Forever's own: " .. r.spell) end
    rows = ns.Recipes(ENCHANTING, { forever = true, high = true })
    eq(#rows, extra2.forever, "both together")
    -- one source, with a slot
    local drop, _, _, extra3 = ns.Recipes(ENCHANTING, { source = "drop" })
    eq(#drop, src.drop, "the drops")
    for _, r in ipairs(drop) do eq(r.kind, "drop", "kind of " .. r.spell) end
    eq(extra3.any, total, "the source list keeps its counts while one is picked")
    eq(extra3.sources.trainer, src.trainer, "also of the others")
    local one = ns.Recipes(ENCHANTING, { source = "drop", slot = drop[1].slot })
    assert(#one > 0 and #one <= #drop, "with a slot")
    -- a classic trainer recipe is not Forever's, a Forever spell is, a Forever pattern is
    assert(not ns.IsForever({ spell = 7421, kind = "trainer", ref = 300000 }), "a trainer's price is no pattern")
    assert(ns.IsForever({ spell = 1249019, kind = "trainer", ref = 100 }), "a Forever spell")
    assert(ns.IsForever({ spell = 20025, kind = "vendor", ref = 245001 }), "a Forever pattern")
    assert(not ns.IsForever({ spell = 20025, kind = "vendor", ref = 16221 }), "a classic pattern")
end)

test("the page's own filters: switches in the state list, a number beside the state, and a reset", function()
    Fake({ profs = { [ENCHANTING] = 300 } })
    local ns = Load()
    ns.Toggle()
    ns.PickLine(ENCHANTING)
    local _, P, _, drops = ns.Parts()
    local all = #P.views
    local function item(fn) return find(drops[2].items(), fn) end
    local high = item(function(it) return it.switch ~= nil and it.tip == ns.L.HIGH_TIP:format(ns.HIGH_SKILL) end)
    assert(high, "the high-end switch")
    eq(high.switch, false, "off at first")
    eq(rawget(drops[2].right, "_text") or "", "", "no number while none is on")
    eq(item(function(it) return it.text == ns.L.FILTERS_CLEAR end), nil, "nothing to reset")
    high.pick()
    assert(#P.views > 0 and #P.views < all, "fewer rows: " .. #P.views)
    eq(#P.views, tonumber(high.right), "as many as the switch said")
    for _, v in ipairs(P.views) do assert(v.recipe.learn >= ns.HIGH_SKILL, "only high-end rows") end
    eq(rawget(drops[2].right, "_text"), "+1", "one filter is on")
    eq(item(function(it) return it.switch ~= nil and it.tip == ns.L.HIGH_TIP:format(ns.HIGH_SKILL) end).switch, true, "the switch is on")
    -- it stays for another profession and a slot
    ns.PickLine(TAILORING)
    for _, v in ipairs(P.views) do assert(v.recipe.learn >= ns.HIGH_SKILL, "still high-end") end
    ns.PickSlot(P.views[1].recipe.slot)
    for _, v in ipairs(P.views) do assert(v.recipe.learn >= ns.HIGH_SKILL, "with a slot too") end
    ns.PickSlot(nil)
    local n = #P.views
    -- the source and WoW Forever join it
    item(function(it) return it.text == ns.L.SRC_DROP end).pick()
    assert(#P.views < n, "the drops among them")
    for _, v in ipairs(P.views) do eq(v.recipe.kind, "drop", "a drop") end
    assert(item(function(it) return it.text == ns.L.SRC_DROP end).on, "the source is chosen")
    item(function(it) return it.switch ~= nil and it.tip == ns.L.FOREVER_TIP end).pick()
    eq(rawget(drops[2].right, "_text"), "+3", "three filters")
    for _, v in ipairs(P.views) do assert(ns.IsForever(v.recipe), "Forever's own") end
    -- the other pages have no such rows, and their state shows no number
    ns.ShowPage("rep")
    eq(item(function(it) return it.text == ns.L.SRC_DROP end), nil, "not on Reputations")
    eq(rawget(drops[2].right, "_text") or "", "", "no number there")
    ns.ShowPage("prof")
    eq(rawget(drops[2].right, "_text"), "+3", "back on Professions they are still on")
    item(function(it) return it.text == ns.L.FILTERS_CLEAR end).pick()
    eq(ns.FiltersOn(), 0, "reset")
    eq(#P.views, #ns.Recipes(TAILORING, {}), "every recipe again")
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
    eq(list[1].head, "prof", "the list is cut by section")
    eq(list[2].group, "can", "what can be taken comes first in its section")
    eq(list[1].count, 3, "the section's count")
    for _, w in ipairs(list) do
        if not w.head then eq(w.section, "prof", "a recipe, also one a faction sells, is a profession wish") end
    end
    local line, _, tile = ns.Summary()
    assert(line and tile.tone == "good" and tile.value == "1", "the hub's line")
    ns.SetWish(trainer, false)
    eq(select(3, ns.Wishes()), 2, "a wish taken away")
    W.known[drop.spell] = true
    ns.Invalidate()
    eq(select(3, ns.Wishes()), 1, "learned since: off the list by itself")
    eq(ns.cdb.want[ns.WishKey(drop)], nil, "not kept")
    assert(W.printed[#W.printed]:find(ns.RecipeName(drop), 1, true), "a chat line says so")
    ns.Reset()
    eq(next(ns.cdb.want), nil, "reset clears the wishes")
end)

test("the wish list: what it costs, by currency, and Buy at a vendor who sells a wish", function()
    Fake({})
    local ns = Load()
    local e, r = campRecipe(ns, CAMP_A, 5)
    local line = r.line
    local trainer = find(ns.lineRows[line], function(x) return x.kind == "trainer" and type(x.ref) == "number" and x.ref > 0 end)
    local vendor = find(ns.lineRows[line], function(x) return x.kind == "vendor" and ns.PatternOf(x) end)
    assert(trainer and vendor, "a trainer and a vendor recipe")
    local pattern = ns.PatternOf(vendor)
    Fake({ faction = "Alliance", profs = { [line] = 300 }, rep = { [CAMP_A] = { 6, 9500 } }, currency = { [e.cur] = 50 },
           money = 1000, hub = true })
    ns = Load()
    e = ns.Entry(e.item)
    for _, x in ipairs({ ns.bySpell[r.spell], ns.bySpell[trainer.spell], ns.bySpell[vendor.spell] }) do ns.SetWish(x, true) end
    -- the price of each: the trainer's from the data, the faction's in its currency, the vendor's not seen yet
    local list = ns.Wishes()
    local rows, unpriced = ns.WishTotals(list)
    eq(unpriced, 1, "the vendor's pattern has no price before its vendor was seen")
    local money = find(rows, function(x) return x.cur == 0 end)
    eq(money.need, trainer.ref, "the trainer's price")
    eq(money.have, 1000, "the money held")
    local favor = find(rows, function(x) return x.cur == e.cur end)
    eq(favor.need, e.cost, "the faction's price in its currency")
    eq(favor.short, math.max(0, e.cost - 50), "what is short")
    eq(rows[1].cur, 0, "money first")
    -- the page: a price column and the strip under the list
    ns.ShowPage("wish")
    local Wp = select(7, ns.Parts())
    assert(Wp.open:IsShown(), "the wish panel is open")
    assert(find(Wp.items, function(x) return x.cost end), "a price beside a wish")
    assert(Wp.foot and Wp.foot:IsShown(), "the strip of what it costs")
    assert(not Wp.foot.buy:IsShown(), "no Buy all away from a vendor")
    -- at a vendor who sells the pattern: its price is noted, the notice offers Buy all
    W.merchant = { { 12345, 10 }, { pattern, 400 } }
    W.Fire("MERCHANT_SHOW")
    eq(ns.db.seen[pattern][1], 400, "the vendor's price noted")
    eq(#ns.MerchantOffers(), 1, "one wish sold here")
    assert(ns.offerToast, "a notice at the vendor")
    eq(select(2, ns.WishTotals()), 0, "every wish priced now")
    Wp = select(7, ns.Parts())
    assert(Wp.foot.buy:IsShown(), "Buy all here")
    local v = find(Wp.views, function(x) return x.key == ns.WishKey(vendor) end)
    eq(v.wishNote, ns.L.NOTE_HERE, "the row says it is sold here")
    -- the row's panel: its map button buys
    ns.ClickWish(v, "LeftButton")
    local insp = select(6, ns.Parts())
    eq(insp.map:GetText(), ns.L.BUY, "the panel's button buys")
    insp.map:GetScript("OnClick")(insp.map)
    eq(#W.bought, 1, "bought from the vendor")
    eq(W.bought[1][1], pattern, "the pattern")
    -- the pattern in the bags: bought, so it leaves the list at once, and the vendor offers it no more
    W.items[pattern] = 1
    W.Fire("BAG_UPDATE_DELAYED")
    eq(ns.cdb.want[ns.WishKey(vendor)], nil, "bought: off the wish list")
    eq(select(3, ns.Wishes()), 2, "two wishes left")
    eq(#ns.MerchantOffers(), 0, "the vendor offers it no more")
    -- the vendor closes: no Buy any more
    W.Fire("MERCHANT_CLOSED")
    eq(ns.merchant, nil, "the vendor is closed")
    eq(#ns.MerchantOffers(), 0, "nothing to buy")
end)

test("recipes at a vendor: a notice for what this character or an alt can learn now", function()
    Fake({})
    local ns = Load()
    -- three vendor patterns of one profession, the lowest skill first
    local line = TAILORING
    local picks = {}
    for i = #ns.lineRows[line], 1, -1 do
        local x = ns.lineRows[line][i]
        if x.kind == "vendor" and ns.PatternOf(x) and not ns.Gone(x) and x.learn <= 250 then picks[#picks + 1] = x end
        if #picks == 4 then break end
    end
    assert(#picks == 4, "four vendor patterns")
    local mineR, knownR, altR, noneR = picks[1], picks[2], picks[3], picks[4]
    eq(ns.RecipeOfPattern(ns.PatternOf(mineR)).spell, mineR.spell, "a pattern names its recipe")
    eq(ns.RecipeOfPattern(12345), nil, "an item that teaches nothing")
    -- the alt has Tailoring and the game told its recipes once (it knows knownR), not altR
    local db = { chars = { ["Player-1-0000000B"] = { name = "Bullet Storm", class = 8,
                 skills = { [line] = 300 }, known = { [knownR.spell] = true, [mineR.spell] = true, [noneR.spell] = true } },
                 -- another alt with the profession whose recipes the game never told: says nothing
                 ["Player-1-0000000C"] = { name = "Quiet", class = 1, skills = { [line] = 300 }, known = {} } } }
    Fake({ profs = { [line] = 300 }, spells = { [knownR.spell] = true, [noneR.spell] = true, [altR.spell] = true }, money = 100000, db = db })
    ns = Load()
    W.merchant = { { ns.PatternOf(mineR), 500, left = 1 }, { ns.PatternOf(knownR), 500 }, { ns.PatternOf(altR), 500 },
                   { ns.PatternOf(noneR), 500 }, { 12345, 10 } }
    W.Fire("MERCHANT_SHOW")
    local list = ns.VendorRecipes()
    eq(#list, 2, "mine and the alt's; the ones everyone knows stay out")
    eq(list[1].recipe.spell, mineR.spell, "this character's first")
    assert(list[1].mine and list[1].limited, "mine, limited supply")
    eq(list[2].who, "Bullet Storm", "the alt who can learn it")
    assert(ns.offerToast, "a notice")
    -- Buy all buys only this character's own
    eq(ns.BuyAllHere(), 1, "one bought")
    eq(W.bought[1][1], ns.PatternOf(mineR), "this character's pattern")
    -- the pattern in the bags: no more an offer; a second visit tells nothing new
    W.items[ns.PatternOf(mineR)] = 1
    eq(#ns.VendorRecipes(), 1, "bought: only the alt's left")
    W.Fire("MERCHANT_CLOSED")
    ns.offerToast = nil
    W.Fire("MERCHANT_SHOW")
    eq(ns.offerToast, nil, "told once a session")
    W.Fire("MERCHANT_CLOSED")
    -- the switch stops it
    ns.toldRecipes = {}
    ns.SetPref("vendorRecipes", false)
    W.Fire("MERCHANT_SHOW")
    eq(#ns.VendorRecipes(), 0, "switched off: nothing")
    eq(ns.offerToast, nil, "no notice")
    W.Fire("MERCHANT_CLOSED")
    eq(#ns.VendorRecipes(), 0, "away from a vendor: nothing")
end)

test("a wish leaves the list on purchase and on learning, with the window closed", function()
    Fake({})
    local ns = Load()
    local vendor, other
    for _, line in ipairs(ns.Data.lines) do
        for _, x in ipairs(ns.lineRows[line]) do
            if x.kind == "vendor" and ns.PatternOf(x) then
                if not vendor then vendor = x elseif not other and x.line == vendor.line then other = x end
            end
        end
        if other then break end
    end
    assert(vendor and other, "two vendor recipes of one profession")
    Fake({ profs = { [vendor.line] = 300 } })
    ns = Load()
    -- no wishes: an event does no wish work
    local calls = 0
    local wishes = ns.Wishes
    ns.Wishes = function(...) calls = calls + 1; return wishes(...) end
    W.Fire("BAG_UPDATE_DELAYED")
    eq(calls, 0, "no wishes, no work")
    ns.Wishes = wishes
    ns.SetWish(ns.bySpell[vendor.spell], true)
    ns.SetWish(ns.bySpell[other.spell], true)
    -- learned while the profession list still says not learned: the spellbook knows it
    W.spells[vendor.spell] = true
    W.Fire("LEARNED_SPELL_IN_SKILL_LINE", vendor.spell, 1)
    eq(ns.cdb.want[ns.WishKey(vendor)], nil, "learned: off the list without the profession window")
    -- the game's own note of a learned recipe
    W.Fire("NEW_RECIPE_LEARNED", other.spell)
    eq(ns.cdb.want[ns.WishKey(other)], nil, "NEW_RECIPE_LEARNED: off the list")
    eq(next(ns.cdb.want), nil, "the list is empty")
end)

test("Buy all here buys only what the money pays for, and a wish made for what one has stays", function()
    Fake({})
    local ns = Load()
    local d1, d2 = ns.Data.world[1][1], ns.Data.world[2][1]
    Fake({ faction = "Alliance", money = 500, hub = true })
    ns = Load()
    ns.SetWish(ns.Drop(d1), true)
    ns.SetWish(ns.Drop(d2), true)
    W.merchant = { { d1, 300 }, { d2, 300 } }
    W.Fire("MERCHANT_SHOW")
    eq(ns.BuyAllWishes(), 1, "one of the two: the money is short for the second")
    eq(W.bought[1][1], d1)
    W.items[d1] = 1
    W.Fire("BAG_UPDATE_DELAYED")
    eq(select(3, ns.Wishes()), 1, "the bought one left the list")
    -- a wish for something already in the bags is kept under You have it
    ns.SetWish(ns.Drop(d1), true)
    local _, counts = ns.Wishes()
    eq(counts.got, 1, "kept, it was had when wished")
    assert(ns.Wished(ns.Drop(d1)))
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
    eq(db.chars[G].skills[TAILORING], 300, "the skill is saved")
end)

test("an empty realm name: the saved realm is used, and a Name- entry is merged", function()
    local db = { realm = "Realm", chars = {
        ["Tester-Realm"] = { name = "Tester", skills = { [TAILORING] = 100 }, known = {} },
        ["Tester-"] = { name = "Tester", skills = { [TAILORING] = 200 }, known = { [12086] = true } } } }
    Fake({ db = db, realm = "" })
    local ns = Load()
    eq(ns.CharKey(), G, "the key is the GUID, whatever the realm")
    eq(ns.Realm(), "Realm", "the saved realm stands in")
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    eq(db.chars["Tester-"], nil, "the realmless entry is gone")
    eq(db.chars["Tester-Realm"], nil, "and the old name entry moved too")
    eq(db.chars[G].known[12086], true, "its recipes moved")
    eq(db.chars[G].skills[TAILORING], 200, "the higher skill wins")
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

test("one TomTom waypoint of ours at a time", function()
    Fake({})
    local ns = Load()
    W.zoneName = "Orgrimmar"
    local live, n = {}, 0
    TomTom = { AddWaypoint = function() n = n + 1; live[n] = true; return n end,
               RemoveWaypoint = function(_, uid) live[uid] = nil end }
    for i = 1, 3 do assert(ns.SetPin({ who = "Someone", zone = "Orgrimmar", x = 10 * i, y = 20 }), "pin set") end
    eq(n, 3, "each click sets one")
    assert(live[3] and not live[1] and not live[2], "only the last one stays")
    TomTom.AddWaypoint = function() error("TomTom is not ready") end
    assert(ns.SetPin({ who = "Someone", zone = "Orgrimmar", x = 5, y = 5 }), "the game's own pin is set all the same")
    TomTom = nil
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

test("events come in bursts: one redraw, and none while the window is closed", function()
    Fake({ profs = { [TAILORING] = 10 } })
    local ns = Load()
    local n = 0
    ns.Refresh = function() n = n + 1 end
    for _ = 1, 5 do W.Fire("BAG_UPDATE_DELAYED") end
    W.Fire("UPDATE_FACTION")
    eq(#W.timers, 0, "a closed window sets no timer")
    W.now = W.now + 1
    W.RunTimers()
    eq(n, 0, "and draws nothing")
    ns.Shown = function() return true end
    for _ = 1, 5 do W.Fire("BAG_UPDATE_DELAYED") end
    W.Fire("UPDATE_FACTION")
    eq(#W.timers, 1, "one timer for the burst")
    eq(n, 0, "nothing yet")
    W.now = W.now + 1
    W.RunTimers()
    eq(n, 1, "one redraw")
end)

-- Counts the game calls that cost something when they are made for a whole book.
local function countCalls()
    local n = { recipe = 0, spell = 0, item = 0, frames = 0 }
    local function wrap(t, name, key)
        local fn = t[name]
        t[name] = function(...) n[key] = n[key] + 1; return fn(...) end
    end
    wrap(C_TradeSkillUI, "GetRecipeInfo", "recipe")
    wrap(C_Spell, "GetSpellName", "spell")
    wrap(C_Item, "GetItemNameByID", "item")
    wrap(C_Item, "GetItemCount", "item")
    local create = CreateFrame
    CreateFrame = function(...) n.frames = n.frames + 1; return create(...) end
    return n
end

test("loading and entering the game cost nothing: no index, no game calls, no window, no timer", function()
    Fake({ faction = "Alliance", profs = { [TAILORING] = 200, [ENCHANTING] = 150 }, rep = { [CAMP_A] = { 5, 4000 } },
           hub = true })
    local n = countCalls()
    local ns = Load()
    local atLoad = n.frames
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    for _ = 1, 20 do
        W.Fire("BAG_UPDATE_DELAYED")
        W.Fire("UPDATE_FACTION")
        W.Fire("CURRENCY_DISPLAY_UPDATE")
        W.Fire("SKILL_LINES_CHANGED")
        W.Fire("GET_ITEM_INFO_RECEIVED", 2589, true)
    end
    W.now = W.now + 5
    W.RunTimers()
    eq(W.registered.summary(), nil, "the hub's line with no wish")
    eq(ns.Indexed(), false, "nothing of the data is indexed")
    eq(n.recipe + n.spell + n.item, 0, "no game call about a recipe or an item")
    eq(n.frames, atLoad, "no frame made after the files ran")
    eq(#W.timers, 0, "no timer waits")
    eq((ns.Parts()), nil, "the window is not built")
    -- the first open builds one page, and the row panel only when a row is chosen
    ns.Toggle()
    assert(ns.Indexed(), "the first open reads the data")
    local _, P, _, _, _, panel = ns.Parts()
    assert(#P.views > 0, "the list shows")
    eq(panel, nil, "no row panel yet")
end)

test("a wish reads only its own recipe when the game starts", function()
    Fake({ faction = "Alliance", profs = { [TAILORING] = 200 }, hub = true })
    local ns = Load()
    local r = ns.lineRows[TAILORING][1]
    local key = ns.WishKey(r)
    Fake({ faction = "Alliance", profs = { [TAILORING] = 200 }, hub = true, cdb = { want = { [key] = 1 } } })
    local n = countCalls()
    ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    assert(W.registered.summary(), "the hub's line of the wish")
    assert(n.recipe + n.spell + n.item <= 4, "a few calls for one wish: " .. (n.recipe + n.spell + n.item))
    eq(rawget(ns.lineRows, TAILORING), nil, "no list of a whole profession is built for it")
end)

test("events that change nothing we show draw nothing; a clicked row builds nothing", function()
    Fake({ faction = "Alliance", profs = { [TAILORING] = 200 }, rep = { [CAMP_A] = { 5, 4000 } } })
    local ns = Load()
    ns.Toggle()
    ns.Shown = function() return true end
    local drawn = 0
    local refresh = ns.Refresh
    ns.Refresh = function() drawn = drawn + 1; return refresh() end
    local n = countCalls()
    -- a reputation and a currency of somebody else: the game says "changed", ours did not
    W.Fire("UPDATE_FACTION")
    W.Fire("CURRENCY_DISPLAY_UPDATE")
    W.now = W.now + 1
    W.RunTimers()
    eq(drawn, 0, "nothing moved, nothing drawn")
    eq(n.recipe, 0, "and no recipe asked for again")
    -- ours moved: one redraw with the new standing
    W.rep[CAMP_A] = { 6, 9500 }
    W.Fire("UPDATE_FACTION")
    W.now = W.now + 1
    W.RunTimers()
    eq(drawn, 1, "the standing moved: one redraw")
    eq(ns.Standing(CAMP_A).reaction, 6, "the new standing is read")
    -- bags never throw away what was read about recipes
    W.Fire("BAG_UPDATE_DELAYED")
    W.now = W.now + 1
    W.RunTimers()
    eq(n.recipe, 0, "a bag update asks for no recipe")
    -- a click on a row keeps the blocks that stand
    local _, P = ns.Parts()
    local blocks = P.blocks
    ns.ClickRow(P, P.views[1], "LeftButton")
    eq(P.blocks, blocks, "the same blocks after a click")
    eq(n.recipe + n.spell, 0, "and no game call for the list")
end)

test("the rest of the book is read in the background over several frames", function()
    Fake({ faction = "Alliance", profs = { [TAILORING] = 200 } })
    local ns = Load()
    local ms = 0
    debugprofilestop = function() ms = ms + 3; return ms end
    ns.Toggle()
    local _, P = ns.Parts()
    assert(#P.views > 0, "the window shows its list at once")
    local S = ns.Skin
    assert(S.JobRunning("treasuryWarm"), "the rest is a job")
    local frames = 0
    while S.JobRunning("treasuryWarm") and frames < 5000 do
        for _, g in ipairs(W.frames) do
            local fn = rawget(g, "_OnUpdate")
            if fn then fn(g, 0.016) end
        end
        frames = frames + 1
    end
    debugprofilestop = nil
    assert(frames > 1, "it took more than one frame: " .. frames)
    local n = countCalls()
    local all = ns.Recipes(0, { find = "spell" })
    assert(#all > 1000, "every profession is searched")
    eq(n.recipe + n.spell, 0, "all of it was read already")
    ns.Refresh()
    assert(not S.JobRunning("treasuryWarm"), "and it is not read twice")
end)

test("the window: builds, has one of the two widths, its pages and filters switch", function()
    Fake({ faction = "Alliance", profs = { [TAILORING] = 200, [ENCHANTING] = 150 }, rep = { [CAMP_A] = { 5, 4000 } } })
    local ns = Load()
    local frame = ns.Window()
    assert(frame, "window")
    eq(ns.Window(), frame, "built once")
    ns.Toggle()
    for i = 1, 5 do ns.ShowPage(i) end
    for key, i in pairs(ns.PAGES) do
        ns.ShowPage(key)
        eq(select(3, ns.Parts()).selected or i, i, "a page by its name: " .. key)
    end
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
    ns.ShowPage("wish")
    ns.SetWish(ns.lineRows[TAILORING][1], true)
    ns.Slash("rep")
    ns.Slash("reals")
    eq(select(3, ns.Parts()).selected, ns.PAGES.real, "the page of what Reals buy")
    ns.Slash("world")
    ns.Slash("want")
    ns.Slash("reset")
    eq(ns.db.filter, "all", "reset puts the filter back")
end)

test("every profession at once: one list, the same filters, sorted by skill", function()
    Fake({ faction = "Alliance", profs = { [TAILORING] = 200 } })
    local ns = Load()
    local all, slots, total = ns.Recipes(0, {})
    local sum = 0
    for _, line in ipairs(ns.Data.lines) do
        for _, r in ipairs(ns.lineRows[line]) do if not ns.Gone(r) then sum = sum + 1 end end
    end
    eq(#all, sum, "every recipe of every profession the game has")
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
    local _, P, _, drops, _, none = ns.Parts()
    eq(none, nil, "the panel under the list is not built before a row is chosen")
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
    local insp = select(6, ns.Parts())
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
    eq(#drops[2].items(), #ns.FILTERS + 10 + #ns.SOURCES, "the states, the page's own filters, the switches, the sources")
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
    local _, P = ns.Parts()
    local v = find(P.views, function(x) return x.recipe.spell == 7418 end)
    ns.ClickRow(P, v, "LeftButton")
    local insp = select(6, ns.Parts())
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
    ns.ShowPage("wish")
    local Wp = select(7, ns.Parts())
    eq(#Wp.views, 0, "empty")
    assert(Wp.empty:IsShown(), "the empty state")
    local _, r = campRecipe(ns, CAMP_A, 5)
    local _, far = campRecipe(ns, CAMP_A, 7)
    ns.SetWish(r, true)
    if far then ns.SetWish(far, true) end
    ns.Refresh()
    eq(#Wp.views, 0, "a recipe is no wish of the Reputations page")
    ns.ShowPage("prof")
    assert(#Wp.views >= 1, "the wishes")
    for _, v in ipairs(Wp.views) do
        assert(v.wishNote and v.wishNote ~= "", "a wish says what it waits for")
    end
    if far then
        local list = ns.Wishes()
        local w = find(list, function(x) return x.recipe == far end)
        local note = ns.WishNote(w)
        assert(note:find(ns.StandingName(7), 1, true), "the standing still to reach: " .. note)
    end
end)

test("the battlegrounds: the whole list of the supply officers, each at the standing the officer asks", function()
    local STORMPIKE, ARATHOR, SILVERWING = 730, 509, 890
    local CHARGER, DON_JULIO, TOME, UNSTOPPABLE, GIRDLE, TABARD = 19030, 19325, 19308, 19323, 19091, 19506
    Fake({ faction = "Alliance", rep = { [STORMPIKE] = { 7, 21000 }, [ARATHOR] = { 6, 9000 }, [SILVERWING] = { 8, 42000 } },
           items = { [TOME] = 1 }, levels = { [19522] = 55 } })
    local ns = Load()
    -- the names the data has, as while the client loads the items
    C_Item.GetItemNameByID = function() return nil end
    local function entry(f, item) return find(ns.repRows[f], function(e) return e.item == item end) end
    -- Alterac Valley: the mount, the rings, the off-hands and the weapons are there
    assert(#ns.repRows[STORMPIKE] > 35, "the Stormpike list: " .. #ns.repRows[STORMPIKE])
    eq(entry(STORMPIKE, CHARGER).kind, "mount", "the mount")
    eq(entry(STORMPIKE, DON_JULIO).slot, "finger", "a ring")
    eq(entry(STORMPIKE, TOME).slot, "offhand", "an off-hand")
    -- WoW Forever keeps the standing on the vendor: it comes from the officer's page on Wowhead
    eq(entry(STORMPIKE, CHARGER).standing, 8, "the mount at Exalted")
    eq(entry(STORMPIKE, UNSTOPPABLE).standing, 8, "The Unstoppable Force at Exalted")
    eq(entry(STORMPIKE, GIRDLE).standing, 6, "a girdle at Honored")
    eq(entry(STORMPIKE, 19032).standing, 5, "the tabard at Friendly")
    eq(entry(STORMPIKE, 17349).standing, 5, "a healing draught at Friendly: the officer's condition, not the classic game's")
    for _, e in ipairs(ns.repRows[STORMPIKE]) do assert(e.standing > 0, "a standing for " .. e.item) end
    eq(ns.RepState(entry(STORMPIKE, CHARGER)), "rep", "the mount waits for Exalted")
    eq(ns.RepState(entry(STORMPIKE, GIRDLE)), "can", "the girdle is open at Revered")
    eq(ns.RepState(entry(STORMPIKE, TOME)), "have", "one in the bags is had")
    -- the officer outside the battleground is the one to walk to
    local spot = ns.Spot(entry(STORMPIKE, CHARGER).npc)
    eq(spot.who, "Thanthaldis Snowgleam", "the officer in the Alterac Mountains")
    -- Arathi Basin
    eq(entry(ARATHOR, 20069).standing, 8, "Ironbark Staff at Exalted")
    eq(entry(ARATHOR, 20071).standing, 5, "Talisman of Arathor at Friendly")
    eq(ns.RepState(entry(ARATHOR, 20047)), "can", "a girdle at Honored, the character is Honored")
    eq(ns.RepState(entry(ARATHOR, 20069)), "rep", "the staff waits for Exalted")
    -- Warsong Gulch: a rank without a faction in the client's table is the officer's faction
    eq(entry(SILVERWING, 19578).standing, 8, "Berserker Bracers at Exalted")
    eq(entry(SILVERWING, 19522).standing, 6, "Lorekeeper's Ring at Honored")
    -- the level: the game's once it has the item, else the data's
    eq(ns.ReqLevel(entry(SILVERWING, 19522)), 55, "the game's level")
    eq(ns.ReqLevel(entry(SILVERWING, 19523)), entry(SILVERWING, 19523).level, "the data's level")
    assert(entry(SILVERWING, 19523).level > 0, "the data has a level")
    -- an item no source names a standing for: sold, and nothing said about the standing, also at Exalted
    eq(entry(SILVERWING, TABARD).standing, 0, "no standing in the data")
    eq(ns.RepState(entry(SILVERWING, TABARD)), "sold", "sold, and nothing said about the standing")
    local silverwing = find(ns.Factions(), function(f) return f.id == SILVERWING end)
    local named = 0
    for _, e in ipairs(ns.repRows[SILVERWING]) do if e.standing > 0 then named = named + 1 end end
    assert(named < #ns.repRows[SILVERWING], "some have no standing")
    eq(silverwing.can, named, "at Exalted only the items with a standing count as open")
    -- the ladder: the standings, then one block of what has no standing; "can" leaves it out
    local list = ns.Ladder(SILVERWING, {})
    local heads = {}
    for _, x in ipairs(list) do if x.head then heads[#heads + 1] = x end end
    eq(heads[#heads].head, 0, "the unknown ones last")
    eq(heads[#heads].band, "unknown", "their band")
    eq(heads[#heads].count, #ns.repRows[SILVERWING] - named, "all of them")
    assert(heads[1].head >= 4, "the standings first")
    for _, x in ipairs((ns.Ladder(SILVERWING, { filter = "can" }))) do
        if x.item then assert(x.standing > 0, "nothing of an unknown standing can be taken for sure") end
    end
    -- of two entries of an item, the one with a standing wins
    ns.repAll[1] = { { item = 1, standing = 0, side = "" }, { item = 1, standing = 7, side = "" } }
    eq(ns.Entry(1).standing, 7, "the known standing")
    -- a wish for such an item is one to find, and its note says who sells it
    ns.SetWish(entry(SILVERWING, TABARD), true)
    local wishes = ns.Wishes()
    local at
    for i, w in ipairs(wishes) do if w.entry and w.entry.item == TABARD then at = i end end
    assert(at, "the wish")
    local section
    for i = at, 1, -1 do if wishes[i].head then section = wishes[i].head break end end
    eq(wishes[at].group, "hunt", "its group")
    eq(section, "pvp", "a battleground faction's item is a PvP wish")
    local officer = ns.Spot(entry(SILVERWING, TABARD).npc).who
    assert(officer and officer ~= "", "the officer has a name")
    -- the window: a block for them with its note, and same-named items show their level
    ns.ShowPage(2)
    ns.PickFaction(SILVERWING)
    local _, R = ns.Parts()
    local last = R.blocks[#R.blocks]
    eq(last.title, ns.L.S_SOLD, "the block's title")
    eq(last.right, ns.L.BAND_SOLD, "and why")
    eq(last.rmark, nil, "no padlock: it is not closed")
    assert(ns.WishNote(wishes[at]):find(officer, 1, true), "who sells it: " .. ns.WishNote(wishes[at]))
    local text, colour = ns.StateText("sold")
    eq(text, ns.L.S_SOLD, "the state's word")
    assert(colour, "and a colour")
    local ring = find(R.views, function(v) return v.entry.item == 19523 end)
    assert(ring and ring.twin, "five rings of one name")
    eq(ring.num, tostring(entry(SILVERWING, 19523).level), "its level tells it apart, in the number column")
    assert(not ring.label:find(ring.num, 1, true), "so a long name never cuts it away: " .. ring.label)
    eq(ring.numBad, false, "a level the character has is not red")
    eq(R.skill, true, "and the list keeps room for that column")
    local legend = {}
    for _, e in ipairs(R.legend.entries) do if e.text then legend[e.text] = true end end
    assert(legend[ns.L.LEG_LEVEL], "the legend names the level column")
    assert(not legend[ns.L.LEG_SKILL], "and no recipe skill: this faction sells no pattern")
    local tabard = find(R.views, function(v) return v.entry.item == TABARD end)
    assert(tabard and not tabard.twin, "one tabard")
    -- a faction with a standing for everything has no such block
    ns.PickFaction(STORMPIKE)
    _, R = ns.Parts()
    assert(R.blocks[#R.blocks].title ~= ns.L.S_SOLD, "Alterac Valley: every item under its standing")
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
    eq(by[2819].group, "raid", "The Watchers are a raid's faction")
    eq(by[72].group, "city", "Stormwind is a city")
    eq(by[576].group, "craft", "Timbermaw Hold sells recipes")
    eq(by[529].group, "craft", "the Argent Dawn sells its patterns for reputation")
    eq(by[87].group, "world", "the Bloodsail Buccaneers do not live on recipes")
    for _, f in ipairs(ns.Data.factions) do
        -- the cities have none: they are all alike in the order
        assert(ns.FactionLevel(f[1]) > 0 or f[4] == "city", "no level: a row in ns.FACTION_LEVEL for " .. f[2])
    end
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

test("a skill level is never cut: no fixed width, and the row keeps the font's room for it", function()
    Fake({ faction = "Alliance", profs = { [ENCHANTING] = 150 } })
    -- a font wider than the one the sizes were drawn for
    W.textWidth = function(text) return #text * 10 end
    local ns = Load()
    ns.Toggle()
    ns.PickLine(ENCHANTING)
    local _, P = ns.Parts()
    eq(ns.SkillW(), 38, "three of the widest digits and the gap")
    local seen = 0
    for _, c in ipairs(P.list.cells) do
        if c.view and c.view.recipe then
            seen = seen + 1
            eq(rawget(c.num, "_width"), nil, "the number has no width that could cut it")
            eq(rawget(c.num, "_text"), tostring(c.view.recipe.learn), "the whole skill level")
            local at = rawget(c.name, "_point")
            assert(at[1] == "RIGHT" and at[2] <= -(20 + ns.SkillW()), "the name ends before the number: " .. tostring(at[2]))
        end
    end
    assert(seen > 10, "rows were checked")
end)

test("the chips keep their names: one row, else two, and only a list too long for two loses them", function()
    Fake({ faction = "Alliance", profs = { [ENCHANTING] = 150 }, rep = { [CAMP_A] = { 5, 4000 } } })
    local ns = Load()
    ns.Toggle()
    ns.PickLine(ENCHANTING)
    local _, P = ns.Parts()
    local chips = P.chips
    eq(chips.level, 1, "every chip has its name")
    eq(chips.rows, 3, "the slots of enchanting take three rows beside the wish panel")
    local two = P.list:ViewH()
    eq(chips:Room(), 3 * 24 + 2 * 4 + 8, "the room of three rows")
    -- the wish panel folded: the list is wider and two rows hold them
    ns.SetWishOpen(false)
    eq(P.chips.rows, 2, "two rows with the panel folded")
    ns.SetWishOpen(true)
    -- a short list of chips stays in one row, with its names
    ns.ShowPage(2)
    ns.PickFaction(609)
    local _, R = ns.Parts()
    assert(R.chipsOn, "a faction with patterns of several professions has chips")
    local few = {}
    for i = 1, 3 do few[i] = R.chips.items[i] end
    R.chips:Set(few)
    eq(R.chips.rows, 1, "a few professions fit in one row")
    eq(R.chips.level, 1, "with their names")
    -- a font so wide that two rows are not enough: one row, names only where they must be
    Fake({ faction = "Alliance", profs = { [ENCHANTING] = 150 } })
    W.textWidth = function(text) return #text * 30 end
    ns = Load()
    ns.Toggle()
    ns.PickLine(ENCHANTING)
    _, P = ns.Parts()
    assert(P.chips.level >= 2, "without the names")
    if P.chips.level < 4 then
        eq(P.chips.rows, 1, "back to one row")
        assert(P.list:ViewH() > two, "and the list has the room of the other rows")
    else
        assert(P.chips.rows <= ns.CHIP_ROWS, "icons alone wrap, at most the rows chips may take")
    end
end)

test("the list fades where it goes on, and a chosen row is not under the fade", function()
    Fake({ faction = "Alliance", profs = { [TAILORING] = 200 } })
    local ns = Load()
    ns.Toggle()
    ns.PickLine(0)
    local _, P = ns.Parts()
    local g = P.list
    assert(g.fadeBottom:IsShown(), "more below")
    assert(not g.fadeTop:IsShown(), "nothing above yet")
    g:Scroll(300)
    assert(g.fadeTop:IsShown() and g.fadeBottom:IsShown(), "in the middle both show")
    g:Scroll(1e9)
    assert(not g.fadeBottom:IsShown(), "at the end nothing is below")
    -- a short list has neither
    ns.SetFind("zzzz nothing")
    _, P = ns.Parts()
    assert(not P.list.fadeBottom:IsShown() and not P.list.fadeTop:IsShown(), "an empty list does not fade")
end)

test("a list a few pixels taller than its window gets lower rows, not a scroll bar", function()
    Fake({ faction = "Alliance", profs = { [TAILORING] = 200 } })
    local ns = Load()
    ns.Toggle()
    ns.PickLine(0)
    local _, P = ns.Parts()
    local g = P.list
    local at = 0
    local function views(n)
        local out = {}
        for i = 1, n do out[i] = P.views[at + i] end
        at = at + n
        return out
    end
    -- three blocks, the last a line too many for rows of 20
    local view = g:ViewH()
    local lines = math.floor((view - 3 * 22 - 6 - 10) / 20)
    local blocks = { { title = "a", views = views(9) }, { title = "b", views = views(9) },
                     { title = "c", views = views((lines - 6 + 1) * 3) } }
    g:SetData(blocks)
    assert(g.line < 20 and g.line >= 17, "lower rows: " .. tostring(g.line))
    assert(g.total <= view, "it fits")
    assert(not g.bar:IsShown(), "no scroll bar")
    assert(not g.fadeBottom:IsShown(), "nothing cut at the bottom")
    -- a list far too long keeps its rows and scrolls
    at = 0
    g:SetData({ { title = "a", views = views(300) } })
    eq(g.line, 20, "full rows")
    assert(g.bar:IsShown(), "and a scroll bar")
end)

test("every faction has a picture and, where it is known, a level; the menu covers the list", function()
    Fake({ faction = "Horde" })
    local ns = Load()
    for _, f in ipairs(ns.Data.factions) do
        assert(ns.FACTION_ICON[f[1]], "a picture for " .. f[2] .. " (" .. f[1] .. ")")
        assert(ns.FactionIcon(f[1]):find("^Interface\\Icons\\"), "a game icon")
    end
    eq(ns.FactionIcon(-1), ns.FACTION_ICON_OTHER, "an unknown faction still has one")
    local by = {}
    for _, f in ipairs(ns.Factions()) do
        by[f.id] = f
        assert(f.icon, "the row carries it: " .. f.id)
    end
    -- The Watchers: what ATT lists of the quartermaster (since 2026-12-11) and the rest from
    -- the client's item export, the quartermaster's place by hand (the generator's QUARTERMASTERS).
    assert(by[2819], "The Watchers are a faction of the list")
    eq(by[2819].level, 60, "The Watchers are a raid's faction")
    local per, spot = {}, nil
    for _, r in ipairs(ns.Data.rep[2819]) do
        per[r[2]] = (per[r[2]] or 0) + 1
        spot = spot or ns.Spot(r[5])
        assert(ns.Data.names[r[1]], "a name for " .. r[1])
    end
    eq(per[5], 4, "four signets at Friendly")
    eq(per[6], 6, "four signets, the filigree and the jewel at Honored")
    eq(per[7], 4, "four signets at Revered")
    eq(per[8], 5, "four signets and the Gray Warden Saber at Exalted")
    eq(spot and spot.who, "Nelanna Keeneye", "the quartermaster")
    eq(spot and spot.map, 1452, "she stands in Winterspring")
    -- Gadgetzan and Everlook: ATT has their quartermasters' goods without a reputation, so the
    -- standings are the client's and the places by hand too
    for fid, want in pairs({ [369] = { "Rettrick", 1446, 6, { [5] = 3, [6] = 2, [7] = 1 } },
                             [577] = { "Zippie Fizzbolt", 1452, 8, { [5] = 4, [6] = 3, [7] = 1 } } }) do
        assert(by[fid], "a faction of the list: " .. fid)
        local n = {}
        eq(#ns.Data.rep[fid], want[3], "all goods of " .. fid)
        for _, r in ipairs(ns.Data.rep[fid]) do
            n[r[2]] = (n[r[2]] or 0) + 1
            eq(ns.Spot(r[5]).who, want[1], "who sells " .. r[1])
            eq(ns.Spot(r[5]).map, want[2], "where " .. r[1])
            assert(ns.Data.names[r[1]], "a name for " .. r[1])
        end
        for standing, count in pairs(want[4]) do eq(n[standing], count, fid .. " at " .. standing) end
    end
    -- the supply officers' rations, bandages and potions (named by Wowhead's officer pages only),
    -- each once and under the officer who sells the faction's other goods
    for fid, items in pairs({ [509] = { 20225, 20226, 20227, 20237, 20243, 20244 },
                              [510] = { 20222, 20223, 20224, 20232, 20234, 20235 },
                              [889] = { 19060, 19061, 19062, 19066, 19067, 19068 },
                              [890] = { 19060, 19061, 19062, 19066, 19067, 19068 },
                              [2798] = {}, [2799] = {} }) do
        local seen = {}
        for _, r in ipairs(ns.Data.rep[fid]) do
            assert(not seen[r[1]], "once: " .. r[1])
            seen[r[1]] = r
        end
        for _, id in ipairs({ 17348, 17349, 17351, 17352 }) do items[#items + 1] = id end
        for _, id in ipairs(items) do
            local r = seen[id]
            assert(r, id .. " is sold by " .. fid)
            assert(r[2] >= 5 and ns.Spot(r[5]), "a standing and a place for " .. id)
        end
    end
    -- Kania's two formulas ask for the Cenarion Circle (the generator's FACTION_ITEMS)
    eq(ns.Entry(20732).faction, 609, "Greater Fire Resistance is the Circle's")
    eq(ns.Entry(20732).standing, 5, "at Friendly")
    eq(ns.Entry(20733).standing, 6, "Greater Nature Resistance at Honored")
    -- Dala Fairmaw's Alchemist's Stone: only guides name its standing (the generator's FACTION_GUIDES)
    eq(ns.Entry(13517).faction, 2747, "Alchemist's Stone is the Barkskin Burrow's")
    eq(ns.Entry(13517).standing, 8, "at Exalted")
    -- Guardians of Hyjal: Aisarra Nightmeadow sells the crafted tier patterns for the faction
    -- (the generator's FACTION_VENDORS); no source names a standing for a pattern, so it asks
    -- for none: Neutral, open to everyone (owner, 2026-12-09), never "standing not known"
    -- (her quests' rewards, at cost 0 and Friendly, are looked at below)
    local quest = {}
    for _, id in ipairs({ 274020, 274277, 274278, 274279, 274280, 274389, 274390, 274391, 274392, 274395, 274400 }) do
        quest[id] = true
    end
    local hyjal, sold, given = 0, 0, 0
    for _, r in ipairs(ns.Data.rep[2765]) do
        if quest[r[1]] then
            given = given + 1
            eq(r[2], 5, "a quest reward asks for the quest's standing: " .. r[1])
            eq(r[5], 264797, "and names who gives the quest: " .. r[1])
            assert((r[11] or 0) > 0, "and the quest: " .. r[1])
        elseif r[5] == 264797 then
            hyjal = hyjal + 1
            if r[2] == 4 then sold = sold + 1 end
        end
    end
    assert(hyjal >= 56, "the 56 tier patterns of Method's guide are the Guardians': " .. hyjal)
    eq(sold, hyjal, "each at Neutral")
    eq(given, 11, "the rewards of Aisarra's quests")
    local giver = ns.Spot(ns.Entry(274277).npc)
    assert(giver and giver.who:find("Aisarra"), "a flask recipe from a quest leads to its giver")
    for _, rows in pairs(ns.Data.rep) do
        for _, r in ipairs(rows) do
            local n = ns.Data.npc[r[5]]
            assert(r[5] == 0 or (n and n[1] ~= ""), "a place with a name for " .. r[1])
        end
    end
    for fid, rows in pairs(ns.Data.rep) do
        for _, r in ipairs(rows) do
            assert(not (r[6] == "r" and r[2] == 0), "no pattern without a standing: " .. fid .. " " .. r[1])
        end
    end
    eq(ns.RepState(ns.Entry(273968)) ~= "sold", true, "a Neutral pattern is not just sold")
    eq(ns.Entry(273968) and ns.Entry(273968).faction, 2765, "a pattern finds its faction")
    eq(by[2827].level, 45, "Powderfuse is worked on in Riverglades")
    eq(by[729].level, 60, "a battleground's faction is for the top level")
    assert(by[576].icon:find("timbermaw"), "Timbermaw Hold shows a furbolg")
    assert(by[21].icon:lower():find("goblin"), "Booty Bay a goblin")
    assert(by[76].icon:find("Symbol_Orc"), "Orgrimmar its crest")
    -- the menu: a picture in every row, as wide as the list, with a veil over the window
    ns.Toggle()
    ns.ShowPage(2)
    local _, _, _, drops = ns.Parts()
    local items = drops[1].items()
    local rows = 0
    for _, it in ipairs(items) do
        if not it.head then
            rows = rows + 1
            assert(it.icon, "a picture in the row of " .. tostring(it.text))
        end
    end
    assert(rows > 15, "the factions of the side")
    local S = ns.Skin
    local m = ns.OpenMenu(drops[1], items)
    eq(rawget(m, "_width"), ns.PageW(), "the menu is as wide as the list under it")
    assert(m.veil:IsShown(), "the window behind it is veiled")
    ns.CloseMenu()
    -- the button shows the chosen faction's picture
    ns.PickFaction(576)
    eq(drops[1].tip2 ~= nil, true, "the button names the faction")
end)

test("what a craft costs: vendor supplies at the vendor's price, the rest at the auction's", function()
    Fake({ faction = "Alliance", profs = { [TAILORING] = 300 } })
    local ns = Load()
    local r = find(ns.lineRows[TAILORING], function(x)
        local vend, other = false, false
        for _, m in ipairs(x.reagents) do
            if ns.Data.vend[m[1]] then vend = true else other = true end
        end
        return vend and other and x.item > 0 and x.kind == "trainer"
    end)
    assert(r, "a trainer recipe with a vendor supply and another reagent")
    -- no price addon: nothing about prices
    eq(ns.HasPrices(), false, "no price addon")
    eq(ns.CraftCost(r), nil, "no sum")
    eq(ns.AuctionOf(r), nil, "no auction price")
    eq(ns.ReagentPriceText(r.reagents[1][1]), nil, "no reagent price")
    ns.Toggle()
    ns.PickLine(TAILORING)
    local _, P = ns.Parts()
    ns.ClickRow(P, find(P.views, function(v) return v.recipe == r end), "LeftButton")
    local insp = select(6, ns.Parts())
    eq(rawget(insp.mats.sum, "_text"), "", "the panel shows no sum")
    eq(find(ns.InspectFacts(insp.shown), function(f) return f.label == ns.L.F_AUCTION end), nil, "and no auction row")

    local spell, prices, sell, want, plain = r.spell, {}, {}, 0, nil
    for i, m in ipairs(r.reagents) do
        if ns.Data.vend[m[1]] then
            sell[m[1]], prices[m[1]] = 25, 99999
            want = want + 100 * m[2]
        else
            prices[m[1]] = 300 + i
            want = want + (300 + i) * m[2]
            plain = plain or m[1]
        end
    end
    prices[r.item] = 5000
    prices[r.ref] = 777     -- a trainer's price is no item: it must not be read as a pattern
    Fake({ faction = "Alliance", profs = { [TAILORING] = 300 }, prices = prices, sell = sell })
    ns = Load()
    r = ns.bySpell[spell]
    eq(ns.HasPrices(), true, "a price addon")
    local c = ns.CraftCost(r)
    eq(c.total, want, "the sum of the reagents")
    eq(c.missing, 0, "every reagent has a price")
    for _, row in ipairs(c.rows) do
        if ns.Data.vend[row.id] then
            eq(row.how, "vendor", "a trade supply comes from the vendor")
            eq(row.unit, 100, "at four times what he pays, not at the auction's price")
        else
            eq(row.how, "auction", "the rest from the auction")
        end
    end
    local text = ns.CraftCostText(c)
    assert(text and not text:find("~", 1, true), "a price carries no ~")
    local ah = ns.AuctionOf(r)
    eq(ah.item, 5000, "what the made item costs at the auction")
    eq(ah.recipe, nil, "a trainer's recipe has no pattern there")
    -- the panel: the sum beside the reagents' title, the auction as a fact
    ns.Toggle()
    ns.PickLine(TAILORING)
    _, P = ns.Parts()
    ns.ClickRow(P, find(P.views, function(v) return v.recipe == r end), "LeftButton")
    insp = select(6, ns.Parts())
    eq(rawget(insp.mats.sum, "_text"), text, "the sum shows in the panel")
    eq(insp.mats.head.tip, ns.L.COST_SUM, "with what it is on the mouse")
    assert(find(ns.InspectFacts(insp.shown), function(f) return f.label == ns.L.F_AUCTION end), "the auction row")
    assert(#ns.InspectFacts(insp.shown) <= #insp.rows, "every fact has a row")
    -- a reagent nobody has a price for is left out and said so; a price addon that breaks is the same
    for _, bad in ipairs({ false, "error" }) do
        W.prices[plain] = bad or nil
        c = ns.CraftCost(r)
        eq(c.missing, 1, "one reagent without a price")
        assert(c.total < want, "left out of the sum")
        assert(ns.CraftCostText(c) == ns.L.COST_FROM:format(select(2, ns.CraftCostText(c))), "the sum says from")
        eq(ns.ReagentPriceText(plain), ns.L.NO_PRICE, "and its row says so")
    end
    -- a vendor supply the client has not loaded yet falls back to the auction
    for id in pairs(sell) do W.sell[id] = nil end
    for _, row in ipairs(ns.CraftCost(r).rows) do
        if ns.Data.vend[row.id] then eq(row.how, "auction", "no vendor price yet") end
    end
end)

test("the auction's price of a pattern: for its recipe, and for the pattern a faction sells", function()
    Fake({ faction = "Alliance", profs = { [TAILORING] = 300 }, rep = { [CAMP_A] = { 5, 4000 } } })
    local ns = Load()
    local e, r = campRecipe(ns, CAMP_A, 5)
    local prices = { [e.item] = 4200 }
    if r.item > 0 then prices[r.item] = 9000 end
    local espell = r.spell
    Fake({ faction = "Alliance", profs = { [TAILORING] = 300 }, rep = { [CAMP_A] = { 5, 4000 } }, prices = prices })
    ns = Load()
    e, r = nil, ns.bySpell[espell]
    for _, x in ipairs(ns.repRows[CAMP_A]) do if x.spell == espell then e = x end end
    eq(ns.AuctionOf(r).recipe, 4200, "the recipe's row knows its pattern's price")
    eq(ns.AuctionOf(e).recipe, 4200, "and so does the pattern's row at its faction")
    if r.item > 0 then eq(ns.AuctionOf(e).item, 9000, "with what its recipe makes") end
    local text = ns.AuctionText(ns.AuctionOf(e))
    assert(text:find(ns.L.AH_RECIPE:gsub("%%s", ""), 1, true), "named as the recipe: " .. text)
    -- an item the auction does not have gives no row at all
    local other = find(ns.repRows[CAMP_A], function(x) return x.spell == 0 end)
    eq(ns.AuctionOf(other), nil, "nothing for what is not sold there")
end)

-- World drops -------------------------------------------------------------------------------------

local FLURRY = 871   -- Flurry Axe: an epic one-handed axe for level 42

test("world drops, the data: rare and epic gear, each with a slot, a type, its levels and a name", function()
    Fake({})
    local ns = Load()
    local D = ns.Data
    assert(#D.world >= 200, "world drops: " .. #D.world)
    local rare, epic, last = 0, 0, 99
    for _, raw in ipairs(D.world) do
        local d = ns.Drop(raw[1])
        assert(d and d.world, "a drop of " .. raw[1])
        assert(d.quality == 3 or d.quality == 4, "quality of " .. d.item)
        if d.quality == 3 then rare = rare + 1 else epic = epic + 1 end
        assert(d.slot and ns.SLOT_ICON[d.slot], "slot of " .. d.item)
        assert(d.class == 2 or d.class == 4, "a weapon or armour: " .. d.item)
        assert(ns.TYPE_ICON[d.type], "a picture for the type " .. d.type .. " of " .. d.item)
        assert(find(ns.TYPE_ORDER, function(t) return t == d.type end), "the type's place in the order: " .. d.type)
        assert(d.level >= 1 and d.level <= ns.MAX_LEVEL, "level of " .. d.item)
        assert(d.ilvl >= d.level, "item level of " .. d.item)
        assert(D.names[d.item], "the English name of " .. d.item)
        assert(d.level <= last, "the highest level first")
        last = d.level
        eq(ns.repAll[d.item], nil, "no faction sells a world drop: " .. d.item)
    end
    assert(rare > 100 and epic >= 45, "both qualities: " .. rare .. ", " .. epic)
    -- the data's own note "(does not currently load)" is about its item cache, not about the game:
    -- such an item stays in the list, and only the note is cut from its name
    for id, name in pairs(D.names) do
        assert(not name:lower():find("not currently load", 1, true), "the data's note in a name: " .. id)
    end
    for _, id in ipairs({ 1728, 2244, 2291, 647, 14551, 1168, 3475, 1443 }) do
        local d = ns.Drop(id)
        assert(d and d.quality == 4, "a classic world epic is listed: " .. id)
    end
    local t = ns.Drop(FLURRY)
    eq(t.quality, 4, "the Flurry Axe is epic")
    eq(t.slot, "weapon")
    eq(t.type, 200, "a one-handed axe")
    eq(t.level, 42)
    local teebu = ns.Drop(1728)
    eq(D.names[1728], "Teebu's Blazing Longsword", "the name without the data's note")
    eq(teebu.quality, 4, "Teebu's Blazing Longsword is epic")
    eq(teebu.slot, "weapon")
    eq(teebu.type, 207, "a one-handed sword")
    eq(teebu.level, 60)
    eq(ns.Drop(2589), nil, "linen cloth is no world drop")
    eq(ns.TypeName(200), "Type2_0", "the game's own name of a type")
    eq(ns.ClassName(4), "Class4")
    C_Item.GetItemSubClassInfo = nil
    eq(ns.TypeName(207), ns.L.KIND_GEAR, "a client without the call: our word")
    eq(ns.QualityName(4), ns.L.Q_EPIC, "our word for a quality")
    ITEM_QUALITY4_DESC = "Epic!"
    eq(ns.QualityName(4), "Epic!", "the game's own first")
    ITEM_QUALITY4_DESC = nil
end)

test("world drops, the filters: slot, type, quality and search, each with the counts of the others", function()
    Fake({ faction = "Alliance", level = 40, items = { [FLURRY] = 1 } })
    local ns = Load()
    local all, slots, types, total = ns.Drops()
    eq(#all, #ns.Data.world, "everything")
    eq(total, #all)
    local n = 0
    for _, c in pairs(slots) do n = n + c end
    eq(n, #all, "the slots add up")
    n = 0
    for _, c in pairs(types) do n = n + c end
    eq(n, #all, "the types add up")
    local chest, slots2, types2, total2 = ns.Drops({ slot = "chest" })
    eq(#chest, slots.chest, "one slot")
    eq(total2, #all, "the slot counts stand before the slot filter")
    eq(slots2.weapon, slots.weapon)
    for _, d in ipairs(chest) do eq(d.slot, "chest") end
    assert(types2[401] and types2[404] and not types2[207], "the types of that slot only")
    local cloth, slots3 = ns.Drops({ slot = "chest", type = 401 })
    eq(#cloth, types2[401], "one type of the slot")
    eq(slots3.weapon, nil, "no weapon is cloth")
    assert(slots3.legs, "the other slots of that type keep their counts")
    local epic = ns.Drops({ quality = 4 })
    for _, d in ipairs(epic) do eq(d.quality, 4) end
    local rare = ns.Drops({ quality = 3 })
    eq(#epic + #rare, #all, "two qualities")
    local found = ns.Drops({ find = "ITEM" .. FLURRY })
    eq(#found, 1, "a search by name, in any case")
    eq(found[1].item, FLURRY)
    eq(found[1].state, "have", "in the bags")
    eq(ns.DropState(chest[1]), "hunt", "not in the bags")
    local list = ns.DropTypes(types)
    eq(list[1].type, 401, "armour first")
    assert(list[#list].type > 200 and list[#list].type < 300, "weapons last")
    eq(ns.DropTypes({ [299] = 2 })[1].type, 299, "a type the table lacks still shows")
end)

test("world drops, the blocks: by slot, a slot by type, a type or a slot of one type by level", function()
    Fake({ faction = "Alliance", items = { [FLURRY] = 1 } })
    local ns = Load()
    eq(ns.DropMode(nil, nil, ""), "slot")
    eq(ns.DropMode(nil, 401, ""), "slot", "a type over every slot")
    eq(ns.DropMode("chest", nil, "sword", ns.Drops({ slot = "chest" })), "slot", "a search")
    local chest = ns.Drops({ slot = "chest" })
    eq(ns.DropMode("chest", nil, "", chest), "type")
    eq(ns.DropMode("chest", 401, "", chest), "level")
    local necks = ns.Drops({ slot = "neck" })
    eq(ns.DropMode("neck", nil, "", necks), "level", "every neck is of one type")
    eq(ns.BandOf(60), 51)
    eq(ns.BandOf(41), 41)
    eq(ns.BandOf(15), 1)
    local all = ns.Drops()
    local blocks = ns.DropBlocks(all, "slot")
    local n, at, have = 0, 0, 0
    local place = {}
    for i, key in ipairs(ns.Data.slots) do place[key] = i end
    for _, b in ipairs(blocks) do
        n = n + #b.rows
        have = have + b.have
        assert(place[b.key] > at, "the slots in window order")
        at = place[b.key]
        for _, d in ipairs(b.rows) do eq(d.slot, b.key) end
    end
    eq(n, #all, "every row in one block")
    eq(have, 1, "what the character has is counted")
    blocks = ns.DropBlocks(chest, "type")
    eq(blocks[1].key, 401, "cloth first")
    for _, b in ipairs(blocks) do
        for _, d in ipairs(b.rows) do eq(d.type, b.key) end
    end
    blocks = ns.DropBlocks(necks, "level")
    eq(blocks[1].from, 51, "the highest band first")
    eq(blocks[1].to, 60)
    n = 0
    for _, b in ipairs(blocks) do
        n = n + #b.rows
        for _, d in ipairs(b.rows) do assert(d.level >= b.from and d.level <= b.to, "in its band") end
    end
    eq(n, #necks)
end)

test("world drops, the page: chips of slots, lists of types and qualities, a row's level and price", function()
    Fake({ faction = "Alliance", level = 40 })
    local ns = Load()
    ns.ShowPage("world")
    local _, P, tabs, drops = ns.Parts()
    eq(tabs.selected, ns.PAGES.world, "the third tab")
    eq(#P.views, #ns.Data.world, "every world drop")
    eq(P.priceW, nil, "no price column without a price addon")
    assert(P.chipsOn and #P.chips.items > 10, "the slots as chips")
    eq(P.chips.items[1].count, #ns.Data.world, "All with the whole count")
    assert(P.list.shown < 130, "frames only for what is in sight")
    local texts = {}
    for _, e in ipairs(P.legend.entries) do if e.text then texts[e.text] = true end end
    assert(texts[ns.L.LEG_LEVEL] and texts[ns.L.S_HAVE], "the legend names the level and the tick")
    assert(not texts[ns.L.LEG_AUCTION], "and no price")
    -- a row: its level, red while the character is below it
    local cell = P.list.cells[1]
    local v = cell.view
    assert(v.entry.world, "a world drop")
    eq(v.num, tostring(v.entry.level), "the level it asks for")
    eq(v.numBad, v.entry.level > 40, "red above the character's level")
    assert(v.label:find(ns.Skin.QualityHex(v.entry.quality), 1, true), "in its quality's colour")
    -- the types: all, then armour and weapons under the game's words
    local items = drops[1].items()
    assert(items[1].on and items[1].text == ns.L.TYPE_ALL, "all types")
    eq(items[2].head, "Class4", "armour")
    assert(find(items, function(it) return it.head == "Class2" end), "weapons")
    find(items, function(it) return it.text == "Type4_4" end).pick()
    eq(P.type, 404, "plate")
    for _, x in ipairs(P.views) do eq(x.entry.type, 404) end
    assert(not find(P.chips.items, function(c) return c.key == "weapon" end), "no chip for a slot without plate")
    find(P.chips.items, function(c) return c.key == "chest" end).pick()
    eq(P.slot, "chest")
    assert(P.blocks[1].title:find("%d"), "one slot of one type: by level, " .. P.blocks[1].title)
    -- a slot with nothing of the next type goes back to every slot
    ns.PickDropType(207)
    eq(P.slot, nil, "no sword is a chest")
    assert(#P.views > 5, "the swords")
    ns.PickDropType(nil)
    -- the qualities
    items = drops[2].items()
    eq(#items, 3, "both, rare, epic")
    items[3].pick()
    eq(P.quality, 4)
    for _, x in ipairs(P.views) do eq(x.entry.quality, 4) end
    items = drops[2].items()
    items[1].pick()
    eq(P.quality, nil)
    -- one slot: blocks by type
    ns.PickDropSlot("chest")
    eq(P.blocks[1].title, "Type4_1", "cloth first")
    assert(not P.showProf, "the head names the type, no picture in the row")
    ns.PickDropSlot(nil)
    assert(P.showProf, "every slot: the type's picture in the row")
    -- a search
    ns.SetFind("item" .. FLURRY)
    eq(#P.views, 1, "found by name")
    ns.SetFind("")
    -- a click opens the panel: no place on the map, its type and slot, the level
    local row = find(P.views, function(x) return x.entry.item == FLURRY end)
    ns.ClickRow(P, row, "LeftButton")
    local insp = select(6, ns.Parts())
    eq(insp.shown.entry.item, FLURRY, "the panel shows it")
    eq(rawget(insp, "spot"), nil, "nowhere to lead to")
    eq(insp.map.tip, ns.L.NO_PLACE)
    local facts = ns.InspectFacts(insp.shown)
    assert(find(facts, function(f) return f.label == ns.L.F_SOURCE and f.value == ns.L.SRC_WORLD end), "its source")
    assert(find(facts, function(f) return f.label == ns.L.F_ILVL end), "its item level")
    assert(find(facts, function(f) return f.label == ns.L.F_LEVEL end), "the level it asks for")
    eq(find(facts, function(f) return f.label == ns.L.F_AUCTION end), nil, "no auction row without prices")
    assert(rawget(insp.sub, "_text"):find("Type2_0", 1, true), "the type under the name")
    local tip = ns.FactsOf(insp.shown)
    assert(find(tip, function(f) return f[1] == ns.L.F_TYPE and f[2] == "Type2_0" end), "the tooltip's facts")
    ns.ClickRow(P, row, "LeftButton")
    -- the other pages keep their own lists
    ns.ShowPage("prof")
    eq(#drops[2].items(), #ns.FILTERS + 10 + #ns.SOURCES, "the state filter is back, with the page's own filters")
    ns.ShowPage("world")
    eq(#drops[2].items(), 3, "and the quality here")
end)

test("tier 0: its belts, bracers and gloves are world drops with a mark, a filter, the set and where they drop", function()
    Fake({ faction = "Alliance", level = 60 })
    local ns = Load()
    local D = ns.Data
    -- the data: nine sets, three pieces each, every one in a slot it binds when equipped in
    eq(#D.t0.sets, 9, "nine sets")
    local pieces, bySet = 0, {}
    for _, raw in ipairs(D.world) do
        if raw[8] then
            pieces = pieces + 1
            bySet[raw[8]] = (bySet[raw[8]] or 0) + 1
            local slot = D.slots[raw[3]]
            assert(slot == "wrist" or slot == "hands" or slot == "waist", "a belt, bracers or gloves: " .. slot)
            assert(D.names[raw[1]], "a name")
            assert(D.t0.drops[raw[1]], "where it drops: " .. raw[1])
        end
    end
    assert(pieces >= 24, "the pieces: " .. pieces)
    for i = 1, 9 do assert((bySet[i] or 0) >= 2, "each set has pieces") end
    -- a piece: its set, its class and where it drops, a boss first
    local valor = ns.Drop(16737)       -- Gauntlets of Valor
    local t0 = ns.T0(valor)
    eq(t0.name, "Battlegear of Valor")
    eq(t0.class, 1, "the warrior's")
    local where = ns.T0Where(valor)
    assert(where[1]:find("Ramstein", 1, true), "the boss: " .. where[1])
    local belt = ns.Drop(16736)        -- Belt of Valor: ordinary enemies
    assert(ns.T0Where(belt)[1]:find(ns.L.SRC_TRASH:format(""):sub(1, 5), 1, true), "the dungeon's trash")
    eq(ns.T0(ns.Drop(FLURRY)), nil, "an ordinary world drop has no set")
    -- the filter: only the pieces, with the slots counting only them
    local rows, slots, _, total, n = ns.Drops({})
    eq(n, pieces, "the chip's count")
    rows, slots, _, total = ns.Drops({ t0 = true })
    eq(#rows, pieces, "only the pieces")
    eq(total, pieces)
    for _, d in ipairs(rows) do assert(d.set, "a piece") end
    eq((slots.wrist or 0) + (slots.hands or 0) + (slots.waist or 0), pieces, "three slots")
    rows = ns.Drops({ t0 = true, slot = "waist" })
    for _, d in ipairs(rows) do eq(d.slot, "waist") end
    -- the page: the mark after the name, the chip at the right, the legend
    ns.ShowPage("world")
    local _, P = ns.Parts()
    local chip = find(P.chips.items, function(c) return c.key == "t0" end)
    assert(chip and chip.right and chip.count == pieces, "the tier 0 chip")
    chip.pick()
    eq(P.t0, true)
    eq(#P.views, pieces, "only the pieces on the page")
    for _, v in ipairs(P.views) do assert(v.entry.set, "a piece") end
    local texts = {}
    for _, e in ipairs(P.legend.entries) do if e.text then texts[e.text] = true end end
    assert(texts[ns.L.LEG_T0], "the legend names the mark")
    ns.PickDropSlot("hands")
    eq(P.slot, "hands")
    for _, v in ipairs(P.views) do eq(v.entry.slot, "hands") end
    local row = find(P.views, function(x) return x.entry.item == 16737 end)
    assert(row, "the gauntlets")
    local cell = find(P.list.cells, function(c) return c.view == row end)
    assert(cell and cell.view.label:find("T0", 1, true), "the mark after the name")
    -- the panel and the tooltip: the set and where it drops
    ns.ClickRow(P, row, "LeftButton")
    local insp = select(6, ns.Parts())
    local facts = ns.InspectFacts(insp.shown)
    assert(find(facts, function(f) return f.label == ns.L.F_SOURCE and f.value:find("Ramstein", 1, true) end),
           "the source is the boss")
    assert(find(facts, function(f) return f.label == ns.L.F_SET and f.value:find("Battlegear of Valor", 1, true) end),
           "the set")
    local tip = ns.FactsOf(insp.shown)
    assert(find(tip, function(f) return f[1] == ns.L.F_SET end), "the set in the tooltip")
    assert(find(tip, function(f) return f[1] == ns.L.F_DROPS end), "where it drops in the tooltip")
    -- the chip again: every item, the slot kept
    find(P.chips.items, function(c) return c.key == "t0" end).pick()
    eq(P.t0, nil)
    assert(find(P.views, function(x) return not x.entry.set end), "every glove again")
end)

test("world drops: what the character has, a wish, and the auction's price", function()
    local prices = { [FLURRY] = 2500000 }
    Fake({ faction = "Alliance", prices = prices, hub = true })
    local ns = Load()
    local d = ns.Drop(FLURRY)
    eq(ns.WishKey(d), "i" .. FLURRY, "a wish by its item")
    ns.SetWish(d, true)
    local list, counts, total = ns.Wishes()
    eq(total, 1)
    eq(counts.hunt, 1, "a drop is to find")
    local w = find(list, function(x) return x.entry == d end)
    eq(ns.WishNote(w), ns.L.SRC_WORLD, "the wish says where it comes from")
    assert(ns.Summary(), "the hub's line counts it")
    eq(ns.AuctionOf(d).item, 2500000, "what the auction asks")
    ns.ShowPage("world")
    local _, P = ns.Parts()
    assert(P.priceW, "a price column with a price addon")
    local v = find(P.views, function(x) return x.entry.item == FLURRY end)
    assert(v.price and v.price:find("250", 1, true), "its price in the row: " .. tostring(v.price))
    local other = find(P.views, function(x) return x.entry.item ~= FLURRY end)
    eq(other.price, nil, "nothing for an item nobody sells")
    local texts = {}
    for _, e in ipairs(P.legend.entries) do if e.text then texts[e.text] = true end end
    assert(texts[ns.L.LEG_AUCTION], "the legend names the price")
    ns.ClickRow(P, v, "LeftButton")
    local insp = select(6, ns.Parts())
    assert(find(ns.InspectFacts(insp.shown), function(f) return f.label == ns.L.F_AUCTION end), "the auction row")
    ns.ClickRow(P, v, "RightButton")
    assert(not ns.Wished(d), "a right-click takes the wish away")
    ns.ClickRow(P, v, "RightButton")
    -- the wish list shows it, and once it is in the bags it is got
    ns.ShowPage("wish")
    local Wp = select(7, ns.Parts())
    eq(#Wp.views, 1, "on the wish list")
    eq(Wp.views[1].wishNote, ns.L.SRC_WORLD)
    W.items[FLURRY] = 1
    W.Fire("BAG_UPDATE_DELAYED")
    eq(select(3, ns.Wishes()), 0, "in the bags now: off the wish list")
    eq(ns.DropState(d), "have")
    ns.ShowPage("world")
    local _, P2 = ns.Parts()
    v = find(P2.views, function(x) return x.entry.item == FLURRY end)
    eq(v.state, "have")
    eq(ns.MarkOf(v.state), "check", "a tick")
    local head = find(P2.blocks, function(b) return find(b.views, function(x) return x == v end) end)
    eq(head.right, "1", "its block counts what the character has")
end)

test("world drops cost nothing before their page shows, and their names are asked for a few at a time", function()
    Fake({ faction = "Alliance", hub = true, cdb = { want = { ["i" .. FLURRY] = 1 } } })
    local n = countCalls()
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    assert(W.registered.summary(), "the hub's line of a wished drop")
    assert(n.item <= 3, "only the wished item is read: " .. n.item)
    eq(rawget(ns.dropOf, FLURRY) ~= nil, true, "its drop is made")
    local made = 0
    for _ in pairs(ns.dropOf) do made = made + 1 end
    eq(made, 1, "and no other")
    eq(#W.timers, 0, "no timer waits")
    -- a client that has none of the items yet
    Fake({ faction = "Alliance" })
    ns = Load()
    local has = {}
    C_Item.GetItemNameByID = function(id) return has[id] end
    ns.Toggle()
    eq(#W.asked, 0, "the first page asks for no world drop")
    ns.ShowPage("world")
    local _, P = ns.Parts()
    local first = #W.asked
    assert(first > 0 and first <= P.list.shown + ns.ASK_STEP, "the rows in sight and one slice: " .. first)
    assert(first < #ns.Data.world, "not the whole list at once")
    local v = P.list.cells[1].view
    eq(v.full, ns.Data.names[v.entry.item], "the data's English name meanwhile")
    eq(#ns.Drops({ find = ns.Data.names[FLURRY] }), 1, "and a search finds it by that name")
    local rounds = 0
    while #W.timers > 0 and rounds < 100 do
        W.now = W.now + 1
        W.RunTimers()
        rounds = rounds + 1
    end
    assert(rounds > 3 and rounds < 100, "in slices: " .. rounds)
    local asked = {}
    for _, id in ipairs(W.asked) do asked[id] = true end
    for _, raw in ipairs(ns.Data.world) do assert(asked[raw[1]], "asked for " .. raw[1]) end
    -- the client's name once it came: the row and the search take it
    has[FLURRY] = "Топор шквала"
    W.Fire("GET_ITEM_INFO_RECEIVED", FLURRY, true)
    W.now = W.now + 1
    W.RunTimers()
    eq(#ns.Drops({ find = "шквала" }), 1, "found by the client's name")
    -- a closed window stops the asking
    Fake({ faction = "Alliance" })
    ns = Load()
    C_Item.GetItemNameByID = function() return nil end
    ns.ShowPage("world")
    local before = #W.asked
    ns.Toggle()
    W.now = W.now + 1
    W.RunTimers()
    eq(#W.asked, before, "nothing is asked while the window is closed")
    eq(#W.timers, 0, "and no timer goes on")
end)

-- For Reals -----------------------------------------------------------------------------------------
local REAL = 3469
local PIX = 227853
local MAGE_BELT, PRIEST_BELT, ROGUE_BELT, RING, TRINKET, IDOL, CRATE = 272393, 272394, 272395, 272406, 272437, 272427, 272151

test("for Reals, the data: the trader's whole list, each item with its price, slot, classes and a name", function()
    Fake({ faction = "Alliance" })
    local ns = Load()
    local R = ns.Data.real
    eq(R.cur, REAL, "the Tarnished Undermine Real")
    eq(#R.rows, 36, "everything Pix Xizzix sells")
    local seen, bySlot = {}, {}
    for _, raw in ipairs(R.rows) do
        local e = ns.Real(raw[1])
        assert(e and e.real, "an entry for " .. raw[1])
        assert(not seen[e.item], "listed once: " .. e.item)
        seen[e.item] = true
        assert(e.cost > 0 and e.cost % 5 == 0, "a price in Reals: " .. e.item)
        eq(e.cur, REAL)
        eq(e.npc, PIX, "sold by the trader")
        assert(find(ns.Data.slots, function(k) return k == e.slot end), "a slot: " .. tostring(e.slot))
        assert(ns.Data.names[e.item], "an English name: " .. e.item)
        assert(e.spell == 0 and e.line == 0 and e.standing == 0, "the shape of a faction entry")
        for _, c in ipairs(ns.RealClasses(e)) do assert(ns.CLASS_TOKEN[c], "a class the game has: " .. c) end
        bySlot[e.slot] = (bySlot[e.slot] or 0) + 1
    end
    eq(bySlot.waist, 13, "the class belts")
    eq(bySlot.finger, 4)
    eq(bySlot.back, 4)
    eq(bySlot.trinket, 4)
    eq(bySlot.ranged, 10, "idols, totems and librams")
    eq(bySlot.misc, 1, "the supply crate")
    local belt = ns.Real(MAGE_BELT)
    eq(belt.cost, 100)
    eq(belt.quality, 4, "an epic")
    eq(belt.kind, "gear")
    eq(#ns.RealClasses(belt), 3, "the Magician's Cord: mages, priests and warlocks since the hotfix of 2026-12-01")
    assert(ns.RealFits(belt, 8) and ns.RealFits(belt, 5) and ns.RealFits(belt, 9), "a mage, a priest and a warlock wear it")
    assert(not ns.RealFits(belt, 4), "a rogue does not")
    local ring = ns.Real(RING)
    eq(ring.cost, 75)
    eq(#ns.RealClasses(ring), 0, "a ring is for every class")
    assert(ns.RealFits(ring, 5) and ns.RealFits(ring, 9), "also for a class with nothing of its own")
    eq(ns.Real(TRINKET).cost, 125)
    eq(ns.Real(IDOL).cost, 50)
    eq(ns.RealClasses(ns.Real(IDOL))[1], 11, "an idol is a druid's")
    local crate = ns.Real(CRATE)
    eq(crate.cost, 5)
    eq(crate.kind, "other", "no gear")
    eq(ns.Real(871), nil, "a world drop is not sold for Reals")
    -- the trader and his place
    local spot = ns.RealVendor()
    eq(spot.who, "Pix Xizzix")
    eq(spot.map, 1434, "in Stranglethorn Vale")
    assert(spot.x > 0 and spot.y > 0, "with a place on the map")
    eq(ns.Entry(MAGE_BELT), nil, "no faction sells it")
    eq(ns.AuctionOf(belt), nil, "bound when picked up: nothing at the auction")
end)

test("for Reals, the states: has it, another class's, Reals short with how many, enough", function()
    Fake({ faction = "Alliance", class = "PRIEST", currency = { [REAL] = 80 }, items = { [TRINKET] = 1 } })
    local ns = Load()
    eq(ns.MyClass(), 5, "the class from its token")
    eq(ns.Reals().have, 80)
    eq(ns.Reals().cap, nil, "no cap while the game names none")
    eq(ns.Reals().name, "Currency" .. REAL, "the game's name of the currency")
    eq(ns.RealState(ns.Real(RING)), "can", "75 of 80")
    local state, short = ns.RealState(ns.Real(PRIEST_BELT))
    eq(state, "cost")
    eq(short, 20, "20 Reals short of 100")
    eq(ns.RealState(ns.Real(ROGUE_BELT)), "class", "a rogue's belt")
    eq(ns.RealState(ns.Real(TRINKET)), "have", "in the bags")
    eq(ns.RealState(ns.Real(CRATE)), "can")
    -- more Reals came in: the event alone marks it, the amount that moved draws it
    ns.Toggle()
    W.currency[REAL] = 100
    W.Fire("CURRENCY_DISPLAY_UPDATE")
    W.now = W.now + 1
    W.RunTimers()
    eq(ns.Reals().have, 100)
    eq(ns.RealState(ns.Real(PRIEST_BELT)), "can", "enough now")
    eq(ns.RealState(ns.Real(ROGUE_BELT)), "class", "still not a priest's")
    -- the cap only from the game, and the class by its id when the game gives one
    Fake({ faction = "Horde", class = "SHAMAN", classId = 7, currency = { [REAL] = 250 }, caps = { [REAL] = 250 } })
    ns = Load()
    eq(ns.MyClass(), 7)
    eq(ns.Reals().cap, 250, "the game's own cap")
    eq(ns.RealVendor().who, "Pix Xizzix", "the same trader for both sides")
    -- a client that tells nothing about the currency
    Fake({ faction = "Alliance" })
    ns = Load()
    C_CurrencyInfo.GetCurrencyInfo = function() return nil end
    eq(ns.Reals().have, 0)
    eq(ns.Reals().name, ns.L.REAL_NAME, "our own name for it")
    eq(ns.Reals().icon, ns.REAL_ICON)
    eq(ns.RealState(ns.Real(CRATE)), "cost")
end)

test("for Reals, the list: my class by default, every class, one class, the slot, the filter and the search", function()
    Fake({ faction = "Alliance", class = "DRUID", currency = { [REAL] = 60 }, items = { [RING] = 1 } })
    local ns = Load()
    local rows, slots, classes, total = ns.RealList()
    eq(#rows, 20, "a druid's: 3 belts, 4 idols and the 13 for everyone")
    eq(total, 20)
    eq(slots.waist, 3)
    eq(slots.ranged, 4)
    eq(slots.finger, 4)
    eq(classes[0], 13, "for every class")
    eq(classes[11], 7, "a druid's own")
    eq(classes[7], 6, "a shaman's own, counted whatever class shows")
    eq(classes[9], 1, "a warlock's: the Magician's Cord")
    for _, e in ipairs(rows) do assert(ns.RealFits(e, 11), "fits a druid: " .. e.item) end
    -- every class
    rows, slots, classes, total = ns.RealList({ class = 0 })
    eq(#rows, 36)
    eq(slots.waist, 13)
    assert(find(rows, function(e) return e.state == "class" end), "another class's items show with their state")
    -- another class
    rows = ns.RealList({ class = 9 })
    eq(#rows, 14, "a warlock: what everyone can use and the Magician's Cord")
    rows = ns.RealList({ class = 8 })
    eq(#rows, 14)
    assert(find(rows, function(e) return e.item == MAGE_BELT end), "the mage's belt")
    -- a slot: the classes are counted inside it
    rows, slots, classes, total = ns.RealList({ slot = "ranged" })
    eq(#rows, 4, "the idols")
    eq(total, 20, "the total is of every slot")
    eq(classes[0], 0, "no relic is for everyone")
    eq(classes[2], 3, "the librams")
    -- the state filter
    rows = ns.RealList({ filter = "can" })
    for _, e in ipairs(rows) do assert(e.cost <= 60 and e.state == "can", "affordable: " .. e.item) end
    eq(#rows, 5, "the idols and the crate for 60 Reals")
    rows = ns.RealList({ filter = "miss" })
    eq(find(rows, function(e) return e.item == RING end), nil, "what the character has is left out")
    eq(#rows, 19)
    -- the search, in any case
    rows = ns.RealList({ find = "ITEM" .. IDOL })
    eq(#rows, 1)
    eq(rows[1].item, IDOL)
    -- the blocks: slot by slot in window order, with what the character has
    local blocks = ns.RealBlocks((ns.RealList()))
    local keys = {}
    for i, b in ipairs(blocks) do keys[i] = b.key end
    eq(table.concat(keys, " "), "back waist finger trinket ranged misc")
    local rings = find(blocks, function(b) return b.key == "finger" end)
    eq(#rings.rows, 4)
    eq(rings.have, 1, "the ring in the bags")
    eq(rings.cost, 75, "one price for the whole block")
    eq(find(blocks, function(b) return b.key == "ranged" end).can, 4, "four idols the Reals buy")
end)

test("for Reals, the page: the strip on top, the class list, slot chips, prices and marks", function()
    Fake({ faction = "Alliance", class = "MAGE", currency = { [REAL] = 90 }, caps = { [REAL] = 250 },
           items = { [RING] = 1 } })
    local ns = Load()
    ns.ShowPage("real")
    local _, P, tabs, drops = ns.Parts()
    eq(tabs.selected, ns.PAGES.real, "the third tab")
    eq(P.class, "mine", "this character's class first")
    eq(#P.views, 14, "a mage's belt and what everyone can use")
    -- the strip: what the character holds, the cap, the trader and the way to him
    local strip = P.strip
    assert(strip, "the strip is built with the page")
    assert(rawget(strip.have, "_text"):find("90", 1, true), "the Reals held")
    assert(rawget(strip.have, "_text"):find("250", 1, true), "of the game's cap")
    assert(strip.bar:IsShown(), "with a bar")
    eq(rawget(strip.who, "_text"), "Pix Xizzix")
    assert(strip.map:IsEnabled(), "the map button")
    strip.map:GetScript("OnClick")(strip.map)
    eq(#W.pins, 1, "a pin on the trader")
    eq(W.pins[1].uiMapID or W.pins[1].map or W.pins[1][1], 1434)
    assert(strip.tip2:find(ns.L.REAL_HOW, 1, true), "the tooltip says where Reals come from")
    -- the list starts under the strip
    assert(P.top and P.top > 40, "room for the strip")
    assert(P.chipsOn, "the slots as chips")
    eq(P.chips.items[1].count, 14, "All with the whole count")
    assert(find(P.chips.items, function(c) return c.key == "ranged" end) == nil, "no relic for a mage")
    -- a row: its price, the state as a mark
    local belt = find(P.views, function(v) return v.entry.item == MAGE_BELT end)
    eq(belt.num, nil, "no skill or level column")
    assert(tostring(belt.price):find("100", 1, true), "the price in Reals: " .. tostring(belt.price))
    eq(belt.state, "cost")
    eq(ns.MarkOf(belt.state), "ring", "not enough: a ring")
    assert(belt.label:find(ns.Skin.QualityHex(4), 1, true), "an epic in its colour")
    local cloak = find(P.views, function(v) return v.entry.slot == "back" end)
    eq(cloak.state, "can")
    eq(ns.MarkOf(cloak.state), "dot", "enough Reals: a dot")
    local ring = find(P.views, function(v) return v.entry.item == RING end)
    eq(ns.MarkOf(ring.state), "check", "in the bags: a tick")
    local texts = {}
    for _, e in ipairs(P.legend.entries) do if e.text then texts[e.text] = true end end
    assert(texts[ns.L.LEG_REALS] and texts[ns.L.S_BUY] and texts[ns.L.LEG_SHORT] and texts[ns.L.S_HAVE], "the legend")
    assert(not texts[ns.L.S_CLASS], "no padlock while only this class shows")
    -- the words of the states
    eq((ns.StateText("can", cloak.entry)), ns.L.S_BUY)
    assert(ns.StateText("cost", belt.entry):find("10", 1, true), "how many Reals are missing")
    eq((ns.StateText("class", belt.entry)), ns.L.S_CLASS)
    -- the class list: mine, all, then each class with its count
    local items = drops[1].items()
    assert(items[1].on and items[1].text == ns.L.CLASS_MINE:format("Mage"), items[1].text)
    eq(items[2].text, ns.L.CLASS_ALL)
    eq(#items, 2 + #ns.CLASS_IDS, "every class")
    local druid = find(items, function(it) return it.text == "Druid" end)
    eq(druid.right, "20")
    eq(find(items, function(it) return it.text == "Warlock" end).right, "14")
    items[2].pick()
    eq(P.class, 0)
    eq(#P.views, 36, "every class's")
    assert(P.showProf, "a class's picture in the rows while the classes mix")
    local idol = find(P.views, function(v) return v.entry.item == IDOL end)
    eq(idol.state, "class")
    eq(ns.MarkOf(idol.state), "lock", "another class's: a padlock")
    eq(idol.lineIcon, ns.ClassIcon(11), "the druid's picture")
    texts = {}
    for _, e in ipairs(P.legend.entries) do if e.text then texts[e.text] = true end end
    assert(texts[ns.L.S_CLASS], "the legend names the padlock")
    -- a slot, and a class that has nothing in it goes back to every slot
    find(P.chips.items, function(c) return c.key == "ranged" end).pick()
    eq(P.slot, "ranged")
    eq(#P.views, 10)
    eq(P.blocks[1].title, ns.L.SLOT_RELIC, "relics, not a ranged weapon")
    ns.PickRealClass("mine")
    eq(P.slot, nil, "a mage has no relic")
    eq(#P.views, 14)
    -- the state filter and the search work here too
    ns.SetPref("filter", "can")
    for _, v in ipairs(P.views) do eq(v.state, "can") end
    ns.SetPref("filter", "all")
    ns.SetFind("item" .. CRATE)
    eq(#P.views, 1)
    ns.SetFind("")
    -- a click opens the panel: the trader, the price, the class
    ns.PickRealClass(0)
    idol = find(P.views, function(v) return v.entry.item == IDOL end)
    ns.ClickRow(P, idol, "LeftButton")
    local insp = select(6, ns.Parts())
    eq(insp.shown.entry.item, IDOL)
    assert(rawget(insp, "spot"), "the way to the trader")
    local facts = ns.InspectFacts(insp.shown)
    assert(find(facts, function(f) return f.label == ns.L.F_COST and tostring(f.value):find("50", 1, true) end), "the price")
    assert(find(facts, function(f) return f.label == ns.L.F_CLASS and tostring(f.value):find("Druid", 1, true) end), "its class")
    assert(find(facts, function(f) return f.label == ns.L.F_LEVEL end), "the level it asks for")
    local tip = ns.FactsOf(insp.shown)
    assert(find(tip, function(f) return f[1] == ns.L.F_WHO and tostring(f[2]):find("Pix Xizzix", 1, true) end), "the tooltip names the trader")
    ns.ClickRow(P, idol, "LeftButton")
    -- the other pages keep their own lists
    ns.ShowPage("world")
    assert(not select(2, ns.Parts()).strip, "no strip on another page")
    ns.ShowPage("real")
    eq(select(2, ns.Parts()), P)
    eq(drops[1].items()[2].text, ns.L.CLASS_ALL, "and the classes are back here")
end)

test("for Reals: a wish waits for Reals, for another class, and is got once it is in the bags", function()
    Fake({ faction = "Alliance", class = "PRIEST", currency = { [REAL] = 40 }, hub = true })
    local ns = Load()
    local belt, ring, cord = ns.Real(PRIEST_BELT), ns.Real(RING), ns.Real(ROGUE_BELT)
    eq(ns.WishKey(belt), "i" .. PRIEST_BELT, "a wish by its item")
    ns.SetWish(belt, true)
    ns.SetWish(cord, true)
    local list, counts, total = ns.Wishes()
    eq(total, 2)
    eq(counts.grow, 1, "the priest's belt waits for Reals")
    eq(counts.hunt, 1, "the rogue's belt is not for this character")
    local w = find(list, function(x) return x.entry == belt end)
    eq(w.state, "cost")
    assert(tostring(ns.WishNote(w)):find("60", 1, true), "the wish says how many Reals are missing: " .. tostring(ns.WishNote(w)))
    w = find(list, function(x) return x.entry == cord end)
    eq(ns.WishNote(w), "Rogue", "and whose the other one is")
    -- enough Reals: it can be taken now, and the hub's line counts it
    W.currency[REAL] = 120
    ns.Invalidate("currency")
    eq(select(2, ns.Wishes()).can, 1)
    assert(ns.Summary(), "the hub's line")
    -- a right-click on the page puts a wish and takes it away
    ns.ShowPage("real")
    local _, P = ns.Parts()
    local v = find(P.views, function(x) return x.entry.item == RING end)
    ns.ClickRow(P, v, "RightButton")
    assert(ns.Wished(ring), "wished by a right-click")
    ns.ClickRow(P, v, "RightButton")
    assert(not ns.Wished(ring), "and taken away by the next")
    -- on the wish list, and got once it is in the bags
    ns.ShowPage("wish")
    local Wp = select(7, ns.Parts())
    eq(#Wp.views, 2)
    W.items[PRIEST_BELT] = 1
    W.Fire("BAG_UPDATE_DELAYED")
    eq(select(3, ns.Wishes()), 1, "bought: off the wish list")
    eq(ns.RealState(belt), "have")
end)

test("for Reals cost nothing before their page shows", function()
    Fake({ faction = "Alliance", hub = true })
    local asked = 0
    local info = C_CurrencyInfo.GetCurrencyInfo
    C_CurrencyInfo.GetCurrencyInfo = function(id)
        if id == REAL then asked = asked + 1 end
        return info(id)
    end
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    local made = 0
    for _ in pairs(ns.realOf) do made = made + 1 end
    eq(made, 0, "no entry is made at login")
    eq(asked, 0, "the Reals are not read")
    ns.Toggle()
    eq(select(2, ns.Parts()).strip, nil, "the first page has no strip")
    made = 0
    for _ in pairs(ns.realOf) do made = made + 1 end
    eq(made, 0, "nor while another page shows")
    ns.ShowPage("real")
    assert(select(2, ns.Parts()).strip, "built when the page first shows")
    -- a closed window draws nothing when Reals come in
    ns.Toggle()
    local before = #W.timers
    W.currency[REAL] = 5
    W.Fire("CURRENCY_DISPLAY_UPDATE")
    eq(#W.timers, before, "no redraw waits while the window is closed")
end)

-- The Darkmoon Faire ----------------------------------------------------------------------------

local TICKET, FAIRE = 515, 909
local BLUE_DRAGON, BEASTS = 19288, 19228
local BEAST_CARDS = { 19227, 19230, 19231, 19232, 19233, 19234, 19235, 19236 }
local AMULET, ORB, FLOWER = 19426, 19491, 19295
local STONES, EMBOSSED = 5134, 2309 -- Small Furry Paws x5 and Embossed Leather Boots x3, tier 1

test("the Darkmoon Faire, the data: four deck trinkets with their cards, the ticket goods, the turn-ins by tier", function()
    Fake({})
    local ns = Load()
    local F = ns.Data.fair
    eq(F.cur, TICKET) eq(F.faction, FAIRE)
    eq(#F.tiers, 5, "five tiers of turn-ins")
    local parts, decks = {}, {}
    for _, row in ipairs(F.rows) do
        local e = ns.Fair(row[1])
        assert(e and e.fair, "an entry for " .. row[1])
        parts[e.part] = (parts[e.part] or 0) + 1
        assert(ns.Data.names[e.item], "a name for " .. e.item)
        assert(ns.Data.npc[e.npcs[1]] and ns.Data.npc[e.npcs[2]], "its trader at both sites: " .. e.item)
        if e.part == "deck" then
            decks[e.item] = true
            eq(#e.cards, 8, "eight cards a deck")
            eq(e.quality, 4) eq(e.slot, "trinket")
            assert(ns.Data.names[e.deck], "the deck's name")
        elseif e.part == "ticket" then
            assert(e.cost > 0, "a price in tickets") eq(e.cur, TICKET)
        elseif e.part == "turnin" then
            assert(e.n > 0 and e.give > 0 and e.tier >= 1 and e.tier <= 5, "what a turn-in takes and gives")
            eq(e.cap, F.tiers[e.tier], "a tier closes at its reputation")
        end
    end
    eq(parts.deck, 4)
    assert(decks[19287] and decks[19288] and decks[19289] and decks[19290], "Heroism, Blue Dragon, Maelstrom, Twisting Nether")
    assert(parts.ticket >= 10 and parts.gold >= 20 and parts.turnin >= 20, "every part has its goods")
    eq(ns.Fair(AMULET).cost, 1200) eq(ns.Fair(ORB).cost, 1200) eq(ns.Fair(FLOWER).cost, 5)
    eq(ns.Fair(AMULET).slot, "neck") eq(ns.Fair(ORB).slot, "neck", "the Orb is a neck piece")
    -- more tickets for a higher tier
    local give = {}
    for _, row in ipairs(F.rows) do
        local e = ns.Fair(row[1])
        if e.tier then give[e.tier] = e.give end
    end
    for i = 2, 5 do assert(give[i] > give[i - 1], "tier " .. i .. " gives more") end
    eq(ns.PAGES.fair, ns.PAGES.faire, "both words open the page")
end)

test("the Darkmoon Faire, the states: tickets, cards, a tier closed by reputation, a level, what is in the bags", function()
    local items = { [STONES] = 5, [EMBOSSED] = 1, [FLOWER] = 1 }
    for i = 1, 3 do items[BEAST_CARDS[i]] = 1 end
    Fake({ currency = { [TICKET] = 100 }, items = items, rep = { [FAIRE] = { 4, 600 } }, level = 25 })
    local ns = Load()
    eq(ns.FairTickets().have, 100)
    local rep = ns.FairRep()
    eq(rep.earned, 600) eq(rep.tier, 2, "tier 1 closed at 500, tier 2 is the first open")
    local st, n = ns.FairState(ns.Fair(AMULET))
    eq(st, "cost") eq(n, 1100, "the tickets missing")
    eq((ns.FairState(ns.Fair(19291))), "can", "50 tickets are there")
    eq((ns.FairState(ns.Fair(FLOWER))), "have")
    st, n = ns.FairState(ns.Fair(BLUE_DRAGON))
    eq(st, "hunt") eq(n, 3, "three of eight cards")
    eq((ns.FairState(ns.Fair(STONES))), "closed", "tier 1 is passed, also with the things in the bags")
    st, n = ns.FairState(ns.Fair(2314))
    eq(st, "hunt") eq(n, 0)
    st, n = ns.FairState(ns.Fair(7945))
    eq(st, "low") eq(n, 30, "tier 4 asks for level 30")
    eq((ns.FairState(ns.Fair(19221))), "can", "a thing for gold is just sold")
    -- words and marks
    assert(ns.StateText("cost", ns.Fair(AMULET), 1100):find("1", 1, true))
    eq((ns.StateText("closed", ns.Fair(STONES))), ns.L.S_FAIR_CLOSED)
    eq(ns.MarkOf("closed"), "lock") eq(ns.MarkOf("low"), "lock")
    -- the whole deck, or every card, is a trinket to take
    items[BEASTS] = 1
    Fake({ items = items })
    ns = Load()
    eq((ns.FairState(ns.Fair(BLUE_DRAGON))), "can")
    local have, of = ns.FairCards(ns.Fair(BLUE_DRAGON))
    eq(have, 8) eq(of, 8)
end)

test("the Darkmoon Faire, the list: the parts with their counts, the search, the blocks by tier, the site", function()
    Fake({ faction = "Horde", rep = { [FAIRE] = { 4, 1100 } } })
    local ns = Load()
    local rows, parts, total = ns.FairList()
    eq(#rows, total)
    eq(parts.deck, 4)
    local decks = ns.FairList({ part = "deck" })
    eq(#decks, 4)
    local _, p2 = ns.FairList({ part = "deck" })
    eq(p2.turnin, parts.turnin, "the counts stay while a part is picked")
    local blocks = ns.FairBlocks(rows)
    eq(blocks[1].key, "deck") eq(blocks[2].key, "ticket") eq(blocks[3].key, "gold")
    local tiers = {}
    for _, b in ipairs(blocks) do if b.key == "turnin" then tiers[#tiers + 1] = b end end
    eq(#tiers, 5, "a block per tier")
    eq(tiers[1].open, false) eq(tiers[2].open, false, "1050 passed") eq(tiers[3].open, true)
    eq(tiers[3].give, 8) eq(tiers[3].cap, 1700)
    -- the Horde's faire stands in Mulgore until the player says otherwise
    eq(ns.FairSite(), 2)
    local e = ns.Fair(AMULET)
    eq(e.npc, e.npcs[2])
    eq(ns.Data.npc[e.npc][2], 1412, "in Mulgore")
    ns.SetFairSite(1)
    e = ns.Fair(AMULET)
    eq(e.npc, e.npcs[1])
    eq(ns.Data.npc[e.npc][2], 1429, "in Elwynn Forest")
end)

test("the Darkmoon Faire, the page: the strip, the site list, chips of the parts, prices, cards and the legend", function()
    local items = { [BEAST_CARDS[1]] = 1, [BEAST_CARDS[2]] = 1 }
    Fake({ currency = { [TICKET] = 60 }, items = items, rep = { [FAIRE] = { 4, 600 } } })
    local ns = Load()
    ns.ShowPage("fair")
    local _, P, tabs, drops = ns.Parts()
    eq(tabs.selected, ns.PAGES.fair, "the sixth tab")
    local strip = P.strip
    assert(strip, "the strip is built with the page")
    assert(rawget(strip.have, "_text"):find("60", 1, true), "the tickets held")
    assert(strip.map:IsEnabled(), "the map button")
    strip.map:GetScript("OnClick")(strip.map)
    eq(#W.pins, 1, "a pin on the ticket trader")
    assert(strip.tip2:find(ns.L.FAIR_HOW, 1, true), "the tooltip says how tickets come")
    assert(P.top and P.top > 40, "room for the strip")
    assert(P.chipsOn, "the parts as chips")
    eq(#P.chips.items, 5, "All and the four parts")
    eq(P.chips.items[2].key, "deck") eq(P.chips.items[2].count, 4)
    local dragon = find(P.views, function(v) return v.entry.item == BLUE_DRAGON end)
    assert(dragon, "the Blue Dragon card's trinket")
    assert(tostring(dragon.price):find("2/8", 1, true), "its cards: " .. tostring(dragon.price))
    assert(dragon.label:find(ns.Skin.QualityHex(4), 1, true), "an epic in its colour")
    local amulet = find(P.views, function(v) return v.entry.item == AMULET end)
    assert(tostring(amulet.price):find("1200", 1, true) or tostring(amulet.price):find("1,200", 1, true)
           or tostring(amulet.price):find("1 200", 1, true), "the price in tickets: " .. tostring(amulet.price))
    eq(ns.MarkOf(amulet.state), "ring")
    local closed = find(P.views, function(v) return v.entry.item == STONES end)
    eq(closed.state, "closed") assert(closed.dim, "a closed turn-in is dim")
    assert(closed.label:find("x5", 1, true), "how many it takes")
    -- one part alone
    ns.PickFairPart("deck")
    _, P = ns.Parts()
    eq(#P.views, 4)
    ns.PickFairPart(nil)
    -- the first list is where the faire stands
    ns.SetFairSite(2)
    eq(ns.FairSite(), 2)
    -- a wish for a deck trinket lives in the faire's section and waits for its cards
    ns.SetWish(ns.Fair(BLUE_DRAGON), true)
    local only, _, n = ns.Wishes("fair")
    eq(n, 1) eq(only[1].head, "fair") eq(only[2].group, "hunt", "it waits for its cards")
    eq(ns.SideSection(), "fair")
end)

test("the Darkmoon Faire: a deck's price is its missing cards at the auction, or the deck when that is less", function()
    local prices = { [BEASTS] = 5000000 }
    for _, c in ipairs(BEAST_CARDS) do prices[c] = 100000 end
    Fake({ prices = prices, items = { [BEAST_CARDS[1]] = 1 } })
    local ns = Load()
    eq(ns.FairDeckCost(ns.Fair(BLUE_DRAGON)), 700000, "seven cards still to buy")
    prices[BEASTS] = 300000
    Fake({ prices = prices })
    ns = Load()
    eq(ns.FairDeckCost(ns.Fair(BLUE_DRAGON)), 300000, "the whole deck is cheaper")
    Fake({})
    ns = Load()
    eq(ns.FairDeckCost(ns.Fair(BLUE_DRAGON)), nil, "nothing without a price addon")
end)

test("the Darkmoon Faire: a turn-in's ticket at the auction, the cheapest first in its tier and in the strip", function()
    -- tier 1: Small Furry Paws x5 for one ticket, Embossed Leather Boots x3 for one ticket
    local prices = { [STONES] = 200, [EMBOSSED] = 3000, [7945] = 100 }
    Fake({ prices = prices, rep = { [FAIRE] = { 4, 0 } }, level = 25 })
    local ns = Load()
    local paws, boots = ns.Fair(STONES), ns.Fair(EMBOSSED)
    eq(ns.FairTicketCost(paws), 200 * paws.n / paws.give, "the goods at the auction over the tickets")
    eq(ns.FairTicketCost(boots), 3000 * boots.n / boots.give)
    eq(ns.FairTicketCost(ns.Fair(AMULET)), nil, "only a turn-in")
    eq(ns.FairTicketCost(ns.Fair(2314)), nil, "nothing without a price")
    -- in its tier the cheapest ticket comes first, the goods without a price last
    local tier1
    for _, b in ipairs(ns.FairBlocks((ns.FairList({ part = "turnin" })))) do
        if b.tier == paws.tier then tier1 = b end
    end
    eq(tier1.rows[1].item, STONES) eq(tier1.rows[2].item, EMBOSSED)
    for i = 3, #tier1.rows do eq(ns.FairTicketCost(tier1.rows[i]), nil, "unpriced after the priced") end
    -- the cheapest that the reputation and the level allow: tier 4 asks for level 30
    local best, per = ns.FairCheapest()
    eq(best.item, STONES) eq(per, ns.FairTicketCost(paws))
    -- the page: the price a ticket in the column, the tickets beside the count, the legend, the panel
    ns.ShowPage("fair")
    local _, P = ns.Parts()
    local v = find(P.views, function(x) return x.entry.item == STONES end)
    eq(v.price, ns.Skin.MoneyText(ns.FairTicketCost(paws), true))
    -- the tier's head says the tickets it gives, so the row keeps its name whole
    assert(P.strip.tip2:find(ns.L.FAIR_CHEAPEST:sub(1, 10), 1, true), "the strip's tooltip names the cheapest")
    local rows = ns.FairInspect({ entry = paws, state = "can" })
    assert(find(rows, function(r) return r.label == ns.L.F_FAIR_PER_TICKET end), "the panel's price a ticket")
    -- a closed tier never counts for the cheapest
    Fake({ prices = prices, rep = { [FAIRE] = { 4, 600 } }, level = 25 })
    ns = Load()
    best = ns.FairCheapest()
    assert(not best or best.tier > 1, "tier 1 is closed")
    -- without a price addon nothing of it shows
    Fake({})
    ns = Load()
    eq(ns.FairCheapest(), nil)
    eq(ns.FairPrice(ns.Fair(STONES)), "+" .. ns.Fair(STONES).give)
end)

test("the Darkmoon Faire costs nothing before its page shows", function()
    Fake({})
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    local function made()
        local n = 0
        for _ in pairs(ns.fairOf) do n = n + 1 end
        return n
    end
    eq(made(), 0, "no entry is made at login")
    ns.Toggle()
    eq(made(), 0, "nor with another page open")
    ns.ShowPage("fair")
    assert(made() > 40, "the page makes them")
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

test("two characters of one first name keep their own recipes (audit A2)", function()
    Fake({ name = "Bullet", surname = "Rainy", guid = "Player-1-000000B1" })
    local ns = Load()
    local c = ns.Me()
    c.known[12086] = true
    eq(c.name, "Bullet Rainy")
    Fake({ name = "Bullet", surname = "Storm", guid = "Player-1-000000B2", db = GulliTreasuryDB })
    ns = Load()
    eq(ns.Me().known[12086], nil, "the other Bullet's recipe is not this one's")
    eq(ns.AltKnows(12086), "Bullet Rainy")
end)

-- PvP (owner's request of 2026-12-09) ----------------------------------------------------------------

local HONOR, AV_MARK = 1792, 20560
local PRIEST_HEAD, PRIEST_HEAD_EPIC, HEAD_SEAL = 272677, 273421, 275241
local function pvpFake(spec)
    spec = spec or {}
    spec.faction = spec.faction or "Alliance"
    spec.class, spec.classId = spec.class or "PRIEST", spec.classId or 5
    Fake(spec)
    local rank = spec.rank
    UnitPVPRank = function() return rank and rank > 0 and rank + 4 or 0 end
end

test("PvP, the data: the sets of each side by class, the seals by rank, the weapons at 14, the rank rewards", function()
    pvpFake()
    local ns = Load()
    local P = ns.Data.pvp
    eq(P.honor, HONOR, "honor is the currency")
    eq(P.rank, 14, "weapons ask for the top rank")
    eq(#P.seals, 8, "a seal for each slot of a set")
    local ranks = {}
    for _, s in ipairs(P.seals) do ranks[ns.Data.slots[s[1]]] = s[3] end
    eq(ranks.wrist, 8); eq(ranks.waist, 8); eq(ranks.feet, 9); eq(ranks.hands, 10)
    eq(ranks.shoulder, 12); eq(ranks.legs, 12); eq(ranks.head, 13); eq(ranks.chest, 13)
    assert(#P.sets >= 18, "sets of both sides")
    for _, set in ipairs(ns.PvpSets()) do
        eq(#set.pieces, 8, "eight pieces of " .. set.rare)
        for _, p in ipairs(set.pieces) do
            eq(p.rare.rank, 0, "a rare piece needs no rank")
            assert(p.rare.honor > 0 and p.rare.marks > 0, "a rare piece costs honor and marks")
            assert(p.epic.rank >= 8 and p.epic.seal, "an epic piece is its seal's rank")
            eq(ns.Pvp(p.epic.pair), p.rare, "the pair")
        end
    end
    assert(#P.weapons >= 20, "weapons")
    for _, w in ipairs(P.weapons) do eq(ns.Pvp(w[1]).rank, 14) end
    local by = {}
    for _, r in ipairs(P.rewards) do by[r[1]] = true end
    for _, r in ipairs({ 1, 2, 3, 4, 6, 7, 11 }) do assert(by[r], "a reward at rank " .. r) end
end)

test("PvP, the states: other side, rank, honor and marks short, enough, and a piece in the bags", function()
    pvpFake({ rank = 0, currency = { [HONOR] = 1000 } })
    local ns = Load()
    local rare, epic = ns.Pvp(PRIEST_HEAD), ns.Pvp(PRIEST_HEAD_EPIC)
    eq(rare.role, "rare"); eq(epic.role, "epic"); eq(epic.seal, HEAD_SEAL)
    local state, short = ns.PvpState(rare)
    eq(state, "cost", "honor and marks short")
    eq(short.honor, 9000 - 1000)
    eq(short.marks, 15)
    local st, rank = ns.PvpState(epic)
    eq(st, "rank"); eq(rank, 13)
    -- the other side's piece
    local horde = find(ns.PvpSets(), function(x) return x.side == "H" end)
    eq(ns.PvpState(horde.pieces[1].rare), "side")
    -- rank 13 with honor and marks: the epic piece costs its seal and the rare piece
    pvpFake({ rank = 13, currency = { [HONOR] = 20000 }, items = { [AV_MARK] = 20 } })
    ns = Load()
    epic = ns.Pvp(PRIEST_HEAD_EPIC)
    local need = ns.PvpNeeds(epic)
    eq(need.honor, 2650 + 9000, "the seal and the rare piece")
    eq(need.rare.item, PRIEST_HEAD)
    eq(ns.PvpState(epic), "can")
    -- the rare piece in the bags: only the seal is left, and the rare one counts as had
    W.items[PRIEST_HEAD] = 1
    ns.Invalidate("bags")
    eq(ns.PvpNeeds(epic).honor, 2650)
    eq(ns.PvpState(ns.Pvp(PRIEST_HEAD)), "have")
    W.items[PRIEST_HEAD], W.items[PRIEST_HEAD_EPIC] = 0, 1
    ns.Invalidate("bags")
    eq(ns.PvpState(ns.Pvp(PRIEST_HEAD)), "have", "the epic piece in the bags: the rare one is had")
end)

test("PvP, the list: my class's sets as pairs, the weapons, rewards by rank, a rank's filter and the ladder", function()
    pvpFake({ rank = 9 })
    local ns = Load()
    local blocks, parts, ranks = ns.PvpList({})
    eq(#ns.PvpClassSets(), 2, "a priest has two sets on its side")
    local sets = 0
    for _, b in ipairs(blocks) do
        if b.part == "set" then
            sets = sets + 1
            eq(b.set.class, 5)
            eq(#b.rows % 2, 0, "pairs")
            for i = 1, #b.rows, 2 do
                if b.rows[i] and b.rows[i + 1] then eq(b.rows[i].pair, b.rows[i + 1].item) end
            end
        end
    end
    eq(sets, 2)
    assert(parts.set == 32 and parts.weapon > 0 and parts.reward > 0, "the parts are counted")
    assert(ranks[13] and ranks[14] and ranks[8], "what each rank opens")
    -- only what rank 8 opens: the epic wrists and waists, its rewards; no rare piece
    local r8 = ns.PvpList({ rank = 8 })
    for _, b in ipairs(r8) do
        for _, e in ipairs(b.rows) do if e then eq(e.rank, 8) end end
    end
    -- the ladder: 9 reached, the rest not
    local ladder = ns.PvpLadder(ranks)
    eq(#ladder, 14)
    assert(ladder[9].open and ladder[9].here and not ladder[10].open)
    eq(ladder[1].title, "Private")
    -- another class's sets
    eq(ns.PvpClassSets(1)[1].class, 1)
end)

test("PvP, the page: the strip, the rank list, chips of sets, the legend, and the battlegrounds beside the gear", function()
    pvpFake({ rank = 10, currency = { [HONOR] = 5000 }, hub = true })
    local ns = Load()
    ns.Toggle()
    ns.ShowPage("pvp")
    local _, P, tabs, drops = ns.Parts()
    eq(tabs.selected, ns.PAGES.pvp, "the PvP tab")
    assert(P.strip, "the strip on top")
    eq(rawget(P.strip, "ladder"), nil, "no ladder of rank buttons any more")
    assert(P.rankDrop and P.rankDrop:IsShown(), "the ranks are a drop-down list on the filter row")
    local ranks = P.rankDrop.items()
    eq(#ranks, 15, "every rank, then the fourteen")
    assert(ranks[1].on, "every rank at first")
    eq(ranks[2].text, ns.L.PVP_RANK_N:format(1) .. ", Private", "a rank with its title")
    assert(P.chipsOn and #P.chips.items >= 4, "chips: all, the sets, weapons, rewards")
    assert(#P.views > 10, "rows")
    local texts = {}
    for _, e in ipairs(P.legend.entries) do if e.text then texts[e.text] = true end end
    assert(texts[ns.L.LEG_HONOR], "the legend names honor")
    -- a rank of the list: only what it opens
    ranks[14].pick()
    eq(P.rank, 13)
    for _, v in ipairs(P.views) do if v then eq(v.entry.rank, 13) end end
    assert(P.rankDrop.items()[14].on, "the list marks it")
    eq(P.rankDrop.text:GetText(), ns.L.PVP_RANK_N:format(13), "and its button names it")
    P.rankDrop.items()[1].pick()
    eq(P.rank, nil, "every rank again")
    -- the strip is as wide as the list, also once the wish panel folds
    local function stripW() return rawget(P.strip, "_width") end
    local wide = stripW()
    ns.SetWishOpen(false)
    assert(stripW() > wide + 100, "the strip takes the room the folded wish panel leaves")
    ns.SetWishOpen(true)
    eq(stripW(), wide, "and gives it back")
    -- the class list holds classes only: the battlegrounds have their own chip
    for _, it in ipairs(drops[1].items()) do assert(not it.head, "no heads: one kind of entry") end
    eq(#P.nav.items, 2, "two parts of the tab as chips")
    assert(P.nav.items[1].on and not P.nav.items[2].on, "the rank gear shows")
    -- a row's panel says how to get it: the rare piece, then the seal
    local v = find(P.views, function(x) return x and x.entry.item == PRIEST_HEAD_EPIC end)
    assert(v, "the epic head on the list")
    ns.ClickRow(P, v, "LeftButton")
    local insp = select(6, ns.Parts())
    local facts = ns.InspectFacts(insp.shown)
    assert(find(facts, function(f) return f.label == ns.L.F_STEP_RARE end), "step 1: the rare piece")
    assert(find(facts, function(f) return f.label == ns.L.F_STEP_SEAL end), "step 2: the seal")
    -- the battleground factions are on this page, not on Reputations
    for _, f in ipairs(ns.PvpFactions()) do assert(ns.PVP_FACTIONS[f.id]) end
    ns.ShowPage("rep")
    for _, it in ipairs(drops[1].items()) do
        assert(not (it.id and ns.PVP_FACTIONS[it.id]), "no battleground faction on Reputations")
    end
    ns.PickFaction(730)
    local _, B = ns.Parts()
    eq(tabs.selected, ns.PAGES.pvp, "a battleground faction opens the PvP page")
    eq(B.faction, 730)
    assert(#B.views > 0, "its ladder")
    eq(#B.nav.items, 2, "the same two chips over the battlegrounds")
    assert(B.nav.items[2].on, "the battlegrounds chosen")
    assert(not P.rankDrop:IsShown(), "no rank list beside a battleground")
    local list = drops[1].items()
    eq(#list, #ns.PvpFactions(), "the list there holds the battleground factions only")
    assert(find(list, function(it) return it.on end), "the shown one marked")
    B.nav.items[1].pick()
    local _, G = ns.Parts()
    assert(G.strip and G.rankDrop:IsShown(), "the first chip leads back to the gear")
    G.nav.items[2].pick()
    eq((select(2, ns.Parts())).faction, 730, "the second one to the battleground shown last")
    ns.PickPvpClass("mine")
    assert((select(2, ns.Parts())).strip, "a class leads back to the gear too")
end)

test("the wish list is cut by section: professions, reputations, Reals, world drops, PvP", function()
    pvpFake({ rank = 0, currency = { [HONOR] = 1000 } })
    local ns = Load()
    local recipe = find(ns.lineRows[ns.Data.lines[1]], function(x) return x.kind == "trainer" end)
    local real = ns.Real(ns.Data.real.rows[1][1])
    local drop = ns.Drop(ns.Data.world[1][1])
    ns.SetWish(recipe, true)
    ns.SetWish(real, true)
    ns.SetWish(drop, true)
    ns.SetWish(ns.Pvp(PRIEST_HEAD), true)
    ns.SetWish(ns.Fair(19288), true)
    local list, _, total, sections = ns.Wishes()
    eq(total, 5)
    local heads = {}
    for _, w in ipairs(list) do if w.head then heads[#heads + 1] = w.head end end
    eq(table.concat(heads, ","), "prof,real,world,pvp,fair", "the sections in the tabs' order, only those with wishes")
    eq(sections.prof, 1) eq(sections.real, 1) eq(sections.world, 1) eq(sections.pvp, 1) eq(sections.fair, 1)
    eq(ns.WishSection({ entry = { pvp = true } }), "pvp")
    eq(ns.WishSection({ entry = { faction = 730 } }), "pvp", "a battleground faction's item")
    eq(ns.WishSection({ entry = { faction = 59 } }), "rep")
    for _, k in ipairs(ns.WISH_SECTIONS) do assert(ns.PAGES[k], "a section is a page: " .. k) end
    -- each page has its own wish list (owner's request of 2026-12-09): the panel shows only the
    -- wishes of the page it stands beside, and adds up only those
    local only, counts, n, _, all = ns.Wishes("pvp")
    eq(n, 1, "one PvP wish") eq(all, 5, "of five")
    eq(only[1].head, "pvp") eq(only[2].section, "pvp") eq(#only, 2)
    eq(#ns.WishTotals(only), #ns.WishTotals(ns.Wishes("pvp")))
    eq(select(3, ns.Wishes("rep")), 0, "none on Reputations")
    ns.Toggle()
    local _, _, tabs, _, _, _, side = ns.Parts()
    for _, k in ipairs(ns.WISH_SECTIONS) do
        ns.ShowPage(k)
        eq(ns.SideSection(), k)
        eq(side.count, k == "rep" and 0 or 1, "the panel beside " .. k)
        for _, v in ipairs(side.views) do
            local w = ns.WishOf(ns.WishKey(v.recipe or v.entry))
            eq(ns.WishSection(w), k, "only this page's wishes")
        end
        for _, c in ipairs(side.rows) do
            if c:IsShown() and rawget(c, "section") then eq(rawget(c, "section"), k, "one head") end
        end
    end
    ns.ShowPage("rep")
    assert(side.empty:IsShown() and side.empty:GetText():find("4"), "empty here, four on the other tabs")
end)

test("PvP wishes: they wait for a rank or for honor, and the panel adds up honor and marks", function()
    pvpFake({ rank = 0, currency = { [HONOR] = 1000 }, items = { [AV_MARK] = 3 } })
    local ns = Load()
    ns.SetWish(ns.Pvp(PRIEST_HEAD_EPIC), true)
    ns.SetWish(ns.Pvp(PRIEST_HEAD), true)
    local _, counts = ns.Wishes()
    eq(counts.grow, 2, "a rank and honor still to reach")
    local rows = ns.WishTotals()
    local honor = find(rows, function(x) return x.cur == HONOR end)
    assert(honor and honor.need >= 9000 and honor.have == 1000, "honor adds up")
    local marks = find(rows, function(x) return x.cur == -AV_MARK end)
    assert(marks and marks.need >= 15 and marks.have == 3, "the marks add up as items")
    W.items[PRIEST_HEAD] = 1
    W.Fire("BAG_UPDATE_DELAYED")
    eq(select(3, ns.Wishes()), 1, "the rare piece bought: off the list, the epic one stays")
end)

test("the wish panel at the right of every page folds into a strip, and the pages take the room", function()
    Fake({ faction = "Alliance", profs = { [TAILORING] = 200 } })
    local ns = Load()
    ns.Toggle()
    ns.SetWish(ns.lineRows[TAILORING][1], true)
    local side = select(7, ns.Parts())
    assert(side.open:IsShown() and not side.mini:IsShown(), "open at first")
    local wide = ns.PageW()
    for key in pairs(ns.PAGES) do
        ns.ShowPage(key)
        assert(select(7, ns.Parts()).open:IsShown(), "the panel beside " .. key)
    end
    ns.ShowPage("prof")
    side.fold:GetScript("OnClick")(side.fold)
    eq(ns.db.wishOpen, false, "folded, and kept")
    assert(side.mini:IsShown() and not side.open:IsShown(), "the strip")
    assert(ns.PageW() > wide, "the page is wider")
    eq(side.mini.total:GetText(), "1", "the strip counts the wishes")
    ns.ShowPage("wish")
    eq(ns.db.wishOpen, true, "/gtr want opens it")
    -- a wish chosen in the panel shows in the row panel under the page
    local v = side.views[1]
    ns.ClickWish(v, "LeftButton")
    local insp = select(6, ns.Parts())
    assert(insp:IsShown(), "the row panel")
    ns.ClickWish(v, "RightButton")
    eq(select(3, ns.Wishes()), 0, "a right-click takes it off")
end)

test("an item's colour comes once the client has the item, also with no event for it", function()
    Fake({ faction = "Alliance" })
    local ns = Load()
    local known = {}
    C_Item.GetItemQualityByID = function(id) return known[id] end
    ns.ShowPage(2)
    ns.PickFaction(890)
    local _, R = ns.Parts()
    local cell = find(R.list.cells, function(c) return c:IsShown() and c.view and c.view.entry end)
    local item = cell.view.entry.item
    local green = ns.Skin.QualityHex(2)
    assert(not cell.view.label:find(green, 1, true), "white while the client does not have it")
    assert(find(W.asked, function(id) return id == item end), "the item is asked for")
    -- the game's event draws the row again
    known[item] = 2
    W.Fire("GET_ITEM_INFO_RECEIVED", item, true)
    W.now = W.now + 1
    W.RunTimers()
    _, R = ns.Parts()
    local v = find(R.views, function(x) return x.entry and x.entry.item == item end)
    ns.Parts()
    cell = find(R.list.cells, function(c) return c:IsShown() and c.view and c.view.entry and c.view.entry.item == item end)
    assert(cell and cell.view.label:find(green, 1, true), "its colour after the event: " .. tostring(cell and cell.view.label))
    assert(v, "the row is there")
    -- no event at all: a look of our own finds it
    Fake({ faction = "Alliance" })
    ns = Load()
    known = {}
    C_Item.GetItemQualityByID = function(id) return known[id] end
    ns.ShowPage(2)
    ns.PickFaction(890)
    _, R = ns.Parts()
    cell = find(R.list.cells, function(c) return c:IsShown() and c.view and c.view.entry end)
    item = cell.view.entry.item
    for id in pairs(ns.noQuality) do known[id] = 2 end
    W.now = W.now + 2
    W.RunTimers()
    _, R = ns.Parts()
    cell = find(R.list.cells, function(c) return c:IsShown() and c.view and c.view.entry and c.view.entry.item == item end)
    assert(cell and cell.view.label:find(green, 1, true), "its colour with no event")
    eq(next(ns.noQuality), nil, "nothing waits any more")
    W.now = W.now + 10
    W.RunTimers()
    eq(#W.timers, 0, "and no timer goes on")
    -- an item that never comes: the looks end
    Fake({ faction = "Alliance" })
    ns = Load()
    C_Item.GetItemQualityByID = function() return nil end
    ns.ShowPage(2)
    ns.PickFaction(890)
    for _ = 1, 20 do W.now = W.now + 2; W.RunTimers() end
    eq(#W.timers, 0, "the looks end by themselves")
end)

-- the review of 2026-12-23: each case failed before its fix
test("a broken save: what no code can read is dropped, the rest stays", function()
    local db = {
        filter = "nonsense", fav = "x", seen = { [1] = 5, [2] = { "a", 1 }, [3] = { 400, 10 }, x = { 1, 1 } }, realm = 7,
        chars = { [G] = { skills = "x", known = 3, name = 5 }, bad = 5, [12] = {},
                  Alt = { name = "Alt", class = "MAGE", skills = { [TAILORING] = "300", [ENCHANTING] = 200 },
                          known = { [12086] = true, x = true } },
                  NoTables = { name = {}, class = {} } },
    }
    local cdb = { want = { [5] = 1, junk = 2, i123x = 3, s12086 = "now", i19019 = 5 } }
    Fake({ db = db, cdb = cdb, profs = { [TAILORING] = 300 } })
    local ns = Load()
    eq(ns.db.filter, "all", "an unknown filter")
    eq(ns.db.fav, nil, "no favourites")
    eq(ns.db.chars.bad, nil); eq(ns.db.chars[12], nil)
    eq(ns.db.chars.Alt.skills[TAILORING], nil, "a rank that is no number")
    eq(ns.db.chars.Alt.skills[ENCHANTING], 200, "a good rank stays")
    eq(ns.db.chars.Alt.known[12086], true, "a good recipe stays")
    eq(ns.db.chars.NoTables.name, nil)
    eq(ns.db.seen[3][1], 400, "a good price stays")
    eq(ns.db.seen[1], nil); eq(ns.db.seen[2], nil)
    eq(ns.cdb.want.i19019, 5, "a good wish stays")
    local n = 0
    for _ in pairs(ns.cdb.want) do n = n + 1 end
    eq(n, 1, "the broken wishes are gone")
    ns.Wishes(); ns.WishTotals(); ns.Summary(); ns.IsFav(890)
    ns.AltKnows(12086)
    W.merchant = { { 12345, 10 } }
    W.Fire("MERCHANT_SHOW")
    for key in pairs(ns.PAGES) do ns.ShowPage(key) end
    W.Fire("MERCHANT_CLOSED")
end)

test("an empty answer about the professions never wipes what is saved for the other characters", function()
    local db = {}
    Fake({ db = db, profs = { [TAILORING] = 300, [ENCHANTING] = 200 } })
    local ns = Load()
    ns.Professions()
    eq(ns.Me().skills[TAILORING], 300)
    -- the client tells nothing for a moment (a loading screen)
    local all = W.profs
    W.profs = {}
    GetProfessions = function() end
    ns.Invalidate("skills")
    ns.Professions()
    eq(ns.Me().skills[TAILORING], 300, "kept")
    -- a profession dropped while the other is there is really gone
    W.profs = all
    GetProfessions = function() return ENCHANTING end
    ns.Invalidate("skills")
    ns.Professions()
    eq(ns.Me().skills[TAILORING], nil, "unlearned")
    eq(ns.Me().skills[ENCHANTING], 200)
end)

test("Buy pressed twice before the bags answer buys once", function()
    Fake({})
    local d = Load().Data.world[1][1]
    Fake({ faction = "Alliance", money = 5000 })
    local ns = Load()
    ns.SetWish(ns.Drop(d), true)
    W.merchant = { { d, 300 } }
    W.Fire("MERCHANT_SHOW")
    eq(ns.BuyAllHere(), 1, "bought")
    eq(ns.BuyAllHere(), 0, "the same click again")
    ns.BuyWish(ns.WishKey(ns.Drop(d)))
    W.Fire("BAG_UPDATE_DELAYED") -- some other bag change
    ns.BuyWish(ns.WishKey(ns.Drop(d)))
    eq(#W.bought, 1, "one item")
    -- the game never gave it: a while later the player may try again
    W.now = W.now + 10
    ns.BuyWish(ns.WishKey(ns.Drop(d)))
    eq(#W.bought, 2, "a new try")
    -- and so at the next visit
    W.Fire("MERCHANT_CLOSED")
    W.Fire("MERCHANT_SHOW")
    ns.BuyWish(ns.WishKey(ns.Drop(d)))
    eq(#W.bought, 3)
end)

test("Buy all counts the money of the wishes and of the recipes together", function()
    Fake({})
    local ns = Load()
    local r
    for i = #ns.lineRows[TAILORING], 1, -1 do
        local x = ns.lineRows[TAILORING][i]
        if x.kind == "vendor" and ns.PatternOf(x) and not ns.Gone(x) then r = x break end
    end
    local d = ns.Data.world[1][1]
    Fake({ faction = "Alliance", money = 500, profs = { [TAILORING] = 300 } })
    ns = Load()
    -- the game takes the money only once the server answered
    BuyMerchantItem = function(i) W.bought[#W.bought + 1] = { W.merchant[i][1], 1 } end
    ns.SetWish(ns.Drop(d), true)
    W.merchant = { { d, 300 }, { ns.PatternOf(r), 300 } }
    W.Fire("MERCHANT_SHOW")
    eq(ns.BuyAllHere(), 1, "the money is there for one")
    eq(#W.bought, 1)
end)

test("a PvP piece is bought only when its marks are there too", function()
    pvpFake({ rank = 0, currency = { [HONOR] = 60000 }, items = { [AV_MARK] = 3 } })
    local ns = Load()
    local e = ns.Pvp(PRIEST_HEAD)
    ns.SetWish(e, true)
    W.merchant = { { PRIEST_HEAD, 0, true } }
    W.Fire("MERCHANT_SHOW")
    eq(ns.BuyAllWishes(), 0, "honor alone does not pay for it")
    eq(#W.bought, 0)
    W.items[e.mark] = e.marks
    W.Fire("BAG_UPDATE_DELAYED")
    eq(ns.BuyAllWishes(), 1, "with its marks")
    -- two pieces for the marks of one
    W.bought = {}
    local other
    for _, set in ipairs(ns.PvpSets()) do
        for _, p in ipairs(set.pieces) do
            if p.rare.item ~= PRIEST_HEAD and p.rare.side == e.side and p.rare.mark == e.mark then other = p.rare end
        end
    end
    assert(other, "another piece for the same marks")
    W.items[e.mark] = math.max(e.marks, other.marks)
    W.Fire("MERCHANT_CLOSED")
    ns.SetWish(other, true)
    W.merchant = { { PRIEST_HEAD, 0, true }, { other.item, 0, true } }
    W.Fire("MERCHANT_SHOW")
    eq(ns.BuyAllWishes(), 1, "the marks pay for one of them")
end)

test("a search finds accented letters in any case", function()
    Fake({})
    local ns = Load()
    eq(ns.Fold("RÜSTUNG ÉPÉE ŁUK ŻÓŁTY ЁЛКА ×"), "rüstung épée łuk żółty ёлка ×")
end)

test("a level gained is read anew by the Faire's turn-ins", function()
    Fake({ faction = "Alliance" })
    local ns = Load()
    local e
    for _, raw in ipairs(select(1, ns.FairList({ part = "turnin", filter = "all" }))) do
        local x = raw.entry or raw
        if (x.ql or 0) > 1 then e = x break end
    end
    assert(e, "a turn-in with a level")
    local level = e.ql - 1
    UnitLevel = function() return level end
    ns.Invalidate()
    eq(ns.FairState(e), "low")
    level = e.ql
    W.Fire("PLAYER_LEVEL_UP", level)
    assert(ns.FairState(e) ~= "low", "the new level counts")
end)

W.finish()
