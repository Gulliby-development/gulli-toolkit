-- Run from the repository root: lua5.1 tests/combat/test.lua
local W = dofile("tests/combat/wow.lua")
local test, eq = W.test, W.eq

local EVERY = setmetatable({}, { __index = function() return true end })
local RET = { class = "PALADIN", tree = 3, spells = EVERY }
local function with(base, more)
    local t = {}
    for k, v in pairs(base) do t[k] = v end
    for k, v in pairs(more or {}) do t[k] = v end
    return t
end
local function on(...)
    local db = {}
    for _, k in ipairs({ ... }) do db["show_" .. k] = true end
    return db
end
local function all()
    return on("next", "cooldowns", "debuffs", "procs", "power", "swing", "fight", "hawks", "tank", "boss", "trinkets", "weapons", "items", "range", "others", "cards", "totem")
end

test("every language has every text", function()
    Fake({})
    W.CheckLocales(Load())
end)

test("every frame starts hidden, and nothing is built for a hidden one", function()
    Fake(RET)
    local ns = Load()
    W.Fight()
    for _, o in ipairs(ns.FRAMES) do
        eq(ns.Shown(o.key), false, o.key)
        eq(ns.BuiltFrame(o.key), nil, o.key .. " is not built")
    end
    eq(#W.containers, 0)
end)

test("every frame has its name, its tip, its icon and a place", function()
    Fake({})
    local ns = Load()
    for _, o in ipairs(ns.FRAMES) do
        assert(ns.Text("FR_" .. o.key:upper()), o.key .. " name")
        assert(ns.Text("FR_" .. o.key:upper() .. "_TIP"), o.key .. " tip")
        assert(ns.OPT_ICON[o.key], o.key .. " icon")
        eq(#o.at, 4, o.key)
    end
end)

test("a broken save starts with the defaults", function()
    Fake(with(RET, { db = { scale = "big", at = { fight = { 1, 2 }, swing = "x", boss = { "abc", "abc", 0, 0 } }, cvars = 5, show_fight = "yes", combatOnly = {} },
                     cdb = { weapons = "sword", fight = "now", weaponKey = {} } }))
    local ns = Load()
    eq(ns.db.scale, 100)
    eq(ns.db.at.fight, nil)
    eq(ns.db.at.swing, nil)
    eq(ns.db.at.boss, nil)
    eq(ns.cdb.weaponKey, nil)
    eq(ns.db.show_fight, false)
    eq(ns.db.combatOnly, true)
    eq(ns.Gear.Set(1), nil)
end)

test("a whole fight with every answer hidden raises no error", function()
    for _, class in ipairs({ "PALADIN", "WARRIOR", "HUNTER", "PRIEST", "ROGUE", "DRUID", "SHAMAN", "MAGE", "WARLOCK" }) do
        for tree = 1, 3 do
            Fake({ class = class, tree = tree, hide = true, db = all(), target = { boss = true }, boss = true,
                   spells = setmetatable({}, { __index = function() return true end }),
                   worn = { [13] = 901, [14] = 902, [16] = 11, [17] = 12 },
                   cdb = { weapons = { { 11, 12 }, { 21 } } } })
            local ns = Load()
            W.Fight()
            for _, e in ipairs({ "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_USABLE", "PLAYER_TARGET_CHANGED", "PLAYER_TOTEM_UPDATE",
                                 "BAG_UPDATE_COOLDOWN", "PLAYER_EQUIPMENT_CHANGED" }) do W.Fire(e) end
            W.Fire("UNIT_POWER_FREQUENT", "player", "MANA")
            W.Fire("PLAYER_SWING", 3, 0)
            W.Fire("PLAYER_SWING", W.Hidden(), W.Hidden())
            W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", W.Hidden(), W.Hidden())
            W.Fire("ENCOUNTER_START", W.Hidden(), W.Hidden())
            for _, o in ipairs(ns.FRAMES) do ns.RefreshFrame(o.key) end
            W.Peace()
        end
    end
    eq(#(W.blocked or {}), 0)
end)

test("the fight timer counts, names the boss, stays a moment and goes", function()
    Fake({ db = on("fight") })
    local ns = Load()
    eq(ns.Fight.View(), nil)
    W.Fight()
    W.now = W.now + 75
    eq(ns.Fight.View().text, "1:15")
    W.Fire("ENCOUNTER_START", 1, "Onyxia")
    eq(ns.Fight.View().sub, "Onyxia")
    eq(ns.Fight.View().text, "0:00", "the boss has a time of its own")
    W.now = W.now + 3700
    eq(ns.Fight.View().text, "1:01:40")
    W.Peace()
    W.now = W.now + 2
    eq(ns.Fight.View().done, true)
    eq(ns.Fight.View().text, "1:01:40")
    W.now = W.now + 4
    eq(ns.Fight.View(), nil)
end)

test("a reload in a fight goes on counting", function()
    Fake({ db = on("fight"), cdb = { fight = 99940 }, combat = true })
    local ns = Load()
    eq(ns.Fight.View().text, "1:00")
end)

test("the pull countdown comes from the game, DBM and BigWigs, never in a fight", function()
    Fake({ db = on("fight") })
    local ns = Load()
    assert(W.prefixes:find("BigWigs"))
    W.Fire("START_PLAYER_COUNTDOWN", "guid", 10, 10)
    eq(ns.Fight.View().text, "10")
    W.now = W.now + 8
    eq(ns.Fight.View().now, true)
    W.Fire("CANCEL_PLAYER_COUNTDOWN")
    eq(ns.Fight.View(), nil)
    eq(ns.Fight.ReadPull("D5", "Bob\t1\tPT\t12\t249"), 12)
    eq(ns.Fight.ReadPull("BigWigs", "P^Pull^7"), 7)
    eq(ns.Fight.ReadPull("D5", "V\t3"), nil)
    W.Fire("START_PLAYER_COUNTDOWN", "guid", W.Hidden(), W.Hidden())
    eq(ns.Fight.View(), nil, "a hidden time starts nothing")
    W.Fire("CHAT_MSG_ADDON", "D5", "PT\t9", "WHISPER", "Stranger")
    eq(ns.Fight.View(), nil, "a stranger starts nothing")
    W.Fight()
    W.Fire("START_PLAYER_COUNTDOWN", "guid", 10, 10)
    eq(ns.Fight.View().pull, nil)
end)

test("a swing fills the line, a late one waits, and a seal leaves copies", function()
    Fake(with(RET, { db = on("swing") }))
    local ns = Load()
    W.Fight()
    W.Cast(20375)
    W.Fire("PLAYER_SWING", 3, 0)
    W.now = W.now + 1.5
    local v = ns.Swing.View()
    eq(v.bars[1].frac, 0.5)
    eq(v.marks, 1)
    eq(v.seal, "icon20375")
    W.now = W.now + 2
    eq(ns.Swing.View().bars[1].frac, 1)
    W.now = W.now + 5
    eq(ns.Swing.View().bars[1].frac, 0)
    W.Fire("PLAYER_SWING", 3, 0)
    W.now = W.now + 0.1
    W.Fire("PLAYER_SWING", 3, 0)
    eq(ns.Swing.View().marks, 2, "an extra attack leaves no copy")
end)

test("seal copies count only with Unsealed Wrath, and each tree asks for its own seal", function()
    local talent = 0
    local function load(tree)
        Fake(with(RET, { tree = tree, target = {}, db = on("swing", "cooldowns") }))
        local ns = Load()
        ns.Rules.Game.Talent = function(key) if key == "unsealedWrath" then return talent end return 0 end
        W.Fight()
        return ns
    end
    local function row(ns, key)
        for _, r in ipairs(ns.ShowNow().cooldowns) do if r.key == key then return r end end
    end
    local function lack(ns) local m = ns.ShowNow().missing[1]; return m and m.key end
    local ns = load(3)
    eq(lack(ns), "sealOfCommand")
    W.Cast(20375)
    W.Fire("PLAYER_SWING", 3, 0)
    eq(ns.Swing.View().marks, nil, "no copies without the talent")
    eq(ns.Swing.View().seal, "icon20375", "the seal shows all the same")
    W.now = W.now + 0.2
    eq(row(ns, "judgement").lit, true, "and Judgement waits for nothing")
    talent = 1
    W.now = W.now + 0.2
    eq(row(ns, "judgement").lit, false, "with it Judgement waits for the copies")
    eq(ns.Swing.View().marks, 1)
    talent = nil
    eq(ns.Swing.View().marks, 1, "not told: a Retribution paladin is taken to have it")
    ns = load(2)
    eq(lack(ns), "sealOfFury")
    W.Cast(20375)
    W.Fire("PLAYER_SWING", 3, 0)
    eq(ns.Swing.View().marks, nil, "not told, and another tree")
    local keys = {}
    for _, m in ipairs(ns.Rules.CLASSES.PALADIN.trees[2].missing) do keys[#keys + 1] = type(m) == "table" and m.key or m end
    eq(table.concat(keys, " "), "righteousFury sealOfFury sealOfRighteousness sealOfCommand")
end)

test("no tree has more cooldowns or effects than a row has room for", function()
    Fake(with(RET))
    local ns = Load()
    local R, B = ns.Rules, ns.Block
    eq(R.MAX.cooldowns, B.MAX)
    eq(R.MAX.dots, B.DOTS)
    for class, c in pairs(R.CLASSES) do
        for _, tree in ipairs(c.trees) do
            local name = class .. " " .. tree.key
            eq(#(tree.cooldowns or {}) <= B.MAX, true, name .. " cooldowns")
            eq(#(tree.dots or {}) <= B.DOTS, true, name .. " dots")
            eq(#(tree.dots or {}) + #(tree.buffs or {}) <= B.EFFECTS, true, name .. " effects")
            eq(#(tree.procs or {}) <= B.PROCS, true, name .. " procs")
            for _, l in ipairs({ "cooldowns", "dots", "buffs", "lit", "missing" }) do
                for _, x in ipairs(tree[l] or {}) do
                    local key, o = R.Item(x)
                    eq(R.RANKS[key] ~= nil, true, name .. " knows " .. key)
                    if o.alt then eq(R.RANKS[o.alt] ~= nil, true, name .. " knows " .. o.alt) end
                end
            end
        end
    end
end)

test("with two sets of talents the block follows the one that is played", function()
    Fake(with(RET, { db = on("swing", "cooldowns") }))
    local T = dofile("tests/talents.lua")({ active = 2, sets = { { 5, 0, 31 }, { 5, 31, 0 } } })
    local ok, err = pcall(function()
        local ns = Load()
        eq(ns.Tree(), 2, "Protection is played")
        T.active = 1
        W.Fire("ACTIVE_TALENT_GROUP_CHANGED", 1, 2)
        W.now = W.now + 1; W.RunTimers()
        eq(ns.Tree(), 3, "Retribution after the switch")
    end)
    T.Restore()
    assert(ok, err)
end)

test("the next step shows what the rules would press, for every tree, and never in a pause", function()
    for _, class in ipairs({ "PALADIN", "WARRIOR", "HUNTER", "PRIEST", "ROGUE", "DRUID", "SHAMAN", "MAGE", "WARLOCK" }) do
        for tab = 1, 3 do
            Fake({ class = class, tree = tab, spells = EVERY, target = {}, db = on("next") })
            local ns = Load()
            local what = class .. " " .. tab
            eq(ns.BuiltFrame("next"), nil, what .. " outside a fight")
            W.Fight()
            ns.RefreshFrames()
            local now = ns.ShowNow()
            if now.next then
                assert(ns.KeyIcon(now.next), what .. " has an icon for " .. now.next)
                eq(ns.BuiltFrame("next"):IsShown(), true, what)
                eq(ns.frameOf.next.view(false).key, now.next, what)
            end
            ns.Pause(true)
            if ns.BuiltFrame("next") then eq(ns.BuiltFrame("next"):IsShown(), false, what .. " paused") end
        end
    end
end)

test("the next step never shows a spell not learned, nor the sweep of the one before", function()
    local function without(key)
        return setmetatable({}, { __index = function(_, id)
            for _, r in ipairs(RANKS[key]) do if r == id then return nil end end
            return true
        end })
    end
    Fake({ class = "ROGUE", tree = 1, spells = EVERY })
    RANKS = Load().Rules.RANKS
    for _, c in ipairs({ { "ROGUE", 1, "mutilate", "sinisterStrike" }, { "PALADIN", 2, "sealOfFury", "sealOfRighteousness" } }) do
        Fake({ class = c[1], tree = c[2], spells = without(c[3]), target = {}, db = on("next") })
        local ns = Load()
        W.Fight()
        ns.RefreshFrames()
        eq(ns.ShowNow().next ~= c[3], true, c[3])
    end
    Fake(with(RET, { db = on("next") }))
    local ns = Load()
    W.Fight(); ns.RefreshFrames()
    local cleared
    local f = ns.BuiltFrame("next")
    f.cell.cd.Clear = function() cleared = true end
    ns.frameOf.next.paint(f, {})
    eq(cleared, true)
    -- every cooldown taken out: the Unlock mode still has something to place
    Fake(with(RET, { db = {} }))
    ns = Load()
    for _, a in ipairs(ns.Abilities("cooldowns")) do ns.SetOff(a.off, true) end
    ns.Move(true)
    eq(ns.BuiltFrame("next"):IsShown(), true)
    RANKS = nil
end)

test("the open class page follows a talent switch", function()
    Fake(with(RET, {}))
    local ns = Load()
    ns.Toggle(); ns.ShowTab(2)
    local was = ns.Parts().class
    W.tree = 1
    ns.Learned()
    assert(ns.Parts().class ~= was)
end)

test("an ability switched off leaves its frame, the next one takes the room, the advice stays", function()
    Fake(with(RET, { db = on("cooldowns", "next") }))
    local ns = Load()
    W.Fight()
    local function keys()
        local out = {}
        for _, x in ipairs(ns.frameOf.cooldowns.view(false).list) do out[#out + 1] = x.key end
        return table.concat(out, " ")
    end
    assert(keys():find("judgement"))
    local advice = ns.ShowNow().next
    ns.SetOff("cooldowns.judgement", true)
    assert(keys():find("judgement"), "in a fight nothing changes")
    W.Peace(); W.Fight()
    eq(keys():find("judgement"), nil)
    W.now = W.now + 1
    eq(ns.ShowNow().next, advice)
    local there = false
    for _, a in ipairs(ns.Abilities("cooldowns")) do there = there or a.off == "cooldowns.judgement" end
    eq(there, true, "the window still lists it")
    W.Peace()
    ns.SetOff("cooldowns.judgement", false)
    eq(next(ns.db.off), nil)
    ns.SetOff("cooldowns.judgement", true)
    ns.Reset()
    eq(#ns.RowsOf("cooldowns", 6), #ns.RowsOf("cooldowns", 6, nil, true), "a reset brings it back")
    Fake(with(RET, { db = with(on("debuffs"), { off = { ["debuffs.judgementDebuff"] = true, [5] = true, x = "y" } }) }))
    ns = Load()
    eq(#W.containers, 0, "no container for it")
    eq(ns.db.off.x, nil)
    eq(ns.db.off[5], nil)
end)

test("the player's class choices reach the rules", function()
    Fake(with(RET, { db = with(on("next"), { sealCopies = 9, furyFirst = "no", alpha = 5 }) }))
    local ns = Load()
    eq(ns.db.sealCopies, 3)
    eq(ns.db.furyFirst, "ww")
    eq(ns.db.alpha, 30)
    ns.SetPref("sealCopies", 1)
    eq(ns.Rules.Game.Pref("sealCopies"), 1)
    for _, c in ipairs(ns.CHOICES) do assert(ns.DEFAULTS[c.key] ~= nil, c.key) end
    Fake({ class = "WARRIOR", tree = 2, spells = EVERY, target = {}, db = on("next") })
    ns = Load()
    W.Fight()
    eq(ns.ShowNow().next, "whirlwind")
    ns.SetPref("furyFirst", "bt")
    assert(ns.ShowNow().next ~= "whirlwind")
end)

test("a frame's own size keeps its place on the screen", function()
    Fake({ db = with(on("fight"), { size_fight = 200, at = { fight = { "CENTER", "CENTER", 100, 50 } } }) })
    local ns = Load()
    W.Fight()
    ns.RefreshFrames()
    local f = ns.BuiltFrame("fight")
    local x, y, scale
    f.SetPoint = function(_, _, _, _, a, b) x, y = a, b end
    f.SetScale = function(_, v) scale = v end
    W.Peace()
    ns.PlaceFrames()
    eq(x, 50); eq(y, 25)
    eq(scale, 2)
end)

test("every page of the window builds for every class, and a new talent tab makes the class page anew", function()
    for _, class in ipairs({ "PALADIN", "WARRIOR", "HUNTER", "PRIEST", "ROGUE", "DRUID", "SHAMAN", "MAGE", "WARLOCK" }) do
        for tab = 1, 3 do
            Fake({ class = class, tree = tab, spells = EVERY })
            local ns = Load()
            ns.Toggle()
            ns.ShowTab(2)
            assert(ns.Parts().class, class .. tab)
            for i = 3, 6 do ns.ShowTab(i) end
        end
    end
    Fake({ class = "MAGE" })
    local ns = Load()
    ns.Toggle(); ns.ShowTab(2)
    eq(ns.Parts().class, nil, "below level 10 there is only a line")
end)

test("the game's swing bars rest only while ours show", function()
    Fake(with(RET, { db = with(on("swing"), { hideGame = true }) }))
    local ns = Load()
    eq(W.cvars.showSwingTimer, "0")
    ns.Pause(true)
    eq(W.cvars.showSwingTimer, "1", "paused")
    ns.Pause(false)
    eq(W.cvars.showSwingTimer, "0")
    ns.SetPref("show_swing", false)
    eq(W.cvars.showSwingTimer, "1", "switched off")
end)

test("cooldowns show what the character knows, and the game draws the time", function()
    Fake(with(RET, { db = on("cooldowns") }))
    local ns = Load()
    eq(ns.BuiltFrame("cooldowns"), nil, "nothing outside a fight")
    W.Fight()
    ns.RefreshFrames()
    local f = ns.BuiltFrame("cooldowns")
    eq(f:IsShown(), true)
    local key = ns.ShowNow().cooldowns[1].key
    eq(rawget(f.cells[1].cd, "_duration").spell, ns.Rules.Game.Rank(key))
    W.Peace()
    eq(f:IsShown(), false)
    Fake(with(RET, { db = on("cooldowns"), spells = {} }))
    eq(#Load().RowsOf("cooldowns", 3), 0, "a spell not learned has no icon")
end)

test("your effects are asked for as yours, a shared one from anybody", function()
    Fake({ class = "WARLOCK", tree = 1, spells = EVERY, db = on("debuffs"), target = {} })
    local ns = Load()
    local list = ns.Block.Effects()
    eq(#W.containers, #list)
    for i, e in ipairs(list) do
        eq(W.containers[i].filter, not e.target and "HELPFUL" or e.everyone and "HARMFUL" or "HARMFUL|PLAYER", e.key)
        for _, id in ipairs(e.ids) do assert(W.containers[i].ids[id], e.key) end
    end
    Fake(with(RET, { db = on("debuffs"), target = {} }))
    ns = Load()
    eq(W.containers[1].filter, "HARMFUL", "a Judgement counts from any paladin")
end)

test("where the game refuses a container our own clock tells the effect", function()
    Fake({ class = "WARLOCK", tree = 1, spells = EVERY, db = on("debuffs"), target = {} })
    C_AddOns.LoadAddOn = function() return false end
    local ns = Load()
    W.Fight()
    local e = ns.Block.Effects()[1]
    W.Cast(ns.Rules.RANKS[e.key][1])
    ns.RefreshFrame("debuffs")
    local b = ns.BuiltFrame("debuffs").rows[1].cells[1]
    assert((tonumber(b.mid:GetText()) or 0) > 0, "seconds left: " .. tostring(b.mid:GetText()))
end)

test("every tree of every class has its cooldowns, its resource and known keys", function()
    for _, class in ipairs({ "PALADIN", "WARRIOR", "HUNTER", "PRIEST", "ROGUE", "DRUID", "SHAMAN", "MAGE", "WARLOCK" }) do
        for tab = 1, 3 do
            Fake({ class = class, tree = tab, spells = EVERY, target = {}, db = all() })
            local ns = Load()
            local what = class .. " " .. tab
            assert(#ns.TabTrees() > 0, what .. " has a tree")
            for _, tree in ipairs(ns.TabTrees()) do
                assert(#ns.RowsOf("cooldowns", 3, tree) > 0, what .. " cooldowns")
                for _, l in ipairs({ "cooldowns", "dots", "buffs", "lit" }) do
                    for _, x in ipairs(tree[l] or {}) do
                        local key = ns.Rules.Item(x)
                        assert(ns.Rules.RANKS[key], what .. " " .. l .. " " .. tostring(key))
                    end
                end
                for _, x in ipairs(tree.procs or {}) do assert(ns.Rules.RANKS[x.buff] and ns.Rules.RANKS[x.shows], what) end
            end
            assert(ns.Block.Power(), what .. " resource")
        end
    end
end)

test("Death Wish and Sweeping Strikes have their WoW Forever ids", function()
    Fake({ class = "WARRIOR", tree = 2 })
    local ranks = Load().Rules.RANKS
    eq(ranks.deathWish[1], 12328)
    eq(ranks.sweepingStrikes[1], 12292)
end)

test("a druid's form turns the row the game draws in, also in a fight", function()
    Fake({ class = "DRUID", tree = 2, spells = EVERY, form = 1, target = {}, db = on("debuffs", "power") })
    local ns = Load()
    eq(ns.TreeNow().key, "cat")
    eq(select(2, ns.Block.Power()), true, "combo points")
    W.Fight()
    ns.RefreshFrame("debuffs")
    local r = ns.BuiltFrame("debuffs").rows
    eq(rawget(r[1], "_alpha"), 1)
    GetShapeshiftFormID = function() return 5 end
    W.Fire("UPDATE_SHAPESHIFT_FORM")
    eq(ns.TreeNow().key, "bear")
    eq(rawget(r[1], "_alpha"), 0)
    eq(rawget(r[2], "_alpha"), 1)
    eq((ns.Block.Power()), "rage")
end)

test("the rules rest while no frame needs them", function()
    Fake(with(RET, { db = on("fight") }))
    local ns = Load()
    eq(ns.ShowNow(), nil)
    ns.SetPref("show_cooldowns", true)
    assert(ns.ShowNow())
    ns.SetPref("show_cooldowns", false)
    eq(ns.ShowNow(), nil)
end)

test("the boss row asks the game for each debuff on the target and the boss frame", function()
    Fake({ db = on("boss"), target = { boss = true } })
    local ns = Load()
    eq(#W.containers, 2 * #ns.Boss.Cells())
    ns.Boss.Preset("healer")
    assert(ns.db.boss.vampiricEmbrace == true and ns.db.boss.majorArmor == false)
    eq(#ns.Boss.Cells(), 6)
    ns.db.boss = {}; ns.Relay()
    eq(ns.Boss.Unit(), "target")
    W.target = { friend = true }
    eq(ns.Boss.Unit(), nil)
    W.boss = true
    eq(ns.Boss.Unit(), "boss1", "a healer sees the boss")
    W.Fight()
    ns.RefreshFrame("boss")
    eq(rawget(ns.BuiltFrame("boss").rows.boss1, "_alpha"), 1)
    eq(rawget(ns.BuiltFrame("boss").rows.target, "_alpha"), 0)
end)

test("a frame of the game's icons switched on in a fight comes after it", function()
    Fake({ db = {}, target = { boss = true } })
    local ns = Load()
    W.Fight()
    ns.SetPref("show_boss", true)
    eq(ns.BuiltFrame("boss"), nil)
    W.Peace()
    assert(ns.BuiltFrame("boss"))
    assert(#W.containers > 0)
end)

test("the tank timer shows a tank himself and a healer the tanks", function()
    Fake({ class = "WARRIOR", tree = 3, db = on("tank") })
    local ns = Load()
    eq(table.concat(ns.Tank.Units(), " "), "player")
    eq(W.containers[1].unit, "player")
    Fake({ class = "PRIEST", tree = 2, db = on("tank"), group = { party1 = "DAMAGER", party2 = "TANK" } })
    ns = Load()
    eq(table.concat(ns.Tank.Units(), " "), "party2")
    Fake({ class = "MAGE", tree = 2, db = on("tank") })
    eq(#Load().Tank.Units(), 0)
end)

test("a trinket is changed at once out of a fight and waits for the end of one", function()
    Fake({ db = on("trinkets"), worn = { [13] = 901, [14] = 902 }, bags = { [903] = 1, [11] = 1 } })
    local ns = Load()
    eq(#ns.Gear.Trinkets(), 1, "only trinkets")
    W.Fight()
    ns.Gear.Pick(13, 903)
    eq(#W.equipped, 0)
    ns.Gear.Pick(14, 903)
    eq(ns.queue[13], nil, "one trinket waits for one slot")
    W.Peace()
    W.now = W.now + 1; W.RunTimers()
    eq(W.equipped[1], "903@14")
    eq(ns.queue[14], nil)
    ns.Gear.Pick(13, 902)
    eq(W.equipped[2], "902@13")
end)

test("the weapon button turns to the other set on each press, also in a fight", function()
    Fake({ db = on("weapons"), worn = { [16] = 11, [17] = 12 }, cdb = { weapons = { { 11, 12 }, { 21 } }, weaponKey = "SHIFT-F" } })
    local ns = Load()
    local b = ns.BuiltFrame("weapons").button
    eq(W.bindings["SHIFT-F"], "GulliCombatWeapons")
    eq(b:GetAttribute("gc-next"), 2)
    eq(b:GetAttribute("gc-set1"), "/equipslot 16 item:11\n/equipslot 17 item:12")
    W.Fight()
    local press = assert(loadstring("local self = ... " .. rawget(b, "_wrapped")))
    W.SecureRun(function() press(b) end)
    eq(b:GetAttribute("macrotext"), "/equipslot 16 item:21")
    W.SecureRun(function() press(b) end)
    eq(b:GetAttribute("macrotext"), "/equipslot 16 item:11\n/equipslot 17 item:12")
    W.Peace()
    ns.Gear.SaveSet(2)
    eq(ns.Gear.Set(2)[1], 11)
end)

test("the hawk bar takes over Reminders' switch and place once", function()
    local HUNTER = { class = "HUNTER", tree = 1, spells = { [1293241] = true } }
    Fake(with(HUNTER, { reminders = { hawks = true, hawkPoint = { "CENTER", "CENTER", 10, 20 } } }))
    local ns = Load()
    eq(ns.Shown("hawks"), true)
    eq(ns.db.at.hawks[3], 10)
    ns.SetPref("show_hawks", false)
    local db = ns.db
    Fake(with(HUNTER, { db = db, reminders = { hawks = true } }))
    eq(Load().Shown("hawks"), false, "only once")
    Fake(with(HUNTER, { reminders = { hawks = true, hawkPoint = { "CENTER", 5 } } }))
    eq(Load().db.at.hawks, nil, "a broken place is dropped")
    eq(GulliCombat.HasHawks(), true)
end)

test("a hawk cast shows with its time, and a third takes the oldest's place", function()
    Fake({ class = "HUNTER", tree = 1, spells = { [1293241] = true }, db = on("hawks") })
    local ns = Load()
    W.Cast(1293241); W.now = W.now + 5
    W.Cast(1293241); W.now = W.now + 5
    eq(ns.HawkView().count, 2)
    eq(ns.HawkView().slots[2].left, 8)
    W.Cast(1293241)
    eq(ns.HawkView().slots[2].left, 13)
    W.Fire("PLAYER_DEAD")
    eq(ns.HawkView().count, 0)
end)

test("a paused module shows nothing, hears nothing and gives everything back", function()
    Fake(with(RET, { db = with(all(), { hideGame = true, soundProc = "alarm1", soundDrop = "alarm3" }), target = { boss = true } }))
    local ns = Load()
    W.Fight(); ns.RefreshFrames(); W.Peace()
    ns.Pause(true)
    for _, o in ipairs(ns.FRAMES) do
        local f = ns.BuiltFrame(o.key)
        if f then eq(f:IsShown(), false, o.key) end
    end
    for _, c in ipairs(W.containers) do eq(rawget(c, "on"), false, "a container rests") end
    W.Fight()
    W.Fire("PLAYER_SWING", 3, 0)
    eq(ns.Rules.Swings.Left(0, W.now), nil)
    W.Peace()
end)

test("the Unlock mode shows every frame the character has, and nothing of it stays", function()
    Fake(with(RET, { db = {} }))
    local ns = Load()
    ns.Move(true)
    local n = 0
    for _, fr in ipairs(ns.hubFrames) do
        n = n + 1
        eq(fr.frame():IsShown(), true, fr.key)
    end
    assert(n >= 6)
    ns.Move(false)
    for _, fr in ipairs(ns.hubFrames) do eq(fr.frame():IsShown(), false, fr.key) end
end)

test("a new target has the game read its effects again", function()
    Fake({ class = "WARLOCK", tree = 1, spells = EVERY, db = on("debuffs", "boss"), target = {} })
    Load()
    W.Fight()
    W.Fire("PLAYER_TARGET_CHANGED")
    for _, c in ipairs(W.containers) do
        eq(rawget(c, "reads"), rawget(c, "unit") == "target" and 1 or nil, rawget(c, "unit"))
    end
end)

test("talents that come late after a reload in a fight still bring the class frames", function()
    Fake(with(RET, { db = on("cooldowns", "power", "swing"), combat = true }))
    W.tree = nil
    local ns = Load()
    eq(ns.Tree(), nil)
    W.tree = 3
    W.Fire("PLAYER_TALENT_UPDATE")
    W.now = W.now + 1; W.RunTimers()
    for _, key in ipairs({ "cooldowns", "power", "swing" }) do eq(ns.BuiltFrame(key):IsShown(), true, key) end
end)

test("a pause in a fight takes the secure buttons away at its end", function()
    Fake({ db = on("trinkets"), worn = { [13] = 901 } })
    local ns = Load()
    W.Fight()
    ns.Pause(true)
    eq(ns.BuiltFrame("trinkets"):IsShown(), true, "the fight allows no more")
    W.Peace()
    eq(ns.BuiltFrame("trinkets"):IsShown(), false)
end)

test("effects switched off and on again in a fight are back after it", function()
    Fake({ class = "WARLOCK", tree = 1, spells = EVERY, db = on("debuffs"), target = {} })
    local ns = Load()
    ns.SetPref("show_debuffs", false)
    W.Fight()
    ns.SetPref("show_debuffs", true)
    W.Peace()
    eq(ns.BuiltFrame("debuffs").rows[1].cells[1]:IsShown(), true)
end)

test("a boss fight the player is not in ends the timer too", function()
    Fake({ db = on("fight") })
    local ns = Load()
    W.Fire("ENCOUNTER_START", 1, "Onyxia")
    W.now = W.now + 60
    W.Fire("ENCOUNTER_END", 1)
    eq(ns.Fight.View().done, true)
    W.now = W.now + 10
    eq(ns.Fight.View(), nil)
end)

test("the weapon key stays the player's until two sets are saved", function()
    Fake({ db = on("weapons"), worn = { [16] = 11 }, cdb = { weaponKey = "F" } })
    local ns = Load()
    ns.Move(true); ns.Move(false)
    eq(W.bindings.F, nil)
    ns.Gear.SaveSet(1); ns.Gear.SaveSet(2)
    eq(W.bindings.F, "GulliCombatWeapons")
end)

test("a druid hears the effects of both forms end", function()
    Fake({ class = "DRUID", tree = 2, spells = EVERY, form = 1, db = { soundDrop = "alarm3" } })
    local ns = Load()
    local heard = {}
    for _, s in ipairs(W.sounds) do heard[s.id] = true end
    assert(heard[ns.Rules.RANKS.rip[1]] and heard[ns.Rules.RANKS.lacerate[1]])
end)

test("the window opens with and without the hub", function()
    Fake(RET)
    local ns = Load()
    ns.Toggle()
    assert(ns.Parts().frames, "alone the switches are here")
    Fake(RET)
    GulliToolkit = { Register = function() end, Unlock = function() W.unlocked = true end }
    ns = Load()
    ns.Toggle()
    eq(ns.Parts().frames, nil)
    ns.Parts().unlock._OnClick(ns.Parts().unlock)
    eq(W.unlocked, true)
end)

-- Trinkets by themselves: 901 and 902 worn, others in the bags; cd: item -> seconds left.
local function trinkets(more)
    local cd = {}
    Fake(with({ class = "MAGE", tree = 2, spells = {}, worn = { [13] = 901, [14] = 902 }, bags = { [903] = 1, [904] = 1 },
        db = { autoTrinket13 = true }, cdb = { trinkets = { [2] = { [13] = { 901, 903, 904 } } } } }, more))
    C_Item.GetItemCooldown = function(id) if cd[id] then return W.now, cd[id], 1 end return 0, 0, 1 end
    local ns = Load()
    W.now = W.now + 20
    return ns, cd
end

test("a slot takes the first ready trinket of its list, one look at a time", function()
    local ns, cd = trinkets()
    ns.Trinkets.Step()
    eq(#W.equipped, 0, "the first one is ready")
    cd[901] = 120; cd[903] = 60
    ns.Trinkets.Step()
    eq(W.equipped[1], "904@13")
    cd[904] = 100; cd[903] = 25
    ns.Trinkets.Step()
    eq(W.equipped[2], "903@13", "30 seconds early")
    ns.db.trinketEarly = false
    cd[901] = 20
    ns.Trinkets.Step()
    eq(#W.equipped, 2)
end)

test("no trinket changes by itself in a fight, while the worn one works, paused, off or after the player's own pick", function()
    local ns, cd = trinkets()
    cd[901] = 120
    W.Fight(); ns.Trinkets.Step(); W.Peace()
    eq(#W.equipped, 0, "fight")
    ns.Trinkets.used[901] = W.now
    ns.Trinkets.Step()
    eq(#W.equipped, 0, "it may still work")
    W.now = W.now + 200
    ns.Trinkets.TogglePause(13); ns.Trinkets.Step()
    eq(#W.equipped, 0, "paused slot")
    ns.Trinkets.TogglePause(13)
    ns.Pause(true); ns.Trinkets.Step(); ns.Pause(false)
    eq(#W.equipped, 0, "paused module")
    ns.SetPref("autoTrinket13", false); ns.Trinkets.Step()
    eq(#W.equipped, 0, "off")
    ns.SetPref("autoTrinket13", true)
    ns.Gear.Pick(13, 904)
    ns.Trinkets.Step()
    eq(#W.equipped, 1, "the player's pick stays")
end)

test("a stop ends the search, and a refused trinket is not asked for all the time", function()
    local ns, cd = trinkets()
    cd[901] = 120
    ns.cdb.trinkets[2][13] = { 901, 0, 903 }
    ns.Trinkets.Step()
    eq(#W.equipped, 0)
    ns.cdb.trinkets[2][13] = { 901, 903 }
    local asked = 0
    C_Item.EquipItemByName = function() asked = asked + 1 end
    for _ = 1, 10 do ns.Trinkets.Step() end
    eq(asked, 3)
    W.now = W.now + 31
    ns.Trinkets.Step()
    eq(asked, 4)
end)

test("the riding trinket goes on with the mount and off again, and a broken save of lists is mended", function()
    local ns = trinkets({ bags = { [11122] = 1 }, db = { trinketMount = true }, cdb = { trinkets = { [2] = { [13] = { "x", 901, 901 }, pairs = 5, fav = { a = 1 } } }, mountBack = "x" } })
    eq(#ns.Trinkets.Lists()[13], 1)
    eq(ns.Trinkets.Lists().pairs[1], false)
    IsMounted = function() return true end
    W.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    eq(W.equipped[1], "11122@14")
    IsMounted = function() return false end
    W.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    eq(W.equipped[2], "902@14")
    IsMounted = nil
end)

test("a pair is saved and worn, and the menu opens in every look", function()
    local ns = trinkets({ db = { show_trinkets = true } })
    ns.Trinkets.SavePair(1)
    ns.Gear.Pick(13, 903)
    ns.Trinkets.WearPair(1)
    eq(W.worn[13], 901)
    ns.Trinkets.Trade()
    eq(W.worn[13], 902)
    for _, names in ipairs({ false, true }) do
        ns.db.trinketNames = names
        ns.TrinketMenu(ns.BuiltFrame("trinkets").cells[1], 13)
        eq(ns.TrinketMenuFrame():IsShown(), true)
        ns.TrinketMenu(ns.BuiltFrame("trinkets").cells[1], 13)
    end
end)

test("what another window puts on stays, a slow answer does not undo a pick, and a new trinket's lock is no cooldown", function()
    local ns, cd = trinkets()
    cd[901] = 120
    W.worn[13], W.bags[901] = 904, 1
    W.Fire("PLAYER_EQUIPMENT_CHANGED", 13)
    ns.Trinkets.Step()
    eq(#W.equipped, 0, "the character window's trinket stays")
    ns, cd = trinkets()
    cd[901] = 120
    local put = C_Item.EquipItemByName
    C_Item.EquipItemByName = function() end
    ns.Gear.Pick(13, 904)
    C_Item.EquipItemByName = put
    ns.Trinkets.Step()
    eq(#W.equipped, 0, "the bags answer later")
    W.now = W.now + 6
    ns.Trinkets.Step()
    eq(W.equipped[1], "903@13", "a pick the game refused holds nothing up")
    ns, cd = trinkets({ db = { autoTrinket13 = true, trinketEarly = false } })
    cd[901] = 120
    ns.Trinkets.Step()
    cd[903] = 30
    for _ = 1, 5 do W.now = W.now + 2; ns.Trinkets.Step() end
    eq(#W.equipped, 1, "no swapping to and fro")
end)

test("the riding trinket comes off after a death, a pause in a fight and a quick dismount; a reload remembers what runs", function()
    local function mounted()
        local ns = trinkets({ bags = { [11122] = 1 }, db = { trinketMount = true } })
        IsMounted = function() return true end
        W.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
        eq(W.worn[14], 11122)
        IsMounted = function() return false end
        return ns
    end
    mounted()
    W.dead = true; W.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    eq(W.worn[14], 11122)
    W.dead = false; W.Fire("PLAYER_UNGHOST")
    eq(W.worn[14], 902)
    local ns = mounted()
    W.Fight(); W.Fire("PLAYER_MOUNT_DISPLAY_CHANGED"); ns.Pause(true); W.Peace()
    W.now = W.now + 1; W.RunTimers()
    eq(W.worn[14], 902)
    ns = trinkets({ bags = { [11122] = 1 }, db = { trinketMount = true } })
    local put, late = C_Item.EquipItemByName, nil
    C_Item.EquipItemByName = function(id, slot) late = { id, slot } end
    IsMounted = function() return true end; W.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    IsMounted = function() return false end; W.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    C_Item.EquipItemByName = put
    put(late[1], late[2])
    W.now = W.now + 1; W.RunTimers()
    eq(W.worn[14], 902)
    IsMounted = nil
    ns.Trinkets.used[901] = W.now
    local cdb, now = GulliCombatCharDB, W.now
    Fake({ class = "MAGE", tree = 2, worn = { [13] = 901 }, cdb = cdb })
    W.now = now + 1
    ns = Load()
    eq(ns.Trinkets.Holds(901), true)
end)

-- The game's combat log with its "My actions" filter.
local function combatLog()
    QUICKBUTTON_NAME_MY_ACTIONS = "My actions"
    Blizzard_CombatLog_Filters = { currentFilter = 2, filters = {
        { name = "My actions", settings = { fullText = true, lineColoring = false }, colors = { eventColoring = { SWING_DAMAGE = { r = 1, g = 0, b = 0, a = 1 } } },
          filters = { { eventList = { SWING_DAMAGE = true, SPELL_DAMAGE = true } } } },
        { name = "Other" } } }
    return Blizzard_CombatLog_Filters
end

test("the combat log gets our colours at the logout and the player's back when the switch goes off", function()
    Fake(with(RET, { db = with(on("cards"), { cardLog = true }) }))
    local log = combatLog()
    local ns = Load()
    eq(ns.Log.State(), "reload")
    W.Fire("PLAYER_LOGOUT")
    local f = log.filters[1]
    eq(log.currentFilter, 1); eq(f.settings.fullText, false); eq(f.filters[1].eventList.SPELL_MISSED, true)
    W.Fire("PLAYER_LOGOUT") -- a second one notes nothing of ours as the player's
    local db = GulliCombatDB
    Fake(with(RET, { db = db }))
    ns = Load()
    eq(ns.Log.State(), "ready")
    eq(ns.Log.Kind(188 / 255, 198 / 255, 214 / 255), "SWING_DAMAGE")
    f.colors.eventColoring.SPELL_DAMAGE = { r = 0, g = 1, b = 0, a = 1 } -- the player's own change since
    -- switched off in the game's own list: this logout is the last chance
    C_AddOns.GetAddOnEnableState = function() return 0 end
    W.Fire("PLAYER_LOGOUT")
    eq(log.currentFilter, 2); eq(f.settings.fullText, true); eq(f.settings.lineColoring, false)
    eq(f.colors.eventColoring.SWING_DAMAGE.r, 1); eq(f.colors.eventColoring.SPELL_DAMAGE.g, 1)
    eq(f.filters[1].eventList.SPELL_MISSED, nil); eq(ns.db.logBack, nil)
    Blizzard_CombatLog_Filters = nil
end)

local function later(n) W.now = W.now + n; W.RunTimers() end
test("cards: seal hits alone, none in a group without the log, Windfury once, a hidden amount raises nothing", function()
    Fake(with(RET, { db = on("cards"), target = {} }))
    local ns = Load()
    IsInGroup = function() return false end
    UnitExists = function(u) return u == "target" end
    local function hit() W.Fire("PLAYER_SWING", 3.4, 0); for _ = 1, 3 do W.Fire("UNIT_COMBAT", "target", "WOUND", "", W.Hidden(), 2) end; later(0.3) end
    hit()
    eq(#ns.Cards.cards, 1); eq(#ns.Cards.cards[1].hits, 3)
    later(3); ns.RefreshFrame("cards")
    eq(#ns.Cards.cards, 0, "it goes")
    IsInGroup = function() return true end
    hit()
    eq(#ns.Cards.cards, 0, "anybody's hits")
    W.Fire("SPELL_UPDATE_COOLDOWN", 439440); W.Fire("SPELL_UPDATE_COOLDOWN", 439440)
    eq(#ns.Cards.cards, 1)
    later(3); ns.RefreshFrame("cards")
    ns.SetPref("cardWind", false)
    W.Fire("SPELL_UPDATE_COOLDOWN", 439440)
    eq(#ns.Cards.cards, 0, "its switch is off")
end)

test("cards: an interrupt that stopped, missed or came late, and a taunt that missed", function()
    Fake({ class = "WARRIOR", tree = 3, spells = EVERY, db = on("cards"), target = {} })
    local ns = Load()
    local word = function() local c = ns.Cards.cards[#ns.Cards.cards]; return c and c.word end
    local R = ns.Rules.RANKS
    UnitCastingInfo = function() return "Heal" end
    W.Cast(R.pummel[1]); W.Fire("UNIT_SPELLCAST_INTERRUPTED", "target")
    eq(word(), ns.L.KICK_STOPPED)
    W.Cast(R.pummel[1]); W.Fire("UNIT_COMBAT", "target", "DODGE", "", 0, 1); W.Fire("UNIT_SPELLCAST_INTERRUPTED", "target")
    eq(word(), ns.L.KICK_STOPPED, "in a group it may be anybody's dodge")
    IsInGroup = function() return false end
    UnitExists = function(u) return u == "target" end
    W.Cast(R.pummel[1]); W.Fire("UNIT_COMBAT", "target", "DODGE", "", 0, 1)
    eq(word(), ns.L.KICK_MISSED)
    UnitCastingInfo = function() return nil end
    W.Cast(R.pummel[1]); later(1)
    eq(word(), ns.L.KICK_LATE)
    W.Cast(R.taunt[1]); W.Fire("UNIT_COMBAT", "target", "RESIST", "", 0, 1)
    eq(word(), ns.L.KICK_MISSED)
    UnitCastingInfo = nil
end)

test("cards: a hunter's weave, and a used trinket's damage", function()
    Fake({ class = "HUNTER", tree = 3, spells = EVERY, db = on("cards"), target = {}, worn = { [13] = 744 } })
    local ns = Load()
    IsInGroup = function() return false end
    UnitExists = function(u) return u == "target" end
    W.Fire("PLAYER_SWING", 3, 2)
    W.now = W.now + 2
    W.Cast(ns.Rules.RANKS.raptorStrike[1])
    W.now = W.now + 1.4
    W.Fire("PLAYER_SWING", 3, 2)
    eq(ns.Cards.cards[1].word, "+0.4")
    W.now = W.now + 5; ns.RefreshFrame("cards")
    W.Cast(ns.Rules.TRINKET_USE[744].b)
    W.Fire("UNIT_COMBAT", "target", "WOUND", "", 120, 4)
    eq(ns.Cards.cards[1].hits[1], "120")
end)

test("a tank hears his own defensive end", function()
    Fake({ class = "WARRIOR", tree = 3, spells = EVERY, db = { soundTank = "warning" } })
    local ns = Load()
    eq(#W.sounds, #ns.TANK_EFFECTS)
    eq(W.sounds[1].unit, "player")
    Fake({ class = "WARRIOR", tree = 2, spells = EVERY, db = { soundTank = "warning" } })
    Load()
    eq(#W.sounds, 0, "no tank")
end)

test("a tank's marks: loose, somebody close, and nothing from a hidden answer", function()
    Fake({ class = "WARRIOR", tree = 3, spells = EVERY, db = { markLoose = true, markThreat = true }, target = {}, group = { party1 = "DAMAGER", party2 = "TANK" } })
    local ns = Load()
    UnitAffectingCombat = function() return true end
    local threat = { player = 0 }
    UnitThreatSituation = function(u) return threat[u] end
    UnitDetailedThreatSituation = function(u) return false, 1, threat[u .. "%"] end
    eq(ns.Marks.Threat("nameplate1"), "loose")
    threat.party2 = 3
    eq(ns.Marks.Threat("nameplate1"), nil, "the other tank has it")
    threat.player, threat.party2 = 3, 0
    eq(ns.Marks.Threat("nameplate1"), nil)
    threat["party1%"] = 97
    eq(ns.Marks.Threat("nameplate1"), "near")
    threat["party1%"], threat.player, threat.party2 = nil, nil, nil
    eq(ns.Marks.Threat("nameplate1"), nil, "a stranger's enemy")
    threat.player = W.Hidden()
    eq(ns.Marks.Threat("nameplate1"), nil)
    UnitThreatSituation, UnitDetailedThreatSituation = nil, nil
end)

test("other targets: only where an effect of yours went, never the target itself", function()
    Fake({ class = "WARLOCK", tree = 1, spells = EVERY, db = on("others"), target = {} })
    local plates, target = {}, 1
    for i = 1, 3 do plates["nameplate" .. i] = CreateFrame("Frame") end
    C_NamePlate = { GetNamePlateForUnit = function(u) return u == "target" and plates["nameplate" .. target] or plates[u] end }
    UnitName = function(u) return u end
    local ns = Load()
    W.Fight()
    W.Cast(ns.Rules.RANKS.corruption[1])
    eq(#ns.Dots.List(), 0, "the target has its own frame")
    target = 2
    eq(ns.Dots.List()[1], "nameplate1")
    plates.nameplate1 = nil
    eq(#ns.Dots.List(), 0, "its plate is gone")
    W.Peace()
    eq(#ns.Dots.recent, 0)
    C_NamePlate = nil
end)

test("a sound of the player's own, and a broken one is silence", function()
    Fake(with(RET, { db = { soundCard = "own:my hit.ogg", soundMiss = "own:../x|", soundNext = true } }))
    local ns = Load()
    eq(ns.SoundOf("soundCard").soundFileName, ns.OWN_SOUNDS .. "my hit.ogg")
    eq(ns.db.soundMiss, ""); eq(ns.db.soundNext, "")
    local played
    PlaySoundFile = function(f) played = f end
    ns.PlayEvent("soundCard")
    eq(played, ns.OWN_SOUNDS .. "my hit.ogg")
    PlaySoundFile = nil
end)

test("out of reach: the game's word first, and never without an enemy", function()
    Fake(with(RET, { db = on("range"), target = {} }))
    local ns = Load()
    W.Fight()
    W.Fire("PLAYER_SWING_RANGE_UPDATE", 0, false, true)
    eq(ns.Reach.In(), false)
    eq(ns.BuiltFrame("range"):IsShown(), true)
    W.Fire("PLAYER_SWING_RANGE_UPDATE", 0, true, true)
    eq(ns.BuiltFrame("range"):IsShown(), false)
    W.target = nil
    eq(ns.Reach.In(), nil)
end)

W.finish()
