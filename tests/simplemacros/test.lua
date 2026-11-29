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
        if d.chan then ids[#ids + 1] = d.chan end
    end
    for _, list in pairs(ns.ITEMS) do for _, it in ipairs(list) do ids[#ids + 1] = it[2] end end
    return ids
end

local function on(ns) return function() return true end end
local function opts(t) return function(o) if t[o] == nil then return true end return t[o] end end

W.test("every language has every text", function()
    Fake({})
    W.CheckLocales(Load())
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
    W.eq(ns.Build(ns.Def("PRI_PAIN"), opts({ mouse = false }), "shift"), "#showtooltip\n/cast [harm,nodead] Pain")
    W.eq(ns.Build(ns.Def("PRI_SILENCE"), on(ns), "ctrl"),
        "#showtooltip\n/stopcasting\n/cast [mod:ctrl,harm,nodead][@focus,harm,nodead][harm,nodead] Silence")
    W.eq(ns.Build(ns.Def("PRI_SILENCE"), opts({ focus = false }), "ctrl"),
        "#showtooltip\n/stopcasting\n/cast [harm,nodead] Silence")
end)

W.test("alt on yourself goes with its switch and with Alt as the modifier", function()
    Fake({ class = "PRIEST", known = { 2061 }, names = { [2061] = "Flash" } })
    local ns = Load()
    local def = ns.Def("PRI_FLASH")
    assert(ns.Build(def, on(ns), "shift"):find("[mod:alt,@player]", 1, true))
    assert(not ns.Build(def, opts({ self = false }), "shift"):find("mod:alt", 1, true))
    assert(not ns.Build(def, on(ns), "alt"):find("mod:alt,@player", 1, true))
end)

W.test("do not clip the channel adds nochanneling to every cast", function()
    Fake({ class = "PRIEST", known = { 8092, 15407 }, names = { [8092] = "Mind Blast", [15407] = "Mind Flay" } })
    local ns = Load()
    W.eq(ns.Build(ns.Def("PRI_BLASTFLAY"), on(ns), "shift"),
        "#showtooltip\n/cast [nochanneling:Mind Flay] Mind Blast\n/cast [nochanneling:Mind Flay] Mind Flay")
    W.eq(ns.Build(ns.Def("PRI_FLAY"), on(ns), "shift"),
        "#showtooltip\n/cast [@mouseover,harm,nodead,nochanneling:Mind Flay][harm,nodead,nochanneling:Mind Flay] Mind Flay")
    W.eq(ns.Build(ns.Def("PRI_BLASTFLAY"), opts({ chan = false }), "shift"),
        "#showtooltip\n/cast Mind Blast\n/cast Mind Flay")
end)

W.test("whole-line options: attack, focus line, form", function()
    Fake({ class = "WARRIOR", known = { 7386 }, names = { [7386] = "Sunder" } })
    local ns = Load()
    W.eq(ns.Build(ns.Def("WAR_SUNDER"), on(ns), "shift"),
        "#showtooltip\n/startattack [harm,nodead]\n/cast [@mouseover,harm,nodead][harm,nodead] Sunder")
    W.eq(ns.Build(ns.Def("WAR_SUNDER"), opts({ attack = false }), "shift"),
        "#showtooltip\n/cast [@mouseover,harm,nodead][harm,nodead] Sunder")
end)

W.test("stance numbers come from the game's form bar", function()
    Fake({ class = "DRUID", known = { 5487, 768 }, forms = { 5487, 1066, 768 }, names = { [768] = "Cat" } })
    local ns = Load()
    W.eq(ns.Build(ns.Def("DRU_CAT"), on(ns), "shift"), "#showtooltip\n/cancelform [form:3]\n/cast [noform:3] Cat")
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

W.test("names are cut to 16 bytes without splitting a letter", function()
    Fake({})
    local ns = Load()
    W.eq(ns.Cut("Камень возвращения"), "Камень в")
    W.eq(ns.Cut("Short"), "Short")
    W.eq(#ns.Cut(("ж"):rep(20)), 16)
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

W.test("an option change rewrites our macro", function()
    Fake({ class = "PRIEST", known = { 589 }, points = { 0, 0, 21 } })
    local ns = Load()
    ns.SetOpt("PRI_PAIN", "mouse", false)
    W.eq(W.Macro("Spell 589").body, "#showtooltip\n/cast [harm,nodead] Spell 589")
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

W.test("the window lists the class and the gear opens options", function()
    Fake({ class = "PRIEST", known = { 589, 15407 }, points = { 0, 0, 21 } })
    local ns = Load()
    ns.Toggle()
    ns.tab = 2
    local rows = ns.Rows(2)
    assert(rows[1].head, "a head first")
    local n = #rows
    ns.open.PRI_FLAY = true
    rows = ns.Rows(2)
    local opt
    for _, r in ipairs(rows) do if r.opt == "chan" then opt = r end end
    assert(opt, "the channel option shows")
    W.eq(#rows, n + 2, "mouse and chan")
    ns.Refresh()
    local mine = ns.Rows(1)
    local any
    for _, r in ipairs(mine) do if r.key == "PRI_PAIN" then any = r end end
    assert(any and any.on, "my macros has it")
end)

W.test("the missing check names spells the client lacks", function()
    Fake({ class = "PRIEST", unknownNames = { [589] = true } })
    local ns = Load()
    local m = table.concat(ns.Missing(), " ")
    assert(m:find("PRI_PAIN:589", 1, true), m)
end)

W.test("a head row shows no macro tooltip", function()
    Fake({ class = "PRIEST", known = { 589, 15407 }, points = { 0, 0, 21 } })
    local ns = Load()
    local said = {}
    GameTooltip = { SetOwner = function() end, Show = function() end, AddLine = function() end,
                    SetText = function(_, t) assert(type(t) == "string", "SetText needs a text"); said[#said + 1] = t end }
    for tab = 1, 2 do
        for _, r in ipairs(ns.Rows(tab)) do ns.ShowTip({}, r) end
    end
    assert(#said > 0, "macro rows still show their tooltip")
end)

W.finish()
