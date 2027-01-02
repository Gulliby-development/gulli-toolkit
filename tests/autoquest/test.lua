-- Run from the repository root: lua5.1 tests/autoquest/test.lua
local W = dofile("tests/autoquest/wow.lua")
local test, eq = W.test, W.eq

test("every language has every text", function()
    Fake({})
    W.CheckLocales(Load())
end)

test("at an NPC a finished quest comes before a new one", function()
    Fake({ npc = { active = { { 5, false }, { 6, true } }, available = { { 7, false } } } })
    Load()
    W.Fire("GOSSIP_SHOW")
    eq(W.did[1], "active:6")
    W.npc.active = { { 5, false } }
    W.Fire("GOSSIP_SHOW")
    eq(W.did[2], "available:7")
    eq(#W.did, 2)
end)

test("gray quests are skipped unless the switch is off", function()
    Fake({ npc = { active = {}, available = { { 7, true } } } })
    local ns = Load()
    W.Fire("GOSSIP_SHOW")
    eq(#W.did, 0)
    ns.db.skipTrivial = false
    W.Fire("GOSSIP_SHOW")
    eq(W.did[1], "available:7")
end)

test("the old greeting window works too", function()
    Fake({ npc = { active = { { 1, true } }, available = {} } })
    Load()
    W.Fire("QUEST_GREETING")
    eq(W.did[1], "active#1")
end)

test("accept, complete and take the only reward", function()
    Fake({})
    Load()
    W.Fire("QUEST_DETAIL")
    W.Fire("QUEST_PROGRESS")
    W.choices = 1
    W.Fire("QUEST_COMPLETE")
    eq(table.concat(W.did, ","), "accept,complete,reward:1")
end)

test("a choice of rewards is left to the player, with a hint", function()
    Fake({})
    Load()
    W.choices, W.prices = 3, { [1] = 10, [2] = 500, [3] = 20 }
    W.Fire("QUEST_COMPLETE")
    eq(#W.did, 0)
    assert(W.printed[#W.printed]:find("item:2", 1, true))
end)

test("a quest that asks for gold or is not ready is not handed in", function()
    Fake({})
    Load()
    W.moneyToGet = 100
    W.Fire("QUEST_PROGRESS")
    W.moneyToGet, W.completable = 0, false
    W.Fire("QUEST_PROGRESS")
    eq(#W.did, 0)
end)

test("Shift and the switches stop it", function()
    Fake({ npc = { active = { { 6, true } }, available = { { 7, false } } } })
    local ns = Load()
    W.shift = true
    W.Fire("GOSSIP_SHOW"); W.Fire("QUEST_DETAIL")
    eq(#W.did, 0)
    W.shift = false
    ns.db.accept, ns.db.turnIn = false, false
    W.Fire("GOSSIP_SHOW"); W.Fire("QUEST_DETAIL"); W.Fire("QUEST_PROGRESS")
    eq(#W.did, 0)
    ns.Toggle()
end)

test("pause: a switch, a timer and a chosen key; no Shift needed", function()
    Fake({ npc = { active = { { 6, true } }, available = {} } })
    local ns = Load()
    ns.SetPaused(true)
    W.Fire("GOSSIP_SHOW"); eq(#W.did, 0)
    ns.SetPaused(false)
    ns.PauseFor(5)
    W.Fire("GOSSIP_SHOW"); eq(#W.did, 0, "paused for 5 minutes")
    W.now = W.now + 301
    W.Fire("GOSSIP_SHOW"); eq(#W.did, 1, "the timer ran out")
    ns.db.pauseKey = "CTRL"
    W.shift, W.ctrl = true, false
    W.Fire("GOSSIP_SHOW"); eq(#W.did, 2, "Shift is no longer the key")
    W.ctrl = true
    W.Fire("GOSSIP_SHOW"); eq(#W.did, 2)
    ns.db.pauseKey = "NONE"
    W.Fire("GOSSIP_SHOW"); eq(#W.did, 3)
end)

test("an ignored NPC and an ignored quest are left alone", function()
    Fake({ npc = { active = {}, available = { { 7, false }, { 8, false } } }, npcID = 500 })
    local ns = Load()
    W.Fire("GOSSIP_SHOW")
    eq(ns.last.npc, 500)
    ns.IgnoreQuest(7, "Seven")
    W.Fire("GOSSIP_SHOW")
    eq(W.did[2], "available:8", "quest 7 is skipped")
    ns.IgnoreNpc(500, "Bob")
    W.Fire("GOSSIP_SHOW")
    eq(#W.did, 2)
    eq(#ns.Ignored(), 2); eq(ns.Ignored()[1].kind, "npc")
    ns.Unignore("npc", 500)
    W.Fire("GOSSIP_SHOW"); eq(#W.did, 3)
    SlashCmdList.GULLIAUTOQUEST("ignore")
    eq(ns.db.ignoreNpc[500] ~= nil, true)
end)

test("quests shared by the group wait for their switch", function()
    Fake({})
    local ns = Load()
    W.Fire("QUEST_ACCEPT_CONFIRM"); eq(#W.did, 0, "off by default")
    ns.db.shared = true
    W.Fire("QUEST_ACCEPT_CONFIRM"); eq(W.did[1], "confirm")
end)

test("a quest a player shares waits for the switch and for Gulli Social", function()
    Fake({})
    local ns = Load()
    local sharer
    UnitIsPlayer = function(u) return u == "questnpc" and sharer ~= nil end
    local baseName = UnitName
    UnitName = function(u) if u == "questnpc" then return sharer end return baseName(u) end
    sharer = "Bob"
    W.Fire("QUEST_DETAIL"); eq(#W.did, 0, "shared quests need their switch")
    ns.db.shared = true
    GulliSocial = { DeclinesShare = function(name) return name == "Bob" end }
    W.Fire("QUEST_DETAIL"); W.Fire("QUEST_ACCEPT_CONFIRM", "Bob")
    eq(#W.did, 0, "Social turns Bob away")
    sharer = "Ann"
    W.Fire("QUEST_DETAIL")
    eq(#W.did > 0, true)
    GulliSocial, UnitIsPlayer = nil, nil
end)

test("a quest that takes non-quest items is not handed in unless allowed", function()
    Fake({})
    local ns = Load()
    W.required = { "item:2589" }; W.classes["item:2589"] = 7
    W.Fire("QUEST_PROGRESS"); eq(#W.did, 0)
    assert(W.printed[#W.printed]:find("2589"))
    W.classes["item:2589"] = 12
    W.Fire("QUEST_PROGRESS"); eq(W.did[1], "complete", "quest items are fine")
    W.classes["item:2589"] = 7; ns.db.itemQuests = true
    W.Fire("QUEST_PROGRESS"); eq(W.did[2], "complete")
end)

test("elite, dungeon and group quests and a full log follow their switches", function()
    Fake({})
    local ns = Load()
    W.tags[101] = { tagID = 81 }
    W.Fire("QUEST_DETAIL"); eq(W.did[1], "accept", "off by default")
    ns.db.skipDungeon = true
    W.Fire("QUEST_DETAIL"); eq(#W.did, 1)
    W.tags[101] = { tagID = 0, isElite = true }; ns.db.skipElite = true
    W.Fire("QUEST_DETAIL"); eq(#W.did, 1)
    W.tags[101] = nil; W.group = 3; ns.db.skipGroup = true
    W.Fire("QUEST_DETAIL"); eq(#W.did, 1)
    W.group = 0; ns.db.minFree = 2; W.log = 18
    W.Fire("QUEST_DETAIL"); eq(#W.did, 1, "two places left")
    W.log = 17
    W.Fire("QUEST_DETAIL"); eq(W.did[2], "accept")
end)

test("the best vendor price: marked, or taken when asked", function()
    Fake({})
    local ns = Load()
    W.choices, W.prices = 3, { [1] = 10, [2] = 500, [3] = 20 }
    W.Fire("QUEST_COMPLETE"); eq(#W.did, 0)
    ns.db.pickBest = true
    W.Fire("QUEST_COMPLETE"); eq(W.did[1], "reward:2")
end)

test("a talk line alone goes on by itself; a service line, two lines or Shift never", function()
    Fake({ npc = { active = {}, available = {} } })
    local ns = Load()
    local talk = function(id) return { gossipOptionID = id, icon = 132053, status = 0, flags = 0 } end
    W.options = { talk(42) }
    W.Fire("GOSSIP_SHOW"); eq(W.did[1], "option:42", "on by default")
    W.options = { talk(43) }
    W.Fire("GOSSIP_SHOW"); eq(W.did[2], "option:43", "the next step of the talk")
    W.Fire("GOSSIP_SHOW"); eq(#W.did, 2, "the same line again waits for the player")
    W.Fire("GOSSIP_CLOSED")
    for _, icon in ipairs({ 132060, 132057, 132058, 132050, 132052, 0 }) do
        W.options = { { gossipOptionID = 7, icon = icon, status = 0, flags = 0 } }
        W.Fire("GOSSIP_SHOW"); eq(#W.did, 2, "a vendor, flight, trainer, bank or inn line: " .. icon)
    end
    W.options = { { gossipOptionID = 8, icon = 132060, status = 0, flags = 1 } }
    W.Fire("GOSSIP_SHOW"); eq(W.did[3], "option:8", "a line the game marks as a quest line")
    W.options = { { gossipOptionID = 9, icon = 132053, status = 0, flags = 0, spellID = 1234 } }
    W.Fire("GOSSIP_SHOW"); eq(#W.did, 3, "a line that casts a spell")
    W.options = { { gossipOptionID = 10, icon = 132053, status = 2, flags = 0 } }
    W.Fire("GOSSIP_SHOW"); eq(#W.did, 3, "a locked line")
    W.options = { talk(1), talk(2) }
    W.Fire("GOSSIP_SHOW"); eq(#W.did, 3, "two lines: the player picks")
    W.options = { talk(11) }
    W.shift = true
    W.Fire("GOSSIP_SHOW"); eq(#W.did, 3, "Shift skips it")
    W.shift = false
    ns.db.gossip = false
    W.Fire("GOSSIP_SHOW"); eq(#W.did, 3, "the switch stops it")
    ns.db.gossip = true
    W.Fire("GOSSIP_CLOSED")
    for i = 1, ns.TALK_MAX + 3 do W.options = { talk(100 + i) }; W.Fire("GOSSIP_SHOW") end
    eq(#W.did, 3 + ns.TALK_MAX, "a talk that never ends stops")
end)

test("older saves get talk lines on once", function()
    Fake({ db = { gossip = false } })
    local ns = Load()
    eq(ns.db.gossip, true)
    ns.db.gossip = false
    W.Fire("ADDON_LOADED", "Gulli-AutoQuest")
    eq(ns.db.gossip, false, "the player's own choice stays")
end)

test("counters survive a reload, a login resets them; undo abandons the last quest; feed and summary", function()
    local notes = {}
    Fake({})
    GulliToolkit = { Register = function(t) W.reg = t end, Notify = function(_, t) notes[#notes + 1] = t end }
    local ns = Load()
    W.Fire("QUEST_DETAIL")
    W.Fire("QUEST_ACCEPTED", 101)
    eq(ns.db.session.taken, 1)
    eq(ns.last.accepted, 101)
    W.RunTimers()
    eq(notes[1], ns.L.FEED:format(1, 0))
    eq(W.reg.summary(), ns.L.FEED:format(1, 0))
    W.Fire("PLAYER_ENTERING_WORLD", false, true)
    eq(ns.db.session.taken, 1, "a reload keeps the session")
    ns.Undo()
    eq(W.did[#W.did], "abandon")
    W.Fire("PLAYER_LOGOUT")
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    eq(ns.db.session.taken, 1, "a quick relog keeps the session")
    W.now = W.now + ns.Skin.RELOG_KEEP + 1
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    eq(ns.db.session.taken, nil, "a new login starts over")
    ns.db.accept = false; ns.db.paused = true
    W.reg.reset()
    eq(ns.db.accept, true); eq(ns.db.paused, false)
    GulliToolkit = nil
end)

test("the window draws every tab", function()
    Fake({})
    local ns = Load()
    for i = 1, 3 do ns.ShowTab(i) end
end)

test("paused from the hub it takes no quest", function()
    Fake({ npc = { active = { { 6, true } }, available = {} } })
    local reg
    GulliToolkit = { Register = function(t) reg = t end }
    Load()
    GulliToolkit = nil
    reg.pause(true)
    W.Fire("GOSSIP_SHOW")
    eq(#W.did, 0, "paused")
    reg.pause(false)
    W.Fire("GOSSIP_SHOW")
    eq(W.did[1], "active:6", "started again")
end)

test("an escort or event quest waits for the player while others are in the group", function()
    Fake({ questID = 155, npc = { active = {}, available = { { 155, false }, { 7, false } } } })
    local ns = Load()
    eq(ns.EVENT_QUESTS[155], true, "The Defias Brotherhood is an escort")
    eq(ns.EVENT_QUESTS[94927], true, "Dunston Checks Out is an escort")
    eq(ns.EVENT_QUESTS[86796], true, "Later, Satyr is an escort")
    eq(ns.EVENT_QUESTS[7], nil)
    IsInGroup = function() return true end
    GetNumGroupMembers = function() return 3 end
    W.Fire("QUEST_DETAIL")
    eq(#W.did, 0, "not taken in a group")
    eq(ns.SkipNew(155), "WHY_EVENT")
    W.Fire("GOSSIP_SHOW")
    eq(W.did[1], "available:7", "the NPC's other quest is opened, not the escort")
    GetNumGroupMembers = function() return 1 end
    IsInGroup = function() return false end
    W.did = {}
    W.Fire("QUEST_DETAIL")
    eq(W.did[1], "accept", "alone it is taken as before")
    IsInGroup, GetNumGroupMembers = nil, nil
end)

-- The quest mob macro: no target out of a fight, then the names from the first on; keep leaves
-- the target for a press on a living mob of the first name.
local function mac(keep, ...)
    local l = {}
    if not keep then l[1] = "/cleartarget [nocombat]" end
    for i, n in ipairs({ ... }) do
        l[#l + 1] = (i == 1 and "/targetexact " or "/targetexact [noexists] ") .. n
        l[#l + 1] = "/cleartarget [dead]"
    end
    return table.concat(l, "\n")
end

local function made(name)
    local found
    local create = CreateFrame
    CreateFrame = function(kind, n, ...)
        local f = create(kind, n, ...)
        if n == name then found = f end
        return f
    end
    return function() CreateFrame = create; return found end
end

-- A click as the game makes it: the press half, then the release that runs the macro.
local function click(b)
    for _, down in ipairs({ true, false }) do
        local pre, post = rawget(b, "_PreClick"), rawget(b, "_PostClick")
        if pre then pre(b, "LeftButton", down) end
        local text = b:GetAttribute("macrotext")
        if post then post(b, "LeftButton", down) end
        if not down then return text end
    end
end

test("quest mob key: names and counts from the objectives of the zone only, bound to the secure button", function()
    Fake({ qlog = {
        { title = "Elwynn Forest", isHeader = true },
        { questID = 1, obj = { { type = "monster", text = "Kobold Vermin slain: 3/10" },
                                { type = "item", text = "Linen Cloth: 1/5" } } },
        { questID = 2, obj = { { type = "monster", text = "Murloc slain: 10/10", finished = true } } },
        { title = "Westfall", isHeader = true },
        { questID = 3, obj = { { type = "monster", text = "0/8 Harvest Watcher slain", numFulfilled = 2, numRequired = 8 },
                                { type = "monster", text = "Kobold Vermin slain: 0/2" } } },
    } })
    local ns = Load()
    eq(ns.MobName("Defias Pillager slain: 3/8"), "Defias Pillager")
    eq(ns.MobName("3/8 Defias Pillager slain"), "Defias Pillager")
    eq(ns.MobName(nil), nil)
    local mobs = ns.QuestMobs()
    eq(table.concat(mobs, ","), "Kobold Vermin", "finished, item and other zones' objectives left out")
    local list = ns.QuestMobList()
    eq(list[1].have .. "/" .. list[1].need, "3/10", "read from the text")
    W.zone = "Westfall"
    list = ns.QuestMobList()
    eq(list[1].name .. " " .. list[1].have .. "/" .. list[1].need, "Harvest Watcher 2/8", "another zone, the game's numbers win")
    eq(#list, 2)
    W.zone = "Tanaris"
    eq(#ns.QuestMobList(), 0, "no quest of the zone, no mob")
    eq(#GulliAutoQuest.QuestMobs(), 0, "the public list follows the zone too")
    W.zone = "Westfall"
    local pub = GulliAutoQuest.QuestMobs()
    eq(pub[1].name .. " " .. pub[1].have .. "/" .. pub[1].need, "Harvest Watcher 2/8", "public copies for Mob Finder")
    W.zone = "Tanaris"
    W.zone = nil
    mobs = { "Kobold Vermin", "Harvest Watcher" }
    eq(ns.TargetMacro(mobs), mac(false, "Kobold Vermin", "Harvest Watcher"))
    eq(ns.TargetMacro(mobs, 2), mac(false, "Harvest Watcher", "Kobold Vermin"), "from the second, round the list")
    eq(ns.TargetMacro(mobs, 2, true), mac(true, "Harvest Watcher", "Kobold Vermin"))
    eq(ns.TargetMacro({}), nil)
    ns.TARGET_MAX = 90
    eq(ns.TargetMacro(mobs), mac(false, "Kobold Vermin"), "cut from the end, the first stays")
    ns.TARGET_MAX = 255
    ns.SetTargetKey("F")
    eq(W.bindings.F, "GulliAutoQuestTarget")
    ns.SetTargetKey(nil)
    eq(W.bindings.F, nil, "no key, no binding")
end)

test("quest mob key: the macro follows the quest log, waits for the end of a fight, and pausing frees the key", function()
    local reg
    GulliToolkit = { Register = function(t) reg = t end }
    Fake({ qlog = { { title = "Elwynn Forest", isHeader = true },
                    { questID = 1, obj = { { type = "monster", text = "Kobold Vermin slain: 3/10" } } } } })
    GulliToolkit = { Register = function(t) reg = t end }
    local ns = Load()
    GulliToolkit = nil
    local got = made("GulliAutoQuestTarget")
    ns.SetTargetKey("F")
    local b = got()
    eq(b:GetAttribute("type"), "macro")
    eq(b:GetAttribute("useOnKeyDown"), false, "the macro runs on the release")
    eq(b:GetAttribute("macrotext"), mac(false, "Kobold Vermin"))
    W.combat = true
    W.qlog[2].obj = { { type = "monster", text = "Murloc slain: 1/10" } }
    W.Fire("QUEST_LOG_UPDATE"); W.RunTimers()
    eq(b:GetAttribute("macrotext"), mac(false, "Kobold Vermin"), "no secure change in a fight")
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    eq(b:GetAttribute("macrotext"), mac(false, "Murloc"), "after the fight")
    reg.pause(true)
    eq(W.bindings.F, nil, "paused from the hub")
    reg.pause(false)
    eq(W.bindings.F, "GulliAutoQuestTarget")
end)

test("quest mob key: a press on a living quest mob goes to the next of it, else the next kind", function()
    Fake({ qlog = { { title = "Elwynn Forest", isHeader = true },
                    { questID = 1, obj = { { type = "monster", text = "Kobold Vermin slain: 3/10" },
                                           { type = "monster", text = "Young Wolf slain: 0/5" },
                                           { type = "monster", text = "Forest Spider slain: 1/4" } } } } })
    local ns = Load()
    local got = made("GulliAutoQuestTarget")
    ns.SetTargetKey("F")
    local b = got()
    local tgt
    UnitExists = function(u) return u == "target" and tgt ~= nil end
    UnitIsDead = function(u) return u == "target" and tgt and tgt.dead or false end
    UnitName = function(u) if u == "player" then return "Tester" end if u == "target" then return tgt and tgt.name end end
    eq(click(b), mac(false, "Kobold Vermin", "Young Wolf", "Forest Spider"), "no target: the first kind, the others behind it")
    eq(b:GetAttribute("macrotext"), mac(false, "Young Wolf", "Kobold Vermin", "Forest Spider"), "the next kind comes first, the others in the list's order")
    tgt = { name = "Young Wolf" }
    eq(click(b), mac(true, "Young Wolf", "Kobold Vermin", "Forest Spider"), "a living wolf: the next wolf, the target stays")
    eq(b:GetAttribute("macrotext"), mac(false, "Young Wolf", "Kobold Vermin", "Forest Spider"), "the macro back, no kind skipped")
    tgt = { name = "Kobold Vermin" }
    eq(click(b), mac(true, "Kobold Vermin", "Young Wolf", "Forest Spider"), "a living kobold: the next kobold")
    tgt.dead = true
    eq(click(b), mac(false, "Young Wolf", "Kobold Vermin", "Forest Spider"), "a corpse is no reason to stay")
    tgt = { name = "Stormwind Guard" }
    eq(click(b), mac(false, "Kobold Vermin", "Young Wolf", "Forest Spider"), "another unit: cleared, the next pick (the top kind again)")
    eq(b:GetAttribute("macrotext"), mac(false, "Forest Spider", "Kobold Vermin", "Young Wolf"), "then the last kind, in turn")
    -- A name the game hides counts as no target.
    tgt = { name = "Young Wolf" }
    issecretvalue = function(v) return v == "Young Wolf" end
    eq(ns.CycleIndex(ns.QuestMobs()), nil)
    issecretvalue = nil
    -- In a fight nothing secure changes: the press runs the macro set before it.
    W.Fire("PLAYER_REGEN_DISABLED")
    W.combat = true
    local before = b:GetAttribute("macrotext")
    eq(click(b), before)
    eq(b:GetAttribute("macrotext"), before)
    W.combat = false
    UnitExists, UnitIsDead = nil, nil
end)

test("quest mob list: a row per kind with its count, a click targets that kind, its face once seen", function()
    Fake({ qlog = { { title = "Elwynn Forest", isHeader = true },
                    { questID = 1, obj = { { type = "monster", text = "Kobold Vermin slain: 3/10" },
                                           { type = "monster", text = "Young Wolf slain: 0/5" } } } } })
    local ns = Load()
    local rows = {}
    local create = CreateFrame
    CreateFrame = function(kind, n, ...)
        local f = create(kind, n, ...)
        local i = n and tonumber(n:match("^GulliAutoQuestTargetRow(%d+)$"))
        if i then rows[i] = f end
        return f
    end
    ns.SetTargetButton(true)
    eq(#rows, 2)
    eq(rows[1]:IsShown() and rows[2]:IsShown(), true)
    eq(rows[2]:GetAttribute("macrotext"), mac(false, "Young Wolf"))
    eq(rows[1].count:GetText():find("10") ~= nil, true, "the count of the kind")
    local tgt
    UnitExists = function(u) return u == "target" and tgt ~= nil end
    UnitName = function(u) if u == "player" then return "Tester" end if u == "target" or u == "nameplate1" then return tgt and tgt.name end end
    tgt = { name = "Young Wolf" }
    eq(click(rows[2]), mac(true, "Young Wolf"), "again: the next wolf")
    eq(rows[2]:GetAttribute("macrotext"), mac(false, "Young Wolf"))
    local faced
    SetPortraitTexture = function(tex, unit) faced = unit end
    W.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    eq(faced, "nameplate1", "the wolf's face")
    -- A kind done in a fight keeps its row, dimmed; after the fight the rows follow the log.
    W.combat = true
    W.qlog[2].obj[2].finished = true
    W.Fire("QUEST_LOG_UPDATE"); W.RunTimers()
    eq(rows[2]:IsShown(), true, "a secure row waits for the end of the fight")
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    eq(rows[2]:IsShown(), false)
    eq(rows[2]:GetAttribute("macrotext"), nil)
    CreateFrame, UnitExists, SetPortraitTexture = create, nil, nil
end)

test("quest mob list: the kinds worked on last come first, the faces are models once the client has them", function()
    Fake({ qlog = { { title = "Elwynn Forest", isHeader = true },
                    { questID = 1, obj = { { type = "monster", text = "Kobold Vermin slain: 3/10" },
                                           { type = "monster", text = "Young Wolf slain: 0/5" },
                                           { type = "monster", text = "Forest Spider slain: 1/4" },
                                           { type = "monster", text = "Murloc slain: 0/6" } } } } })
    local ns = Load()
    eq(ns.NpcId("Creature-0-1-2-3-299-0000"), 299)
    eq(ns.NpcId("Player-1-0000"), nil)
    eq(ns.NpcId(nil), nil)
    local rows, models = {}, {}
    local create = CreateFrame
    CreateFrame = function(kind, n, ...)
        local f = create(kind, n, ...)
        local i = n and tonumber(n:match("^GulliAutoQuestTargetRow(%d+)$"))
        if i then rows[i] = f end
        if kind == "PlayerModel" then
            models[#models + 1] = f
            rawset(f, "SetCreature", function(self, id) rawset(self, "creature", id) end)
        end
        return f
    end
    local b = made("GulliAutoQuestTarget")
    ns.SetTargetButton(true)
    local btn = b()
    local function mobs() local t = {} for i = 1, 3 do t[i] = rawget(rows[i], "mob") end return table.concat(t, ",") end
    eq(#rows, 3, "three rows")
    eq(mobs(), "Kobold Vermin,Young Wolf,Forest Spider", "the log's order at first")
    W.now = W.now + 10
    W.qlog[2].obj[4].text = "Murloc slain: 1/6"
    W.Fire("QUEST_LOG_UPDATE"); W.RunTimers()
    eq(mobs(), "Murloc,Kobold Vermin,Young Wolf", "a murloc killed: its row comes first")
    eq(rows[1]:GetAttribute("macrotext"), mac(false, "Murloc"))
    eq(btn:GetAttribute("macrotext"), mac(false, "Murloc", "Kobold Vermin", "Young Wolf", "Forest Spider"),
       "the big button tries the kinds in the list's order too")
    -- A fight with a wolf: the wolf first, set just before the lockdown.
    local tgt = { name = "Young Wolf" }
    UnitName = function(u) if u == "player" then return "Tester" end if u == "target" then return tgt.name end end
    UnitGUID = function(u) if u == "target" then return "Creature-0-1-2-3-299-0000" end end
    W.now = W.now + 10
    W.Fire("PLAYER_REGEN_DISABLED")
    eq(mobs(), "Young Wolf,Murloc,Kobold Vermin", "the mob fought comes first")
    W.combat = true
    W.now = W.now + 10
    W.qlog[2].obj[3].text = "Forest Spider slain: 2/4"
    W.Fire("QUEST_LOG_UPDATE"); W.RunTimers()
    eq(mobs(), "Young Wolf,Murloc,Kobold Vermin", "no secure change in a fight")
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    eq(mobs(), "Forest Spider,Young Wolf,Murloc", "after the fight, the spider killed in it first")
    -- The wolf's face: its npc id is kept once the game shows it, the model waits for the client.
    local cached = false
    C_TooltipInfo = { GetHyperlink = function() if cached then return { lines = { { leftText = "Young Wolf" } } } end end }
    W.timers = {}
    W.Fire("PLAYER_TARGET_CHANGED")
    eq(ns.db.mobIds["Young Wolf"], 299, "the id kept by name")
    local wolf = rows[2].model
    eq(rawget(wolf, "creature"), nil, "not in the client's cache yet")
    eq(rows[2].face.tex:IsShown(), true, "the icon stays while there is no model")
    eq(#W.timers > 0, true, "tried again later")
    cached = true
    W.RunTimers()
    eq(rawget(wolf, "creature"), 299, "drawn once the client has it")
    eq(wolf:IsShown(), true)
    eq(rows[2].face.tex:IsShown(), false, "no icon behind the model")
    -- The big button shows the mob its next press tries first.
    ns.db.mobIds["Forest Spider"] = 300
    cached = true
    ns.PaintFaces()
    eq(rawget(btn.model, "creature"), 300, "the spider, at the top of the list")
    eq(btn.icon:IsShown(), false, "no icon behind the button's model")
    UnitName = function(u) if u == "player" then return "Tester" end end
    eq(click(btn), mac(false, "Forest Spider", "Young Wolf", "Murloc", "Kobold Vermin"), "the top kind first, the others in the list's order")
    eq(rawget(btn.model, "creature"), 299, "the next kind's face")
    -- A name the game hides is never kept.
    issecretvalue = function(v) return v == "Murloc" end
    tgt = { name = "Murloc" }
    UnitName = function(u) if u == "player" then return "Tester" end if u == "target" then return tgt.name end end
    W.Fire("PLAYER_TARGET_CHANGED")
    eq(ns.db.mobIds.Murloc, nil)
    issecretvalue = nil
    -- The number of rows is the player's: 0 to ns.LIST_MAX, 3 at first.
    eq(ns.db.mobRows, 3)
    ns.SetMobRows(4)
    eq(rows[4] and rows[4]:IsShown(), true, "a fourth row")
    ns.SetMobRows(1)
    eq(rows[1]:IsShown() and not rows[2]:IsShown(), true, "one row")
    W.combat = true
    ns.SetMobRows(0)
    eq(rows[1]:IsShown(), true, "a secure row waits for the end of the fight")
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    eq(rows[1]:IsShown(), false, "no list")
    eq(btn:GetAttribute("macrotext") ~= nil, true, "the button still works")
    CreateFrame, C_TooltipInfo = create, nil
end)

test("the generated names: a mob without one is left out, never an empty line of the macro", function()
    Fake({})
    local ns, n = Load(), 0
    for id, name in pairs(ns.NPC_NAME) do
        n = n + 1
        assert(name:match("%S"), "npc " .. id .. " has no name")
    end
    assert(n > 1000)
end)

test("quest mob list: the mobs that drop an item to collect join it, with the item's count", function()
    Fake({ qlog = { { title = "Elwynn Forest", isHeader = true },
                    { questID = 50, obj = { { type = "monster", text = "Kobold Vermin slain: 3/10" },
                                            { type = "item", text = "Gnoll Paw: 2/8", numFulfilled = 2, numRequired = 8 },
                                            { type = "item", text = "Wolf Fang: 8/8", finished = true } } } } })
    local ns = Load()
    ns.DROPS = { [50] = { { 900, 7001, 7002 }, { 901, 7003 } } }
    ns.NPC_NAME = { [7001] = "Riverpaw Gnoll", [7002] = "Kobold Vermin", [7003] = "Gray Wolf" }
    local list = ns.QuestMobList()
    local t = {}
    for i, m in ipairs(list) do t[i] = m.name .. " " .. m.have .. "/" .. m.need end
    eq(table.concat(t, ","), "Kobold Vermin 3/10,Riverpaw Gnoll 2/8",
       "a dropper with the item's count; a mob to kill once; a finished item's droppers left out")
    eq(list[2].id, 7001)
    eq(ns.db.mobIds["Riverpaw Gnoll"], 7001, "its face by id")
    -- The item named by the text wins over the order.
    C_Item.GetItemNameByID = function(id) return id == 901 and "Gnoll Paw" or "Wolf Fang" end
    list = ns.QuestMobList()
    eq(list[2] and list[2].name, "Gray Wolf", "the row of the item the text names")
    C_Item.GetItemNameByID = nil
    -- Another client language: the client's own name by id, once it has the creature.
    GetLocale = function() return "ruRU" end
    local cached = false
    C_TooltipInfo = { GetHyperlink = function(link)
        if cached and link:find("%-7001%-") then return { lines = { { leftText = "Гнолл Речной Лапы" } } } end
    end }
    local l2, pending = ns.QuestMobList()
    eq(#l2, 1, "no English name on a Russian client")
    eq(pending, true)
    W.timers = {}
    local got = made("GulliAutoQuestTarget")
    ns.SetTargetButton(true)
    local b = got()
    eq(#W.timers > 0, true, "asked again later")
    cached = true
    W.RunTimers()
    eq(b:GetAttribute("macrotext"), mac(false, "Kobold Vermin", "Гнолл Речной Лапы"), "the button looks for it too")
    C_TooltipInfo = nil
end)

test("quest mob button: the kinds at the top of the list come up more often, each in turn", function()
    local ns = Load and (function() Fake({ qlog = {} }); return Load() end)()
    ns.picks = {}
    local seen, now = {}, 1
    for _ = 1, 1900 do
        local r = ns.NextPick(19, now)
        eq(r ~= now, true, "never the kind just tried")
        seen[r] = (seen[r] or 0) + 1
        now = r
    end
    for r = 1, 19 do eq((seen[r] or 0) > 0, true, "kind " .. r .. " comes up") end
    eq(seen[1] > seen[3] and seen[3] > seen[10] and seen[10] > seen[19], true, "the top ones more often")
    eq(seen[1] > 2.5 * seen[19], true)
    eq(ns.NextPick(1, 1), 1)
    local o = ns.PressOrder({ "a", "b", "c", "d" }, 3)
    eq(table.concat(o, ","), "c,a,b,d")
end)

test("quest mob list: where the mobs live decides, from the data", function()
    Fake({ qlog = { { title = "Un'Goro Crater", isHeader = true },
                    { questID = 60, obj = { { type = "monster", text = "Diemetradon slain: 2/8" },
                                            { type = "item", text = "Raptor Head: 1/5", numFulfilled = 1, numRequired = 5 } } },
                    { questID = 62, obj = { { type = "monster", text = "Servants of Grol Freed: 0/1" } } },
                    { title = "Tanaris", isHeader = true },
                    { questID = 4504, obj = { { type = "item", text = "Super Sticky Tar: 7/12", numFulfilled = 7, numRequired = 12 } } },
                    { questID = 61, obj = { { type = "monster", text = "Sandfury Troll slain: 0/10" },
                                            { type = "monster", text = "Tar Beast slain: 1/4" } } } } })
    GetRealZoneText = function() return "Un'Goro Crater" end
    local ns = Load()
    ns.DROPS = { [4504] = { { 11834, 7246, 6518, 6519 } }, [60] = { { 900, 6505, 6506 } } }
    ns.KILLS = { [60] = { { 9163 } }, [61] = { { 5646 }, { 6527 } }, [62] = { { 7669 } } }
    ns.NPC_NAME = { [6518] = "Tar Lurker", [6519] = "Tar Lord", [7246] = "Sandfury Shadowhunter",
                    [6505] = "Ravasaur", [6506] = "Ravasaur Runner", [9163] = "Diemetradon",
                    [5646] = "Sandfury Troll", [6527] = "Tar Beast", [7669] = "Servant of Grol" }
    ns.NPC_AREAS = { [6518] = { 490 }, [6519] = { 490 }, [7246] = { 440 }, [6505] = { 490 },
                     [6506] = { 490 }, [9163] = { 490 }, [5646] = { 440 }, [6527] = { 490 }, [7669] = { 4 } }
    C_Map = C_Map or {}
    local was = C_Map.GetAreaInfo
    C_Map.GetAreaInfo = function(a) return ({ [490] = "Un'Goro Crater", [440] = "Tanaris", [4] = "Blasted Lands" })[a] end
    local function names()
        local t = {}
        for i, m in ipairs(ns.QuestMobList()) do t[i] = m.name .. " " .. m.have .. "/" .. m.need end
        return table.concat(t, ",")
    end
    eq(names(), "Diemetradon 2/8,Servant of Grol 0/1,Tar Beast 1/4,Ravasaur 1/5,Ravasaur Runner 1/5,Tar Lurker 7/12,Tar Lord 7/12",
       "this zone's quests; the Tanaris quests only for their mobs here; a group text looks for the mob the data names")
    -- In Tanaris the Tanaris quests count, and a dropper of Un'Goro is no reason to go there.
    GetRealZoneText = function() return "Tanaris" end
    eq(names(), "Sandfury Troll 0/10,Tar Beast 1/4,Sandfury Shadowhunter 7/12")
    -- A home quest whose droppers the data places nowhere still looks for them.
    ns.NPC_AREAS = { [5646] = { 440 } }
    eq(names(), "Sandfury Troll 0/10,Tar Beast 1/4,Sandfury Shadowhunter 7/12,Tar Lurker 7/12,Tar Lord 7/12")
    C_Map.GetAreaInfo = was
end)

test("quest mob list: an invisible helper that counts an objective is no mob to look for", function()
    Fake({ qlog = { { title = "Mount Hyjal", isHeader = true },
                    { questID = 95316, obj = { { type = "monster", text = "Vessels disrupted: 0/1" },
                                               { type = "monster", text = "Alchemy disrupted: 0/1" } } } } })
    GetRealZoneText = function() return "Mount Hyjal" end
    local ns = Load()
    assert(ns.KILLS[95316], "the quest keeps its row, so its text is not taken for a mob's name")
    eq(#ns.QuestMobList(), 0, "nothing to target")
    for id, name in pairs(ns.NPC_NAME) do
        if name:find("DNT", 1, true) or name:find("Credit") or name:find("Bomb Counter") or name:find("Invisible Trigger") then
            error(id .. " is a helper of the game: " .. name)
        end
    end
end)

test("quest mob button: shows from the hub's switch while a quest needs a mob, clicks like the key", function()
    local reg
    GulliToolkit = { Register = function(t) reg = t end }
    Fake({ qlog = { { title = "Elwynn Forest", isHeader = true },
                    { questID = 1, obj = { { type = "monster", text = "Kobold Vermin slain: 3/10" } } } } })
    GulliToolkit = { Register = function(t) reg = t end }
    local ns = Load()
    GulliToolkit = nil
    local fr = reg.frames[1]
    eq(fr.get(), false, "starts hidden")
    local holder = fr.frame()
    eq(holder:IsShown(), false)
    fr.set(true)
    eq(holder:IsShown(), true, "on, and a quest needs a mob")
    eq(W.bindings.F, nil, "no key needed")
    W.qlog[2].obj = {}
    W.Fire("QUEST_LOG_UPDATE"); W.RunTimers()
    eq(holder:IsShown(), false, "nothing to kill")
    reg.move(true)
    eq(holder:IsShown(), true, "the Unlock mode shows it")
    reg.move(false)
    eq(holder:IsShown(), false)
    W.qlog[2].obj = { { type = "monster", text = "Murloc slain: 1/10" } }
    W.Fire("QUEST_LOG_UPDATE"); W.RunTimers()
    eq(holder:IsShown(), true)
    W.combat = true
    fr.set(false)
    eq(holder:IsShown(), true, "a secure frame waits for the end of the fight")
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    eq(holder:IsShown(), false)
    fr.set(true)
    reg.pause(true)
    eq(holder:IsShown(), false, "paused from the hub")
end)

-- W.bag: a list of { id, name, quest, active } in the backpack; Look is one bag change.
local function starters(bag, db)
    W.bag = bag
    Fake({ db = db })
    C_Container = {
        GetContainerNumSlots = function(b) return b == 0 and #W.bag or 0 end,
        GetContainerNumFreeSlots = function() return 0, 0 end,
        GetContainerItemInfo = function(b, s)
            local it = b == 0 and W.bag[s]
            return it and { itemID = it[1], stackCount = 1, quality = 1, hyperlink = it[2] and ("|Hitem:" .. it[1] .. "|h[" .. it[2] .. "]|h") }
        end,
        GetContainerItemQuestInfo = function(_, s)
            local it = W.bag[s]
            return { isQuestItem = it[3] ~= nil, questID = it[3], isActive = it[4] or false }
        end,
    }
    W.doneQuests = {}
    C_QuestLog.IsQuestFlaggedCompleted = function(id) return W.doneQuests[id] or false end
    local reg
    W.fed = {}
    GulliToolkit = { Register = function(t) reg = t end, Notify = function(_, t) W.fed[#W.fed + 1] = t end }
    GulliHUD = nil
    local ns = Load()
    W.toasts, W.closed = {}, 0
    ns.Skin.Toast = function(o)
        W.toasts[#W.toasts + 1] = o
        return { IsShown = function() return true end, Dismiss = function() W.closed = W.closed + 1 end }
    end
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    W.RunTimers()
    return ns, reg
end
local function look(...)
    W.now = W.now + 1
    W.bag = { ... }
    W.Fire("BAG_UPDATE_DELAYED")
end
local OLD, NOTE, CLOTH = { 1, "Old Letter", 50 }, { 2, "Torn Note", 60 }, { 3, "Linen Cloth" }

test("quest starter item: a new one shows one card, never one the character came with", function()
    local ns = starters({ OLD })
    eq(#W.toasts, 0, "the first look only notes")
    look(OLD, CLOTH)
    eq(#W.toasts, 0, "plain loot")
    look(OLD, CLOTH, NOTE)
    eq(#W.toasts, 1)
    assert(W.toasts[1].title:find("Torn Note", 1, true))
    eq(#W.fed, 1, "and a line in the hub")
    look(OLD, NOTE)
    look(OLD)
    look(OLD, NOTE)
    eq(#W.toasts, 1, "once a session")
    W.Fire("QUEST_ACCEPTED", 60)
    eq(W.closed, 1, "the quest was taken: the card goes")
    eq(#W.did, 0, "it never starts the quest itself")
end)

test("quest starter item: nothing for a quest in the log, done or ignored, or with the switch off", function()
    local ns = starters({})
    W.doneQuests[60] = true
    ns.db.ignoreQuest[70] = "Ignored"
    look(NOTE, { 4, "Known Letter", 65, true }, { 5, "Ignored Letter", 70 })
    eq(#W.toasts, 0)
    ns.db.starter = false
    look(NOTE, OLD)
    eq(#W.toasts, 0)
    ns.db.starter = true
    look(NOTE, OLD, { 6, "New Letter", 80 })
    eq(#W.toasts, 1, "only the item that came after it was turned on")
end)

test("quest starter item: a fight holds the card, and a used item gets none", function()
    starters({})
    W.combat = true
    look(NOTE)
    eq(#W.toasts, 0)
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    eq(#W.toasts, 1)
    W.combat = true
    look(NOTE, OLD)
    look(NOTE)
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    eq(#W.toasts, 1, "gone before the fight ended")
end)

test("quest starter item: an item the client still loads is looked at again; a secret answer is left alone", function()
    starters({})
    look({ 2, nil, 60 })
    eq(#W.toasts, 0)
    W.bag = { NOTE }
    W.now = W.now + 1
    W.Fire("BAG_UPDATE")
    W.RunTimers()
    eq(#W.toasts, 1)
    issecretvalue = function(v) return v == 50 end
    look(NOTE, OLD)
    issecretvalue = nil
    eq(#W.toasts, 1)
end)

test("quest starter item: a paused module does nothing, and tells nothing late", function()
    local _, reg = starters({})
    reg.pause(true)
    look(NOTE)
    eq(#W.toasts, 0)
    reg.pause(false)
    look(NOTE, CLOTH)
    eq(#W.toasts, 0)
    look(NOTE, CLOTH, OLD)
    eq(#W.toasts, 1)
end)

test("the vendor price counts the whole stack; a reward still loading is waited for", function()
    Fake({ db = { pickBest = true } })
    local ns = Load()
    W.choices, W.prices = 2, { 30, 10 }
    GetQuestItemInfo = function(_, i) return "Item", 1, i == 2 and 20 or 1, 2, true, 100 + i end
    W.Fire("QUEST_COMPLETE")
    eq(W.did[1], "reward:2", "twenty at 10 bring more than one at 30")
    local real, loaded = C_Item.GetItemInfo, false
    C_Item.GetItemInfo = function(l) if loaded or l ~= "item:1" then return real(l) end end
    W.did, W.prices = {}, { 900, 10 }
    W.Fire("QUEST_COMPLETE"); eq(#W.did, 0, "the first one is not loaded yet")
    loaded = true
    W.RunTimers(); eq(W.did[1], "reward:1")
    loaded, W.did = false, {}
    W.Fire("QUEST_COMPLETE"); W.Fire("QUEST_FINISHED"); loaded = true
    W.RunTimers(); eq(#W.did, 0, "the window was closed meanwhile")
    loaded = false
    W.Fire("QUEST_COMPLETE")
    for _ = 1, 10 do W.RunTimers() end
    eq(#W.did, 0, "never a guess: the player chooses")
    eq(ns.db.session.done, 2)
    GetQuestItemInfo = nil
end)

test("a required item the client cannot tell, or a currency, is left to the player", function()
    Fake({})
    Load()
    W.required = { "item:2589" }
    C_Item.GetItemInfoInstant = function() end
    W.Fire("QUEST_PROGRESS"); eq(#W.did, 0, "an unknown item")
    W.required = {}
    GetNumQuestCurrencies = function() return 1 end
    C_QuestOffer = { GetQuestRequiredCurrencyInfo = function() return { name = "Mark" } end }
    W.Fire("QUEST_PROGRESS"); eq(#W.did, 0, "a currency")
    GetNumQuestCurrencies, C_QuestOffer = nil, nil
    W.Fire("QUEST_PROGRESS"); eq(W.did[1], "complete")
end)

test("a quest left to the player is not opened again on the next talk", function()
    Fake({ npc = { active = { { 101, true } }, available = { { 202, false } } } })
    local ns = Load()
    W.required, W.classes = { "item:2589" }, { ["item:2589"] = 7 }
    W.Fire("GOSSIP_SHOW"); W.Fire("QUEST_PROGRESS")
    W.did = {}
    W.Fire("GOSSIP_SHOW"); eq(W.did[1], "available:202", "the NPC's new quest comes in reach")
    W.npc.available, W.did = {}, {}
    W.Fire("GOSSIP_SHOW"); eq(#W.did, 0, "and then its window stays open")
    W.now = W.now + ns.WAIT_SECONDS + 1
    W.Fire("GOSSIP_SHOW"); eq(W.did[1], "active:101", "later it is tried again")
end)

test("a gray quest an NPC shows at once is left; one the player picked from the list is taken", function()
    Fake({ npc = { active = {}, available = { { 101, true } } } })
    Load()
    C_QuestLog.IsQuestTrivial = function(id) return id == 101 end
    W.Fire("QUEST_DETAIL"); eq(#W.did, 0, "no list: the switch holds")
    W.Fire("GOSSIP_SHOW"); eq(#W.did, 0)
    W.Fire("QUEST_DETAIL"); eq(W.did[1], "accept", "picked by hand")
end)

test("a green quest the client calls trivial is taken, a gray one is not", function()
    Fake({ npc = { active = {}, available = { { 101, true, 39 } } } })
    Load()
    W.level = 45
    W.Fire("GOSSIP_SHOW"); eq(W.did[1], "available:101", "39 is green at 45")
    W.npc.available, W.did = { { 102, true, 35 } }, {}
    W.Fire("GOSSIP_SHOW"); eq(#W.did, 0, "35 is gray")
    -- Shown at once, with no list.
    C_QuestLog.IsQuestTrivial = function() return true end
    C_QuestLog.GetQuestDifficultyLevel = function(id) return id == 103 and 39 or 35 end
    W.Fire("QUEST_DETAIL"); eq(#W.did, 0)
    W.npc.available, W.detail = {}, 103
    local id = GetQuestID
    GetQuestID = function() return 103 end
    W.Fire("QUEST_DETAIL"); eq(W.did[1], "accept")
    GetQuestID = id
end)

test("the ignored NPC is the one that talks now, and the greeting knows its quest ids", function()
    Fake({ npcID = 500, db = { ignoreNpc = { [500] = "Bob" } } })
    local ns = Load()
    W.Fire("GOSSIP_SHOW")
    W.npcGuid = nil
    W.Fire("QUEST_DETAIL"); eq(W.did[1], "accept", "a quest from an item, after the ignored NPC")
    eq(ns.last.npc, 500, "the Ignore button keeps the NPC")
    W.npcGuid = "Creature-0-1-2-3-700-0000"
    W.npc = { active = {}, available = { { 303, false } } }
    GetAvailableQuestInfo = function() return false, 0, false, false, 303 end
    ns.db.ignoreQuest[303], W.did = "Q", {}
    W.Fire("QUEST_GREETING"); eq(#W.did, 0, "an ignored quest of the old greeting")
end)

test("undo leaves a quest that is no longer in the log, and never aims at another", function()
    Fake({})
    local ns = Load()
    local on, aimed = false, 101
    C_QuestLog.IsOnQuest = function() return on end
    C_QuestLog.GetAbandonQuest = function() return aimed end
    ns.last.accepted, W.did = 101, {}
    eq(ns.Undo(), false); eq(#W.did, 0, "handed in since")
    on, aimed, ns.last.accepted = true, 7, 101
    eq(ns.Undo(), false); eq(W.did[#W.did], "select:101", "nothing abandoned")
    aimed, ns.last.accepted = 101, 101
    eq(ns.Undo(), true); eq(W.did[#W.did], "abandon")
end)

test("a player whose name is hidden is no NPC; a broken save loads; reset clears the key", function()
    local reg
    GulliToolkit = { Register = function(t) reg = t end }
    Fake({ db = { mobRows = "x", minFree = {}, pauseUntil = "y", targetKey = 5, buttonPoint = { 1 }, targetButton = true } })
    GulliToolkit = { Register = function(t) reg = t end }
    local ns = Load()
    GulliToolkit = nil
    eq(ns.db.mobRows, 3); eq(ns.db.minFree, 0); eq(ns.db.targetKey, nil)
    ns.ApplyTargetKey()
    UnitIsPlayer = function() return true end
    local name = UnitName
    UnitName = function(u) if u == "questnpc" then return nil end return name(u) end
    W.Fire("QUEST_DETAIL"); eq(#W.did, 0, "shared quests are off")
    UnitName, UnitIsPlayer = name, nil
    ns.SetTargetKey("F"); eq(W.bindings.F, "GulliAutoQuestTarget")
    reg.reset()
    eq(ns.db.targetKey, nil); eq(W.bindings.F, nil)
end)

-- The quest's item on the quest mobs: a small world that runs the macros as the game does.
-- W.items: item -> { count, range, spell }; world.mobs: { name, guid, near, dead } nearest first.
local function useWorld(spec)
    Fake({ qlog = spec.qlog })
    local w = { mobs = spec.mobs or {}, target = nil, uses = {} }
    W.items = spec.items
    GetQuestLogSpecialItemInfo = function(i)
        local id = W.qlog[i] and W.qlog[i].special
        if id then return "|cffffffff|Hitem:" .. id .. "::::|h[Net]|h|r", 1, W.items[id].charges or 0, false end
    end
    C_Item.GetItemCount = function(id) return W.items[id] and W.items[id].count or 0 end
    C_Item.ItemHasRange = function(id) return W.items[id].range end
    C_Item.IsItemInRange = function() return w.target and w.target.near end
    C_Item.GetItemCooldown = function(id) return W.items[id].start or 0, W.items[id].length or 0, true end
    C_Item.IsConsumableItem = function(id) return W.items[id].eats == true end
    UnitCastingInfo = function() return w.casting end
    C_Item.GetItemSpell = function(id) return "Throw", W.items[id].spell end
    C_Item.GetItemIconByID = function(id) return "icon" .. id end
    C_Item.GetItemNameByID = function(id) return "Net " .. id end
    UnitExists = function(u) return u == "target" and w.target ~= nil end
    UnitIsDead = function() return w.target ~= nil and w.target.dead == true end
    UnitName = function(u) if u == "player" then return "Tester" end if u == "target" and w.target then return w.target.name end end
    UnitGUID = function(u) if u == "target" and w.target then return w.target.guid end end
    local function holds(cond)
        for c in (cond or ""):gmatch("[^,]+") do
            local on
            if c == "exists" then on = w.target ~= nil elseif c == "noexists" then on = w.target == nil
            elseif c == "dead" then on = w.target ~= nil and w.target.dead == true
            elseif c == "nodead" then on = w.target ~= nil and not w.target.dead
            elseif c == "nocombat" then on = not W.combat else error("unknown condition " .. c) end
            if not on then return false end
        end
        return true
    end
    function w.run(text)
        assert(#text <= 255, "the macro is too long: " .. #text)
        for line in (text .. "\n"):gmatch("(.-)\n") do
            local cmd, rest = line:match("^/(%S+)%s*(.*)$")
            local cond, arg = rest:match("^%[(.-)%]%s*(.*)$")
            arg = arg or rest
            if holds(cond) then
                if cmd == "cleartarget" then w.target = nil
                elseif cmd == "stopmacro" then return
                elseif cmd == "targetexact" then
                    -- The nearest of the name; the next one while one of it is the target.
                    local of, at = {}, 0
                    for _, m in ipairs(w.mobs) do
                        if m.name == arg then of[#of + 1] = m; if m == w.target then at = #of end end
                    end
                    if #of > 0 then w.target = of[at % #of + 1] end
                elseif cmd == "use" then
                    local id = tonumber(arg:match("^item:(%d+)$"))
                    local i = W.items[id]
                    if w.target and w.target.near and not i.refused and not w.casting
                        and (i.start or 0) + (i.length or 0) <= W.now then w.uses[#w.uses + 1] = w.target.guid .. "=" .. id; w.cast = W.items[id].spell end
                else error("unknown command " .. cmd) end
            end
        end
    end
    function w.press(b)
        for _, down in ipairs({ true, false }) do
            local pre, post = rawget(b, "_PreClick"), rawget(b, "_PostClick")
            if pre then pre(b, "LeftButton", down) end
            if not down then w.run(b:GetAttribute("macrotext")) end
            if post then post(b, "LeftButton", down) end
        end
        if w.cast then W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", w.cast); w.cast = nil end
    end
    function w.done()
        GetQuestLogSpecialItemInfo, UnitCastingInfo = nil, nil
        issecretvalue = nil
        W.combat = false
    end
    return w
end

local function log(special, name)
    return { questID = 9900000 + (special or 7), special = special,
             obj = { { type = "monster", text = name .. " slain: 0/5" } } }
end

test("quest item key: one press finds the mob and uses its item, never on another kind, never twice on one", function()
    local w = useWorld({
        qlog = { { title = "Elwynn Forest", isHeader = true }, log(501, "Raptor"), log(nil, "Young Wolf") },
        items = { [501] = { count = 1, range = true, spell = 9001 } },
        mobs = { { name = "Raptor", guid = "r1", near = true }, { name = "Raptor", guid = "r2", near = true },
                 { name = "Young Wolf", guid = "w1", near = true } },
    })
    local ns = Load()
    eq(ns.QuestMobList()[1].use, 501); eq(ns.QuestMobList()[2].use, nil)
    eq(GulliAutoQuest.QuestMobs()[1].use, nil, "not part of the public list")
    local got = made("GulliAutoQuestTarget")
    ns.SetTargetKey("F")
    local b = got()
    w.press(b)
    eq(w.target.guid, "r1"); eq(#w.uses, 0, "the first press only learns that the item reaches a mob")
    w.target = nil
    ns.cycle = 1; ns.UpdateTargetMacro()
    w.press(b)
    eq(w.target.guid, "r1"); eq(table.concat(w.uses, ","), "r1=501", "one press: found and used")
    w.press(b)
    eq(w.target.guid, "r2", "the used one is left for the next"); eq(#w.uses, 1)
    w.press(b)
    eq(table.concat(w.uses, ","), "r1=501,r2=501")
    w.mobs[2] = { name = "Raptor", guid = "r2", near = true, dead = true }
    w.target = w.mobs[1]
    for _ = 1, 4 do w.press(b) end
    eq(#w.uses, 2, "the only one left had the item already")
    -- The wolf's turn: its press never uses the raptor's item.
    w.mobs = { { name = "Young Wolf", guid = "w1", near = true } }
    w.target = nil
    for _ = 1, 4 do w.press(b) end
    eq(w.target.guid, "w1"); eq(#w.uses, 2, "nothing on the wolf")
    -- Another mob of the player's own choice is no reason to use it either.
    w.mobs = {}
    w.target = { name = "Bear", guid = "b1", near = true }
    w.press(b); eq(#w.uses, 2)
    -- A mob it was used on long ago may have it again.
    w.mobs = { { name = "Raptor", guid = "r1", near = true } }
    w.target = w.mobs[1]
    W.now = W.now + ns.USED_FOR + 1
    w.press(b); eq(#w.uses, 3)
    w.done()
end)

test("quest item key: out of range it goes on, and comes back to the item once in range", function()
    local w = useWorld({
        qlog = { { title = "Elwynn Forest", isHeader = true }, log(501, "Raptor") },
        items = { [501] = { count = 1, range = true, spell = 9001 } },
        mobs = { { name = "Raptor", guid = "r1", near = false } },
    })
    local ns = Load()
    local got = made("GulliAutoQuestTarget")
    ns.SetTargetKey("F")
    local b = got()
    w.press(b); eq(w.target.guid, "r1"); eq(#w.uses, 0)
    w.press(b); eq(#w.uses, 0)
    w.mobs[1].near = true
    w.press(b); eq(table.concat(w.uses, ","), "r1=501")
    w.done()
end)

test("quest item key: no item in the bags, no range, hidden answers, the switch off or a pause use nothing", function()
    local reg
    local w = useWorld({
        qlog = { { title = "Elwynn Forest", isHeader = true }, log(501, "Raptor") },
        items = { [501] = { count = 0, range = true, spell = 9001 } },
        mobs = { { name = "Raptor", guid = "r1", near = true } },
    })
    GulliToolkit = { Register = function(t) reg = t end }
    local ns = Load()
    GulliToolkit = nil
    local got = made("GulliAutoQuestTarget")
    ns.SetTargetKey("F")
    local b = got()
    W.Fire("PLAYER_LOGIN")
    eq(b:GetAttribute("macrotext"), mac(false, "Raptor"), "not in the bags")
    W.items[501].count = 1
    ns.aims[501] = true
    W.Fire("BAG_UPDATE_DELAYED"); W.RunTimers()
    eq(b:GetAttribute("macrotext"), mac(false, "Raptor") .. "\n/use [exists,nocombat] item:501", "it came into the bags")
    ns.SetUseItem(false)
    eq(b:GetAttribute("macrotext"), mac(false, "Raptor"), "the switch")
    ns.SetUseItem(true)
    W.items[501].range = false
    ns.UpdateTargetMacro()
    eq(b:GetAttribute("macrotext"), mac(false, "Raptor"), "an item without a range is used on the ground or on yourself")
    W.items[501].range = true
    issecretvalue = function(v) return v == true or v == 1 end
    ns.UpdateTargetMacro()
    eq(b:GetAttribute("macrotext"), mac(false, "Raptor"), "hidden answers")
    issecretvalue = nil
    GetQuestLogSpecialItemInfo = function() error("no") end
    ns.UpdateTargetMacro()
    eq(b:GetAttribute("macrotext"), mac(false, "Raptor"), "a refused call")
    GetQuestLogSpecialItemInfo = nil
    ns.UpdateTargetMacro()
    eq(b:GetAttribute("macrotext"), mac(false, "Raptor"), "a client without it")
    reg.pause(true); eq(W.bindings.F, nil)
    w.done()
end)

test("quest item key: a fight with a mob that waits for its item uses it on that mob, and ends", function()
    local w = useWorld({
        qlog = { { title = "Elwynn Forest", isHeader = true }, log(nil, "Young Wolf"), log(501, "Raptor") },
        items = { [501] = { count = 1, range = true, spell = 9001 } },
        mobs = { { name = "Raptor", guid = "r1", near = true }, { name = "Raptor", guid = "r2", near = true },
                 { name = "Young Wolf", guid = "w1", near = true } },
    })
    local ns = Load()
    ns.db.mobRows = 2
    local got = made("GulliAutoQuestTarget")
    ns.SetTargetKey("F")
    local b = got()
    w.target = w.mobs[1]
    W.Fire("PLAYER_REGEN_DISABLED"); W.combat = true
    w.press(b); w.press(b)
    eq(table.concat(w.uses, ","), "r1=501,r1=501", "the target stays, every press uses the item")
    w.mobs[1].dead = true
    w.press(b)
    w.press(b)
    eq(#w.uses, 2, "a corpse gets nothing, and no other kind takes its place")
    table.remove(w.mobs, 1)
    w.press(b)
    eq(table.concat(w.uses, ","), "r1=501,r1=501,r2=501", "the next living one")
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    eq(b:GetAttribute("macrotext"):sub(1, 23), "/cleartarget [nocombat]", "the usual macro is back")
    -- A fight with a wolf: no item in the whole fight.
    w.uses = {}
    w.target = w.mobs[2]
    W.Fire("PLAYER_REGEN_DISABLED"); W.combat = true
    for _ = 1, 3 do w.press(b) end
    w.target = w.mobs[1]
    w.press(b)
    eq(#w.uses, 0, "the usual macro keeps the item for after the fight")
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    -- What can run out is never spent by a macro that cannot count.
    for _, few in ipairs({ { charges = -1 }, { charges = 3 }, { eats = true }, { count = 5 } }) do
        W.items[501] = { count = few.count or 1, range = true, spell = 9001, charges = few.charges, eats = few.eats }
        W.now = W.now + 100
        w.target = w.mobs[1]
        W.Fire("PLAYER_REGEN_DISABLED"); W.combat = true
        for _ = 1, 3 do w.press(b) end
        eq(#w.uses, 0, "few uses")
        W.combat = false
        W.Fire("PLAYER_REGEN_ENABLED")
    end
    w.done()
end)

local function raptors(items, qlog)
    local w = useWorld({
        qlog = qlog or { { title = "Elwynn Forest", isHeader = true }, log(501, "Raptor") }, items = { [501] = items },
        mobs = { { name = "Raptor", guid = "r1", near = true }, { name = "Raptor", guid = "r2", near = true },
                 { name = "Raptor", guid = "r3", near = true } },
    })
    local ns = Load()
    local got = made("GulliAutoQuestTarget")
    ns.SetTargetKey("F")
    return w, ns, got()
end

test("quest item key: a cooldown or a refused use never holds the key on one mob", function()
    local item = { count = 1, range = true, spell = 9001 }
    local w, ns, b = raptors(item)
    w.press(b); w.press(b)
    eq(table.concat(w.uses, ","), "r1=501")
    item.start, item.length = W.now, 20
    local seen = {}
    for _ = 1, 6 do w.press(b); seen[w.target.guid] = true end
    eq(seen.r1 and seen.r2 and seen.r3, true, "it goes round while the item cools down"); eq(#w.uses, 1)
    W.now = W.now + 100
    item.refused, seen = true, {}
    for _ = 1, 8 do w.press(b); seen[w.target.guid] = true end
    eq(seen.r1 and seen.r2 and seen.r3, true, "and when the game refuses the item")
    w.done()
end)

test("quest item key: a press during the item's cast leaves the mark on the cast's mob", function()
    local w, ns, b = raptors({ count = 1, range = true, spell = 9001 })
    w.press(b)
    w.run(b:GetAttribute("macrotext"))
    w.target, w.cast, w.uses = w.mobs[1], nil, {}
    ns.NotePress(501, true)
    w.casting = "Throw"
    w.press(b)
    eq(w.target.guid, "r2")
    w.casting = nil
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 9001)
    eq(ns.used.r1 ~= nil, true); eq(ns.used.r2, nil)
    w.done()
end)

test("quest item key: a quest with two things to do keeps its item, and a name before gets no later one's", function()
    local two = log(501, "Raptor")
    two.obj[2] = { type = "monster", text = "Young Wolf slain: 0/8" }
    local w, ns = raptors({ count = 1, range = true, spell = 9001 }, { { title = "Elwynn Forest", isHeader = true }, two })
    for _, m in ipairs(ns.QuestMobList()) do eq(m.use, nil, m.name) end
    w.mobs = { { name = "Young Wolf", guid = "w1", near = true }, { name = "Raptor", guid = "r1", near = true } }
    w.target = nil
    w.run(ns.TargetMacro({ "Young Wolf", "Raptor" }, 1, false, { Raptor = 501 }))
    eq(w.target.guid, "w1"); eq(#w.uses, 0, "never the raptor's item on the wolf")
    -- An item for the ground or a corpse never reaches a living mob, so no macro has it.
    C_Item.IsItemInRange = function() return nil end
    ns.aims = {}
    eq(next(ns.BlindUses({ Raptor = 501 })), nil); eq(ns.UseHere(501), false)
    local many, uses = {}, {}
    for i = 1, 5 do many[i] = "Defias Something Longer " .. i; uses[many[i]] = 501 end
    local text = ns.TargetMacro(many, 1, false, uses)
    eq(select(2, text:gsub("/targetexact", "")), 2); eq(select(2, text:gsub("/use", "")), 1, "the name stays when its item does not fit")
    w.done()
end)

test("quest item key: long names stay within a macro, two quests on one mob, the row shows the item", function()
    local long = "Bonechewer Raptor Matriarch of the"
    local w = useWorld({
        qlog = { { title = "Elwynn Forest", isHeader = true }, log(nil, long .. " North"), log(501, long .. " North"),
                 log(502, long .. " South"), log(503, long .. " Western Mountains") },
        items = { [501] = { count = 1, range = true, spell = 1 }, [502] = { count = 1, range = true, spell = 2 },
                  [503] = { count = 1, range = true, spell = 3 } },
    })
    local ns = Load()
    local row
    local got = made("GulliAutoQuestTargetRow1")
    ns.SetTargetKey("F")
    row = got()
    local list = ns.QuestMobList()
    eq(#list, 3); eq(list[1].use, 501, "the second quest's item")
    local names, uses = {}, {}
    for i, m in ipairs(list) do names[i] = m.name; uses[m.name] = m.use end
    for first = 1, 3 do
        for _, keep in ipairs({ true, false }) do
            local text = ns.TargetMacro(names, first, keep, uses)
            eq(#text <= 255, true, "within a macro: " .. #text)
            eq(text:find(names[first], 1, true) ~= nil, true)
        end
        eq(#ns.FightMacro(names[first], 123456) <= 255, true)
    end
    eq(row.item:IsShown(), true, "the item on the row")
    eq(ns.TargetMacro({ "A", "B" }, 1, false, { A = 5 }),
       "/cleartarget [nocombat]\n/targetexact A\n/cleartarget [dead]\n/use [exists,nocombat] item:5\n/stopmacro [exists]\n"
       .. "/targetexact [noexists] B\n/cleartarget [dead]")
    w.done()
end)

W.finish()
