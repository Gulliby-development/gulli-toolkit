-- Run from the repository root: lua5.1 tests/reminders/test.lua
local W = dofile("tests/reminders/wow.lua")
local test, eq = W.test, W.eq

test("every language has every text", function()
    Fake({})
    W.CheckLocales(Load())
end)

test("a buff the class knows and lacks is shown; any rank or group spell counts", function()
    Fake({ class = "PRIEST", known = { 1243, 588 }, auras = { "Spell21562" } })
    local ns = Load()
    eq(W.Keys(ns.Missing()), "INNER_FIRE", "Prayer of Fortitude counts as Fortitude")
    W.auras = { "Spell21562", "Spell588" }
    eq(W.Keys(ns.Missing()), "")
end)

test("a buff known only by a higher rank counts (WoW Forever keeps the ranks apart)", function()
    local names = { [1243] = "Power Word: Fortitude", [1244] = "Power Word: Fortitude",
        [588] = "Inner Fire", [7128] = "Inner Fire" }
    Fake({ class = "PRIEST", known = { 1244, 7128 }, names = names, auras = { "Power Word: Fortitude" } })
    local ns = Load()
    eq(ns.Knows(588), true, "rank 2 known by name")
    eq(W.Keys(ns.Missing()), "INNER_FIRE")
    W.auras = { "Power Word: Fortitude", "Inner Fire" }
    eq(W.Keys(ns.Missing()), "")
    Fake({ class = "PRIEST", known = {}, names = names })
    eq(Load().Knows(588), false, "nothing known")
end)

test("a buff the player does not know yet is not asked for", function()
    Fake({ class = "MAGE", known = { 168 } })
    eq(W.Keys(Load().Missing()), "ARMOR")
end)

test("rogue poisons from level 20, the off hand only when it holds a weapon", function()
    Fake({ class = "ROGUE", level = 19 })
    local ns = Load()
    eq(W.Keys(ns.Missing()), "")
    W.level = 20
    W.weapon = { true, 30 * 60 * 1000, false, 0 }
    eq(W.Keys(ns.Missing()), "", "no off hand")
    W.offHand = 99 -- a shield, not a weapon
    eq(W.Keys(ns.Missing()), "")
    W.offHand = 50
    eq(W.Keys(ns.Missing()), "WEAPON_OFF", "the off hand has its own icon")
    W.weapon = { true, 30000, true, 30 * 60 * 1000 }
    eq(W.Keys(ns.Missing()), "WEAPON", "less than a minute left")
    W.weapon = { false, 0, false, 0 }
    eq(W.Keys(ns.Missing()), "WEAPON,WEAPON_OFF")
    W.mainHand = false
    eq(W.Keys(ns.Missing()), "WEAPON_OFF", "no main hand weapon, nothing to put on it")
end)

test("a shaman who knows an imbue is reminded", function()
    Fake({ class = "SHAMAN", known = { 8017, 324 }, auras = { "Spell324" } })
    eq(W.Keys(Load().Missing()), "WEAPON")
end)

test("hunter ammo and warlock shards below the set numbers", function()
    Fake({ class = "HUNTER", ammo = 150 })
    local ns = Load()
    eq(W.Keys(ns.Missing()), "AMMO")
    ns.db.ammoMin = 100
    eq(W.Keys(ns.Missing()), "")
    Fake({ class = "WARLOCK", shards = 1 })
    eq(W.Keys(Load().Missing()), "SHARDS")
end)

test("in combat the check still runs; nothing when dead or when the panel is off; cities only when asked", function()
    Fake({ class = "PRIEST", known = { 588 } })
    local ns = Load()
    W.combat = true
    local list, why = ns.Missing()
    eq(W.Keys(list), "INNER_FIRE", "a buff that fell off in a fight is still missing"); eq(why, "combat")
    W.auras = { "Spell588" }
    eq(W.Keys(ns.Missing()), "", "a buff cast in a fight counts at once")
    W.auras = {}
    W.combat = false
    W.resting = true
    eq(#ns.Missing(), 1, "in cities by default")
    ns.SetPlace("class", "city", false)
    list, why = ns.Missing()
    eq(#list, 0, "class buffs switched off for cities"); eq(why, nil)
    for _, g in ipairs(ns.GROUPS) do ns.SetPlace(g, "city", false) end
    list, why = ns.Missing()
    eq(#list, 0); eq(why, "place", "nothing at all is reminded in cities now")
    W.resting = false
    W.dead = true
    eq(select(2, ns.Missing()), "dead")
    W.dead = false
    ns.SetPref("show", false)
    eq(select(2, ns.Missing()), "off")
end)

test("each class buff has its own switch; some start off", function()
    Fake({ class = "PRIEST", known = { 1243, 588, 976 } })
    local ns = Load()
    eq(W.Keys(ns.Missing()), "FORTITUDE,INNER_FIRE", "Shadow Protection is off until switched on")
    ns.SetTracked("SHADOW_PROT", true)
    ns.SetTracked("FORTITUDE", false)
    eq(W.Keys(ns.Missing()), "INNER_FIRE,SHADOW_PROT")
    local cb = ns.ClassBuffs()
    eq(#cb, 5, "a Human priest gets no other race's buffs")
    eq(cb[3].key, "SPIRIT"); eq(cb[3].known, nil, "Divine Spirit not learned")
end)

test("racial priest buffs: Touch of Weakness for the Undead, Shadowguard for Trolls", function()
    Fake({ class = "PRIEST", race = "Scourge", known = { 2652 } })
    local ns = Load()
    local keys = {}
    for _, b in ipairs(ns.ClassBuffs()) do keys[#keys + 1] = b.key end
    eq(table.concat(keys, ","), "FORTITUDE,INNER_FIRE,SPIRIT,SHADOW_PROT,TOUCH,SHADOWFORM")
    eq(W.Keys(ns.Missing()), "TOUCH", "on by default")
    ns.SetTracked("TOUCH", false)
    eq(W.Keys(ns.Missing()), "", "its switch turns it off")
    Fake({ class = "PRIEST", race = "Troll", known = { 18137 } })
    ns = Load()
    eq(W.Keys(ns.Missing()), "SHADOWGUARD")
    Fake({ class = "PRIEST", race = "Dwarf", known = { 6346 } })
    ns = Load()
    eq(W.Keys(ns.Missing()), "", "Fear Ward starts off")
    ns.SetTracked("FEAR_WARD", true)
    eq(W.Keys(ns.Missing()), "FEAR_WARD")
end)

test("every class buff has a name in every language", function()
    Fake({})
    local ns = Load()
    for _, list in pairs(ns.BUFFS) do
        for _, b in ipairs(list) do
            for _, tag in ipairs(ns.TAGS) do assert(ns.T[tag]["BUFF_" .. b.key], tag .. " misses BUFF_" .. b.key) end
        end
    end
end)

test("a buff that ends within the set minutes counts as missing", function()
    Fake({ class = "MAGE", known = { 1459 }, auras = { "Spell1459" }, left = { Spell1459 = 100 } })
    local ns = Load()
    local m = ns.Missing()
    eq(W.Keys(m), "INTELLECT"); eq(m[1].left, 100)
    W.left.Spell1459 = 1200
    eq(W.Keys(ns.Missing()), "")
    W.left.Spell1459 = 100
    ns.SetPref("soonMin", 0)
    eq(W.Keys(ns.Missing()), "", "warning off")
end)

test("a hunter or warlock without a pet is reminded", function()
    Fake({ class = "WARLOCK", known = { 688 }, shards = 5 })
    local ns = Load()
    eq(W.Keys(ns.Missing()), "PET")
    W.pet = true
    eq(W.Keys(ns.Missing()), "")
    W.pet = false
    ns.SetPref("pet", false)
    eq(W.Keys(ns.Missing()), "")
end)

test("old saves: the buffs switch off turns every buff off, the towns switch goes", function()
    Fake({ class = "PRIEST", known = { 588 }, db = { buffs = false, notResting = true } })
    local ns = Load()
    eq(ns.db.notResting, nil)
    eq(ns.db.inRest, nil); eq(ns.PlaceOn("class", "city"), true)
    eq(W.Keys(ns.Missing()), "")
end)

test("forms and stances count in a fight: Shadowform, a warrior without a stance", function()
    Fake({ class = "PRIEST", known = { 15473 } })
    local ns = Load()
    ns.SetTracked("SHADOWFORM", true)
    W.combat = true
    eq(W.Keys(ns.Missing()), "SHADOWFORM", "resurrected in a fight: no Shadowform")
    W.auras = { "Spell15473" }
    eq(W.Keys(ns.Missing()), "", "pressed in the fight: gone at once")
    Fake({ class = "WARRIOR", known = { 2457, 71 } })
    ns = Load()
    eq(W.Keys(ns.Missing()), "STANCE", "no stance")
    W.form = 2
    eq(W.Keys(ns.Missing()), "", "any stance counts, aura or not")
    W.form = 0
    W.auras = { "Spell71" }
    eq(W.Keys(ns.Missing()), "")
end)

test("an aura the game refuses in a fight never breaks the check and is never guessed", function()
    Fake({ class = "PRIEST", known = { 1243, 588 }, auras = { "Spell1243", "Spell588" } })
    local ns = Load()
    ns.SetPref("show", true)
    W.combat = true
    W.secret = { Spell588 = true }
    eq(W.Keys(ns.Refresh()), "", "refused by index, found by name")
    W.byName = false
    local list = ns.Missing()
    eq(W.Keys(list), "INNER_FIRE"); eq(list[1].unsure, true, "the game cannot tell")
    eq(W.Keys(ns.Refresh()), "", "an unsure buff is not shown as missing")
    eq(#ns.CombatView(list), 0, "and never goes on the strip")
    W.auras = { "Spell1243" }
    W.secret = { Spell1243 = true }
    eq(W.Keys(ns.Refresh()), "", "Fortitude hidden too: nothing guessed")
    W.combat, W.secret = false, { Spell588 = true }
    W.auras = { "Spell1243", "Spell588" }
    W.byName = true
    eq(W.Keys(ns.Refresh()), "", "out of a fight: asked by name")
    W.auras = { "Spell1243", "Spell999" }
    W.secret = { Spell999 = true }
    eq(W.Keys(ns.Refresh()), "INNER_FIRE", "out of a fight a miss by name is a miss")
end)

test("Shadowform and paladin auras count as forms when the auras are hidden", function()
    Fake({ class = "PRIEST", known = { 15473 }, auras = { "Spell15473" } })
    local ns = Load()
    ns.SetTracked("SHADOWFORM", true)
    W.combat, W.byName = true, false
    W.secret = { Spell15473 = true }
    W.form = 1
    eq(W.Keys(ns.Missing()), "")
    Fake({ class = "PALADIN", known = { 465 }, auras = {} })
    ns = Load()
    eq(W.Keys(ns.Missing()), "AURA")
    W.form = 1
    eq(W.Keys(ns.Missing()), "", "an aura is a form on the stance bar")
end)

test("Shadowform off the stance bar: never guessed gone in a fight, a cast in the fight counts", function()
    Fake({ class = "PRIEST", known = { 15473 }, formSpells = {} })
    local ns = Load()
    ns.SetPref("show", true)
    ns.SetTracked("SHADOWFORM", true)
    eq(W.Keys(ns.Refresh()), "SHADOWFORM", "out of a fight a missing Shadowform is shown")
    W.combat, W.byName = true, false
    W.auras = { "Spell15473" }
    W.secret = { Spell15473 = true }
    local list = ns.Missing()
    eq(list[1] and list[1].unsure, true, "the game hides it: not sure")
    eq(#ns.CombatView(list), 0, "never on the strip")
    ns.NoteCast(15473)
    eq(W.Keys(ns.Missing()), "", "cast in this fight: on")
    ns.FightEnded()
    eq(W.Keys(ns.Missing()), "SHADOWFORM", "the next fight starts unsure again")
    -- A stance bar with other forms, but not Shadowform: form 0 says nothing about it.
    Fake({ class = "PRIEST", known = { 15473 }, formSpells = { 9999 }, auras = { "Spell15473" } })
    ns = Load()
    ns.SetTracked("SHADOWFORM", true)
    W.combat, W.byName = true, false
    W.secret = { Spell15473 = true }
    eq(#ns.CombatView(ns.Missing()), 0, "not on the bar: never a sure miss")
    W.formSpells = { 15473 }
    eq(W.Keys(ns.CombatView(ns.Missing())), "SHADOWFORM", "on the bar and not active: a sure miss")
    W.form = 1
    eq(W.Keys(ns.Missing()), "", "on the bar and active")
end)

test("Shadowform on a boss: hidden auras and a hidden form answer never show it missing", function()
    Fake({ class = "PRIEST", known = { 15473 }, auras = { "Spell15473" } })
    local ns = Load()
    ns.SetPref("show", true)
    ns.SetTracked("SHADOWFORM", true)
    W.form = 1
    eq(W.Keys(ns.Refresh()), "")
    -- The pull: the game hides auras before the fight starts, and the form's state is secret.
    C_Secrets = { ShouldAurasBeSecret = function() return true end }
    W.byName = false
    W.secret = { Spell15473 = true }
    local real = GetShapeshiftFormInfo
    GetShapeshiftFormInfo = function(i) local a, _, c, d = real(i); return a, W.hidden, c, d end
    W.hidden = setmetatable({}, {})
    local was = issecretvalue
    issecretvalue = function(v) return v == W.hidden end
    eq(W.Keys(ns.Refresh()), "", "before the lockdown: nothing guessed")
    W.combat = true
    eq(#ns.CombatView(ns.Missing()), 0, "in the fight: never on the strip")
    -- The form answers plainly as off, but the game says it hides auras: still not sure.
    GetShapeshiftFormInfo = real
    W.form = 0
    eq(#ns.CombatView(ns.Missing()), 0, "a hiding game is no proof the form is off")
    -- The active form index alone tells it.
    W.form = 1
    GetShapeshiftFormInfo = function(i) local a, _, c, d = real(i); return a, false, c, d end
    eq(W.Keys(ns.Missing()), "", "GetShapeshiftForm names it: on")
    GetShapeshiftFormInfo = real
    issecretvalue = was
    C_Secrets = nil
end)

test("a passive is never asked for: a druid's Omen of Clarity, or any spell the client calls passive", function()
    Fake({ class = "DRUID", known = { 1126, 16864 } })
    local ns = Load()
    ns.SetPref("show", true)
    ns.db.track.OMEN = true -- an older save
    eq(W.Keys(ns.Missing()), "WILD")
    eq(ns.Knows(16864), false)
    eq(ns.AddSpell(16864), false, "nor as a spell of the player's own")
    eq(#ns.db.custom, 0)
    Fake({ class = "DRUID", known = { 1126 }, passive = { [1126] = true } })
    ns = Load()
    ns.SetPref("show", true)
    eq(W.Keys(ns.Missing()), "")
end)

test("a shaman with Water Shield is not asked for Lightning Shield", function()
    Fake({ class = "SHAMAN", known = { 324, 408510 }, auras = { "Spell408510" } })
    local ns = Load()
    ns.SetPref("show", true)
    eq(W.Keys(ns.Missing()), "")
    W.auras = {}
    eq(W.Keys(ns.Missing()), "SHIELD")
end)

test("in a fight the panel's secure icons only fade, and a new reminder goes on the plain strip", function()
    Fake({ class = "PRIEST", known = { 1243, 588 }, auras = { "Spell1243" } })
    local ns = Load()
    ns.SetPref("show", true)
    eq(W.Keys(ns.Refresh()), "INNER_FIRE")
    W.combat = true
    W.auras = { "Spell1243", "Spell588" }
    eq(W.Keys(ns.Refresh()), "", "cast in the fight")
    eq(#ns.CombatView(ns.Missing()), 0, "nothing new: the strip stays empty")
    W.auras = {}
    eq(#ns.CombatView(ns.Missing()), 0, "a buff gone from the list in a fight is not sure: the boss may hide it")
    W.combat = false
    eq(W.Keys(ns.Refresh()), "FORTITUDE,INNER_FIRE", "after the fight the panel is laid out again")
end)

test("a fight where the game says it hides no auras (trash) checks every buff as out of a fight", function()
    Fake({ class = "PRIEST", known = { 1243, 588 }, auras = { "Spell1243", "Spell588" } })
    local ns = Load()
    ns.SetPref("show", true)
    eq(W.Keys(ns.Refresh()), "")
    W.combat, W.byName, W.auras = true, false, {}
    C_Secrets = { ShouldAurasBeSecret = function() return false end }
    eq(W.Keys(ns.CombatView(ns.Missing())), "FORTITUDE,INNER_FIRE", "the game hides nothing: a buff gone is gone")
    C_Secrets.ShouldAurasBeSecret = function() return true end
    eq(#ns.CombatView(ns.Missing()), 0, "a boss: the game hides auras, nothing is sure")
    C_Secrets = nil
end)

test("a form that drops in a fight goes on the plain strip; the game always tells the form", function()
    Fake({ class = "PRIEST", known = { 1243, 588, 15473 }, auras = { "Spell1243", "Spell588" } })
    local ns = Load()
    ns.SetPref("show", true)
    ns.SetTracked("SHADOWFORM", true)
    W.form = 1
    eq(W.Keys(ns.Refresh()), "")
    W.combat, W.form = true, 0
    eq(W.Keys(ns.CombatView(ns.Missing())), "SHADOWFORM")
end)

test("on a boss the game leaves auras out of the list: Well Fed is never shown missing in the fight", function()
    Fake({ class = "PRIEST", known = { 1243, 588 }, auras = { "Spell1243", "Spell588", "Spell19705" },
           items = { [13928] = 2 }, instance = "party" })
    local ns = Load()
    ns.SetPref("show", true)
    eq(W.Keys(ns.Refresh()), "")
    W.combat, W.byName = true, false
    W.auras = {}
    eq(#ns.CombatView(ns.Missing()), 0, "nothing new on the strip")
    eq(W.Keys(ns.Refresh()), "", "nothing sure is missing")
    W.combat, W.byName = false, true
    eq(W.Keys(ns.Refresh()), "FORTITUDE,INNER_FIRE,FOOD", "after the fight it is checked again")
end)

test("the panel shows the missing icons, every icon while unlocked, and hides when all is there", function()
    Fake({ class = "PRIEST", known = { 1243, 588 }, auras = { "Spell1243" } })
    local ns = Load()
    eq(#ns.Refresh(), 1)
    local panel = _G.GulliRemindersPanel or W.panel
    ns.Move(true)
    eq(#ns.Sample(), 3, "Fortitude, Inner Fire and Well Fed to place")
    W.auras = { "Spell1243", "Spell588" }
    eq(#ns.Refresh(), 0)
    ns.Move(false)
    local unlocked = false
    GulliToolkit = { Unlock = function() unlocked = true; return true end }
    SlashCmdList.GULLIREMINDERS("unlock")
    eq(unlocked, true, "/grm unlock opens the hub's Unlock mode")
    GulliToolkit = nil
    SlashCmdList.GULLIREMINDERS("reset")
    eq(ns.db.point, nil)
    ns.Toggle()
    ns.SetPref("size", 48)
    ns.SetPref("vertical", true)
    ns.Refresh()
end)

test("the settings list only the checks of the class", function()
    Fake({ class = "ROGUE" })
    local ns = Load()
    local e = ns.Extras()
    eq(e.weapon.kind, "POISON"); eq(e.pet, nil); eq(e.ammo, nil); eq(e.items, nil)
    eq(#ns.ClassBuffs(), 0)
    ns.Toggle()
    e = ns.Extras("HUNTER")
    eq(e.pet, true); eq(e.ammo, true); eq(e.weapon.kind, "STONE_OIL")
    e = ns.Extras("MAGE")
    eq(e.weapon.kind, "OIL"); eq(e.items, true); eq(e.pet, nil); eq(e.shards, nil)
    eq(ns.Extras("SHAMAN").weapon.kind, "IMBUE")
    eq(ns.Extras("WARRIOR").weapon.kind, "STONE")
end)

test("a click casts the missing buff on you, applies poison, summons the picked pet", function()
    Fake({ class = "PRIEST", known = { 1243 } })
    local ns = Load()
    local m = ns.Missing()[1]
    eq(m.act.type, "spell"); eq(m.act.spell, "Spell1243")
    ns.Refresh()
    local b = _G.GulliRemindersIcon1
    eq(b:GetAttribute("type1"), "spell")
    eq(b:GetAttribute("unit1"), "player")
    local opened = false
    ns.Toggle = function() opened = true end
    rawget(b, "_PostClick")(b, "RightButton", false)
    eq(opened, true, "right click opens the settings")
    Fake({ class = "ROGUE", level = 30, items = { [6949] = 3 } })
    ns = Load()
    m = ns.Missing()[1]
    eq(m.key, "WEAPON"); eq(m.act.macrotext, "/use item:6949\n/use 16")
    Fake({ class = "WARLOCK", known = { 688, 697 }, shards = 5, db = { lockPet = 697 } })
    ns = Load()
    eq(ns.Missing()[1].act.spell, "Spell697")
end)

test("in the Unlock mode the icons are samples and cast nothing", function()
    Fake({ class = "PRIEST", known = { 1243 } })
    local ns = Load()
    ns.Move(true)
    eq(_G.GulliRemindersIcon1:GetAttribute("type1"), nil)
    eq(rawget(_G.GulliRemindersIcon1, "_OnDragStart"), nil, "the icons are never dragged themselves")
end)

test("the panel starts hidden, once also for older saves, and has no lock of its own", function()
    Fake({ class = "PRIEST", known = { 588 }, fresh = true })
    local ns = Load()
    eq(ns.db.show, false)
    local _, why = ns.Missing()
    eq(why, "off")
    Fake({ class = "PRIEST", known = { 588 }, db = { show = true, locked = true } })
    ns = Load()
    eq(ns.db.show, false, "hidden once"); eq(ns.db.locked, nil)
    ns.SetPref("show", true)
    W.Fire("ADDON_LOADED", "Gulli-Reminders")
    eq(ns.db.show, true, "a later choice stays")
end)

test("the place table: each group is reminded only in the spots switched on for it", function()
    Fake({ class = "PRIEST", known = { 588 }, items = { [13928] = 2 } })
    local ns = Load()
    eq(ns.PlaceKind(), "world"); eq(ns.SpotNow(), "world")
    eq(W.Keys(ns.Missing()), "INNER_FIRE", "class buffs everywhere at first, consumables only inside")
    -- Class buffs in raids only.
    for _, spot in ipairs({ "world", "dungeon", "pvp", "city" }) do ns.SetPlace("class", spot, false) end
    eq(W.Keys(ns.Missing()), "")
    W.instance = "party"
    eq(ns.SpotNow(), "dungeon"); eq(W.Keys(ns.Missing()), "FOOD", "consumables have their own row")
    W.instance = "pvp"
    eq(ns.SpotNow(), "pvp"); eq(W.Keys(ns.Missing()), "")
    W.instance = "arena"
    eq(ns.PlaceKind(), "pvp")
    W.instance = "raid"
    eq(ns.SpotNow(), "raid")
    eq(W.Keys(ns.Missing()), "INNER_FIRE,FOOD", "a raid still reminds of both")
    -- Consumables in battlegrounds too.
    ns.SetPlace("items", "pvp", true)
    W.instance = "pvp"
    eq(W.Keys(ns.Missing()), "FOOD")
    -- Cities are a spot of their own: the open world while the character rests.
    W.instance = nil
    W.resting = true
    eq(ns.SpotNow(), "city")
    ns.SetPlace("class", "city", true)
    eq(W.Keys(ns.Missing()), "INNER_FIRE")
    W.resting = false
    eq(W.Keys(ns.Missing()), "", "the open world is still off for class buffs")
    -- No row is on here: the reason says so.
    for _, g in ipairs(ns.GROUPS) do ns.SetPlace(g, "world", false) end
    local list, why = ns.Missing()
    eq(#list, 0); eq(why, "place")
    -- A broken save is the default, an unknown group or spot is nothing.
    ns.db.places = "x"
    eq(ns.PlaceOn("class", "world"), true); eq(ns.PlaceOn("items", "world"), false); eq(ns.PlaceOn("kit", "raid"), true)
    ns.db.places = { class = { world = "no" }, items = 5 }
    eq(ns.PlaceOn("class", "world"), true); eq(ns.PlaceOn("items", "raid"), true)
    eq(ns.PlaceOn("nothing", "world"), false); eq(ns.PlaceOn("class", "moon"), false)
    ns.SetPlace("nothing", "world", true); ns.SetPlace("class", "moon", true)
    eq(ns.db.places.nothing, nil)
    -- The line of a tab names the spots.
    ns.db.places = {}
    eq(ns.PlacesText("class"), ns.L.WORKS_ALL)
    eq(ns.PlacesText("items"), ns.L.WORKS_IN:format(ns.L.SPOT_DUNGEON .. ", " .. ns.L.SPOT_RAID))
    for _, spot in ipairs(ns.SPOTS) do ns.SetPlace("kit", spot, false) end
    eq(ns.PlacesText("kit"), ns.L.WORKS_NONE)
end)

test("old saves: the six place settings become the one table, once", function()
    -- 1.28.0 with its defaults: nothing changes for the player.
    Fake({ class = "PRIEST", known = { 588 }, db = { inWorld = true, inDungeon = true, inRaid = true, inPvp = true,
        inRest = true, where = "always", whereItems = "instance", alert = "instance", kitIn = {} } })
    local ns = Load()
    for _, k in ipairs({ "inWorld", "inDungeon", "inRaid", "inPvp", "inRest", "where", "whereItems", "alert", "kitIn" }) do
        eq(ns.db[k], nil, k .. " is gone")
    end
    for _, g in ipairs(ns.GROUPS) do
        for _, spot in ipairs(ns.SPOTS) do
            eq(ns.PlaceOn(g, spot), ns.PLACE_DEFAULT[g][spot], g .. " " .. spot)
        end
    end
    -- Raids and battlegrounds only, not in cities, consumables everywhere, the kit in PvP too, sound always.
    Fake({ class = "PRIEST", known = { 588 }, db = { inWorld = false, inDungeon = false, inRest = false,
        whereItems = "always", alert = "always", kitIn = { pvp = true, raid = false } } })
    ns = Load()
    eq(ns.PlaceOn("class", "world"), false); eq(ns.PlaceOn("class", "dungeon"), false)
    eq(ns.PlaceOn("class", "raid"), true); eq(ns.PlaceOn("class", "pvp"), true); eq(ns.PlaceOn("class", "city"), false)
    eq(ns.PlaceOn("checks", "raid"), true); eq(ns.PlaceOn("checks", "world"), false)
    eq(ns.PlaceOn("items", "pvp"), true); eq(ns.PlaceOn("items", "world"), false, "the old global switch ruled")
    eq(ns.PlaceOn("kit", "pvp"), true); eq(ns.PlaceOn("kit", "raid"), false)
    eq(ns.PlaceOn("alert", "world"), true); eq(ns.PlaceOn("alert", "city"), true)
    -- "In a group" is gone: it becomes everywhere. Dungeons and raids stays as it was. Sound off is a row of offs.
    Fake({ class = "PRIEST", known = { 588 }, db = { where = "group", alert = "off" } })
    ns = Load()
    eq(W.Keys(ns.Missing()), "INNER_FIRE")
    eq(ns.PlaceOn("alert", "raid"), false)
    Fake({ class = "PRIEST", known = { 588 }, db = { where = "instance" } })
    ns = Load()
    eq(ns.PlaceOn("class", "world"), false); eq(ns.PlaceOn("class", "city"), false); eq(ns.PlaceOn("class", "raid"), true)
    -- A table that is there already is never overwritten; a new install has no table to move.
    Fake({ class = "PRIEST", known = { 588 }, db = { inWorld = false, places = { class = { world = true } } } })
    ns = Load()
    eq(ns.PlaceOn("class", "world"), true); eq(ns.db.inWorld, nil)
    Fake({ class = "PRIEST", known = { 588 } })
    ns = Load()
    eq(next(ns.db.places), nil)
end)

test("Well Fed and oils: shown where asked, a click eats or applies the best item in the bags", function()
    Fake({ class = "PRIEST", items = { [13928] = 2, [20747] = 1 }, instance = "party" })
    local ns = Load()
    eq(W.Keys(ns.Missing()), "FOOD", "oils start off")
    ns.SetClassPref("weapon", true)
    local list = ns.Missing()
    eq(W.Keys(list), "WEAPON,FOOD")
    eq(list[1].act.macrotext, "/use item:20747\n/use 16")
    eq(list[2].act.item, "item:13928")
    ns.db.foodItem = 99999
    W.items[99999] = 1
    eq(ns.Missing()[2].act.item, "item:99999", "the food the player set comes first")
    W.auras = { "Spell19705" }
    eq(W.Keys(ns.Missing()), "WEAPON")
    W.instance = nil
    eq(W.Keys(ns.Missing()), "WEAPON", "food only in instances by default; what goes on the weapon follows the class row")
    W.auras = {}
    ns.SetPlace("items", "world", true)
    eq(W.Keys(ns.Missing()), "WEAPON,FOOD")
    ns.SetPlace("class", "world", false)
    eq(W.Keys(ns.Missing()), "FOOD")
end)

test("own reminders: an elixir's buff, a count to keep, a spell; a count icon buys at a vendor", function()
    Fake({ class = "WARRIOR", itemSpells = { [13452] = "Elixir of the Mongoose" }, items = { [13452] = 1, [6451] = 2 },
           db = { whereItems = "always", food = false } })
    local ns = Load()
    eq(ns.AddItem(13452), true)
    eq(ns.AddItem(6451), true)
    eq(ns.AddItem(6451), false, "no twice")
    eq(ns.db.custom[1].kind, "buff"); eq(ns.db.custom[2].kind, "count")
    ns.SetCustom(2, "min", 10)
    W.known = { 6673 }
    eq(ns.AddSpell(6673), true)
    local list = ns.Missing()
    eq(W.Keys(list), "CUSTOM1,CUSTOM2,CUSTOM3")
    eq(list[1].act.item, "item:13452")
    eq(list[2].text, "Item6451: 2 of 10")
    W.charges = { [6451] = 3 }
    eq(ns.Missing()[2].text, "Item6451: 6 of 10", "an item with charges counts by its charges")
    W.charges = nil
    eq(list[3].act.spell, "Spell6673")
    W.auras = { "Elixir of the Mongoose" }
    eq(W.Keys(ns.Missing()), "CUSTOM2,CUSTOM3")
    W.merchant = { { 1, 1, 1, 20 }, { 6451, 50, 1, 5 } }
    eq(ns.Buy(ns.Missing()[1]), 8)
    eq(#W.bought, 2, "in stacks of 5")
    W.money = 100
    eq(ns.Buy(ns.Missing()[1]), 2, "only what the money pays")
    ns.RemoveCustom(1)
    eq(#ns.db.custom, 2)
    SlashCmdList.GULLIREMINDERS("item |cff|Hitem:2459::|h[x]|h|r")
    eq(ns.db.custom[3].id, 2459)
end)

test("Camp Benefits with as much Stamina or more covers Fortitude, also when asking others", function()
    -- Rank 4 (2791) gives 32 Stamina; the camp gives 34.
    Fake({ class = "PRIEST", known = { 1243, 2791 }, auras = { "Camp Benefits" },
           camp = { "Gained the following camp benefits:", "First Aid Kit: Stamina increased by 34." } })
    local ns = Load()
    ns.SetTracked("INNER_FIRE", false)
    eq(W.Keys(ns.Missing()), "", "Fortitude covered")
    W.camp[2] = "First Aid Kit: Stamina increased by 20."
    eq(W.Keys(ns.Missing()), "FORTITUDE", "a weaker camp")
    -- A level 60 warrior asks a priest only when the camp is under 54 Stamina.
    Fake({ class = "WARRIOR", auras = { "Camp Benefits" }, camp = { "First Aid Kit: Stamina increased by 54." } })
    ns = Load()
    ns.SetPref("others", true)
    W.group = { { class = "PRIEST", name = "Pia" } }
    UnitPowerType = function() return 1 end
    eq(W.Keys(ns.Missing()), "")
    W.camp[1] = "First Aid Kit: Stamina increased by 34."
    eq(W.Keys(ns.Missing()), "ASK_FORTITUDE")
    UnitPowerType = nil
end)

test("a buff the game refuses as weaker after a click is not asked for again", function()
    Fake({ class = "PRIEST", known = { 1243 } })
    local ns = Load()
    ns.SetTracked("INNER_FIRE", false)
    eq(W.Keys(ns.Missing()), "FORTITUDE")
    ns.NoteClick("FORTITUDE")
    W.Fire("UI_ERROR_MESSAGE", 50, "A more powerful spell is already active")
    eq(W.Keys(ns.Missing()), "", "blocked")
    W.now = W.now + 601
    eq(W.Keys(ns.Missing()), "FORTITUDE", "back after ten minutes")
end)

test("durability, bag space; group buffs others can give, with their name", function()
    Fake({ class = "WARRIOR", durability = 10, free = 1 })
    local ns = Load()
    eq(W.Keys(ns.Missing()), "DURABILITY,BAGS")
    W.durability, W.free = 50, 10
    eq(W.Keys(ns.Missing()), "")
    ns.SetPref("others", true)
    W.group = { { class = "PRIEST", name = "Pia" }, { class = "MAGE", name = "Mo" } }
    UnitPowerType = function() return 1 end
    local list = ns.Missing()
    eq(W.Keys(list), "ASK_FORTITUDE", "no Intellect for a warrior")
    eq(list[1].text, "Power Word: Fortitude: ask Pia")
    UnitPowerType = nil
end)

test("gear for the moment: carrot while mounted, the commission in the Plaguelands, and the trinket back after", function()
    Fake({ class = "WARRIOR", items = { [11122] = 1, [12846] = 1, [500] = 0 } })
    W.trinkets = { [13] = 400, [14] = 500 }
    local mounted, map, inst = false, 1429, 0
    IsMounted = function() return mounted end
    C_Map = { GetBestMapForUnit = function() return map end,
              GetMapInfo = function(m) if m == 1429 or m == 1423 then return { parentMapID = 1415 } end end }
    GetInstanceInfo = function() return "x", "none", 0, "", 5, 0, false, inst end
    -- Equipping moves the item from the bags to the slot.
    local function equip(slot, id)
        local old = W.trinkets[slot]
        W.items[id] = W.items[id] - 1
        if old then W.items[old] = (W.items[old] or 0) + 1 end
        W.trinkets[slot] = id
    end
    C_Item.IsEquippedItem = function(id) return W.trinkets[13] == id or W.trinkets[14] == id end
    local ns = Load()
    eq(W.Keys(ns.Missing()), "", "on foot in Elwynn: nothing")
    mounted = true
    local list = ns.Missing()
    eq(W.Keys(list), "SWAP_CARROT")
    eq(list[1].text, "Put on Item11122")
    eq(list[1].act.macrotext, "/equipslot 14 item:11122")
    W.combat = true
    eq(W.Keys(ns.Missing()), "", "no swap in a fight")
    W.combat = false
    ns.Missing()
    equip(14, 11122)
    eq(W.Keys(ns.Missing()), "", "worn while mounted")
    mounted = false
    list = ns.Missing()
    eq(W.Keys(list), "BACK_CARROT", "dismounted: the old trinket back")
    eq(list[1].act.macrotext, "/equipslot 14 item:500")
    equip(14, 500)
    eq(W.Keys(ns.Missing()), "", "back on: done")
    eq(ns.SwapBack().CARROT, nil)
    -- The commission in a Plaguelands zone, and in Stratholme by its instance id.
    map = 1423
    eq(W.Keys(ns.Missing()), "SWAP_COMMISSION")
    map, inst = 1429, 329
    eq(W.Keys(ns.Missing()), "SWAP_COMMISSION", "inside Stratholme")
    ns.SetPref("gear", false)
    eq(W.Keys(ns.Missing()), "", "switched off")
    ns.SetPref("gear", true)
    W.items[12846] = 0
    eq(W.Keys(ns.Missing()), "", "not in the bags: nothing")
    -- Taken off by hand: nothing to give back.
    W.items[12846] = 1
    inst = 0; map = 1423
    ns.Missing(); equip(14, 12846); ns.Missing()
    assert(ns.SwapBack().COMMISSION, "noted")
    equip(14, 500); map = 1429
    eq(W.Keys(ns.Missing()), "")
    eq(ns.SwapBack().COMMISSION, nil)
    -- The Seal and the Rune of the Dawn do the same job: the best one in the bags is offered,
    -- and none while any of the three is worn.
    map = 1423
    W.items[13209] = 1
    local l = ns.Missing()
    eq(W.Keys(l), "SWAP_COMMISSION", "the seal")
    eq(l[1].act.macrotext, "/equipslot 13 item:13209")
    W.items[19812] = 1
    eq(ns.Missing()[1].act.macrotext, "/equipslot 13 item:19812", "the rune first")
    equip(13, 13209)
    eq(W.Keys(ns.Missing()), "", "the seal worn: nothing")
    equip(14, 12846); equip(13, 500)
    eq(W.Keys(ns.Missing()), "", "the commission worn in the other slot: nothing")
    equip(14, 500)
    W.items[13209], W.items[19812] = 0, 0
    IsMounted, C_Map, GetInstanceInfo, W.trinkets = nil, nil, nil, nil
end)

test("weapon skill far under its cap shows the weapon, once per skill, with a switch", function()
    Fake({ class = "WARRIOR", mainHand = 5, sub = { [5] = 7, [6] = 7, [7] = 20 } })
    W.offHand = 6
    local skills = { [43] = { name = "Swords", rank = 40, maxRank = 150, modifier = 5 } }
    C_SkillInfo = { GetSkillLineInfoByID = function(id) return skills[id] end }
    local ns = Load()
    local list = ns.Missing()
    eq(W.Keys(list), "SKILL43", "two swords: one entry")
    eq(list[1].text, "Swords skill: 40 of 150")
    eq(list[1].icon, "icon5")
    skills[43].rank = 130
    eq(W.Keys(ns.Missing()), "", "20 under: within the gap")
    ns.SetPref("skillGap", 10)
    eq(W.Keys(ns.Missing()), "SKILL43", "a smaller gap")
    ns.SetPref("weaponSkill", false)
    eq(W.Keys(ns.Missing()), "", "switched off")
    ns.SetPref("weaponSkill", true)
    W.mainHand, W.offHand = 7, nil
    eq(W.Keys(ns.Missing()), "", "a fishing pole has no skill")
    C_SkillInfo = nil
    W.mainHand = 5
    eq(W.Keys(ns.Missing()), "", "no skill API: nothing")
end)

test("weapon skill: casters only the wand, hunters only the ranged weapon, druids none", function()
    -- 5 a mace, 6 a wand, 7 a bow
    local function skillKeys(list)
        local k = {}
        for _, e in ipairs(list) do if e.key:find("^SKILL") then k[#k + 1] = e.key end end
        return table.concat(k, ",")
    end
    local skills = { [54] = { name = "Maces", rank = 1, maxRank = 150 },
                     [228] = { name = "Wands", rank = 20, maxRank = 150 },
                     [45] = { name = "Bows", rank = 10, maxRank = 150 } }
    for _, class in ipairs({ "PRIEST", "MAGE", "WARLOCK" }) do
        Fake({ class = class, mainHand = 5, sub = { [5] = 4, [6] = 19 } })
        C_SkillInfo = { GetSkillLineInfoByID = function(id) return skills[id] end }
        local ns = Load()
        eq(skillKeys(ns.Missing()), "", class .. ": a mace is not its weapon")
        W.ranged = 6
        eq(skillKeys(ns.Missing()), "SKILL228", class .. ": the wand")
    end
    Fake({ class = "HUNTER", mainHand = 5, sub = { [5] = 4, [7] = 2 } })
    C_SkillInfo = { GetSkillLineInfoByID = function(id) return skills[id] end }
    local ns = Load()
    W.ranged = 7
    eq(skillKeys(ns.Missing()), "SKILL45", "hunter: only the bow")
    Fake({ class = "DRUID", mainHand = 5, sub = { [5] = 4 } })
    C_SkillInfo = { GetSkillLineInfoByID = function(id) return skills[id] end }
    ns = Load()
    eq(skillKeys(ns.Missing()), "", "druid: forms, no weapon skill")
    Fake({ class = "WARRIOR", mainHand = 5, sub = { [5] = 4, [7] = 2 } })
    C_SkillInfo = { GetSkillLineInfoByID = function(id) return skills[id] end }
    ns = Load()
    W.ranged = 7
    eq(skillKeys(ns.Missing()), "SKILL54", "warrior: the hands, not the bow")
    C_SkillInfo = nil
end)

test("Righteous Fury is on for a tank unless switched off", function()
    Fake({ class = "PALADIN", known = { 25780 } })
    local ns = Load()
    eq(W.Keys(ns.Missing()), "")
    W.role = "TANK"
    eq(W.Keys(ns.Missing()), "FURY")
    ns.SetTracked("FURY", false)
    eq(W.Keys(ns.Missing()), "")
end)

test("a new reminder plays a sound once, in instances by default", function()
    Fake({ class = "PRIEST", known = { 588 }, instance = "party" })
    local ns = Load()
    ns.Refresh()
    eq(#W.sounds, 1)
    ns.Refresh()
    eq(#W.sounds, 1, "not again for the same one")
    W.known = { 588, 1243 }
    W.instance = nil
    ns.Refresh()
    eq(#W.sounds, 1, "not outside")
end)

test("a buff of yours that comes or goes shows on the next frame", function()
    Fake({ class = "PRIEST", known = { 588 } })
    Load()
    W.RunTimers()
    W.lastDelay = nil
    local before = #W.timers
    W.Fire("UNIT_AURA", "player")
    eq(W.lastDelay, 0, "UNIT_AURA refreshes without the half-second wait")
    W.Fire("UNIT_AURA", "player")
    eq(#W.timers, before + 1, "a burst gives one refresh")
    W.RunTimers()
    W.Fire("BAG_UPDATE_DELAYED")
    eq(W.lastDelay, 0.5, "other events still wait")
end)

test("each class gets its own weapon kit, and only its own", function()
    Fake({})
    local ns = Load()
    for _, class in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }) do
        local kit = ns.KITS[class]
        assert(kit, class .. " has no kit")
        assert(ns.KIT_ICON[kit.kind], kit.kind .. " has no icon")
        for _, tag in ipairs(ns.TAGS) do
            assert(ns.T[tag]["KIT_" .. kit.kind], tag .. " misses KIT_" .. kit.kind)
        end
        for _, name in ipairs(kit.lists or {}) do
            assert(name == "STONES" or type(ns[name]) == "table", class .. ": no list " .. name)
        end
    end
    for _, list in pairs(ns.CLASS_ITEMS) do
        for _, c in ipairs(list) do
            for _, tag in ipairs(ns.TAGS) do assert(ns.T[tag][c.key] and ns.T[tag]["OPT_" .. c.key], tag .. " misses " .. c.key) end
        end
    end
end)

test("a warrior's stones follow the weapon: sharpening for a blade, weight for a mace, both hands", function()
    Fake({ class = "WARRIOR", items = { [2862] = 5, [3239] = 5 }, mainHand = 70, offHand = 71,
           sub = { [70] = 7, [71] = 4 }, instance = "party" })
    local ns = Load()
    eq(W.Keys(ns.Missing()), "FOOD", "stones start off: they cost money")
    ns.SetClassPref("weapon", true)
    local list = ns.Missing()
    eq(W.Keys(list), "WEAPON,WEAPON_OFF,FOOD")
    eq(list[1].act.macrotext, "/use item:2862\n/use 16")
    eq(list[1].icon, "icon2862", "the icon is the stone it will use")
    eq(list[2].act.macrotext, "/use item:3239\n/use 17")
    ns.SetClassPref("main", 3239)
    eq(ns.Missing()[1].act.macrotext, "/use item:3239\n/use 16", "the player's pick comes first")
    W.items[3239] = 0
    eq(ns.Missing()[1].act.macrotext, "/use item:2862\n/use 16", "a pick that is used up falls back")
    eq(ns.WeaponPick("main", true), 2862)
end)

test("a rogue below 20 may use stones; poisons from 20, the picked poison first", function()
    Fake({ class = "ROGUE", level = 15, items = { [2862] = 1, [6947] = 2, [2892] = 2 }, sub = { [1] = 15 } })
    local ns = Load()
    eq(ns.Missing()[1].act.macrotext, "/use item:2862\n/use 16")
    W.level = 30
    eq(ns.Missing()[1].act.macrotext, "/use item:6947\n/use 16", "poisons before stones")
    ns.SetClassPref("main", 2892)
    eq(ns.Missing()[1].act.macrotext, "/use item:2892\n/use 16")
    ns.SetClassPref("weapon", false)
    eq(W.Keys(ns.Missing()), "")
end)

test("a shaman casts the imbue picked, else the best known", function()
    Fake({ class = "SHAMAN", known = { 8017, 8024, 324 }, auras = { "Spell324" } })
    local ns = Load()
    local m = ns.Missing()[1]
    eq(m.key, "WEAPON"); eq(m.act.spell, "Spell8024", "Flametongue before Rockbiter")
    ns.SetClassPref("imbue", 8017)
    eq(ns.Missing()[1].act.spell, "Spell8017")
    ns.SetClassPref("imbue", 8232) -- Windfury, not learned
    eq(ns.Missing()[1].act.spell, "Spell8024")
end)

test("a mage is told about a missing mana gem, a warlock about a healthstone", function()
    Fake({ class = "MAGE", known = { 759, 3552 } })
    local ns = Load()
    local m = ns.Missing()[1]
    eq(m.key, "GEM"); eq(m.act.spell, "Spell3552", "the best conjure spell known")
    W.items[5514] = 1
    eq(W.Keys(ns.Missing()), "", "any gem in the bags counts")
    W.items[5514] = 0
    ns.SetClassPref("gem", false)
    eq(W.Keys(ns.Missing()), "")
    Fake({ class = "WARLOCK", known = { 6201, 6202 }, shards = 5 })
    ns = Load()
    m = ns.Missing()[1]
    eq(m.key, "HEALTHSTONE"); eq(m.act.spell, "Spell6202")
    W.items[19005] = 1
    eq(W.Keys(ns.Missing()), "", "an improved healthstone counts too")
    Fake({ class = "WARLOCK", shards = 5 })
    eq(W.Keys(Load().Missing()), "", "nothing before the spell is learned")
end)

test("old weapon switches move into the class settings", function()
    Fake({ class = "SHAMAN", db = { weapon = false, anyWeapon = true, imbue = 8024 } })
    local ns = Load()
    eq(ns.db.weapon, nil); eq(ns.db.anyWeapon, nil); eq(ns.db.imbue, nil)
    eq(ns.ClassPref("weapon", "ROGUE"), false); eq(ns.ClassPref("weapon", "SHAMAN"), false)
    eq(ns.ClassPref("weapon", "WARRIOR"), true); eq(ns.ClassPref("imbue", "SHAMAN"), 8024)
    eq(ns.ClassPref("weapon", "MAGE"), true)
    Fake({ class = "ROGUE", db = { weapon = true, anyWeapon = false } })
    ns = Load()
    eq(ns.ClassPref("weapon"), true); eq(ns.ClassPref("weapon", "WARRIOR"), false)
end)

test("the window has no show switch and no move button: both are the hub's", function()
    Fake({ class = "PRIEST", known = { 588 } })
    local ns = Load()
    local f = ns.Window()
    eq(rawget(f, "move"), nil)
    for _, g in ipairs(f.grids) do
        for _, c in ipairs(g.cells) do
            local label = c.opt.label
            assert(label ~= "Show the panel" and label ~= "Position", "found " .. tostring(label))
        end
    end
end)

test("the food and weapon picks show the item they use", function()
    Fake({ class = "WARRIOR", items = { [13928] = 1, [2862] = 1 }, sub = { [1] = 7 } })
    local ns = Load()
    local f = ns.Window()
    eq(ns.ShowTab("items"), true)
    eq(f.tiles.food.shown, 13928, "the best food in the bags, as the automatic pick")
    eq(f.tiles.food.mine, false)
    ns.SetPref("foodItem", 20452)
    f.tiles.food:Refresh()
    eq(f.tiles.food.shown, 20452); eq(f.tiles.food.mine, true)
    eq(f.tiles.main.shown, 2862)
    -- An item dropped on a pick becomes the pick.
    GetCursorInfo = function() return "item", 7964 end
    ClearCursor = function() end
    f.tiles.main:GetScript("OnReceiveDrag")(f.tiles.main)
    eq(ns.ClassPref("main"), 7964); eq(f.tiles.main.shown, 7964)
    GetCursorInfo = nil
    f.tiles.main:GetScript("OnClick")(f.tiles.main, "RightButton")
    eq(ns.ClassPref("main"), nil, "right-click clears it")
end)

test("each icon has a short caption of its own under it: MH/OH and what goes on the weapon", function()
    Fake({ class = "ROGUE", level = 30, items = { [6949] = 3 } })
    local ns = Load()
    W.weapon = { false, 0, false, 0 }
    W.offHand = 50
    local list = ns.Missing()
    eq(ns.Caption(list[1]), "MH: poison")
    eq(ns.Caption(list[2]), "OH: poison")
    eq(ns.KitCaption("main", 2862, nil, "POISON"), "MH: stone")
    eq(ns.KitCaption("main", 20747, nil, "OIL"), "MH: oil")
    eq(ns.KitCaption("main", nil, 8232, "IMBUE"), "MH: imbue")
    eq(ns.KitCaption("off", nil, nil, "STONE_OIL"), "OH: stone")
    eq(ns.Caption({ key = "FOOD", text = ns.L.FOOD }), "Well Fed")
    eq(ns.Caption({ key = "BAGS", text = "Free bag slots: 2" }), "Bags")
    ns.SetPref("labels", true)
    ns.SetPref("vertical", false)
    ns.Refresh()
    ns.SetPref("vertical", true)
    ns.Refresh()
end)

test("the hub gets a summary, move and reset", function()
    Fake({ class = "PRIEST", known = { 588 } })
    local got
    GulliToolkit = { Register = function(m) got = m end }
    local ns = Load()
    eq(got.summary(), "Missing: 1")
    got.move(true)
    eq(ns.moving, true)
    got.move(false)
    local fr = got.frames[1]
    eq(fr.key, "panel"); eq(fr.get(), true)
    fr.set(false)
    eq(ns.db.show, false)
    assert(fr.frame(), "the hub gets the panel")
    ns.db.size = 60
    got.reset()
    eq(ns.db.size, 40); eq(ns.db.show, false); eq(ns.db.hudHidden, true)
    GulliToolkit = nil
end)

test("a hunter's aspect click casts the aspect the hunter knows, not one still to learn", function()
    -- Level 7: the spellbook lists Aspect of the Hawk to learn, and the game may still call it known.
    Fake({ class = "HUNTER", known = { 13165, 13163 }, book = { [13165] = "future", [13163] = "spell" } })
    local ns = Load()
    local aspect
    for _, b in ipairs(ns.ClassBuffs("HUNTER")) do if b.key == "ASPECT" then aspect = b end end
    eq(aspect.known, 13163, "Monkey is the one known")
    local m
    for _, e in ipairs(ns.Missing()) do if e.key == "ASPECT" then m = e end end
    eq(m.act.spell, "Spell13163", "the click casts Aspect of the Monkey")
    -- No aspect learned at all: no reminder.
    Fake({ class = "HUNTER", known = { 13165 }, book = { [13165] = "future" } })
    ns = Load()
    for _, e in ipairs(ns.Missing()) do assert(e.key ~= "ASPECT", "no aspect known, no reminder") end
    -- A rank the spellbook finds by its rank 1 id still counts.
    Fake({ class = "HUNTER", book = { [13163] = "spell" } })
    ns = Load()
    for _, b in ipairs(ns.ClassBuffs("HUNTER")) do if b.key == "ASPECT" then eq(b.known, 13163) end end
end)

-- Hunter pet skills --------------------------------------------------------------------------------

-- A hunter with a pet that has Bite 3 (17253 is Bite, 2649 Growl), in Arathi (map 1417).
local BITE, GROWL = 17253, 2649
local function hunter(spec)
    spec = spec or {}
    spec.class = "HUNTER"
    if spec.pet == nil then spec.pet = true end
    spec.petSpells = spec.petSpells or { { spellID = 17256, name = "Spell17253", subName = "Rank 3" } }
    spec.petLevel = spec.petLevel or 32
    spec.level = spec.level or 40
    spec.mapId = spec.mapId or 1417
    spec.parents = spec.parents or { [1417] = 1415, [1453] = 1415, [1411] = 1414 }
    Fake(spec)
    local ns = Load()
    W.toasts = {}
    ns.Skin.Toast = function(o) W.toasts[#W.toasts + 1] = o end
    return ns
end
local function hint(ns, key, all)
    for _, e in ipairs(ns.PetSkills(all)) do if e.key == key then return e end end
end

test("pet skills: a higher rank the pet's level allows is a hint with the beast that teaches it", function()
    local ns = hunter()
    local e = hint(ns, BITE)
    eq(e.rank, 5, "Bite 5 at pet level 32"); eq(e.have, 3); eq(e.how, "tame")
    eq(e.npc, 2563, "Plains Creeper lives in this zone"); eq(e.map, 1417); eq(e.here, true)
    eq(e.label, "Spell17253 5"); eq(e.levels, "32-33"); eq(e.zone, "Area45")
    assert(#e.others > 0 and #e.others <= ns.PET_OTHERS, "other beasts for the tooltip")
    eq(ns.PetWhere(e), "Tame Plains Creeper (level 32-33), Area45")
    -- A pet one level lower: only Bite 4, and nothing once it has it but the rank it waits for.
    ns = hunter({ petLevel = 31 })
    eq(hint(ns, BITE).rank, 4)
    ns = hunter({ petLevel = 31, petSpells = { { spellID = 17257, name = "Spell17253", subName = "Rank 4" } } })
    eq(hint(ns, BITE), nil, "nothing to learn now")
    e = hint(ns, BITE, true)
    eq(e.how, "later"); eq(e.rank, 5); eq(e.level, 32)
    eq(ns.PetWhere(e), ns.L.PS_LATER:format(32))
    eq(#ns.PetHints(), 0, "a rank for later is no panel icon")
    -- The rank comes from the spell's id when the game shows no rank text, or from the name and text.
    ns = hunter({ petSpells = { { spellID = 17257, name = "Spell17253" } } })
    eq(hint(ns, BITE).have, 4)
    ns = hunter({ petSpells = { { name = "Spell17253", subName = "Rank 4" } } })
    eq(hint(ns, BITE).have, 4)
end)

test("pet skills: never a beast above the hunter's level, the nearest place first", function()
    -- Level 31: every beast with Bite 5 is 32 or more, so the hint is the rank a beast can give.
    local ns = hunter({ level = 31 })
    local d = ns.PetData()
    local e = hint(ns, BITE)
    eq(e.rank, 4)
    for level = 10, 60, 7 do
        ns = hunter({ level = level, petLevel = level })
        for _, h in ipairs(ns.PetSkills()) do
            if h.how == "tame" then assert(ns.PetData().npc[h.npc][2] <= level, "a beast the hunter can tame") end
        end
    end
    -- In Kalimdor the beast is one of that continent, not the Arathi spider.
    ns = hunter({ mapId = 1411 })
    e = hint(ns, BITE)
    eq(e.rank, 5)
    eq(d.map[e.area][2], 1414, "a Kalimdor beast")
    eq(e.here, false)
    eq(#ns.PetHints(), 0, "a beast in another zone is no panel icon")
end)

test("pet skills: a rank the hunter knows is taught, a trainer's skill sends to the pet trainer", function()
    local ns = hunter({ cdb = { petKnown = { [BITE] = { [5] = true } } }, known = { 5149 } })
    local e = hint(ns, BITE)
    eq(e.how, "teach"); eq(e.rank, 5); eq(e.here, true)
    eq(ns.PetWhere(e), ns.L.PS_TEACH:format("Spell5149"))
    local m
    for _, x in ipairs(ns.Missing()) do if x.key == "PETSKILL" .. BITE then m = x end end
    assert(m, "the panel shows it")
    eq(m.act.spell, "Spell5149", "a click opens Beast Training")
    eq(m.hint, ns.PetWhere(e)); eq(m.pin, nil)
    -- The game says the hunter knows the rank's spell: the same.
    ns = hunter({ known = { 17258 } })
    eq(hint(ns, BITE).how, "teach")
    -- Growl comes from a pet trainer of the hunter's side, the nearest one.
    ns = hunter({ petSpells = { { spellID = 2649, name = "Spell2649", subName = "Rank 1" } }, petLevel = 20, mapId = 1453 })
    e = hint(ns, GROWL)
    eq(e.how, "trainer"); eq(e.rank, 3); eq(e.who, "Karrina Mekenda"); eq(e.map, 1453); eq(e.here, true)
    eq(ns.PetWhere(e), ns.L.PS_TRAINER:format("Karrina Mekenda") .. ", Area1519")
    for _, x in ipairs(ns.Missing()) do if x.key == "PETSKILL" .. GROWL then m = x end end
    eq(m.pin, e, "a click pins the trainer"); eq(m.act, nil)
    ns = hunter({ petSpells = { { spellID = 2649, name = "Spell2649" } }, petLevel = 20, mapId = 1411, faction = "Horde" })
    e = hint(ns, GROWL)
    eq(e.who, "Harruk", "a Horde trainer for a Horde hunter")
end)

test("pet skills: each hint is told once per pet and rank; the switch and a muted skill stop it", function()
    local ns = hunter()
    local told = ns.CheckPetSkills()
    eq(#told, 1); eq(#W.toasts, 1)
    eq(W.toasts[1].title, ns.L.PS_NEW:format("Spell17253 5"))
    eq(W.toasts[1].buttons[1].text, ns.L.PS_MAP)
    eq(ns.cdb.petTold.Rex[BITE], 5)
    eq(#ns.CheckPetSkills(), 0, "not twice"); eq(#W.toasts, 1)
    -- The pet grows into the next rank: told again. Another pet of another name: told for itself.
    W.petLevel = 40
    ns.PetDirty()
    eq(ns.CheckPetSkills()[1].rank, 6); eq(#W.toasts, 2)
    W.petName, W.petLevel = "Fang", 32
    ns.PetDirty()
    eq(ns.CheckPetSkills()[1].rank, 5); eq(#W.toasts, 3)
    -- The button of a single hint sets the pin and opens the map through the game's own call.
    W.toasts[3].buttons[1].onClick()
    eq(W.maps[1], 1417); eq(W.tainted, nil, "never the global OpenWorldMap")
    -- Several at once are one notice.
    ns = hunter({ petSpells = { { spellID = 17256, name = "Spell17253" }, { spellID = 16827, name = "Spell16827" } } })
    eq(#ns.CheckPetSkills(), 2); eq(#W.toasts, 1)
    eq(W.toasts[1].title, ns.L.PS_NEW_N:format(2)); eq(W.toasts[1].buttons[1].text, ns.L.PS_SHOW)
    -- The switch off: no hint on the panel, nothing told.
    ns = hunter({ db = { petSkills = false } })
    eq(#ns.CheckPetSkills(), 0); eq(#W.toasts, 0)
    for _, x in ipairs(ns.Missing()) do assert(not x.key:find("PETSKILL"), "no panel icon") end
    eq(ns.cdb.petTold.Rex, nil, "nothing marked, so it is told once the switch is on")
    -- A skill the player unticked: listed as off in the window, never told or shown.
    ns = hunter()
    ns.SetPetSkill(BITE, false)
    eq(hint(ns, BITE), nil); eq(hint(ns, BITE, true).off, true)
    eq(#ns.CheckPetSkills(), 0); eq(#W.toasts, 0)
    ns.SetPetSkill(BITE, true)
    eq(#ns.CheckPetSkills(), 1)
    -- The hub's Recent feed gets the same news.
    local news = {}
    ns = hunter()
    GulliToolkit = { Notify = function(key, text) news[#news + 1] = key .. ": " .. text end }
    ns.CheckPetSkills()
    eq(#news, 1); assert(news[1]:find("Reminders: ", 1, true))
    GulliToolkit = nil
end)

test("pet skills: the trainer window, the learn line and the learn event say what the hunter knows", function()
    -- Beast Training lists what the hunter can teach: every row is known, whatever its state.
    local ns = hunter()
    W.trainer = { type = 3, rows = {
        { "Spell17253", "available", 1, 32, "Rank 5" }, { "Spell17253", "used", 1, 24, "Rank 4" },
        { "Header", "header" }, { "Spell999999", "available", 1, 1, "Rank 1" } } }
    eq(ns.ReadPetTrainer(), 2)
    eq(ns.cdb.petKnown[BITE][5], true); eq(ns.cdb.petKnown[BITE][4], true)
    eq(ns.ReadPetTrainer(), 0, "nothing new the second time")
    eq(hint(ns, BITE).how, "teach")
    -- A pet trainer: only what was bought ("used") is known. A profession trainer: nothing.
    ns = hunter()
    W.trainer = { type = 0, rows = { { "Spell2649", "available", 1, 20, "Rank 3" }, { "Spell2649", "used", 1, 10, "Rank 2" } } }
    eq(ns.ReadPetTrainer(), 1)
    eq(ns.cdb.petKnown[GROWL][2], true); eq(ns.cdb.petKnown[GROWL][3], nil)
    ns = hunter()
    W.trainer = { type = 2, rows = { { "Spell2649", "used", 1, 10, "Rank 2" } } }
    eq(ns.ReadPetTrainer(), 0)
    -- The window opening tells the new hint a moment later, once.
    -- The rank was told with its beast before: it is told once more now that it can be taught.
    ns = hunter()
    W.RunTimers()
    eq(#W.toasts, 1); eq(ns.cdb.petTold.Rex[BITE], 5)
    W.trainer = { type = 3, rows = { { "Spell17253", "available", 1, 32, "Rank 5" } } }
    local before = #W.timers
    W.Fire("TRAINER_SHOW")
    W.Fire("TRAINER_UPDATE")
    ns.OnPetEvent("UNIT_PET", "player")
    eq(#W.timers, before + 1, "a burst of events checks once")
    W.RunTimers()
    eq(#W.toasts, 2); eq(W.toasts[2].text, ns.L.PS_TEACH:format("Spell5149"))
    eq(#ns.CheckPetSkills(), 0, "and not again")
    -- The learn line, as plain text and as a link; a line about something else is left alone.
    ns = hunter()
    eq(ns.OnPetChat("You have learned a new ability: Spell17253 (Rank 5)."), true)
    eq(ns.cdb.petKnown[BITE][5], true)
    eq(ns.OnPetChat("You have learned a new spell: |cff71d5ff|Hspell:17259|h[Bite]|h|r."), true)
    eq(ns.cdb.petKnown[BITE][6], true)
    eq(ns.OnPetChat("You have learned a new spell: Spell13163."), false)
    eq(ns.OnPetChat("Rex is hungry."), false)
    ns = hunter()
    W.Fire("LEARNED_SPELL_IN_SKILL_LINE", 17258, 5)
    eq(ns.cdb.petKnown[BITE][5], true)
    W.Fire("LEARNED_SPELL_IN_SKILL_LINE", 13163, 5)
end)

test("pet skills: secret values and a fight never break it; the last list stays in a fight", function()
    local SECRET = {}
    local ns = hunter()
    issecretvalue = function(v) return v == SECRET end
    eq(ns.OnPetChat(SECRET), false)
    W.Fire("CHAT_MSG_SYSTEM", SECRET)
    W.Fire("LEARNED_SPELL_IN_SKILL_LINE", SECRET)
    W.petLevel = SECRET
    local list, why = ns.PetSkills()
    eq(#list, 0); eq(why, "nopet")
    eq(#ns.CheckPetSkills(), 0)
    eq(ns.petError, nil, "no error on the way")
    -- A secret pet name: the hints are kept under "?".
    ns = hunter()
    issecretvalue = function(v) return v == SECRET end
    W.petName = SECRET
    eq(#ns.CheckPetSkills(), 1); eq(ns.cdb.petTold["?"][BITE], 5)
    -- A secret spell id and name in the pet's spellbook: that spell is skipped.
    ns = hunter({ petSpells = { { spellID = SECRET, name = SECRET, subName = SECRET }, { spellID = 17256, name = "Spell17253" } } })
    issecretvalue = function(v) return v == SECRET end
    eq(hint(ns, BITE).rank, 5)
    issecretvalue = nil
    -- In a fight the list is the one from before it, and nothing is told until the fight ends.
    ns = hunter({ petLevel = 31 })
    eq(hint(ns, BITE).rank, 4)
    ns.cdb.petTold.Rex = { [BITE] = 4 }
    W.combat, W.petLevel = true, 32
    W.Fire("UNIT_LEVEL", "pet")
    W.RunTimers()
    eq(hint(ns, BITE).rank, 4, "the list from before the fight"); eq(#W.toasts, 0)
    eq(ns.petWait, true)
    eq(ns.OpenMap(1417), false, "no map in a fight")
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    W.RunTimers()
    eq(#W.toasts, 1); eq(hint(ns, BITE).rank, 5)
    -- No pet out, or a dead one: nothing, and the window says so.
    ns = hunter({ pet = false })
    list, why = ns.PetSkills(true)
    eq(#list, 0); eq(why, "nopet"); eq(#ns.CheckPetSkills(), 0)
    -- An event about somebody else's pet or level does nothing.
    ns = hunter()
    W.RunTimers()
    local before = #W.timers
    ns.OnPetEvent("UNIT_PET", "party1"); ns.OnPetEvent("UNIT_LEVEL", "target")
    eq(#W.timers, before)
end)

test("pet skills: the pin goes on the beast and the map opens through the game's own call", function()
    local ns = hunter()
    local e = hint(ns, BITE)
    eq(ns.PetShowOnMap(e), true)
    eq(W.waypoint.map, 1417); eq(W.tracked, true)
    assert(math.abs(W.waypoint.x - 0.487) < 1e-9 and math.abs(W.waypoint.y - 0.508) < 1e-9, "the spot as a share of the map")
    eq(W.maps[1], 1417); eq(W.tainted, nil, "the global OpenWorldMap is never called")
    -- A beast with no known spot: only its zone's map, no pin.
    W.waypoint, W.maps = nil, {}
    eq(ns.PetShowOnMap({ map = 1445, x = 0, y = 0, who = "Darkfang Spider" }), true)
    eq(W.waypoint, nil); eq(W.maps[1], 1445)
    eq(ns.PetShowOnMap({ who = "A dungeon beast" }), false, "no map, nothing to open")
    -- The window builds for a hunter with the pet card, and with no pet out.
    ns.Toggle()
    ns = hunter({ pet = false })
    ns.Toggle()
    eq(ns.Extras("HUNTER").petSkills, true)
    eq(ns.Extras("HUNTER").hawks, true, "the hawk bar's switch is on the hunter's class card")
    local sample = false
    for _, m in ipairs(ns.Sample()) do if m.key == "PETSKILL" then sample = true end end
    eq(sample, true, "the Unlock mode shows a sample icon")
end)

test("pet skills: another class builds no data, keeps nothing and listens to nothing", function()
    Fake({ class = "PRIEST", pet = true, petSpells = { { spellID = 17256, name = "Spell17253" } } })
    local ns = Load()
    local loads = 0
    local load = ns.PetDataLoad
    ns.PetDataLoad = function() loads = loads + 1; return load() end
    ns.Missing(); ns.Sample(); ns.Toggle()
    W.Fire("UNIT_PET", "player"); W.Fire("TRAINER_SHOW"); W.Fire("CHAT_MSG_SYSTEM", "You have learned a new spell: Spell17253 (Rank 5).")
    W.RunTimers()
    eq(loads, 0, "the data is never built"); eq(ns.cdb, nil); eq(GulliRemindersCharDB, nil)
    eq(ns.Extras("PRIEST").petSkills, nil)
    eq(#ns.PetSkills(), 0); eq(#ns.CheckPetSkills(), 0); eq(#ns.PetHints(), 0)
    -- A hunter builds it only once a pet is asked about.
    Fake({ class = "HUNTER" })
    ns = Load()
    load = ns.PetDataLoad
    ns.PetDataLoad = function() loads = loads + 1; return load() end
    ns.Missing()
    eq(loads, 0, "no pet out, no data")
end)

-- A hunter's hungry pet ---------------------------------------------------------------------------

-- A hunter who knows Feed Pet (6991) with a pet of happiness h; the bags hold W.bag (item ids),
-- the pet eats W.eats[id], W.ilvl[id] is each food's level.
local function feeder(h, spec)
    spec = spec or {}
    spec.known = spec.known or { 6991 }
    spec.petSpells = spec.petSpells or { { spellID = 17257, name = "Spell17253", subName = "Rank 5" } }
    local ns = hunter(spec)
    W.happy, W.bag = h, spec.bag or { 4540, 117, 2287 }
    W.eats = spec.eats or { [4540] = true, [117] = true, [2287] = true }
    W.ilvl = spec.ilvl or { [4540] = 5, [117] = 5, [2287] = 25 }
    C_PetInfo = {
        GetPetHappiness = function() if W.happy then return W.happy, ({ 75, 100, 125 })[W.happy], 0 end end,
        CanPetEatItem = function(id) return W.eats[id] == true end,
    }
    C_Container.GetContainerNumSlots = function(bag) return bag == 0 and #W.bag or 0 end
    C_Container.GetContainerItemID = function(bag, slot) return bag == 0 and W.bag[slot] or nil end
    C_Item.GetItemInfo = function(id) return "I", nil, 1, W.ilvl[id], 1 end
    return ns
end
local function find(ns, key)
    for _, m in ipairs(ns.Missing()) do if m.key == key then return m end end
end

test("hungry pet: yellow or red shows, a click casts Feed Pet with the food that suits the pet", function()
    local ns = feeder(2)
    local m = find(ns, "PETFEED")
    assert(m, "a content (yellow) pet is a reminder")
    eq(m.text, ns.L.PETFEED:format(100))
    eq(m.act.type, "macro")
    -- Pet level 32: food of level 22 or more makes it happy, so the level 25 one, not the low ones.
    eq(m.act.macrotext, "/cast Spell6991\n/use item:2287")
    eq(m.icon, "icon2287")
    ns = feeder(1)
    eq(find(ns, "PETFEED").text, ns.L.PETFEED:format(75), "red: 75%")
    -- Happy (green): nothing.
    ns = feeder(3)
    eq(find(ns, "PETFEED"), nil)
    -- Only low food: the highest of it. Food the pet does not eat never.
    ns = feeder(2, { bag = { 4540, 117, 999 }, eats = { [4540] = true, [117] = true }, ilvl = { [4540] = 5, [117] = 15, [999] = 40 } })
    eq(find(ns, "PETFEED").act.macrotext, "/cast Spell6991\n/use item:117")
    -- Nothing it eats: shown, with no click and the "none in your bags" line.
    ns = feeder(2, { eats = {} })
    m = find(ns, "PETFEED")
    eq(m.none, true); eq(m.act, nil)
end)

test("hungry pet: the switch, no pet, a dead pet, eating now, a fight and another class stop it", function()
    local ns = feeder(2, { db = { petFeed = false } })
    eq(find(ns, "PETFEED"), nil, "the switch off")
    ns = feeder(2)
    W.pet = false
    eq(find(ns, "PETFEED"), nil, "no pet")
    ns = feeder(2)
    UnitIsDead = function(u) return u == "pet" end
    eq(find(ns, "PETFEED"), nil, "a dead pet")
    UnitIsDead = function() return false end
    ns = feeder(2)
    W.auras = { "Spell1539" }
    eq(find(ns, "PETFEED"), nil, "eating now")
    W.auras = {}
    ns = feeder(2, { known = {} })
    eq(find(ns, "PETFEED"), nil, "Feed Pet not learned")
    ns = feeder(2)
    W.fight = true
    InCombatLockdown = function() return true end
    eq(find(ns, "PETFEED"), nil, "never in a fight")
    InCombatLockdown = function() return false end
    -- The game hides the happiness: nothing, and no error.
    ns = feeder(2)
    issecretvalue = function(v) return v == 2 end
    eq(find(ns, "PETFEED"), nil)
    issecretvalue = nil
    -- A priest has no such reminder.
    Fake({ class = "PRIEST", pet = true, known = { 6991 } })
    ns = Load()
    C_PetInfo = { GetPetHappiness = function() return 1, 75, 0 end, CanPetEatItem = function() return true end }
    eq(find(ns, "PETFEED"), nil)
    eq(ns.Extras("PRIEST").petFeed, nil)
    eq(ns.Extras("PRIEST").hawks, nil, "only a hunter's window has the hawk bar switch")
end)

test("pet skills: the switch on the card stops the hints and empties the card", function()
    local ns = hunter()
    ns.Window()
    ns.SetPref("petSkills", false)
    W.petLevel = 40
    ns.PetDirty()
    eq(#ns.CheckPetSkills(), 0, "nothing told once off")
    eq(#ns.PetHints(), 0, "no panel icon")
end)

test("pet skills: the data is whole", function()
    local ns = hunter()
    local d = ns.PetData()
    local skills, ranks = 0, 0
    for key, list in pairs(d.skills) do
        skills = skills + 1
        eq(list[1][1], key, "a skill is named by its rank 1 spell")
        local before = 0
        for n, r in ipairs(list) do
            ranks = ranks + 1
            assert(type(r[1]) == "number" and type(r[2]) == "number", "rank " .. n .. " of " .. key)
            assert(r[2] >= before and r[2] >= 1 and r[2] <= 60, "pet levels go up: " .. key)
            before = r[2]
            eq(d.bySpell[r[1]][1], key); eq(d.bySpell[r[1]][2], n)
        end
    end
    assert(skills >= 30 and ranks >= 150, "the skills are there: " .. skills .. ", " .. ranks)
    local beasts = 0
    for spell, list in pairs(d.teach) do
        local at = d.bySpell[spell]
        assert(at, "a taught spell is a rank of a skill: " .. spell)
        assert(not d.skills[at[1]].t, "a trainer's skill has no beasts: " .. spell)
        for _, id in ipairs(list) do
            local b = d.npc[id]
            assert(b, "a beast without a row: " .. id)
            assert(type(b[1]) == "string" and b[1] ~= "" and b[2] <= b[3], "a beast's name and levels: " .. id)
            assert(b[4] == 0 or d.map[b[4]] or b[7] == 1 or b[5] == 0, "a beast with a spot has a map: " .. id)
        end
    end
    for _ in pairs(d.npc) do beasts = beasts + 1 end
    assert(beasts >= 300, "the beasts are there: " .. beasts)
    assert(#d.trainers >= 10, "the pet trainers are there")
    for _, t in ipairs(d.trainers) do
        assert(t[2] == "A" or t[2] == "H" or t[2] == "AH", "a trainer's side: " .. t[1])
        assert(d.map[t[3]], "a trainer's zone has a map: " .. t[1])
    end
    for _, m in pairs(d.map) do assert(type(m[1]) == "number", "a map id") end
end)


-- The Elemental Attractor ------------------------------------------------------------------------

test("attractor: in a dungeon without Magical Awareness a click uses the item, Horde or Alliance", function()
    Fake({ class = "WARRIOR", items = { [281371] = 1 }, db = { food = false } })
    local ns = Load()
    W.instance = "party"
    local m = ns.Missing()[1]
    eq(W.Keys(ns.Missing()), "ATTRACTOR")
    eq(m.act.type, "item"); eq(m.act.item, "item:281371")
    eq(m.text, ns.L.ATTRACTOR:format("Spell1297774")); eq(m.icon, "icon281371")
    W.auras = { "Spell1297774" }
    eq(W.Keys(ns.Missing()), "", "the buff is on")
    W.auras = {}
    W.instance = "raid"
    eq(W.Keys(ns.Missing()), "ATTRACTOR", "a raid too")
    -- The Alliance's Arcane Censer gives the same buff.
    W.items = { [275730] = 1 }
    eq(ns.Missing()[1].act.item, "item:275730")
end)

test("attractor: the switch, outside a dungeon, no item in the bags and a hidden aura stop it", function()
    Fake({ class = "WARRIOR", items = { [281371] = 1 }, db = { food = false, attractor = false } })
    local ns = Load()
    W.instance = "party"
    eq(W.Keys(ns.Missing()), "", "the switch off")
    ns.SetPref("attractor", true)
    eq(W.Keys(ns.Missing()), "ATTRACTOR")
    W.instance = nil
    eq(W.Keys(ns.Missing()), "", "in the open world")
    W.instance = "pvp"
    eq(W.Keys(ns.Missing()), "", "a battleground")
    W.instance = "party"
    W.items = {}
    eq(W.Keys(ns.Missing()), "", "no item")
    eq(ns.DEFAULTS.attractor, true, "on at first")
end)

test("the Buff Advisor kit: both drink places are drinks, under one switch", function()
    local FakeApi = dofile("tests/fakeapis.lua")
    Fake({ class = "PRIEST", db = { food = false, attractor = false } })
    local ns = Load()
    FakeApi.BuffAdvisor({
        { slot = "drink", item = 18284, name = "Kreeg's Stout Beatdown", icon = "k", count = 2, optional = false },
        { slot = "drink2", item = 21151, name = "Rumsey Rum Black Label", icon = "r", count = 4, optional = false },
    })
    W.instance = "raid"
    eq(W.Keys(ns.Missing()), "KIT_DRINK,KIT_DRINK2")
    eq(ns.Missing()[1].cap, ns.L.CAP_KIT_DRINK); eq(ns.Missing()[2].cap, ns.L.CAP_KIT_DRINK, "the second place is a drink too")
    eq(ns.Missing()[2].act.item, "item:21151")
    ns.SetKitKind("drink", false)
    eq(W.Keys(ns.Missing()), "", "one switch for both places")
    ns.SetKitKind("drink", true)
    ns.SetKitItem(21151, false)
    eq(W.Keys(ns.Missing()), "KIT_DRINK", "one drink without a reminder")
    ns.SetKitItem(21151, true)
    FakeApi.BuffAdvisor(nil)
end)

test("the Buff Advisor kit: in a raid its items in the bags are reminders, a click uses the item", function()
    local FakeApi = dofile("tests/fakeapis.lua")
    Fake({ class = "WARRIOR", db = { food = false, attractor = false } })
    local ns = Load()
    FakeApi.BuffAdvisor({
        { slot = "flask", item = 13510, name = "Flask of the Titans", icon = "flaskicon", count = 1, optional = false, unsure = false },
        { slot = "elixir1", item = 13452, name = "Elixir of the Mongoose", icon = "e", count = 3, left = 60, optional = false },
        { slot = "food", item = 13934, name = "Mightfish Steak", icon = "f", count = 5, optional = false },
        { slot = "main", item = 12404, name = "Dense Sharpening Stone", icon = "s", count = 5, optional = false },
        { slot = "boss", item = 13457, name = "Greater Fire Protection Potion", icon = "p", count = 2, optional = true },
        { slot = "combat", item = 13442, name = "Mighty Rage Potion", icon = "r", count = 2, optional = true },
        { slot = "health", item = 13446, name = "Major Healing Potion", icon = "h", count = 2, optional = false },
        { slot = "resource", item = 13442, name = "Mighty Rage Potion", icon = "r", count = 2, optional = false },
        { slot = "prepot", item = 13442, name = "Mighty Rage Potion", icon = "r", count = 2, optional = false },
    })
    eq(W.Keys(ns.Missing()), "", "not in the open world")
    W.instance = "party"
    eq(W.Keys(ns.Missing()), "", "nor in a dungeon")
    W.instance = "raid"
    eq(W.Keys(ns.Missing()), "KIT_FLASK,KIT_ELIXIR1,KIT_FOOD,KIT_BOSS", "weapons and fight potions are left out")
    local m = ns.Missing()[1]
    eq(m.act.type, "item"); eq(m.act.item, "item:13510")
    eq(m.text, ns.L.KIT:format("Flask of the Titans")); eq(m.icon, "flaskicon"); eq(m.cap, ns.L.CAP_KIT_FLASK)
    -- the caption names the kind of slot, never just "Kit"
    eq(ns.Missing()[2].cap, ns.L.CAP_KIT_ELIXIR); eq(ns.Missing()[3].cap, ns.L.CAP_KIT_FOOD); eq(ns.Missing()[4].cap, ns.L.CAP_KIT_BOSS)
    eq(ns.Missing()[2].left, 60, "one that ends soon keeps its time")
    -- the food reminder is this module's own
    ns.SetPref("food", true)
    local keys = W.Keys(ns.Missing())
    assert(not keys:find("KIT_FOOD", 1, true), "no second food reminder: " .. keys)
    ns.SetPref("food", false)
    -- the switch
    ns.SetPref("kit", false)
    eq(W.Keys(ns.Missing()), "")
    ns.SetPref("kit", true)
    eq(ns.DEFAULTS.kit, true, "on at first")
    -- the player's own picks: a kind of slot, or one item, without a reminder
    eq(ns.HasKit(), true)
    ns.SetKitKind("boss", false)
    eq(W.Keys(ns.Missing()), "KIT_FLASK,KIT_ELIXIR1,KIT_FOOD", "no boss protection")
    eq(ns.KitKindOn("boss"), false); eq(ns.KitKindOn("flask"), true)
    ns.SetKitKind("elixir", false)
    eq(W.Keys(ns.Missing()), "KIT_FLASK,KIT_FOOD", "both elixir slots are one kind")
    ns.SetKitKind("boss", true); ns.SetKitKind("elixir", true)
    eq(ns.Missing()[4].kitItem, 13457)
    ns.SetKitItem(13457, false)
    eq(W.Keys(ns.Missing()), "KIT_FLASK,KIT_ELIXIR1,KIT_FOOD", "that one potion is off")
    eq(table.concat(ns.KitItemsOff(), ","), "13457")
    ns.SetKitItem(13510, false)
    eq(table.concat(ns.KitItemsOff(), ","), "13457,13510")
    eq(W.Keys(ns.Missing()), "KIT_ELIXIR1,KIT_FOOD")
    ns.SetKitItem(13457, true); ns.SetKitItem(13510, true)
    eq(#ns.KitItemsOff(), 0)
    eq(W.Keys(ns.Missing()), "KIT_FLASK,KIT_ELIXIR1,KIT_FOOD,KIT_BOSS")
    -- a broken save of either is mended, never an error
    ns.db.kitOff, ns.db.kitItemOff = "x", 5
    eq(W.Keys(ns.Missing()), "KIT_FLASK,KIT_ELIXIR1,KIT_FOOD,KIT_BOSS")
    eq(type(ns.db.kitOff), "table"); eq(type(ns.db.kitItemOff), "table")
    -- where the kit is reminded is its row of the place table: raids at first, any spot by its switch
    local ALL = "KIT_FLASK,KIT_ELIXIR1,KIT_FOOD,KIT_BOSS"
    eq(ns.PlaceOn("kit", "raid"), true); eq(ns.PlaceOn("kit", "dungeon"), false)
    eq(ns.PlaceOn("kit", "pvp"), false); eq(ns.PlaceOn("kit", "world"), false); eq(ns.PlaceOn("kit", "city"), false)
    for _, g in ipairs({ "class", "items", "checks" }) do
        for _, spot in ipairs(ns.SPOTS) do ns.SetPlace(g, spot, false) end
    end
    ns.SetPlace("kit", "pvp", true)
    W.instance = "pvp"; eq(W.Keys(ns.Missing()), ALL, "in a battleground")
    W.instance = "arena"; eq(W.Keys(ns.Missing()), ALL, "an arena is PvP too")
    W.instance = "party"; eq(W.Keys(ns.Missing()), "", "dungeons are still off")
    ns.SetPlace("kit", "dungeon", true); eq(W.Keys(ns.Missing()), ALL)
    W.instance = nil; eq(W.Keys(ns.Missing()), "")
    ns.SetPlace("kit", "world", true); eq(W.Keys(ns.Missing()), ALL, "in the open world")
    W.resting = true; eq(W.Keys(ns.Missing()), "", "a city is its own spot")
    ns.SetPlace("kit", "city", true); eq(W.Keys(ns.Missing()), ALL)
    W.resting = false
    ns.SetPlace("kit", "raid", false)
    W.instance = "raid"; eq(W.Keys(ns.Missing()), "", "raids switched off")
    ns.db.places = "x"
    W.instance = "raid"; eq(W.Keys(ns.Missing()), ALL, "a broken save is back to raids only")
    W.instance = "pvp"; eq(W.Keys(ns.Missing()), "")
    W.instance = "raid"
    -- an odd answer, an older addon, no addon: nothing, no error
    FakeApi.BuffAdvisor("odd")
    eq(W.Keys(ns.Missing()), "")
    GulliBuffAdvisor = { Missing = function() error("broken") end }
    eq(W.Keys(ns.Missing()), "")
    GulliBuffAdvisor = { Missing = function() return { 5, { slot = 1 }, { slot = "flask" } } end }
    eq(W.Keys(ns.Missing()), "")
    GulliBuffAdvisor = {}
    eq(W.Keys(ns.Missing()), "")
    FakeApi.BuffAdvisor(nil)
    eq(W.Keys(ns.Missing()), "")
    eq(ns.HasKit(), false, "its settings show only with Buff Advisor")
end)

-- A hunter's hawk bar --------------------------------------------------------------------------

local HAWK, DISMISS = 1293241, 2641

test("the hawk bar is off at first, only a hunter gets it, and the switch shows it", function()
    local got
    Fake({ class = "PRIEST", fresh = true })
    GulliToolkit = { Register = function(m) got = m end }
    local ns = Load()
    eq(#got.frames, 1, "a priest has only the panel")
    eq(ns.DEFAULTS.hawks, false, "off at first")
    Fake({ class = "HUNTER", fresh = true, known = { HAWK } })
    GulliToolkit = { Register = function(m) got = m end }
    ns = Load()
    eq(#got.frames, 2, "a hunter also has the hawk bar")
    eq(got.frames[2].key, "hawks")
    eq(got.frames[2].get(), false)
    eq(ns.HawkBarShown(), false)
    eq(ns.HawkFrame() ~= nil, true, "built for the Unlock mode when asked")
    got.frames[2].set(true)
    eq(ns.db.hawks, true)
    eq(ns.HawkBarShown(), true)
    eq(_G.GulliRemindersHawks:IsShown(), true)
    W.known = {}
    eq(ns.HawkBarShown(), false, "not without the spell")
    GulliToolkit = nil
end)

test("with Gulli Combat the hawk bar shows nowhere here, and it may ask for the switch and place", function()
    local got
    Fake({ class = "HUNTER", known = { HAWK }, db = { hawks = true, hawkPoint = { "CENTER", "CENTER", 4, 5 } } })
    GulliToolkit = { Register = function(m) got = m end }
    GulliCombat = { api = 1, HasHawks = function() return true end }
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    eq(#got.frames, 1)
    eq(ns.HawkBarShown(), false)
    ns.moving = true
    eq(ns.HawkBarShown(), false, "nor in the Unlock mode")
    eq(ns.Extras("HUNTER").hawks, false)
    local h = GulliReminders.HawkBar()
    eq(h.shown, true)
    eq(h.point[4], 5)
    h.point[4] = 9
    eq(ns.db.hawkPoint[4], 5, "a copy")
    GulliToolkit, GulliCombat = nil, nil
end)

test("loading builds no hawk bar while it is off", function()
    _G.GulliRemindersHawks = nil
    Fake({ class = "HUNTER", fresh = true, known = { HAWK } })
    Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", HAWK)
    eq(_G.GulliRemindersHawks, nil)
end)

test("without the totem slots the casts count: two at most, 18 seconds, Dismiss Pet ends them", function()
    Fake({ class = "HUNTER", known = { HAWK }, db = { hawks = true } })
    local ns = Load()
    eq(#ns.Hawks(), 0)
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", HAWK)
    W.now = W.now + 4
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "b", HAWK)
    local v = ns.HawkView()
    eq(v.count, 2)
    eq(math.floor(v.slots[1].left + 0.5), 18, "the newest first")
    eq(math.floor(v.slots[2].left + 0.5), 14)
    W.now = W.now + 2
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c", HAWK)
    v = ns.HawkView()
    eq(v.count, 2, "a third replaces the oldest")
    eq(math.floor(v.slots[2].left + 0.5), 16)
    W.now = W.now + 17
    eq(ns.HawkView().count, 1, "the older one flew off")
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "d", HAWK)
    eq(ns.HawkView().count, 1, "another player's hawk does not count")
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "e", DISMISS)
    eq(ns.HawkView().count, 0, "Dismiss Pet sends the hawks away")
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "f", HAWK)
    W.Fire("PLAYER_DEAD")
    eq(ns.HawkView().count, 0, "nothing flies on after a death")
end)

test("another rank counts by its name", function()
    Fake({ class = "HUNTER", known = { HAWK }, db = { hawks = true } })
    local name = C_Spell.GetSpellName
    C_Spell.GetSpellName = function(id) if id == 1293400 then return name(HAWK) end return name(id) end
    local ns = Load()
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", 1293400)
    eq(ns.HawkView().count, 1)
end)

test("the totem slots are the game's truth once a hawk was read there; secret values are left alone", function()
    Fake({ class = "HUNTER", known = { HAWK }, db = { hawks = true } })
    W.totems = {}
    GetTotemInfo = function(slot)
        local t = W.totems[slot]
        if not t then return false, "", 0, 0, "" end
        return true, t.name, t.start, t.dur, t.icon, 1, t.spell or 0
    end
    local ns = Load()
    W.totems[1] = { name = "Searing Totem", start = W.now, dur = 30, icon = 5 }
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", HAWK)
    eq(ns.HawkView().count, 1, "no hawk in the slots yet: the cast counts")
    W.now = W.now + 2
    W.totems[2] = { name = "Spell" .. HAWK, start = W.now - 10, dur = 18, icon = 9 }
    local v = ns.HawkView()
    eq(v.count, 1, "the slot's hawk, not another totem")
    eq(math.floor(v.slots[1].left + 0.5), 8, "its time from the slot")
    W.totems[2] = { name = "Hawk", start = W.now - 10, dur = 18, icon = 9, spell = 1293527 }
    eq(ns.HawkView().count, 1, "a slot of another name is a hawk by its spell id")
    W.totems[2] = nil
    eq(ns.HawkView().count, 0, "a hawk gone from the slots is gone, the cast does not hold it")
    issecretvalue = function(x) return x == "SECRET" end
    W.totems[3] = { name = "SECRET", start = "SECRET", dur = 18, icon = 1 }
    eq(ns.HawkView().count, 0, "a secret slot is skipped")
    issecretvalue = nil
end)

test("in a fight the game hides the totem slots: the bar goes on from the casts", function()
    Fake({ class = "HUNTER", known = { HAWK }, db = { hawks = true } })
    W.totems = {}
    GetTotemInfo = function(slot)
        local t = W.totems[slot]
        if not t then return false, "", 0, 0, "" end
        return t.have == nil and true or t.have, t.name, t.start, t.dur, t.icon, 1, t.spell or 0
    end
    local ns = Load()
    W.totems[1] = { name = "Hawk", start = W.now - 4, dur = 18, icon = 9, spell = HAWK }
    eq(ns.HawkView().count, 1, "out of a fight the slot is read")
    -- The fight starts: every slot comes back secret.
    issecretvalue = function(x) return x == "SECRET" end
    W.totems[1] = { have = "SECRET", name = "SECRET", start = "SECRET", dur = "SECRET", icon = "SECRET" }
    local v = ns.HawkView()
    eq(v.count, 1, "the hawk read before the fight still flies")
    eq(math.floor(v.slots[1].left + 0.5), 14, "with its time")
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", HAWK)
    eq(ns.HawkView().count, 2, "a hawk cast in the fight counts at once")
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "b", HAWK)
    eq(ns.HawkView().count, 2, "a third replaces the oldest")
    W.now = W.now + 19
    eq(ns.HawkView().count, 0, "they run out in the fight too")
    issecretvalue = nil
end)

test("in a fight the game hides the spell of a cast too: a cast and a totem change make a hawk", function()
    Fake({ class = "HUNTER", known = { HAWK }, db = { hawks = true } })
    W.totems = {}
    GetTotemInfo = function(slot)
        local t = W.totems[slot]
        if not t then return false, "", 0, 0, "" end
        return t.have == nil and true or t.have, t.name, t.start, t.dur, t.icon, 1, t.spell or 0
    end
    local ns = Load()
    W.totems[1] = { name = "Hawk", start = W.now - 10, dur = 18, icon = 9, spell = HAWK }
    W.totems[2] = { name = "Hawk", start = W.now - 4, dur = 18, icon = 9, spell = HAWK }
    eq(ns.HawkView().count, 2, "two hawks before the fight")
    issecretvalue = function(x) return x == "SECRET" end
    for i = 1, 2 do W.totems[i] = { have = "SECRET", name = "SECRET", start = "SECRET", dur = "SECRET", icon = "SECRET" } end
    -- A cast whose spell the game hides, with no totem change: some other spell, nothing counts.
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "SECRET", "SECRET")
    W.now = W.now + 2
    local v = ns.HawkView()
    eq(v.count, 2, "another spell changes nothing")
    eq(math.floor(v.slots[2].left + 0.5), 6, "the oldest keeps its time")
    -- The third hawk: a hidden cast and a totem change at once replace the oldest.
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "SECRET", "SECRET")
    W.Fire("PLAYER_TOTEM_UPDATE", 1)
    v = ns.HawkView()
    eq(v.count, 2, "still two")
    eq(math.floor(v.slots[1].left + 0.5), 18, "the new hawk has its full time")
    eq(math.floor(v.slots[2].left + 0.5), 12, "the oldest went, the younger one stays")
    -- The totem change may come first too.
    W.now = W.now + 1
    W.Fire("PLAYER_TOTEM_UPDATE", 2)
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "SECRET", "SECRET")
    eq(math.floor(ns.HawkView().slots[2].left + 0.5), 17, "a fourth replaces the oldest again")
    -- A readable cast GUID names the spell even when its id is hidden.
    W.now = W.now + 1
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3-0-0-0-" .. HAWK .. "-0001", "SECRET")
    v = ns.HawkView()
    eq(math.floor(v.slots[1].left + 0.5), 18, "the GUID's spell counts at once")
    eq(math.floor(v.slots[2].left + 0.5), 17)
    -- A hawk that runs out while another spell is cast is no new hawk.
    W.now = W.now + 17
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "SECRET", "SECRET")
    W.Fire("PLAYER_TOTEM_UPDATE", 2)
    eq(ns.HawkView().count, 1, "the hawk that ran out is gone, no new one came")
    issecretvalue = nil
end)

test("a hawk that starts the fight counts, though its slot comes only after the fight hid them", function()
    Fake({ class = "HUNTER", known = { HAWK }, db = { hawks = true } })
    W.totems = {}
    GetTotemInfo = function(slot)
        local t = W.totems[slot]
        if not t then return false, "", 0, 0, "" end
        return t.have == nil and true or t.have, t.name, t.start, t.dur, t.icon, 1, t.spell or 0
    end
    local ns = Load()
    -- A hawk was read from the slots earlier, so the slots are the truth while readable.
    W.totems[1] = { name = "Hawk", start = W.now - 17, dur = 18, icon = 9, spell = HAWK }
    eq(ns.HawkView().count, 1)
    W.now = W.now + 2
    W.totems[1] = nil
    eq(ns.HawkView().count, 0, "it ran out")
    -- Out of a fight the cast is read, the bar repaints before the slot is filled.
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", HAWK)
    eq(ns.HawkView().count, 1, "the cast counts before its slot shows")
    -- The fight starts and hides the slots; the slot's own change is no second hawk.
    issecretvalue = function(x) return x == "SECRET" end
    W.Fire("PLAYER_REGEN_DISABLED")
    W.totems[1] = { have = "SECRET", name = "SECRET", start = "SECRET", dur = "SECRET", icon = "SECRET" }
    W.Fire("PLAYER_TOTEM_UPDATE", 1)
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "SECRET", "SECRET")
    W.now = W.now + 3
    local v = ns.HawkView()
    eq(v.count, 1, "one hawk flies in the fight")
    eq(math.floor(v.slots[1].left + 0.5), 15, "with its time")
    issecretvalue = nil
end)

test("the Unlock mode shows sample hawks to place the bar", function()
    Fake({ class = "HUNTER", fresh = true, known = { HAWK } })
    local ns = Load()
    ns.Move(true)
    eq(ns.HawkBarShown(), true)
    local v = ns.HawkView()
    eq(v.sample, true)
    eq(v.count, 2)
    ns.Move(false)
    eq(ns.HawkBarShown(), false, "off again after the mode")
    eq(_G.GulliRemindersHawks:IsShown(), false)
end)

test("the window: tabs by group, the kit's tab only with Buff Advisor, one table of places", function()
    Fake({ class = "PRIEST", known = { 1243 } })
    local ns = Load()
    ns.Toggle()
    local parts = ns.Parts()
    eq(table.concat(parts.tabs, " "), "class items checks where look", "no kit tab without Buff Advisor")
    eq(ns.ShowTab("kit"), false)
    eq(ns.ShowTab("where"), true)
    local tbl = ns.Parts().table
    eq(tbl.cells.items.world ~= nil, true, "a switch per group and spot")
    eq(tbl.cells.kit, nil, "no kit row without Buff Advisor")
    eq(tbl.cells.items.world:GetChecked(), false)
    tbl.cells.items.world:GetScript("OnClick")(tbl.cells.items.world)
    eq(ns.PlaceOn("items", "world"), true, "the switch sets the place")
    eq(ns.db.places.items.world, true)
    for _, key in ipairs(parts.tabs) do eq(ns.ShowTab(key), true, key) end
    _G.GulliBuffAdvisor = { api = 1, Missing = function() return {} end }
    Fake({ class = "PRIEST", known = { 1243 } })
    local ns2 = Load()
    ns2.Toggle()
    eq(table.concat(ns2.Parts().tabs, " "), "class items kit checks where look")
    eq(ns2.ShowTab("where"), true)
    eq(ns2.Parts().table.cells.kit.raid:GetChecked(), true, "the kit's row, raids on at first")
    _G.GulliBuffAdvisor = nil
end)

test("a column higher than its limit goes on in a second column beside it", function()
    Fake({})
    local ns = Load()
    ns.SetPref("vertical", true)
    ns.SetPref("size", 40)
    ns.Move(true)
    local panel = ns.PanelFrame()
    assert(panel.mover and panel.mover.height == ns.COLUMN_HEIGHT, "its grip in the Unlock mode")
    eq(ns.COLUMN_HEIGHT.get(), 600)
    eq(ns.ColumnRows(40), 13, "thirteen icons of 40 under 600")
    ns.COLUMN_HEIGHT.set(176)
    eq(ns.db.columnMax, 180)
    eq(ns.ColumnRows(40), 4)
    eq(ns.ColumnRows(64), 2)
    ns.COLUMN_HEIGHT.set(60)
    eq(ns.ColumnRows(64), 1, "at least one icon a column")
    ns.Refresh()
    ns.COLUMN_HEIGHT.set(nil)
    eq(ns.db.columnMax, nil)
    ns.Move(false)
end)

test("a broken or old save loads: what nothing can use goes, the rest stays", function()
    local db = { show = true, hudHidden = true, track = { FORTITUDE = "yes", INNER_FIRE = false }, classes = { PRIEST = 5, ROGUE = { main = "x", weapon = true, off = 7 } },
        custom = { 7, { id = "6451", kind = "count" }, { id = 13452 }, { id = 6451, kind = "count", min = "many" }, { spell = 6673 }, {} },
        petOff = { GROWL = 3 }, kitOff = "no", kitItemOff = { [5] = true, [6] = "x" }, swapBack = { CARROT = "x" }, size = "40",
        soonMin = "3", ammoMin = {}, foodItem = "bread", point = { "MIDDLE", 1, 2 }, hawkPoint = { "CENTER", 5 } }
    Fake({ class = "PRIEST", known = { 1243, 588, 6673 }, db = db, instance = "party" })
    local ns = Load()
    eq(W.Keys(ns.Missing()), "FORTITUDE,FOOD,CUSTOM1,CUSTOM2,CUSTOM3")
    eq(ns.db.track.INNER_FIRE, false, "a good setting stays")
    eq(#ns.db.custom, 3)
    eq(ns.db.custom[2].min, 5)
    eq(ns.db.classes.PRIEST, nil)
    eq(ns.db.classes.ROGUE.main, nil); eq(ns.db.classes.ROGUE.off, 7); eq(ns.db.classes.ROGUE.weapon, true)
    eq(ns.db.size, 40); eq(ns.db.soonMin, 3); eq(ns.db.ammoMin, 200)
    eq(ns.db.foodItem, nil); eq(ns.db.point, nil); eq(ns.db.hawkPoint, nil)
    eq(ns.db.kitItemOff[5], true); eq(ns.db.kitItemOff[6], nil)
    eq(ns.SwapBack().CARROT, nil)
    ns.Refresh(); ns.Toggle(); ns.HawkFrame()
    -- places that are good stay
    Fake({ db = { show = true, hudHidden = true, point = { "TOP", 1, -2 }, hawkPoint = { "CENTER", "CENTER", 3, 4 } } })
    ns = Load()
    eq(ns.db.point[3], -2); eq(ns.db.hawkPoint[4], 4)
    -- a hunter's own notes
    Fake({ class = "HUNTER" })
    GulliRemindersCharDB = { petKnown = { GROWL = 4 }, petTold = { Rex = { GROWL = "x", BITE = 2 }, Fang = 1 } }
    ns = Load()
    eq(ns.cdb.petKnown.GROWL, nil); eq(ns.cdb.petTold.Fang, nil)
    eq(ns.cdb.petTold.Rex.GROWL, nil); eq(ns.cdb.petTold.Rex.BITE, 2)
    GulliRemindersCharDB = nil
end)

test("what a swap took the place of is each character's own", function()
    Fake({ class = "WARRIOR", items = { [500] = 1 }, db = { show = true, hudHidden = true, swapBack = { CARROT = { slot = 14, item = 500 } } } })
    W.trinkets = { [14] = 11122 }
    local guid = "Player-1-A"
    UnitGUID = function() return guid end
    IsMounted = function() return false end
    C_Item.IsEquippedItem = function(id) return W.trinkets[13] == id or W.trinkets[14] == id end
    local ns = Load()
    eq(W.Keys(ns.Missing()), "BACK_CARROT", "an older save's note still counts")
    -- another character of the account, without the carrot
    guid = "Player-1-B"
    W.trinkets = {}
    eq(W.Keys(ns.Missing()), "")
    guid = "Player-1-A"
    W.trinkets = { [14] = 11122 }
    eq(W.Keys(ns.Missing()), "BACK_CARROT", "the first one's trinket is not forgotten")
    eq(ns.DEFAULTS.swapBack, nil, "no setting, so never exported")
    UnitGUID = nil
end)

test("answers the game hides: no error, and nothing hidden is called missing", function()
    local SECRET = {}
    Fake({ class = "ROGUE", level = 30 })
    issecretvalue = function(v) return rawequal(v, SECRET) end
    local ns = Load()
    W.weapon = { SECRET, SECRET, SECRET, SECRET }
    eq(W.Keys(ns.Missing()), "", "a hidden weapon buff is not a missing one")
    Fake({ class = "PRIEST", known = { 1243 } })
    issecretvalue = function(v) return rawequal(v, SECRET) end
    C_Secrets = { ShouldAurasBeSecret = function() return SECRET end }
    ns = Load()
    ns.SetTracked("INNER_FIRE", false)
    eq(W.Keys(ns.Missing()), "", "a secret answer means the auras are hidden")
    C_Secrets = nil
    -- the camp's tooltip refused
    Fake({ class = "PRIEST", known = { 1243 }, auras = { "Camp Benefits" }, camp = {} })
    ns = Load()
    ns.SetTracked("INNER_FIRE", false)
    C_TooltipInfo.GetUnitBuffByAuraInstanceID = function() error("refused") end
    eq(W.Keys(ns.Missing()), "FORTITUDE")
    -- a group member the game says nothing about is not named
    W.group = { { class = "MAGE", name = "Mo" } }
    issecretvalue = function(v) return rawequal(v, SECRET) end
    local was = UnitIsConnected
    UnitIsConnected = function() return SECRET end
    eq(ns.GroupMember("MAGE"), nil)
    UnitIsConnected = was
    eq(ns.GroupMember("MAGE"), "Mo")
    issecretvalue = nil
end)

test("a click at a vendor buys whole stacks, only for money and no more than there is", function()
    Fake({ class = "HUNTER" })
    local ns = Load()
    local info
    C_MerchantFrame.GetItemInfo = function() return info end
    W.merchant = { { 2512, 10, 200, 1 } }
    W.money = 100000
    info = { price = 10, stackCount = 200, numAvailable = -1 }
    eq(ns.Buy({ buy = 2512, want = 250 }), 400, "arrows by the 200")
    eq(#W.bought, 2)
    eq(W.bought[1][2], nil, "one stack a call")
    info.numAvailable = 1
    eq(ns.Buy({ buy = 2512, want = 250 }), 200, "the vendor has one")
    W.money = 9
    eq(ns.Buy({ buy = 2512, want = 250 }), 0, "too poor")
    W.money, W.bought = 100000, {}
    info = { price = 0, stackCount = 1, numAvailable = -1, hasExtendedCost = true }
    eq(ns.Buy({ buy = 2512, want = 5 }), 0, "never for another currency")
    eq(#W.bought, 0)
end)

W.finish()
