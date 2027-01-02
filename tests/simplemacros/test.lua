-- Tests of Gulli-SimpleMacros: lua5.1 tests/simplemacros/test.lua (from the repository root).
local W = dofile("tests/simplemacros/wow.lua")

local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

-- Every spell id a template names, so a test can know all of them.
local function allIds(ns)
    local ids = {}
    for _, d in ipairs(ns.MACROS) do
        for id in d.text:gmatch("%$%a?(%d+)") do ids[#ids + 1] = tonumber(id) end
        for id in d.text:gmatch("%%f([%d%+]+)") do for x in id:gmatch("%d+") do ids[#ids + 1] = tonumber(x) end end
        for _, l in ipairs(d.alts or {}) do for _, id in ipairs(l) do ids[#ids + 1] = id end end
        for _, p in ipairs(d.picks or {}) do for _, id in ipairs(p) do ids[#ids + 1] = id end end
        if type(d.main) == "number" then ids[#ids + 1] = d.main end
        if type(d.main) == "table" then for _, id in ipairs(d.main) do ids[#ids + 1] = id end end
        if type(d.chan) == "number" then ids[#ids + 1] = d.chan end
        if type(d.chan) == "table" then for _, id in ipairs(d.chan) do ids[#ids + 1] = id end end
    end
    for _, list in pairs(ns.ITEMS) do for _, it in ipairs(list) do ids[#ids + 1] = it[2] end end
    return ids
end

local function on(ns) return function() return true end end
local function opts(t) return function(o) if t[o] == nil then return true end return t[o] end end
-- the options as a new character has them: a template's own "off" list starts off
local function fresh(ns, key, t)
    local off = ns.Def(key).off or {}
    return function(o)
        if t and t[o] ~= nil then return t[o] end
        return not off[o]
    end
end

W.test("every language has every text", function()
    Fake({})
    W.CheckLocales(Load())
end)

W.test("two sets of talents: the roles are of the set played", function()
    Fake({ class = "PALADIN" })
    local ns = Load()
    local T = dofile("tests/talents.lua")({ active = 2, sets = { { 0, 0, 31 }, { 0, 31, 0 } } })
    local roles = ns.TAB_ROLES.PALADIN
    assert(ns.Roles() == roles[2], "the set played, not the first one")
    T.active = 1
    assert(ns.Roles() == roles[3], "the other set")
    T.Restore()
end)

W.test("every macro key is unique and every title has a text", function()
    Fake({})
    local ns = Load()
    local seen = {}
    for _, d in ipairs(ns.MACROS) do
        assert(not seen[d.key], "two macros " .. d.key)
        seen[d.key] = true
        if d.title then assert(ns.T.en[d.title], "no text " .. d.title) end
        assert(ns.L["K_" .. d.kind] ~= "K_" .. d.kind, "no kind text " .. d.kind)
        assert(d.role == nil or d.role == "a" or ("dth"):find(d.role, 1, true), "role " .. d.key)
    end
end)

W.test("every template fits 255 bytes with long names and every option on", function()
    for _, class in ipairs(CLASSES) do
        Fake({ class = class, long = 24 })
        local ns = Load()
        for _, id in ipairs(allIds(ns)) do W.known[id] = true end
        W.forms = { 2457, 71, 2458 }
        for _, d in ipairs(ns.MACROS) do
            local body, why = ns.Build(d, on(ns), "shift", d.picks and 1)
            -- the next target and the channel wait are the first to go (ns.BodyOf)
            if why == "long" then body, why = ns.Build(d, opts({ next = false, chan = false }), "shift", d.picks and 1) end
            assert(body, d.key .. " gave no body: " .. tostring(why))
            assert(#body <= 255, d.key .. " is " .. #body .. " bytes")
            assert(not body:find("[{}$&%%]"), d.key .. " left a token: " .. body)
        end
    end
end)

W.test("with very long names a body drops options before it gives up", function()
    for _, class in ipairs(CLASSES) do
        Fake({ class = class, long = 36 })
        local ns = Load()
        for _, id in ipairs(allIds(ns)) do W.known[id] = true end
        for _, d in ipairs(ns.Defs()) do
            local body, why = ns.BodyOf(d)
            assert(body, d.key .. " gave no body: " .. tostring(why))
        end
    end
end)

W.test("a branch whose spell is not known drops out", function()
    Fake({ class = "PALADIN", known = { 19750 }, names = { [635] = "Holy Light", [19750] = "Flash of Light" } })
    local ns = Load()
    local body = ns.Build(ns.Def("PAL_FLASH"), on(ns), "shift")
    W.eq(body, "#showtooltip\n/cast [mod:alt,@player][@mouseover,help,nodead][help,nodead][@player] Flash of Light",
        "body")
    W.known[635] = true
    body = ns.Build(ns.Def("PAL_FLASH"), on(ns), "shift")
    assert(body:find("[@mouseover,help,nodead,mod:shift]", 1, true), body)
    assert(body:find("Holy Light; [mod:alt,@player]", 1, true), body)
end)

W.test("a macro whose main spell is not known is not made", function()
    Fake({ class = "PRIEST" })
    local ns = Load()
    local body, why = ns.Build(ns.Def("PRI_PAIN"), on(ns), "shift")
    W.eq(body, nil, "body")
    W.eq(why, "unknown", "why")
end)

W.test("mouseover and focus can be turned off", function()
    Fake({ class = "PRIEST", known = { 589, 15487 }, names = { [589] = "Pain", [15487] = "Silence" } })
    local ns = Load()
    W.eq(ns.Build(ns.Def("PRI_PAIN"), opts({ mouse = false, focus = false, next = false }), "shift"), "#showtooltip Pain\n/cast [harm,nodead] Pain")
    -- a focus macro: the focus, then the unit under the mouse, then the target; the key goes
    -- straight to the target
    W.eq(ns.Build(ns.Def("PRI_SILENCE"), on(ns), "ctrl"),
        "#showtooltip Silence\n/cast [mod:ctrl][@focus,harm,nodead][@mouseover,harm,nodead][harm,nodead] Silence")
    W.eq(ns.Build(ns.Def("PRI_SILENCE"), opts({ mouse = false }), "ctrl"),
        "#showtooltip Silence\n/cast [mod:ctrl][@focus,harm,nodead][harm,nodead] Silence")
    -- who never uses the focus: only the mouseover, and no key
    W.eq(ns.Build(ns.Def("PRI_SILENCE"), opts({ focus = false }), "ctrl"),
        "#showtooltip Silence\n/cast [@mouseover,harm,nodead][harm,nodead] Silence")
    W.eq(ns.Build(ns.Def("PRI_SILENCE"), opts({ focus = false, mouse = false }), "ctrl"),
        "#showtooltip Silence\n/cast [harm,nodead] Silence")
end)

W.test("a macro follows the general key and targets until it has its own", function()
    Fake({ class = "PRIEST", known = { 589, 2061, 15487, 2050 }, points = { 0, 0, 21 },
           names = { [589] = "Pain", [2061] = "Flash", [15487] = "Silence", [2050] = "Lesser" } })
    local ns = Load()
    for _, key in ipairs({ "PRI_PAIN", "PRI_FLASH", "PRI_SILENCE" }) do ns.SetOn(key, true) end
    local function body(key) return W.Macro(ns.cdb.made[key].name).body end
    W.eq(ns.OwnCount(), 0, "nothing of its own at first")
    assert(body("PRI_PAIN"):find("@mouseover", 1, true), "the general mouseover")
    -- the general value changes every macro that has none of its own
    ns.SetPref("mouse", false)
    assert(not body("PRI_PAIN"):find("@mouseover", 1, true), "Pain follows")
    assert(not body("PRI_FLASH"):find("@mouseover", 1, true), "Flash follows")
    -- a macro's own value wins over the general one, both ways
    ns.SetOpt("PRI_PAIN", "mouse", true)
    assert(body("PRI_PAIN"):find("@mouseover", 1, true), "Pain has its own")
    assert(not body("PRI_FLASH"):find("@mouseover", 1, true), "Flash still follows")
    W.eq(ns.OptOwn("PRI_PAIN", "mouse"), true, "own")
    W.eq(ns.OptOwn("PRI_FLASH", "mouse"), nil, "none")
    W.eq(ns.OwnCount(), 1, "one macro with its own")
    ns.SetPref("mouse", true)
    ns.SetOpt("PRI_PAIN", "mouse", false)
    assert(not body("PRI_PAIN"):find("@mouseover", 1, true), "own off against the general on")
    -- taking the own value away follows the general one again
    ns.SetOpt("PRI_PAIN", "mouse", nil)
    assert(body("PRI_PAIN"):find("@mouseover", 1, true), "general again")
    W.eq(ns.cdb.opts.PRI_PAIN, nil, "nothing is kept for it")
    -- the key: one macro on Ctrl, the others on the general Shift
    ns.SetOpt("PRI_SILENCE", "mod", "ctrl")
    assert(body("PRI_SILENCE"):find("[mod:ctrl]", 1, true), body("PRI_SILENCE"))
    ns.SetPref("mod", "alt")
    assert(body("PRI_SILENCE"):find("[mod:ctrl]", 1, true), "its own key stays")
    ns.SetOpt("PRI_SILENCE", "mod", nil)
    assert(body("PRI_SILENCE"):find("[mod:alt]", 1, true), "the general key")
    ns.SetOpt("PRI_SILENCE", "mod", "nonsense")
    W.eq(ns.Opt("PRI_SILENCE", "mod"), "alt", "a wrong key is no key")
    ns.SetPref("mod", "shift")
    -- the focus for one macro only, and Alt on yourself
    ns.SetOpt("PRI_SILENCE", "focus", false)
    assert(not body("PRI_SILENCE"):find("@focus", 1, true), "no focus for this one")
    ns.SetOpt("PRI_FLASH", "self", false)
    assert(not body("PRI_FLASH"):find("mod:alt,@player", 1, true), "no Alt on yourself for this one")
    W.eq(ns.OwnCount(), 2, "two macros")
    -- back to the general settings for every macro; a macro's other options stay
    ns.SetOpt("PRI_FLASH", "chan", false)
    ns.ClearOwn()
    W.eq(ns.OwnCount(), 0, "none left")
    assert(body("PRI_SILENCE"):find("@focus", 1, true), "the focus is back")
    W.eq(ns.cdb.opts.PRI_FLASH.chan, false, "its own option stays")
end)

W.test("the card's shared settings: what a macro has, its own and the general value", function()
    Fake({ class = "PRIEST", known = { 589, 2061, 15487, 1706 }, points = { 0, 0, 21 },
           names = { [589] = "Pain", [2061] = "Flash", [15487] = "Silence", [1706] = "Levitate" } })
    local ns = Load()
    local function shared(key)
        local out, list = {}, ns.SharedOf(ns.Info(ns.Def(key)))
        for i, sh in ipairs(list) do out[i] = sh.key; out[sh.key] = sh end
        return table.concat(out, ","), out
    end
    W.eq(shared("PRI_PAIN"), "mod,mouse,focus,next", "a DoT: the key sends it to the focus, the mouseover, the next target")
    W.eq(shared("PRI_DEATH"), "mouse,next", "a damage spell has the mouseover and the next target")
    W.eq(shared("PRI_SILENCE"), "mod,mouse,focus", "a focus macro: the key, the mouseover, the focus")
    local _, flash = shared("PRI_FLASH")
    assert(flash.mouse and flash.self, "a heal: the mouseover and Alt on yourself")
    W.eq(flash.self.own, nil, "follows")
    W.eq(flash.self.general, true, "the general value")
    ns.SetOpt("PRI_FLASH", "self", false)
    _, flash = shared("PRI_FLASH")
    W.eq(flash.self.own, false, "its own")
    W.eq(flash.self.value, false, "what counts")
    -- without the focus the key of a focus macro means nothing
    ns.SetOpt("PRI_SILENCE", "focus", false)
    W.eq(shared("PRI_SILENCE"), "mouse,focus", "no key row")
    -- the macro's own options never list the shared ones
    for _, d in ipairs(ns.Defs()) do
        for _, o in ipairs(ns.OptionsOf(ns.Info(d))) do
            assert(o == "pick" or not ns.GLOBAL_OPTS[o] and o ~= "mod", d.key .. " lists " .. o)
        end
    end
end)

W.test("older saves: an own value equal to the general one follows it from now on", function()
    Fake({ class = "PRIEST", known = { 589 }, points = { 0, 0, 21 },
           db = { mouse = false },
           cdb = { opts = { PRI_PAIN = { mouse = false, attack = false }, PRI_FLASH = { self = false, mouse = true },
                            PRI_MELT = { focus = true } } } })
    local ns = Load()
    W.eq(ns.cdb.opts.PRI_PAIN.mouse, nil, "the same as the general: dropped")
    W.eq(ns.cdb.opts.PRI_PAIN.attack, false, "its own option stays")
    W.eq(ns.cdb.opts.PRI_FLASH.self, false, "against the general: kept")
    W.eq(ns.cdb.opts.PRI_FLASH.mouse, true, "against the general: kept")
    W.eq(ns.cdb.opts.PRI_MELT, nil, "nothing left of it")
    -- only once
    ns.cdb.opts.PRI_PAIN.mouse = false
    ns.Migrate()
    W.eq(ns.cdb.opts.PRI_PAIN.mouse, false, "a later choice is the player's")
end)

W.test("a spell the client cannot name is no macro of the list", function()
    Fake({ class = "HUNTER", unknownNames = { [19386] = true } })
    local ns = Load()
    for _, id in ipairs(allIds(ns)) do W.known[id] = true end
    local seen = {}
    for _, info in ipairs(ns.Infos()) do
        seen[info.key] = true
        assert(info.label ~= info.key, info.key .. " shows its key")
    end
    assert(not seen.HUN_WYVERN, "Wyvern Sting has no name here")
    assert(seen.HUN_SCATTER, "the others stay")
end)

W.test("the hunter's one button: a shot from afar, a strike up close", function()
    Fake({ class = "HUNTER", known = { 2973, 75 }, points = { 0, 21, 0 },
           names = { [2973] = "Raptor Strike", [75] = "Auto Shot", [1495] = "Mongoose Bite" } })
    local ns = Load()
    local def = ns.Def("HUN_HYBRID")
    W.eq(ns.Build(def, on(ns), "shift"), "#showtooltip Raptor Strike\n/targetenemy [noharm][dead]\n/petattack [harm,nodead]\n"
        .. "/cast [@mouseover,harm,nodead][harm,nodead] Raptor Strike\n/cast !Auto Shot\n/startattack [harm,nodead]")
    W.known[1495] = true
    local body = ns.Build(def, opts({ mouse = false, attack = false }), "shift")
    W.eq(body, "#showtooltip Raptor Strike\n/targetenemy [noharm][dead]\n/petattack [harm,nodead]\n/cast [harm,nodead] Raptor Strike\n"
        .. "/cast Mongoose Bite\n/cast !Auto Shot")
    local info = ns.Info(def)
    W.eq(info.label, ns.L.T_HYBRID, "its title")
    local own = table.concat(ns.OptionsOf(info), ",")
    W.eq(own, "attack,pet", "its own options")
    W.eq(ns.SharedOf(info)[1].key, "mouse", "and the mouseover")
end)

W.test("alt on yourself goes with its switch and with Alt as the modifier", function()
    Fake({ class = "PRIEST", known = { 2061 }, names = { [2061] = "Flash" } })
    local ns = Load()
    local def = ns.Def("PRI_FLASH")
    assert(ns.Build(def, on(ns), "shift"):find("[mod:alt,@player]", 1, true))
    assert(not ns.Build(def, opts({ self = false }), "shift"):find("mod:alt", 1, true))
    assert(not ns.Build(def, on(ns), "alt"):find("mod:alt,@player", 1, true))
end)

W.test("do not clip the channel: the whole macro waits for the channel", function()
    Fake({ class = "PRIEST", known = { 8092, 15407, 589, 401955 },
           names = { [8092] = "Mind Blast", [15407] = "Mind Flay", [589] = "Pain", [401955] = "Death" } })
    local ns = Load()
    W.eq(ns.Build(ns.Def("PRI_BLASTFLAY"), opts({ next = false }), "shift"),
        "#showtooltip\n/stopmacro [channeling:Mind Flay]\n/cast Mind Blast\n/cast Mind Flay")
    W.eq(ns.Build(ns.Def("PRI_FLAY"), opts({ next = false }), "shift"),
        "#showtooltip Mind Flay\n/stopmacro [channeling:Mind Flay]\n/cast [@mouseover,harm,nodead][harm,nodead] Mind Flay")
    W.eq(ns.Build(ns.Def("PRI_BLASTFLAY"), opts({ chan = false, next = false }), "shift"),
        "#showtooltip\n/cast Mind Blast\n/cast Mind Flay")
    -- every damage macro of the priest waits for Mind Flay
    W.eq(ns.Build(ns.Def("PRI_DEATH"), opts({ mouse = false }), "shift"),
        "#showtooltip Death\n/stopmacro [channeling:Mind Flay]\n/targetenemy [noexists][dead]\n/cast [harm,nodead] Death")
    W.eq(ns.Build(ns.Def("PRI_MB"), on(ns), "shift"),
        "#showtooltip\n/stopmacro [channeling:Mind Flay]\n/targetenemy [noexists][dead]\n/cast Mind Blast")
    for _, key in ipairs({ "PRI_PAIN", "PRI_PLAGUE", "PRI_EMBRACE", "PRI_DEATH", "PRI_MANABURN", "PRI_CHASTISE",
            "PRI_WAND", "PRI_BLAST", "PRI_MB", "PRI_OPENER" }) do
        W.eq(ns.Opt(key, "chan"), true, key .. " waits by default")
        assert(ns.Applies(ns.Def(key)).chan, key .. " has the option")
    end
    -- the Mind Flay channel is not known: nothing waits
    W.known[15407] = nil
    W.eq(ns.Build(ns.Def("PRI_MB"), opts({ next = false }), "shift"), "#showtooltip\n/cast Mind Blast")
end)

W.test("other classes: the damage macros may wait for their channels, off at first", function()
    Fake({ class = "MAGE", known = { 116, 5143, 10 }, names = { [116] = "Frostbolt", [5143] = "Arcane Missiles", [10] = "Blizzard" } })
    local ns = Load()
    W.eq(ns.Opt("MAG_FROSTBOLT", "chan"), false, "off at first")
    W.eq(ns.Opt("MAG_MISSILES", "chan"), true, "a channel's own macro waits for itself as before")
    W.eq(ns.Build(ns.Def("MAG_FROSTBOLT"), opts({ mouse = false, next = false }), "shift"),
        "#showtooltip Frostbolt\n/stopmacro [channeling:Arcane Missiles/Blizzard]\n/cast [harm,nodead] Frostbolt")
    ns.SetOpt("MAG_FROSTBOLT", "chan", true)
    W.eq(ns.Opt("MAG_FROSTBOLT", "chan"), true, "the player turns it on")
end)

W.test("next target: a dead target goes and the nearest enemy comes, on by default", function()
    Fake({ class = "PRIEST", known = { 589, 2061 }, names = { [589] = "Pain", [2061] = "Flash" } })
    local ns = Load()
    W.eq(ns.General("next"), true, "on at first")
    assert(ns.BodyOf(ns.Def("PRI_PAIN")):find("/targetenemy [noexists][dead]", 1, true))
    assert(not ns.BodyOf(ns.Def("PRI_FLASH")):find("targetenemy", 1, true), "a heal keeps its target")
    ns.SetPref("next", false)
    assert(not ns.BodyOf(ns.Def("PRI_PAIN")):find("targetenemy", 1, true), "the general switch")
    ns.SetOpt("PRI_PAIN", "next", true)
    assert(ns.BodyOf(ns.Def("PRI_PAIN")):find("targetenemy", 1, true), "a macro's own value")
end)

W.test("whole-line options: attack, focus line, form", function()
    Fake({ class = "WARRIOR", known = { 7386 }, names = { [7386] = "Sunder" } })
    local ns = Load()
    W.eq(ns.Build(ns.Def("WAR_SUNDER"), on(ns), "shift"),
        "#showtooltip Sunder\n/startattack [harm,nodead]\n/cast [@mouseover,harm,nodead][harm,nodead] Sunder")
    W.eq(ns.Build(ns.Def("WAR_SUNDER"), opts({ attack = false }), "shift"),
        "#showtooltip Sunder\n/cast [@mouseover,harm,nodead][harm,nodead] Sunder")
end)

W.test("stance numbers come from the game's form bar", function()
    Fake({ class = "DRUID", known = { 5487, 768 }, forms = { 5487, 1066, 768 }, names = { [768] = "Cat" } })
    local ns = Load()
    W.eq(ns.Build(ns.Def("DRU_CAT"), opts({ shift = false }), "shift"), "#showtooltip Cat\n/cancelform [form:3]\n/cast [noform:3] Cat")
end)

W.test("castsequence keeps the known spells only", function()
    Fake({ class = "WARLOCK", known = { 348, 172 }, names = { [348] = "Immolate", [172] = "Corruption", [5019] = "Shoot" } })
    local ns = Load()
    W.eq(ns.Build(ns.Def("WLK_DOTS"), opts({ pet = false }), "shift"),
        "#showtooltip\n/castsequence reset=target Immolate, Corruption")
end)

W.test("the best item in the bags, else the one the character makes", function()
    Fake({ class = "MAGE", known = { 759, 3552 } })
    local ns = Load()
    local body = ns.Build(ns.Def("MAG_GEM"), on(ns), "shift")
    assert(body:find("/use item:5513", 1, true), body)
    W.items[5514] = 1
    body = ns.Build(ns.Def("MAG_GEM"), on(ns), "shift")
    assert(body:find("/use item:5514", 1, true), body)
end)

W.test("feed pet takes the food the pet eats that makes it fully happy, the lowest such first", function()
    local names = { [6991] = "Feed Pet", [883] = "Call Pet", [982] = "Revive Pet" }
    Fake({ class = "HUNTER", known = { 6991, 883, 982 }, names = names,
        pet = { level = 40, eats = { [2] = true, [3] = true, [4] = true, [5] = true } },
        items = { [1] = 5, [2] = 3, [3] = 2, [4] = 1, [5] = 9 },
        itemLevels = { [1] = 35, [2] = 45, [3] = 29, [4] = 35, [5] = 15 } })
    local ns = Load()
    local body = ns.Build(ns.Def("HUN_FEED"), on(ns), "shift")
    -- 1 the pet does not eat; 4 (35) is the lowest that still makes it fully happy; 3 and 5 are too low
    W.eq(body, "#showtooltip\n/cast [@pet,dead] Revive Pet; [nopet] Call Pet; Feed Pet\n"
        .. "/use [@pet,exists,nodead,nocombat] item:4")
    -- without food it eats fully, the highest level it eats; the last one sits in the reagent bag
    W.items[4], W.items[3], W.items[2] = 0, 0, 0
    W.pet.level = 60
    body = ns.Build(ns.Def("HUN_FEED"), on(ns), "shift")
    assert(body:find("item:5", 1, true), body)
    -- with the pet away the macro keeps its food; with none the line goes and Feed Pet stays
    W.pet = nil
    body = ns.Build(ns.Def("HUN_FEED"), on(ns), "shift")
    assert(body:find("item:5", 1, true), body)
    W.items[5] = 0
    body = ns.Build(ns.Def("HUN_FEED"), on(ns), "shift")
    W.eq(body, "#showtooltip\n/cast [@pet,dead] Revive Pet; [nopet] Call Pet; Feed Pet")
end)

W.test("feed pet waits for a food level the client still loads", function()
    Fake({ class = "HUNTER", known = { 6991, 883, 982 }, pet = { level = 20, eats = { [7] = true } },
        items = { [7] = 4 } })
    local ns = Load()
    W.eq(ns.PetFood(), nil)
    assert(ns.petWait, "a food without a level waits")
    W.itemLevels[7] = 15
    W.eq(ns.PetFood(), 7)
    assert(not ns.petWait)
end)

W.test("names are cut to 16 bytes without splitting a letter", function()
    Fake({})
    local ns = Load()
    W.eq(ns.Cut("Камень возвращения"), "Камень в")
    W.eq(ns.Cut("Short"), "Short")
    W.eq(#ns.Cut(("ж"):rep(20)), 16)
end)

W.test("a macro for each trinket, apart from the one for both", function()
    for _, locale in ipairs({ "enUS", "deDE", "esES", "frFR", "plPL", "ptBR", "ruRU", "zhCN" }) do
        Fake({ class = "ROGUE", locale = locale })
        local ns = Load()
        W.eq(ns.BodyOf(ns.Def("ALL_TRINKETS")), "#showtooltip\n/use 13\n/use 14")
        W.eq(ns.BodyOf(ns.Def("ALL_TRINKET1")), "#showtooltip\n/use 13")
        W.eq(ns.BodyOf(ns.Def("ALL_TRINKET2")), "#showtooltip\n/use 14")
        -- the three get three names, each with its number, in every language
        ns.SetOn("ALL_TRINKETS", true) ns.SetOn("ALL_TRINKET1", true) ns.SetOn("ALL_TRINKET2", true)
        local made = ns.cdb.made
        local one, two, both = made.ALL_TRINKET1.name, made.ALL_TRINKET2.name, made.ALL_TRINKETS.name
        assert(one ~= two and one ~= both and two ~= both, locale .. ": " .. one .. ", " .. two .. ", " .. both)
        assert(one:find(" 1$") and two:find(" 2$"), locale .. ": " .. one .. ", " .. two)
        assert(#one <= ns.MAX_NAME and #two <= ns.MAX_NAME, locale)
        W.eq(W.Macro(one).body, "#showtooltip\n/use 13")
        W.eq(W.Macro(two).body, "#showtooltip\n/use 14")
    end
    -- auto-add never takes them: they are the player's choice
    Fake({ class = "ROGUE" })
    local ns = Load()
    assert(not ns.cdb.made.ALL_TRINKET1 and not ns.cdb.made.ALL_TRINKET2, "not made by themselves")
    -- the row shows the worn trinket's own icon, else a fixed one
    assert(ns.Icon(ns.Def("ALL_TRINKET1")) ~= ns.Icon(ns.Def("ALL_TRINKET2")), "two icons")
    GetInventoryItemTexture = function(_, slot) return "worn" .. slot end
    W.eq(ns.Icon(ns.Def("ALL_TRINKET1")), "worn13")
    W.eq(ns.Icon(ns.Def("ALL_TRINKET2")), "worn14")
    -- the card says which slot each one presses
    local seen = 0
    for _, info in ipairs(ns.View().list) do
        local note = info.def.note
        if note and info.key:find("TRINKET", 1, true) then
            local rows = ns.CardOf(info).rows
            W.eq(rows[#rows].hint, ns.L[note], info.key)
            seen = seen + 1
        end
    end
    W.eq(seen, 3, "the three trinket macros")
    W.eq(ns.Name("Аксессуар 1"), "Аксессу 1")
    W.eq(ns.Name("Trinket 2"), "Trinket 2")
end)

W.test("auto-add makes the role's macros once, with room left", function()
    Fake({ class = "PRIEST", known = { 589, 2944, 8092, 15407, 2061, 17, 1243 }, points = { 0, 0, 21 } })
    local ns = Load()
    assert(W.Macro("Spell 589"), "SW:P made for a shadow priest")
    assert(W.Macro("Spell 15407"), "Mind Flay made")
    assert(not W.Macro("Spell 2061"), "a heal is not for shadow")
    local n = #W.macros
    W.Fire("SPELLS_CHANGED"); W.Drain()
    W.eq(#W.macros, n, "nothing made twice")
    -- a deleted macro is turned off and not made again
    table.remove(W.macros, 1)
    W.Fire("UPDATE_MACROS"); W.Drain()
    W.eq(#W.macros, n - 1, "the deleted one stays away")
end)

W.test("auto-add leaves free slots and stops at its limit", function()
    local macros = {}
    for i = 1, 26 do macros[i] = { "Mine" .. i, "/say " .. i } end
    Fake({ class = "PRIEST", macros = macros, points = { 0, 0, 21 } })
    local ns = Load()
    for _, id in ipairs(allIds(ns)) do W.known[id] = true end
    W.Fire("SPELLS_CHANGED"); W.Drain()
    W.eq(#W.macros, 28, "two slots stay free")
    Fake({ class = "PRIEST", points = { 0, 0, 21 } })
    ns = Load()
    for _, id in ipairs(allIds(ns)) do W.known[id] = true end
    W.Fire("SPELLS_CHANGED"); W.Drain()
    assert(ns.Count() <= ns.AUTO_MAX, "at most " .. ns.AUTO_MAX)
end)

W.test("a macro the player edited is never written again", function()
    Fake({ class = "PRIEST", known = { 589 }, points = { 0, 0, 21 } })
    local ns = Load()
    local m = W.Macro("Spell 589")
    m.body = "/cast Mine"
    W.known[2944] = true
    ns.SetOpt("PRI_PAIN", "mouse", false)
    W.eq(m.body, "/cast Mine", "untouched")
    local info = ns.Info(ns.Def("PRI_PAIN"))
    assert(info.edited, "marked edited")
    -- and turning it off keeps it
    ns.SetOn("PRI_PAIN", false)
    assert(W.Macro("Spell 589"), "an edited macro is never deleted")
end)

W.test("a macro whose spells all wait for a condition names its spell, so the bar shows no question mark", function()
    Fake({ class = "HUNTER", known = { 1130, 1978, 883, 136 },
        names = { [1130] = "Hunter's Mark", [1978] = "Serpent Sting", [883] = "Call Pet", [136] = "Mend Pet" } })
    local ns = Load()
    W.eq(ns.Build(ns.Def("HUN_MARK"), fresh(ns, "HUN_MARK"), "shift"),
        "#showtooltip Hunter's Mark\n/cast [@mouseover,harm,nodead][harm,nodead] Hunter's Mark")
    local body = ns.Build(ns.Def("HUN_SERPENT"), on(ns), "shift")
    assert(body:find("^#showtooltip Serpent Sting\n"), body)
    -- a spell without a condition shows by itself
    body = ns.Build(ns.Def("HUN_MEND"), on(ns), "shift")
    assert(body:find("^#showtooltip\n"), body)
end)

W.test("pet follow, pet move to, and the shots send the pet in", function()
    Fake({ class = "HUNTER", known = { 883, 19434, 75 }, names = { [883] = "Call Pet", [19434] = "Aimed Shot", [75] = "Auto Shot" } })
    local ns = Load()
    W.eq(ns.Build(ns.Def("HUN_PETFOLLOW"), on(ns), "shift"), "#showtooltip\n/petfollow")
    W.eq(ns.Build(ns.Def("HUN_PETMOVE"), on(ns), "alt"), "#showtooltip\n/petmoveto [mod:alt,@cursor][]")
    W.eq(ns.Build(ns.Def("HUN_AIMED"), on(ns), "shift"),
        "#showtooltip\n/targetenemy [noexists][dead]\n/petattack [harm,nodead]\n/cast Aimed Shot\n/cast !Auto Shot")
    W.eq(ns.Build(ns.Def("HUN_AIMED"), opts({ pet = false, next = false }), "shift"), "#showtooltip\n/cast Aimed Shot\n/cast !Auto Shot")
    for _, key in ipairs({ "HUN_ARCANE", "HUN_AIMED", "HUN_MULTI", "HUN_AUTO", "HUN_HYBRID", "HUN_MELEE",
            "HUN_RAPID", "HUN_VOLLEY", "HUN_STINGSHOT" }) do
        assert(ns.Applies(ns.Def(key)).pet, key .. " has the pet switch")
    end
end)

W.test("Eagle Eye looks farther at the cursor on each press, and the key ends it", function()
    Fake({ class = "HUNTER", known = { 6197 }, names = { [6197] = "Eagle Eye" } })
    local ns = Load()
    W.eq(ns.Build(ns.Def("HUN_EAGLE"), on(ns), "shift"),
        "#showtooltip Eagle Eye\n/cast [mod:shift] Eagle Eye; [@cursor] !Eagle Eye")
    W.eq(ns.Build(ns.Def("HUN_EAGLE"), on(ns), "alt"),
        "#showtooltip Eagle Eye\n/cast [mod:alt] Eagle Eye; [@cursor] !Eagle Eye")
    assert(ns.Def("HUN_EAGLE").note == "N_EAGLE")
end)

W.test("the attack macro only starts the attack: melee, a hunter's shot, a wand", function()
    Fake({ class = "WARRIOR", known = {} })
    local ns = Load()
    local d = ns.Def("ALL_ATTACK")
    W.eq(ns.Build(d, on(ns), "shift"),
        "#showtooltip\n/targetenemy [noharm][dead]\n/startattack [@mouseover,harm,nodead][harm,nodead]")
    W.eq(ns.Build(d, function(o) return o ~= "mouse" end, "shift"),
        "#showtooltip\n/targetenemy [noharm][dead]\n/startattack [harm,nodead]")
    assert(not ns.Build(d, on(ns), "shift"):find("stopattack", 1, true), "never stops")
    W.eq(ns.BarIcon("ALL_ATTACK", ns.Build(d, on(ns), "shift")), "INV_Sword_04")
    W.eq(ns.Icon(d), "Interface\\Icons\\INV_Sword_04")
    assert(ns.Applies(d).mouse, "the mouseover setting applies")

    Fake({ class = "HUNTER", known = { 75 }, names = { [75] = "Auto Shot" } })
    ns = Load()
    d = ns.Def("ALL_ATTACK")
    local body = ns.Build(d, on(ns), "shift")
    W.eq(body, "#showtooltip Auto Shot\n/targetenemy [noharm][dead]\n"
        .. "/cast [@mouseover,harm,nodead][harm,nodead] !Auto Shot\n/startattack [@mouseover,harm,nodead][harm,nodead]")
    W.eq(ns.BarIcon("ALL_ATTACK", body), nil, "the shot shows its own picture")

    -- the wand classes get their wand macro instead, spammable with "!"
    for _, class in ipairs({ "PRIEST", "MAGE", "WARLOCK" }) do
        Fake({ class = class, known = { 5019 }, names = { [5019] = "Shoot" } })
        ns = Load()
        for _, info in ipairs(ns.View().list) do assert(info.key ~= "ALL_ATTACK", class .. " has no melee macro") end
        local key = ({ PRIEST = "PRI_WAND", MAGE = "MAG_WAND", WARLOCK = "WLK_WAND" })[class]
        W.eq(ns.Build(ns.Def(key), on(ns), "shift"), "#showtooltip Shoot\n/targetenemy [noharm][dead]\n"
            .. "/cast [@mouseover,harm,nodead][harm,nodead] !Shoot", key)
    end
end)

W.test("a macro that casts nothing gets its picture on the bar, also one made before", function()
    Fake({ class = "HUNTER", known = { 883 }, names = { [883] = "Call Pet" } })
    local ns = Load()
    ns.SetOn("HUN_PETFOLLOW", true)
    local m = W.Macro(ns.Name(ns.L.T_PET_FOLLOW))
    W.eq(m.icon, "Ability_Tracking")
    -- an older version made it with the question mark: the next write gives it the picture
    m.icon = ns.ICON
    ns.cdb.made.HUN_PETFOLLOW.icon = nil
    ns.SetPref("mod", "ctrl")
    W.eq(m.icon, "Ability_Tracking")
    -- a macro that casts a spell keeps the question mark, which shows that spell
    ns.SetOn("HUN_PETCALL", true)
    W.eq(W.Macro(ns.Name(ns.Label(ns.Def("HUN_PETCALL")))).icon, ns.ICON)
end)

-- 1.11.0: the class guides -----------------------------------------------------------------------

W.test("a druid's form button only goes into the form; leaving it and power shift are options, off at first", function()
    Fake({ class = "DRUID", known = { 5487, 768 }, forms = { 5487, 1066, 768 }, names = { [768] = "Cat", [5487] = "Bear" } })
    local ns = Load()
    W.eq(ns.Opt("DRU_BEAR", "leave"), false, "leave starts off")
    W.eq(ns.Opt("DRU_BEAR", "shift"), false, "power shift starts off")
    W.eq(ns.BodyOf(ns.Def("DRU_BEAR")), "#showtooltip Bear\n/cast [noform:1] Bear")
    W.eq(ns.BodyOf(ns.Def("DRU_CAT")), "#showtooltip Cat\n/cast [noform:3] Cat")
    ns.SetOpt("DRU_BEAR", "leave", true)
    W.eq(ns.BodyOf(ns.Def("DRU_BEAR")), "#showtooltip Bear\n/cancelform [form:1]\n/cast [noform:1] Bear")
    ns.SetOpt("DRU_BEAR", "leave", nil)
    ns.SetOpt("DRU_CAT", "shift", true)
    W.eq(ns.BodyOf(ns.Def("DRU_CAT")), "#showtooltip\n/cast Cat")
    local list = table.concat(ns.OptionsOf(ns.Info(ns.Def("DRU_CAT"))), ",")
    assert(list:find("leave", 1, true) and list:find("shift", 1, true), list)
end)

W.test("one button for the forms is Wrath's option: a strike in a form, the spell without one", function()
    Fake({ class = "DRUID", known = { 5487, 768, 5176, 6807, 1082 }, forms = { 5487, 1066, 768 },
           names = { [5176] = "Wrath", [6807] = "Maul", [1082] = "Claw" } })
    local ns = Load()
    W.eq(ns.BodyOf(ns.Def("DRU_WRATH")), "#showtooltip\n/targetenemy [noexists][dead]\n/cancelform\n/cast Wrath")
    ns.SetOpt("DRU_WRATH", "forms", true)
    W.eq(ns.BodyOf(ns.Def("DRU_WRATH")),
        "#showtooltip\n/targetenemy [noexists][dead]\n/startattack [form:1/3]\n/cast [form:1] Maul; [form:3] Claw; Wrath")
end)

W.test("a DoT or a taunt goes to the focus with the key held, and only while the focus is on", function()
    Fake({ class = "WARLOCK", known = { 172 }, names = { [172] = "Corruption" } })
    local ns = Load()
    local body = ns.Build(ns.Def("WLK_CORRUPTION"), opts({ next = false, chan = false }), "ctrl")
    W.eq(body, "#showtooltip Corruption\n/cast [mod:ctrl,@focus,harm,nodead][@mouseover,harm,nodead][harm,nodead] Corruption")
    body = ns.Build(ns.Def("WLK_CORRUPTION"), opts({ next = false, chan = false, focus = false }), "ctrl")
    W.eq(body, "#showtooltip Corruption\n/cast [@mouseover,harm,nodead][harm,nodead] Corruption")
    -- the card says what the key does, and it is one spell, not a second one on the key
    local rows = ns.CardOf(ns.Info(ns.Def("WLK_CORRUPTION"))).rows
    local hint
    for _, r in ipairs(rows) do if r.hint then hint = r.hint end end
    W.eq(hint, ns.L.FOCUS_KEY_HINT:format(ns.L.MOD_shift), "the hint")
    ns.SetOpt("WLK_CORRUPTION", "focus", false)
    rows = ns.CardOf(ns.Info(ns.Def("WLK_CORRUPTION"))).rows
    for _, r in ipairs(rows) do assert(not r.hint, "no hint without the focus") end
end)

W.test("Power Infusion: the unit under the mouse, the focus, the target, yourself", function()
    Fake({ class = "PRIEST", known = { 10060 }, names = { [10060] = "PI" } })
    local ns = Load()
    W.eq(ns.Build(ns.Def("PRI_INFUSION"), on(ns), "shift"),
        "#showtooltip\n/cast [@mouseover,help,nodead][@focus,help,nodead][help,nodead][@player] PI")
    W.eq(ns.Build(ns.Def("PRI_INFUSION"), opts({ focus = false }), "shift"),
        "#showtooltip\n/cast [@mouseover,help,nodead][help,nodead][@player] PI")
end)

W.test("a low rank on the key is the heal's option: that very rank, and only when it is known", function()
    Fake({ class = "PRIEST", known = { 2050, 2054, 2060 }, names = { [2060] = "Greater", [2054] = "Heal", [2050] = "Lesser" } })
    local ns = Load()
    W.eq(ns.Opt("PRI_HEAL", "low"), false, "off at first")
    local body = ns.BodyOf(ns.Def("PRI_HEAL"))
    assert(body:find("Greater; ", 1, true) and body:find(" Heal", 1, true) and not body:find("Rank", 1, true), body)
    ns.SetOpt("PRI_HEAL", "low", true)
    body = ns.BodyOf(ns.Def("PRI_HEAL"))
    assert(body:find("mod:shift] Greater(Rank 1); ", 1, true), body)
    assert(body:find("[@player] Greater", 1, true) and not body:find(" Heal", 1, true), body)
    -- a priest without Greater Heal keeps the plain heal
    W.known[2060] = nil
    body = ns.BodyOf(ns.Def("PRI_HEAL"))
    assert(body and body:find(" Heal", 1, true) and not body:find("Greater", 1, true), tostring(body))
end)

W.test("Charge stays in Defensive Stance only with Vanguard", function()
    Fake({ class = "WARRIOR", known = { 100, 2457, 71, 2458, 20252 }, forms = { 2457, 71, 2458 },
           names = { [100] = "Charge", [20252] = "Intercept", [2457] = "Battle", [2458] = "Berserker" } })
    local ns = Load()
    local body = ns.BodyOf(ns.Def("WAR_CHARGE"))
    assert(body:find("/cast [nocombat,stance:1] Charge; ", 1, true), body)
    W.known[1310317] = true
    body = ns.BodyOf(ns.Def("WAR_CHARGE"))
    assert(body:find("/cast [nocombat,stance:1/2] Charge; ", 1, true), body)
    local _, n = body:gsub("/cast", "")
    W.eq(n, 1, "one cast line")
end)

W.test("a rogue's poisons: the picked poison on a hand, the bags' best, and Pick Pocket as an option", function()
    Fake({ class = "ROGUE", known = { 1752, 921, 8676, 703 }, names = { [921] = "Pick Pocket", [8676] = "Ambush", [703] = "Garrote" } })
    local ns = Load()
    -- nothing in the bags: the lowest poison stands in, so the macro is whole
    W.eq(ns.BodyOf(ns.Def("ROG_POISON_MH")), "#showtooltip\n/use item:6947\n/use 16")
    W.items[8926] = 3
    W.eq(ns.BodyOf(ns.Def("ROG_POISON_MH")), "#showtooltip\n/use item:8926\n/use 16")
    ns.SetPick("ROG_POISON_OH", 4)
    W.eq(ns.BodyOf(ns.Def("ROG_POISON_OH")), "#showtooltip\n/use item:3775\n/use 17")
    local name = ns.PickLabel(ns.Def("ROG_POISON_OH").picks[4])
    W.eq(name, ns.L.P_CRIPPLING, "a pick of items has its own name")
    W.eq(ns.Name(ns.Label(ns.Def("ROG_POISON_MH"))) ~= ns.Name(ns.Label(ns.Def("ROG_POISON_OH"))), true, "two names")
    -- Pick Pocket first: off until the player asks for it, and it never names the macro
    local body = ns.BodyOf(ns.Def("ROG_GARROTE"))
    assert(not body:find("Pick Pocket", 1, true), body)
    ns.SetOpt("ROG_GARROTE", "pp", true)
    body = ns.BodyOf(ns.Def("ROG_GARROTE"))
    assert(body:find("\n/cast [stealth] Pick Pocket\n", 1, true), body)
    assert(not body:find("#showtooltip Pick", 1, true), body)
end)

W.test("the poison and dummy macro names differ in every language", function()
    Fake({ class = "ROGUE" })
    local ns = Load()
    for lang, t in pairs(ns.T) do
        assert(ns.Name(t.T_POISON_MH) ~= ns.Name(t.T_POISON_OH), lang)
    end
end)

W.test("a paladin's target dummy: the item at the cursor, targeted by its name, then the blessing", function()
    Fake({ class = "PALADIN", known = { 1022 }, names = { [1022] = "BoP" }, itemNames = { [4392] = "Advanced Target Dummy" },
           items = { [4392] = 2 } })
    local ns = Load()
    W.eq(ns.BodyOf(ns.Def("PAL_DUMMY")), "#showtooltip BoP\n/use [@cursor] item:4392\n/cleartarget\n/target Advanced Target Dummy\n"
        .. "/stopmacro [noexists][dead]\n/cast [@target] BoP")
end)

W.test("no macro of any class has /stopcasting", function()
    for _, class in ipairs(CLASSES) do
        Fake({ class = class })
        local ns = Load()
        for _, d in ipairs(ns.Defs()) do assert(not d.text:find("stopcasting", 1, true), d.key) end
    end
end)

W.test("an option change rewrites our macro", function()
    Fake({ class = "PRIEST", known = { 589 }, points = { 0, 0, 21 } })
    local ns = Load()
    ns.SetOpt("PRI_PAIN", "mouse", false)
    W.eq(W.Macro("Spell 589").body, "#showtooltip Spell 589\n/targetenemy [noexists][dead]\n/cast [mod:shift,@focus,harm,nodead][harm,nodead] Spell 589")
    ns.SetPref("mod", "ctrl")
    ns.SetOn("PRI_PAIN", false)
    W.eq(W.Macro("Spell 589"), nil, "turned off deletes ours")
end)

W.test("nothing is written in combat; it waits for the end", function()
    Fake({ class = "PRIEST", known = { 589 }, points = { 0, 0, 21 } })
    local ns = Load()
    W.combat = true
    W.known[2944] = true
    W.Fire("SPELLS_CHANGED"); W.Drain()
    ns.SetOpt("PRI_PAIN", "mouse", false)
    ns.SetOn("PRI_PAIN", false)
    assert(W.Macro("Spell 589"), "still there in combat")
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    W.eq(W.Macro("Spell 589"), nil, "deleted after the fight")
    assert(W.Macro("Spell 2944"), "the new one made after the fight")
end)

W.test("nothing before the game gave the macros", function()
    Fake({ class = "PRIEST", known = { 589 }, points = { 0, 0, 21 } })
    local ns = W.Load("Gulli-SimpleMacros", { "Locales.lua", "Data.lua", "Core.lua", "Skin.lua", "UI.lua" })
    W.Fire("PLAYER_LOGIN"); W.Drain()
    W.eq(#W.macros, 0, "waits for the world")
    W.Fire("PLAYER_ENTERING_WORLD"); W.Drain()
    assert(#W.macros > 0, "made then")
    assert(ns.Count() > 0)
end)

local FILES = { "Locales.lua", "Data.lua", "Core.lua", "Skin.lua", "UI.lua" }

W.test("macros the game has not loaded yet are not taken for deleted", function()
    local made = { PRI_PAIN = { name = "Spell 589", body = "/cast old" } }
    Fake({ class = "PRIEST", known = { 589 }, points = { 0, 0, 21 }, macros = { { "Spell 589", "/cast old" } },
           cdb = { on = { PRI_PAIN = true }, seen = { PRI_PAIN = true }, made = made } })
    W.unloaded = true
    local ns = W.Load("Gulli-SimpleMacros", FILES)
    W.Fire("PLAYER_ENTERING_WORLD"); W.RunTimers()
    W.eq(ns.cdb.on.PRI_PAIN, true, "still on")
    assert(ns.cdb.made.PRI_PAIN, "still ours")
    W.eq(W.writes, 0, "nothing written meanwhile")
    W.unloaded = nil
    W.Fire("UPDATE_MACROS"); W.Drain()
    local same = 0
    for _, m in ipairs(W.macros) do if m.name:find("Spell 589", 1, true) then same = same + 1 end end
    W.eq(same, 1, "no second one")
    assert(W.macros[1].body ~= "/cast old", "brought up to date")
    -- the player really deleted them all in another session: that shows after a while
    Fake({ class = "PRIEST", known = { 589 }, points = { 0, 0, 21 },
           cdb = { on = { PRI_PAIN = true }, seen = { PRI_PAIN = true }, made = { PRI_PAIN = { name = "Spell 589", body = "x" } } } })
    ns = Load()
    W.eq(ns.cdb.on.PRI_PAIN, false, "off after the wait")
    W.eq(W.Macro("Spell 589"), nil)
    W.unloaded = nil
end)

W.test("a general macro of the same name is never taken for ours", function()
    Fake({ class = "PRIEST", known = { 589 }, points = { 0, 0, 21 } })
    local ns = Load()
    W.general = { { name = "Spell 589", body = "/say general" } }
    ns.SetOpt("PRI_PAIN", "mouse", false)
    local idx, edited = ns.Find("PRI_PAIN")
    W.eq(idx, 121, "the character's own")
    W.eq(edited, false, "and not changed by the player")
    assert(not W.Macro("Spell 589").body:find("mouseover", 1, true), "ours is written")
    W.eq(W.general[1].body, "/say general")
end)

W.test("while the player types in the game's macro window nothing moves the list", function()
    Fake({ class = "PRIEST", known = { 589 }, points = { 0, 0, 21 } })
    local ns = Load()
    local n, writes = #W.macros, W.writes
    local shown, hide = true, nil
    MacroFrame = { textChanged = true, IsShown = function() return shown end,
                   HookScript = function(_, what, fn) W.eq(what, "OnHide"); hide = fn end }
    W.known[2944] = true
    W.Fire("SPELLS_CHANGED"); W.Drain()
    ns.SetOn("PRI_PAIN", false)
    W.eq(#W.macros, n); W.eq(W.writes, writes, "waits")
    -- the window closes: what waited is done
    shown = false
    hide(); W.Drain()
    W.eq(W.Macro("Spell 589"), nil, "turned off then")
    assert(W.Macro("Spell 2944"), "made then")
    -- an open window with nothing typed holds nothing back
    shown, MacroFrame.textChanged = true, nil
    ns.SetOn("PRI_PAIN", true)
    assert(W.Macro("Spell 589"), "made at once")
    MacroFrame = nil
end)

W.test("a spell the book only lists to learn is not known", function()
    Fake({ class = "PRIEST", known = { 589 }, future = { [2944] = true }, points = { 0, 0, 21 } })
    C_Spell.GetSpellInfo = function(name) return { spellID = tonumber(name:match("%d+")), name = name } end
    local ns = Load()
    W.eq(ns.Known(589), true)
    W.eq(ns.Known(2944), false)
    W.eq(ns.KnownRank(2944), false)
    assert(not W.Macro("Spell 2944"), "no macro for it")
end)

W.test("the attack macro gives its picture back once it casts", function()
    Fake({ class = "PRIEST", known = { 589 }, points = { 0, 0, 21 } })
    local ns = Load()
    ns.SetOn("PRI_PAIN", true)
    local m = W.Macro("Spell 589")
    m.icon, ns.cdb.made.PRI_PAIN.icon = "INV_Sword_04", "INV_Sword_04"
    ns.SetOpt("PRI_PAIN", "mouse", false)
    W.eq(m.icon, ns.ICON)
end)

W.test("a broken save loses only what is broken", function()
    Fake({ class = "PRIEST", known = { 589 }, points = { 0, 0, 21 },
           cdb = { on = 5, seen = "x", optsV = 2, petFood = "meat",
                   made = { PRI_PAIN = true, PRI_FLASH = { name = 7 }, PRI_X = { name = "a" } },
                   opts = { PRI_PAIN = "no", PRI_FLASH = { mouse = "yes", mod = {} } },
                   picks = { PRI_FOCUS = {}, PRI_PAIN = "2" } } })
    local ns = Load()
    W.eq(type(ns.cdb.on), "table"); W.eq(type(ns.cdb.seen), "table")
    W.eq(ns.cdb.made.PRI_FLASH, nil); W.eq(ns.cdb.made.PRI_X, nil)
    W.eq(ns.cdb.opts.PRI_PAIN, nil); W.eq(ns.cdb.petFood, nil)
    W.eq(next(ns.cdb.picks), nil)
    assert(W.Macro("Spell 589"), "and the macros are made")
    ns.Toggle(); ns.ClearOwn()
end)

W.test("a paused module writes nothing", function()
    Fake({ class = "PRIEST", known = { 589 }, points = { 0, 0, 21 } })
    GulliToolkit = { Register = function(info) W.info = info end }
    local ns = W.Load("Gulli-SimpleMacros", { "Locales.lua", "Data.lua", "Core.lua", "Skin.lua", "UI.lua" })
    W.info.pause(true)
    W.Fire("PLAYER_ENTERING_WORLD"); W.Drain()
    W.eq(#W.macros, 0, "paused")
    W.info.pause(false); W.Drain()
    assert(#W.macros > 0, "runs again")
    assert(W.info.summary():find("%d"), "summary")
    GulliToolkit = nil
    assert(ns.Count() > 0)
end)

W.test("the faction's teleports only", function()
    Fake({ class = "MAGE", faction = "Horde" })
    local ns = Load()
    for _, d in ipairs(ns.Defs()) do assert(d.faction ~= "A", d.key) end
end)

W.test("the missing check names spells the client lacks", function()
    Fake({ class = "PRIEST", unknownNames = { [589] = true } })
    local ns = Load()
    local m = table.concat(ns.Missing(), " ")
    assert(m:find("PRI_PAIN:589", 1, true), m)
end)

-- The window --------------------------------------------------------------------------------

-- A character who knows every spell of the templates.
local FORMS = { WARRIOR = { 2457, 71, 2458 }, DRUID = { 9634, 1066, 768, 783 }, ROGUE = { 1784 }, PRIEST = { 15473 } }
local function knowAll(class, spec)
    spec = spec or {}
    spec.class, spec.forms = class, FORMS[class]
    Fake(spec)
    local ns = Load()
    for _, id in ipairs(allIds(ns)) do W.known[id] = true end
    ns.Sync()
    return ns
end
local function keysOf(list)
    local set = {}
    for _, info in ipairs(list) do set[info.key] = info end
    return set
end

W.test("the list: the kinds as blocks in their order, a learned macro before one that is not", function()
    Fake({ class = "PRIEST", known = { 589, 15407, 2061, 139, 17 }, points = { 0, 0, 21 } })
    local ns = Load()
    local view = ns.View()
    local at, last = {}, 0
    for i, kind in ipairs(ns.KINDS) do at[kind] = i end
    local n = 0
    for _, b in ipairs(view.blocks) do
        assert(at[b.kind] > last, "kinds in order")
        last = at[b.kind]
        local locked
        for _, info in ipairs(b.items) do
            W.eq(info.def.kind, b.kind, "kind of " .. info.key)
            if info.why == "unknown" then locked = true else assert(not locked, info.key .. " after a locked one") end
            n = n + 1
        end
    end
    W.eq(n, #view.list, "the list is the blocks in a row")
    W.eq(n, #ns.Defs(), "every macro of the class")
    W.eq(view.total, n, "total")
    local sum = 0
    for _, c in pairs(view.counts) do sum = sum + c end
    W.eq(sum, view.total, "the kind counts add up")
end)

W.test("the state filter: on, off, not learned, changed by the player", function()
    Fake({ class = "PRIEST", known = { 589, 15407, 2061, 139, 17 }, points = { 0, 0, 21 } })
    local ns = Load()
    assert(ns.cdb.made.PRI_PAIN, "auto-add made it")
    W.Macro(ns.cdb.made.PRI_PAIN.name).body = "/dance"
    local total = #ns.View({ state = "all" }).list
    local seen = 0
    for _, state in ipairs({ "on", "off", "lock" }) do
        local list = ns.View({ state = state }).list
        assert(#list > 0, state .. " has macros")
        for _, info in ipairs(list) do
            if state == "on" then assert(info.on, info.key .. " is on") end
            if state == "off" then assert(not info.on and info.why ~= "unknown", info.key .. " is off and learned") end
            if state == "lock" then W.eq(ns.StateOf(info), "lock", info.key) end
        end
        seen = seen + #list
    end
    W.eq(seen, total, "on, off and not learned are the whole list")
    local edit = ns.View({ state = "edit" }).list
    W.eq(#edit, 1, "one changed macro")
    W.eq(edit[1].key, "PRI_PAIN", "the changed one")
    W.eq(ns.StateOf(edit[1]), "edit", "its state")
    W.eq(ns.CardOf(edit[1]).body, "/dance", "the card shows the player's text")
end)

W.test("the role filter keeps the role's macros, and a class has only its own roles", function()
    local ns = knowAll("PRIEST")
    W.eq(table.concat(ns.ClassRoles("PRIEST"), ""), "hd", "priest roles")
    W.eq(table.concat(ns.ClassRoles("DRUID"), ""), "thd", "druid roles")
    W.eq(#ns.ClassRoles("ROGUE"), 1, "a rogue has one role")
    local heal = keysOf(ns.View({ role = "h" }).list)
    assert(heal.PRI_FLASH and heal.ALL_FOCUS, "healing macros and the ones for every role")
    assert(not heal.PRI_PAIN, "no damage macro")
    local dmg = keysOf(ns.View({ role = "d" }).list)
    assert(dmg.PRI_PAIN and not dmg.PRI_FLASH, "damage only")
end)

W.test("a kind is chosen from the chips: the counts keep every kind", function()
    local ns = knowAll("PRIEST")
    local all = ns.View({})
    local one = ns.View({ kind = "h" })
    W.eq(#one.blocks, 1, "one block")
    W.eq(one.blocks[1].kind, "h", "the chosen kind")
    W.eq(one.total, all.total, "All keeps its number")
    for kind, c in pairs(all.counts) do W.eq(one.counts[kind], c, "count of " .. kind) end
end)

W.test("the search finds a macro by a spell inside it, Cyrillic in any case", function()
    Fake({ class = "PRIEST", known = { 8092, 15407, 589 },
           names = { [8092] = "Взрыв разума", [15407] = "Пытка разума", [589] = "Слово Тьмы: Боль" } })
    local ns = Load()
    local hit = keysOf(ns.View({ find = "  ВЗРЫВ " }).list)
    assert(hit.PRI_BLAST, "by its own name")
    assert(hit.PRI_BLASTFLAY, "by a spell inside a macro with a title")
    assert(not hit.PRI_PAIN, "another macro stays out")
    W.eq(#ns.View({ find = "no such spell" }).list, 0, "no hit")
    W.eq(ns.Fold("ЁЖ Мана"), "ёж мана", "Cyrillic to lower case")
end)

W.test("another class is only looked at: nothing is saved or made", function()
    local ns = knowAll("PRIEST")
    local writes, macros = W.writes, #W.macros
    ns.SetFilter("kind", "h")
    ns.SetView("DRUID")
    assert(ns.Foreign(), "looking at another class")
    W.eq(ns.filter.kind, nil, "the kind filter is the class's own")
    local view = ns.View()
    assert(#view.list > 20, "the druid's macros")
    for _, info in ipairs(view.list) do
        W.eq(ns.StateOf(info), "view", info.key)
        assert(info.body, info.key .. " shows what it would be")
        assert(not info.on and not info.made, info.key)
    end
    -- a state filter never hides another class's macros
    W.eq(#ns.View({ state = "on" }).list, #view.list, "the state filter is for the own class")
    ns.SetOn("DRU_REJUV", true)
    ns.SetOpt("DRU_REJUV", "mouse", false)
    ns.SetPick("DRU_REJUV", 2)
    W.eq(ns.cdb.on.DRU_REJUV, nil, "not turned on")
    W.eq(ns.cdb.opts.DRU_REJUV, nil, "no option saved")
    W.eq(ns.cdb.picks.DRU_REJUV, nil, "no pick saved")
    W.eq(W.writes, writes, "no macro written")
    W.eq(#W.macros, macros, "no macro made")
    ns.SetView("PRIEST")
    assert(not ns.Foreign(), "back to the own class")
    W.eq(ns.StateOf(ns.View().list[1]) ~= "view", true, "own macros again")
end)

W.test("the card's keys: a press, a modifier, a focus macro and a sequence", function()
    local ns = knowAll("PRIEST", { names = { [8092] = "Mind Blast", [15407] = "Mind Flay", [15487] = "Silence", [589] = "Pain" } })
    local function card(key)
        for _, info in ipairs(ns.Infos()) do if info.key == key then return ns.CardOf(info), info end end
    end
    local flay = card("PRI_FLAY")
    W.eq(#flay.rows, 1, "one key")
    W.eq(flay.rows[1].cap, "press", "a plain press")
    W.eq(flay.rows[1].name, "Mind Flay", "its spell")
    assert(flay.len > 0 and flay.len <= ns.MAX_BODY, "the length")
    local both = card("PRI_BLASTFLAY")
    W.eq(both.rows[1].cap, "press", "the press first")
    W.eq(both.rows[2].cap, "", "one more spell of the same press")
    local blast = card("PRI_BLAST")
    W.eq(blast.rows[1].cap, "press", "the press")
    W.eq(blast.rows[2].cap, ns.db.mod, "then the modifier")
    local sil = card("PRI_SILENCE")
    W.eq(sil.rows[1].cap, "press", "a focus macro is one press")
    assert(sil.rows[#sil.rows].hint, "with the line about the focus")
    assert(sil.rows[#sil.rows].hint:find(ns.L["MOD_" .. ns.db.mod], 1, true), "that names the modifier")
    local seq, info = card("PRI_OPENER")
    assert(seq.seq, "a sequence")
    for i, r in ipairs(seq.rows) do W.eq(r.step, i, "step " .. i) end
    assert(#ns.Extras(info) <= 3, "at most three more icons on its row")
end)

W.test("a macro that is not learned shows what it will be", function()
    Fake({ class = "PRIEST", known = { 589 }, names = { [15407] = "Mind Flay" } })
    local ns = Load()
    local info
    for _, i in ipairs(ns.Infos()) do if i.key == "PRI_FLAY" then info = i end end
    W.eq(ns.StateOf(info), "lock", "not learned")
    assert(not info.body, "no macro to make")
    local card = ns.CardOf(info)
    assert(card.body and card.body:find("Mind Flay", 1, true), "the card shows its text")
    W.eq(card.rows[1].name, "Mind Flay", "and its key")
end)

W.test("the chosen macro: never empty, and it follows the list", function()
    local ns = knowAll("PRIEST")
    local view = ns.View()
    local first = ns.Chosen(view)
    assert(first and first.on, "the first macro that is on")
    ns.Select("PRI_LEVITATE")
    W.eq(ns.Chosen(ns.View()).key, "PRI_LEVITATE", "the chosen one")
    -- a filter that hides it picks from what shows
    local dmg = ns.View({ kind = "x" })
    W.eq(ns.Chosen(dmg).def.kind, "x", "one of the list")
    -- an empty list keeps the last one
    local key = ns.sel.PRIEST
    W.eq(ns.Chosen(ns.View({ find = "no such spell" })).key, key, "the card stays")
    ns.SetView("MAGE")
    assert(ns.Chosen(ns.View()), "another class has its own choice")
    W.eq(ns.sel.PRIEST, key, "and the own one is kept")
end)

W.test("two columns of blocks: as low as they can be, in order while they fit", function()
    Fake({})
    local ns = Load()
    local a, b, top = ns.SplitColumns({ 100, 100, 100, 100 }, 5, 472)
    W.eq(table.concat(a, ","), "1,2", "left")
    W.eq(table.concat(b, ","), "3,4", "right")
    W.eq(top, 205, "height")
    a, b, top = ns.SplitColumns({ 300, 60, 60, 60, 60 }, 5, 472)
    W.eq(table.concat(a, ","), "1", "the tall block alone")
    W.eq(top, 300, "height")
    a, b = ns.SplitColumns({ 50 }, 5, 472)
    W.eq(#a, 1, "one block left")
    W.eq(#b, 0, "nothing right")
    -- out of order only when order does not fit
    a, b, top = ns.SplitColumns({ 300, 300, 100, 100 }, 5, 472)
    W.eq(#a, 2, "a tall and a low block left")
    W.eq(#b, 2, "and right")
    W.eq(top, 405, "height")
end)

W.test("every class's list fits the window, and every macro's keys and options its card", function()
    for _, class in ipairs(CLASSES) do
        local ns = knowAll(class)
        for _, look in ipairs(CLASSES) do
            ns.SetView(look)
            local view = ns.View()
            local places, height, row = ns.Place(view.blocks)
            W.eq(#places, #view.blocks, "a place per block")
            assert(height <= ns.ROWS_H, look .. " needs " .. height)
            -- rows grow lower only as far as a touch still hits them
            assert(row >= 18 and row <= 20, look .. " rows " .. tostring(row))
            if class == look and os.getenv("ROWS") then io.write(look, " rows ", row, " height ", height, "\n") end
            for _, p in ipairs(places) do
                assert(p.y + p.h <= ns.ROWS_H, look .. " " .. p.block.kind .. " ends at " .. (p.y + p.h))
            end
            for _, info in ipairs(view.list) do
                assert(ns.CardNeed(info) <= ns.ZONE_H, info.key .. " needs " .. ns.CardNeed(info))
            end
            -- one kind alone: its rows in two columns
            for _, b in ipairs(view.blocks) do
                local one, h = ns.Place({ b })
                W.eq(one[1].cols, 2, "two columns")
                assert(one[1].per * 2 >= #b.items and h <= ns.ROWS_H, b.kind)
            end
        end
    end
end)

W.test("the window builds and repaints in every state", function()
    for _, class in ipairs({ "PRIEST", "DRUID", "ROGUE" }) do
        local ns = knowAll(class)
        ns.Toggle()
        local frame, ui = ns.Parts()
        assert(frame and ui.list and ui.card and ui.chips and ui.gear, "the parts")
        assert(not ui.global, "the settings are built when they first show")
        for _, look in ipairs(CLASSES) do ns.SetView(look) end
        ns.SetView(class)
        for _, state in ipairs(ns.STATES) do ns.SetFilter("state", state) end
        ns.SetFilter("state", "all")
        for _, kind in ipairs(ns.KINDS) do ns.SetFilter("kind", kind) end
        ns.SetFilter("kind", nil)
        for _, info in ipairs(ns.View().list) do
            ns.Select(info.key)
            W.eq(ui.chosen, info.key, "the card follows")
        end
        ui.page = 2
        ns.Refresh()
        ns.SetFilter("find", "no such spell")
        W.eq(#ui.view.list, 0, "an empty list")
        assert(ui.chosen, "the card keeps a macro")
        ns.SetFilter("find", "")
        W.combat = true
        ns.Refresh()
        W.combat = false
        -- the settings for all macros take the card's place
        ns.OpenSettings(true)
        assert(ui.global and ui.global:IsShown() and not ui.card:IsShown(), "the settings show")
        ns.SetPref("focus", false)
        ns.SetPref("focus", true)
        ns.OpenSettings()
        assert(ui.card:IsShown() and not ui.global:IsShown(), "and give the card back")
    end
end)

W.test("the card's lists set a macro's own value and the settings take them back", function()
    local ns = knowAll("PRIEST")
    ns.Toggle()
    local _, ui = ns.Parts()
    ns.SetOn("PRI_SILENCE", true)
    ns.Select("PRI_SILENCE")
    local rows = {}
    for _, r in ipairs(ui.card.srows) do if r:IsShown() then rows[r.opt] = r end end
    assert(rows.mod and rows.mouse and rows.focus, "the key, the mouseover and the focus")
    W.eq(#rows.mod.drop.items(), 1 + #ns.MODS, "general and every key")
    rows.mod.drop.items()[3].pick()
    W.eq(ns.OptOwn("PRI_SILENCE", "mod"), ns.MODS[2], "its own key")
    rows.mod.drop.items()[1].pick()
    W.eq(ns.OptOwn("PRI_SILENCE", "mod"), nil, "the general key again")
    local items = rows.focus.drop.items()
    W.eq(#items, 3, "general, on, off")
    assert(items[1].on and not items[2].on and not items[3].on, "it follows the general value")
    items[3].pick()
    W.eq(ns.OptOwn("PRI_SILENCE", "focus"), false, "its own now")
    -- without the focus its key means nothing: that row goes
    for _, r in ipairs(ui.card.srows) do assert(not r:IsShown() or r.opt ~= "mod", "no key row") end
    -- another class is only looked at: no lists
    ns.SetView("MAGE")
    for _, r in ipairs(ui.card.srows) do assert(not r:IsShown(), "no settings of another class") end
    ns.SetView("PRIEST")
    -- a click on a macro closes the settings
    ns.OpenSettings(true)
    W.eq(ns.OwnCount(), 1, "one macro with its own")
    ui.global.reset:GetScript("OnClick")(ui.global.reset)
    W.eq(ns.OwnCount(), 0, "reset")
    ui.list.rows[1]:GetScript("OnClick")(ui.list.rows[1])
    assert(ui.card:IsShown(), "the card is back")
end)

W.test("the row's switch makes and removes the macro", function()
    local ns = knowAll("PRIEST")
    ns.Toggle()
    assert(not ns.cdb.on.PRI_LEVITATE, "off at first")
    ns.SetOn("PRI_LEVITATE", true)
    local name = ns.cdb.made.PRI_LEVITATE.name
    assert(W.Macro(name), "made")
    W.eq(ns.StateOf(keysOf(ns.View().list).PRI_LEVITATE), "on", "on")
    ns.SetOn("PRI_LEVITATE", false)
    assert(not W.Macro(name), "removed")
end)

W.test("only a macro shows the macro tooltip", function()
    Fake({ class = "PRIEST", known = { 589, 15407 }, points = { 0, 0, 21 } })
    local ns = Load()
    local said, lines = {}, {}
    GameTooltip = { SetOwner = function() end, Show = function() end, AddLine = function(_, t) lines[#lines + 1] = t end,
                    SetText = function(_, t) assert(type(t) == "string", "SetText needs a text"); said[#said + 1] = t end }
    local view = ns.View()
    for _, b in ipairs(view.blocks) do ns.ShowTip({}, b) end
    W.eq(#said, 0, "a block's head is no macro")
    for _, info in ipairs(view.list) do ns.ShowTip({}, info) end
    W.eq(#said, #view.list, "every macro row shows its tooltip")
    local text = table.concat(lines, "\n")
    assert(text:find(ns.L.NOT_LEARNED:sub(2), 1, true), "a macro that is not learned says so")
    assert(text:find(ns.L.DRAG_TIP, 1, true), "a made macro can be dragged")
end)

W.finish()
