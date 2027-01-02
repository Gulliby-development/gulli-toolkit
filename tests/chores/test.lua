local FakeApi = dofile("tests/fakeapis.lua")
-- Run from the repository root: lua5.1 tests/chores/test.lua
local W = dofile("tests/chores/wow.lua")
local test, eq = W.test, W.eq

local function has(tasks, key)
    for _, t in ipairs(tasks) do if t.key == key then return t end end
end

test("every language has every text", function()
    Fake({})
    W.CheckLocales(Load())
end)

test("a fresh character has nothing to do and counts its trainer as visited", function()
    Fake({ level = 20 })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    local c = ns.db.chars[ns.CharKey()]
    eq(c.trainer, 20)
    eq(#ns.Tasks(c), 0)
end)

test("a new even level asks for the trainer until the trainer window opens", function()
    Fake({ level = 20 })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    W.level = 21
    assert(not has(ns.Tasks(ns.Snapshot()), "TRAINER"), "an odd level brings no spells")
    W.level = 22
    local c = ns.Snapshot()
    assert(has(ns.Tasks(c), "TRAINER"))
    W.Fire("TRAINER_SHOW")
    assert(not has(ns.Tasks(ns.Snapshot()), "TRAINER"))
end)

test("mail, low durability and full bags show up", function()
    Fake({})
    local ns = Load()
    W.char.mail, W.char.free, W.char.durability = true, 1, { 80, 20 }
    local tasks = ns.Tasks(ns.Snapshot())
    assert(has(tasks, "MAIL"))
    eq(has(tasks, "REPAIR").text, "Repair: gear at 20%")
    eq(has(tasks, "BAGS").text, "Free bag slots: 1")
end)

test("rested XP grows offline and is full after enough days in an inn", function()
    Fake({ level = 30 })
    local ns = Load()
    W.char.rested, W.char.resting = 500, true -- half a level
    local c = ns.Snapshot()
    eq(ns.RestedNow(c, W.now), 0.5)
    assert(not has(ns.Tasks(c, W.now), "RESTED"))
    local full = W.now + 8 * 3600 * 20 -- one level more needs 20 x 8 hours
    eq(ns.RestedNow(c, full), 1.5)
    assert(has(ns.Tasks(c, full), "RESTED"))
    -- Outside an inn it grows four times slower.
    c.resting = false
    eq(ns.RestedNow(c, full), 0.5 + 0.25)
end)

test("no rested task at the top level", function()
    Fake({ level = 60 })
    local ns = Load()
    W.char.rested = 1500
    assert(not has(ns.Tasks(ns.Snapshot(), W.now + 86400 * 30), "RESTED"))
end)

test("a crafting cooldown is saved as real time and is ready later", function()
    Fake({ now = 50000 })
    local ns = Load()
    W.char.spells[18560] = true
    W.char.cooldowns[18560] = { 50000 - 3600, 4 * 86400 } -- started an hour ago, 4 days long
    local c = ns.Snapshot()
    local ready = 50000 - 3600 + 4 * 86400
    eq(c.cooldowns.CD_MOONCLOTH, ready)
    assert(not has(ns.Tasks(c, W.now), "CD"))
    eq(ns.NextReady(c, W.now), ready)
    eq(has(ns.Tasks(c, ready), "CD").text, "Mooncloth is ready")
    eq(ns.NextReady(c, ready), nil)
end)

test("a cooldown is tracked once the game, its running cooldown or the window says it is learned", function()
    Fake({})
    local ns = Load()
    eq(ns.Snapshot().cooldowns.CD_MOONCLOTH, nil)
    W.char.cooldowns[18560] = { W.now, 86400 } -- a cooldown that runs proves the recipe is learned
    eq(ns.Snapshot().cooldowns.CD_MOONCLOTH, W.now + 86400)
    W.char.cooldowns[18560] = nil
    eq(ns.Snapshot().cooldowns.CD_MOONCLOTH, W.now, "and stays known once it ran")
    W.char.items[15846] = 1 -- the Salt Shaker is tracked while it is in the bags
    local texts = {}
    for _, t in ipairs(ns.Tasks(ns.Snapshot())) do texts[t.text] = true end
    assert(texts["Salt Shaker is ready"])
end)
test("pointing at the Salt Shaker puts a wrong count right, saved and shown", function()
    Fake({ now = 50000 })
    local ns = Load()
    W.char.items[15846] = 1
    W.char.cooldowns[15846] = { 50000 - 3600, 3 * 86400 }
    local ready = 50000 - 3600 + 3 * 86400
    eq(ns.Snapshot().cooldowns.CD_SALT, ready)
    local c = ns.db.chars[ns.CharKey()]
    c.cooldowns.CD_SALT = 50000 -- a wrong count: "ready"
    local drawn = 0
    ns.Refresh = function() drawn = drawn + 1 end
    eq(ns.TipSync("item", 15846), nil, "no line of its own")
    eq(c.cooldowns.CD_SALT, ready, "the game's cooldown wins")
    eq(drawn, 1, "the window shows it at once")
    c.cooldowns.CD_SALT = 1
    ns.TipSync("item", 15846)
    eq(c.cooldowns.CD_SALT, 1, "at most once a second")
    W.now = W.now + 2
    ns.TipSync("item", 6948) -- another item reads nothing
    eq(c.cooldowns.CD_SALT, 1)
    ns.TipSync("item", 15846)
    eq(c.cooldowns.CD_SALT, ready)
    -- a secret id, and a paused module, are left alone
    W.now = W.now + 2
    eq(ns.TipSync("item", W.SECRET), nil)
    ns.paused = true
    c.cooldowns.CD_SALT = 1
    ns.TipSync("item", 15846)
    eq(c.cooldowns.CD_SALT, 1)
    ns.paused = false
end)

test("the Salt Shaker in the bank keeps its cooldown; used, the snapshot reads it", function()
    Fake({ now = 50000 })
    local ns = Load()
    W.char.items[15846] = 1
    W.char.cooldowns[15846] = { 50000, 3 * 86400 }
    eq(ns.Snapshot().cooldowns.CD_SALT, 50000 + 3 * 86400)
    W.char.items[15846], W.char.banked = nil, { [15846] = 1 }
    W.char.cooldowns[15846] = nil -- the game tells nothing about the bank
    eq(ns.Snapshot().cooldowns.CD_SALT, 50000 + 3 * 86400, "kept while it is in the bank")
    W.char.banked = nil
    eq(ns.Snapshot().cooldowns.CD_SALT, nil, "gone with the item")
    eq(ns.OnCast(19566), true, "its use is a cooldown cast")
    eq(ns.OnCast(12345), false)
end)

test("the transmutes share one cooldown: after Arcanite the group waits two days", function()
    Fake({ now = 50000 })
    local ns = Load()
    W.char.profs = { { "Alchemy", 300, 300, "a", 171 } }
    W.char.spells[17187], W.char.spells[17559] = true, true -- Arcanite, Air to Fire
    W.char.items[6948] = 1
    ns.Snapshot()
    eq(ns.OnCast(17187), true)
    -- the game shows the shared cooldown on both spells
    W.char.cooldowns[17187] = { 50000, 2 * 86400 }
    W.char.cooldowns[17559] = { 50000, 2 * 86400 }
    eq(ns.Snapshot().cooldowns.CD_TRANSMUTE, 50000 + 2 * 86400, "not cut to the one day of Air to Fire")
    -- a client that shows no spell cooldown: the craft's note still holds the group
    W.char.cooldowns[17187], W.char.cooldowns[17559] = nil, nil
    eq(ns.Snapshot().cooldowns.CD_TRANSMUTE, 50000 + 2 * 86400)
end)

test("the game's running cooldown puts a craft's count right", function()
    Fake({ now = 50000 })
    local ns = Load()
    W.char.spells[18560] = true
    W.char.items[6948] = 1
    ns.Snapshot()
    eq(ns.OnCast(18560), true) -- our table says four days
    local c = ns.db.chars[ns.CharKey()]
    eq(c.cdTrade[18560], 50000 + 4 * 86400)
    W.char.cooldowns[18560] = { 50000, 3 * 86400 } -- the game says three
    c = ns.Snapshot()
    eq(c.cooldowns.CD_MOONCLOTH, 50000 + 3 * 86400)
    eq(c.cdTrade[18560], 50000 + 3 * 86400, "the note follows the game")
    -- pointing at the spell reads it again too
    W.now = W.now + 5
    c.cooldowns.CD_MOONCLOTH = 1
    ns.TipSync("spell", 18560)
    eq(c.cooldowns.CD_MOONCLOTH, 50000 + 3 * 86400)
end)

test("a start past the game's clock wrapped, and time left never passes the cooldown", function()
    Fake({ now = 50000 })
    local ns = Load()
    W.char.spells[18560] = true
    -- the game gave the start 2^32 ms ahead: it really began an hour ago
    W.char.cooldowns[18560] = { 50000 + 4294967.296 - 3600, 4 * 86400 }
    eq(ns.Snapshot().cooldowns.CD_MOONCLOTH, 50000 - 3600 + 4 * 86400)
    W.char.cooldowns[18560] = { 50000, 60 * 86400 } -- a duration longer than Mooncloth's
    eq(ns.Snapshot().cooldowns.CD_MOONCLOTH, 50000 + 4 * 86400)
    W.char.items[6948] = 1
    W.char.cooldowns[6948] = { 50000 + 4294967.296 - 600, 1800 }
    eq(ns.Snapshot().hearth, 50000 + 1200, "the hearthstone wraps the same way")
end)

test("a cooldown that began before the computer started still runs after a relog", function()
    -- the PC is up an hour; the Salt Shaker (3 days) was used 27 hours ago, before it started
    Fake({ now = 500000 })
    W.boot = 500000 - 3600
    local ns = Load()
    W.char.items[15846] = 1
    local start = 3600 - 27 * 3600
    W.char.cooldowns[15846] = { start, 3 * 86400 }
    eq(ns.Snapshot().cooldowns.CD_SALT, 500000 + 45 * 3600, "a start below 0 runs")
    W.char.cooldowns[15846] = { start + 4294967.296, 3 * 86400 }
    eq(ns.Snapshot().cooldowns.CD_SALT, 500000 + 45 * 3600, "a wrapped start below 0 runs")
    W.char.spells[18560] = true
    W.char.cooldowns[18560] = { 3600 - 86400 + 4294967.296, 4 * 86400 }
    eq(ns.Snapshot().cooldowns.CD_MOONCLOTH, 500000 + 3 * 86400, "a spell the same way")
    W.char.cooldowns[15846] = { 0, 0 }
    local c = ns.Snapshot()
    assert(c.cooldowns.CD_SALT <= 500000, "a start of 0 is ready")
end)

test("cooldowns of 50 days saved by 1.14.0 are dropped once", function()
    Fake({ name = "Me", now = 50000, db = { chars = {
        ["Alt-Realm"] = { name = "Alt", level = 54, t = 40000, cdSpells = { [18560] = true },
                          cooldowns = { CD_MOONCLOTH = 40000 + 51 * 86400, CD_HIDE = 40000 + 3600 },
                          cdProf = { CD_MOONCLOTH = "Tailoring" }, cdTrade = { [18560] = 40000 + 51 * 86400 },
                          hearth = 40000 + 50 * 86400 },
    } } })
    local ns = Load()
    local c = ns.db.chars["Alt-Realm"]
    eq(c.cooldowns.CD_MOONCLOTH, nil); eq(c.cdProf.CD_MOONCLOTH, nil); eq(c.cdTrade[18560], nil)
    eq(c.cooldowns.CD_HIDE, 40000 + 3600, "a cooldown that can be stays")
    eq(c.cdSpells[18560], true, "the recipe stays learned"); eq(c.hearth, 40000); eq(ns.db.cdFix, 1)
    c.cooldowns.CD_MOONCLOTH = 40000 + 51 * 86400
    ns.FixCooldowns()
    eq(c.cooldowns.CD_MOONCLOTH, 40000 + 51 * 86400, "only once")
    eq(ns.Tone("cd", 40000), nil, "a cooldown that runs has no state colour")
    eq(ns.Tone("cd", 0), "GOOD"); eq(ns.Tone("cd", math.huge), nil)
end)

test("login prints what waits on the other characters", function()
    Fake({ name = "Me", db = { chars = {
        ["Alt-Realm"] = { name = "Alt", level = 30, t = 1000, trainer = 30, mail = true, cooldowns = {} },
        ["Done-Realm"] = { name = "Done", level = 60, maxLevel = true, t = 1000, cooldowns = {} },
    } } })
    local ns = Load()
    local feed = {}
    GulliToolkit = { Notify = function(key, text) feed[#feed + 1] = key .. ":" .. text end }
    W.Fire("PLAYER_ENTERING_WORLD")
    local last = W.printed[#W.printed]
    assert(last:find("Alt: You have mail", 1, true), last)
    assert(not last:find("Done", 1, true))
    eq(#feed, 1)
end)

test("the list puts this character first and a hidden one stays to show again", function()
    Fake({ name = "Me", level = 10, db = { chars = {
        ["Alt-Realm"] = { name = "Alt", level = 50, t = 1000, cooldowns = {} },
    } } })
    local ns = Load()
    ns.Snapshot()
    local list = ns.Chars()
    eq(list[1].key, "Player-1-Me")
    eq(list[2].key, "Alt-Realm")
    ns.Toggle()
    ns.SetHidden("Alt-Realm", true)
    eq(#ns.Chars(), 1)
    eq(ns.Chars(true)[2].hidden, true, "a hidden one stays in the full list")
    ns.SetHidden("Alt-Realm", false)
    eq(#ns.Chars(), 2)
end)

test("time spans read in days, hours and minutes", function()
    Fake({})
    local ns = Load()
    eq(ns.Span(2 * 86400 + 5), "2 d")
    eq(ns.Span(3 * 3600 + 59), "3 h")
    eq(ns.Span(20), "1 min")
end)

test("tasks are coloured by how urgent they are", function()
    Fake({})
    local ns = Load()
    local S = ns.Skin
    eq(ns.TaskColor("REPAIR"), S.BAD); eq(ns.TaskColor("BAGS"), S.BAD)
    eq(ns.TaskColor("CD"), S.GOOD); eq(ns.TaskColor("RESTED"), S.GOOD)
    eq(ns.TaskColor("MAIL"), S.TEXT)
end)

test("the shared skin colours levels like the quest log and items by quality", function()
    Fake({ level = 30 })
    local ns = Load()
    local S = ns.Skin
    GetQuestDifficultyColor = nil
    eq(S.LevelColor(36)[2], 0.1, "red"); eq(S.LevelColor(33)[2], 0.5, "orange")
    eq(S.LevelColor(29)[2], 1, "yellow"); eq(S.LevelColor(24)[2], 0.75, "green")
    eq(S.LevelColor(20)[1], 0.5, "grey")
    eq(S.LevelColor(nil), S.MUTED)
    GetQuestDifficultyColor = function() return { r = 0.1, g = 0.2, b = 0.3 } end
    eq(S.LevelColor(30)[1], 0.1, "the game's rule wins")
    eq(S.LevelColor(24)[2], 0.75, "but the client's gray comes too early on WoW Forever: green is ours")
    GetQuestDifficultyColor = nil
    eq(S.QualityHex(0), "|cff9d9d9d"); eq(S.QualityHex(4), "|cffa335ee"); eq(S.QualityHex(nil), "|cffffffff")
end)

test("mail with items that runs out soon is a task, and COD letters are counted", function()
    Fake({})
    local ns = Load()
    W.char.inbox = { { 0, 0, 29, 0 }, { 0, 0, 2.5, 1 }, { 500, 0, 10, 0 }, { 0, 300, 20, 1 } }
    local c = ns.ReadMail()
    eq(c.mailItems, 3)
    eq(c.cod, 1)
    eq(c.mailUntil, W.now + math.floor(2.5 * 86400))
    eq(has(ns.Tasks(c), "EXPIRE").text, "Mail runs out in 2 d")
    eq(ns.Tasks(c)[1].key, "EXPIRE", "the most urgent first")
    ns.SetPref("mailDays", 2)
    assert(not has(ns.Tasks(c), "EXPIRE"))
    -- The snapshot keeps what only the mailbox shows.
    eq(ns.Snapshot().mailUntil, c.mailUntil)
    W.char.inbox = {}
    eq(ns.ReadMail().mailUntil, nil)
end)

test("each task has a switch and the limits are settings", function()
    Fake({})
    local ns = Load()
    W.char.mail, W.char.free, W.char.durability = true, 4, { 45 }
    local c = ns.Snapshot()
    assert(has(ns.Tasks(c), "MAIL"))
    ns.SetTask("MAIL", false)
    assert(not has(ns.Tasks(c), "MAIL"))
    assert(not has(ns.Tasks(c), "REPAIR"))
    ns.SetPref("repairAt", 50)
    assert(has(ns.Tasks(c), "REPAIR"))
    assert(not has(ns.Tasks(c), "BAGS"))
    ns.SetPref("bagsAt", 4)
    assert(has(ns.Tasks(c), "BAGS"))
    ns.Reset()
    assert(has(ns.Tasks(c), "MAIL"))
    eq(ns.db.repairAt, 30)
end)

test("rested XP says when it is full", function()
    Fake({ level = 30 })
    local ns = Load()
    W.char.rested, W.char.resting = 1000, true -- one level, half a level to go
    local c = ns.Snapshot()
    eq(ns.RestedFullIn(c, W.now), 10 * 8 * 3600)
    eq(ns.RestedFullIn(c, W.now + 10 * 8 * 3600), 0)
    c.maxLevel = true
    eq(ns.RestedFullIn(c, W.now), nil)
end)

test("Legacy's Well Rested makes rested XP grow faster and hold more, per character", function()
    local WELL = 1225478
    local function near(a, b, msg) assert(math.abs(a - b) < 1e-6, (msg or "") .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end
    Fake({ level = 30, now = 100000, db = { chars = {
        ["Alt-Realm"] = { name = "Alt", level = 20, t = 100000, rested = 0, resting = true, wellRested = 5 },
    } } })
    local ns = Load()
    W.char.rested, W.char.resting = 1000, true -- one level
    -- without the talent: as before, no mark on the tile
    local c = ns.Snapshot()
    eq(c.wellRested, nil)
    eq(ns.RestedMax(c), 1.5)
    eq(ns.RestedLabel(c), ns.L.TILE_RESTED)
    eq(select(2, ns.RestedLabel(c)), nil)
    -- 5/5 in the tree: 20% faster and a cap of 180%
    W.char.talents = { [WELL] = 5 }
    W.Fire("TRAIT_CONFIG_UPDATED")
    c = ns.Snapshot()
    eq(c.wellRested, 5)
    near(ns.RestedMax(c), 1.8, "cap")
    near(ns.RestedNow(c, W.now + 8 * 3600), 1 + 0.05 * 1.2, "faster")
    near(ns.RestedFullIn(c, W.now), 0.8 / (0.05 * 1.2) * 8 * 3600, "full later, at the higher cap")
    assert(not has(ns.Tasks(c, W.now + 20 * 8 * 3600 * 0.5 / 1.2 + 60), "RESTED"), "150% is no longer full")
    assert(has(ns.Tasks(c, W.now + 0.8 / 0.06 * 8 * 3600 + 60), "RESTED"))
    eq(ns.RestedLabel(c), ns.L.TILE_RESTED_BONUS:format(120))
    local _, line = ns.RestedLabel(c)
    eq(line, ns.L.TIP_WELL_RESTED:format(ns.L.WELL_RESTED, 5, 5, 20, 180))
    eq(ns.Tone("rested", 1.5, ns.RestedMax(c)), nil, "150% is not full with the talent")
    eq(ns.Tone("rested", 1.8, ns.RestedMax(c)), "GOOD")
    -- 2/5: 108%
    W.char.talents = { [WELL] = 2 }
    ns.ForgetTalents()
    c = ns.Snapshot()
    eq(ns.RestedLabel(c), ns.L.TILE_RESTED_BONUS:format(108))
    -- the game tells nothing: the rank read before stays; the spellbook alone never lowers it
    W.char.talents = nil
    ns.ForgetTalents()
    eq(ns.Snapshot().wellRested, 2)
    W.char.spells[WELL] = true
    ns.ForgetTalents()
    eq(ns.Snapshot().wellRested, 2)
    -- points taken back: the node has no rank
    W.char.spells[WELL] = nil
    W.char.talents = { [WELL] = 0 }
    ns.ForgetTalents()
    eq(ns.Snapshot().wellRested, 0)
    -- an offline alt keeps its own rank: its card and overview use it
    local alt = ns.db.chars["Alt-Realm"]
    near(ns.RestedMax(alt), 1.8, "alt cap")
    local info = ns.CardInfo(alt, "Alt-Realm", 100000)
    eq(info.restedLabel, ns.L.TILE_RESTED_BONUS:format(120))
    -- the tile says what it can hold, and the talent's percent shines as a buff
    eq(info.restedBuff, 120)
    assert(info.rested[1]:find(" / 180%", 1, true), "value with its cap: " .. info.rested[1])
    assert(info.restedTip:find(ns.L.TIP_RESTED_NOW:format(math.floor(ns.RestedNow(alt, 100000) * 100), 180), 1, true), "tip says the cap")
    local lit = ns.RestedLabelText(info.restedLabel, info.restedBuff)
    assert(lit:find(ns.Skin.Hex(ns.BUFF_COLOR) .. "120%|r", 1, true), "lit label: " .. lit)
    eq(ns.RestedLabelText(ns.L.TILE_RESTED, nil), ns.Skin.Upper(ns.L.TILE_RESTED))
    local row
    for _, r in ipairs(ns.Overview("name", false, 100000)) do if r.key == "Alt-Realm" then row = r end end
    near(row.restedMax, 1.8, "overview")
end)

test("bags, bank, hearthstone, professions, lockouts and played time are saved", function()
    Fake({})
    local ns = Load()
    W.char.bags[0] = { { 7, 5 }, { 7, 3 } }
    W.char.bank[-1] = { { 7, 10 } }
    W.char.bank[5] = { { 8, 1 } }
    W.char.items[6948] = 1
    W.char.cooldowns[6948] = { W.now - 600, 3600 }
    W.char.bind = "Goldshire"
    W.char.profs = { { "Tailoring", 75, 75 }, { "Cooking", 300, 300 } }
    W.char.saved = { { "Onyxia's Lair", 3 * 86400, true }, { "Old", 0, false } }
    local c = ns.Snapshot()
    eq(c.items[7], 8)
    eq(c.bank, nil, "the bank only at the bank")
    W.Fire("BANKFRAME_OPENED")
    c = ns.db.chars[ns.CharKey()]
    eq(c.bank[7], 10); eq(c.bank[8], 1)
    eq(ns.Snapshot().bank[7], 10, "the bank stays")
    c = ns.db.chars[ns.CharKey()]
    eq(c.hearth, W.now + 3000)
    eq(c.bind, "Goldshire")
    eq(#c.lockouts, 1)
    eq(has(ns.Tasks(c), "PROF").text, "Tailoring 75/75: learn the next rank")
    local tailoring
    for _, p in ipairs(c.profs) do if p.name == "Tailoring" then tailoring = p end end
    assert(tailoring.icon, "the profession keeps its icon")
    eq(has(ns.Tasks(c), "PROF").icon, tailoring.icon, "a full rank shows the profession's own icon")
    local info = ns.CardInfo(c, ns.CharKey(), W.now)
    eq(info.hearth[1], "50 min"); eq(info.hearth[3], "Goldshire")
    eq(#info.locks, 1, "the lockout is a chip, not a line")
    eq(info.locks[1].name, "Onyxia's Lair"); eq(info.locks[1].left, 3 * 86400)
    eq(info.locks[1].icon, "Interface\\Icons\\INV_Misc_Head_Dragon_01", "Onyxia shows her head")
    assert(not table.concat(info.extra, "\n"):find("Onyxia", 1, true), "no text line repeats it")
    eq(info.profs[1].full, true, "a full rank is marked for the trainer")
    -- Played time is asked without the chat lines.
    -- Played time is asked without the chat lines: the chat frames do not hear the answer.
    local lines = #W.printed
    ns.AskPlayed()
    eq(W.playedAsked, 1)
    eq(ChatFrame1:IsEventRegistered("TIME_PLAYED_MSG"), false, "the chat does not listen while we ask")
    W.Fire("TIME_PLAYED_MSG", 7200, 600)
    eq(ns.db.chars[ns.CharKey()].played, 7200)
    eq(#W.printed, lines, "nothing in chat")
    eq(rawget(_G, "ChatFrame_DisplayTimePlayed"), nil, "no global of ours is left behind")
    W.RunTimers()
    eq(ChatFrame1:IsEventRegistered("TIME_PLAYED_MSG"), true, "the chat listens again")
    -- the player's own /played shows as ever
    W.Fire("TIME_PLAYED_MSG", 7300, 700)
    eq(W.printed[#W.printed], "played shown", "the game's own line works again")
    eq(ns.db.chars[ns.CharKey()].played, 7300)
    -- the played character's time goes on from the answer
    eq(ns.Played(ns.db.chars[ns.CharKey()], ns.CharKey(), W.now + 100), 7400)
    eq(ns.Played({ played = 50, playedAt = 1 }, "Alt-Realm", W.now + 100), 50, "an alt's stands still")
end)

test("no answer about the played time: the chat listens again after a while", function()
    Fake({})
    local ns = Load()
    ns.Snapshot()
    ns.AskPlayed()
    ns.AskPlayed()
    eq(W.playedAsked, 1, "one question at a time")
    eq(ChatFrame1:IsEventRegistered("TIME_PLAYED_MSG"), false)
    W.RunTimers()
    eq(ChatFrame1:IsEventRegistered("TIME_PLAYED_MSG"), true)
end)

test("profession skill comes from Gulli Craft Profit when the game has no API", function()
    Fake({})
    local ns = Load()
    GetProfessions = nil
    FakeApi.CraftProfit({ profs = { Leatherworking = { skill = 150, cap = 150 } } })
    assert(has(ns.Tasks(ns.Snapshot()), "PROF"))
end)

test("alerts tell a cooldown or full rested XP once, not what was ready at login", function()
    Fake({ name = "Me", db = { soonMin = 0, chars = {
        ["Alt-Realm"] = { name = "Alt", level = 30, t = 1000, trainer = 30, cooldowns = { CD_MOONCLOTH = 100500 } },
    } } })
    local ns = Load()
    local feed, cards = {}, {}
    GulliToolkit = { Notify = function(key, text) feed[#feed + 1] = text end }
    ns.ShowAlert = function(list) cards[#cards + 1] = list end
    W.Fire("PLAYER_ENTERING_WORLD")
    eq(#ns.CheckAlerts(W.now), 0, "nothing new yet")
    local out = ns.CheckAlerts(100500)
    eq(#out, 1)
    eq(out[1].text, "Alt: Mooncloth is ready")
    eq(feed[#feed], "Alt: Mooncloth is ready")
    eq(#cards, 1, "a notice card")
    eq(W.sounds, 1, "a sound")
    eq(#ns.CheckAlerts(100600), 0, "told once")
    -- each switch stops its own part
    ns.SetPref("alerts", false); ns.SetPref("toast", false); ns.SetPref("sound", false)
    ns.db.chars["Alt-Realm"].cooldowns.CD_MOONCLOTH = 200000
    local n = #feed
    eq(#ns.CheckAlerts(200001), 1)
    eq(#feed, n, "no chat line")
    eq(#cards, 1, "no card")
    eq(W.sounds, 1, "no sound")
    ns.SetPref("alerts", true)
    -- Rested XP that becomes full.
    local alt = ns.db.chars["Alt-Realm"]
    alt.rested, alt.resting, alt.t = 1.4, true, 200001
    eq(#ns.CheckAlerts(200001), 0)
    eq(ns.CheckAlerts(200001 + 3 * 8 * 3600)[1].text, "Alt: Rested XP is full")
end)

test("a notice card comes no more often than the pause the player set, and what waits comes in one card", function()
    local function boot(db)
        db.chars = db.chars or {
            ["Alt-Realm"] = { name = "Alt", class = "MAGE", level = 30, t = 1000, trainer = 30,
                              cooldowns = { CD_MOONCLOTH = 200000, CD_SALT = 200300 } },
        }
        Fake({ name = "Me", db = db })
        local ns = Load()
        local cards, sounds, lines = {}, 0, 0
        ns.ShowAlert = function(list)
            local copy = {}
            for i, n in ipairs(list) do copy[i] = n end
            cards[#cards + 1] = copy
        end
        PlaySound = function() sounds = sounds + 1 end
        GulliToolkit = { Notify = function() lines = lines + 1 end }
        W.Fire("PLAYER_ENTERING_WORLD")
        ns.CheckAlerts(100000, true)
        return ns, cards, function() return sounds end, function() return lines end
    end
    -- The default: a quarter of an hour.
    local ns, cards, sounds, lines = boot({ soonMin = 0 })
    local L = ns.L
    eq(ns.DEFAULTS.cardGap, 15)
    eq(ns.Gap(), 15 * 60)
    eq(#ns.CheckAlerts(200000), 1, "Mooncloth is ready")
    eq(#cards, 1, "the first notice has its card at once")
    eq(sounds(), 1)
    eq(#ns.CheckAlerts(200300), 1, "Salt is ready five minutes later: told")
    eq(lines(), 2, "its chat line and the hub's Recent come at once")
    eq(#cards, 1, "but no second card inside the pause")
    eq(sounds(), 1, "and no sound")
    eq(#ns.CheckAlerts(200600), 0)
    eq(#cards, 1)
    eq(#ns.CheckAlerts(200899), 0)
    eq(#cards, 1, "a second before the pause is over")
    eq(#ns.CheckAlerts(200900), 0, "nothing new is told")
    eq(#cards, 2, "the notice that waited has its card once the pause is over")
    eq(cards[2][1].key, "CD_SALT")
    eq(sounds(), 2)
    eq(lines(), 2, "and is not said in chat again")
    eq(#ns.CheckAlerts(202000), 0)
    eq(#cards, 2, "a card is shown once")

    -- What waits is read again when its card comes.
    ns, cards = boot({ soonMin = 15, cardGap = 30, cdFix = true, chars = {
        ["Alt-Realm"] = { name = "Alt", class = "MAGE", level = 30, t = 1000, trainer = 30,
                          cooldowns = { CD_MOONCLOTH = 300000, CD_SALT = 301500, CD_HIDE = 300060 } },
    } })
    L = ns.L
    local c = ns.db.chars["Alt-Realm"]
    eq(#ns.CheckAlerts(300000 - 900), 1, "Mooncloth is ready soon")
    eq(#cards, 1)
    eq(#ns.CheckAlerts(300000 - 840), 1, "the hide is ready soon: waits")
    eq(#ns.CheckAlerts(300000), 1, "Mooncloth is ready: waits")
    eq(#ns.CheckAlerts(300060), 1, "the hide is ready: waits")
    eq(#ns.CheckAlerts(300600), 1, "Salt is ready soon: waits")
    eq(#cards, 1)
    eq(#ns.held, 4)
    c.cooldowns.CD_MOONCLOTH = 300000 + 4 * 86400 -- crafted on that character meanwhile
    eq(#ns.CheckAlerts(300900), 0)
    eq(#cards, 2, "half an hour after the first card")
    local got = {}
    for _, n in ipairs(cards[2]) do got[#got + 1] = n.key .. (n.soon and ":soon" or "") end
    eq(table.concat(got, " "), "CD_HIDE CD_SALT:soon",
       "a cooldown used meanwhile and a warning whose cooldown is ready are left out, the ready one first")
    eq(cards[2][2].what, L.SOON:format(L.CRAFT_SALT, L.MINUTES:format(10)), "the time left is counted again")
    eq(cards[2][2].text, L.ALERT:format("Alt", cards[2][2].what))
    eq(#ns.held, 0)

    -- No pause: every notice has its card.
    ns, cards = boot({ soonMin = 0, cardGap = 0 })
    eq(ns.Gap(), 0)
    ns.CheckAlerts(200000)
    ns.CheckAlerts(200300)
    eq(#cards, 2)

    -- The longest pause is four hours.
    ns, cards = boot({ soonMin = 0, cardGap = 240 })
    eq(ns.GAPS[#ns.GAPS], 240)
    ns.CheckAlerts(200000)
    ns.CheckAlerts(200300)
    ns.CheckAlerts(200000 + 4 * 3600 - 60)
    eq(#cards, 1)
    ns.CheckAlerts(200000 + 4 * 3600)
    eq(#cards, 2)
    ns.db.cardGap = 100000
    eq(ns.Gap(), 240 * 60, "never longer than the list's last")

    -- The settings' example comes at once and leaves the pause and what waits alone.
    ns, cards = boot({ soonMin = 0 })
    ns.CheckAlerts(200000)
    ns.CheckAlerts(200300)
    local at = ns.db.cardAt
    ns.TestAlert()
    eq(#cards, 2)
    eq(cards[2][1].test, true)
    eq(ns.db.cardAt, at)
    eq(#ns.held, 1)
    -- With the telling switched off, or the module paused, nothing waits for later.
    ns.db.notify = false
    ns.CheckAlerts(200400)
    eq(ns.held, nil)
    ns.db.notify = true
    ns.Tell({ { text = "x", key = "X" } }, nil, 200500)
    eq(#ns.held, 1)
    ns.Pause(true)
    eq(ns.held, nil)
    ns.Pause(false)
    -- A clock that went back never holds a card for ever.
    ns.db.cardAt = 900000
    ns.Tell({ { text = "y", key = "Y" } }, nil, 200600)
    eq(#cards, 3)

    -- The list of the settings, in every language.
    for _, loc in ipairs({ "enUS", "deDE", "ruRU", "zhCN", "plPL", "frFR", "esES", "ptBR" }) do
        Fake({ name = "Me", locale = loc })
        local n = Load()
        eq(n.GapText(0), n.L.GAP_NONE, loc)
        eq(n.GapText(15), n.L.MINUTES:format(15), loc)
        eq(n.GapText(60), n.L.HOURS:format(1), loc)
        eq(n.GapText(240), n.L.HOURS:format(4), loc)
        local has
        for _, v in ipairs(n.GAPS) do has = has or v == n.DEFAULTS.cardGap end
        eq(has, true, "the default is one of the list")
    end
    PlaySound, GulliToolkit = nil, nil
end)

test("the notice card says who on top and what and when under it, so the time is never cut", function()
    local function plain(text) return (tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")) end
    for _, loc in ipairs({ "enUS", "deDE", "ruRU", "zhCN", "plPL", "frFR", "esES", "ptBR" }) do
        Fake({ name = "Me", locale = loc, db = { soonMin = 120, chars = {
            ["Alt-Realm"] = { name = "Alt", class = "MAGE", level = 30, t = 1000, trainer = 30,
                              cooldowns = { CD_MOONCLOTH = 200000, CD_SALT = 190000 }, mailUntil = 200000 + 3600 },
        } } })
        local ns = Load()
        local L, S = ns.L, ns.Skin
        local shown
        S.Toast = function(o) shown = o end
        W.Fire("PLAYER_ENTERING_WORLD")
        ns.CheckAlerts(100000, true)
        local out = ns.CheckAlerts(200000 - 89 * 60)
        eq(#out, 3, loc .. ": mail, a ready cooldown, one ready soon")
        for _, n in ipairs(out) do
            eq(n.who, "Alt", loc)
            eq(n.text, L.ALERT:format(n.who, n.what), loc .. ": the chat line is who and what together")
        end
        local soon = out[3]
        eq(soon.soon, true)
        eq(soon.what, L.SOON:format(L.CRAFT_MOONCLOTH, L.HOURS:format(1) .. " " .. L.MINUTES:format(29)), loc)
        -- The card: the name alone in the one-line title, the sentence with the time under it.
        ns.ShowAlert({ soon })
        eq(plain(shown.title), "Alt", loc)
        eq(plain(shown.text), soon.what, loc)
        eq(shown.kind, "warn")
        ns.ShowAlert(out)
        eq(plain(shown.text), out[1].what, loc .. ": the most pressing one")
        eq(plain(shown.title):find(L.TOAST_MORE:format(2), 1, true) ~= nil, true, loc .. ": the others are counted beside the name")
        eq(plain(shown.title):find("Alt", 1, true), 1)
        for _, n in ipairs(out) do
            local title, text, more = ns.AlertCard({ n })
            eq(title, "Alt"); eq(text, n.what); eq(more, nil)
        end
    end
    local ns = Load()
    local L = ns.L
    -- A notice without who and what keeps its text as the title.
    local title, text, more = ns.AlertCard({ { text = "x" }, { text = "y" } })
    eq(title, "x"); eq(text, nil); eq(more, L.TOAST_MORE:format(1))
    eq(ns.AlertCard({}), nil)
    eq(ns.SpanExact(14 * 60), L.MINUTES:format(14))
    eq(ns.SpanExact(3600), L.HOURS:format(1))
    eq(ns.SpanExact(89 * 60), L.HOURS:format(1) .. " " .. L.MINUTES:format(29))
    eq(ns.SpanExact(2 * 86400 + 5), L.DAYS:format(2))
    -- The Test button's notice has both parts too.
    local shown
    ns.Skin.Toast = function(o) shown = o end
    ns.TestAlert()
    eq(plain(shown.text), L.CD_TRANSMUTE)
    eq(plain(shown.title):find(L.CD_TRANSMUTE, 1, true), nil, "the title is the name alone")
end)

test("a cooldown is told once more some minutes before it is ready", function()
    Fake({ name = "Me", db = { chars = {
        ["Alt-Realm"] = { name = "Alt", level = 30, t = 1000, trainer = 30, cooldowns = { CD_MOONCLOTH = 200000 } },
    } } })
    local ns = Load()
    ns.ShowAlert = function() end
    W.Fire("PLAYER_ENTERING_WORLD")
    eq(ns.Pref("soonMin"), 15, "on at first")
    eq(#ns.CheckAlerts(200000 - 20 * 60), 0, "too early")
    local out = ns.CheckAlerts(200000 - 10 * 60)
    eq(#out, 1)
    eq(out[1].soon, true)
    eq(out[1].text, "Alt: Mooncloth is ready in 10 min")
    eq(#ns.CheckAlerts(200000 - 5 * 60), 0, "told once")
    eq(ns.CheckAlerts(200000)[1].soon, nil, "then when it is ready")
    ns.SetPref("soonMin", 0)
    ns.db.chars["Alt-Realm"].cooldowns.CD_MOONCLOTH = 300000
    eq(#ns.CheckAlerts(300000 - 60), 0, "off")
end)

test("alerts can be switched off per cooldown, per character, and come from hidden ones on request", function()
    Fake({ name = "Me", db = { soonMin = 0, chars = {
        ["Alt-Realm"] = { name = "Alt", level = 30, t = 1000, trainer = 30, cooldowns = { CD_MOONCLOTH = 150000, CD_TRANSMUTE = 150000 } },
        ["Bank-Realm"] = { name = "Bank", level = 5, t = 1000, trainer = 5, cooldowns = { CD_SALT = 150000 } },
    } } })
    local ns = Load()
    ns.ShowAlert = function() end
    W.Fire("PLAYER_ENTERING_WORLD")
    ns.SetMute("Alt-Realm", "CD_TRANSMUTE", true)
    ns.SetHidden("Bank-Realm", true)
    local out = ns.CheckAlerts(150000)
    eq(#out, 1, "the muted one and the hidden character stay quiet")
    eq(out[1].key, "CD_MOONCLOTH")
    eq(#ns.ReadyNow(150000), 1)
    -- hidden characters too
    ns.SetPref("hiddenAlerts", true)
    ns.db.chars["Bank-Realm"].cooldowns.CD_SALT = 160000
    eq(ns.CheckAlerts(160000)[1].charKey, "Bank-Realm")
    -- a whole character
    ns.SetQuiet("Alt-Realm", true)
    ns.db.chars["Alt-Realm"].cooldowns.CD_MOONCLOTH = 170000
    eq(#ns.CheckAlerts(170000), 0)
    eq(ns.AlertsOn("Alt-Realm"), false)
    ns.SetQuiet("Alt-Realm", false)
    ns.SetMute("Alt-Realm", "CD_TRANSMUTE", false)
    eq(#ns.ReadyNow(170000), 3)
end)

test("the minimap tooltip lines name what is ready and the next one", function()
    Fake({ name = "Me", db = { chars = {
        ["Alt-Realm"] = { name = "Alt", level = 30, t = 1000, trainer = 30, cooldowns = { CD_MOONCLOTH = 90000 } },
        ["Two-Realm"] = { name = "Two", level = 30, t = 1000, trainer = 30, cooldowns = { CD_TRANSMUTE = 100000 + 3 * 3600 } },
    } } })
    local ns = Load()
    local lines = ns.TipLines(100000)
    eq(lines[1].text, "Alt: Mooncloth is ready")
    eq(lines[1].color, "GOOD")
    eq(lines[2].text, "Next: Two in 3 h")
end)

test("the ready icon shows only with its switch on and something ready", function()
    Fake({ name = "Me", db = { chars = {
        ["Alt-Realm"] = { name = "Alt", level = 30, t = 1000, trainer = 30, cooldowns = { CD_MOONCLOTH = 200000 } },
    } } })
    local ns = Load()
    local before = #W.frames
    W.Fire("PLAYER_ENTERING_WORLD")
    eq(#W.frames, before, "no icon built while its switch is off")
    ns.SetPref("hud", true)
    ns.UpdateHud()
    eq(#W.frames, before, "nothing ready: still nothing built")
    W.now = 200000
    ns.UpdateHud()
    local f = ns.HudFrame()
    eq(f:IsShown(), true)
    ns.SetPref("hud", false)
    ns.UpdateHud()
    eq(f:IsShown(), false)
    ns.MoveHud(true)
    eq(f:IsShown(), true, "placeable in the Unlock mode")
    ns.MoveHud(false)
    eq(f:IsShown(), false)
end)

test("the own auctions wait while the game asks for the favorites, then are read once", function()
    Fake({})
    C_AuctionHouse.HasFavorites = function() return true end
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    W.Fire("AUCTION_HOUSE_SHOW")
    eq(W.auctionQueries, 0, "the game's favorites search goes first")
    W.RunTimers()
    eq(W.auctionQueries, 0, "still waiting")
    W.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    W.RunTimers()
    eq(W.auctionQueries, 1, "sent once the favorites came")
    W.RunTimers()
    eq(W.auctionQueries, 1, "and only once")
    -- a visit closed before the gate opened sends nothing
    W.Fire("AUCTION_HOUSE_CLOSED")
    W.Fire("AUCTION_HOUSE_SHOW")
    W.Fire("AUCTION_HOUSE_CLOSED")
    W.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    W.RunTimers()
    eq(W.auctionQueries, 1)
end)

test("auctions: read at the auction house, and a task once the first one ended", function()
    Fake({})
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    W.Fire("AUCTION_HOUSE_SHOW")
    eq(W.auctionQueries, 1)
    W.char.auctions = { { status = 0, timeLeftSeconds = 7200, quantity = 1 }, { status = 0, timeLeftSeconds = 3600 },
                        { status = 1, quantity = 2, buyoutAmount = 500 } }
    W.Fire("OWNED_AUCTIONS_UPDATED")
    local c = ns.db.chars[ns.CharKey()]
    eq(c.auctions.active, 2)
    eq(c.auctions.sold, 1)
    eq(c.auctions.money, 1000)
    eq(c.auctions.ends, W.now + 3600)
    assert(not has(ns.Tasks(c, W.now), "AUCTION"))
    assert(has(ns.Tasks(c, W.now + 3600), "AUCTION"))
    -- a new snapshot keeps them
    eq(ns.Snapshot().auctions.active, 2)
    ns.SetTask("AUCTION", false)
    assert(not has(ns.Tasks(c, W.now + 3600), "AUCTION"), "the switch stops it")
end)

test("lockouts show as chips with their bosses and a picture, the soonest first", function()
    Fake({})
    local ns = Load()
    W.char.saved = {
        { "The Barrow Deeps", 2 * 86400, true, true, 8, 3, 9001 },
        { "Hyjal Summit", 86400, true, true, 5, 5, 9002 },
        { "Some Keep", 4 * 86400, true, false },
        { "Onyxia's Lair", 3 * 86400, true, true, 1, 0, 249 },
    }
    local c = ns.Snapshot()
    local info = ns.CardInfo(c, ns.CharKey(), W.now)
    eq(#info.locks, 4)
    eq(info.locks[1].name, "Hyjal Summit", "the one that resets first comes first")
    eq(info.locks[1].done, 5); eq(info.locks[1].of, 5)
    eq(info.locks[1].icon, "Interface\\Icons\\Spell_Nature_Tranquility")
    eq(info.locks[2].icon, "Interface\\Icons\\Spell_Shadow_Twilight")
    eq(info.locks[2].done, 3); eq(info.locks[2].of, 8)
    eq(info.locks[3].icon, "Interface\\Icons\\INV_Misc_Head_Dragon_01", "by the instance id")
    eq(info.locks[4].icon, "Interface\\Icons\\INV_Misc_Key_14", "an unknown one gets the key")
    eq(info.locks[4].of, nil, "no boss count when the game gives none")
    -- an old save without the new fields still shows
    c.lockouts = { { name = "Old Raid", til = W.now + 600 }, "broken" }
    info = ns.CardInfo(c, ns.CharKey(), W.now)
    eq(#info.locks, 1); eq(info.locks[1].name, "Old Raid")
    ns.Toggle()
end)

test("money earned this week, the item level and the reputations are saved", function()
    Fake({ name = "Me" })
    local ns = Load()
    W.char.weekLeft, W.char.ilvl = 2 * 86400, 57.6
    W.char.reps = { { 1, "Darnassus", 6, 9000, 21000, 12000 }, { 2, "Header", 4, 0, 0, 0, true } }
    local c = ns.Snapshot()
    eq(c.ilvl, 58)
    eq(ns.WeekGain(c), 0)
    W.char.money = 12345 + 50000
    eq(ns.WeekGain(ns.Snapshot()), 50000)
    -- the next week starts from the money then
    W.now, W.char.weekLeft = W.now + 3 * 86400, 6 * 86400
    eq(ns.WeekGain(ns.Snapshot()), 0)
    c = ns.db.chars[ns.CharKey()]
    eq(c.reps[1].n, "Darnassus")
    eq(c.reps[1].r, 6)
    eq(c.reps[1].v, 3000)
    eq(c.reps[2], nil, "a plain header is no faction")
    -- a faction the game does not list now keeps the last reading
    W.char.reps = {}
    eq(ns.Snapshot().reps[1].n, "Darnassus")
    eq(ns.Overview()[1].ilvl, 58)
end)

test("the reputation list puts the best standing first", function()
    Fake({ name = "Me", db = { chars = {
        ["Alt-Realm"] = { name = "Alt", level = 30, t = 1000, cooldowns = {},
            reps = { [1] = { n = "Darnassus", r = 8, v = 100, m = 1000 }, [3] = { n = "Booty Bay", r = 4, v = 0, m = 3000 } } },
    } } })
    local ns = Load()
    W.char.reps = { { 1, "Darnassus", 5, 3000, 9000, 4000 } }
    ns.Snapshot()
    local reps = ns.Reps()
    eq(reps[1].name, "Darnassus")
    eq(reps[1].best.charKey, "Alt-Realm")
    eq(#reps[1].all, 2)
    eq(reps[2].name, "Booty Bay")
end)

test("the login line can be switched off", function()
    Fake({ name = "Me", db = { login = false, chars = {
        ["Alt-Realm"] = { name = "Alt", level = 30, t = 1000, trainer = 30, mail = true, cooldowns = {} },
    } } })
    local ns = Load()
    eq(ns.LoginSummary(), nil)
end)

test("hidden characters and the realm and faction filters", function()
    Fake({ name = "Me", db = { chars = {
        ["Bank-Realm"] = { name = "Bank", level = 1, t = 1000, realm = "Realm", faction = "Alliance", mail = true, cooldowns = {} },
        ["Orc-Realm"] = { name = "Orc", level = 20, t = 1000, realm = "Realm", faction = "Horde", cooldowns = {} },
        ["Far-Other"] = { name = "Far", level = 30, t = 1000, realm = "Other", faction = "Alliance", money = 50000, cooldowns = {} },
    } } })
    local ns = Load()
    ns.Snapshot()
    eq(#ns.Chars(), 4)
    ns.SetHidden("Bank-Realm", true)
    eq(#ns.Chars(), 3)
    eq(#ns.Chars(true), 4)
    eq(ns.Chars(true)[4].key, "Bank-Realm", "hidden ones last")
    eq(ns.Summary(), "Nothing waits on your characters")
    eq(select(3, ns.Summary()).quiet, true, "nothing to do: a quiet tile for the hub")
    ns.SetHidden("Bank-Realm", false)
    eq(ns.Summary(), "1 tasks on 1 characters")
    ns.SetPref("filter", "realm")
    eq(#ns.Chars(), 3)
    ns.SetPref("filter", "faction")
    eq(#ns.Chars(), 3)
    ns.SetPref("filter", "all")
    local gold = ns.RealmGold()
    eq(gold[1].realm, "Other"); eq(gold[1].money, 50000)
    ns.SetNote("Orc-Realm", "  crafter  ")
    eq(ns.db.chars["Orc-Realm"].note, "crafter")
    ns.SetNote("Orc-Realm", "")
    eq(ns.db.chars["Orc-Realm"].note, nil)
end)

test("a realm shows as its region (EU, US, CH)", function()
    Fake({ name = "Me", db = { chars = {
        ["A-CAMWOW EU5 Realm 4 PvP"] = { name = "A", level = 50, t = 1000, realm = "CAMWOW EU5 Realm 4 PvP", money = 100, cooldowns = {} },
        ["B-CAMWOW EU3 Realm 1 PvE"] = { name = "B", level = 40, t = 1000, realm = "CAMWOW EU3 Realm 1 PvE", money = 200, cooldowns = {} },
        ["C-CAMWOW US1 Realm 2"] = { name = "C", level = 30, t = 1000, realm = "CAMWOW US1 Realm 2", money = 50, cooldowns = {} },
    } } })
    local ns = Load()
    eq(ns.Region("CAMWOW EU5 Realm 4 PvP"), "EU")
    eq(ns.Region("CAMWOW US1 Realm 2"), "US")
    eq(ns.Region("Forever CN2 Realm 1"), "CH")
    eq(ns.Region("Plain"), "Plain", "a realm without a region word shows as it is")
    eq(ns.Region(""), nil)
    local gold = ns.RealmGold()
    eq(#gold, 2, "two EU realms are one region")
    eq(gold[1].realm, "EU"); eq(gold[1].money, 300)
    eq(gold[2].realm, "US")
end)

test("the overview sorts by any column", function()
    Fake({ name = "Me", level = 10, db = { chars = {
        ["A-Realm"] = { name = "A", level = 50, t = 1000, money = 10, cooldowns = {} },
        ["B-Realm"] = { name = "B", level = 30, t = 1000, money = 900, cooldowns = {} },
    } } })
    local ns = Load()
    ns.Snapshot()
    eq(ns.Overview("name")[1].name, "A")
    eq(ns.Overview("level", true)[1].name, "A")
    eq(ns.Overview("money", true)[1].name, "Me")
    eq(ns.Overview("money")[1].name, "A")
end)

test("overview cells are coloured by state, money by coin", function()
    Fake({ name = "Me", level = 10 })
    local ns = Load()
    eq(ns.Tone("durability", 95), "GOOD"); eq(ns.Tone("durability", 60), "WARN"); eq(ns.Tone("durability", 20), "BAD")
    eq(ns.Tone("free", 14), "GOOD"); eq(ns.Tone("free", 8), "WARN"); eq(ns.Tone("free", 3), "BAD")
    ns.SetPref("bagsAt", 8)
    eq(ns.Tone("free", 8), "BAD", "the player's own bag limit")
    eq(ns.Tone("tasks", 2), nil); eq(ns.Tone("tasks", 4), "WARN"); eq(ns.Tone("tasks", 6), "BAD")
    eq(ns.Tone("rested", 1.5), "GOOD"); eq(ns.Tone("rested", 0), "MUTED"); eq(ns.Tone("cd", 0), "GOOD")
    local S = ns.Skin
    local m = S.MoneyText(284205)
    assert(m:find("28g", 1, true) and m:find("42s", 1, true) and not m:find("c|r", 1, true), m)
    assert(m:find(S.Hex(S.GOLD), 1, true), "gold in its colour")
    eq(S.MoneyText(0):find("0c", 1, true) ~= nil, true)
    eq(S.MoneyText(10000):find("s", 1, true), nil, "empty parts are left out")
end)

test("the window has five tabs and the hub gets a summary and options", function()
    Fake({ name = "Me" })
    local reg
    GulliToolkit = { Register = function(info) reg = info end }
    local ns = Load()
    eq(reg.key, "Chores")
    eq(#reg.options, 4)
    assert(reg.summary())
    reg.options[1].set(false)
    eq(ns.db.login, false)
    reg.options[3].set(false)
    eq(ns.TaskOn("EXPIRE"), false)
    reg.reset()
    eq(ns.db.login, true)
    eq(ns.TaskOn("EXPIRE"), true)
    ns.Toggle()
    ns.Window():GetScript("OnShow")()
    for i = 1, 5 do ns.Tabs():Select(i) end
    ns.Tabs():Select(3)
    ns.SortBy("money")
    ns.SortBy("money")
end)

test("an empty realm name never makes a second entry for one character", function()
    Fake({ db = { chars = {
        ["Tester-"] = { name = "Tester", level = 50, realm = "", t = 200, money = 5 },
        ["Tester-Realm"] = { name = "Tester", level = 49, realm = "Realm", t = 100, note = "bank" } },
        hidden = { ["Tester-"] = true },
        alerted = { ["Tester-:CD_MOONCLOTH"] = 300, ["Tester-Realm:CD_MOONCLOTH"] = 100 } } })
    GetRealmName = function() return "" end
    local ns = Load()
    eq(ns.db.chars["Tester-"], nil, "merged on load")
    eq(ns.db.chars["Tester-Realm"], nil, "the old name entry moved too")
    local c = ns.db.chars["Player-1-Tester"]
    eq(c.money, 5, "the newer snapshot wins")
    eq(c.note, "bank", "and keeps what only the older one had")
    eq(c.realm, "Realm")
    eq(ns.db.hidden["Player-1-Tester"], true)
    eq(ns.db.alerted["Player-1-Tester:CD_MOONCLOTH"], 300)
    eq(ns.db.alerted["Tester-:CD_MOONCLOTH"], nil)
    ns.Snapshot()
    eq(ns.db.chars["Tester-"], nil, "a snapshot without a realm keeps the saved realm")
    eq(ns.db.chars["Player-1-Tester"].realm, "Realm")
    eq(ns.Passes(ns.db.chars["Player-1-Tester"], "realm"), true)
end)

test("logging out keeps money, bags and cooldowns the game no longer tells", function()
    Fake({ level = 30 })
    local ns = Load()
    W.char.bags[0] = { { 7, 5 } }
    W.char.money, W.char.rested, W.char.durability = 4135346, 400, { 60, 90 }
    W.char.items[6948] = 1
    W.char.cooldowns[6948] = { W.now - 600, 3600 }
    W.char.bind = "Undercity"
    W.char.profs = { { "Tailoring", 300, 300, "icon", 197 } }
    W.char.spells[18560] = true
    W.char.cooldowns[18560] = { W.now - 600, 4 * 86400 }
    W.Fire("PLAYER_ENTERING_WORLD")
    local before = ns.Snapshot()
    eq(before.cooldowns.CD_MOONCLOTH, W.now - 600 + 4 * 86400)
    -- What the client gives at PLAYER_LOGOUT: nothing in the bags, no slots, no money.
    W.char.bags, W.char.free, W.char.money, W.char.rested = {}, 0, 0, 0
    W.char.durability, W.char.items, W.char.bind, W.char.profs = {}, {}, nil, nil
    W.char.cooldowns, W.char.spells = {}, {}
    W.now = W.now + 30
    W.Fire("PLAYER_LOGOUT")
    local c = ns.db.chars[ns.CharKey()]
    eq(c.money, 4135346, "money stays")
    eq(c.items[7], 5, "the bags stay")
    eq(c.free, 16); eq(c.durability, 60); eq(c.bind, "Undercity")
    eq(c.rested, 0.4); eq(c.t, before.t, "rested XP grows from the last good reading")
    eq(c.profs[1].name, "Tailoring")
    eq(c.hearth, before.hearth)
    eq(c.cooldowns.CD_MOONCLOTH, before.cooldowns.CD_MOONCLOTH, "a running cooldown never turns ready")
    eq(c.wkMoney, before.wkMoney)
end)

test("a character with no bag slot read is not loaded yet, but a broke one with bags is", function()
    Fake({})
    local ns = Load()
    W.char.money = 500
    eq(ns.Snapshot().money, 500)
    W.char.free, W.char.money = 0, 0
    eq(ns.Snapshot().money, 500, "no slots and no items: not loaded, keep it")
    W.char.free = 3
    eq(ns.Snapshot().money, 0, "bags are there: the money really is gone")
end)

test("a save with only an empty realm takes the realm every other character has", function()
    Fake({ db = { chars = {
        ["Bullet-"] = { name = "Bullet", level = 16, t = 200, money = 57417 },
        ["Hero-CAMWOW"] = { name = "Hero", level = 60, realm = "CAMWOW", t = 100 } } } })
    GetRealmName = function() return "" end
    local ns = Load()
    eq(ns.db.realm, "CAMWOW")
    eq(ns.db.chars["Bullet-"].money, 57417, "another character's entry waits for that character")
    UnitName = function(u) if u == "player" then return "Bullet" end end
    ns.MergeRealmless()
    eq(ns.db.chars["Bullet-"], nil)
    eq(ns.db.chars["Player-1-Bullet"].money, 57417)
    eq(ns.db.chars["Player-1-Bullet"].realm, "CAMWOW")
end)

local function surname(first, last, class)
    UnitName = function(u) if u == "player" then return first, last end end
    UnitClass = function() return class, class end
    Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
end

test("a character is keyed by its GUID and shows its whole name (audit A2)", function()
    Fake({})
    surname("Bullet", "Rainy", "HUNTER")
    local ns = Load()
    local c = ns.Snapshot()
    eq(c.full, "Bullet Rainy"); eq(c.name, "Bullet")
    eq(ns.CharKey(), "Player-1-BulletRainy")
    eq(GulliChores.CharKey(), "Player-1-BulletRainy", "other modules read the key")
    eq(ns.Who(c), "Bullet Rainy")
    Constants = nil
end)

test("two characters with one first name keep two entries", function()
    Fake({})
    surname("Bullet", "Rainy", "HUNTER")
    local ns = Load()
    W.char.money = 100
    ns.Snapshot()
    surname("Bullet", "Storm", "MAGE")
    W.char.money = 900
    ns.Snapshot()
    eq(ns.db.chars["Player-1-BulletRainy"].money, 100)
    eq(ns.db.chars["Player-1-BulletStorm"].money, 900)
    eq(#ns.Chars(), 2)
    Constants = nil
end)

test("logging out with only the first name never writes a second entry", function()
    Fake({})
    surname("Bullet", "Rainy", "HUNTER")
    local ns = Load()
    W.char.money = 4135346
    ns.Snapshot()
    -- the game may give only the first name while the character leaves; the GUID stays
    UnitGUID = function() return "Player-1-BulletRainy" end
    UnitName = function(u) if u == "player" then return "Bullet" end end
    W.char.money, W.char.free, W.char.bags = 0, 0, {}
    W.Fire("PLAYER_LOGOUT")
    eq(ns.db.chars["Bullet-Realm"], nil, "no entry under the first name")
    eq(ns.db.chars["Player-1-BulletRainy"].money, 4135346)
    Constants = nil
end)

test("logging out never starts an entry of its own", function()
    Fake({})
    local ns = Load()
    ns.leaving = true
    eq(ns.Snapshot(), nil)
    eq(ns.db.chars[ns.CharKey()], nil)
end)

test("an entry of the first name alone moves to the GUID, not to another class", function()
    Fake({ db = { chars = {
        ["Bullet-Realm"] = { name = "Bullet", class = "HUNTER", t = 100, money = 57417, note = "farmer",
                             bank = { [7] = 3 } } },
        hidden = { ["Bullet-Realm"] = true }, alerted = { ["Bullet-Realm:CD_SALT"] = 50 } } })
    surname("Bullet", "Storm", "MAGE")
    local ns = Load()
    ns.Snapshot()
    eq(ns.db.chars["Bullet-Realm"].money, 57417, "a mage of the same first name is another character")
    surname("Bullet", "Rainy", "HUNTER")
    local c = ns.Snapshot()
    eq(ns.db.chars["Bullet-Realm"], nil, "moved")
    eq(c.note, "farmer"); eq(c.bank[7], 3)
    eq(ns.db.hidden["Player-1-BulletRainy"], true)
    eq(ns.db.alerted["Player-1-BulletRainy:CD_SALT"], 50)
    Constants = nil
end)

test("each cooldown shows under its profession, and one of a profession that is gone is dropped", function()
    Fake({ now = 50000 })
    local ns = Load()
    W.char.profs = { { "Tailoring", 300, 300, "tail", 197 }, { "Cooking", 100, 150, "cook", 185 } }
    W.char.spells[18560], W.char.spells[17187] = true, true -- Mooncloth, and a transmute without Alchemy
    W.char.cooldowns[18560] = { 50000 - 60, 4 * 86400 }
    local c = ns.Snapshot()
    eq(c.cooldowns.CD_TRANSMUTE, nil, "no Alchemy, no transmute")
    eq(c.cdProf.CD_MOONCLOTH, "Tailoring")
    local info = ns.CardInfo(c, ns.CharKey(), 50000)
    eq(#info.profs, 2)
    eq(#info.profs[1].cds, 1)
    eq(info.profs[1].cds[1].name, "Mooncloth")
    eq(info.profs[1].cds[1].done, false)
    eq(#info.profs[2].cds, 0)
    -- An old save without professions for its cooldowns lists them on a line of their own.
    c.cdProf = nil
    info = ns.CardInfo(c, ns.CharKey(), 50000)
    eq(#info.profs, 3)
    eq(info.profs[3].only, true)
    eq(info.profs[3].cds[1].key, "CD_MOONCLOTH")
end)

test("the profession window and a craft tell a cooldown the spell does not show", function()
    Fake({ now = 50000 })
    local ns = Load()
    W.char.profs = { { "Leatherworking", 260, 300, "lw", 165 } }
    W.Fire("PLAYER_ENTERING_WORLD")
    eq(ns.Snapshot().cooldowns.CD_HIDE, nil)
    C_TradeSkillUI = {
        GetRecipeInfo = function(id) if id == 19047 then return { learned = true } end end,
        GetRecipeCooldown = function(id) if id == 19047 then return 7200 end end,
    }
    W.Fire("TRADE_SKILL_SHOW")
    local c = ns.Snapshot()
    eq(c.cooldowns.CD_HIDE, 50000 + 7200)
    eq(ns.CdName(c, "CD_HIDE"), "Cured Rugged Hide")
    eq(ns.CdTask(c, "CD_HIDE"), "Cured Rugged Hide is ready")
    C_TradeSkillUI.GetRecipeCooldown = function() return 0 end
    W.Fire("TRADE_SKILL_LIST_UPDATE")
    eq(ns.Snapshot().cooldowns.CD_HIDE, 50000, "ready again")
    -- A craft starts its cooldown at once, also with no profession window.
    C_TradeSkillUI = nil
    W.now = 60000
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 19047)
    W.RunTimers()
    eq(ns.db.chars[ns.CharKey()].cooldowns.CD_HIDE, 60000 + 3 * 86400)
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "guid", 18560)
    eq(ns.OnCast(18560), true)
    issecretvalue = function(v) return v == 17187 end
    eq(ns.OnCast(17187), false, "a secret spell id is left alone")
end)

test("a craft that ends after the profession window closed keeps its cooldown", function()
    Fake({ now = 50000 })
    local ns = Load()
    W.char.profs = { { "Tailoring", 250, 300, "tail", 197 } }
    W.Fire("PLAYER_ENTERING_WORLD")
    local cd = 0
    C_TradeSkillUI = {
        GetRecipeInfo = function(id) if id == 18560 then return { learned = true } end end,
        GetRecipeCooldown = function(id) if id == 18560 then return cd end end,
    }
    W.Fire("TRADE_SKILL_SHOW")
    eq(ns.Snapshot().cooldowns.CD_MOONCLOTH, 50000, "ready")
    -- The player closes the window; the craft ends a moment later, and the game still tells
    -- the old "ready" of the closed window.
    W.Fire("TRADE_SKILL_CLOSE")
    W.now = 50010
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 18560)
    W.Fire("TRADE_SKILL_LIST_UPDATE")
    W.RunTimers()
    eq(ns.db.chars[ns.CharKey()].cooldowns.CD_MOONCLOTH, 50010 + 4 * 86400)
    eq(has(ns.Tasks(ns.db.chars[ns.CharKey()], 50020), "CD"), nil, "no ready task")
    -- With the window open, its answer right after the craft lags too: the craft wins.
    W.Fire("TRADE_SKILL_SHOW")
    eq(ns.Snapshot().cooldowns.CD_MOONCLOTH, 50010 + 4 * 86400)
    -- Once the window tells the cooldown, its number wins.
    cd = 4 * 86400 - 20
    W.now = 50030
    W.Fire("TRADE_SKILL_LIST_UPDATE")
    eq(ns.Snapshot().cooldowns.CD_MOONCLOTH, 50030 + 4 * 86400 - 20)
end)

test("any learned recipe the profession window shows with a cooldown is kept", function()
    Fake({ now = 50000 })
    local ns = Load()
    local linked = true
    C_TradeSkillUI = {
        IsTradeSkillLinked = function() return linked end,
        GetAllRecipeIDs = function() return { 1300001, 1300002, 1300003 } end,
        GetBaseProfessionInfo = function() return { professionName = "Tailoring" } end,
        GetRecipeInfo = function(id)
            if id == 1300001 then return { learned = true, name = "Bolt of Starweave" } end
            if id == 1300002 then return { learned = false, name = "Not learned" } end
            return { learned = true, name = "No cooldown" }
        end,
        GetRecipeCooldown = function(id) if id <= 1300002 then return 7200 end return 0 end,
    }
    W.Fire("TRADE_SKILL_SHOW")
    eq(ns.Snapshot().cooldowns.R1300001, nil, "another player's window is left alone")
    linked = false
    W.Fire("TRADE_SKILL_SHOW")
    local c = ns.Snapshot()
    eq(c.cooldowns.R1300001, 50000 + 7200); eq(ns.CdName(c, "R1300001"), "Bolt of Starweave")
    eq(c.cdProf.R1300001, "Tailoring")
    eq(c.cooldowns.R1300002, nil); eq(c.cooldowns.R1300003, nil)
    C_TradeSkillUI = nil
    W.now = 60000
    eq(ns.Snapshot().cooldowns.R1300001, 50000 + 7200, "it counts down with the window closed and stays")
    eq(ns.Cooldowns(ns.Snapshot(), 60000)[1].done, true)
    W.now = 61000
    eq(ns.Snapshot().cooldowns.R1300001, 50000 + 7200, "ready is one moment, whenever it is read")
end)

test("a cooldown that Gulli Craft Profit found joins its profession", function()
    Fake({ now = 50000 })
    FakeApi.CraftProfit({ profs = { Alchemy = { recipes = {
        [1400001] = { name = "Transmute: Starmetal", learned = true, cd = 86400, cdReady = 50000 + 3600 },
        [1400002] = { name = "Swiftness Potion", learned = true } } } } })
    local ns = Load()
    W.char.profs = { { "Alchemy", 300, 300, "alc", 171 } }
    local c = ns.Snapshot()
    eq(c.cooldowns.R1400001, 50000 + 3600)
    eq(c.cooldowns.R1400002, nil, "a recipe without a cooldown")
    local info = ns.CardInfo(c, ns.CharKey(), 50000)
    eq(info.profs[1].cds[1].name, "Transmute: Starmetal")
    eq(has(ns.Tasks(c, 50000 + 3600), "CD").text, "Transmute: Starmetal is ready")
end)

test("the cooldowns tab lists every character's cooldowns, the ready ones first", function()
    Fake({ now = 100000, db = { chars = {
        ["Alc-Realm"] = { name = "Alc", level = 60, t = 1000, cooldowns = { CD_TRANSMUTE = 99000 },
                          cdProf = { CD_TRANSMUTE = "Alchemy" } },
        ["Tai-Realm"] = { name = "Tai", level = 60, t = 1000, cooldowns = { CD_MOONCLOTH = 100000 + 7200 } },
        ["Lw-Realm"] = { name = "Lw", level = 60, t = 1000, cooldowns = { CD_HIDE = 50000, CD_SALT = 100000 + 60 } },
        ["None-Realm"] = { name = "None", level = 10, t = 1000, cooldowns = {} } } } })
    local ns = Load()
    local rows, ready, chars, crafters = ns.CdList(100000)
    eq(#rows, 4)
    eq(ready, 2); eq(chars, 2); eq(crafters, 3)
    eq(rows[1].done, true); eq(rows[2].done, true)
    eq(rows[3].key, "CD_SALT"); eq(rows[4].key, "CD_MOONCLOTH")
    eq(rows[1].charKey, "Alc-Realm")
    eq(rows[1].prof, "Alchemy")
    ns.Toggle()
    ns.Window():GetScript("OnShow")()
    ns.Tabs():Select(2)
end)

test("a cooldown shows days with hours, and under an hour as such", function()
    Fake({ now = 100000 })
    local ns = Load()
    eq(ns.CdSpan(86400 + 21 * 3600 + 59), ns.L.DAYS:format(1) .. " " .. ns.L.HOURS:format(21))
    eq(ns.CdSpan(2 * 86400 + 600), ns.L.DAYS:format(2))
    eq(ns.CdSpan(5 * 3600 + 1800), ns.L.HOURS:format(5))
    eq(ns.CdSpan(600), "< " .. ns.L.HOURS:format(1))
    eq(ns.CdSpan(-5), "< " .. ns.L.HOURS:format(1))
end)

-- ---------- The review of 1.17 (alerts, data, windows) ----------

local function alt(extra)
    local c = { name = "Alt", level = 30, t = 1000, trainer = 30, cooldowns = {} }
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
end
-- The lines Gulli Chores printed.
local function said(text)
    local n = 0
    for _, line in ipairs(W.printed) do if line:find(text, 1, true) then n = n + 1 end end
    return n
end

test("a ready cooldown of the character played is told once, whatever the clocks say", function()
    Fake({ name = "Me", level = 60 })
    local ns = Load()
    ns.ShowAlert = function() end
    -- the game's clock counts from the computer's start with fractions, time() in whole seconds
    W.boot, W.now = -500000.56, 100000.4
    W.char.spells[17187] = true
    W.char.bags[0] = { { 6948, 1 } }
    W.char.cooldowns[17187] = { GetTime() - 2 * 86400 + 20 * 60, 2 * 86400 } -- ready in 20 minutes
    W.Fire("PLAYER_ENTERING_WORLD", true, false); W.RunTimers()
    local told, soon = 0, 0
    for _ = 1, 60 do
        W.now = W.now + 31.37
        ns.Snapshot() -- any bag or money event does this
        for _, n in ipairs(ns.CheckAlerts()) do
            told = told + 1
            if n.soon then soon = soon + 1 end
            eq(n.me, true)
        end
    end
    eq(soon, 1, "ready soon: once")
    eq(told, 2, "and ready: once")
    eq(W.sounds, 2)
end)

test("full rested XP of the character played is never an alert", function()
    Fake({ name = "Me", level = 10 })
    local ns = Load()
    ns.ShowAlert = function() end
    W.char.rested, W.char.resting = 1500, true
    W.char.bags[0] = { { 6948, 1 } }
    W.Fire("PLAYER_ENTERING_WORLD", true, false); W.RunTimers()
    local told = 0
    for _ = 1, 5 do
        W.now = W.now + 60
        ns.Snapshot()
        told = told + #ns.CheckAlerts()
    end
    eq(told, 0)
    assert(has(ns.Tasks(ns.db.chars[ns.CharKey()]), "RESTED"), "it is still a task of the list")
end)

test("a profession slot the character lacks hides none of the others", function()
    Fake({})
    local ns = Load()
    -- WoW Forever has no archaeology: the third answer of GetProfessions is nil
    W.char.profs = { { "Tailoring", 300, 300, "t", 197 }, { "Alchemy", 250, 300, "a", 171 }, false,
                     { "Fishing", 75, 75, "f", 356 }, { "Cooking", 100, 150, "c", 185 } }
    local c = ns.Snapshot()
    eq(#c.profs, 4)
    eq(c.profs[3].name, "Fishing"); eq(c.profs[4].name, "Cooking")
    eq(has(ns.Tasks(c), "PROF").text, "Fishing 75/75: learn the next rank")
    -- only secondary professions
    W.char.profs = { false, false, false, { "Fishing", 10, 75, "f", 356 } }
    eq(ns.Snapshot().profs[1].name, "Fishing")
end)

test("cooldowns the game hides in a fight stay as they were read", function()
    Fake({ now = 50000 })
    local ns = Load()
    W.char.spells[18560], W.char.spells[17187] = true, true
    W.char.items[6948] = 1
    W.char.cooldowns[18560] = { 50000 - 3600, 4 * 86400 }
    local ready = 50000 - 3600 + 4 * 86400
    local c = ns.Snapshot()
    eq(c.cooldowns.CD_MOONCLOTH, ready)
    eq(c.cooldowns.CD_TRANSMUTE, 50000, "ready")
    W.now = 50600
    W.char.secretCd = true -- a fight: every value is secret
    c = ns.Snapshot()
    eq(c.cooldowns.CD_MOONCLOTH, ready, "not gone, not ready")
    eq(c.cooldowns.CD_TRANSMUTE, 50000, "a ready one keeps the time it became ready")
    eq(#ns.CheckAlerts(50600, true), 0)
    W.char.secretCd = false
    eq(ns.Snapshot().cooldowns.CD_MOONCLOTH, ready)
end)

test("a reload says nothing again and asks for the played time only when it is not known", function()
    local db = function(played)
        return { chars = { ["Player-1-Me"] = { name = "Me", level = 60, t = 1000, trainer = 60, played = played, playedAt = 900,
                                            free = 16, items = { [6948] = 1 }, cooldowns = {} },
                           ["Alt-Realm"] = alt({ mail = true }) } }
    end
    Fake({ name = "Me", db = db(500) })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", false, true); W.RunTimers()
    eq(said("Alt: You have mail"), 0, "no login line after /reload")
    eq(W.playedAsked, 0, "played time is known")
    -- not known yet: asked once
    Fake({ name = "Me", db = db(nil) })
    Load()
    W.Fire("PLAYER_ENTERING_WORLD", false, true); W.RunTimers()
    eq(W.playedAsked, 1)
    -- a real login
    Fake({ name = "Me", db = db(500) })
    Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false); W.RunTimers()
    eq(said("Alt: You have mail"), 1)
    eq(W.playedAsked, 1)
end)

test("a note being typed is saved to its own character, never to the one clicked next", function()
    Fake({ name = "Me", db = { chars = { ["Alt-Realm"] = alt() } } })
    local ns = Load()
    ns.Snapshot()
    ns.Toggle()
    ns.Window():GetScript("OnShow")()
    ns.Select("Alt-Realm")
    local box = ns.NoteBox()
    box:SetFocus()
    box:SetText("bank and herbs")
    ns.Select("Player-1-Me") -- a click on another character while the box has the focus
    eq(ns.db.chars["Alt-Realm"].note, "bank and herbs")
    eq(ns.db.chars["Player-1-Me"].note, nil)
    eq(box:HasFocus(), false)
    eq(box:GetText(), "", "the box shows the note of the character chosen")
    -- a refresh while typing never throws the text away
    box:SetFocus()
    box:SetText("main")
    ns.Refresh()
    eq(box:GetText(), "main")
    box:ClearFocus()
    eq(ns.db.chars["Player-1-Me"].note, "main")
end)

test("the chosen character is always one of the list", function()
    Fake({ name = "Me", db = { chars = {
        ["Far-Other"] = { name = "Far", level = 30, t = 1000, realm = "Other", faction = "Alliance", cooldowns = {} },
    } } })
    local ns = Load()
    ns.Snapshot()
    ns.Toggle()
    ns.Window():GetScript("OnShow")()
    ns.Select("Far-Other")
    eq(ns.Selected(), "Far-Other")
    ns.SetPref("filter", "realm") -- Far is on another realm
    eq(ns.Selected(), "Player-1-Me")
    ns.SetPref("filter", "all")
    ns.Select("Gone-Realm")
    eq(ns.Selected(), "Player-1-Me", "a character that is gone is never chosen")
end)

test("in a fight nothing is told: it comes a moment after the fight", function()
    Fake({ name = "Me", db = { soonMin = 0, chars = { ["Alt-Realm"] = alt({ cooldowns = { CD_MOONCLOTH = 100500 } }) } } })
    local ns = Load()
    local cards = 0
    ns.ShowAlert = function() cards = cards + 1 end
    W.Fire("PLAYER_ENTERING_WORLD", true, false); W.RunTimers()
    W.now, W.combat = 100500, true
    eq(#ns.CheckAlerts(), 0)
    eq(cards, 0); eq(W.sounds, 0)
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED"); W.RunTimers()
    eq(said("Alt: Mooncloth is ready"), 1)
    eq(cards, 1)
    eq(#ns.CheckAlerts(), 0, "told once")
end)

test("a paused module reads nothing, tells nothing and shows nothing", function()
    Fake({ name = "Me", db = { hud = true, soonMin = 0, chars = { ["Alt-Realm"] = alt({ cooldowns = { CD_MOONCLOTH = 90000 } }) } } })
    local reg
    GulliToolkit = { Register = function(info) reg = info end }
    local ns = Load()
    ns.ShowAlert = function() end
    W.Fire("PLAYER_ENTERING_WORLD", true, false); W.RunTimers()
    ns.UpdateHud()
    eq(ns.HudFrame():IsShown(), true)
    assert(reg.pause, "the hub's switch stops it without a reload")
    reg.pause(true)
    eq(ns.HudFrame():IsShown(), false)
    local t = ns.db.chars["Player-1-Me"].t
    W.now, W.char.money = W.now + 500, 777
    W.Fire("PLAYER_MONEY"); W.Fire("BAG_UPDATE_DELAYED"); W.RunTimers()
    eq(ns.db.chars["Player-1-Me"].t, t, "no snapshot")
    eq(ns.db.chars["Player-1-Me"].money, 12345)
    ns.db.chars["Alt-Realm"].cooldowns.CD_HIDE = W.now
    eq(#ns.CheckAlerts(), 0)
    eq(#ns.ReadyNow(), 0)
    local asked = W.playedAsked
    ns.AskPlayed()
    eq(W.playedAsked, asked)
    reg.pause(false); W.RunTimers()
    eq(ns.db.chars["Player-1-Me"].money, 777, "and reads again at once")
    eq(ns.HudFrame():IsShown(), true)
    eq(#ns.CheckAlerts(), 1)
end)

test("an alt's mail about to run out and its ended auctions are told once", function()
    Fake({ name = "Me", db = { soonMin = 0, chars = {
        ["Alt-Realm"] = alt({ mailUntil = 100000 + 3 * 86400, mailItems = 2,
                              auctions = { active = 2, sold = 0, money = 0, t = 99000, ends = 100500, endsAll = { 100500, 190000 } } }),
    } } })
    local ns = Load()
    ns.ShowAlert = function() end
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    eq(#ns.CheckAlerts(100400), 0, "three days of mail left, auctions still run")
    local out = ns.CheckAlerts(100500)
    eq(#out, 1)
    eq(out[1].key, "AUCTION")
    eq(out[1].text, "Alt: Auctions have ended: check the mail")
    eq(#ns.CheckAlerts(100600), 0, "once")
    -- the mail: told when a day is left
    local day = 100000 + 2 * 86400 + 60
    out = ns.CheckAlerts(day)
    eq(#out, 1)
    eq(out[1].key, "EXPIRE")
    eq(#ns.CheckAlerts(day + 3600), 0, "once")
    -- each has the switch of its task
    ns.SetTask("EXPIRE", false); ns.SetTask("AUCTION", false)
    local a = ns.db.chars["Alt-Realm"]
    a.mailUntil, a.auctions.ends = day + 86400 + 7200, day + 7200
    eq(#ns.CheckAlerts(day + 7200), 0)
    -- the character played: its own mail and auctions are before its eyes
    ns.SetTask("EXPIRE", true); ns.SetTask("AUCTION", true)
    local me = ns.Snapshot()
    me.mailUntil, me.auctions = W.now + 3600, { active = 1, ends = W.now - 5, endsAll = { W.now - 5 }, t = W.now - 100 }
    for _, n in ipairs(ns.CheckAlerts(W.now)) do assert(not n.me, n.text) end
end)

test("the most pressing alert comes first", function()
    Fake({ name = "Me", db = { soonMin = 0, chars = {
        ["Alt-Realm"] = alt({ cooldowns = { CD_MOONCLOTH = 100500 }, mailUntil = 100500 + 86400,
                              auctions = { active = 1, ends = 100500, endsAll = { 100500 }, t = 99000 } }),
    } } })
    local ns = Load()
    ns.ShowAlert = function() end
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    local out = ns.CheckAlerts(100500)
    eq(#out, 3)
    eq(out[1].key, "EXPIRE"); eq(out[2].key, "CD_MOONCLOTH"); eq(out[3].key, "AUCTION")
end)

test("the master switch stops everything told while playing, and nothing is told late", function()
    Fake({ name = "Me", db = { soonMin = 0, notify = false, chars = { ["Alt-Realm"] = alt({ cooldowns = { CD_MOONCLOTH = 100500 } }) } } })
    local ns = Load()
    local cards = 0
    ns.ShowAlert = function() cards = cards + 1 end
    W.Fire("PLAYER_ENTERING_WORLD", true, false); W.RunTimers()
    local lines = #W.printed
    local told, found = ns.CheckAlerts(100500)
    eq(#told, 0); eq(#found, 1)
    eq(#W.printed, lines); eq(cards, 0); eq(W.sounds, 0)
    ns.SetPref("notify", true)
    eq(#ns.CheckAlerts(100600), 0, "what passed while it was off is not told afterwards")
    eq(#ns.ReadyNow(100600), 1, "the ready icon and the list still know it")
end)

test("the Test button tells one sample the ways that are on", function()
    Fake({ name = "Me" })
    local ns = Load()
    local cards = {}
    ns.ShowAlert = function(list) cards[#cards + 1] = list end
    ns.Snapshot()
    ns.TestAlert()
    eq(said("Me: Transmute"), 1)
    eq(#cards, 1); eq(cards[1][1].test, true)
    eq(W.sounds, 1)
    ns.SetPref("sound", false); ns.SetPref("alerts", false)
    ns.TestAlert()
    eq(said("Me: Transmute"), 1); eq(#cards, 2); eq(W.sounds, 1)
    eq(next(ns.db.alerted), nil, "a sample marks nothing as told")
end)

test("a kind of task can be taken away for one character", function()
    Fake({ name = "Me", db = { soonMin = 0, chars = {
        ["Bank-Realm"] = { name = "Bank", level = 5, t = 1000, trainer = 5, mail = true, free = 0, cooldowns = { CD_SALT = 90000 } },
        ["Alt-Realm"] = alt({ mail = true }),
    } } })
    local ns = Load()
    ns.ShowAlert = function() end
    ns.Snapshot()
    local bank = ns.db.chars["Bank-Realm"]
    eq(#ns.Tasks(bank, nil, "Bank-Realm"), 3)
    ns.SetSkip("Bank-Realm", "MAIL", true)
    ns.SetSkip("Bank-Realm", "BAGS", true)
    local tasks, skipped = ns.Tasks(bank, nil, "Bank-Realm")
    eq(#tasks, 1); eq(skipped, 2)
    eq(tasks[1].key, "CD")
    assert(has(ns.Tasks(ns.db.chars["Alt-Realm"], nil, "Alt-Realm"), "MAIL"), "only for that character")
    eq(#ns.Tasks(bank), 3, "without a character the list is whole")
    -- the window's list ends with a row that counts them
    local rows, n = ns.TaskRows(bank, "Bank-Realm")
    eq(n, 1); eq(#rows, 2)
    eq(rows[2].skipped, true)
    eq(rows[2].text, "Hidden for this character: 2")
    eq(ns.Summary(), "2 tasks on 2 characters")
    -- a skipped cooldown is no alert and not on the ready icon
    ns.SetSkip("Bank-Realm", "CD", true)
    eq(#ns.ReadyNow(), 0)
    bank.cooldowns.CD_SALT = W.now + 10
    eq(#ns.CheckAlerts(W.now + 10), 0)
    -- reset keeps what was chosen for single characters
    ns.SetHidden("Alt-Realm", true); ns.SetQuiet("Alt-Realm", true); ns.SetMute("Bank-Realm", "CD_SALT", true)
    ns.SetPref("soonMin", 30); ns.SetTask("MAIL", false)
    ns.Reset()
    eq(ns.Pref("soonMin"), 15); eq(ns.TaskOn("MAIL"), true)
    eq(ns.Skipped("Bank-Realm", "MAIL"), true)
    eq(ns.db.hidden["Alt-Realm"], true); eq(ns.AlertsOn("Alt-Realm"), false); eq(ns.AlertsOn("Bank-Realm", "CD_SALT"), false)
    ns.ClearSkip("Bank-Realm")
    eq(select(2, ns.Tasks(bank, W.now + 10, "Bank-Realm")), 0)
    eq(next(ns.db.skip), nil)
end)

test("a character is forgotten only after Yes, with every mark of it, never the one played", function()
    Fake({ name = "Me", db = { soonMin = 0, chars = { ["Old-Realm"] = { name = "Old", level = 12, t = 1000, cooldowns = { CD_SALT = 90000 } } } } })
    local ns = Load()
    ns.Snapshot()
    ns.SetHidden("Old-Realm", true); ns.SetQuiet("Old-Realm", true)
    ns.SetMute("Old-Realm", "CD_SALT", true); ns.SetSkip("Old-Realm", "MAIL", true)
    ns.db.alerted["Old-Realm:CD_SALT"] = 90000
    ns.Reset()
    assert(ns.db.chars["Old-Realm"], "Reset never removes a character")
    ns.Toggle()
    ns.Window():GetScript("OnShow")()
    -- the character played is never forgotten
    eq(ns.Forget(ns.CharKey()), false)
    eq(ns.AskForget(ns.CharKey()), false)
    assert(ns.db.chars[ns.CharKey()])
    -- the button only asks; No keeps everything
    ns.Select("Old-Realm")
    eq(ns.AskForget("Old-Realm"), true)
    local ask = ns.ForgetAsk()
    assert(ask:IsShown(), "the question shows")
    ask.no:GetScript("OnClick")()
    assert(not ask:IsShown())
    assert(ns.db.chars["Old-Realm"], "No keeps it")
    -- Yes removes the entry and its marks
    ns.AskForget("Old-Realm")
    ask.yes:GetScript("OnClick")()
    eq(ns.db.chars["Old-Realm"], nil)
    eq(ns.db.hidden["Old-Realm"], nil); eq(ns.db.quiet["Old-Realm"], nil)
    eq(ns.db.mute["Old-Realm:CD_SALT"], nil); eq(ns.db.skip["Old-Realm:MAIL"], nil)
    eq(ns.db.alerted["Old-Realm:CD_SALT"], nil)
    eq(#ns.Chars(true), 1)
    assert(ns.Selected() ~= "Old-Realm", "the card moves on")
    eq(ns.Forget("Old-Realm"), false, "twice does nothing")
end)

test("an empty entry a logout wrote beside the real character is hidden once, never removed", function()
    Fake({ name = "Me", db = { chars = {
        ["Bullet Rainy-Realm"] = { name = "Bullet", full = "Bullet Rainy", realm = "Realm", level = 40, t = 1000, money = 500, free = 10, cooldowns = {} },
        ["Bullet-Realm"] = { name = "Bullet", realm = "Realm", level = 40, t = 1000, money = 0, free = 0, cooldowns = {} },
        ["Solo-Realm"] = { name = "Solo", realm = "Realm", level = 3, t = 1000, money = 0, free = 0, cooldowns = {} },
    } } })
    local ns = Load()
    assert(ns.db.chars["Bullet-Realm"], "it stays saved")
    eq(ns.db.hidden["Bullet-Realm"], true)
    eq(ns.db.hidden["Bullet Rainy-Realm"], nil)
    eq(ns.db.hidden["Solo-Realm"], nil, "an empty character with no twin stays in the list")
    eq(ns.db.ghostFix, 1)
    ns.SetHidden("Bullet-Realm", false)
    ns.HideGhosts()
    eq(ns.db.hidden["Bullet-Realm"], nil, "only once: the player's own choice stands after it")
end)

test("at the mailbox the ended auctions are seen to", function()
    Fake({})
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    W.char.auctions = { { status = 0, timeLeftSeconds = 7200 }, { status = 0, timeLeftSeconds = 3600 },
                        { status = 1, quantity = 1, buyoutAmount = 500 } }
    W.Fire("OWNED_AUCTIONS_UPDATED")
    local c = ns.db.chars[ns.CharKey()]
    W.now = W.now + 4000
    assert(has(ns.Tasks(c), "AUCTION"))
    W.Fire("MAIL_INBOX_UPDATE")
    c = ns.db.chars[ns.CharKey()]
    assert(not has(ns.Tasks(c), "AUCTION"), "the mailbox was just looked at")
    eq(c.auctions.active, 1)
    eq(c.auctions.ends, W.now - 4000 + 7200)
    eq(c.auctions.sold, 0, "an hour on, the money of the sold ones is in the mail")
    W.now = W.now + 4000
    assert(has(ns.Tasks(c), "AUCTION"), "the next one ends later")
end)

test("money, bag room and gear wear are saved at once", function()
    Fake({})
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false); W.RunTimers()
    local c = ns.db.chars[ns.CharKey()]
    W.char.money = 999
    W.Fire("PLAYER_MONEY")
    eq(ns.db.chars[ns.CharKey()].money, 999, "before the snapshot's two seconds")
    W.char.free = 3
    W.Fire("BAG_UPDATE_DELAYED")
    eq(ns.db.chars[ns.CharKey()].free, 3)
    W.char.durability = { 50, 20 }
    W.Fire("UPDATE_INVENTORY_DURABILITY")
    eq(ns.db.chars[ns.CharKey()].durability, 20)
    -- leaving the game: no free slot and no backpack mean the game let go already
    W.char.free, W.char.money = 0, 0
    W.Fire("PLAYER_MONEY")
    eq(ns.db.chars[ns.CharKey()].money, 999)
    eq(ns.QuickRead("PLAYER_LEVEL_UP"), false)
    assert(c)
end)

test("a profession trainer's window does not count as the class trainer", function()
    Fake({ level = 20 })
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    W.level = 22
    ns.Snapshot()
    W.char.tradeTrainer = true
    W.Fire("TRAINER_SHOW")
    assert(has(ns.Tasks(ns.Snapshot()), "TRAINER"))
    W.char.tradeTrainer = false
    W.Fire("TRAINER_SHOW")
    assert(not has(ns.Tasks(ns.Snapshot()), "TRAINER"))
end)

test("the login line names four characters and counts the rest", function()
    local chars = {}
    for i = 1, 6 do chars["Alt" .. i .. "-Realm"] = { name = "Alt" .. i, level = 30 + i, t = 1000, trainer = 30 + i, mail = true, cooldowns = {} } end
    Fake({ name = "Me", db = { chars = chars } })
    local ns = Load()
    local msg = ns.LoginSummary()
    local _, names = msg:gsub("You have mail", "")
    eq(names, ns.LOGIN_MAX)
    assert(msg:find("and 2 more", 1, true), msg)
    ns.SetQuiet("Alt6-Realm", true)
    assert(ns.LoginSummary():find("and 1 more", 1, true), "a character without alerts is left out")
end)

test("at login a notice card comes only for what cannot wait, or for all without the line", function()
    local db = function(login)
        return { login = login, soonMin = 0, chars = {
            ["Alt-Realm"] = alt({ cooldowns = { CD_MOONCLOTH = 90000 }, mailUntil = 100000 + 3600, mailItems = 1 }) } }
    end
    Fake({ name = "Me", db = db(true) })
    local ns = Load()
    local cards = {}
    ns.ShowAlert = function(list) cards[#cards + 1] = list end
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    local lines = #W.printed
    W.RunTimers()
    eq(#cards, 1)
    eq(#cards[1], 1); eq(cards[1][1].key, "EXPIRE")
    eq(#W.printed, lines, "the line was said already: the card adds no chat line")
    eq(#ns.CheckAlerts(), 0, "and nothing of it is told again")
    -- without the login line the card says everything that waits
    Fake({ name = "Me", db = db(false) })
    ns = Load()
    cards = {}
    ns.ShowAlert = function(list) cards[#cards + 1] = list end
    W.Fire("PLAYER_ENTERING_WORLD", true, false); W.RunTimers()
    eq(#cards, 1); eq(#cards[1], 2)
    -- with the master switch off, nothing
    local d = db(false); d.notify = false
    Fake({ name = "Me", db = d })
    ns = Load()
    cards = {}
    ns.ShowAlert = function(list) cards[#cards + 1] = list end
    W.Fire("PLAYER_ENTERING_WORLD", true, false); W.RunTimers()
    eq(#cards, 0)
end)

test("marks of characters and cooldowns that are gone leave the list of what was told", function()
    Fake({ name = "Me", db = { chars = { ["Alt-Realm"] = alt({ cooldowns = { CD_MOONCLOTH = 90000 } }) },
        alerted = { ["Gone-Realm:CD_SALT"] = 1, ["Alt-Realm:CD_MOONCLOTH"] = 90000, ["Alt-Realm:CD_MOONCLOTH:soon"] = 90000,
                    ["Alt-Realm:CD_HIDE"] = 5, ["Alt-Realm:RESTED"] = 7, ["Alt-Realm:MAIL"] = 8 } } })
    local ns = Load()
    ns.PruneAlerted()
    local told = ns.db.alerted
    eq(told["Gone-Realm:CD_SALT"], nil); eq(told["Alt-Realm:CD_HIDE"], nil)
    eq(told["Alt-Realm:CD_MOONCLOTH"], 90000); eq(told["Alt-Realm:CD_MOONCLOTH:soon"], 90000)
    eq(told["Alt-Realm:RESTED"], 7); eq(told["Alt-Realm:MAIL"], 8)
end)

test("the cooldowns tab groups them: ready, within a day, later", function()
    local now = 400000
    Fake({ now = now, db = { cdFix = 1, chars = {
        ["Alc-Realm"] = { name = "Alc", level = 60, t = 1000, cooldowns = { CD_TRANSMUTE = now - 100 } },
        ["Tai-Realm"] = { name = "Tai", level = 60, t = 1000, cooldowns = { CD_MOONCLOTH = now + 3 * 86400 } },
        ["Lw-Realm"] = { name = "Lw", level = 60, t = 1000, cooldowns = { CD_HIDE = now - 2 * 86400, CD_SALT = now + 7200 } } } } })
    local ns = Load()
    local rows, ready, chars, crafters = ns.CdGroups(now)
    eq(ready, 2); eq(chars, 2); eq(crafters, 3)
    local seen = {}
    for _, r in ipairs(rows) do seen[#seen + 1] = r.head and ("[" .. r.head .. " " .. r.n .. "]") or r.key end
    eq(table.concat(seen, " "), "[NOW 2] CD_TRANSMUTE CD_HIDE [TODAY 1] CD_SALT [LATER 1] CD_MOONCLOTH")
    local hide
    for _, r in ipairs(rows) do if r.key == "CD_HIDE" then hide = r end end
    eq(hide.late, true, "ready for two days")
    eq(rows[2].late, false)
    -- the row's text: plain time left, "Ready", or how long it has waited
    assert(ns.CdValue(hide, now):find("Ready for 2 d", 1, true), ns.CdValue(hide, now))
    assert(ns.CdValue(rows[2], now):find("Ready", 1, true))
    eq(ns.CdValue({ ready = now + 7200 }, now), ns.CdSpan(7200), "a cooldown that runs has no colour")
    eq(ns.Tone("cd", 7200), nil); eq(ns.Tone("cd", 0), "GOOD")
    ns.Toggle()
    ns.Window():GetScript("OnShow")()
    ns.Tabs():Select(2)
end)

test("the reputation table has a column per character and a search", function()
    local chars = {}
    for i = 1, 6 do
        chars["Alt" .. i .. "-Realm"] = { name = "Alt" .. i, level = 60 - i, t = 1000, cooldowns = {},
            reps = { [1] = { n = "Darnassus", r = 4 + (i % 4), v = 100 * i, m = 3000 } } }
    end
    chars["Alt1-Realm"].reps[7] = { n = "\208\150\208\181\208\187\208\181\208\183\208\189\208\190\208\179\208\190\209\128\209\140\208\181", r = 5, v = 10, m = 6000 } -- Железногорье
    chars["None-Realm"] = { name = "None", level = 60, t = 1000, cooldowns = {} }
    Fake({ name = "Me", db = { chars = chars } })
    local ns = Load()
    W.char.reps = { { 3, "Booty Bay", 4, 0, 3000, 500 } }
    ns.Snapshot()
    local rows, cols, more = ns.RepTable()
    eq(#cols, ns.REP_COLS); eq(more, 2)
    eq(cols[1].key, "Player-1-Me", "the character played is the first column")
    for _, e in ipairs(cols) do assert(e.key ~= "None-Realm", "a character without reputations takes no column") end
    eq(#rows, 3)
    local booty
    for _, f in ipairs(rows) do if f.name == "Booty Bay" then booty = f end end
    eq(booty.cells[1].r, 4); eq(booty.cells[2], false)
    -- search, in any case, Cyrillic too
    rows = ns.RepTable("  dARN ")
    eq(#rows, 1); eq(rows[1].name, "Darnassus")
    rows = ns.RepTable("\208\150\208\149\208\155\208\149\208\151") -- ЖЕЛЕЗ
    eq(#rows, 1)
    eq(#ns.RepTable("nothing like it"), 0)
    eq(ns.Fold("\208\129\208\182"), "\209\145\208\182") -- Ёж
    ns.Toggle()
    ns.Window():GetScript("OnShow")()
    ns.Tabs():Select(4)
end)

test("the card: played time counts on, and mail about to run out is said once", function()
    Fake({ name = "Me", db = { chars = { ["Alt-Realm"] = alt({ mailUntil = 100000 + 10 * 86400, mailItems = 3, played = 3600 }) } } })
    local ns = Load()
    local me = ns.Snapshot()
    me.played, me.playedAt = 7200, W.now - 1800
    eq(ns.CardInfo(me, "Player-1-Me", W.now).played[1], ns.Span(7200 + 1800))
    local a = ns.db.chars["Alt-Realm"]
    eq(ns.CardInfo(a, "Alt-Realm", W.now).played[1], ns.Span(3600))
    local lines = table.concat(ns.CardInfo(a, "Alt-Realm", W.now).extra, "\n")
    assert(lines:find("10 d", 1, true), lines)
    -- inside the task's days the task says it, so the line does not repeat it
    local late = 100000 + 8 * 86400
    assert(has(ns.Tasks(a, late, "Alt-Realm"), "EXPIRE"))
    eq(#ns.CardInfo(a, "Alt-Realm", late).extra, 0)
end)

test("the ready icon's ring says whether the character played has something ready", function()
    Fake({ name = "Me", db = { hud = true, chars = { ["Alt-Realm"] = alt({ cooldowns = { CD_MOONCLOTH = 90000 } }) } } })
    local ns = Load()
    local me = ns.Snapshot()
    ns.UpdateHud()
    eq(ns.HudFrame().state, "soon", "only another character")
    me.cooldowns.CD_TRANSMUTE = 90000
    ns.UpdateHud()
    eq(ns.HudFrame().state, "ok")
    eq(ns.ReadyNow()[1].me, true, "the played character's first")
end)

test("hidden characters join the overview on request", function()
    Fake({ name = "Me", db = { chars = { ["Bank-Realm"] = { name = "Bank", level = 1, t = 1000, money = 99, cooldowns = {} } } } })
    local ns = Load()
    ns.Snapshot()
    ns.SetHidden("Bank-Realm", true)
    eq(#ns.Overview(), 1)
    ns.SetPref("showHidden", true)
    local rows = ns.Overview("level")
    eq(#rows, 2); eq(rows[1].hidden, true)
    ns.Toggle()
    ns.Window():GetScript("OnShow")()
    ns.Tabs():Select(3)
end)

test("every tab opens, in every language", function()
    for _, loc in ipairs({ "enUS", "deDE", "ruRU", "zhCN", "plPL", "frFR", "esES", "ptBR" }) do
        Fake({ name = "Me", locale = loc, db = { hud = true, chars = {
            ["Alt-Realm"] = alt({ mail = true, free = 0, cooldowns = { CD_MOONCLOTH = 90000, CD_HIDE = 200000 },
                                  profs = { { name = "Tailoring", skill = 300, cap = 300, line = 197 } }, cdProf = { CD_MOONCLOTH = "Tailoring" },
                                  reps = { [1] = { n = "Darnassus", r = 6, v = 100, m = 12000 } },
                                  auctions = { active = 1, sold = 2, money = 5000, ends = 90000, endsAll = { 90000 }, t = 80000 } }),
        } } })
        local ns = Load()
        W.char.reps = { { 1, "Darnassus", 5, 3000, 9000, 4000 } }
        ns.Snapshot()
        ns.SetSkip("Alt-Realm", "MAIL", true)
        ns.Toggle()
        ns.Window():GetScript("OnShow")()
        for i = 1, 5 do ns.Tabs():Select(i) end
        ns.Select("Alt-Realm")
        ns.SetHidden("Alt-Realm", true)
        ns.ShowAlert({ { text = "x", key = "CD_MOONCLOTH", charKey = "Alt-Realm" }, { text = "y", key = "EXPIRE", charKey = "Alt-Realm" } })
        ns.UpdateHud()
    end
end)

test("Dedicated Study, a Legacy talent, is a cooldown of each character that took it", function()
    local STUDY, H23 = 1225469, 23 * 3600
    Fake({ now = 50000, name = "Me", db = { soonMin = 0, chars = {
        ["Alt-Realm"] = { name = "Alt", level = 30, t = 1000, cooldowns = { CD_STUDY = 40000 }, cdSpells = { [STUDY] = true } },
    } } })
    local ns = Load()
    W.boot = -500000.5
    eq(ns.CD_SECONDS[STUDY], H23)
    eq(ns.Snapshot().cooldowns.CD_STUDY, nil, "a character without the talent has none")
    -- taken: the tree says so, and it is ready
    W.char.talents = { [STUDY] = 1 }
    W.Fire("TRAIT_CONFIG_UPDATED")
    local c = ns.Snapshot()
    eq(c.cooldowns.CD_STUDY, 50000, "ready")
    eq(c.cdProf.CD_STUDY, nil, "no profession")
    local row = ns.Cooldowns(c, 50000)[1]
    eq(row.name, ns.L.CRAFT_STUDY)
    eq(row.prof, ns.L.GROUP_LEGACY)
    eq(ns.CdTask(c, "CD_STUDY"), ns.L.CD_READY:format(ns.L.CRAFT_STUDY))
    assert(has(ns.Tasks(c, 50000), "CD"), "a task while it is ready")
    -- the card lists it under a Legacy head, since no profession owns it
    local info = ns.CardInfo(c, ns.CharKey(), 50000)
    local last = info.profs[#info.profs]
    eq(last.head, true); eq(last.name, ns.L.GROUP_LEGACY); eq(last.cds[1].key, "CD_STUDY")
    -- the cast starts its 23 hours at once
    W.now = 50100
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", STUDY)
    W.RunTimers()
    eq(ns.db.chars[ns.CharKey()].cooldowns.CD_STUDY, 50100 + H23)
    -- the game's own cooldown agrees, and a later reading keeps it
    W.char.cooldowns[STUDY] = { GetTime(), H23 }
    W.now = 50100 + 3600
    eq(ns.Snapshot().cooldowns.CD_STUDY, 50100 + H23)
    -- the other character keeps its own, and it shows in the list of all
    eq(ns.db.chars["Alt-Realm"].cooldowns.CD_STUDY, 40000)
    local list = ns.CdList(W.now)
    eq(#list, 2)
    eq(list[1].charKey, "Alt-Realm"); eq(list[1].done, true)
    -- the game tells nothing about the trees (and the spellbook does not list it): what was
    -- seen stays
    W.char.talents = nil
    ns.ForgetTalents()
    eq(ns.TalentKnown(STUDY), nil)
    eq(ns.Snapshot().cooldowns.CD_STUDY, 50100 + H23)
    -- the points were taken back: the node has no rank, the cooldown goes
    W.char.talents = { [STUDY] = 0 }
    W.char.cooldowns[STUDY] = nil
    ns.ForgetTalents()
    eq(ns.TalentKnown(STUDY), false)
    c = ns.Snapshot()
    eq(c.cooldowns.CD_STUDY, nil)
    eq(c.cdSpells[STUDY], nil)
    -- known through the spellbook alone
    W.char.talents = nil
    W.char.spells[STUDY] = true
    ns.ForgetTalents()
    eq(ns.TalentKnown(STUDY), true)
    assert(ns.Snapshot().cooldowns.CD_STUDY)
end)

test("Dedicated Study that became ready is told once, on the character played too", function()
    local STUDY, H23 = 1225469, 23 * 3600
    Fake({ name = "Me", db = { soonMin = 0 } })
    local ns = Load()
    W.boot, W.now = -500000.56, 100000.4
    W.char.talents = { [STUDY] = 1 }
    W.char.cooldowns[STUDY] = { GetTime() - H23 + 120, H23 }
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    W.RunTimers()
    local told = 0
    local say = ns.Tell
    ns.Tell = function(list, ...) for _, n in ipairs(list) do if n.key == "CD_STUDY" then told = told + 1 end end; return say(list, ...) end
    for _ = 1, 6 do
        W.now = W.now + 60.3
        ns.Snapshot(true)
        ns.CheckAlerts()
    end
    eq(told, 1)
end)

test("while something waits, a reminder of it comes every nagMin minutes", function()
    local function boot(db)
        db.chars = db.chars or {
            ["Alt-Realm"] = { name = "Alt", class = "MAGE", level = 30, t = 1000, trainer = 30,
                              cooldowns = { CD_MOONCLOTH = 100 } },
        }
        Fake({ name = "Me", db = db })
        local ns = Load()
        local cards, lines = {}, 0
        ns.ShowAlert = function(list) cards[#cards + 1] = list end
        PlaySound = function() end
        GulliToolkit = { Notify = function() lines = lines + 1 end }
        W.Fire("PLAYER_ENTERING_WORLD")
        ns.nagAt = 200000
        return ns, cards, function() return lines end
    end
    -- The default: once an hour.
    local ns, cards, lines = boot({})
    local L = ns.L
    eq(ns.DEFAULTS.nagMin, 60)
    eq(ns.NagGap(), 3600)
    local before = lines()
    eq(ns.CheckNag(200000 + 3599), nil, "a second before the hour")
    local n = ns.CheckNag(200000 + 3600)
    assert(n and n.nag, "the hour is over: a reminder")
    eq(#cards, 1)
    eq(cards[1][1].who, L.NAG_TITLE:format(#ns.Tasks(ns.db.chars["Alt-Realm"], 203600, "Alt-Realm")
        + #ns.Tasks(ns.db.chars[ns.CharKey()], 203600, ns.CharKey())))
    assert(cards[1][1].what:find("Alt: ", 1, true), "it names the character")
    eq(lines() - before, 1, "and says it in chat")
    eq(ns.CheckNag(200000 + 3600 + 1800), nil, "not again within the hour")
    assert(ns.CheckNag(200000 + 7200), "an hour later again")
    eq(#cards, 2)

    -- Nothing waits: nothing is told, and the hour starts once something waits.
    ns.db.chars["Alt-Realm"].cooldowns = {}
    ns.db.off.TRAINER, ns.db.off.MAIL, ns.db.off.REPAIR, ns.db.off.BAGS = true, true, true, true
    ns.db.off.RESTED, ns.db.off.PROF = true, true
    eq(ns.CheckNag(300000), nil)
    ns.db.chars["Alt-Realm"].cooldowns = { CD_MOONCLOTH = 300100 }
    eq(ns.CheckNag(300200), nil, "it just began to wait")
    assert(ns.CheckNag(300000 + 3600), "an hour after it began to wait")

    -- In a fight it waits for the next minute after it.
    ns.nagAt = 400000
    W.combat = true
    eq(ns.CheckNag(400000 + 3600), nil)
    W.combat = false
    assert(ns.CheckNag(400000 + 3660))

    -- Off: never; with telling off or paused, never either.
    ns, cards = boot({ nagMin = 0 })
    eq(ns.NagGap(), 0)
    eq(ns.CheckNag(200000 + 86400), nil)
    eq(#cards, 0)
    ns, cards = boot({ nagMin = 15, notify = false })
    eq(ns.CheckNag(200000 + 900), nil)
    ns, cards = boot({ nagMin = 15 })
    ns.Pause(true)
    eq(ns.CheckNag(200000 + 900), nil)
    ns.Pause(false)
    -- Every 15 minutes, as the player picked.
    ns.nagAt = 200000
    assert(ns.CheckNag(200000 + 900))
    ns.db.nagMin = 100000
    eq(ns.NagGap(), 120 * 60, "never longer than the list's last")

    -- A character without alerts is left out.
    ns, cards = boot({ nagMin = 15 })
    ns.db.off.TRAINER, ns.db.off.MAIL, ns.db.off.REPAIR, ns.db.off.BAGS = true, true, true, true
    ns.db.off.RESTED, ns.db.off.PROF = true, true
    ns.SetQuiet("Alt-Realm", true)
    eq(ns.CheckNag(200000 + 900), nil)

    -- The list of the settings, in every language.
    for _, loc in ipairs({ "enUS", "deDE", "ruRU", "zhCN", "plPL", "frFR", "esES", "ptBR" }) do
        Fake({ name = "Me", locale = loc })
        local m = Load()
        eq(m.NagText(0), m.L.SOON_OFF, loc)
        eq(m.NagText(20), m.L.MINUTES:format(20), loc)
        eq(m.NagText(60), m.L.HOURS:format(1), loc)
        local has
        for _, v in ipairs(m.NAGS) do has = has or v == m.DEFAULTS.nagMin end
        eq(has, true, "the default is one of the list")
    end
    PlaySound, GulliToolkit = nil, nil
end)

test("switched on after a login with it paused, it starts: the clock, the tooltips, no old news", function()
    Fake({ level = 20 })
    GulliToolkit = nil
    local ns = Load()
    local kinds, tickers = {}, 0
    ns.Skin.TipProvider = function(kind) kinds[#kinds + 1] = kind end
    ns.db.chars["Alt-Realm"] = { name = "Alt", level = 60, t = W.now, trainer = 60, cooldowns = { CD_MOONCLOTH = W.now - 10 } }
    local real = C_Timer.NewTicker
    C_Timer.NewTicker = function(...) tickers = tickers + 1; return real(...) end
    ns.Pause(true) -- the hub pauses it while it registers
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    eq(tickers, 0); eq(#kinds, 0)
    W.printed = {}
    ns.Pause(false)
    eq(tickers, 1, "the minute's clock runs"); eq(#kinds, 2)
    eq(ns.db.chars[ns.CharKey()].trainer, 20)
    eq(#W.printed, 0, "what waited before is not told as news")
    eq(#ns.CheckAlerts(), 0)
    ns.Pause(true); ns.Pause(false)
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    eq(tickers, 1, "once a session")
    C_Timer.NewTicker = real
end)

test("the bank: the client's tabs, never the keyring, and only what was read at the bank", function()
    Fake({})
    Enum = Enum or {}
    local was = Enum.BagIndex
    Enum.BagIndex = { Keyring = -1 }
    for i = 1, 9 do Enum.BagIndex["CharacterBankTab_" .. i] = 5 + i end
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", false, true)
    W.char.bank[-1] = { { 5, 1 } }  -- a key
    W.char.bank[6] = { { 7, 10 } }
    W.char.bank[14] = { { 8, 2 } }  -- the ninth tab
    W.Fire("BANKFRAME_OPENED")
    local c = ns.db.chars[ns.CharKey()]
    eq(c.bank[7], 10); eq(c.bank[8], 2); eq(c.bank[5], nil, "the keyring is no bank")
    W.char.bank[6] = { { 7, 4 } } -- some taken out
    W.Fire("BAG_UPDATE_DELAYED")
    eq(ns.db.chars[ns.CharKey()].bank[7], 4, "a change at the bank is read")
    W.Fire("BANKFRAME_CLOSED")
    W.char.bank = {} -- away from the bank the game shows nothing
    W.Fire("PLAYERBANKSLOTS_CHANGED"); W.Fire("BAG_UPDATE_DELAYED")
    eq(ns.db.chars[ns.CharKey()].bank[7], 4, "and what was read stays")
    Enum.BagIndex = was
end)

test("a note is cut between letters", function()
    Fake({})
    local ns = Load()
    ns.Snapshot()
    local key = ns.CharKey()
    ns.SetNote(key, ("я"):rep(70))
    eq(ns.db.chars[key].note, ("я"):rep(60))
    ns.SetNote(key, "  short ")
    eq(ns.db.chars[key].note, "short")
    ns.SetNote(key, " ")
    eq(ns.db.chars[key].note, nil)
end)

test("broken saves: every page and alert still works and no character is lost", function()
    Fake({})
    GulliChoresDB = {
        off = 5, hidden = "x", alerted = { ["Alt-Realm:RESTED"] = "x", [3] = 4 }, quiet = 1, mute = "m", skip = { [7] = true },
        soonMin = "ten", cardGap = {}, filter = 3, hudPoint = { "TOP" },
        chars = { [5] = {}, Bad = 7, ["Alt-Realm"] = {
            name = "Alt", realm = "Realm", level = "x", t = "x", money = {}, note = 4, cooldowns = { CD_SALT = "x" }, cdTrade = 5,
            profs = { 3, { name = "Tailoring", skill = 5, cap = 75 } }, lockouts = { {} }, items = "x", bank = { [4] = "x" },
            reps = { [1] = 5, [2] = { n = "City" } }, auctions = { active = "x", endsAll = 5 }, mailUntil = "x", hearth = {} } } }
    local kept = GulliChoresDB
    local ns = Load(true)
    if ns.db ~= kept then GulliChoresDB = kept; W.Fire("ADDON_LOADED", "Gulli-Chores") end
    eq(ns.db, kept)
    eq(ns.db.soonMin, ns.DEFAULTS.soonMin); eq(ns.db.hudPoint, nil); eq(ns.db.filter, "all")
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    W.RunTimers()
    local alt = ns.db.chars["Alt-Realm"]
    eq(alt.name, "Alt"); eq(#alt.profs, 1)
    ns.CheckAlerts(); ns.PruneAlerted(); ns.RepTable(); ns.RealmGold(); ns.Overview("name", false); ns.CardInfo(alt)
    ns.TipLines()
    eq(#ns.Chars(true), 2)
end)

test("a switch's tooltip is a plain sentence, never a line waiting for its numbers", function()
    Fake({})
    local ns = Load()
    for _, key in ipairs(ns.TASKS) do
        local tip = ns.Option(key, true).tip
        assert(tip == nil or not tip:find("%d", 1, true), key .. ": " .. tostring(tip))
    end
end)

W.finish()
