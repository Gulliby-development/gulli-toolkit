-- Run from the repository root: lua5.1 tests/social/test.lua
local W = dofile("tests/social/wow.lua")
local test, eq = W.test, W.eq

test("every language has every text", function()
    Fake({})
    W.CheckLocales(Load())
end)

test("a whisper that is a key word gets an invite", function()
    Fake({})
    Load()
    W.Fire("CHAT_MSG_WHISPER", " INV ", "Bob-Realm")
    W.Fire("CHAT_MSG_WHISPER", "can you inv me later?", "Ann")
    eq(table.concat(W.did, ","), "invite:Bob-Realm")
end)

test("no invite when the group is full or someone else leads", function()
    Fake({ group = { 5, true } })
    Load()
    W.Fire("CHAT_MSG_WHISPER", "inv", "Bob")
    Fake({ group = { 2, false } })
    Load()
    W.Fire("CHAT_MSG_WHISPER", "inv", "Bob")
    eq(#W.did, 0)
    assert(W.printed[#W.printed]:find("cannot invite", 1, true))
end)

test("invites only friends and guild when asked to", function()
    Fake({ friends = { "Ann" }, guild = { "Gus-Realm" }, db = { inviteKnown = true } })
    Load()
    W.Fire("CHAT_MSG_WHISPER", "inv", "Bob")
    W.Fire("CHAT_MSG_WHISPER", "inv", "Ann")
    W.Fire("CHAT_MSG_WHISPER", "123", "Gus-Realm")
    eq(table.concat(W.did, ","), "invite:Ann,invite:Gus-Realm")
end)

test("invites from friends are accepted; strangers only turned away when switched on", function()
    Fake({ friends = { "Ann" } })
    local ns = Load()
    W.Fire("PARTY_INVITE_REQUEST", "Ann")
    W.Fire("PARTY_INVITE_REQUEST", "Bob")
    eq(table.concat(W.did, ","), "accept")
    ns.db.blockStrangers = true
    W.Fire("PARTY_INVITE_REQUEST", "Bob")
    eq(W.did[2], "decline")
end)

test("duels and guild invites are turned away only when switched on", function()
    Fake({})
    local ns = Load()
    W.Fire("DUEL_REQUESTED", "Bob"); W.Fire("GUILD_INVITE_REQUEST", "Bob", "Guild")
    eq(#W.did, 0)
    ns.db.noDuels, ns.db.noGuildInvites = true, true
    W.Fire("DUEL_REQUESTED", "Bob"); W.Fire("GUILD_INVITE_REQUEST", "Bob", "Guild")
    eq(table.concat(W.did, ","), "noduel,noguild")
end)

test("everything off does nothing; secret names are skipped", function()
    Fake({ friends = { "Ann" }, db = { invite = false, acceptKnown = false } })
    local ns = Load()
    W.Fire("CHAT_MSG_WHISPER", "inv", "Ann")
    W.Fire("PARTY_INVITE_REQUEST", "Ann")
    eq(#W.did, 0)
    ns.db.invite = true
    issecretvalue = function() return true end
    W.Fire("CHAT_MSG_WHISPER", "inv", "Ann")
    eq(#W.did, 0)
    ns.Toggle()
end)

test("Battle.net friends count as friends while the switch is on", function()
    Fake({ bnet = { "Bnetpal" } })
    local ns = Load()
    eq(ns.Known("Bnetpal-Other"), true)
    ns.db.bnet = false
    eq(ns.Known("Bnetpal"), false)
end)

test("a whisper back when no invite can go out", function()
    Fake({ group = { 5, true } })
    local ns = Load()
    W.Fire("CHAT_MSG_WHISPER", "inv", "Bob")
    eq(W.said[1], "WHISPER:Bob:Sorry, my group is full.")
    Fake({ group = { 2, false } })
    Load()
    W.Fire("CHAT_MSG_WHISPER", "inv", "Bob")
    eq(W.said[1], "WHISPER:Bob:Sorry, I am not the group leader.")
    Fake({ db = { inviteKnown = true } })
    ns = Load()
    W.Fire("CHAT_MSG_WHISPER", "inv", "Bob")
    eq(W.said[1], "WHISPER:Bob:Sorry, I only invite friends and guild.")
    ns.db.reply = false
    W.Fire("CHAT_MSG_WHISPER", "inv", "Bob")
    eq(#W.said, 1, "the switch stops it")
end)

test("a full party becomes a raid only with the switch", function()
    Fake({ group = { 5, true }, db = { toRaid = true } })
    local ns = Load()
    eq(ns.InviteState(), "raid")
    W.Fire("CHAT_MSG_WHISPER", "inv", "Bob")
    eq(table.concat(W.did, ","), "raid,invite:Bob")
end)

test("key words: the whole whisper or its start", function()
    Fake({})
    local ns = Load()
    eq(ns.IsAsk("inv please"), false)
    ns.db.match = "START"
    eq(ns.IsAsk("inv please"), true)
    eq(ns.IsAsk("invisible"), false, "a word, not a prefix")
    eq(ns.IsAsk("INV"), true)
end)

test("the Recent log, today's count and the hub feed", function()
    Fake({ friends = { "Ann" }, db = { blockStrangers = true, noDuels = true } })
    local notes = {}
    GulliToolkit = { Notify = function(_, t) notes[#notes + 1] = t end }
    local ns = Load()
    W.Fire("PARTY_INVITE_REQUEST", "Bob")
    W.Fire("DUEL_REQUESTED", "Cid")
    W.Fire("DUEL_REQUESTED", "Ann")
    W.Fire("CHAT_MSG_WHISPER", "inv", "Dan")
    eq(#ns.db.log, 3, "a duel from a friend still comes")
    eq(ns.db.log[1].what, "invited"); eq(ns.db.log[3].what, "invite"); eq(ns.db.log[3].who, "Bob")
    eq(ns.Today(), 2)
    eq(#notes, 2, "only what was turned away goes to the feed")
    for i = 1, 25 do ns.Log("invited", "P" .. i) end
    eq(#ns.db.log, ns.LOG_MAX)
    ns.ShowPage(2)
    ns.ShowPage(1)
end)

test("allow and deny lists win over everything", function()
    Fake({ friends = { "Ann" }, db = { inviteKnown = true } })
    local ns = Load()
    ns.AddTo("allow", "Bob-Realm")
    eq(ns.db.allow, "Bob")
    W.Fire("CHAT_MSG_WHISPER", "inv", "Bob")
    eq(W.did[1], "invite:Bob")
    ns.AddTo("deny", "Ann")
    W.Fire("PARTY_INVITE_REQUEST", "Ann")
    eq(W.did[2], "decline", "a friend on the deny list is declined")
    ns.AddTo("allow", "Ann")
    eq(ns.db.deny, "", "allowing takes the name off the deny list")
    eq(ns.db.allow, "Bob, Ann")
end)

test("summons and resurrections only with their switch and out of combat", function()
    Fake({})
    local ns = Load()
    W.Fire("CONFIRM_SUMMON"); W.Fire("RESURRECT_REQUEST", "Pri")
    eq(#W.did, 0)
    ns.db.summon, ns.db.res = true, true
    W.combat = true
    W.Fire("CONFIRM_SUMMON"); W.Fire("RESURRECT_REQUEST", "Pri")
    eq(#W.did, 0)
    W.combat = false
    W.Fire("CONFIRM_SUMMON"); W.Fire("RESURRECT_REQUEST", "Pri")
    eq(table.concat(W.did, ","), "summon,res")
end)

test("trades and charters from strangers close; from friends they stay", function()
    Fake({ friends = { "Ann" } })
    local ns = Load()
    W.trader, W.petition = "Bob", "Bob"
    W.Fire("TRADE_SHOW"); W.Fire("PETITION_SHOW")
    eq(#W.did, 0)
    ns.db.noTrade, ns.db.noPetition = true, true
    W.Fire("TRADE_SHOW"); W.Fire("PETITION_SHOW")
    eq(table.concat(W.did, ","), "notrade,nopetition")
    W.trader, W.petition = "Ann", "Ann"
    W.Fire("TRADE_SHOW"); W.Fire("PETITION_SHOW")
    eq(#W.did, 2)
end)

test("spam whispers from strangers are hidden only with the switch", function()
    Fake({ friends = { "Ann" } })
    local ns = Load()
    local filter = W.filters.CHAT_MSG_WHISPER
    eq(filter(nil, "CHAT_MSG_WHISPER", "Cheap gold at www.example.com", "Spammer"), false)
    ns.db.spam = true
    eq(filter(nil, "CHAT_MSG_WHISPER", "Cheap gold at www.example.com", "Spammer"), true)
    eq(filter(nil, "CHAT_MSG_WHISPER", "1000g = 5 usd", "Spammer2"), true)
    eq(filter(nil, "CHAT_MSG_WHISPER", "want some gold for the run?", "Ann"), false, "friends are never spam")
    eq(filter(nil, "CHAT_MSG_WHISPER", "hi, are you going to RFC?", "Bob"), false)
    eq(ns.db.log[1].what, "spam")
end)

test("the hub gets a summary and a reset", function()
    Fake({ db = { noDuels = true } })
    local got
    GulliToolkit = { Register = function(info) got = info end }
    local ns = Load()
    eq(got.summary(), nil, "nothing to say")
    W.Fire("DUEL_REQUESTED", "Cid")
    eq(got.summary(), "1 turned away today")
    got.reset()
    eq(ns.db.noDuels, false)
    assert(#got.options <= 6)
end)

test("paused from the hub it answers no whisper", function()
    Fake({})
    local reg
    GulliToolkit = { Register = function(t) reg = t end }
    Load()
    GulliToolkit = nil
    reg.pause(true)
    W.Fire("CHAT_MSG_WHISPER", "inv", "Bob")
    eq(#W.did, 0, "paused")
    reg.pause(false)
    W.Fire("CHAT_MSG_WHISPER", "inv", "Bob")
    eq(W.did[1], "invite:Bob", "started again")
end)

test("busy auto-reply: once per player every few minutes, only when on and busy", function()
    Fake({})
    local ns = Load()
    W.combat = true
    W.Fire("CHAT_MSG_WHISPER", "hi", "Ann")
    eq(#W.said, 0, "off by default")
    ns.db.busy = true
    W.Fire("CHAT_MSG_WHISPER", "hi", "Ann")
    W.Fire("CHAT_MSG_WHISPER", "hi?", "Ann")
    eq(#W.said, 1)
    assert(W.said[1]:find("^WHISPER:Ann:Sorry"))
    W.now = W.now + ns.db.busyMinutes * 60
    ns.db.busyText = "Raiding, later"
    W.Fire("CHAT_MSG_WHISPER", "hi??", "Ann")
    eq(W.said[2], "WHISPER:Ann:Raiding, later")
    W.combat = false
    W.Fire("CHAT_MSG_WHISPER", "yo", "Bob")
    eq(#W.said, 2, "not busy: no answer")
    ns.db.busyAlways = true
    W.Fire("CHAT_MSG_WHISPER", "yo", "Bob")
    eq(#W.said, 3)
    eq(ns.db.log[1].what, "busy")
    W.Fire("CHAT_MSG_WHISPER", "inv", "Cid")
    eq(#W.said, 3, "an invite is not answered as busy")
    ns.ShowPage(1)
end)

test("Battle.net friend requests are turned away only when switched on; game friend requests stay", function()
    Fake({ bnetInvites = { { inviteID = 7, accountName = "Spammer", friendLevel = 1 },
                           { inviteID = 8, accountName = "Ingame", friendLevel = 2 } } })
    local ns = Load()
    W.Fire("BN_FRIEND_INVITE_ADDED", 7)
    eq(#W.did, 0)
    ns.db.noBnet = true
    W.Fire("BN_FRIEND_INVITE_ADDED", 7)
    eq(table.concat(W.did, ","), "nobnet:7")
    eq(select(2, ns.Today()).bnet, 1)
end)

test("join requests from strangers are turned away, friends get through, each answered once", function()
    Fake({ friends = { "Ann" }, joins = { { guid = "G1", name = "Bob" }, { guid = "G2", name = "Ann" } } })
    local ns = Load()
    W.Fire("GROUP_INVITE_CONFIRMATION")
    eq(#W.did, 0)
    ns.db.noJoin = true
    W.Fire("GROUP_INVITE_CONFIRMATION")
    W.Fire("GROUP_INVITE_CONFIRMATION")
    W.RunTimers()
    eq(table.concat(W.did, ","), "nojoin:G1")
    eq(W.joins[1].guid, "G2")
end)

test("quests strangers share are turned away; NPC quests and friends' shares stay", function()
    Fake({ friends = { "Ann" } })
    local ns = Load()
    W.sharer = "Bob"
    W.Fire("QUEST_DETAIL")
    eq(#W.did, 0)
    ns.db.noShared = true
    W.Fire("QUEST_DETAIL")
    W.sharer = "Ann"; W.Fire("QUEST_DETAIL")
    W.sharer = nil; W.Fire("QUEST_DETAIL")
    eq(table.concat(W.did, ","), "noquest")
    eq(GulliSocial.DeclinesShare("Bob"), true)
    eq(GulliSocial.DeclinesShare("Ann"), false)
    eq(ns.OnQuestConfirm("Bob"), true)
    issecretvalue = function() return true end
    eq(GulliSocial.DeclinesShare("Bob"), false)
    issecretvalue = nil
end)

test("in a battleground the spirit goes at once, not with Shift, a soulstone or outside", function()
    Fake({})
    local ns = Load()
    W.dead = true
    W.instance = "pvp"
    W.Fire("PLAYER_DEAD"); W.RunTimers()
    eq(#W.did, 0)
    ns.db.bgRelease = true
    W.instance = "party"
    W.Fire("PLAYER_DEAD"); W.RunTimers()
    W.instance = "pvp"
    W.shift = true; W.Fire("PLAYER_DEAD"); W.RunTimers()
    W.shift = false
    W.selfRes = { { name = "Soulstone" } }; W.Fire("PLAYER_DEAD"); W.RunTimers()
    W.selfRes = nil
    eq(#W.did, 0)
    W.Fire("PLAYER_DEAD"); W.RunTimers()
    eq(table.concat(W.did, ","), "release")
end)

test("the spirit healer's wave is taken once per death in a battleground", function()
    Fake({})
    local ns = Load()
    W.instance = "pvp"
    W.Fire("AREA_SPIRIT_HEALER_IN_RANGE")
    eq(#W.did, 0)
    ns.db.bgSpirit = true
    W.Fire("AREA_SPIRIT_HEALER_IN_RANGE"); W.Fire("AREA_SPIRIT_HEALER_IN_RANGE")
    W.Fire("PLAYER_UNGHOST")
    W.Fire("AREA_SPIRIT_HEALER_IN_RANGE")
    eq(table.concat(W.did, ","), "spirit,spirit")
end)

test("paused, the new rules do nothing", function()
    Fake({ joins = { { guid = "G1", name = "Bob" } }, bnetInvites = { { inviteID = 3, friendLevel = 1 } },
           db = { noJoin = true, noBnet = true, noShared = true, bgRelease = true } })
    local ns = Load()
    ns.paused = true
    W.sharer = "Bob"; W.dead = true; W.instance = "pvp"
    for _, e in ipairs({ "GROUP_INVITE_CONFIRMATION", "BN_FRIEND_INVITE_ADDED", "QUEST_DETAIL", "PLAYER_DEAD" }) do W.Fire(e) end
    W.RunTimers()
    eq(#W.did, 0)
    eq(GulliSocial.DeclinesShare("Bob"), false)
end)

test("the hub's Tweaks page gets rows on the window's own saved keys", function()
    Fake({})
    local reg
    GulliToolkit = { Register = function(t) reg = t end }
    local ns = Load()
    GulliToolkit = nil
    local GROUPS = { level = true, quests = true, combat = true, loot = true, people = true, ui = true, requests = true }
    assert(#reg.tweaks >= 14)
    local seen = {}
    for _, o in ipairs(reg.tweaks) do
        assert(GROUPS[o.group], "a group of the page for " .. o.key)
        assert(type(o.label) == "string" and o.icon, "label and icon for " .. o.key)
        assert(not seen[o.key], "one row per key"); seen[o.key] = true
        o.set(true); eq(ns.db[o.key], true, o.key .. " on"); eq(o.get(), true)
        o.set(false); eq(ns.db[o.key], false, o.key .. " off"); eq(o.get(), false)
    end
    assert(seen.noBnet and seen.noJoin and seen.noShared and seen.bgRelease and seen.bgSpirit)
end)

test("friends with a surname are friends in a trade, a shared quest and by their own name", function()
    Fake({ friends = { "Ann Rainy" }, guild = { "Gus Stone-Realm" }, db = { noTrade = true, noShared = true } })
    local ns = Load()
    W.trader = "Ann Rainy"; W.Fire("TRADE_SHOW")
    W.trader = "Gus Stone"; W.Fire("TRADE_SHOW")
    W.sharer = "Ann Rainy"; W.Fire("QUEST_DETAIL")
    eq(#W.did, 0)
    W.trader = "Ann Storm"; W.Fire("TRADE_SHOW") -- the same first name, somebody else
    W.sharer = "Gus Other"; W.Fire("QUEST_DETAIL")
    eq(table.concat(W.did, ","), "notrade,noquest")
    eq(ns.db.log[1].who, "Gus Other")
end)

test("a list entry with the first name alone means anybody with it, a whole name only that one", function()
    Fake({ db = { allow = "Bob, Cid Stone", deny = "" } })
    local ns = Load()
    assert(ns.Known("Bob Rainy") and ns.Known("bob") and ns.Known("Cid Stone-Realm"))
    assert(not ns.Known("Cid Rainy"))
    ns.AddTo("deny", "Bob Rainy")
    eq(ns.db.allow, "Cid Stone"); eq(ns.db.deny, "Bob Rainy")
    ns.AddTo("deny", "Bob Storm")
    eq(ns.db.deny, "Bob Rainy, Bob Storm", "two namesakes stay apart")
end)

test("your own charter never closes", function()
    Fake({ name = "Bullet Rainy", db = { noPetition = true } })
    Load()
    W.petition = "Bullet Rainy"; W.Fire("PETITION_SHOW")
    W.petition, W.myPetition = "Bullet", true; W.Fire("PETITION_SHOW")
    eq(#W.did, 0)
    W.petition, W.myPetition = "Bullet Storm", false; W.Fire("PETITION_SHOW")
    eq(W.did[1], "nopetition")
end)

test("the invite window that goes after accepting does not decline the invite", function()
    Fake({ friends = { "Ann Rainy" }, db = { blockStrangers = true } })
    Load()
    W.popup = { which = "PARTY_INVITE" }
    W.Fire("PARTY_INVITE_REQUEST", "Ann Rainy")
    eq(table.concat(W.did, ","), "accept"); eq(W.popup, nil)
end)

test("a name the game hides is left to the player", function()
    Fake({ joins = { { guid = "g1" } }, db = { blockStrangers = true, noDuels = true, noJoin = true, summon = true } })
    local ns = Load()
    local hidden = "Hidden"
    issecretvalue = function(v) return v == hidden end
    W.Fire("PARTY_INVITE_REQUEST", hidden)
    W.Fire("PARTY_INVITE_REQUEST", nil)
    W.Fire("DUEL_REQUESTED", hidden)
    W.Fire("GROUP_INVITE_CONFIRMATION")
    eq(#W.did, 0)
    C_SummonInfo.GetSummonConfirmSummoner = function() return hidden end
    W.Fire("CONFIRM_SUMMON")
    eq(W.did[1], "summon"); eq(ns.db.log[1].who, nil, "a hidden name is never saved")
end)

test("key words and spam words in Cyrillic work in capitals", function()
    Fake({ db = { words = "Инв", spam = true } })
    local ns = Load()
    assert(ns.IsAsk("ИНВ") and ns.IsAsk("инв"))
    assert(ns.IsSpam("ЗОЛОТО тут", "Bob"))
end)

test("the guild list is asked for at login; the guild invite window goes away too", function()
    Fake({ guild = { "Gus" }, db = { noGuildInvites = true } })
    Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    eq(W.did[1], "roster")
    GuildInviteFrame = W.stub(); GuildInviteFrame:Show()
    W.Fire("GUILD_INVITE_REQUEST", "Bob", "Guild")
    eq(GuildInviteFrame:IsShown(), false)
end)

test("a broken log and count do not stop the module", function()
    Fake({ db = { log = { 1, { what = "duel" }, { t = 5, what = "duel", who = {} }, { t = 5, what = "duel", who = "A" } },
                  stats = { day = 7, duel = "x" } } })
    local ns = Load()
    eq(#ns.db.log, 1); eq(ns.db.stats.duel, nil)
    ns.Count("duel")
    eq(ns.Today(), 1)
end)

W.finish()
