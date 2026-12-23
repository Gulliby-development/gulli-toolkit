-- Run from the repository root: lua5.1 tests/attune/test.lua
local G = "Player-1-0000000A" -- the fake client's GUID of this character
local W = dofile("tests/attune/wow.lua")
local test, eq = W.test, W.eq

local function def(ns, key, faction)
    for _, r in ipairs(ns.RAIDS) do
        if r.key == key and (not faction or not r.faction or r.faction == faction) then return r end
    end
end

local function raid(ns, char, key)
    for _, r in ipairs(ns.RaidsFor(char)) do
        if r.key == key then return ns.Progress(char, r) end
    end
end

test("a scan saves done and active quests for this character", function()
    Fake({ done = { [4742] = true, [4743] = true, [4182] = true }, active = { [4183] = true } })
    local ns = Load()
    ns.Scan()
    local c = ns.db.chars[G]
    eq(c.done[4742], true)
    eq(c.active[4183], true)
    eq(c.faction, "Alliance")
    eq(raid(ns, c, "UBRS").ready, true)
    local ony = raid(ns, c, "ONY")
    eq(ony.done, 1)
    eq(ony.next[1], 4183, "the next step is the first one not done")
    eq(ony.steps[2].state, "active")
    eq(ony.ready, false)
end)

test("each faction sees its own Onyxia chain", function()
    Fake({ faction = "Horde" })
    local ns = Load()
    ns.Scan()
    local c = ns.db.chars[G]
    local ony = raid(ns, c, "ONY")
    eq(ony.steps[1].step[1], 4903)
    eq(ony.total, 14)
end)

test("the amulet or the key in the bags means ready", function()
    Fake({ items = { [16309] = 1, [12344] = 1 } })
    local ns = Load()
    ns.Scan()
    local c = ns.db.chars[G]
    eq(raid(ns, c, "ONY").ready, true)
    eq(raid(ns, c, "UBRS").ready, true)
    eq(raid(ns, c, "BRD").ready, false)
end)

test("other characters stay; this one comes first; forget removes one", function()
    Fake({ db = { chars = { ["Alt-Realm"] = { name = "Alt", level = 60, faction = "Alliance", done = {}, active = {} },
                            ["Low-Realm"] = { name = "Low", level = 20, faction = "Alliance", done = {}, active = {} } } },
           level = 10 })
    local ns = Load()
    ns.Scan()
    local list = ns.Chars()
    eq(list[1].key, G); eq(list[2].key, "Alt-Realm"); eq(list[3].key, "Low-Realm")
    ns.Forget("Low-Realm")
    eq(#ns.Chars(), 2)
end)

test("an empty realm name never makes a second entry for one character", function()
    Fake({ level = 50, db = { chars = {
        ["Tester-"] = { name = "Tester", level = 50, faction = "Alliance", done = { [1] = true }, active = {}, t = 200 },
        ["Tester-Realm"] = { name = "Tester", level = 49, faction = "Alliance", done = {}, active = {}, t = 100,
                             old = true },
        ["Alt-Realm"] = { name = "Alt", level = 5, faction = "Alliance", done = {}, active = {}, t = 50 } } } })
    GetRealmName = function() return "" end
    local ns = Load()
    eq(ns.db.chars["Tester-"], nil, "the entry without a realm is merged on load")
    local c = ns.db.chars[G]
    eq(c.done[1], true, "the newer entry wins")
    eq(c.old, true, "and keeps what only the older one had")
    ns.Scan()
    eq(ns.db.chars["Tester-"], nil, "a scan without a realm keeps the saved realm")
    eq(#ns.Chars(), 2)
    eq(ns.Chars()[1].key, G)
    eq(ns.db.chars["Tester-Realm"], nil, "the old name entry moved to the GUID")
end)

test("two characters of one first name keep their own progress (audit A2)", function()
    Fake({ name = "Bullet", surname = "Rainy", guid = "Player-1-000000B1", done = { [4742] = true },
           db = { chars = { ["Bullet-Realm"] = { name = "Bullet", class = "WARRIOR", level = 60, faction = "Alliance",
                                                 done = {}, active = {}, t = 1 } } } })
    local ns = Load()
    ns.Scan()
    eq(ns.db.chars["Bullet-Realm"] ~= nil, true, "a warrior's old entry is not this priest's")
    eq(ns.db.chars["Player-1-000000B1"].name, "Bullet Rainy")
    Fake({ name = "Bullet", surname = "Storm", guid = "Player-1-000000B2", db = GulliAttuneDB })
    ns = Load()
    ns.Scan()
    eq(ns.db.chars["Player-1-000000B2"].done[4742], nil, "the other Bullet's quests are not this one's")
    eq(ns.db.chars["Player-1-000000B1"].done[4742], true)
end)

test("names: the game's quest and zone names first, then English", function()
    Fake({ titles = { [4182] = "Угроза драконов" }, areas = { [46] = "Пылающие степи" } })
    local ns = Load()
    local ony = def(ns, "ONY", "Alliance")
    local step = ony.steps[1]
    eq(ns.QuestName(step), "Угроза драконов")
    eq(ns.Where(step), "Helendis Riverhorn, Пылающие степи")
    eq(ns.RaidName(ony), "Onyxia's Lair")
end)

test("events scan after a short pause; the window opens", function()
    Fake({})
    local ns = Load()
    W.Fire("QUEST_TURNED_IN")
    W.Fire("QUEST_ACCEPTED")
    eq(#W.timers, 1)
    W.RunTimers()
    assert(ns.db.chars[G])
    SlashCmdList.GULLIATTUNE("")
    ns.Refresh()
end)

test("dungeon keys: the chain or the key in the bags; Scholomance has a chain per faction", function()
    Fake({ done = { [3801] = true, [3802] = true }, items = { [17191] = 1 } })
    local ns = Load()
    ns.Scan()
    local c = ns.db.chars[G]
    eq(raid(ns, c, "BRD").ready, true)
    eq(raid(ns, c, "MARA").ready, true, "the Scepter of Celebras in the bags")
    local sch = raid(ns, c, "SCHOLO")
    eq(sch.steps[1].step[1], 5092)
    eq(sch.total, 8)
    Fake({ faction = "Horde", items = { [13704] = 1 } })
    ns = Load()
    ns.Scan()
    c = ns.db.chars[G]
    sch = raid(ns, c, "SCHOLO")
    eq(sch.steps[1].step[1], 5096)
    eq(sch.ready, true, "the Skeleton Key in the bags")
end)

test("City of Dalaran (Forever): the sewer key chain per faction, or the key in the bags", function()
    Fake({ faction = "Horde", done = { [544] = true, [93680] = true } })
    local ns = Load()
    ns.Scan()
    local c = ns.db.chars[G]
    local d = raid(ns, c, "DALARAN")
    eq(d.total, 5)
    eq(d.steps[1].step[1], 544, "Prison Break In for the Horde")
    eq(d.ready, false)
    Fake({ faction = "Alliance", items = { [277507] = 1 } })
    ns = Load()
    ns.Scan()
    c = ns.db.chars[G]
    d = raid(ns, c, "DALARAN")
    eq(d.steps[1].step[1], 92432, "An Alarming Request for the Alliance")
    eq(d.ready, true, "the Dalaran Sewer Key in the bags")
end)

test("only what WoW Forever has, by level: Dalaran first, Onyxia last, no Molten Core, Blackwing Lair or Naxxramas", function()
    Fake({})
    local ns = Load()
    eq(ns.RAIDS[1].key, "DALARAN")
    eq(ns.RAIDS[#ns.RAIDS].key, "ONY")
    local order = {}
    for i, r in ipairs(ns.RAIDS) do
        assert(type(r.level) == "number", "no level for " .. r.key)
        if i > 1 then assert(r.level >= ns.RAIDS[i - 1].level, r.key .. " is out of level order") end
        if order[#order] ~= r.key then order[#order + 1] = r.key end
    end
    eq(table.concat(order, ","), "DALARAN,MARA,BRD,SCHOLO,UBRS,ONY")
    for _, r in ipairs(ns.RAIDS) do
        assert(r.key ~= "MC" and r.key ~= "BWL" and r.key ~= "NAXX", r.key .. " is not in Forever")
        assert(ns.T.en["RAID_" .. r.key], "no name for " .. r.key)
    end
end)

test("steps side by side: the four Tests of Skulls open together, Ascension after all four", function()
    Fake({ faction = "Horde", done = { [4903] = true, [4941] = true, [4974] = true, [6566] = true, [6567] = true,
                                       [6568] = true, [6569] = true, [6570] = true, [6583] = true } })
    local ns = Load()
    ns.Scan()
    local ony = raid(ns, ns.db.chars[G], "ONY")
    local open = {}
    for _, s in ipairs(ony.nexts) do open[#open + 1] = s[1] end
    eq(table.concat(open, ","), "6582,6584,6585", "three tests left, all open at once")
    eq(ony.next[1], 6582)
    for _, x in ipairs(ony.steps) do
        if x.step[1] == 6601 then eq(x.open, false, "Ascension waits for every test") end
    end
    eq(ony.pct, math.floor(9 * 100 / 14))
end)

test("what a step needs: level, kind and items, with the bag count", function()
    Fake({ faction = "Horde", items = { [16786] = 1 } })
    local ns = Load()
    local ony
    for _, r in ipairs(ns.RAIDS) do if r.key == "ONY" and r.faction == "Horde" then ony = r end end
    local n = ns.Needs(ony.steps[9])
    eq(n.level, 55); eq(n.tag, "elite"); eq(n.items[1].id, 16869)
    eq(ns.Needs(ony.steps[14]).tag, "raid")
    eq(ns.Needs(def(ns, "UBRS").steps[1]).tag, "dungeon", "a step inside Blackrock Spire")
    eq(ns.Needs(ony.steps[7]).items[1].id, 16786, "Oculus Illusions asks for the Black Dragonflight Molt")
    eq(ns.Have(16786), 1)
    for _, r in ipairs(ns.RAIDS) do
        for _, s in ipairs(r.steps) do assert(ns.INFO[s[1]], "no info for " .. s[1]) end
    end
end)

test("only reachable chains: a level 30 sees no Onyxia until it starts it", function()
    Fake({ level = 30 })
    local ns = Load()
    ns.Scan()
    local c = ns.db.chars[G]
    eq(ns.Available(c, def(ns, "ONY", "Alliance")), false)
    eq(ns.Available(c, def(ns, "MARA")), false, "Maraudon from 41 is too far at 30")
    c.level = 36
    eq(ns.Available(c, def(ns, "MARA")), true, "five levels away is near enough")
    c.done[4182] = true
    eq(ns.Available(c, def(ns, "ONY", "Alliance")), true, "a started chain always shows")
end)

test("a map pin on the next step, in its zone", function()
    local W = Fake({ areas = { [46] = "Burning Steppes" }, maps = { [1428] = { "Burning Steppes", 1415 } } })
    local ns = Load()
    eq(ns.SetPin(def(ns, "ONY", "Alliance").steps[1]), true)
    eq(W.pins[1].map, 1428); eq(W.pins[1].x, 0.858)
    eq(ns.SetPin(def(ns, "ONY", "Alliance").steps[9]), false, "inside Blackrock Depths: no spot")
end)

test("group: state goes out on the prefix, comes back in, fills tooltips and who lacks access", function()
    local W = Fake({ party = { "Bob", "Ann" }, done = { [4742] = true, [4743] = true } })
    local ns = Load()
    ns.Scan()
    eq(ns.SendState("PARTY"), true)
    eq(W.addon[1].prefix, "GulliAT")
    eq(W.addon[1].msg, "S\tDALARAN=0/2,MARA=0/2,BRD=0/2,SCHOLO=0/8,UBRS=R,ONY=0/16")
    ns.Receive("GulliAT", "S\tONY=9/16,UBRS=R", "PARTY", "Bob-Realm")
    eq(ns.others.Bob.raids.ONY.done, 9)
    eq(ns.others.Bob.raids.UBRS.ready, true)
    local tt = ns.TooltipLines("Bob")
    eq(tt[1], "Upper Blackrock Spire: Ready"); eq(tt[2], "Onyxia's Lair: 9 of 16 steps")
    eq(table.concat(ns.Missing("ONY"), ","), "Tester,Bob,Ann", "Ann did not answer: counted as without")
    eq(table.concat(ns.Missing("UBRS"), ","), "Ann")
    ns.TellGroup("ONY")
    eq(W.chat[1].channel, "PARTY"); eq(W.chat[1].msg, "Without Onyxia's Lair: Tester, Bob, Ann")
    ns.Receive("GulliAT", "H", "PARTY", "Ann")
    eq(#W.addon, 2, "a question gets our state")
    ns.Set("groupMsg", false)
    eq(ns.SendState("PARTY"), false, "the switch stops the messages")
    ns.Receive("GulliAT", "S\tONY=R", "PARTY", "Ann")
    eq(ns.others.Ann, nil)
    ns.Set("tooltip", false)
    eq(#ns.TooltipLines("Bob"), 0)
end)

test("surnames: a message from a whole name finds its member, and our own is never another player", function()
    local W = Fake({ name = "Bullet", surname = "Rainy", party = { "Bullet Storm", "Ann Frost" }, guild = true })
    local ns = Load()
    ns.Scan()
    ns.Receive("GulliAT", "S\tONY=R", "GUILD", "Bullet Rainy-Realm")
    eq(#ns.Heard(), 0, "our own guild message")
    ns.Receive("GulliAT", "S\tONY=9/16", "PARTY", "Bullet Storm")
    ns.Receive("GulliAT", "S\tONY=R", "PARTY", "Ann Frost-Realm")
    local g = ns.Group()
    eq(#g, 2); eq(g[1].name, "Bullet Storm"); eq(g[1].raids.ONY.done, 9)
    eq(g[2].raids.ONY.ready, true)
    eq(#ns.UnitTip("party2"), 1, "the tooltip of a member")
    eq(ns.TooltipLines("Ann")[1], "Onyxia's Lair: Ready", "a first name alone that fits one player")
    ns.Receive("GulliAT", "S\tONY=R", "GUILD", "Ann Snow")
    eq(#ns.TooltipLines("Ann"), 0, "a first name that fits two players says nothing")
    eq(#ns.TooltipLines("Ann Frost"), 1)
end)

test("a question is answered once in a while, not once per question", function()
    local W = Fake({ guild = true })
    local ns = Load()
    ns.Scan()
    for i = 1, 5 do ns.Receive("GulliAT", "H", "GUILD", "Guildie" .. i) end
    eq(#W.addon, 1)
    W.now = W.now + ns.ANSWER_GAP
    ns.Receive("GulliAT", "H", "GUILD", "Guildie1")
    eq(#W.addon, 2)
end)

test("a paused module tells nobody, answers nobody and shows no tooltip line", function()
    local W = Fake({ party = { "Bob" }, guild = true })
    local ns = Load()
    ns.Scan()
    ns.Receive("GulliAT", "S\tONY=R", "PARTY", "Bob")
    eq(#ns.UnitTip("party1"), 1)
    ns.Pause(true)
    W.Fire("CHAT_MSG_ADDON", "GulliAT", "H", "PARTY", "Bob")
    W.Fire("GROUP_ROSTER_UPDATE")
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#W.addon, 0); eq(#ns.UnitTip("party1"), 0)
    ns.Pause(false)
    W.Fire("CHAT_MSG_ADDON", "GulliAT", "H", "PARTY", "Bob")
    eq(#W.addon, 1)
end)

test("a broken save: odd characters and settings never stop the window", function()
    Fake({ db = { chars = { ["Ann-R"] = 5, [3] = {}, ["Zed-R"] = { level = "x", done = 7 } },
                  settings = { groupMsg = "yes", tooltip = 3 } } })
    local ns = Load()
    ns.Scan()
    eq(ns.Get("groupMsg"), true); eq(ns.Get("tooltip"), true)
    eq(#ns.Chars(), 2, "the odd entries go, Zed and this character stay")
    for i = 1, 4 do ns.ShowTab(i) end
    assert(ns.Export():find("Zed"))
end)

test("one TomTom waypoint of ours at a time", function()
    Fake({ areas = { [46] = "Burning Steppes" }, maps = { [1428] = { "Burning Steppes", 1415 } } })
    local ns = Load()
    local live, n = {}, 0
    TomTom = { AddWaypoint = function() n = n + 1; live[n] = true; return n end,
               RemoveWaypoint = function(_, uid) live[uid] = nil end }
    ns.SetPin(def(ns, "ONY", "Alliance").steps[1])
    ns.SetPin(def(ns, "ONY", "Alliance").steps[1])
    eq(n, 2); eq(live[1], nil); eq(live[2], true)
    TomTom = nil
end)

test("ask the guild only in a guild", function()
    local W = Fake({ guild = true })
    local ns = Load()
    eq(ns.AskGuild(), true); eq(W.addon[1].channel, "GUILD"); eq(W.addon[1].msg, "H")
    Fake({})
    eq(Load().AskGuild(), false)
end)

test("news: a step done and a chain ready go to the hub; the guild only with the switch", function()
    local W = Fake({ guild = true, done = { [4742] = true } })
    local ns = Load()
    local notes = {}
    GulliToolkit = { Notify = function(_, t) notes[#notes + 1] = t end }
    ns.Scan()
    W.done[4182] = true
    ns.Scan()
    eq(notes[1], "Onyxia's Lair: step 1 of 16 done")
    W.done[4743] = true
    ns.Scan()
    eq(notes[2], "Upper Blackrock Spire: ready!")
    eq(#W.chat, 0, "no guild line by default")
    ns.Set("announce", true)
    W.items[11000] = 1
    ns.Scan()
    eq(W.chat[1].channel, "GUILD"); eq(W.chat[1].msg, "I can now enter Blackrock Depths!")
    GulliToolkit = nil
end)

test("a step taken says where it is in the chain", function()
    local W = Fake({})
    local ns = Load()
    ns.Scan()
    ns.OnAccepted(4184)
    assert(W.printed[#W.printed]:find("Step 3 of 16: Onyxia's Lair", 1, true), W.printed[#W.printed])
end)

test("export and the hub: one text for every character, a summary line, reset", function()
    local reg
    Fake({ done = { [4182] = true, [4183] = true } })
    GulliToolkit = { Register = function(t) reg = t end }
    local ns = Load()
    ns.Scan()
    eq(ns.Export(), "GAT1;Tester-Realm:PRIEST:60:DALARAN=0/2,MARA=0/2,BRD=0/2,SCHOLO=0/8,UBRS=0/2,ONY=2/16")
    eq(reg.summary(), "Onyxia's Lair: 2 of 16")
    eq(#reg.options, 4)
    reg.options[3].set(true)
    eq(ns.Get("announce"), true)
    reg.reset()
    eq(ns.Get("announce"), false)
    local p = ns.ParseShort("ONY=2/16,UBRS=R")
    eq(p.ONY.total, 16); eq(p.UBRS.ready, true)
    GulliToolkit = nil
end)

test("the window: every tab", function()
    Fake({ party = { "Bob" }, db = { chars = { ["Alt-Realm"] = { name = "Alt", level = 60, faction = "Alliance",
                                                                 done = { [4742] = true }, active = {} } } } })
    local ns = Load()
    ns.Scan()
    ns.Toggle()
    for i = 1, 4 do ns.ShowTab(i) end
    ns.Set("hideEmpty", true); ns.Set("onlyAvail", true)
    ns.ShowTab(1); ns.ShowTab(2)
end)

test("every language has every key, with the same placeholders", function()
    Fake({})
    W.CheckLocales(Load())
end)

test("a secret unit on the world cursor tooltip is skipped, a plain one gets its lines", function()
    Fake({ party = { "Bob" } })
    local ns = Load()
    ns.Receive("GulliAT", "S\tONY=9/16", "PARTY", "Bob-Realm")
    local SECRET = {}
    issecretvalue = function(v) return v == SECRET end
    local called = 0
    UnitIsPlayer = function(u) called = called + 1; if u == SECRET then error("secret unit") end return true end
    eq(#ns.UnitTip(SECRET), 0)
    eq(called, 0, "a secret unit never reaches UnitIsPlayer")
    UnitName = function() return SECRET end
    eq(#ns.UnitTip("mouseover"), 0, "a secret name is skipped")
    UnitName = function() return "Bob" end
    local lines = ns.UnitTip("mouseover")
    eq(lines[1].left, "Onyxia's Lair: 9 of 16 steps")
    eq(lines[1].group, "note")
    issecretvalue = nil
end)

test("group and guild only: a stranger's whisper gets no answer and is not kept", function()
    local W = Fake({ party = { "Bob" } })
    local ns = Load()
    ns.Scan()
    W.Fire("CHAT_MSG_ADDON", "GulliAT", "H", "WHISPER", "Eve-Realm")
    eq(#W.addon, 0, "no answer to a stranger")
    W.Fire("CHAT_MSG_ADDON", "GulliAT", "S\tONY=R", "WHISPER", "Eve-Realm")
    eq(ns.others.Eve, nil)
    W.Fire("CHAT_MSG_ADDON", "GulliAT", "S\tONY=R", "GUILD", "Eve-Realm")
    eq(ns.others.Eve ~= nil, true, "the guild shares")
    W.Fire("CHAT_MSG_ADDON", "GulliAT", "H", "WHISPER", "Bob-Realm")
    eq(#W.addon, 1, "a group member gets an answer")
    for i = 1, ns.OTHERS_MAX + 5 do ns.others["P" .. i] = { raids = {}, t = i } end
    ns.PruneOthers()
    local n = 0
    for _ in pairs(ns.others) do n = n + 1 end
    eq(n, ns.OTHERS_MAX, "at most OTHERS_MAX players are kept")
end)

test("a group the game made is asked on its own channel", function()
    local W = Fake({ party = { "Bob" } })
    local ns = Load()
    ns.Scan()
    W.finder = true
    W.Fire("CHAT_MSG_ADDON", "GulliAT", "H", "INSTANCE_CHAT", "Bob-Realm")
    for _, a in ipairs(W.addon) do assert(a.channel ~= "PARTY" and a.channel ~= "RAID", "sent on " .. tostring(a.channel)) end
    eq(#W.addon > 0, true)
end)

W.finish()
