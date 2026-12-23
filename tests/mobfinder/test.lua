-- Run from the repository root: lua5.1 tests/mobfinder/test.lua
local W = dofile("tests/mobfinder/wow.lua")
local failed, count = 0, 0

local function test(name, fn)
    count = count + 1
    local ok, err = pcall(fn)
    if ok then
        io.write("ok   ", name, "\n")
    else
        failed = failed + 1
        io.write("FAIL ", name, "\n     ", tostring(err), "\n")
    end
end

local function eq(a, b, what)
    if a ~= b then error((what or "value") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

local function names(found)
    local t = {}
    for _, h in ipairs(found) do t[#t + 1] = h.name end
    return table.concat(t, ",")
end

test("the list: one name per line, trimmed, no blanks or repeats", function()
    Fake {}
    local ns = Load()
    local list = ns.ParseNames("  Mor'Ladim \n\n\r\nmor'ladim\r\nOld Murk-Eye\n")
    eq(table.concat(list, "|"), "Mor'Ladim|Old Murk-Eye")
    eq(#ns.ParseNames(""), 0, "empty text")
end)

test("a name matches by any part, in any case, also in Cyrillic", function()
    Fake {}
    local ns = Load()
    eq(ns.Match("Mor'Ladim", { "ladim" }), "ladim")
    eq(ns.Match("Old Murk-Eye", { "Bob", "OLD MURK" }), "OLD MURK")
    eq(ns.Match("Кабан-Хряк", { "кабан" }), "кабан", "Cyrillic upper and lower")
    eq(ns.Match("Ёжик", { "ёж" }), "ёж", "Ё")
    eq(ns.Match("Defias Thug", { "Murloc" }), nil, "no match")
end)

test("scan finds the living mobs on the list, skips the dead and secret names", function()
    Fake { plates = {
        { name = "Defias Thug", guid = "1" },
        { name = "Mor'Ladim", guid = "2" },
        { name = "Mor'Ladim", guid = "3", dead = true },
        { secret = true, guid = "4" },
    } }
    local ns = Load()
    eq(names(ns.Scan({ "mor'ladim" })), "Mor'Ladim")
    eq(#ns.Scan({}), 0, "empty list")
end)

test("in a dungeon, where names are secret, a rare or a mob added by click is found by its npc id", function()
    local G = "Creature-0-1-2-3-%d-0000"
    Fake { plates = {
        { secret = true, guid = G:format(10558) },
        { secret = true, guid = G:format(10506) },
        { secret = true, guid = G:format(999) },
    } }
    local ns = Load()
    ns.db.ids[10558] = "Hearthsinger Forresten"
    local hits = ns.Scan({})
    eq(#hits, 1, "the rare by its npc id")
    eq(hits[1].name, "Hearthsinger Forresten", "shown by the kept name")
    -- A mob the player added by Alt+click outside keeps its npc id.
    ns.AddName("Kirtonos the Herald", G:format(10506))
    eq(#ns.Scan(ns.db.names), 2, "the added mob too")
    -- A whole name seen with a readable GUID learns its npc id.
    Fake { plates = { { name = "Ras Frostwhisper", guid = G:format(10508) } } }
    ns = Load()
    ns.AddName("Ras Frostwhisper")
    eq(#ns.Scan(ns.db.names), 1)
    eq(ns.db.mobs["ras frostwhisper"].npc, 10508, "npc learned")
    W.plates[1] = { secret = true, guid = G:format(10508) }
    eq(#ns.Scan(ns.db.names), 1, "found again with a secret name")
end)

test("a mob alerts once when it appears, and again after it was gone", function()
    Fake { db = { names = { "Mor'Ladim" }, enabled = true, sound = "READY_CHECK" } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    eq(#W.sounds, 0, "nothing in sight")
    W.plates = { { name = "Mor'Ladim", guid = "2" } }
    W.Ticker().fn()
    eq(#W.sounds, 1, "first sight")
    eq(W.sounds[1].id, 8960, "the chosen sound")
    eq(W.sounds[1].channel, "Master", "plays even with effects muted")
    eq(#W.banners, 0, "no screen warning any more")
    W.Ticker().fn()
    eq(#W.sounds, 1, "still in sight: no repeat")
    W.plates = {}
    W.Ticker().fn()
    W.plates = { { name = "Mor'Ladim", guid = "2" } }
    W.Ticker().fn()
    eq(#W.sounds, 1, "back within the cooldown: quiet")
    W.plates = {}
    W.Ticker().fn()
    W.now = W.now + 61
    W.plates = { { name = "Mor'Ladim", guid = "2" } }
    W.Ticker().fn()
    eq(#W.sounds, 2, "seen again after it was gone and the cooldown passed")
    eq(ns.lastFound.names[1], "Mor'Ladim")
end)

test("settings of older versions are dropped and no longer change the search", function()
    Fake { resting = true, combat = false,
           db = { names = { "Bob" }, enabled = true, again = true, banner = true, interval = 30, cooldown = 0,
                  quietRest = true, card = false, mark = true, sources = false, vignettes = false,
                  skipTapped = false, share = false },
           plates = { { name = "Bob", guid = "G" } } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    for _, k in ipairs({ "again", "banner", "interval", "cooldown", "quietRest", "card", "mark", "sources",
                         "vignettes", "skipTapped", "share" }) do
        eq(GulliMobFinderDB[k], nil, k .. " is gone")
    end
    eq(W.Ticker().seconds, 2, "a look every 2 seconds")
    eq(#W.sounds, 1, "the sound plays in a town too")
    W.Ticker().fn()
    W.Ticker().fn()
    eq(#W.sounds, 1, "a mob that stays in sight alerts once")
    eq(W.marks.nameplate1, nil, "no skull")
    assert(W.named.GulliMobFinderCard:IsShown(), "the card always shows")
    eq(ns.db.enabled, true)
end)

test("a new player starts with the search on", function()
    Fake {}
    local ns = Load()
    Fire("PLAYER_LOGIN")
    eq(ns.db.enabled, true)
    eq(ns.db.flash, true)
    eq(ns.db.repeatSound, false)
end)

test("a paused module looks for nothing, hears no shared finds, and starts again at once", function()
    local got
    Fake { toolkit = { Register = function(m) got = m end },
           db = { names = { "Bob" }, enabled = true }, plates = { { name = "Bob", guid = "G" } } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    eq(#W.sounds, 1)
    assert(got.pause, "the hub gets pause")
    got.pause(true)
    eq(W.Ticker(), nil, "the timer stopped")
    assert(not W.named.GulliMobFinderCard:IsShown(), "the card is hidden")
    W.plates = { { name = "Bob", guid = "H" } }
    Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    Fire("PLAYER_TARGET_CHANGED")
    eq(#W.sounds, 1, "no alert while paused")
    eq(ns.Receive("GulliMF", "F1\tAnn\t1431\t0.5\t0.25", "Ann-Realm"), nil, "no shared finds")
    eq(got.summary(), nil)
    got.pause(false)
    eq(W.Ticker().seconds, 2, "running again")
    eq(#W.sounds, 2, "the mob in sight alerts")
end)

test("a new plate between polls alerts at once", function()
    Fake { db = { names = { "Bob" }, enabled = true } }
    Load()
    Fire("PLAYER_LOGIN")
    W.plates = { { name = "Bob" } }
    Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    eq(#W.sounds, 1)
end)

test("the switch starts and stops the timer, and turns on enemy plates", function()
    Fake { db = { names = { "Bob" }, enabled = false } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    eq(W.Ticker(), nil, "a saved off stays off")
    ns.SetEnabled(true)
    eq(W.Ticker().seconds, 2)
    eq(W.cvars.nameplateShowEnemies, "1", "enemy plates on")
    ns.SetEnabled(false)
    eq(W.Ticker(), nil, "stopped")
    eq(GulliMobFinderDB.enabled, false, "saved")
end)

test("slash commands add names, the target, and switch the search", function()
    Fake { target = { name = "Hogger" } }
    local ns = Load()
    SlashCmdList.GULLIMOBFINDER("add Bob")
    SlashCmdList.GULLIMOBFINDER("add bob")
    SlashCmdList.GULLIMOBFINDER("target")
    eq(table.concat(GulliMobFinderDB.names, ","), "Bob,Hogger")
    SlashCmdList.GULLIMOBFINDER("target")
    eq(#GulliMobFinderDB.names, 2, "the target is added once")
    eq(ns.Info("Hogger").exact, true, "a mob from the target is looked for by its whole name")
    eq(ns.Info("Bob").exact, nil, "a typed name matches as a part")
    SlashCmdList.GULLIMOBFINDER("on")
    eq(GulliMobFinderDB.enabled, true)
    SlashCmdList.GULLIMOBFINDER("clear")
    eq(#GulliMobFinderDB.names, 0)
    W.target = { name = "Gulliby", player = true }
    eq(ns.AddTarget(), nil, "players are not added")
end)

test("players' pets, tagged mobs and switched-off entries do not alert; exact needs the whole name", function()
    Fake { plates = {
        { name = "Bob", guid = "1", pet = true },
        { name = "Bob", guid = "2", tapped = true },
        { name = "Bobby", guid = "3" },
    } }
    local ns = Load()
    eq(names(ns.Scan({ "Bob" })), "Bobby", "pet and tagged skipped")
    ns.Info("Bob").exact = true
    eq(#ns.Scan({ "Bob" }), 0, "exact: Bobby is not Bob")
    ns.Info("Bob").exact = nil
    ns.Info("Bob").off = true
    eq(#ns.Scan({ "Bob" }), 0, "off")
end)

test("a rare from the zone list is found by its npc id, in any client language", function()
    Fake { locale = "ruRU", plates = { { name = "Мор'Ладим", guid = "Creature-0-1-2-3-522-0000ABCD" } } }
    local ns = Load()
    ns.RARES = { [10] = { { 522, "Mor'Ladim", 35, 35, 1 } }, [12] = { { 99, "Hogger", 11, 11, 1 } } }
    eq(#ns.ZoneRares(), 1, "only the zone the player is in")
    eq(ns.AddZoneRares(), 1)
    eq(ns.AddZoneRares(), 0, "added once")
    local found = ns.Scan({})
    eq(names(found), "Мор'Ладим")
    eq(found[1].entry, "Mor'Ladim")
    eq(ns.NpcID("Player-1-0000"), nil, "not a creature")
end)

test("rares another module gives go on the list once; one taken off stays off", function()
    Fake { plates = { { name = "Skul", guid = "Creature-0-1-2-3-10393-0000ABCD" } } }
    local ns = Load()
    eq(GulliMobFinder.api, 1)
    eq(GulliMobFinder.AddRares({ { 10393, "Skul" }, { 10558, "Hearthsinger Forresten" } }, "Stratholme"), 2)
    eq(ns.db.ids[10393], "Skul")
    eq(names(ns.Scan({})), "Skul", "found by its npc id")
    eq(GulliMobFinder.AddRares({ { 10393, "Skul" } }), 0, "given once")
    ns.db.ids[10393] = nil -- the player took it off the list
    eq(GulliMobFinder.AddRares({ { 10393, "Skul" } }), 0, "it stays off")
    eq(ns.db.ids[10393], nil)
    eq(GulliMobFinder.AddRares({ { "x" }, "junk", { 5, W.SECRET_VALUE } }), 0, "odd entries and secret names are skipped")
    eq(GulliMobFinder.AddRares(nil), 0)
    SlashCmdList.GULLIMOBFINDER("clear")
    eq(GulliMobFinder.AddRares({ { 10393, "Skul" } }), 1, "after clearing the list it may come again")
end)

test("the generated data has rares with an id, a name and levels", function()
    Fake {}
    local ns = Load()
    local n = 0
    for area, list in pairs(ns.RARES) do
        assert(type(area) == "number")
        for _, r in ipairs(list) do
            assert(type(r[1]) == "number" and type(r[2]) == "string" and r[3] <= r[4], "bad rare in " .. area)
            n = n + 1
        end
    end
    assert(n > 100, "too few rares: " .. n)
end)

test("the minimap rare markers always count", function()
    Fake { vignettes = { { name = "Mor'Ladim", objectGUID = "Creature-0-1-2-3-522-01" } } }
    local ns = Load()
    eq(names(ns.Scan({ "Mor" })), "Mor'Ladim")
end)

test("a find goes into the history and the mob row, and is shared with the group", function()
    Fake { group = true, db = { names = { "Bob" }, enabled = true },
           plates = { { name = "Bob", guid = "G" } } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    local h = ns.db.history[1]
    eq(h.name, "Bob")
    eq(h.zone, "Duskwood")
    eq(h.x, 0.405)
    eq(ns.Info("Bob").count, 1)
    eq(W.addon[1][1], "GulliMF")
    eq(W.addon[1][2], "F1\tBob\t1431\t0.4050\t0.6025")
    eq(W.addon[1][3], "PARTY")
    eq(ns.Pin(h), true)
    eq(W.pins[1].map, 1431)
end)

test("a find shared by another player lands in the history; our own message does not", function()
    Fake {}
    local ns = Load()
    eq(ns.Receive("GulliMF", "F1\tBob\t1431\t0.5\t0.25", "Ann-Realm"), "Bob")
    eq(ns.db.history[1].who, "Ann")
    eq(ns.db.history[1].zone, "Duskwood")
    eq(ns.Receive("GulliMF", "X9\tsomething", "Ann"), nil, "unknown type")
    eq(ns.Receive("Other", "F1\tBob\t1\t0\t0", "Ann"), nil, "other prefix")
    eq(#ns.db.history, 1)
end)

test("Tell group writes the name, the zone and the coordinates, and needs a group", function()
    Fake {}
    local ns = Load()
    eq(ns.TellText("Bob"), "Bob in Duskwood at 40.5, 60.3")
    eq(ns.TellGroup("Bob"), false, "no group")
    W.group = true
    eq(ns.TellGroup("Bob"), "sent")
    eq(W.said[1][2], "PARTY")
    -- WoW Forever refuses addon chat in a fight in a dungeon (ADDON_ACTION_BLOCKED in Stratholme):
    -- the line then waits in the chat box for the player's Enter.
    local box
    C_ChatInfo.InChatMessagingLockdown = function() return true end
    ChatFrame_OpenChat = function(t) box = t end
    eq(ns.TellGroup("Bob"), "box")
    eq(box, "/p Bob in Duskwood at 40.5, 60.3")
    eq(#W.said, 1, "nothing sent while the game refuses it")
    C_ChatInfo.InChatMessagingLockdown, ChatFrame_OpenChat = nil, nil
    W.pos = nil
    eq(ns.TellText("Bob"), "Bob in Duskwood")
end)

test("the card's Target button gets a /targetexact macro out of combat, and waits in combat", function()
    Fake { db = { names = { "Bob" }, enabled = true }, plates = { { name = "Bob", guid = "G", level = 30, class = "rare" } } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    local btn = W.named.GulliMobFinderTarget
    assert(btn, "no Target button")
    eq(btn:GetAttribute("macrotext1") or btn:GetAttribute("macrotext"), "/targetexact Bob")
    assert(W.named.GulliMobFinderCard:IsShown(), "the card shows")
    W.combat = true
    W.now = W.now + 100
    W.plates = { { name = "Alice", guid = "H" } }
    ns.db.names = { "Bob", "Alice" }
    ns.Tick()
    eq(btn:GetAttribute("macrotext1") or btn:GetAttribute("macrotext"), "/targetexact Bob", "unchanged in combat")
    eq(#W.blocked, 0, "a second find in a fight touches no secure frame")
    W.combat = false
    Fire("PLAYER_REGEN_ENABLED")
    eq(btn:GetAttribute("macrotext1") or btn:GetAttribute("macrotext"), "/targetexact Alice", "applied after combat")
end)

test("the card hides and shows in a fight while its Target button is set up (#1037)", function()
    Fake { db = { names = { "Bob" }, enabled = true }, plates = { { name = "Bob", guid = "G", level = 30, class = "rare" } } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    local cardF, btn = W.named.GulliMobFinderCard, W.named.GulliMobFinderTarget
    assert(btn and btn:IsShown() and cardF:IsShown(), "card and Target out of a fight")
    local _, rel = btn:GetPoint(1)
    assert(rel ~= cardF, "Target does not hang on the card")
    W.combat = true
    cardF:Dismiss()
    assert(not cardF:IsShown(), "the timer or the cross closes the card in a fight")
    W.now = W.now + 100
    W.plates = { { name = "Bob", guid = "H", level = 30, class = "rare" } }
    ns.Tick()
    assert(cardF:IsShown(), "a new find shows the card in a fight")
    eq(#W.blocked, 0, "nothing the game would block")
    W.combat = false
end)

test("a find in a fight says Target waits, and the line drops it once Target shows", function()
    Fake { db = { names = { "Nascent Pylon Protector" }, enabled = true },
           plates = { { name = "Nascent Pylon Protector", guid = "G", level = 43, class = "elite" } } }
    local ns = Load()
    W.combat = true
    Fire("PLAYER_LOGIN")
    local cardF, btn = W.named.GulliMobFinderCard, W.named.GulliMobFinderTarget
    assert(cardF:IsShown(), "the card shows in a fight")
    assert(not (btn and btn:IsShown()), "Target waits for the end of the fight")
    eq(#W.blocked, 0, "nothing the game would block")
    local L = ns.L
    assert(cardF.text:GetText():find(L.AFTER_COMBAT, 1, true), "the line says Target waits")
    eq(cardF.title:GetText(), "Nascent Pylon Protector", "the whole name is the title")
    W.combat = false
    Fire("PLAYER_REGEN_ENABLED")
    btn = W.named.GulliMobFinderTarget
    assert(btn and btn:IsShown(), "Target shows after the fight")
    eq(btn:GetAttribute("macrotext1") or btn:GetAttribute("macrotext"), "/targetexact Nascent Pylon Protector")
    assert(not cardF.text:GetText():find(L.AFTER_COMBAT, 1, true), "the line no longer says it waits")
end)

test("a secret level in combat shows the card without an error", function()
    Fake { db = { names = { "Bob" }, enabled = true }, plates = { { name = "Bob", guid = "G", level = W.SECRET_VALUE } } }
    Load()
    Fire("PLAYER_LOGIN")
    assert(W.named.GulliMobFinderCard:IsShown(), "the card shows")
end)

test("Alt+click on a mob or its corpse adds it by its whole name, with Undo; Tab never does", function()
    Fake { db = { names = {}, enabled = true } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    local mob = { name = "Hogger", guid = "Creature-0-1-2-3-448-01" }
    W.target, W.mouseover, W.alt = mob, nil, true
    Fire("PLAYER_TARGET_CHANGED")
    eq(#ns.db.names, 0, "a target taken without the mouse on it")
    W.mouseover, W.alt = mob, false
    Fire("PLAYER_TARGET_CHANGED")
    eq(#ns.db.names, 0, "a plain click")
    W.alt = true
    Fire("PLAYER_TARGET_CHANGED")
    eq(ns.db.names[1], "Hogger")
    eq(ns.Info("Hogger").exact, true)
    Fire("PLAYER_TARGET_CHANGED")
    eq(#ns.db.names, 1, "added once")
    -- The mob just added is in sight: it does not alert at once, another one of its name does.
    W.plates = { { name = "Hogger", guid = mob.guid } }
    ns.Tick()
    eq(#W.sounds, 0, "no alert for the mob the player just clicked")
    W.plates = { { name = "Hogger", guid = "Creature-0-1-2-3-448-02" } }
    ns.Tick()
    eq(#W.sounds, 1, "another Hogger alerts")
    eq(ns.RemoveName("hogger"), true, "Undo")
    eq(#ns.db.names, 0)
    eq(ns.db.mobs.hogger, nil)
    W.target = { name = "Gulliby", player = true }; W.mouseover = W.target
    Fire("PLAYER_TARGET_CHANGED")
    eq(#ns.db.names, 0, "players are not added")
end)

test("a paused module adds nothing on Alt+click and shows no menu entry", function()
    local got
    Fake { toolkit = { Register = function(m) got = m end }, db = { names = {}, enabled = true } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    got.pause(true)
    W.target = { name = "Hogger" }; W.mouseover, W.alt = W.target, true
    Fire("PLAYER_TARGET_CHANGED")
    eq(#ns.db.names, 0)
    eq(#W.OpenMenu("MENU_UNIT_TARGET", "target"), 0)
end)

test("the target's menu adds the mob, then offers to stop; not for players or secret names", function()
    Fake { db = { names = {}, enabled = true } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    eq(#W.OpenMenu("MENU_UNIT_TARGET", "target"), 0, "no target")
    W.target = { name = "Hogger", guid = "Creature-0-1-2-3-448-01" }
    local items = W.OpenMenu("MENU_UNIT_TARGET", "target")
    eq(#items, 1)
    eq(items[1].text, "Look for this mob")
    items[1].fn()
    eq(ns.db.names[1], "Hogger")
    W.plates = { { name = "Hogger", guid = W.target.guid } }
    ns.Tick()
    eq(#W.sounds, 0, "the mob added from the menu does not alert at once")
    items = W.OpenMenu("MENU_UNIT_FOCUS", "target")
    eq(items[1].text, "Stop looking for this mob")
    items[1].fn()
    eq(#ns.db.names, 0)
    W.target = { name = "Gulliby", player = true }
    eq(#W.OpenMenu("MENU_UNIT_TARGET", "target"), 0, "a player")
    W.target = { name = W.SECRET_VALUE }
    eq(#W.OpenMenu("MENU_UNIT_TARGET", "target"), 0, "a secret name")
end)

test("the target key binds to the Target button", function()
    Fake { db = { key = "F6" } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    eq(W.bindings.F6, "GulliMobFinderTarget")
end)

test("the summary counts the watched mobs, and says nothing when the search is off", function()
    local got
    Fake { toolkit = { Register = function(m) got = m end }, db = { names = { "Bob", "Ann" }, enabled = true } }
    Load()
    eq(got.summary(), "Looking for 2 mobs")
    GulliMobFinderDB.enabled = false
    eq(got.summary(), nil)
    assert(#got.options >= 1 and got.options[1].tip, "options with tips")
end)

test("the window builds and shows the saved settings", function()
    Fake { db = { names = { "Bob", "Hogger" }, enabled = true } }
    local ns = Load()
    for _, k in ipairs({ "SetInterval", "Interval", "Quiet" }) do eq(ns[k], nil, k .. " is gone") end
    ns.Toggle()
    ns.Refresh()
    ns.db.history = { { name = "Bob", zone = "Duskwood", t = 1000000, map = 1431, x = 0.5, y = 0.5, who = "Ann" } }
    ns.db.ids = { [522] = "Mor'Ladim" }
    for i = 1, 3 do if ns.ShowPage then ns.ShowPage(i) end; ns.Refresh() end
end)

test("quest mobs from Auto Quest: listed when not on the list yet, added one by one or all", function()
    Fake { db = { names = { "Kobold Vermin" }, enabled = true } }
    local ns = Load()
    GulliAutoQuest = nil
    eq(#ns.QuestMobs(), 0, "without Auto Quest")
    GulliAutoQuest = { QuestMobs = function()
        return { { name = "kobold vermin", have = 1, need = 5 }, { name = "Hippogryph Matriarch", have = 0, need = 1 },
                 { name = "Murloc Forager", have = 2, need = 8, item = 731 }, { name = "" } }
    end }
    local q = ns.QuestMobs()
    eq(#q, 2, "one already on the list (any case), one without a name")
    eq(q[1].name .. " " .. q[1].have .. "/" .. q[1].need, "Hippogryph Matriarch 0/1")
    eq(q[2].drop, 731, "a dropper keeps its item")
    ns.Toggle(); ns.ShowPage(1); ns.Refresh()
    eq(ns.AddName(q[1].name), true)
    eq(ns.Info("Hippogryph Matriarch").exact, true, "added by its whole name")
    eq(#ns.QuestMobs(), 1)
    eq(ns.AddQuestMobs(), 1)
    eq(#ns.QuestMobs(), 0)
    eq(table.concat(ns.db.names, ","), "Kobold Vermin,Hippogryph Matriarch,Murloc Forager")
    ns.Refresh()
    GulliAutoQuest = { QuestMobs = function() error("broken") end }
    eq(#ns.QuestMobs(), 0, "an error in Auto Quest shows nothing")
    GulliAutoQuest = nil
end)

test("registers with Gulli Toolkit when the core is loaded", function()
    local got
    Fake { toolkit = { Register = function(m) got = m end } }
    local ns = Load()
    eq(got.key, "MobFinder")
    eq(got.title, "Mob Finder")
    eq(got.open, ns.Toggle)
end)

test("the Unlock mode in a fight never shows or hides the card", function()
    local got
    Fake { toolkit = { Register = function(m) got = m end } }
    local ns = Load()
    local card = got.frames[1].frame()
    assert(card, "the hub gets the card")
    local calls = 0
    for _, k in ipairs({ "Show", "Hide", "SetShown" }) do rawset(card, k, function() calls = calls + 1 end) end
    W.combat = true
    got.move(true)
    got.move(false)
    eq(calls, 0, "the card holds a secure button: nothing in combat lockdown")
    W.combat = false
    got.move(true)
    assert(calls > 0, "out of a fight the card shows")
    got.move(false)
end)

test("every sound has a name and a fallback id", function()
    Fake {}
    local ns = Load()
    for _, s in ipairs(ns.SOUNDS) do
        assert(ns.T.en["SND_" .. s.key], "no name for " .. s.key)
        assert(type(s.id) == "number", "no id for " .. s.key)
    end
end)

test("every language has every key, with the same placeholders", function()
    Fake {}
    local ns = Load()
    for _, tag in ipairs(ns.TAGS) do
        local t = ns.T[tag]
        assert(t, "no table for " .. tag)
        for key, text in pairs(ns.T.en) do
            assert(t[key], tag .. " has no " .. key)
            for _, p in ipairs({ "%%d", "%%s" }) do
                local _, a = text:gsub(p, "")
                local _, b = t[key]:gsub(p, "")
                assert(a == b, tag .. "." .. key .. " has a different number of " .. p)
            end
        end
    end
end)

test("a find comes only from the group, and its name stays plain text", function()
    Fake {}
    local ns = Load()
    local exists, name = UnitExists, UnitName
    UnitExists = function(u) if u == "party1" then return true end return exists(u) end
    UnitName = function(u) if u == "party1" then return "Ann" end return name(u) end
    Fire("CHAT_MSG_ADDON", "GulliMF", "F1\tBob\t1431\t0.5\t0.25", "WHISPER", "Eve-Realm")
    eq(#ns.db.history, 0, "a stranger's whisper changes nothing")
    Fire("CHAT_MSG_ADDON", "GulliMF", "F1\tBob\t1431\t0.5\t0.25", "PARTY", "Eve-Realm")
    eq(#ns.db.history, 0, "nor does a sender outside the group")
    Fire("CHAT_MSG_ADDON", "GulliMF", "F1\t|TInterface\\Icons\\X:999|tBob\t1431\t0.5\t0.25", "PARTY", "Ann-Realm")
    eq(#ns.db.history, 1)
    eq(ns.db.history[1].name:sub(1, 3), "||T", "the picture code is escaped")
    eq(W.printed[#W.printed]:find("||T", 1, true) ~= nil, true, "the code shows as text")
    Fire("CHAT_MSG_ADDON", "GulliMF", "F1\t" .. string.rep("x", 200) .. "\t1431\t0.5\t0.25", "PARTY", "Ann")
    eq(#ns.db.history[1].name <= ns.NAME_MAX, true, "a long name is cut")
    UnitExists, UnitName = exists, name
end)

test("enemy plates come back as the player had them: off, pause, logout, a player's own change", function()
    Fake { db = { names = { "Bob" }, enabled = true }, enemies = "0" }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    eq(W.cvars.nameplateShowEnemies, "1", "on while the search runs")
    ns.Pause(true)
    eq(W.cvars.nameplateShowEnemies, "0", "the pause gives the player's value back")
    ns.Pause(false)
    eq(W.cvars.nameplateShowEnemies, "1")
    Fire("PLAYER_LOGOUT")
    eq(W.cvars.nameplateShowEnemies, "0", "leaving the game gives it back")
    ns.Start()
    W.cvars.nameplateShowEnemies = "1"
    ns.SetEnabled(false)
    eq(W.cvars.nameplateShowEnemies, "0", "switched off")
    ns.SetEnabled(true)
    W.cvars.nameplateShowEnemies = "0"
    ns.SetEnabled(false)
    eq(W.cvars.nameplateShowEnemies, "0", "the player's own change since stays")
    W.combat = true
    ns.SetEnabled(true)
    eq(W.cvars.nameplateShowEnemies, "0", "nothing changes in a fight")
    W.combat = false
    Fire("PLAYER_REGEN_ENABLED")
    eq(W.cvars.nameplateShowEnemies, "1", "after it")
    -- a logout in a fight: the player's value stays saved until it is really back
    W.combat = true
    ns.SetEnabled(false)
    eq(W.cvars.nameplateShowEnemies, "1", "still ours in the fight")
    eq(ns.db.cvars.nameplateShowEnemies.was, "0", "and the player's value is kept meanwhile")
    -- taken again before the fight ends: the wait gives nothing back
    ns.SetEnabled(true)
    W.combat = false
    Fire("PLAYER_REGEN_ENABLED")
    eq(W.cvars.nameplateShowEnemies, "1", "taken again")
    eq(ns.db.cvars.nameplateShowEnemies.was, "0")
    W.combat = true
    ns.SetEnabled(false)
    W.combat = false
    Fire("PLAYER_REGEN_ENABLED")
    eq(W.cvars.nameplateShowEnemies, "0", "back after the fight")
    eq(next(ns.db.cvars), nil, "and only then forgotten")
end)

test("a crash with the plates still on: the next login with the search off gives them back", function()
    Fake { db = { names = { "Bob" }, enabled = false, cvars = { nameplateShowEnemies = { owner = "MobFinder", was = "0", set = "1" } } },
           enemies = "1" }
    Load()
    Fire("PLAYER_LOGIN")
    eq(W.cvars.nameplateShowEnemies, "0")
end)

test("inside a dungeon every rare alerts, also on no list and with its name and GUID hidden", function()
    local G = "Creature-0-1-2-3-%d-0000"
    Fake { instance = "party", db = { enabled = true, flash = true }, plates = {
        { secret = true, secretGuid = true, class = "rareelite" },
        { secret = true, secretGuid = true, class = "elite" },
    } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    eq(#W.sounds, 1, "the hidden rare alerts on an empty list")
    local hits = ns.Scan({})
    eq(#hits, 1, "only the rare")
    eq(hits[1].hidden, true)
    eq(hits[1].name, ns.L.RARE, "shown as Rare")
    eq(#W.addon, 0, "a hidden find is not shared")
    -- Seen again as the target too: still one find.
    W.target = W.plates[1]
    W.Ticker().fn()
    eq(#W.sounds, 1, "no second alert while in sight")
    -- A readable rare on no list alerts by its own name, without a row on the list.
    Fake { instance = "party", db = { enabled = true }, plates = {
        { name = "Hearthsinger Forresten", guid = G:format(10558), class = "rare" } } }
    ns = Load()
    Fire("PLAYER_LOGIN")
    eq(#W.sounds, 1, "the named rare alerts")
    eq(ns.db.history[1].name, "Hearthsinger Forresten")
    eq(ns.db.mobs["hearthsinger forresten"], nil, "no list row made")
    -- Outside a dungeon a rare on no list stays quiet.
    Fake { db = { enabled = true }, plates = { { name = "Mor'Ladim", guid = "2", class = "rare" } } }
    ns = Load()
    Fire("PLAYER_LOGIN")
    eq(#W.sounds, 0, "outside only the list counts")
end)

test("a rare with a hidden name: named by its npc id, shown as the game gives it, told by %t", function()
    local G = "Creature-0-1-2-3-%d-0000"
    -- The GUID readable: the client names the npc itself.
    Fake { instance = "party", group = true, db = { enabled = true }, creatures = { [9960] = "Crystal Fang" },
           plates = { { secret = true, guid = G:format(9960), class = "rare" } } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    local hits = ns.Scan({})
    eq(hits[1].name, "Crystal Fang", "named by the npc id")
    eq(hits[1].hidden, nil)
    eq(ns.db.history[1].name, "Crystal Fang")
    eq(#W.addon, 1, "shared by its name")
    -- Name and GUID hidden: the card shows the secret name, Tell uses %t once it is the target.
    Fake { instance = "party", group = true, db = { enabled = true },
           plates = { { secret = true, secretGuid = true, class = "rare" } } }
    ns = Load()
    Fire("PLAYER_LOGIN")
    hits = ns.Scan({})
    eq(hits[1].hidden, true)
    assert(issecretvalue(hits[1].secretName), "the secret name is kept for the card")
    assert(issecretvalue(W.named.GulliMobFinderCard.title:GetText()), "the card shows the game's name")
    ns.TellGroup(hits[1].name, hits[1])
    assert(W.said[#W.said][1]:find(ns.L.RARE, 1, true), "no target: the word Rare")
    W.target = W.plates[1]
    ns.TellGroup(hits[1].name, hits[1])
    assert(W.said[#W.said][1]:find("%t", 1, true), "targeted: the chat fills in the name")
    eq(#W.addon, 0, "a hidden find is still not shared")
end)

test("the Target key takes the mouse wheel and the middle and side buttons", function()
    Fake { db = { names = { "Bob" }, enabled = true } }
    local ns = Load()
    ns.Toggle()
    for i = 1, 3 do if ns.ShowPage then ns.ShowPage(i) end end
    local b = ns.keyButton
    assert(b, "no key button")
    IsAltKeyDown = function() return false end
    IsControlKeyDown = function() return false end
    IsShiftKeyDown = function() return false end
    b:GetScript("OnMouseWheel")(b, 1)
    eq(ns.db.key, nil, "the wheel does nothing while not capturing")
    b:GetScript("OnClick")(b, "LeftButton")
    b:GetScript("OnMouseWheel")(b, 1)
    eq(ns.db.key, "MOUSEWHEELUP")
    eq(b.capturing, false)
    b:GetScript("OnClick")(b, "LeftButton")
    b:GetScript("OnClick")(b, "MiddleButton")
    eq(ns.db.key, "BUTTON3")
    b:GetScript("OnClick")(b, "Button5")
    eq(ns.db.key, "BUTTON3", "a side button does nothing while not capturing")
    b:GetScript("OnClick")(b, "RightButton")
    eq(ns.db.key, nil, "a right click clears it")
end)

test("our own shared find is no news, also when the sender carries our surname", function()
    Fake { me = "Bullet", fullName = "Bullet Rainy" }
    local ns = Load()
    eq(ns.Receive("GulliMF", "F1\tBob\t1431\t0.5\t0.5", "Bullet Rainy-Realm"), nil, "the whole name")
    eq(ns.Receive("GulliMF", "F1\tBob\t1431\t0.5\t0.5", "Bullet"), nil, "the first name")
    eq(ns.Receive("GulliMF", "F1\tBob\t1431\t0.5\t0.5", "Bullet Storm"), "Bob", "a namesake is somebody else")
    eq(#ns.db.history, 1)
end)

test("a shared find with a bad spot is told but never pinned", function()
    Fake {}
    local ns = Load()
    for _, spot in ipairs({ "1431\t7\t0.5", "1431\t0.5\t", "-3\t0.5\t0.5", "1.5\t0.5\t0.5", "1431\tnan\t0.5",
                            "1e99\t0.5\t0.5", "\t\t" }) do
        eq(ns.Receive("GulliMF", "F1\tBob\t" .. spot, "Ann"), "Bob", spot)
        eq(ns.Pin(ns.db.history[1]), false, "no pin for " .. spot)
    end
    -- A map the game takes no waypoint on.
    ns.Receive("GulliMF", "F1\tBob\t99\t0.5\t0.5", "Ann")
    eq(ns.Pin(ns.db.history[1]), false, "the game's refusal is no error")
    eq(#W.pins, 0)
end)

test("a group the game made is told on its own channel", function()
    Fake { group = "instance", db = { names = { "Bob" } }, plates = { { name = "Bob", guid = "G" } } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    eq(W.addon[1][3], "INSTANCE_CHAT", "the find is shared there")
    ns.TellGroup("Bob")
    eq(W.said[1][2], "INSTANCE_CHAT")
end)

test("broken rows in the saved variables neither stop the search nor stay", function()
    Fake { plates = { { name = "Bob", guid = "G" } }, db = {
        names = { "Bob", 5, false, { "x" }, "" }, mobs = { bob = true, [3] = {} },
        ids = { [12] = {}, x = "Y", [13] = "Rare" }, history = { "x", { name = 7 }, { name = "Old", x = "a", t = "b", zone = 3 } },
        cardPoint = "TOP", key = 7 } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    eq(table.concat(ns.db.names, ","), "Bob")
    eq(ns.db.history[1].name, "Bob", "the search runs")
    eq(#ns.db.history, 2, "the broken entries are gone")
    eq(ns.db.history[2].t, 0)
    eq(ns.db.cardPoint, nil)
    eq(ns.db.key, nil)
    eq(ns.db.ids[13], "Rare")
    eq(ns.db.ids[12] or ns.db.ids.x, nil)
    ns.Toggle()
end)

test("the saved variables are guarded by the skin", function()
    Fake {}
    local ns = Load()
    assert(ns.events, "no ns.events")
    eq(ns.gulliGuard, true)
end)

test("the card's Pin leads to its own find, not to the newest one in the history", function()
    Fake { group = true, db = { names = { "Bob" } }, plates = { { name = "Bob", guid = "G" } } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    ns.Receive("GulliMF", "F1\tFar\t1431\t0.9\t0.9", "Ann")
    local pin
    for _, b in ipairs(ns.CardFrame().buttons) do
        if b:GetText() == ns.L.PIN then pin = b end
    end
    assert(pin, "no Pin button")
    pin:GetScript("OnClick")(pin)
    eq(W.pins[1].x, 0.405, "where this find was")
end)

test("a burst of nameplates is one scan", function()
    Fake { db = { names = { "Bob" } } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    local later, scans = {}, 0
    C_Timer.After = function(_, fn) later[#later + 1] = fn end
    local tick = ns.Tick
    ns.Tick = function() scans = scans + 1; return tick() end
    for i = 1, 40 do Fire("NAME_PLATE_UNIT_ADDED", "nameplate" .. i) end
    Fire("PLAYER_TARGET_CHANGED")
    eq(#later, 1)
    later[1]()
    eq(scans, 1)
    Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    eq(#later, 2, "the next plate looks again")
end)

test("a rare of the zone preset gets no row in the list's switches, and clear empties them all", function()
    local G = "Creature-0-1-2-3-522-0000"
    Fake { db = { names = {}, ids = { [522] = "Mor'Ladim" } }, plates = { { name = "Mor'Ladim", guid = G } } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    eq(ns.db.history[1].name, "Mor'Ladim")
    eq(next(ns.db.mobs), nil, "no row")
    ns.AddName("Bob")
    ns.Info("Bob").off = true
    ns.Slash("clear")
    eq(next(ns.db.mobs), nil)
    ns.Slash("add Bob")
    eq(ns.Match("Bob the Mob", ns.db.names), "Bob", "added again it is on, and matches as a part")
end)

test("a unit the game hides the kind of is no error", function()
    Fake { target = { name = "Bob", secretKind = true } }
    local ns = Load()
    eq(ns.Addable("target"), "Bob")
end)

test("a mob switched off under its old key with an accented capital stays off", function()
    Fake { db = { names = { "Ältester Bob" }, mobs = { ["Ältester bob"] = { off = true } } } }
    local ns = Load()
    eq(ns.Info("Ältester Bob").off, true)
end)

test("the key button takes no key in a fight and lets go when one starts", function()
    Fake { db = { names = { "Bob" } } }
    local ns = Load()
    ns.Toggle()
    for i = 1, 3 do if ns.ShowPage then ns.ShowPage(i) end end
    local b = ns.keyButton
    W.combat = true
    b:GetScript("OnClick")(b, "LeftButton")
    eq(b.capturing and true or false, false, "not in a fight")
    W.combat = false
    b:GetScript("OnClick")(b, "LeftButton")
    eq(b.capturing, true)
    Fire("PLAYER_REGEN_DISABLED")
    eq(b.capturing, false, "the fight ends it")
end)

io.write(string.format("\n%d tests, %d failed\n", count, failed))
os.exit(failed == 0 and 0 or 1)
