-- Run from the repository root: lua5.1 tests/quickchat/test.lua
local W = dofile("tests/quickchat/wow.lua")
local test, eq = W.test, W.eq

test("default phrases follow the client language; own phrases join them", function()
    Fake({ locale = "ruRU" })
    local ns = Load()
    eq(ns.Phrases()[2], "Готов!")
    assert(ns.AddPhrase("  Сундук мой  "))
    eq(#ns.Phrases(), 11)
    eq(ns.Phrases()[11], "Сундук мой")
    eq(ns.AddPhrase("Сундук мой"), false, "a phrase is listed once")
    ns.RemovePhrase("Готов!")
    eq(ns.Phrases()[2], ns.L.P3, "the third default moved up")
    eq(ns.RingPlace("Готов!"), nil, "and it left the ring")
    eq(ns.AddPhrase("   "), false)
    ns.ResetPhrases()
    eq(#ns.Phrases(), 10)
    eq(ns.RingPlace("Готов!"), 2)
end)

test("tokens become the target, zone, name and level", function()
    Fake({ target = "Hogger", level = 12 })
    local ns = Load()
    eq(ns.Fill("Pull {target} in {zone}, {me} {level}"), "Pull Hogger in Westfall, Tester 12")
    W.target = nil
    eq(ns.Fill("Kill {target} now"), "Kill now", "no target, no double space")
    eq(ns.Fill("{unknown} stays"), "{unknown} stays")
end)

test("the default order sends to raid, party, else say", function()
    Fake({})
    local ns = Load()
    eq(ns.Say("hi"), "SAY")
    eq(#W.chat, 0, "say outside an instance never goes out from the addon")
    eq(W.opened[1], "/s hi", "it waits in the chat box for Enter")
    W.instance, W.now = true, W.now + 5
    eq(ns.Say("hi"), "SAY")
    eq(W.chat[1][2], "SAY", "inside an instance say goes out at once")
    W.instance = false
    W.group, W.now = true, W.now + 5
    ns.Say("hi")
    eq(W.chat[2][2], "PARTY")
    W.raid, W.now = true, W.now + 5
    ns.Say("hi")
    eq(W.chat[3][2], "RAID")
    eq(#W.opened, 1)
end)

test("the channel order: switch on, move up and down, the first that works wins", function()
    Fake({ channels = { 1, "General - Elwynn", false, 4, "ПоискСпутников", false } })
    local ns = Load()
    local order = ns.db.order
    ns.ToggleChannel(order, "SAY")
    eq(table.concat(order, ","), "RAID,PARTY")
    eq(ns.Say("hi"), false, "nothing works: alone and no say")
    eq(#W.chat, 0)
    assert(W.printed[1]:find("No channel"))
    ns.ToggleChannel(order, "LFG")
    ns.ToggleChannel(order, "GUILD")
    eq(ns.Say("hi"), "LFG", "LookingForGroup by its name in another language")
    eq(W.opened[1], "/4 hi", "a numbered channel goes into the chat box")
    eq(#W.chat, 0)
    assert(ns.MoveChannel(order, "GUILD", -1))
    eq(table.concat(order, ","), "RAID,PARTY,GUILD,LFG")
    eq(ns.MoveChannel(order, "RAID", -1), false, "the first stays first")
    eq(ns.MoveChannel(order, "LFG", 1), false, "the last stays last")
    W.guild, W.now = true, W.now + 5
    eq(ns.Say("hi"), "GUILD")
    eq(ns.CanUse("TRADE"), nil, "not in Trade outside a city")
    eq(ns.CanUse("GENERAL"), "CHANNEL")
    for _, k in ipairs(ns.CHANNELS) do assert(ns.L["CH_" .. k] ~= "CH_" .. k, k .. " has no name") end
end)

test("a phrase can have its own order; whisper goes to the target or the last whisper", function()
    Fake({})
    local ns = Load()
    ns.SetOwnOrder("hello", true)
    eq(table.concat(ns.Order("hello"), ","), "RAID,PARTY,SAY", "it starts as a copy of the default")
    ns.db.orderOf.hello = { "WHISPER" }
    eq(ns.Say("hello"), false, "nobody to whisper")
    W.Fire("CHAT_MSG_WHISPER", "yo", "Ann-Realm")
    ns.Say("hello")
    eq(W.chat[1][2], "WHISPER"); eq(W.chat[1][3], "Ann-Realm")
    W.target, W.now = "Bob", W.now + 5
    ns.Say("hello")
    eq(W.chat[2][3], "Bob")
    eq(ns.Say("other"), "SAY", "other phrases keep the default")
    ns.SetOwnOrder("hello", false)
    eq(ns.HasOwnOrder("hello"), false)
end)

test("old saves: the window channel and the per-phrase channels become orders", function()
    Fake({ db = { channel = "GUILD", chan = { ["brb"] = "PARTY", ["x"] = "AUTO" }, history = {}, log = {}, autoBusy = true } })
    local ns = Load()
    eq(table.concat(ns.db.order, ","), "GUILD")
    eq(table.concat(ns.db.orderOf["brb"], ","), "PARTY")
    eq(ns.db.orderOf["x"], nil)
    eq(ns.db.chan, nil); eq(ns.db.history, nil); eq(ns.db.autoBusy, nil)
end)

test("the ring: eight places, a phrase sits in one place", function()
    Fake({})
    local ns = Load()
    eq(#ns.RingList(), 8)
    eq(ns.Ring()[1], "inv please")
    ns.SetRing(3, "WTS {item}, pst")
    eq(ns.Ring()[3], "WTS {item}, pst")
    ns.SetRing(5, "WTS {item}, pst")
    eq(ns.Ring()[3], false, "it left its old place")
    eq(ns.RingPlace("WTS {item}, pst"), 5)
    ns.SetRing(1, nil)
    local list, places = ns.RingList()
    eq(#list, 6); eq(places[1], 2)
    eq(ns.SetRing(9, "x"), false)
end)

test("reset ring puts the defaults back on the ring and keeps own phrases", function()
    Fake({})
    local ns = Load()
    ns.AddPhrase("Pull in 5")
    ns.RemovePhrase("brb")
    ns.SetRing(1, "Pull in 5")
    ns.ResetRing()
    eq(ns.Ring()[1], "inv please")
    eq(ns.RingPlace("brb"), 3)
    eq(ns.Phrases()[3], "brb", "a removed default comes back to its place")
    local found = false
    for _, p in ipairs(ns.Phrases()) do if p == "Pull in 5" then found = true end end
    assert(found, "own phrases stay")
    eq(ns.RingPlace("Pull in 5"), nil)
end)

test("the order button shows the phrase's own channels, else As in Setup", function()
    Fake({})
    local ns = Load()
    ns.ShowPage(1)
    local text, own = ns.OrderLabel("brb")
    eq(own, false); assert(text:find(ns.L.CH_DEFAULT, 1, true))
    ns.SetOwnOrder("brb", true)
    ns.db.orderOf.brb = { "GUILD", "SAY" }
    text, own = ns.OrderLabel("brb")
    eq(own, true); assert(text:find(ns.CH_ICON.GUILD, 1, true)); assert(not text:find(ns.L.CH_DEFAULT, 1, true))
    ns.Refresh()
end)

test("favourites fill the panel, else the ring's phrases", function()
    Fake({})
    local ns = Load()
    eq(#ns.Favorites(6), 6)
    eq(ns.Favorites(6)[1], "inv please")
    ns.ToggleFav("brb"); ns.ToggleFav("Ready!")
    local f = ns.Favorites(6)
    eq(#f, 2); eq(f[1], "Ready!"); eq(f[2], "brb")
    ns.ToggleFav("brb")
    eq(#ns.Favorites(6), 1)
    ns.db.panelShow, ns.db.panelRow, ns.db.panelCount = true, true, 3
    ns.Panel()
end)

test("the ring editor: pick a phrase, then a place; right-click empties a place", function()
    Fake({})
    local ns = Load()
    ns.ShowPage(1)
    ns.AddPhrase("Pull in 5")
    ns.PickPhrase("Pull in 5")
    ns.ClickSlot(4)
    eq(ns.Ring()[4], "Pull in 5")
    ns.ClickSlot(4, "RightButton")
    eq(ns.Ring()[4], false)
    ns.PickPhrase("brb"); ns.PickPhrase("brb")
    ns.ClickSlot(6)
    eq(ns.Ring()[6], "On my way", "a picked phrase put back: the click only chooses the place")
    ns.EditOrder("brb")
    ns.SetOwnOrder("brb", true)
    ns.Refresh()
    ns.EditOrder(nil)
end)

test("the wheel: held key opens it, letting go sends the lit phrase", function()
    Fake({})
    local ns = Load()
    ns.SetKey("Ъ")
    eq(ns.db.wheelKey, "]", "a key pressed on the Russian layout is saved by its US name")
    eq(W.bindings["]"], "GulliQuickChatWheelButton")
    eq(W.bindings["Ъ"], "GulliQuickChatWheelButton", "and works on the Russian layout")
    ns.SetKey("F5")
    eq(W.bindings["F5"], "GulliQuickChatWheelButton")
    eq(W.bindings["]"], nil, "the old key goes")
    ns.SetKey("ESCAPE")
    eq(ns.db.wheelKey, nil); eq(next(W.bindings), nil)
    W.combat = true
    ns.db.wheelKey = "F6"
    eq(ns.ApplyKey(), false, "bindings wait for the end of the fight")
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    eq(W.bindings["F6"], "GulliQuickChatWheelButton")
    local button = _G.GulliQuickChatWheelButton or nil
    -- Alone the phrase goes to say: letting go puts it in the chat box, never blocked.
    ns.WheelKey(true)
    ns.WheelHover(2)
    local _, where = ns.WheelInfo()
    assert(where:find(ns.L.CLICK_SEND, 1, true), "the wheel says it goes to the chat box")
    ns.WheelKey(false)
    eq(#W.chat, 0, "say never goes out from the addon")
    eq(W.opened[1], "/s Ready!")
    eq((ns.WheelInfo()), false)
    -- In a group it goes to party, which a release sends at once.
    W.group, W.now = true, W.now + 5
    ns.WheelKey(true)
    ns.WheelHover(2)
    local _, where2 = ns.WheelInfo()
    assert(not where2:find(ns.L.CLICK_SEND, 1, true))
    ns.WheelKey(false)
    eq(#W.chat, 1, "let go on a lit phrase sends it")
    eq(W.chat[1][2], "PARTY")
    eq((ns.WheelInfo()), false)
    W.group = false
    ns.WheelKey(true)
    ns.WheelHover(nil)
    ns.WheelKey(false)
    eq(#W.chat, 1, "let go in the middle sends nothing")
    eq(#W.opened, 1)
    -- A mouse click anywhere sends the lit phrase too.
    W.now = W.now + 5
    ns.WheelKey(true)
    ns.WheelHover(3)
    eq(ns.WheelRelease(), true)
    eq(W.opened[#W.opened], "/s brb")
    -- Press mode: a press opens, the next press sends.
    ns.db.wheelHold = false
    W.now = W.now + 5
    ns.WheelKey(true); ns.WheelKey(false)
    ns.WheelHover(4)
    ns.WheelKey(true)
    eq(W.opened[#W.opened], "/s Back")
    eq(ns.ToggleWheel(), true)
    SlashCmdList.GULLIQUICKCHAT("wheel")
    eq(ns.ToggleWheel(), true, "the slash command closed it, this opens it again")
    ns.WheelHover(7)
    W.now = W.now + 5
    eq(ns.WheelSend(7), true)
    eq(W.opened[#W.opened], "/s Need a heal!")
    for i = 1, 8 do ns.SetRing(i, nil) end
    eq(ns.OpenWheel(true), false, "an empty ring does not open")
    eq(button, nil)
end)

test("secret health and mana in combat leave {hp} and {mana} empty, without an error", function()
    Fake({ target = "Hogger" })
    local ns = Load()
    local SECRET = {}
    issecretvalue = function(v) return v == SECRET end
    W.hp, W.mana = SECRET, SECRET
    eq(ns.Fill("hp {hp} mana {mana} ok"), "hp mana ok")
end)

test("more tokens: target class and level, health, mana, leader, item", function()
    Fake({ target = "Hogger" })
    local ns = Load()
    eq(ns.Fill("{targetclass} {targetlevel} {hp} {mana}"), "Priest 60 50% 50%")
    eq(ns.Fill("{leader}"), "", "no group, no leader")
    W.group, W.leader = true, "Ann"
    eq(ns.Fill("{leader} lead"), "Ann lead")
    W.hooks.InsertLink("|cffffffff|Hitem:2589::|h[Linen Cloth]|h|r")
    eq(ns.Fill("WTS {item}"), "WTS |cffffffff|Hitem:2589::|h[Linen Cloth]|h|r")
end)

test("{item:ID} and {ID} become the item's link", function()
    Fake({})
    local ns = Load()
    local cloth = "|cffffffff|Hitem:2589::|h[Linen Cloth]|h|r"
    eq(ns.Fill("WTS {item:2589} 5s"), "WTS " .. cloth .. " 5s")
    eq(ns.Fill("WTS {2589} 5s, {ITEM:2589}"), "WTS " .. cloth .. " 5s, " .. cloth)
    eq(table.concat(ns.ItemIds("{10009} {item:2589} {10009} {target}"), ","), "2589,10009")
    eq(ns.Show("WTS {2589} {target}"), "WTS " .. cloth .. " {target}", "the window shows the link, other tokens stay")
    eq(ns.Show("WTS {10009}"), "WTS [Item 10009]", "an item not loaded yet")
end)

test("a phrase waits for its items to load, then sends with their links", function()
    Fake({})
    local ns = Load()
    W.group = true
    eq(ns.Say("WTS {10009} 90s"), "PARTY")
    eq(#W.chat, 0, "nothing sent before the item is known")
    eq(W.asked[#W.asked], 10009)
    W.items[10009] = "Mageweave Cloth"
    W.Fire("GET_ITEM_INFO_RECEIVED", 10009, true)
    eq(#W.chat, 1)
    eq(W.chat[1][1], "WTS |cffffffff|Hitem:10009::|h[Mageweave Cloth]|h|r 90s")
    W.RunTimers()
    eq(#W.chat, 1, "the timeout does not send it twice")
    -- An item the game never loads: the phrase goes after the wait with the item's number.
    W.now = W.now + 10
    eq(ns.Say("WTB {77777}"), "PARTY")
    W.RunTimers()
    eq(W.chat[2][1], "WTB Item 77777")
end)

test("Shift-click on an item puts it into the phrase box while it has the focus", function()
    Fake({})
    local ns = Load()
    SlashCmdList.GULLIQUICKCHAT("")
    local box = ns.phraseBox
    assert(box, "the phrase box is known")
    local text, focus = "WTS ", false
    box.HasFocus = function() return focus end
    box.Insert = function(_, t) text = text .. t end
    W.hooks.InsertLink("|cffffffff|Hitem:2589::|h[Linen Cloth]|h|r")
    eq(text, "WTS ", "no focus, no insert")
    W.now = W.now + 1
    focus = true
    W.hooks.InsertLink("|cffffffff|Hitem:2589::|h[Linen Cloth]|h|r")
    eq(text, "WTS {item:2589}")
    W.hooks.InsertLink("|cffffffff|Hitem:2589::|h[Linen Cloth]|h|r")
    eq(text, "WTS {item:2589}", "one click through two hooks inserts once")
    W.hooks.InsertLink("|cff71d5ff|Hspell:1459|h[Arcane Intellect]|h|r")
    eq(text, "WTS {item:2589}", "a spell is no item")
end)

test("editing a phrase keeps its row, ring place, star and own order", function()
    Fake({})
    local ns = Load()
    local p2 = ns.Phrases()[2]
    eq(ns.RingPlace(p2), 2)
    ns.ToggleFav(p2)
    ns.db.orderOf[p2] = { "GUILD" }
    assert(ns.EditPhrase(p2, "  Ready, go!  "))
    eq(ns.Phrases()[2], "Ready, go!", "same row")
    eq(ns.RingPlace("Ready, go!"), 2, "same ring place")
    eq(ns.RingPlace(p2), nil)
    eq(ns.db.fav["Ready, go!"], true); eq(ns.db.fav[p2], nil)
    eq(ns.db.orderOf["Ready, go!"][1], "GUILD"); eq(ns.db.orderOf[p2], nil)
    eq(ns.EditPhrase("Ready, go!", "   "), false, "an empty text is refused")
    eq(ns.EditPhrase("Ready, go!", ns.Phrases()[1]), false, "a text another phrase has is refused")
    eq(ns.EditPhrase("Ready, go!", "Ready, go!"), true, "no change is fine")
    eq(ns.EditPhrase("not there", "x"), false)
    -- A phrase off the ring stays off it.
    ns.AddPhrase("WTS {2589}")
    assert(ns.EditPhrase("WTS {2589}", "WTS {2589} 5s"))
    eq(ns.RingPlace("WTS {2589} 5s"), nil)
end)

test("the pencil puts the phrase in the box, Enter saves it, Esc drops it", function()
    Fake({})
    local ns = Load()
    SlashCmdList.GULLIQUICKCHAT("")
    local box = ns.phraseBox
    local p3 = ns.Phrases()[3]
    ns.StartEdit(p3)
    eq(box:GetText(), p3)
    box:SetText("brb 5 min")
    box:GetScript("OnEnterPressed")(box)
    eq(ns.Phrases()[3], "brb 5 min")
    eq(ns.RingPlace("brb 5 min"), 3)
    eq(box:GetText(), "")
    eq(#ns.Phrases(), 10, "nothing added")
    ns.StartEdit("brb 5 min")
    box:SetText("changed my mind")
    box:GetScript("OnEscapePressed")(box)
    eq(ns.Phrases()[3], "brb 5 min")
    box:SetText("new one")
    box:GetScript("OnEnterPressed")(box)
    eq(ns.Phrases()[11], "new one", "after Esc the box adds again")
end)

test("a double tap sends once", function()
    Fake({})
    local ns = Load()
    W.group = true
    eq(ns.Say("hi"), "PARTY")
    eq(ns.Say("hi"), false, "the same text within 3 seconds")
    eq(#W.chat, 1)
    W.now = W.now + 4
    eq(ns.Say("hi"), "PARTY")
end)

test("the hub: options, moving the panel, defaults come back", function()
    local reg
    Fake({})
    GulliToolkit = { Register = function(t) reg = t end }
    local ns = Load()
    eq(reg.summary, nil)
    eq(#reg.options, 1)
    eq(ns.db.panelShow, false, "the panel starts hidden")
    reg.move(true)
    eq(ns.movingPanel, true)
    eq(reg.frames[1].frame():IsShown(), true, "shown to be placed in the Unlock mode")
    reg.move(false)
    eq(reg.frames[1].frame():IsShown(), false)
    reg.frames[1].set(true)
    eq(reg.frames[1].get(), true)
    reg.frames[1].set(false)
    ns.db.wheelHold, ns.db.panelCount = false, 9
    ns.ToggleChannel(ns.db.order, "GUILD")
    reg.reset()
    eq(ns.db.wheelHold, true); eq(ns.db.panelCount, 6)
    eq(table.concat(ns.db.order, ","), "RAID,PARTY,SAY")
    reg.options[1].set(false)
    eq(ns.db.wheelHold, false, "the first option is the wheel, not the panel")
    eq(GulliQuickChat, nil, "no Find group contract any more")
end)

test("the window draws every page", function()
    Fake({})
    local ns = Load()
    SlashCmdList.GULLIQUICKCHAT("")
    ns.Refresh()
    for i = 1, 2 do ns.ShowPage(i) end
    ns.ShowPage(1)
    ns.EditOrder("brb")
    ns.db.panelShow = true
    ns.Panel()
end)

test("a whisper goes to the target's whole name; a group the game made has its own channel", function()
    Fake({ target = "Bullet", targetLast = "Rainy", finder = true })
    local ns = Load()
    local kind, to = ns.CanUse("WHISPER")
    eq(kind, "WHISPER"); eq(to, "Bullet Rainy")
    W.group = true
    eq(ns.CanUse("PARTY"), "INSTANCE_CHAT")
    W.raid = true
    eq(ns.CanUse("RAID"), "INSTANCE_CHAT")
    Fake({}); ns = Load(); W.group, W.raid = true, true
    eq(ns.CanUse("RAID"), "RAID"); eq(ns.CanUse("PARTY"), "PARTY")
end)

test("a long message is cut before a letter or a link, never inside", function()
    Fake({})
    local ns = Load()
    eq(#ns.Cut(("я"):rep(200)), 254)
    local link = "|cffffffff|Hitem:2589::|h[Linen Cloth]|h|r"
    local msg = ("a"):rep(230) .. " " .. link
    eq(ns.Cut(msg), ("a"):rep(230))
    eq(ns.Cut(link .. " x"), link .. " x")
end)

test("a message the game did not take may go again at once", function()
    Fake({ guild = true })
    local ns = Load()
    ns.db.order = { "GUILD" }
    local chat = ns.Game.Chat
    ns.Game.Chat = function() return false end
    eq(ns.Say("Hello"), false)
    ns.Game.Chat = chat
    eq(ns.Say("Hello"), "GUILD")
    eq(ns.Say("Hello"), false, "a double tap is still held")
end)

test("a broken save loads: what does not belong is dropped, the rest stays", function()
    Fake({ db = { phrases = { "Hi", 5, "Hi", "Bye" }, ring = { "Hi", 7, {} }, order = { "GUILD", "NOPE", "GUILD", {} },
                  orderOf = { Hi = { "SAY" }, Bye = "SAY" }, fav = { Hi = true, Bye = 3 }, wheelKey = 12,
                  panelPoint = { 1 }, panelCount = "x", panelScale = 0 / 0, chan = "x" } })
    local ns = Load()
    eq(table.concat(ns.Phrases(), ","), "Hi,Bye")
    eq(ns.Ring()[1], "Hi"); eq(ns.Ring()[2], false)
    eq(table.concat(ns.db.order, ","), "GUILD")
    eq(ns.Order("Hi")[1], "SAY"); eq(ns.db.orderOf.Bye, nil)
    eq(ns.db.fav.Bye, nil); eq(ns.db.wheelKey, nil); eq(ns.db.panelPoint, nil)
    eq(ns.db.panelCount, 6); eq(ns.db.panelScale, 100)
    ns.db.panelShow = true; ns.Panel(); ns.OpenWheel(false)
end)

test("paused: the key is free and nothing shows; a key set in a fight waits for its end", function()
    local reg
    Fake({ db = { hudHidden = true, panelShow = true, wheelKey = "F5" } })
    GulliToolkit = { Register = function(t) reg = t end }
    local ns = Load()
    eq(W.bindings.F5, "GulliQuickChatWheelButton")
    ns.OpenWheel(false)
    reg.pause(true)
    eq(next(W.bindings), nil); eq((ns.WheelInfo()), false); eq(ns.OpenWheel(false), false)
    eq(ns.PanelFrame():IsShown(), false)
    reg.pause(false)
    eq(W.bindings.F5, "GulliQuickChatWheelButton"); eq(ns.PanelFrame():IsShown(), true)
    W.combat = true
    ns.db.wheelKey = "F6"; ns.ApplyKey()
    eq(W.bindings.F6, nil)
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    eq(W.bindings.F6, "GulliQuickChatWheelButton")
    reg.reset()
    eq(ns.db.wheelKey, nil); eq(next(W.bindings), nil)
end)

test("the key button takes mouse buttons and the wheel, and forgets a wait when it hides", function()
    Fake({})
    IsAltKeyDown, IsControlKeyDown, IsShiftKeyDown = function() return false end, function() return false end, function() return true end
    local ns = Load()
    ns.Toggle()
    local b = ns.keyButton
    local function run(what, ...) b:GetScript(what)(b, ...) end
    run("OnMouseWheel", 1); eq(ns.db.wheelKey, nil, "not waiting: the page scrolls")
    run("OnClick", "LeftButton"); run("OnMouseWheel", 1); eq(ns.db.wheelKey, "SHIFT-MOUSEWHEELUP")
    run("OnClick", "LeftButton"); run("OnClick", "Button4"); eq(ns.db.wheelKey, "SHIFT-BUTTON4")
    run("OnClick", "LeftButton"); run("OnShow"); run("OnKeyDown", "G"); eq(ns.db.wheelKey, "SHIFT-BUTTON4")
    run("OnClick", "RightButton"); eq(ns.db.wheelKey, nil)
end)

test("every language has every key, with the same placeholders", function()
    Fake({})
    W.CheckLocales(Load())
end)

W.finish()
