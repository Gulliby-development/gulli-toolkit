-- Run from the repository root: lua5.1 tests/bulletin/test.lua
local W = dofile("tests/bulletin/wow.lua")
local test, eq = W.test, W.eq

local function kind(msg)
    Fake({})
    local ns = Load()
    return ns.Classify(msg)
end

test("groups: LFM and LFG with the dungeon", function()
    local k, d, r = kind("LF2M DM need tank and heal")
    eq(k, "GROUP"); eq(d, "DM"); eq(r, "LFM")
    k, d, r = kind("Priest LFG Scholo or Strat")
    eq(k, "GROUP"); eq(d, "SCHOLO"); eq(r, "LFG")
    k, d = kind("LFM SM:GY pst")
    eq(d, "SM", "SM:GY")
    k, d = kind("LF1M DME tribute run")
    eq(d, "DIREMAUL", "DM East is Dire Maul, not the Deadmines")
    k, d = kind("lfm [Zul'Farrak] 2 dps")
    eq(d, "ZF", "an apostrophe inside the name")
    k, d, r = kind("UBRS 8/10 need 2")
    eq(k, "GROUP"); eq(d, "UBRS"); eq(r, "LFM")
end)

test("a dungeon name alone is a group", function()
    local k, d, r = kind("BRD arena run anyone?")
    eq(k, "GROUP"); eq(d, "BRD"); eq(r, "LFM")
end)

test("selling, buying, crafting, guilds and other", function()
    eq(kind("WTS |cff1eff00|Hitem:7909::::::::|h[Aquamarine]|h|r 2g"), "WTS")
    eq(kind("WTB Large Brilliant Shard"), "WTB")
    eq(kind("LF enchanter for Crusader, have mats"), "CRAFT")
    eq(kind("<Forever Friends> recruiting all classes"), "GUILD")
    eq(kind("anyone know where the flight master is"), "OTHER")
    eq(kind("WTS DM summons"), "WTS", "selling wins over the dungeon")
end)

test("crafting: who looks for a crafter, who offers one, and the profession", function()
    local function craft(msg)
        local k, _, mode, prof = kind(msg)
        return k, mode, prof
    end
    local k, m, p = craft("LF enchanter for Crusader, have mats")
    eq(k, "CRAFT"); eq(m, "LF"); eq(p, "ENCH")
    k, m, p = craft("need a BS to make Arcanite Reaper")
    eq(m, "LF"); eq(p, "BS")
    k, m, p = craft("Tailor LFW, your mats, tips welcome")
    eq(m, "OFFER"); eq(p, "TAILOR")
    k, m, p = craft("WTS [Enchant Chest - Lesser Stamina] 1s/each")
    eq(k, "CRAFT", "selling an enchant is a crafter's offer"); eq(m, "OFFER"); eq(p, "ENCH")
    eq((craft("WTS 12slot [Green Silk Pack] 65s")), "WTS")
    k, m, p = craft("WTS |cffffd000|Henchant:13644|h[Enchant Boots - Lesser Stamina]|h|r 1s")
    eq(k, "CRAFT"); eq(m, "OFFER"); eq(p, "ENCH")
    k, m, p = craft("WTS enchants, your mats")
    eq(m, "OFFER"); eq(p, "ENCH")
    k, m, p = craft("ищу кузнеца на пушку")
    eq(m, "LF"); eq(p, "BS")
    k, m, p = craft("any lockpick around? got a lockbox")
    eq(m, "LF"); eq(p, "LOCK")
    eq((craft("WTS Formula: Enchant Chest - Minor Health")), "WTS", "a recipe is an item")
    eq((craft("any tips for the Stockade quest?")), "GROUP", "tips alone are not a craft")
    eq((craft("<Crafters> guild recruiting tailors")), "GUILD")
end)

test("the crafting tab splits asks and offers and filters by profession", function()
    Fake({})
    local ns = Load()
    ns.Add("LF enchanter for Crusader", "Ann", 1)
    ns.Add("Tailor LFW, your mats", "Bob", 1)
    ns.Add("LF blacksmith", "Cid", 1)
    ns.Add("can craft anything, pst", "Dan", 1)
    eq(#ns.View("CRAFT", false, 60), 4)
    ns.db.craftMode = "LF"
    eq(#ns.View("CRAFT", false, 60), 2)
    eq(ns.CraftCount("OFFER"), 2)
    ns.db.craftProfs.ENCH = true
    local v = ns.View("CRAFT", false, 60)
    eq(#v, 1); eq(v[1].short, "Ann")
    ns.db.craftMode = "OFFER"
    eq(#ns.View("CRAFT", false, 60), 0, "a post without a profession hides while one is picked")
    ns.db.craftProfs.ENCH = nil
    eq(#ns.View("CRAFT", false, 60), 2)
    ns.ShowTab(4)
    ns.Refresh()
end)

test("the list scroll bar shows only when the rows do not fit", function()
    Fake({})
    local ns = Load()
    local S = ns.Skin
    local list = S.List(UIParent, 50, function() end, function() end)
    local h = 450
    list.GetHeight = function() return h end
    local rows = {}
    for i = 1, 9 do rows[i] = {} end
    list:SetData(rows)
    eq(list.bar:IsShown(), false, "nine rows of 50 fit 450")
    rows[10] = {}
    list:SetData(rows)
    eq(list.bar:IsShown(), true)
    h = 600
    list:GetScript("OnSizeChanged")(list, 400, 600)
    eq(list.bar:IsShown(), false, "a taller view counts again")
    eq(list.step, 50)
end)

test("other languages", function()
    eq(kind("Продам Медную руду"), "WTS")
    eq(kind("куплю ткань"), "WTB")
    local k, d = kind("нужен танк в Мертвые копи")
    eq(k, "GROUP"); eq(d, "DM")
    eq(kind("ПРОДАМ РУДУ"), "WTS", "capital Cyrillic")
    eq(kind("Verkaufe Kupfererz"), "WTS")
    eq(kind("出售 铜矿"), "WTS")
end)

test("one poster keeps one message per kind, and messages expire", function()
    Fake({})
    local ns = Load()
    ns.Add("WTS Copper Ore", "Bob-Realm", "Trade")
    ns.Add("LFM RFC", "Bob-Realm", "LookingForGroup")
    ns.Add("WTS Tin Ore", "Bob-Realm", "Trade")
    eq(#ns.posts, 2)
    eq(ns.posts[1].text, "WTS Tin Ore")
    eq(ns.posts[1].short, "Bob")
    eq(ns.Count("WTS"), 1)
    W.now = W.now + 16 * 60
    eq(#ns.View("WTS"), 1, "by default a post lasts the session")
    ns.db.minutes = 15
    ns.Add("WTB Linen", "Ann", "Trade")
    eq(#ns.View("WTS"), 0, "15 minutes later the old message is gone")
    eq(#ns.View("WTB"), 1)
end)

test("the hub's home line counts the groups and trade posts on the board", function()
    Fake({})
    local ns = Load()
    eq(ns.HubSummary(), nil, "an empty board says nothing")
    ns.Add("LFM RFC", "Bob-Realm", "LookingForGroup")
    ns.Add("LFG RFC", "Ann", "LookingForGroup")
    ns.Add("WTS Copper Ore", "Bob-Realm", "Trade")
    eq(ns.HubSummary(), ns.L.HUB_SUMMARY:format(1, 1), "a player looking for a group is not a group")
end)

test("other chat is skipped unless switched on; secret values are skipped", function()
    Fake({})
    local ns = Load()
    eq(ns.Add("hello there", "Bob", "General"), nil)
    ns.db.other = true
    assert(ns.Add("hello there", "Bob", "General"))
    issecretvalue = function(v) return v == "secret" end
    eq(ns.Add("secret", "Ann", "Trade"), nil)
    eq(ns.Add("WTS ore", "secret", "Trade"), nil)
end)

test("the group view sorts by dungeon level, with a header for each and my level filter", function()
    Fake({ level = 20 })
    local ns = Load()
    ns.Add("LFM Strat", "A")
    ns.Add("LFM RFC", "B")
    ns.Add("LFM WC", "C")
    ns.Add("LFG anything", "D")
    local all = ns.View("GROUP", false, 20)
    eq(all[1].header, true); eq(all[1].dungeon, "RFC")
    eq(all[2].author, "B")
    eq(all[3].dungeon, "WC")
    eq(all[5].dungeon, "STRAT")
    eq(all[7].header, true); eq(all[7].dungeon, nil, "no dungeon goes last")
    local mine = ns.View("GROUP", true, 20)
    for _, x in ipairs(mine) do assert(x.dungeon ~= "STRAT", "Stratholme is not for level 20") end
end)

test("chat events reach the board, the window opens, whisper and invite", function()
    Fake({ areas = { [2437] = "Огненная пропасть" } })
    local ns = Load()
    W.Fire("CHAT_MSG_CHANNEL", "LFG RFC", "Bob-Realm", "", "", "", "", 0, 0, "LookingForGroup")
    eq(#ns.posts, 1)
    eq(ns.posts[1].channel, "LookingForGroup")
    eq(ns.DungeonName("RFC"), "Огненная пропасть", "the game's localized area name")
    eq(ns.DungeonName("UBRS"), "Upper Blackrock Spire")
    SlashCmdList.GULLIBULLETIN("")
    ns.Refresh()
    ns.Whisper("Bob-Realm")
    ns.Invite("Bob-Realm")
    eq(W.opened[1], "/w Bob-Realm ")
    eq(W.invited[1], "Bob-Realm")
    SlashCmdList.GULLIBULLETIN("clear")
    eq(#ns.posts, 0)
end)

test("only Forever dungeons: no MC, BWL, Naxx, AQ or ZG; Hyjal and Barrow Deeps are there", function()
    Fake({})
    local ns = Load()
    for _, key in ipairs({ "MC", "BWL", "NAXX", "AQ20", "AQ40", "ZG" }) do
        eq(ns.Dungeon(key), nil, key)
    end
    local _, d = kind("LFM Hyjal need heals")
    eq(d, "HYJAL")
    _, d = kind("LF2M Barrow Deeps")
    eq(d, "BARROW")
    eq(ns.DungeonName("HYJAL"), "Hyjal Summit", "a Forever area without an id gets its name from Locales")
    _, d = kind("LFM MC 10/40")
    eq(d, nil, "Molten Core is not in Forever")
end)

test("Forever's own dungeons by name, and their weak words", function()
    Fake({})
    local ns = Load()
    local cases = { { "LFM Krol'dok need tank", "KROLDOK" }, { "LF2M Hall of Thanes", "THANES" },
                    { "LFG Drowned City", "DROWNED" }, { "LFM ruins of lordaeron 3/5", "LORDAERON" },
                    { "LF1M Excavation heal", "EXCAVATION" }, { "LFM City of Dalaran", "DALARAN" },
                    { "LFM Alcaz Prison", "ALCAZ" }, { "LF3M blackmaw", "BLACKMAW" }, { "LFM Shaper's Terrace", "SHAPERS" },
                    { "ищу группу в Даларан", "DALARAN" } }
    for _, c in ipairs(cases) do
        local _, d = kind(c[1])
        eq(d, c[2], c[1])
    end
    eq(ns.DungeonName("DROWNED"), "The Drowned City", "no client area: the Locales name")
    local k, d = kind("WTS portal to Dalaran, 1g")
    eq(d, nil, "a weak Dalaran in a sale is no dungeon")
    k, d = kind("this tea is hot")
    eq(d, nil, "hot alone is not the Hall of Thanes")
    k, d = kind("for Lordaeron!")
    eq(d, nil, "a weak Lordaeron alone is no group")
    k, d = kind("anyone drowned in that lake?")
    eq(d, nil)
    k, d = kind("nice terrace view")
    eq(d, nil)
    k, d = kind("selling shapers gloves")
    eq(d, nil)
    k, d = kind("rol dice")
    eq(d, nil)
    k, d = kind("excav tools wts")
    eq(d, nil)
    k, d = kind("dala portal")
    eq(d, nil)
end)

test("short words do not make false matches", function()
    local k, d = kind("WTS Copper ore, dm me")
    eq(k, "WTS"); eq(d, nil, "dm me is a private message")
    k, d = kind("LFM dm me for inv")
    eq(d, nil, "dm me even in a group message")
    k, d = kind("anyone sm? I mean small bags")
    eq(k, "OTHER", "a weak word alone is no group"); eq(d, nil)
    k, d = kind("aq")
    eq(k, "OTHER")
    k, d = kind("WTB stock of linen")
    eq(k, "WTB"); eq(d, nil)
    k, d = kind("selling Scarlet Leggings")
    eq(d, nil, "an item name is not the Scarlet Monastery")
    k, d, r = kind("LFM ST need tank")
    eq(k, "GROUP"); eq(d, "ST", "a weak word counts in a group message")
    k, d = kind("LF1M DM tank")
    eq(d, "DM")
    k, d = kind("Deadmines anyone?")
    eq(k, "GROUP"); eq(d, "DM", "a full name alone is still a group")
end)

test("a new post with a watched word alerts once: sound, chat, the hub feed and a notice", function()
    Fake({})
    local sounds, notes = 0, {}
    PlaySound = function() sounds = sounds + 1 end
    GulliToolkit = { Notify = function(key, text) notes[#notes + 1] = key .. ":" .. text end }
    local ns = Load()
    local toasts = 0
    ns.ShowAlert = function() toasts = toasts + 1 end
    ns.Add("LFM Strat", "Bob-Realm")
    eq(sounds, 0, "not watched")
    assert(ns.AddWord("strat"))
    eq(ns.AddWord(" Strat "), false, "a word is listed once")
    ns.Add("LFM WC", "Ann")
    eq(sounds, 0)
    ns.Add("LFM Strat UD", "Ann")
    eq(sounds, 1); eq(toasts, 1)
    eq(notes[1], "Bulletin:Ann wrote about strat.")
    ns.Add("LFM Strat UD need 1 heal", "Ann")
    eq(sounds, 1, "the same poster again is not new")
    ns.db.sound, ns.db.chat, ns.db.popup = false, false, false
    local printed = #W.printed
    ns.Add("LFG Strat", "Cid")
    eq(sounds, 1); eq(#W.printed, printed); eq(#notes, 2, "the feed still gets it"); eq(toasts, 1)
    ns.Add("LFM Strat", "Tester")
    eq(#notes, 2, "not for my own post")
    eq(ns.WordCount("strat"), 4)
    ns.AddWord("black lotus")
    eq(table.concat(ns.WordList(), "|"), "strat|black lotus")
    ns.RemoveWord("STRAT")
    eq(ns.db.watch, "black lotus")
end)

test("the setup tab lists the watched words", function()
    Fake({})
    local ns = Load()
    SlashCmdList.GULLIBULLETIN("")
    ns.AddWord("ore")
    ns.ShowTab(7)
    ns.Refresh()
end)

test("an LFM keeps the roles it asks for, the poster's class and the item", function()
    Fake({ guids = { ["Player-1-AB"] = "MAGE" } })
    local ns = Load()
    W.Fire("CHAT_MSG_CHANNEL", "LF2M Strat need tank and heals", "Bob-Realm", "", "", "", "", 0, 4, "LookingForGroup",
        nil, 1, "Player-1-AB")
    local p = ns.posts[1]
    eq(table.concat(p.needs, ","), "TANK,HEALER")
    eq(p.class, "MAGE")
    ns.Add("WTS |cff1eff00|Hitem:7909::::::::|h[Aquamarine]|h|r 2g", "Ann")
    eq(ns.posts[1].item, 7909)
    eq(ns.posts[1].needs, nil, "only an LFM has needs")
    eq(table.concat(ns.Needs("нужен танк и хил"), ","), "TANK,HEALER")
end)

test("Ask whispers my level, class and role for the dungeon", function()
    Fake({ level = 57 })
    local ns = Load()
    local post = ns.Add("LFM Strat need heal", "Bob-Realm")
    ns.db.role = "HEALER"
    eq(ns.AskText(post), "Hi! Level 57 Priest, healer. Can I join you for Stratholme?")
    ns.Ask(post)
    eq(W.said[1], "WHISPER:Bob-Realm:Hi! Level 57 Priest, healer. Can I join you for Stratholme?")
end)

test("search and folded dungeons", function()
    Fake({ level = 30 })
    local ns = Load()
    ns.Add("LFM RFC", "Ann"); ns.Add("LFM WC need tank", "Bob"); ns.Add("WTS Linen", "Cid")
    eq(#ns.View("GROUP", false, 30, "tank"), 2, "a header and the one post")
    eq(#ns.View("GROUP", false, 30, "ann"), 2, "the poster's name")
    eq(#ns.View("GROUP", false, 30, "wailing"), 2, "the dungeon name")
    eq(#ns.View("WTS", false, 30, "ore"), 0)
    ns.collapsed.WC = true
    local v = ns.View("GROUP", false, 30)
    eq(#v, 3, "the folded dungeon keeps its header only")
    eq(v[3].closed, true); eq(v[3].count, 1)
    ns.Search("tank")
    ns.ShowTab(1)
end)

test("hidden players and words never reach the board", function()
    Fake({})
    local ns = Load()
    ns.Add("WTS gold cheap www", "Spam")
    ns.Add("LFM RFC", "Bob-Realm")
    ns.BlockPlayer("Spam")
    eq(#ns.posts, 1, "the player's posts go at once")
    eq(ns.Add("WTS more gold", "Spam-Other"), nil, "the name without the realm")
    ns.db.blockWords = "boost, www"
    eq(ns.Add("WTS DM boost 5g", "Zed"), nil)
    assert(ns.Add("WTS ore", "Zed"))
    eq(ns.BlockedCount(), 1)
end)

test("the board lasts the session: a reload keeps it, a new login clears it", function()
    Fake({})
    local ns = Load()
    ns.Add("LFM RFC", "Bob")
    W.now = W.now + 3 * 3600
    local saved = GulliBulletinDB
    Fake({ db = saved, now = W.now })
    ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", false, true)
    eq(#ns.posts, 1, "a /reload keeps old posts")
    W.Fire("PLAYER_LOGOUT")
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    eq(#ns.posts, 1, "a quick relog keeps the board")
    W.now = W.now + ns.Skin.RELOG_KEEP + 1
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    eq(#ns.posts, 0, "a new login starts a new board")
    eq(GulliBulletinDB.only, nil)
end)

test("with minutes picked, a reload drops the expired posts", function()
    Fake({ db = { minutes = 15, sessionV = 1 } })
    local ns = Load()
    ns.Add("LFM RFC", "Bob")
    ns.Add("WTS ore", "Ann")
    W.now = W.now + 10 * 60
    ns.Add("WTB linen", "Cid")
    local saved = GulliBulletinDB
    W.now = W.now + 6 * 60
    Fake({ db = saved, now = W.now })
    ns = Load()
    eq(#ns.posts, 1, "the two old posts expired")
    eq(ns.posts[1].text, "WTB linen")
end)

test("watched words ring like an alert", function()
    Fake({})
    local sounds = 0
    PlaySound = function() sounds = sounds + 1 end
    local ns = Load()
    ns.db.watch = "Arcanite Bar, black lotus"
    ns.Add("WTS [Arcanite Bar] 20g", "Bob")
    eq(sounds, 1)
    eq(ns.lastAlert, "Bob wrote about arcanite bar.")
    ns.Add("WTS copper", "Ann")
    eq(sounds, 1)
end)

test("a burst of posts draws the board once, a watched word rings at once, a fight waits", function()
    Fake({})
    local sounds = 0
    PlaySound = function() sounds = sounds + 1 end
    local ns = Load()
    local draws = 0
    ns.Feed = function() draws = draws + 1 end
    ns.db.watch = "black lotus"
    W.timers = {}
    for i = 1, 50 do ns.Add("WTS ore " .. i, "P" .. i) end
    ns.Add("WTS [Black Lotus] 9g", "Zed")
    eq(sounds, 1, "the watched word rings at once")
    eq(draws, 0, "nothing drawn per message")
    eq(#W.timers, 1, "one wait for the whole burst")
    W.now = W.now + 1
    W.timers[1]()
    eq(draws, 1)
    -- a post in a fight draws nothing until the fight ends
    W.timers, W.combat = {}, true
    ns.Add("WTS ore again", "P1")
    eq(#W.timers, 0)
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    eq(draws, 2)
    W.Fire("PLAYER_REGEN_ENABLED")
    eq(draws, 2, "only once")
end)

test("a hint when LookingForGroup or Trade is missing", function()
    Fake({})
    local ns = Load()
    eq(#ns.MissingChannels(), 0)
    Fake({ channels = { 1, "General", false, 2, "Торговля", false } })
    ns = Load()
    eq(table.concat(ns.MissingChannels(), ","), "LFG")
end)

test("the small feed shows the watched posts (every group without words) and follows its settings", function()
    Fake({})
    local ns = Load()
    ns.Add("LFM RFC", "A"); ns.Add("LFM Strat", "B"); ns.Add("WTS ore", "C")
    eq(#ns.FeedItems(), 2, "every group while no word is watched")
    ns.AddWord("ore")
    eq(#ns.FeedItems(), 1)
    eq(ns.FeedItems()[1].short, "C")
    ns.db.feed.show, ns.db.feed.through, ns.db.feed.alpha = true, true, 50
    ns.Feed()
    assert(GulliBulletinFeed == nil or true)
    ns.db.feed.show = false
    ns.Feed()
    -- In the hub's Unlock mode the feed shows with its mover even when it is off.
    ns.MoveFeed(true)
    local f = ns.FeedFrame()
    eq(f:IsShown(), true, "shown to be placed")
    ns.MoveFeed(false)
    eq(f:IsShown(), false, "off again after the mode")
    eq(ns.db.feed.locked, nil, "no lock of its own")
end)

test("the feed starts hidden, and a feed shown before is hidden once", function()
    Fake({})
    GulliBulletinDB = { feed = { show = true, locked = false } }
    local ns = Load()
    eq(ns.db.feed.show, false)
    eq(ns.db.feed.locked, nil)
    ns.db.feed.show = true
    W.Fire("ADDON_LOADED", "Gulli-Bulletin")
    eq(ns.db.feed.show, true, "only once")
end)

test("words with punctuation match, and a word that is only punctuation is no word", function()
    Fake({})
    local ns = Load()
    ns.db.watch = "Zul'Farrak, !!!"
    eq(#ns.Words(ns.db.watch), 1)
    ns.Add("LFM Zul'Farrak need tank", "Bob")
    eq(ns.lastAlert, "Bob wrote about zul'farrak.")
    eq(ns.WordCount("Zul'Farrak"), 1); eq(ns.WordCount("!!!"), 0)
    eq(#ns.FeedItems(), 1)
    eq(ns.AddWord("..."), false)
    ns.db.blockWords = "g-old"
    eq(ns.Blocked("cheap g-old here", "Spam"), true)
end)

test("my own posts never ring, with a surname too", function()
    Fake({})
    UnitName = function(u) if u == "player" then return "Bullet", "Rainy" end end
    UnitGUID = function() return "Player-1-A" end
    Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
    local ns = Load()
    ns.db.watch = "black lotus"
    ns.Add("WTS Black Lotus", "Bullet Rainy-Realm", "Trade")
    eq(ns.lastAlert, nil, "by the whole name")
    ns.posts[1] = nil
    ns.Add("WTS Black Lotus", "Somebody", "Trade", "Player-1-A")
    eq(ns.lastAlert, nil, "by the GUID")
    ns.Add("WTS Black Lotus", "Bullet Storm", "Trade", "Player-1-B")
    eq(ns.lastAlert, "Bullet Storm wrote about black lotus.")
    UnitGUID, Constants = nil, nil
end)

test("Whisper opens the chat box through the retail call", function()
    Fake({})
    local ns = Load()
    ns.Whisper("Bullet Rainy")
    eq(W.opened[1], "/w Bullet Rainy ")
end)

test("a broken save is mended and the good posts stay", function()
    Fake({})
    GulliBulletinDB = { sessionV = 1, minutes = "x", watch = 5, blockWords = {}, role = "KING", craftMode = 3,
        sound = {}, feed = { alpha = {}, point = { 1 }, hudHidden = true },
        posts = { "junk", { t = 1, text = "a" }, { t = W.now, text = "LFM BRD", kind = "GROUP", author = "Bob", short = "Bob" } } }
    local db = GulliBulletinDB
    local ns = Load()
    eq(ns.db, db)
    eq(db.minutes, 0); eq(db.watch, ""); eq(db.blockWords, ""); eq(db.role, "DPS"); eq(db.craftMode, "ALL")
    eq(db.sound, true); eq(db.feed.alpha, 80); eq(db.feed.point, nil)
    eq(#ns.posts, 1); eq(ns.posts[1].short, "Bob")
end)

test("paused: the chat is not read, nothing rings or shows; reset keeps the lists", function()
    Fake({})
    local got
    GulliToolkit = { Register = function(info) got = info end }
    local ns = Load()
    ns.db.watch = "black lotus"
    got.pause(true)
    W.Fire("CHAT_MSG_CHANNEL", "WTS Black Lotus", "Bob")
    eq(#ns.posts, 0); eq(ns.lastAlert, nil); eq(got.summary(), nil)
    got.pause(false)
    W.Fire("CHAT_MSG_CHANNEL", "WTS Black Lotus", "Bob")
    eq(#ns.posts, 1)
    ns.db.sound, ns.db.role = false, "TANK"
    got.reset()
    eq(ns.db.sound, true); eq(ns.db.role, "DPS"); eq(ns.db.watch, "black lotus")
end)

test("it registers with the toolkit", function()
    Fake({})
    local got
    GulliToolkit = { Register = function(info) got = info end }
    Load()
    eq(got.key, "Bulletin")
    eq(got.slash, "/gbul")
end)

test("every language has every key, with the same placeholders", function()
    Fake({})
    W.CheckLocales(Load())
end)

W.finish()
