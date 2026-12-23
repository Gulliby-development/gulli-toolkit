-- Run from the repository root: lua5.1 tests/xp/test.lua
local W = dofile("tests/xp/wow.lua")
local test, eq = W.test, W.eq

test("every language has every text", function()
    Fake({})
    W.CheckLocales(Load())
end)

test("the rate counts the last hour of play", function()
    Fake({ level = 20, now = 0 })
    local ns = Load()
    W.now = 600; W.Gain(500)
    W.now = 1200; W.Gain(500)
    eq(ns.Rate(1200), 1000 * 3600 / 1200)
    eq(ns.Rate(3600 + 601), 500 * 3600 / (599 + ns.IDLE), "the first gain left the hour; the long gap since is a break")
end)

test("a level up counts the rest of the old level", function()
    Fake({ level = 20, xp = 900, xpMax = 1000, now = 0 })
    local ns = Load()
    W.now = 300
    W.Gain(300) -- 100 to finish the level, 200 into the next
    eq(ns.s.gained, 300)
    eq(W.level, 21)
end)

test("time and kills to the next level", function()
    Fake({ level = 20, xp = 0, xpMax = 10000, now = 0 })
    local ns = Load()
    W.now = 1800
    for _ = 1, 10 do
        W.Fire("CHAT_MSG_COMBAT_XP_GAIN", "Boar dies, you gain 100 experience.")
        W.Gain(100)
    end
    local st = ns.Stats(1800)
    eq(st.rate, 6000, "30 minutes without XP count as a 10 minute break")
    eq(st.killsToLevel, 90)
    eq(st.toLevel, 9000 / 6000 * 3600)
    eq(ns.Span(st.toLevel), "1 h 30 min")
end)

test("only kill messages count as kills", function()
    Fake({ level = 52, xp = 0, xpMax = 21000, now = 0 })
    local ns = Load()
    W.now = 600
    for _ = 1, 5 do
        W.Fire("CHAT_MSG_COMBAT_XP_GAIN", "Ragged Owlbeast dies, you gain 200 experience.")
        W.Gain(200)
    end
    W.Fire("CHAT_MSG_COMBAT_XP_GAIN", "Felpaw Wolf dies, you gain 300 experience. (+100 exp Rested bonus)")
    W.Gain(300)
    -- Quest and other XP come through the same event and must stay out of the kills.
    W.Fire("CHAT_MSG_COMBAT_XP_GAIN", "You gain 4200 experience.")
    W.Fire("CHAT_MSG_COMBAT_XP_GAIN", "Experience gained: 4200.")
    W.Gain(8400)
    local st = ns.Stats(600)
    eq(st.kills, 6)
    eq(st.killXP, 1300)
    eq(ns.KillXP("You gain 4200 experience."), nil)
    eq(ns.KillXP("Boar dies, you gain 45 experience. (+10 exp group bonus)"), 45)
end)

test("kill messages of another client language", function()
    Fake({ level = 20 })
    COMBATLOG_XPGAIN_FIRSTPERSON = "%s погибает, вы получаете %d ед. опыта."
    local ns = Load()
    eq(ns.KillXP("Кабан погибает, вы получаете 120 ед. опыта."), 120)
    eq(ns.KillXP("Вы получаете 900 ед. опыта."), nil)
    COMBATLOG_XPGAIN_FIRSTPERSON = nil
end)

test("quest XP is counted apart", function()
    Fake({ level = 20 })
    local ns = Load()
    W.Fire("QUEST_TURNED_IN", 123, 850, 100)
    W.Gain(850)
    eq(ns.Stats().quests, 1)
    eq(ns.Stats().questXP, 850)
    eq(ns.Stats().kills, 0)
end)

test("kills, quests and other XP add up to the total the bar gained", function()
    Fake({ level = 52, xp = 0, xpMax = 200000, now = 0 })
    local ns = Load()
    W.now = 100
    -- the message first, then the bar
    W.Fire("CHAT_MSG_COMBAT_XP_GAIN", "Boar dies, you gain 300 experience.")
    W.Gain(300)
    -- the bar first, then the message a moment later
    W.Gain(250)
    W.now = 101
    W.Fire("CHAT_MSG_COMBAT_XP_GAIN", "Boar dies, you gain 250 experience.")
    -- a hand-in the game reports bigger than what reaches the bar
    W.Fire("QUEST_TURNED_IN", 7, 5000, 0)
    W.Gain(3000)
    -- exploring: no message claims it
    W.now = 130
    W.Gain(510)
    -- a hand-in that never shows on the bar runs out and claims nothing later
    W.now = 140
    W.Fire("QUEST_TURNED_IN", 8, 4000, 0)
    W.now = 140 + ns.PEND + 1
    W.Gain(700)
    local st = ns.Stats()
    eq(st.kills, 2); eq(st.killXP, 550)
    eq(st.quests, 2); eq(st.questXP, 3000)
    eq(st.otherXP, 1210)
    eq(st.killXP + st.questXP + st.otherXP, st.gained, "the parts make the total")
    eq(st.gained, 4760)
    -- the level's history takes the same measured parts
    eq(ns.cdb.cur.killXP, 550); eq(ns.cdb.cur.questXP, 3000)
end)

test("an older session whose messages counted more than the bar is cut to the total", function()
    Fake({ level = 53, now = 1000,
           cdb = { s = { t = 0, gained = 122794, kills = 160, killXP = 42749, quests = 19, questXP = 99500,
                         active = 900, lastActive = 990, events = {}, buckets = {} } } })
    local ns = Load()
    local st = ns.Stats()
    eq(st.killXP, 42749)
    eq(st.questXP, 122794 - 42749)
    eq(st.otherXP, 0)
    eq(st.killXP + st.questXP + st.otherXP, st.gained)
end)

test("the big pace is the whole session, the small one the last hour", function()
    Fake({ level = 30, xp = 0, xpMax = 1000000, now = 0 })
    local ns = Load()
    W.now = 600; W.Gain(6000)
    W.now = 4200; W.Gain(600)
    W.now = 4800; W.Gain(600)
    local st = ns.Stats(4800)
    eq(st.avg, 7200 * 3600 / (600 + ns.IDLE + 600), "the long gap counts as a break")
    eq(st.rate, 1200 * 3600 / (ns.IDLE + 600), "the last hour holds only the last two gains")
    W.Fire("QUEST_TURNED_IN", 1, 0, 0)
    ns.Toggle()
    ns.Refresh()
end)

test("short numbers", function()
    Fake({})
    local ns = Load()
    eq(ns.Short(950), "950"); eq(ns.Short(1234), "1.2k"); eq(ns.Short(45678), "45k")
end)

test("the bar hides at the top level and when switched off", function()
    Fake({ level = 20, now = 0 })
    local ns = Load()
    W.now = 120; W.Gain(100)
    assert(ns.BarText():find("3.0k XP/h", 1, true), ns.BarText())
    W.level = 60
    ns.Refresh()
    eq(ns.MaxLevel(), true)
    ns.Toggle()
    W.Fire("PLAYER_ENTERING_WORLD", false, true)
    eq(ns.s.gained, 100, "a /reload keeps the session")
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    eq(ns.s.gained, 0, "a new login starts a new session")
end)

test("older saves get the bar's new settings", function()
    Fake({ db = { bar = false } })
    local ns = Load()
    eq(ns.db.bar, false, "a saved choice stays")
    eq(ns.db.locked, nil); eq(ns.db.alpha, 100); eq(ns.db.scale, 100)
end)

test("the bar starts hidden, once also for older saves", function()
    Fake({ db = { bar = true, locked = true } })
    local ns = Load()
    eq(ns.db.bar, false, "hidden once"); eq(ns.db.locked, nil, "no lock of its own")
    ns.SetPref("bar", true)
    W.Fire("ADDON_LOADED", "Gulli-XP")
    eq(ns.db.bar, true, "a later choice stays")
end)

test("the line under the bar: level done, then the rested part", function()
    Fake({ level = 20, xp = 250, xpMax = 1000, rested = 500 })
    local ns = Load()
    local done, rested = ns.BarParts(ns.Stats())
    eq(done, 0.25); eq(rested, 0.5)
    W.rested = 5000
    done, rested = ns.BarParts(ns.Stats())
    eq(rested, 0.75, "rested never runs past the level")
end)

local function theBar(ns)
    ns.SetPref("bar", true)
    return ns.BarFrame()
end

test("the bar moves only in the Unlock mode, through its mover", function()
    Fake({ level = 20 })
    local ns = Load()
    eq(ns.BarFrame() ~= nil, true, "the hub can get the bar before it was ever shown")
    local bar = assert(theBar(ns), "the bar is built")
    local mover = rawget(bar, "mover")
    assert(mover, "the bar has a mover")
    eq(rawget(bar, "_OnDragStart"), nil, "the bar itself is never dragged")
    ns.Move(true)
    eq(mover:IsShown(), true, "Unlock mode shows the mover")
    ns.Move(false)
    eq(mover:IsShown(), false)
end)

test("opacity and size change the bar", function()
    Fake({ level = 20 })
    local ns = Load()
    local bar = theBar(ns)
    local scale
    rawset(bar, "SetScale", function(_, v) scale = v end)
    ns.SetPref("scale", 150)
    eq(scale, 1.5)
    ns.SetPref("alpha", 0)
    eq(ns.db.alpha, 0)
end)

test("the hub lists the bar in the Unlock mode", function()
    Fake({ level = 20 })
    local got
    GulliToolkit = { Register = function(m) got = m end }
    local ns = Load()
    eq(#got.options, 1, "the bar's switch is only in Frames on screen")
    local fr = got.frames[1]
    eq(fr.key, "bar"); eq(fr.get(), false)
    fr.set(true)
    eq(ns.db.bar, true); eq(fr.get(), true)
    assert(fr.frame(), "the hub gets the bar")
end)

test("the session lasts until the player leaves the game", function()
    Fake({ level = 20, now = 0 })
    local ns = Load()
    W.now = 300; W.Gain(400)
    local saved = GulliXPCharDB
    eq(saved.s.gained, 400, "the session is saved per character")
    -- /reload: the files run again with the saved variables.
    Fake({ level = 20, now = 400, cdb = saved, xp = 400 })
    ns = Load()
    eq(ns.s.gained, 400, "kept")
    W.now = 500; W.Gain(100)
    eq(ns.s.gained, 500)
    -- A /reload after a long break keeps it too, and so do loading screens.
    Fake({ level = 20, now = 500 + 3 * ns.IDLE, cdb = saved, xp = 500 })
    ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", false, true)
    eq(ns.s.gained, 500, "a /reload after a long break keeps the session")
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    eq(ns.s.gained, 500, "a loading screen or a dungeon keeps it")
    -- A disconnect or a quick relog keeps it; a login after leaving the game starts anew.
    W.Fire("PLAYER_LOGOUT")
    local out = W.now
    Fake({ level = 20, now = out + 300, cdb = saved, xp = 500 })
    ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    eq(ns.s.gained, 500, "a login five minutes later keeps the session")
    W.Fire("PLAYER_LOGOUT")
    Fake({ level = 20, now = W.now + ns.Skin.RELOG_KEEP + 1, cdb = saved, xp = 500 })
    ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    eq(ns.s.gained, 0, "a login after leaving the game starts a new session")
end)

test("breaks do not count as play time", function()
    Fake({ level = 20, now = 0 })
    local ns = Load()
    W.now = 100; W.Gain(10)
    W.now = 5000; W.Gain(10)
    eq(ns.Active(5000), 100 + ns.IDLE)
    eq(ns.Stats(5000).session, 100 + ns.IDLE)
end)

test("finished quests: their XP, the gold part of the line and the level after hand-in", function()
    Fake({ level = 20, xp = 200, xpMax = 1000, rested = 300 })
    local quests = { { questID = 1, done = true, xp = 150 }, { isHeader = true }, { questID = 2, done = false, xp = 900 },
                     { questID = 3, done = true, xp = 50 } }
    C_QuestLog = {
        GetNumQuestLogEntries = function() return #quests end,
        GetInfo = function(i) return quests[i] end,
        IsComplete = function(id) for _, q in ipairs(quests) do if q.questID == id then return q.done end end end,
    }
    GetQuestLogRewardXP = function(id) for _, q in ipairs(quests) do if q.questID == id then return q.xp end end end
    local ns = Load()
    local st = ns.Stats()
    eq(st.ready, 200); eq(st.readyN, 2)
    eq(st.readyPercent, 40)
    local done, rested, ready = ns.BarParts(st)
    eq(done, 0.2); eq(ready, 0.2); eq(rested, 0.3)
    quests[3].done = true
    eq(ns.Stats().ready, 200, "cached until the log changes")
    W.Fire("QUEST_LOG_UPDATE")
    eq(ns.Stats().ready, 1100)
    local _, r2, rd2 = ns.BarParts(ns.Stats())
    eq(rd2, 0.8, "never past the end of the level")
    eq(r2, 0)
    local tip = table.concat(ns.TipLines(), "\n")
    assert(tip:find("1.1k", 1, true), tip)
    C_QuestLog, GetQuestLogRewardXP = nil, nil
end)

test("each level goes into the history with its play time, and the hub hears of it", function()
    Fake({ level = 20, xp = 0, xpMax = 1000, now = 0 })
    local notes = {}
    GulliToolkit = { Register = function() end, Notify = function(k, t) notes[#notes + 1] = t end }
    local ns = Load()
    W.now = 300; W.Fire("CHAT_MSG_COMBAT_XP_GAIN", "Boar dies, you gain 600 experience."); W.Gain(600)
    W.now = 600; W.Fire("QUEST_TURNED_IN", 1, 500, 0); W.Gain(500)
    W.Fire("PLAYER_LEVEL_UP", 21)
    local e = ns.Levels()[1]
    eq(e.level, 20); eq(e.time, 600); eq(e.kills, 1); eq(e.killXP, 600); eq(e.questXP, 500)
    eq(#notes, 1)
    assert(notes[1]:find("21", 1, true) and notes[1]:find("10 min", 1, true), notes[1])
    GulliToolkit = nil
end)

test("other XP, quests to level and the bar's text choices", function()
    Fake({ level = 20, xp = 0, xpMax = 10000, now = 0 })
    local ns = Load()
    W.now = 60
    W.Fire("QUEST_TURNED_IN", 1, 1000, 0); W.Gain(1000)
    W.Gain(500) -- exploring
    local st = ns.Stats()
    eq(st.otherXP, 500)
    eq(st.questsToLevel, 9)
    for _, m in ipairs(ns.TEXTS) do
        ns.SetPref("text", m)
        assert(ns.BarText() ~= "", m)
        assert(ns.L["TEXT_" .. m:upper()], "no label for " .. m)
    end
    ns.SetPref("text", "pct")
    eq(ns.BarText(), "Level 20: 15%")
    ns.SetPref("text", "left")
    eq(ns.BarText(), "8.5k XP to go (15%)")
end)

test("summary, shift-click to chat, move and reset for the hub", function()
    Fake({ level = 20, xp = 0, xpMax = 10000, now = 0 })
    local got
    GulliToolkit = { Register = function(m) got = m end }
    local ns = Load()
    W.now = 600; W.Gain(1000)
    assert(got.summary():find("Level 21", 1, true), got.summary())
    -- the hub's session card: the pace, when the level comes, a column per 10 minutes, the level's bar
    local ses = got.session()
    eq(ses.value, ns.Short(ns.SessionRate()), "the whole session's pace")
    eq(ses.unit, ns.L.TEXT_RATE)
    assert(ses.line:find(ns.Span(ns.Stats().toLevel), 1, true), ses.line)
    eq(#ses.bars, 2, "600 seconds in: the second column")
    eq(ses.bars[1] + ses.bars[2], 1000, "the columns hold what was gained")
    eq(ses.progress.value, 0.1)
    eq(ses.progress.left, 20)
    eq(ses.progress.right, "10%")
    eq(ses.at, 600, "when XP last came in")
    eq(ses.tile.value, "+1.0k", "its small tile while another source leads the card")
    eq(ses.tile.label, "XP")
    eq(ses.tip.rows[1][1], ns.L.ROW_OTHER, "where the XP came from, for the card's tooltip")
    eq(ses.tip.rows[1][2], "100%")
    eq(ses.facts, nil, "no finished quest waits")
    W.now = 600 + 20 * ns.BUCKET
    eq(#got.session().bars, ns.SESSION_COLUMNS, "only the newest columns")
    W.now = 600
    assert(ns.ShareText():find("Level 20", 1, true))
    local sent
    IsInGroup = function() return true end
    SendChatMessage = function(text, ch) sent = ch end
    ns.Share()
    eq(sent, "PARTY")
    IsInGroup, SendChatMessage = nil, nil
    got.move(true)
    eq(ns.moving, true, "the Unlock mode")
    got.move(false)
    ns.SetPref("alpha", 30)
    got.reset()
    eq(ns.db.alpha, 100); eq(ns.db.bar, false); eq(ns.db.hudHidden, true)
    W.level = 60
    GetWatchedFactionInfo = function() return "Darnassus", 5, 3000, 9000, 4500 end
    FACTION_STANDING_LABEL5 = "Friendly"
    eq(got.summary(), "Darnassus: Friendly, 25%", "at the top level: the watched reputation")
    eq(got.session(), nil, "no XP session at the top level")
    ns.Refresh()
    GetWatchedFactionInfo, FACTION_STANDING_LABEL5, GulliToolkit = nil, nil, nil
end)

test("the window builds with its three tabs", function()
    Fake({ level = 20 })
    local ns = Load()
    ns.Toggle()
    local tabs, pages = ns.Tabs()
    eq(#pages, 3)
    tabs:Select(2)
    tabs:Select(3)
    ns.Refresh()
end)

test("the tooltip comes in blocks and the bar can be filled or a thin line", function()
    Fake({ level = 20, xp = 200, xpMax = 1000, now = 0 })
    local ns = Load()
    local heads = {}
    for _, r in ipairs(ns.TipRows()) do if r.head then heads[#heads + 1] = r.head end end
    eq(table.concat(heads, ","), "Pace,Level,Session")
    eq(ns.db.style, "fill")
    ns.Refresh()
    ns.SetPref("style", "line")
    eq(ns.db.style, "line")
    for _, k in ipairs(ns.STYLES) do assert(ns.L["STYLE_" .. k:upper()], k) end
end)

test("GulliXP.Session gives the session's XP and play time (audit C2)", function()
    Fake({ level = 20, now = 0 })
    Load()
    W.now = 600; W.Gain(500)
    local s = GulliXP.Session()
    eq(s.gained, 500)
    assert(s.active > 0)
    s.gained = 0
    eq(GulliXP.Session().gained, 500, "a copy")
end)

test("without the hub, Shift and a drag on its head move the bar and save the place", function()
    Fake({ level = 20 })
    local ns = Load()
    local bar = ns.BarFrame()
    bar:Show()
    rawset(bar, "IsVisible", function() return true end)
    local g = bar.shiftGrip
    assert(g, "the bar has a grip")
    local shift, moved = false, 0
    IsShiftKeyDown = function() return shift end
    rawset(bar, "StartMoving", function() moved = moved + 1 end)
    W.Fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
    eq(g:IsShown(), false, "no grip without Shift")
    shift = true
    W.Fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
    eq(g:IsShown(), true, "Shift shows the grip")
    ns.db.point = nil
    g:GetScript("OnDragStart")(g)
    eq(moved, 1)
    shift = false
    g:GetScript("OnDragStop")(g)
    assert(ns.db.point, "the place is saved")
    eq(g:IsShown(), false, "Shift let go hides the grip")
    -- a fight that ends the drag saves the place the bar stands at
    shift = true
    W.Fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
    ns.db.point = nil
    g:GetScript("OnDragStart")(g)
    eq(moved, 2)
    W.Fire("PLAYER_REGEN_DISABLED")
    assert(ns.db.point, "the place of a drag a fight ended is saved")
    eq(g:IsShown(), false, "the fight hides the grip")
    -- in a fight nothing moves
    shift, W.combat = true, true
    W.Fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
    eq(g:IsShown(), false, "no grip in a fight")
    g:GetScript("OnDragStart")(g)
    eq(moved, 2, "no move in a fight")
    -- with the hub the Unlock mode is the way
    W.combat = false
    GulliToolkit = { Register = function() end }
    W.Fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
    eq(g:IsShown(), false, "no grip with the hub")
    GulliToolkit, IsShiftKeyDown = nil, nil
end)

test("a level the game does not know yet at login never drops the time of the real one", function()
    Fake({ level = 0, xp = 0, xpMax = 0, now = 5000,
           cdb = { cur = { level = 20, active = 900, kills = 3, killXP = 30, questXP = 0, t = 1 } } })
    local ns = Load()
    eq(ns.cdb.cur.active, 900)
    W.level, W.xp, W.xpMax = 20, 100, 1000
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    eq(ns.cdb.cur.active, 900)
    eq(ns.lastXP, 100)
end)

test("a big gain that ends above the old XP still counts the rest of the old level", function()
    Fake({ level = 2, xp = 100, xpMax = 1000, now = 0 })
    local ns = Load()
    W.now = 60
    W.level, W.xpMax = 3, 1400
    W.Fire("PLAYER_LEVEL_UP", 3) -- the size of the level came before the XP
    eq(ns.s.gained, 0)
    W.xp = 150
    W.Fire("PLAYER_XP_UPDATE")
    eq(ns.s.gained, 1050)
end)

test("a hidden XP bar and a broken save never stop the module", function()
    Fake({ level = 20, xp = 100, xpMax = 1000, now = 1000,
           db = { alpha = 500, scale = 0, text = "zz", style = "zz", point = { 1 } },
           cdb = { s = { t = 10, gained = "x", events = { 1, { "a" }, { 900, 50 } }, buckets = { x = 1, [2] = 50 }, v = 2 },
                   cur = { level = 20 }, levels = { 5, { level = 19 }, { time = 5 } } } })
    local ns = Load()
    eq(ns.db.text, "all"); eq(ns.db.style, "fill"); eq(ns.db.alpha, 100); eq(ns.db.scale, 60); eq(ns.db.point, nil)
    eq(#ns.s.events, 1); eq(ns.s.gained, 0); eq(#ns.Levels(), 1); eq(ns.Levels()[1].time, 0)
    ns.Toggle(); ns.Stats(); ns.Session()
    local old = W.xp
    issecretvalue = function(v) return v == 777 end
    W.xp = 777
    W.Fire("PLAYER_ENTERING_WORLD", false, true)
    W.Fire("PLAYER_XP_UPDATE")
    eq(ns.Stats().cur, 100, "what was read last")
    issecretvalue = nil
    W.xp = old
end)

test("the last standing of a reputation is a full bar", function()
    Fake({ level = 60 })
    local ns = Load()
    local oldR = C_Reputation
    C_Reputation = { GetWatchedFactionData = function()
        return { name = "X", reaction = 8, currentReactionThreshold = 42000, nextReactionThreshold = 42000, currentStanding = 42999 } end }
    local _, _, v, size = ns.WatchedFaction()
    eq(v, 1); eq(size, 1)
    C_Reputation = oldR
end)

W.finish()
