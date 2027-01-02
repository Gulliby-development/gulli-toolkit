-- Run from the repository root: lua5.1 tests/toolkit/test.lua
local W = dofile("tests/toolkit/wow.lua")
local failed, count = 0, 0

-- A font string that remembers what the skin set on it.
function stubText()
    local s = { shown = true }
    function s:SetShown(v) self.shown = v and true or false end
    function s:SetFontObject(o) self.object = o end
    function s:SetFont(_, size) self.size = size end
    return setmetatable(s, { __index = function() return function() end end })
end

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

local function byKey(rows)
    local t = {}
    for _, r in ipairs(rows) do t[r.key] = r end
    return t
end

local QC = { name = "Gulli-QuestCleaner", enabled = true, loaded = true,
             meta = { ["X-Gulli-Module"] = "QuestCleaner", Title = "|cff9ad0ffGulli|r-QuestCleaner" } }

test("a module registers with . and with :", function()
    Fake({})
    Load()
    assert(GulliToolkit.Register({ key = "A", open = function() end }))
    assert(GulliToolkit:Register({ key = "B", open = function() end }))
    assert(GulliToolkit.modules.A and GulliToolkit.modules.B)
    eq(GulliToolkit.Register({ open = function() end }), false, "a module without a key")
end)

test("only installed modules are listed, the known ones first in their order", function()
    Fake({ addons = { { name = "Other", enabled = true, loaded = true },
        { name = "Gulli-GroupBuffs", enabled = false, meta = { ["X-Gulli-Module"] = "GroupBuffs" } },
        { name = "Gulli-MobFinder", enabled = true, loaded = true, meta = { ["X-Gulli-Module"] = "MobFinder" } } } })
    local ns = Load()
    local rows = ns.List()
    eq(#rows, 2, "a module that is not installed and an addon that is not a Gulli module are not listed")
    eq(rows[1].key, "MobFinder")
    eq(rows[2].key, "GroupBuffs")
    eq(rows[1].title, "Mob Finder")
    eq(rows[2].state, "off", "a module switched off in the game stays listed")
    eq(ns.Counts(rows).All.total, 2, "the counts take only installed modules")
end)

test("a module shows up once it is installed", function()
    Fake({ addons = { QC } })
    local ns = Load()
    eq(byKey(ns.List()).Loot, nil)
    GulliToolkit.Register({ key = "Loot", open = function() end })
    eq(byKey(ns.List()).Loot.state, "ready")
end)

test("a registered module is ready, a disabled one is off, an unknown module is listed after", function()
    Fake({ addons = { QC,
        { name = "Gulli-MobFinder", enabled = false, meta = { ["X-Gulli-Module"] = "MobFinder" } },
        { name = "Gulli-Zeta", enabled = true, loaded = true, meta = { ["X-Gulli-Module"] = "Zeta", Title = "|cffffffffGulli|r-Zeta" } } } })
    local ns = Load()
    GulliToolkit.Register({ key = "QuestCleaner", open = function() end, slash = "/gqc" })
    local rows = ns.List()
    local r = byKey(rows)
    eq(r.QuestCleaner.state, "ready")
    eq(r.QuestCleaner.slash, "/gqc")
    eq(r.MobFinder.state, "off")
    eq(r.GroupBuffs, nil, "not installed, not listed")
    eq(rows[#rows].key, "Zeta")
    eq(r.Zeta.title, "Zeta", "the title from the TOC without colour codes or the Gulli prefix")
end)

test("a module that can pause stops and starts at once; not loading it waits for a reload", function()
    Fake({ addons = { QC, { name = "Gulli-Loot", enabled = true, loaded = true, meta = { ["X-Gulli-Module"] = "Loot" } } } })
    local ns = Load()
    local calls = {}
    GulliToolkit.Register({ key = "Loot", open = function() end, summary = function() return "12 rules" end,
                            pause = function(on) calls[#calls + 1] = on end })
    GulliToolkit.Register({ key = "QuestCleaner", open = function() end })
    local r = byKey(ns.List())
    eq(r.Loot.canPause, true)
    eq(r.QuestCleaner.canPause, false, "a module without pause keeps the old switch")
    eq(ns.Switch(r.Loot, false), true)
    eq(calls[1], true, "paused at once")
    eq(W.addons[2].enabled, true, "still loaded in the game")
    r = byKey(ns.List())
    eq(r.Loot.on, false, "the switch shows off")
    eq(r.Loot.paused, true)
    eq(r.Loot.state, "ready")
    eq(ns.NeedsReload(), false, "a pause needs no reload")
    eq(#ns.Summaries(), 0, "a paused module says nothing on the home page")
    eq(#ns.Overview().paused, 1)
    eq(GulliToolkit.IsPaused("Loot"), true)
    ns.Switch(r.Loot, true)
    eq(calls[2], false, "started again at once")
    eq(byKey(ns.List()).Loot.on, true)
    -- The pause is saved: after a reload the module pauses as soon as it registers.
    ns.Switch(byKey(ns.List()).Loot, false)
    local saved = GulliToolkitDB
    Fake({ addons = { QC, { name = "Gulli-Loot", enabled = true, loaded = true, meta = { ["X-Gulli-Module"] = "Loot" } } } })
    GulliToolkitDB = saved
    ns = Load()
    local again
    GulliToolkit.Register({ key = "Loot", open = function() end, pause = function(on) again = on end })
    eq(again, true, "paused again after the reload")
    -- Not loading it at all is the game's list and waits for a reload.
    ns.SetLoaded(byKey(ns.List()).Loot, false)
    eq(W.addons[2].enabled, false)
    eq(byKey(ns.List()).Loot.state, "reload")
    ns.SetLoaded(byKey(ns.List()).Loot, true)
    eq(GulliToolkit.IsPaused("Loot"), false, "loading it again ends the pause")
    -- A module without pause still goes through the game's list.
    ns.Switch(byKey(ns.List()).QuestCleaner, false)
    eq(W.addons[1].enabled, false)
    eq(ns.NeedsReload(), true)
end)

test("switching a module waits for a reload", function()
    Fake({ addons = { QC, { name = "Gulli-MobFinder", enabled = false, meta = { ["X-Gulli-Module"] = "MobFinder" } } } })
    local ns = Load()
    GulliToolkit.Register({ key = "QuestCleaner", open = function() end })
    local r = byKey(ns.List())
    ns.SetEnabled(r.MobFinder, true)
    eq(W.addons[2].enabled, true, "enabled in the addon list")
    eq(W.unsaved, false, "the change is saved at once, so the reload keeps it")
    assert(ns.NeedsReload())
    eq(byKey(ns.List()).MobFinder.state, "reload")
    ns.SetEnabled(byKey(ns.List()).MobFinder, false)
    eq(ns.NeedsReload(), false, "switching back needs no reload")
    ns.SetEnabled(r.QuestCleaner, false)
    eq(W.addons[1].enabled, false)
    eq(byKey(ns.List()).QuestCleaner.on, false)
    assert(ns.NeedsReload())
end)

test("/gulli opens the hub, /gulli <module> opens the module", function()
    Fake({ addons = { QC } })
    local ns = Load()
    local opened = 0
    GulliToolkit.Register({ key = "QuestCleaner", open = function() opened = opened + 1 end })
    SlashCmdList.GULLITOOLKIT("questcleaner")
    eq(opened, 1)
    SlashCmdList.GULLITOOLKIT("  QuestCleaner ")
    eq(opened, 2)
    SlashCmdList.GULLITOOLKIT("nothing")
    assert(W.printed[1]:find("nothing", 1, true), "says the module is unknown")
    SlashCmdList.GULLITOOLKIT("")
    local hub
    for _, f in ipairs(W.frames) do if rawget(f, "_OnShow") then hub = f end end
    assert(hub and hub:IsShown(), "the hub window is open")
    GulliToolkit_Toggle()
    eq(hub:IsShown(), false, "the compartment button closes it again")
end)

test("the hub window builds its rows", function()
    Fake({ addons = { QC } })
    local ns = Load()
    GulliToolkit.Register({ key = "QuestCleaner", open = function() end })
    ns.Toggle()
    ns.Refresh()
    GulliToolkit.Register({ key = "Late", open = function() end })
    eq(#ns.List(), 2, "QuestCleaner and the module that registered late")
end)

test("the hub fits the screen: it shrinks on a small one, the module list scrolls", function()
    Fake({})
    local ns = Load()
    local function near(a, b, msg) assert(math.abs(a - b) < 0.001, (msg or "") .. ": " .. a .. " ~= " .. b) end
    near(ns.HubScale(1, 1920, 1080, 1086, 700), 1080 * 0.9 / 700, "a 0.71 UI scale: 90% of the height")
    near(ns.HubScale(1, 1366, 768, 1086, 700), 768 * 0.9 / 700, "a 768 high screen: as before")
    near(ns.HubScale(1, 1024, 768, 1086, 700), 1024 * 0.96 / 1086, "a narrow screen: by its width")
    near(ns.HubScale(1, 2560, 1440, 1086, 700), 1.6, "a big screen: at most 1.6 times")
    near(ns.HubScale(nil, 1920, 1080, 1086, 700), ns.HubScale(1, 1920, 1080, 1086, 700))
    near(ns.HubScale(1.3, 1920, 1080, 1086, 700), 1080 * 0.98 / 700, "the player's + stops at the screen")
    near(ns.HubScale(0.7, 1366, 768, 1086, 700), 0.7 * 768 * 0.9 / 700, "the player's - makes it smaller")
    near(ns.HubScale(5, 2560, 1440, 1086, 700), 1440 * 0.98 / 700, "the player's scale is capped")
    for _, sz in ipairs({ { 1920, 1080 }, { 1366, 768 }, { 1024, 768 }, { 2560, 1440 }, { 800, 480 } }) do
        local k = ns.HubScale(1.3, sz[1], sz[2], 1086, 700)
        assert(1086 * k <= sz[1] * 0.98 + 0.01 and 700 * k <= sz[2] * 0.98 + 0.01, "fits " .. sz[1] .. "x" .. sz[2])
    end
end)

test("the module list keeps the opened module's row in view", function()
    Fake({})
    local ns = Load()
    eq(ns.SideReveal(300, 400, 500, 30), 300, "a row in view: the list stays")
    eq(ns.SideReveal(0, 400, 500, 30), 130, "jumped to the top: back to the row")
    eq(ns.SideReveal(300, 400, 100, 30), 100, "a row above the view")
    eq(ns.SideReveal(300, 0, 500, 30), 300, "a list not laid out yet stays")
end)

test("categories: known modules have one, others name one, the rest are Other", function()
    Fake({ addons = { QC,
        { name = "Gulli-Zeta", enabled = true, loaded = true, meta = { ["X-Gulli-Module"] = "Zeta", ["X-Gulli-Category"] = "Items" } },
        { name = "Gulli-Eta", enabled = true, loaded = true, meta = { ["X-Gulli-Module"] = "Eta", ["X-Gulli-Category"] = "Nope" } } } })
    local ns = Load()
    GulliToolkit.Register({ key = "Late", open = function() end, category = "Social" })
    local r = byKey(ns.List())
    eq(r.QuestCleaner.category, "Quests")
    eq(r.Zeta.category, "Items", "from the TOC")
    eq(r.Eta.category, "Other", "an unknown category")
    eq(r.Late.category, "Social", "from Register")
    for _, k in ipairs(ns.KNOWN) do
        assert(ns.CATEGORY_OF[k], k .. " has no category")
        assert(ns.T.en["CAT_" .. ns.CATEGORY_OF[k]], "no text for its category")
    end
    local groups = ns.Groups(ns.List())
    eq(groups[1].key, "Quests", "sidebar order")
    eq(groups[#groups].key, "Other", "Other last")
    for _, k in ipairs({ "CraftProfit", "CraftsmansWrit", "Treasury", "Fishing" }) do
        eq(ns.CATEGORY_OF[k], "Crafts", k .. " is in Professions")
    end
    for _, lang in pairs(ns.T) do assert(lang.CAT_Crafts, "CAT_Crafts in every language") end
end)

test("counts, the On/Off filter and the search", function()
    Fake({ addons = { QC, { name = "Gulli-Merchant", enabled = false, meta = { ["X-Gulli-Module"] = "Merchant" } } } })
    local ns = Load()
    GulliToolkit.Register({ key = "QuestCleaner", open = function() end, slash = "/gqc" })
    local rows = ns.List()
    local c = ns.Counts(rows)
    eq(c.All.total, 2, "only installed modules count")
    eq(c.All.on, 1)
    eq(c.Quests.on, 1)
    eq(c.Items.on, 0)
    eq(#ns.Filter(rows, "Quests", "all", ""), 1)
    eq(#ns.Filter(rows, "All", "on", ""), 1)
    eq(#ns.Filter(rows, "Items", "off", ""), 1)
    eq(ns.Filter(rows, "All", "all", "  GQC ")[1].key, "QuestCleaner", "by slash, any case")
    eq(ns.Filter(rows, "Items", "all", "sells gray")[1].key, "Merchant", "by the line about it")
    eq(ns.Filter(rows, "Social", "all", "quest cleaner")[1].key, "QuestCleaner", "a search looks in every category")
    eq(#ns.Filter(rows, "All", "all", "zzz"), 0)
end)

test("a module's options: only valid ones, and the search finds a module by them", function()
    Fake({ addons = { QC } })
    local ns = Load()
    local db = { sell = true }
    GulliToolkit.Register({ key = "QuestCleaner", open = function() end, options = {
        { label = "Sell", get = function() return db.sell end, set = function(on) db.sell = on end,
          icon = "Interface\\Icons\\INV_Misc_Coin_02", tip = "Sells junk at a vendor" },
        { label = "Broken" }, "nonsense" } })
    local row = byKey(ns.List()).QuestCleaner
    eq(#row.options, 1, "only options with a label, get and set")
    eq(row.options[1].icon, "Interface\\Icons\\INV_Misc_Coin_02", "the option keeps its icon")
    eq(ns.Filter(ns.List(), "All", "all", "sell")[1].key, "QuestCleaner", "by an option's label")
    eq(ns.Filter(ns.List(), "All", "all", "junk at a")[1].key, "QuestCleaner", "by an option's tip")
    ns.Toggle()
    local view = ns.View()
    view.query = "nothing like it"
    ns.Refresh()
    view.query = ""
    ns.Refresh()
end)

test("the home page shows the modules' summaries and the feed; a click opens the module", function()
    Fake({ addons = { QC, { name = "Gulli-XP", enabled = true, loaded = true, meta = { ["X-Gulli-Module"] = "XP" } } } })
    local ns = Load()
    local S = ns.Skin
    local win = S.Window(nil, "XP", S.NARROW_W, 300)
    GulliToolkit.Register({ key = "XP", open = function() end, window = function() return win end,
                            summary = function() return "Level 24 in 1 h", "Interface\\Icons\\XP" end })
    GulliToolkit.Register({ key = "QuestCleaner", open = function() end, summary = function() error("boom") end })
    local sums = ns.Summaries()
    eq(#sums, 1, "a summary that fails is left out")
    eq(sums[1].text, "Level 24 in 1 h")
    eq(sums[1].icon, "Interface\\Icons\\XP")
    GulliToolkit.Notify("XP", "Level 23 reached")
    ns.Toggle()
    local view = ns.View()
    eq(view.page, "home", "nothing opened yet: the home page")
    eq(ns.Home():IsShown(), true)
    ns.Enter("XP")
    eq(view.page, "module")
    eq(ns.Home():IsShown(), false, "the module takes the centre")
    eq(ns.Card():IsShown(), true, "a narrow window keeps the card beside it")
    eq(ns.Last(), "XP", "remembered")
    eq(ns.Ago(1000 - 30, 1000), ns.L.AGO_NOW)
    eq(ns.Ago(1000 - 600, 1000), "10 min")
    eq(ns.Ago(1000 - 7300, 1000), "2 h")
    eq(ns.Ago(1000 - 3 * 86400, 1000), "3 d")
    GulliToolkit.ClearFeed()
    eq(#ns.Feed(), 0, "Clear empties the feed")
end)

test("home tiles: the number a line starts with goes big, trouble comes first, a quiet tile goes first", function()
    local mods = {}
    for _, k in ipairs({ "QuestCleaner", "BagSpace", "Merchant", "XP", "Chores", "Loot", "Mail", "GroupBuffs" }) do
        mods[#mods + 1] = { name = "Gulli-" .. k, enabled = true, loaded = true, meta = { ["X-Gulli-Module"] = k } }
    end
    Fake({ addons = mods })
    local ns = Load()
    local sums = {
        QuestCleaner = function() return "Quest log 23 of 25" end,
        BagSpace = function() return "26 free bag slots", nil, { ready = "BAGS" } end,
        Merchant = function() return "3 junk items worth 1g\nsecond line" end,
        XP = function() return "Level 48 in 1 h" end,
        Chores = function() return "Nothing waits", nil, { quiet = true } end,
        Loot = function() return "Maraudon: 0 in log, 8 to pick up", nil, { value = 8, tone = "warn" } end,
        Mail = function() return "5 of 5 entries left", nil, { pips = { 4, 5 }, tone = "nonsense" } end,
        GroupBuffs = function() return "1 buffs missing", nil, { tone = "bad" } end,
    }
    for k, fn in pairs(sums) do GulliToolkit.Register({ key = k, open = function() end, summary = fn }) end
    local by = {}
    for _, s in ipairs(ns.Summaries()) do by[s.row.key] = ns.TileOf(s) end
    eq(by.Merchant.value, "3", "the number the line starts with")
    eq(by.Merchant.label, "junk items worth 1g", "the rest of the first line")
    eq(by.QuestCleaner.value, nil, "a line that starts with a word has no number")
    eq(by.QuestCleaner.label, "Quest log 23 of 25")
    eq(by.Loot.value, "8", "the module names its number")
    eq(by.Loot.label, "Maraudon: 0 in log, 8 to pick up")
    eq(by.Mail.pips[1], 4)
    eq(by.Mail.pips[2], 5)
    eq(by.Mail.tone, nil, "an unknown tone is no tone")
    local tiles = ns.Tiles()
    eq(#tiles, ns.TILES_MAX, "at most TILES_MAX tiles")
    eq(tiles[1].row.key, "GroupBuffs", "bad first")
    eq(tiles[2].row.key, "Loot", "then warn")
    for _, t in ipairs(tiles) do assert(t.row.key ~= "Chores", "the quiet tile is the first to go") end
    tiles = ns.Tiles(nil, { BAGS = true }, "XP", 20)
    eq(#tiles, 6, "the Ready check and the session card take two tiles")
    for _, t in ipairs(tiles) do assert(t.row.key ~= "BagSpace" and t.row.key ~= "XP", t.row.key) end
    eq(tiles[#tiles].row.key, "Chores", "quiet goes last")
    tiles = ns.Tiles(nil, {}, nil, 20)
    eq(#tiles, 8, "with the Ready card off its tile is back")
end)

test("a module's session: a number that can lead, a tile, facts and its part of the tooltip", function()
    local mods = {}
    for _, k in ipairs({ "QuestCleaner", "FarmTrack", "XP" }) do
        mods[#mods + 1] = { name = "Gulli-" .. k, enabled = true, loaded = true, meta = { ["X-Gulli-Module"] = k } }
    end
    Fake({ addons = mods })
    local ns = Load()
    local bars = {}
    for i = 1, 20 do bars[i] = i end
    local xp, farm
    GulliToolkit.Register({ key = "XP", open = function() end, session = function() return xp end })
    GulliToolkit.Register({ key = "FarmTrack", open = function() end, pause = function() end,
        session = function() return farm end })
    GulliToolkit.Register({ key = "QuestCleaner", open = function() end, session = function() error("boom") end })
    local rows = byKey(ns.List())
    eq(ns.SessionOf(rows.XP), nil, "nothing to say")
    eq(ns.SessionOf(rows.QuestCleaner), nil, "an error is no session")
    xp = { value = "19k", unit = "XP / h", line = "Level 48 in 1 h", span = "1 h", bars = bars, at = 990,
           progress = { value = 0.9, extra = 0.5, left = 47, right = "90%" },
           tile = { value = "+22k", label = "XP" }, facts = { "3.1k to hand in", 5, "" },
           tip = { head = "Experience", value = "22k", rows = { { "kills", "61%" }, "junk", { "quests" } } } }
    local s = ns.SessionOf(rows.XP)
    eq(#s.bars, ns.SESSION_BARS, "only the newest bars")
    eq(s.bars[#s.bars], 20)
    eq(s.progress.left, "47")
    assert(math.abs(s.progress.extra - 0.1) < 1e-9, "the lighter part never passes the end")
    eq(s.tile.value, "+22k")
    eq(#s.facts, 1, "only texts are facts")
    eq(#s.tip.rows, 2, "only rows with a left side")
    eq(s.tip.rows[2][2], "")
    xp = { unit = "no value" }
    eq(ns.SessionOf(rows.XP), nil, "neither a value nor a tile is no session")
    farm = { tile = { value = 86, label = "Runecloth", icon = "cloth" } }
    s = ns.SessionOf(rows.FarmTrack)
    eq(s.value, nil, "a tile alone never leads")
    eq(s.tile.value, "86")
    GulliToolkitDB.paused = { FarmTrack = true }
    eq(ns.SessionOf(byKey(ns.List()).FarmTrack), nil, "a paused module gives none")
end)

local function sessionWorld(keys)
    local mods = {}
    for _, k in ipairs(keys or {}) do
        mods[#mods + 1] = { name = "Gulli-" .. k, enabled = true, loaded = true, meta = { ["X-Gulli-Module"] = k } }
    end
    local w = Fake({ addons = mods })
    local ns = Load()
    ns.SesEvent("PLAYER_ENTERING_WORLD", true, false)
    return ns, w
end

test("the session counts honor from one source only", function()
    local ns, w = sessionWorld()
    eq(ns.HonorIn("Boar dies, honorable kill Rank: Scout (Estimated Honor Points: 12)"), 12)
    eq(ns.HonorIn("You have been awarded 1,240 honor points."), 1240)
    eq(ns.HonorIn("You have been awarded 1.240 honor points."), 1240)
    eq(ns.HonorIn("Awarded 12.50 honor."), 12, "two digits after the point are a fraction")
    eq(ns.HonorIn("no number"), nil)
    ns.SesEvent("CHAT_MSG_COMBAT_HONOR_GAIN", "honorable kill (Estimated Honor Points: 12)")
    ns.SesEvent("CURRENCY_DISPLAY_UPDATE", 1792, 500, 12)
    eq(ns.ses.honor, 12, "the same kill told twice counts once")
    ns.SesEvent("CHAT_MSG_COMBAT_HONOR_GAIN", "awarded 30 honor points")
    ns.SesEvent("CURRENCY_DISPLAY_UPDATE", 1792, 530, 30)
    eq(ns.ses.honor, 42)
    eq(ns.ses.honorSrc, "chat")
    -- another character's client: only the honor bar tells, and a new honor level wraps it
    ns, w = sessionWorld()
    w.honor = { 100, 1000 }
    ns.SesEvent("PLAYER_ENTERING_WORLD", true, false)
    w.honor = { 900, 1000 }
    ns.SesEvent("HONOR_XP_UPDATE")
    w.honor = { 50, 1200 }
    ns.SesEvent("HONOR_XP_UPDATE")
    eq(ns.ses.honor, 800 + 100 + 50)
    ns.SesEvent("CURRENCY_DISPLAY_UPDATE", 1, 10, 10)
    eq(ns.ses.honor, 950, "another currency is not honor")
    -- honorable kills: the lifetime number when the game has it, else the events
    w.hk = 100
    ns.SesEvent("PLAYER_ENTERING_WORLD", true, false)
    w.hk = 103
    ns.SesEvent("PLAYER_PVP_KILLS_CHANGED")
    eq(ns.ses.hk, 3)
    GetPVPLifetimeStats = nil
    ns.SesEvent("PLAYER_ENTERING_WORLD", true, false)
    ns.SesEvent("PLAYER_PVP_KILLS_CHANGED")
    ns.SesEvent("PLAYER_PVP_KILLS_CHANGED")
    eq(ns.ses.hk, 2)
    -- a secret amount is left alone
    issecretvalue = function(v) return v == "secret" end
    ns.SesEvent("CHAT_MSG_COMBAT_HONOR_GAIN", "secret")
    ns.SesEvent("CURRENCY_DISPLAY_UPDATE", 1792, 5, "secret")
    eq(ns.ses.honor, 0)
    issecretvalue = nil
end)

test("the session's gold is what was earned: loot, quests, vendors, less repairs", function()
    local ns, w = sessionWorld()
    local function gain(n) w.money = w.money + n; ns.SesEvent("PLAYER_MONEY") end
    gain(500)
    eq(ns.ses.gold.loot, 500)
    -- a quest: its money comes after the event, or just before it
    ns.SesEvent("QUEST_TURNED_IN", 1, 100, 300)
    gain(300)
    eq(ns.ses.gold.quest, 300)
    eq(ns.ses.gold.loot, 500, "the reward is not loot too")
    gain(200)
    ns.SesEvent("QUEST_TURNED_IN", 2, 100, 200)
    eq(ns.ses.gold.quest, 500)
    eq(ns.ses.gold.loot, 500, "money that came first moves from loot to the quest")
    eq(ns.ses.quests, 2)
    -- the mailbox only moves money
    MailFrame = { IsShown = function() return true end }
    ns.SesEvent("MAIL_SHOW")
    gain(10000)
    gain(-4000)
    MailFrame = { IsShown = function() return false end }
    ns.SesEvent("MAIL_CLOSED")
    eq(ns.SesEarned(), 1000)
    -- a vendor: a sale counts, a purchase does not, a repair is taken off
    MerchantFrame = { IsShown = function() return true end }
    w.repair = 150
    ns.SesEvent("MERCHANT_SHOW")
    gain(250)
    eq(ns.ses.gold.vendor, 250)
    gain(-90)
    eq(ns.ses.gold.repair, 0, "a purchase is no repair")
    w.repair = 0
    gain(-150)
    eq(ns.ses.gold.repair, 150)
    -- the bill may also drop a moment after the money left
    w.repair = 40
    ns.SesEvent("UPDATE_INVENTORY_DURABILITY")
    gain(-40)
    w.repair = 0
    ns.SesEvent("UPDATE_INVENTORY_DURABILITY")
    eq(ns.ses.gold.repair, 190)
    -- a guild repair costs the character nothing
    w.repair = 70
    ns.SesEvent("UPDATE_INVENTORY_DURABILITY")
    w.repair = 0
    ns.SesEvent("UPDATE_INVENTORY_DURABILITY")
    eq(ns.ses.gold.repair, 190)
    eq(ns.SesEarned(), 500 + 500 + 250 - 190)
    -- a close event that never came: the flag ends when the game says the window is gone
    MerchantFrame = { IsShown = function() return false end }
    gain(60)
    eq(ns.ses.gold.loot, 560)
end)

test("the session's loot is told by the whole name of the character", function()
    local ns, w = sessionWorld()
    w.quality = { ["2"] = 3, ["3"] = 4 }
    local nameUtil = NameUtil
    NameUtil = { GetUnmodifiedUnitFullName = function() return "Tester Rainy" end }
    local function loot(id, name, who)
        ns.SesEvent("CHAT_MSG_LOOT", "You receive loot: |cff0070dd|Hitem:" .. id .. "::::|h[" .. name .. "]|h|r.", who)
    end
    loot(3, "Epic Blade", "Tester Storm")
    eq(ns.ses.best, nil, "someone else with our first name")
    loot(2, "Blue Staff", "Tester Rainy")
    eq(ns.ses.best and ns.ses.best.name, "Blue Staff")
    NameUtil = nameUtil
end)

test("the session keeps kills, deaths and the best loot, and a reload keeps the session", function()
    local ns, w = sessionWorld()
    ns.SesEvent("CHAT_MSG_COMBAT_XP_GAIN", "Boar dies, you gain 45 experience.")
    ns.SesEvent("CHAT_MSG_COMBAT_XP_GAIN", "no number")
    ns.SesEvent("PLAYER_DEAD")
    eq(ns.ses.kills, 1)
    eq(ns.ses.deaths, 1)
    w.quality = { ["1"] = 2, ["2"] = 3, ["3"] = 4, ["4"] = 3 }
    local function loot(id, name, who, guid)
        ns.SesEvent("CHAT_MSG_LOOT", "You receive loot: |cff0070dd|Hitem:" .. id .. "::::|h[" .. name .. "]|h|r.", who,
            nil, nil, nil, nil, nil, nil, nil, nil, nil, guid)
    end
    loot(1, "Green Belt", "Tester")
    eq(ns.ses.best, nil, "an uncommon item is not worth a word")
    loot(3, "Epic Blade", "Other-Realm", "Player-9")
    eq(ns.ses.best, nil, "someone else's loot")
    loot(2, "Blue Staff", "Tester-Realm")
    eq(ns.ses.best.name, "Blue Staff")
    loot(3, "Epic Blade", nil, w.GUID)
    eq(ns.ses.best.name, "Epic Blade")
    loot(4, "Blue Ring", "Tester")
    eq(ns.ses.best.name, "Epic Blade", "a lower quality does not replace it")
    -- a /reload goes on, a loading screen too, a login starts anew
    ns.ses, ns.sesBusy = nil, nil
    ns.SesEvent("PLAYER_ENTERING_WORLD", false, true)
    eq(ns.ses.kills, 1)
    ns.SesEvent("PLAYER_ENTERING_WORLD", false, false)
    eq(ns.ses.deaths, 1)
    ns.SesEvent("PLAYER_LOGOUT")
    ns.SesEvent("PLAYER_ENTERING_WORLD", true, false)
    eq(ns.ses.kills, 1, "a quick relog keeps the session")
    local clock = time
    time = function() return clock() + ns.Skin.RELOG_KEEP + 1 end
    ns.SesEvent("PLAYER_ENTERING_WORLD", true, false)
    time = clock
    eq(ns.ses.kills, 0)
    eq(GulliToolkitCharDB.session, ns.ses)
    -- an older save without a field
    GulliToolkitCharDB.session = { t = 5, kills = 7, gold = { loot = 9 } }
    ns.ses = nil
    ns.SesEvent("PLAYER_ENTERING_WORLD", false, true)
    eq(ns.ses.kills, 7)
    eq(ns.ses.gold.repair, 0)
    eq(ns.ses.honor, 0)
    eq(ns.Num(1240), "1 240")
    eq(ns.Num(999), "999")
    eq(ns.Num(1234567), "1 234 567")
end)

test("the session card: who leads, the tiles under it, the facts and the tooltip", function()
    local ns, w = sessionWorld({ "XP", "InstanceLimit", "FarmTrack" })
    local card = ns.SessionCard()
    eq(card.empty, true, "nothing happened yet")
    local xp, runs, farm
    GulliToolkit.Register({ key = "XP", open = function() end, session = function() return xp end })
    GulliToolkit.Register({ key = "InstanceLimit", open = function() end, session = function() return runs end })
    GulliToolkit.Register({ key = "FarmTrack", open = function() end, session = function() return farm end })
    -- everything at once: XP leads, gold, honor and the dungeons stand under it
    xp = { value = "19k", unit = "XP / h", line = "Level 48 in 1 h", span = "2 h 40 min", at = 1000,
           tile = { value = "+50k", label = "XP" }, facts = { "3.1k to hand in" },
           tip = { head = "Experience", value = "50k", rows = { { "kills", "61%" } } } }
    runs = { value = "2", unit = "dungeons", at = 400, tile = { value = "2", label = "Dungeons" },
             tip = { head = "Dungeons", value = "2", rows = { { "Maraudon", "41 min" } } } }
    farm = { tile = { value = "86", label = "Runecloth" } }
    w.money = 5000; ns.SesEvent("PLAYER_MONEY")
    ns.SesEvent("CHAT_MSG_COMBAT_HONOR_GAIN", "awarded 1240 honor")
    for _ = 1, 3 do ns.SesEvent("CHAT_MSG_COMBAT_XP_GAIN", "you gain 45 experience") end
    ns.SesEvent("PLAYER_DEAD")
    card = ns.SessionCard()
    eq(card.hero.key, "XP")
    eq(card.span, "2 h 40 min", "the leader's own span")
    eq(#card.stats, ns.SES_STATS)
    eq(card.stats[1].key, "Gold")
    eq(card.stats[2].key, "Honor")
    eq(card.stats[2].value, "+1 240")
    eq(card.stats[3].key, "InstanceLimit")
    eq(card.facts[1], "Kills: 3", "what found no tile is a fact")
    eq(card.facts[2], "Deaths: 1")
    eq(card.facts[3], "3.1k to hand in")
    eq(card.tip[1].head, "Experience")
    eq(card.tip[#card.tip].head, "Other")
    eq(card.tip[#card.tip].rows[1][2], "3")
    -- no XP for a quarter of an hour: honor, gained just now, leads
    xp.at = 1000 - ns.SES_RECENT - 1
    card = ns.SessionCard()
    eq(card.hero.key, "Honor")
    eq(card.hero.unit, "honor / h")
    eq(card.stats[1].key, "Gold")
    eq(card.stats[3].key, "FarmTrack", "the tiles keep their order, XP last")
    -- at the top level there is no XP: honor, then the dungeons, then gold
    xp = nil
    card = ns.SessionCard(nil, 1000)
    eq(card.hero.key, "Honor")
    card = ns.SessionCard(nil, 1000 + ns.SES_RECENT + 1)
    eq(card.hero.key, "Honor", "nobody gained lately: the first of the order")
    ns.ses.honor = 0
    runs.at = 1000
    card = ns.SessionCard()
    eq(card.hero.key, "InstanceLimit")
    eq(card.stats[1].key, "Gold")
    eq(card.stats[2].key, "FarmTrack")
    eq(card.stats[3].key, "kills", "a free place takes a small counter")
    eq(card.facts[1], "Deaths: 1")
    runs, farm = nil, nil
    card = ns.SessionCard()
    eq(card.hero.key, "Gold")
    eq(card.hero.unit, "/ h")
    eq(#card.stats, 2)
    -- only small counters: the first one leads
    ns.ses.gold.loot = 0
    card = ns.SessionCard()
    eq(card.hero.key, "kills")
    eq(card.hero.value, "3")
    eq(card.hero.unit, "Kills")
    eq(card.stats[1].key, "deaths")
    -- the best loot is the last fact and a line of the tooltip
    ns.ses.best = { name = "Epic Blade", q = 4 }
    card = ns.SessionCard()
    assert(card.facts[#card.facts]:find("Epic Blade", 1, true), "the best loot is a fact")
    assert(card.tip[#card.tip].rows[#card.tip[#card.tip].rows][2]:find("Epic Blade", 1, true))
end)

test("the session card's gold is an estimate when a module tells what the loot is worth", function()
    local ns, w = sessionWorld({ "FarmTrack" })
    local farm
    GulliToolkit.Register({ key = "FarmTrack", open = function() end, session = function() return farm end })
    local function gold(card)
        for _, g in ipairs(card.tip or {}) do if g.head == "Gold" then return g end end
    end
    local function plain(text) return (text:gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    w.money = 20000; ns.SesEvent("PLAYER_MONEY")
    ns.SesEvent("MERCHANT_SHOW"); w.money = 50000; ns.SesEvent("PLAYER_MONEY"); ns.SesEvent("MERCHANT_CLOSED")
    local card = ns.SessionCard()
    eq(ns.SesEarned(), 50000)
    eq(#gold(card).rows, 2, "looted and sold")
    local before = plain(gold(card).value)
    -- the loot is worth 12 gold: it replaces the sales, since what was sold is in the worth
    farm = { worth = 120000 }
    card = ns.SessionCard()
    eq(card.hero.key, "Gold", "a worth alone gives no tile and no leader of its own")
    local g = gold(card)
    eq(#g.rows, 2)
    eq(g.rows[1][1], "Loot")
    eq(g.rows[2][1], "Loot worth (estimate)")
    assert(plain(g.value) ~= before, "the total is the estimate")
    assert(plain(g.value):find("14"), plain(g.value))
    -- nothing earned yet, but loot in the bags: the gold shows
    ns.SesStart(time())
    card = ns.SessionCard()
    eq(card.hero.key, "Gold")
    -- a worth that is no plain number is left out
    farm = { worth = "many" }
    eq(ns.SessionCard().empty, true)
    -- crafting that cost more than it made: the estimate goes down, the vendor sales stay out
    ns.SesEvent("MERCHANT_SHOW"); w.money = w.money + 30000; ns.SesEvent("PLAYER_MONEY"); ns.SesEvent("MERCHANT_CLOSED")
    farm = { worth = -5000 }
    card = ns.SessionCard()
    g = gold(card)
    assert(plain(g.value):find("^%-50s"), plain(g.value))
    eq(g.rows[#g.rows][3], true, "a loss shows as bad")
    -- a worth of 0 still keeps the sales out (what was sold was crafted and counted there)
    farm = { worth = 0 }
    g = gold(ns.SessionCard())
    assert(not plain(g.value):find("30s"), plain(g.value))
end)

test("the home page always shows the session card, empty at first", function()
    local ns, w = sessionWorld({ "XP" })
    local xp
    GulliToolkit.Register({ key = "XP", open = function() end, session = function() return xp end })
    ns.Toggle()
    local home = ns.Home()
    eq(home.session:IsShown(), true)
    eq(home.sesEmpty:IsShown(), true, "nothing yet: the card says what will come")
    eq(home.sesFull:IsShown(), false)
    eq(home.session.data.hero, nil)
    xp = { value = "19k", bars = { 1, 2, 3 }, progress = { value = 0.5, left = 47, right = "50%" } }
    ns.Refresh()
    eq(home.sesEmpty:IsShown(), false)
    eq(home.session.data.hero.row.key, "XP", "a click opens the module that leads")
    eq(home.sesBar:IsShown(), true)
    xp = nil
    w.money = 900; ns.SesEvent("PLAYER_MONEY")
    eq(home.session.data.hero.row, nil, "the core's own source opens nothing")
    eq(home.sesBar:IsShown(), false, "no level bar without a level")
    home.sessionOpen:GetScript("OnEnter")(home.sessionOpen)
    home.sessionOpen:GetScript("OnClick")(home.sessionOpen)
    eq(home.ready:IsShown(), true)
    ns.ReadySet("show", false)
    ns.Refresh()
    eq(ns.Home().ready:IsShown(), false, "the Ready card is a setting")
end)

test("a click on the session card's gold opens Farm Tracker on its Session tab", function()
    local ns, w = sessionWorld({ "FarmTrack" })
    local page, opened = 0, 0
    GulliToolkit.Register({ key = "FarmTrack", open = function() opened = opened + 1 end, pause = function() end,
        session = function() return nil end, sessionPage = function() page = page + 1 end })
    ns.Toggle()
    local home = ns.Home()
    w.money = 900; ns.SesEvent("PLAYER_MONEY")
    ns.Refresh()
    eq(home.session.data.hero.key, "Gold")
    eq(home.session.data.hero.row.key, "FarmTrack", "the gold opens Farm Tracker")
    home.sessionOpen:GetScript("OnClick")(home.sessionOpen)
    eq(opened, 1, "Farm Tracker opens")
    eq(page, 1, "on its Session tab")
    -- paused: the gold opens nothing, and a click does nothing
    local function row() for _, r in ipairs(ns.List()) do if r.key == "FarmTrack" then return r end end end
    ns.Switch(row(), false)
    ns.Refresh()
    eq(row().paused, true, "paused")
    eq(ns.SessionCard().hero.row, nil, "a paused Farm Tracker is not opened")
    home.session.data = ns.SessionCard()
    home.sessionOpen:GetScript("OnClick")(home.sessionOpen)
    eq(page, 1)
end)

test("without Farm Tracker the session card's gold opens nothing", function()
    local ns, w = sessionWorld({ "XP" })
    ns.Toggle()
    w.money = 900; ns.SesEvent("PLAYER_MONEY")
    ns.Refresh()
    eq(ns.Home().session.data.hero.key, "Gold")
    eq(ns.Home().session.data.hero.row, nil)
    ns.Home().sessionOpen:GetScript("OnClick")(ns.Home().sessionOpen)
end)

test("the Recent feed joins lines of one module that follow each other", function()
    Fake({ addons = { QC } })
    local ns = Load()
    GulliToolkit.Notify("XP", "one")
    GulliToolkit.Notify("AutoQuest", "a")
    GulliToolkit.Notify("AutoQuest", "b")
    GulliToolkit.Notify("AutoQuest", "c")
    GulliToolkit.Notify("XP", "two")
    local rows = ns.FeedRows()
    eq(#rows, 3)
    eq(rows[1].text, "two")
    eq(rows[1].n, 1)
    eq(rows[2].key, "AutoQuest")
    eq(rows[2].text, "c", "the newest text")
    eq(rows[2].n, 3)
    eq(rows[3].text, "one", "the same module again after another is a row of its own")
end)

test("the Ready ring gives each check a run of marks with a dark one between", function()
    Fake({})
    local ns = Load()
    local marks = ns.RingTicks({ { ok = false }, { ok = true }, { ok = true } }, 12)
    eq(marks[1], false)
    eq(marks[3], false)
    eq(marks[4], nil, "the gap after the first check")
    eq(marks[5], true)
    eq(marks[8], nil)
    eq(marks[11], true)
    eq(marks[12], nil)
    marks = ns.RingTicks({ { ok = true } }, 12)
    eq(marks[12], true, "one check: a whole ring")
    local frac, mark = ns.ReadyBar(5, 10)
    eq(frac, 0.25, "the limit sits in the middle of the bar")
    eq(mark, 0.5)
    eq((ns.ReadyBar(50, 10)), 1, "never past the end")
    frac, mark = ns.ReadyBar(3, 0)
    eq(frac, 1, "no limit: a full bar")
    eq(mark, nil, "and no mark")
end)

test("Unlock frames is a link in the header; the Setup page holds the presets and the hub's switches", function()
    Fake({ addons = { QC } })
    local ns = Load()
    local shown = false
    GulliToolkit.Register({ key = "QuestCleaner", open = function() end,
        frames = { { key = "bar", label = "Bar", get = function() return shown end, set = function(v) shown = v end } } })
    ns.Toggle()
    local link = ns.UnlockLink()
    eq(link.text:GetText(), ns.L.UNLOCK)
    eq(link.count:GetText(), "0/1", "the frames that show, counted")
    shown = true
    ns.Refresh()
    eq(link.count:GetText(), "1/1")
    link:GetScript("OnClick")(link)
    eq(ns.moving, true, "a click starts the Unlock mode")
    ns.SetMoving(false)
    ns.OpenSetupPage()
    local view = ns.View()
    eq(view.page, "setup")
    eq(ns.Home():IsShown(), false)
    local page = ns.SetupPage()
    eq(page:IsShown(), true)
    page.scale.plus:GetScript("OnClick")(page.scale.plus)
    eq(GulliToolkitDB.scale, 1.1, "the window size moved here")
    page.scale.minus:GetScript("OnClick")(page.scale.minus)
    eq(GulliToolkitDB.scale, 1)
end)

test("the Setup page: the board switches a module, a waiting reload has its button", function()
    Fake({ addons = { QC, { name = "Gulli-Merchant", enabled = false, meta = { ["X-Gulli-Module"] = "Merchant" } },
                      { name = "Gulli-Loot", enabled = true, loaded = true, meta = { ["X-Gulli-Module"] = "Loot" } } } })
    local ns = Load()
    ns.Toggle()
    ns.OpenSetupPage()
    local page = ns.SetupPage()
    local board = page.board
    eq(board.shown, 3, "every installed module has an icon")
    eq(board.groups, 3, "a line per group that has modules")
    eq(page.waits, 0)
    eq(page.waitChip:IsShown(), false, "no reload button while nothing waits")
    local merchant
    for i = 1, board.shown do
        if board.icons[i].row.key == "Merchant" then merchant = board.icons[i] end
    end
    assert(merchant, "Merchant is on the board")
    eq(merchant.row.on, false)
    eq(merchant.dotIn:IsShown(), true, "off shows as a hollow dot, not by colour alone")
    merchant:GetScript("OnClick")(merchant)
    eq(byKey(ns.List()).Merchant.on, true, "a click on the icon switches the module on")
    eq(merchant.row.state, "reload", "the board shows the new state")
    eq(merchant.dotIn:IsShown(), false)
    eq(page.waits, 1)
    eq(page.waitChip:IsShown(), true, "the reload that waits is on the page")
    eq(W.reloaded, false, "the click that switches does not reload")
    page.waitChip:GetScript("OnClick")(page.waitChip)
    eq(W.reloaded, true, "its own click reloads")
    merchant:GetScript("OnClick")(merchant)
    eq(byKey(ns.List()).Merchant.on, false, "and a second click switches it off again")
end)

test("the Setup page: preset cards show their installed modules, the tools are tiles", function()
    Fake({ addons = { QC, { name = "Gulli-Merchant", enabled = false, meta = { ["X-Gulli-Module"] = "Merchant" } },
                      { name = "Gulli-Loot", enabled = true, loaded = true, meta = { ["X-Gulli-Module"] = "Loot" } } } })
    local ns = Load()
    ns.Toggle()
    ns.OpenSetupPage()
    local page = ns.SetupPage()
    eq(#page.presets, #ns.PRESETS)
    local have = byKey(ns.List())
    for i, p in ipairs(ns.PRESETS) do
        local n = 0
        for _, k in ipairs(p.modules) do if have[k] then n = n + 1 end end
        eq(page.presets[i].shown, n, p.key .. ": one small icon per installed module of the preset")
    end
    local min
    for _, c in ipairs(page.presets) do if c.key == "Minimum" then min = c end end
    min.apply:GetScript("OnClick")(min.apply)
    local now = byKey(ns.List())
    eq(now.Merchant.on, true, "Apply switches the preset's modules on")
    eq(now.Loot.on, false, "and the others off")
    eq(page.protect.value:GetText(), 0, "the protected items, counted on their tile")
    GulliToolkit.Protect(6948, true)
    ns.Refresh()
    eq(page.protect.value:GetText(), 1)
    page.protect:GetScript("OnClick")(page.protect)
    eq(ns.View().page, "protect")
    eq(ns.View().from, "setup", "a tool's page goes back to Setup")
    ns.OpenSetupPage()
    page.transfer:GetScript("OnClick")(page.transfer)
    eq(ns.View().page, "transfer")
    ns.OpenSetupPage()
    local pins = page.pins
    eq(pins.shown, 4, "the hub's button and one icon per installed module")
    eq(pins.icons[1].on, true, "the hub's own button is there from the start")
    eq(pins.count, 1, "and no module's")
    assert(pins.size >= 26, "big enough for a finger")
    pins.icons[1]:GetScript("OnClick")(pins.icons[1])
    eq(ns.MinimapShown(), false, "a click on the hub's icon hides its button")
    eq(pins.icons[1].dot:IsShown(), false, "the dot goes with it, not only the colour")
    pins.icons[1]:GetScript("OnClick")(pins.icons[1])
    eq(ns.MinimapShown(), true)
    local loot
    for i = 1, pins.shown do if pins.icons[i].row.key == "Loot" then loot = pins.icons[i] end end
    loot:GetScript("OnClick")(loot)
    eq(ns.Pinned("Loot"), true, "a click on a module's icon puts its button at the minimap")
    eq(loot.dot:IsShown(), true)
    eq(pins.hint:GetText(), ns.L.PIN_N:format(2, 4))
    loot:GetScript("OnClick")(loot)
    eq(ns.Pinned("Loot"), false, "and a second click takes it away")
end)

test("every texture path is written with double backslashes", function()
    local p = io.popen("ls Gulli-*/*.lua")
    for file in p:lines() do
        local n = 0
        for line in io.lines(file) do
            n = n + 1
            -- "Interface\Icons" in the source; a single backslash is eaten as an escape and
            -- the icon comes out empty.
            assert(not line:find('"Interface\\[^\\]'), file .. ":" .. n .. ": a path with a single backslash")
        end
    end
    p:close()
end)

test("the hub's emblem has a clear background", function()
    local f = assert(io.open("Gulli-Toolkit/Art/Mark.tga", "rb"))
    local data = f:read("*a")
    f:close()
    local w = data:byte(13) + data:byte(14) * 256
    local h = data:byte(15) + data:byte(16) * 256
    eq(#data, 18 + w * h * 4, "32 bit, not packed")
    local function alpha(x, y) return data:byte(18 + (y * w + x) * 4 + 4) end
    eq(alpha(0, 0), 0, "top left")
    eq(alpha(w - 1, 0), 0, "top right")
    eq(alpha(0, h - 1), 0, "bottom left: a picture with its own background shows as a pale square")
    eq(alpha(w - 1, h - 1), 0, "bottom right")
    local clear, some = 0, 0
    for y = 0, h - 1, 8 do
        for x = 0, w - 1, 8 do
            if alpha(x, y) == 0 then clear = clear + 1 else some = some + 1 end
        end
    end
    assert(some > 0 and clear > some / 4, "the emblem is a shape, not a filled square")
end)

test("the hub opens the module that was open last, back goes home and stays there", function()
    Fake({ addons = { QC } })
    local ns = Load()
    local S = ns.Skin
    local win = S.Window(nil, "Quest Cleaner", S.WIDE_W, 300)
    GulliToolkit.Register({ key = "QuestCleaner", open = function() end, window = function() return win end })
    ns.Toggle()
    ns.Enter("QuestCleaner")
    eq(ns.Card():IsShown(), false, "a wide window takes the whole centre")
    local _, hub = ns.View()
    hub:Hide()
    hub:GetScript("OnHide")()
    eq(win.docked, false)
    ns.Toggle()
    eq(ns.View().inside, "QuestCleaner", "opened where the player left it")
    win.dockOpts.back(win)
    eq(ns.View().page, "home")
    eq(ns.Last(), nil, "back to home: the hub opens on home next time")
    hub:Hide()
    hub:GetScript("OnHide")()
    ns.Toggle()
    eq(ns.View().inside, nil)
end)

test("presets switch their modules on and the others off; a group switches together", function()
    Fake({ addons = { QC, { name = "Gulli-Merchant", enabled = false, meta = { ["X-Gulli-Module"] = "Merchant" } },
                      { name = "Gulli-Loot", enabled = true, meta = { ["X-Gulli-Module"] = "Loot" } } } })
    local ns = Load()
    for _, p in ipairs(ns.PRESETS) do
        assert(ns.T.en["PRESET_" .. p.key], "no text for preset " .. p.key)
        assert(type(p.icon) == "string" and p.icon:find("^Interface\\Icons\\"), "no icon for preset " .. p.key)
        for _, k in ipairs(p.modules) do assert(ns.CATEGORY_OF[k], p.key .. ": unknown module " .. k) end
    end
    eq(ns.ApplyPreset("Minimum"), 3, "QuestCleaner and Loot off, Merchant on")
    local r = byKey(ns.List())
    eq(r.Merchant.on, true)
    eq(r.QuestCleaner.on, false)
    eq(r.Loot.on, false)
    eq(ns.ApplyPreset("Minimum"), 0, "nothing left to switch")
    eq(ns.ApplyPreset("Nope"), 0)
    eq(ns.SetGroup("Quests", true), 1)
    eq(byKey(ns.List()).QuestCleaner.on, true)
    eq(ns.SetGroup("Items", false), 1)
    eq(byKey(ns.List()).Merchant.on, false)
end)

test("/gulli move unlocks every module's frames, reset goes back to defaults", function()
    Fake({ addons = { QC } })
    local ns = Load()
    local moving, reset
    GulliToolkit.Register({ key = "QuestCleaner", open = function() end,
        move = function(on) moving = on end, reset = function() reset = true end })
    GulliToolkit.Register({ key = "Broken", open = function() end, move = function() error("x") end })
    SlashCmdList.GULLITOOLKIT("move")
    eq(moving, true)
    eq(ns.moving, true)
    SlashCmdList.GULLITOOLKIT("move")
    eq(moving, false)
    eq(ns.Reset(byKey(ns.List()).QuestCleaner), true)
    eq(reset, true)
    eq(ns.Reset(byKey(ns.List()).Broken), false, "no reset: nothing to do")
end)

test("export carries settings only, and import checks, limits and waits for the reload", function()
    Fake({ addons = { { name = "Gulli-XP", enabled = true, loaded = true,
        meta = { ["X-Gulli-Module"] = "XP", SavedVariables = "GulliXPDB", SavedVariablesPerCharacter = "GulliXPCharDB" } },
        { name = "Gulli-Merchant", enabled = true, loaded = true,
        meta = { ["X-Gulli-Module"] = "Merchant", SavedVariables = "GulliMerchantDB" } } } })
    local ns = Load()
    local XPDEF = { bar = false, alpha = 100, text = "all" }
    GulliToolkit.Register({ key = "XP", open = function() end,
        export = function() return { { db = "GulliXPDB", keys = XPDEF } } end })
    GulliToolkit.Register({ key = "Merchant", open = function() end,
        export = function() return { { db = "GulliMerchantDB", path = "prefs", keys = { sell = true } },
                                     { db = "GulliMerchantDB", also = { "junk" } } } end })
    GulliXPDB = { bar = true, alpha = 80, text = 'a "b" | c\\n', point = { "CENTER", 0, -120 } }
    GulliXPCharDB = { s = { gained = 999 }, levels = { 1, 2 } }
    GulliMerchantDB = { prefs = { sell = false }, junk = { [6948] = true, [2.5] = -3 },
        history = { { at = 1 } }, markets = { x = 1 }, chars = { a = 1 } }
    GulliToolkitDB.protected = { [6948] = true }
    GulliToolkitDB.feed = { { text = "x" } }
    local line = ns.Export()
    eq(line:sub(1, 7), "GULLI2:", "the new prefix")
    assert(not line:find("|", 1, true), "no | that the edit box would eat")
    assert(not line:find("\n", 1, true), "one line")
    for _, word in ipairs({ "markets", "history", "chars", "point", "feed", "GulliXPCharDB", "levels" }) do
        assert(not line:find(word, 1, true), "no data in the export: " .. word)
    end
    -- importing changes nothing live: it waits for the reload
    local liveXP, liveM = GulliXPDB, GulliMerchantDB
    liveXP.alpha, liveM.prefs.sell, liveM.junk = 50, true, {}
    GulliToolkitDB.protected = {}
    eq(ns.Import("  " .. line .. "\n"), 3, "the toolkit's, XP's and Merchant's tables")
    eq(GulliXPDB.alpha, 50, "live table untouched before the reload")
    assert(GulliToolkitDB.pendingImport, "waits in pendingImport")
    -- the reload: each table gets its part when its addon loads
    ns.ApplyImport()
    eq(GulliXPDB, liveXP, "the same table, filled in place")
    eq(GulliXPDB.alpha, 80)
    eq(GulliXPDB.text, 'a "b" | c\\n', "quotes, pipes and backslashes survive")
    eq(GulliMerchantDB.prefs.sell, false, "a setting inside a table")
    eq(GulliMerchantDB.junk[6948], true)
    eq(GulliMerchantDB.junk[2.5], -3)
    eq(GulliMerchantDB.history[1].at, 1, "data stays as it was")
    eq(GulliToolkitDB.protected[6948], true)
    eq(GulliToolkitDB.pendingImport, nil, "all laid in")

    -- a table whose addon has not loaded yet waits for it
    GulliXPDB = nil
    ns.Import(line)
    ns.ApplyImport()
    assert(GulliToolkitDB.pendingImport, "XP's part still waits")
    GulliXPDB = {}
    ns.ApplyImport()
    eq(GulliXPDB.alpha, 80)
    eq(GulliToolkitDB.pendingImport, nil)

    -- types, unknown keys, numbers and limits
    GulliToolkitDB.pendingImport = nil
    eq(ns.Import('GULLI2:{"GulliXPDB"={"alpha"="big";"bar"=T;"spy"=1;};}'), 1)
    local list = GulliToolkitDB.pendingImport.list
    eq(#list, 1, "a wrong type and an unknown key are dropped")
    eq(list[1].key, "bar")
    eq(ns.Import('GULLI2:{"GulliXPDB"={"alpha"=1e999;};}'), nil, "inf is refused")
    eq(ns.Import('GULLI2:{"GulliXPDB"={"alpha"=-1e999;};}'), nil, "-inf is refused")
    local n, why = ns.Import("GULLI2:" .. string.rep("x", 1024 * 1024))
    eq(n, nil); eq(why, "big", "a line of 1 MB is refused with its own reason")
    local nodes = { "GULLI2:{" }
    for i = 1, 60000 do nodes[#nodes + 1] = i .. "=T;" end
    nodes[#nodes + 1] = "}"
    eq(ns.Import(table.concat(nodes)), nil, "too many values")
    eq(ns.Import('GULLI2:{"GulliX"={"a"="' .. string.rep("y", 5000) .. '";};}'), nil, "a text too long")
    eq(ns.Import('GULLI2:{"GulliEvilDB"={"a"=1;};}'), 0, "a table no module names is not set")
    eq(GulliEvilDB, nil)

    -- an old GULLI1 line held whole tables: only the settings come through
    GulliToolkitDB.pendingImport = nil
    eq(ns.Import('GULLI1:{"GulliMerchantDB"={"junk"={7=T;};"markets"={"x"=1;};};}'), 1)
    GulliMerchantDB = { history = {} }
    ns.ApplyImport()
    eq(GulliMerchantDB.junk[7], true)
    eq(GulliMerchantDB.markets, nil, "the old line's data stays out")

    eq(ns.Import("hello"), nil)
    eq(ns.Import("GULLI2:{\"a\"=os.exit();}"), nil, "never runs code")
    eq(ns.Import("GULLI2:{\"a\"=1;"), nil, "broken text")
    eq(print ~= nil and type(print), "function")
end)

test("versions: a newer one in the group is told once, New marks an updated module", function()
    Fake({ addons = { { name = "Gulli-Toolkit", enabled = true, loaded = true, meta = { Version = "1.6.0" } },
        { name = "Gulli-XP", enabled = true, loaded = true, meta = { ["X-Gulli-Module"] = "XP", Version = "1.3.0" } } } })
    local ns = Load()
    GulliToolkit.Register({ key = "XP", open = function() end })
    eq(ns.CompareVersions("1.10.0", "1.9.2"), 1)
    eq(ns.CompareVersions("1.2", "1.2.0"), 0)
    eq(ns.CompareVersions("0.9", "1.0"), -1)
    local msgs = ns.VersionMessages()
    assert(msgs[1]:find("|Core=1.6.0", 1, true) and msgs[1]:find("|XP=1.3.0", 1, true), msgs[1])
    for _, m in ipairs(msgs) do assert(#m <= 240) end
    local newer = ns.ReadVersions("V|Core=1.6.0|XP=1.4.0|Nope=9.0")
    eq(#newer, 1, "only XP is newer, an unknown module is skipped")
    eq(newer[1].key, "XP")
    eq(#ns.ReadVersions("V|XP=1.4.0"), 0, "told once")
    eq(#ns.ReadVersions("V|XP=1.5.0"), 1, "a still newer one is told again")
    eq(#ns.ReadVersions("junk"), 0)

    eq(byKey(ns.List()).XP.new, nil, "the first version seen is not new")
    W.addons[2].meta.Version = "1.4.0"
    eq(byKey(ns.List()).XP.new, true, "updated since the player opened it")
    ns.MarkSeen(byKey(ns.List()).XP)
    eq(byKey(ns.List()).XP.new, nil)
    SlashCmdList.GULLITOOLKIT("help")
    local all = table.concat(W.printed, "\n")
    assert(all:find("/gulli unlock", 1, true), "help names the toolkit's commands")
end)

test("protected items: by id or link, saved, listed, switched off again", function()
    Fake({})
    local ns = Load()
    eq(GulliToolkit.IsProtected(6948), false)
    assert(GulliToolkit.Protect(6948, true))
    assert(GulliToolkit.Protect("|cffffffff|Hitem:2589::::::::60:::::|h[Linen Cloth]|h|r", true))
    eq(GulliToolkit.IsProtected(6948), true)
    eq(GulliToolkit.IsProtected("item:2589"), true, "a link is read as its item id")
    eq(GulliToolkitDB.protected[2589], true, "saved account-wide")
    eq(#ns.Protected(), 2)
    GulliToolkit.Protect(6948, false)
    eq(GulliToolkit.IsProtected(6948), false)
    eq(GulliToolkit.Protect("nothing", true), false, "no item id, nothing saved")
    SlashCmdList.GULLITOOLKIT("protect |Hitem:4306::|h[Silk Cloth]|h")
    eq(GulliToolkit.IsProtected(4306), true, "/gulli protect <link> switches it on")
    SlashCmdList.GULLITOOLKIT("protect |Hitem:4306::|h[Silk Cloth]|h")
    eq(GulliToolkit.IsProtected(4306), false, "and off again")
end)

test("the feed keeps the newest lines first and only the last ones", function()
    Fake({})
    local ns = Load()
    for i = 1, ns.FEED_MAX + 5 do GulliToolkit.Notify("InstanceLimit", "line " .. i) end
    local feed = ns.Feed()
    eq(#feed, ns.FEED_MAX)
    eq(feed[1].text, "line " .. (ns.FEED_MAX + 5))
    eq(feed[1].key, "InstanceLimit")
    eq(GulliToolkit.Notify("X", ""), false, "an empty line is not added")
    ns.Toggle()
    ns.Refresh()
end)

test("every language has every key, with the same placeholders", function()
    Fake({})
    local ns = Load()
    for _, tag in ipairs(ns.TAGS) do
        local t = ns.T[tag]
        assert(t, "no table for " .. tag)
        for key, text in pairs(ns.T.en) do
            assert(t[key], tag .. " misses " .. key)
            for _, p in ipairs({ "%%d", "%%s" }) do
                local _, a = text:gsub(p, "")
                local _, b = t[key]:gsub(p, "")
                assert(a == b, tag .. "." .. key .. " placeholders differ")
            end
        end
        for key in pairs(t) do assert(ns.T.en[key], tag .. " has an extra key " .. key) end
    end
end)

test("the client language picks the table, English is the fallback", function()
    Fake({ locale = "ruRU" })
    local ns = Load()
    eq(ns.L.OPEN, "Открыть")
    Fake({ locale = "koKR" })
    ns = Load()
    eq(ns.L.OPEN, "Open")
end)

test("a module opens inside the hub, goes back, and its command takes it out", function()
    Fake({ addons = { QC, { name = "Gulli-Merchant", enabled = false, loaded = false,
                            meta = { ["X-Gulli-Module"] = "Merchant" } } } })
    local ns = Load()
    local S = ns.Skin
    local win = S.Window(nil, "Quest Cleaner", S.NARROW_W, 300)
    local opened = 0
    GulliToolkit.Register({ key = "QuestCleaner", open = function() opened = opened + 1 end,
                            window = function() return win end })
    ns.Toggle()
    local view = ns.View()
    ns.Enter("QuestCleaner")
    eq(view.inside, "QuestCleaner", "the hub is inside the module")
    eq(win.docked, true, "the window sits in the hub")
    eq(win:IsShown(), true)
    eq(win:GetHeight(), S.DOCK_H, "it takes the hub's height")
    eq(view.narrow, true, "a narrow window keeps the module card beside it")
    eq(opened, 0, "the module's own open is not called")
    win.dockOpts.back(win)
    eq(view.inside, nil, "back goes to the home page")
    eq(win.docked, false)
    eq(win:IsShown(), false, "the window is closed again")

    ns.Enter("QuestCleaner")
    S.FitWindow(win, 200)
    eq(win:GetHeight(), S.DOCK_H, "a window that fits itself keeps the hub's height inside")
    S.ToggleWindow(win)
    eq(view.inside, nil, "the slash command takes the window out of the hub")
    eq(win.docked, false)
    eq(win:IsShown(), true, "and shows it alone")
    eq(win:GetHeight(), S.HEADER_H + 2 * S.PAD + 200, "at its own height")
    S.ToggleWindow(win)
    eq(win:IsShown(), false, "the command closes it alone as before")

    ns.Enter("Merchant")
    eq(view.inside, "Merchant", "a module that is off opens its page inside too")
    local page = ns.Inside()
    assert(page and page ~= win and page.docked, "the page for a module that is off")
    eq(page.empty.title:GetText(), ns.L.INSIDE_OFF)
    local _, hub = ns.View()
    hub:Hide()
    hub:GetScript("OnHide")()
    eq(view.inside, nil, "closing the hub leaves the module")
end)

test("a module without a window, or a window too big for the hub, opens alone", function()
    Fake({ addons = { QC } })
    local ns = Load()
    local opened = 0
    local big = ns.Skin.Window(nil, "Big", 2000, 300)
    GulliToolkit.Register({ key = "QuestCleaner", open = function() opened = opened + 1 end,
                            window = function() return big end })
    ns.Toggle()
    ns.Enter("QuestCleaner")
    eq(opened, 1, "too big: the module opens its own window")
    eq(ns.View().inside, nil)
    GulliToolkit.Register({ key = "QuestCleaner", open = function() opened = opened + 1 end })
    ns.Toggle()
    ns.Enter("QuestCleaner")
    eq(opened, 2, "no window: the module opens its own window")
end)

test("every module gives its window to the hub, in a size the hub has room for", function()
    local p = io.popen("ls -d Gulli-*/")
    local n = 0
    for dir in p:lines() do
        local name = dir:gsub("/$", "")
        if name ~= "Gulli-Toolkit" then
            n = n + 1
            local all = ""
            for _, f in ipairs({ "Core.lua", "UI.lua" }) do
                local fh = io.open(name .. "/" .. f)
                if fh then all = all .. fh:read("*a"); fh:close() end
            end
            assert(all:find("window = function", 1, true), name .. ": Register has no window")
            assert(all:find("function ns.Window", 1, true), name .. ": no ns.Window")
            assert(all:find("S.NARROW_W", 1, true) or all:find("S.WIDE_W", 1, true),
                name .. ": the window is not S.NARROW_W or S.WIDE_W wide")
        end
    end
    p:close()
    assert(n > 0, "found the modules")
end)

test("the game layer: a guide clears the map waypoint only while it is its own", function()
    Fake({ addons = {} })
    local G = Load().Game
    local saved, way, hidden = C_Map, nil, nil
    C_Map = { GetUserWaypoint = function() return way end, ClearUserWaypoint = function() way = nil end }
    local function set(m, x, y) way = { uiMapID = m, position = { x = x, y = y } } end
    set(1411, 0.5003, 0.4)
    eq(G.ClearWaypoint(1411, 0.5, 0.4), true); eq(way, nil)
    eq(G.ClearWaypoint(1411, 0.5, 0.4), false, "none there")
    set(1411, 0.52, 0.4)
    eq(G.ClearWaypoint(1411, 0.5, 0.4), false, "the player's, on the same map"); assert(way)
    set(1412, 0.5, 0.4)
    eq(G.ClearWaypoint(1411, 0.5, 0.4), false, "another map"); assert(way)
    set(1411, 0.5, 0.4)
    hidden = way.position
    issecretvalue = function(v) return v == hidden end
    eq(G.ClearWaypoint(1411, 0.5, 0.4), false, "a hidden place"); assert(way)
    issecretvalue = nil
    C_Map.GetUserWaypoint = nil
    eq(G.ClearWaypoint(1411, 0.5, 0.4), false, "a client that cannot tell"); assert(way)
    C_Map = saved
end)

test("the game layer: the gray level is the classic one, and the client may only lower it", function()
    Fake({ addons = {} })
    local ns = Load()
    local G, S = ns.Game, ns.Skin
    local hadLevel, hadRange, hadColor = UnitLevel, UnitQuestTrivialLevelRange, GetQuestDifficultyColor
    local mine, range = 45, 5
    UnitLevel = function() return mine end
    UnitQuestTrivialLevelRange = function() return range end
    GetQuestDifficultyColor = function(l)
        return l <= mine - range - 1 and { r = 0.5, g = 0.5, b = 0.5 } or { r = 1, g = 0.9, b = 0 }
    end
    eq(G.GrayLevel(), 35, "39 is green at 45")
    eq(G.GrayLevel(60), 51); eq(G.GrayLevel(59), 47); eq(G.GrayLevel(39), 31); eq(G.GrayLevel(5), 0)
    eq(S.LevelColor(39)[2], 0.75, "green"); eq(S.LevelColor(35)[1], 0.5, "gray"); eq(S.LevelColor(45)[2], 0.9)
    eq(S.LevelColor(50, 60)[1], 0.5); eq(S.LevelColor(52, 60)[2], 0.75)
    range = 12
    eq(G.GrayLevel(), 32); eq(G.GrayLevel(40), 31, "the client's range is for the player's own level")
    issecretvalue = function(v) return v == 12 end
    eq(G.GrayLevel(), 35, "a hidden range")
    issecretvalue = nil
    UnitLevel, UnitQuestTrivialLevelRange, GetQuestDifficultyColor = hadLevel, hadRange, hadColor
end)

test("the game layer: secret values, combat, money, and every module loads it first", function()
    Fake({ addons = {} })
    local ns = Load()
    local G = ns.Game
    assert(G and ns.Skin.Secret == G.Secret, "the layer, also as S.<Name>")
    local secretBox = {}
    issecretvalue = function(v) return v == secretBox end
    eq(G.Secret(secretBox), true); eq(G.Secret("Bob"), false); eq(G.Secret(nil), false)
    eq(G.Readable("Bob"), true); eq(G.Readable(secretBox), false); eq(G.Readable(nil), false)
    eq(G.Plain(secretBox), nil); eq(G.Plain(5), 5)
    issecretvalue = nil
    eq(G.Secret("Bob"), false, "a client without secret values")
    InCombatLockdown = function() return true end
    eq(G.InCombat(), true)
    InCombatLockdown = nil
    eq(G.InCombat(), false)
    local coins = GetCoinTextureString
    GetCoinTextureString = nil
    eq(G.ChatMoney(12345), "1g 23s", "no copper from 1 gold up")
    eq(G.ChatMoney(2345), "23s 45c")
    eq(G.ChatMoney(0), "0c")
    eq(G.ChatMoney(-12345), "-1g 23s", "a loss with a minus")
    GetCoinTextureString = coins
    eq(G.Cut("Zażółć", 3), "Za", "never inside a letter"); eq(G.Cut("Zażółć", 4), "Zaż")
    eq(G.Cut("abc", 3), "abc"); eq(G.Cut("ż", 1), "")
    local enum, bank = Enum, BANK_CONTAINER
    Enum = { BagIndex = {} }
    BANK_CONTAINER = nil
    eq(G.BankBags()[1], -1, "a client with the old bank")
    eq(#G.BankBags(), 1 + (NUM_BANKBAGSLOTS or 7))
    for i = 1, 9 do Enum.BagIndex["CharacterBankTab_" .. i] = 5 + i end
    local tabs = G.BankBags()
    eq(#tabs, 9, "nine tabs on WoW Forever, and never -1, the keyring"); eq(tabs[1], 6); eq(tabs[9], 14)
    Enum, BANK_CONTAINER = enum, bank
    local money = GetMoney
    GetMoney = nil
    eq(G.PlayerMoney(), 0)
    GetMoney = money
    -- the pet's food and happiness (Simple Macros' feed macro and Reminders' hungry pet)
    local saved = { C_PetInfo, C_Container, C_Item, UnitLevel }
    local bag, ilvl = { 4540, 117, 2287, 999 }, { [4540] = 5, [117] = 15, [2287] = 25, [999] = 50 }
    C_PetInfo = { CanPetEatItem = function(id) return id ~= 999 end,
                  GetPetHappiness = function() return 2, 100, 0 end }
    C_Container = { GetContainerNumSlots = function(b) return b == 0 and #bag or 0 end,
                    GetContainerItemID = function(b, s) return b == 0 and bag[s] or nil end }
    C_Item = { GetItemInfo = function(id) return "I", nil, 1, ilvl[id] end, GetItemCount = function() return 1 end }
    UnitLevel = function() return 32 end
    eq(G.PetFood(), 2287, "the lowest food that makes the pet happy, never one it does not eat")
    eq(G.PetFood(60), 2287, "only low food: the highest of it")
    eq(G.PetFood(20), 117, "the lowest that still fills it")
    ilvl[2287] = nil
    local id, wait = G.PetFood()
    eq(id, 117); eq(wait, true, "a food not loaded yet: ask again")
    eq(select(1, G.PetHappiness()), 2); eq(select(2, G.PetHappiness()), 100)
    C_PetInfo = { GetPetHappiness = function() end }
    eq(G.PetHappiness(), nil, "no hunter pet")
    C_PetInfo, C_Container, C_Item, UnitLevel = saved[1], saved[2], saved[3], saved[4]
    -- spells, talents and links: only through what the client has today
    local savedSpells = { C_SpellBook, IsPlayerSpell, C_SpecializationInfo, ChatFrameUtil, hooksecurefunc, ChatEdit_InsertLink }
    C_SpellBook = { IsSpellKnown = function(id) return id == 133 end }
    IsPlayerSpell = function() error("a name the client lacks") end
    eq(G.KnowsSpell(133), true); eq(G.KnowsSpell(134), false, "in the book or not: not known"); eq(G.KnowsSpell(nil), false)
    C_SpellBook, IsPlayerSpell = nil, function(id) return id == 5 end
    eq(G.KnowsSpell(5), true, "an older client")
    IsPlayerSpell = nil
    eq(G.KnowsSpell(5), nil, "a client that cannot tell")
    local points, playing = { 3, 21, 0 }, nil
    C_SpecializationInfo = {
        GetSpecialization = function() return playing end,
        GetSpecializationInfo = function(i)
            if points[i] then return 260 + i, "Tab" .. i, "", 1, i == 2 and "HEALER" or "DAMAGER", 1, points[i] end
        end,
    }
    local tab, most, role = G.MainTalentTab()
    eq(tab, 2); eq(most, 21); eq(role, "HEALER")
    eq(G.MainTalentTab(22), nil, "not that many points in any tab")
    eq(select(2, G.TalentTab(1)), "Tab1"); eq(G.TalentTab(4), nil)
    eq(G.SpecId(), nil); playing = 3; eq(G.SpecId(), 263)
    points = { 0, 0, 0 }
    eq(G.MainTalentTab(), nil, "no point spent yet")
    C_SpecializationInfo = nil
    eq(G.MainTalentTab(), nil); eq(G.SpecId(), nil)
    -- two sets of talents: the one played counts, never the first one
    local T = dofile("tests/talents.lua")({ active = 2, sets = { { 0, 0, 31 }, { 5, 21, 0 } }, role = { "HEALER", "TANK" },
                                            spec = { 3, 2 }, ids = { 65, 66, 70 } })
    tab, most, role = G.MainTalentTab()
    eq(tab, 2, "protection is played"); eq(most, 21); eq(role, "TANK")
    eq(G.TalentTab(1), 5); eq(G.TalentTab(3), 0); eq(G.SpecId(), 66)
    T.active = 1
    eq(G.MainTalentTab(), 3, "the first set is played"); eq(G.SpecId(), 70)
    T.active, T.traits = 2, false
    eq(G.MainTalentTab(), 2, "without the traits the played set is still the one asked for")
    T.traits = true
    local currency = C_Traits.GetGroupCurrencyInfo
    C_Traits.GetGroupCurrencyInfo = function() error("refused") end
    eq(G.MainTalentTab(), 2, "a refused answer")
    C_Traits.GetGroupCurrencyInfo = function() return {} end
    eq(G.MainTalentTab(), 2, "an empty answer is not no points")
    C_Traits.GetGroupCurrencyInfo = function(_, groups)
        local out = {}
        for i, g in ipairs(groups) do out[i] = { traitNodeGroupID = g, currencyInfos = { { spent = 0 } } } end
        return out
    end
    eq(G.MainTalentTab(), 2, "nor is one that is not filled yet")
    C_Traits.GetGroupCurrencyInfo = currency
    local secretValue = issecretvalue
    issecretvalue = function(v) return v == 21 end
    eq(G.TalentTab(2), 0, "a hidden number is never counted")
    issecretvalue = secretValue
    T.active = nil
    eq(G.MainTalentTab(), 3, "a client that does not tell which set is played")
    T.Restore()
    local linked, hooked = {}, nil
    ChatEdit_InsertLink = nil
    ChatFrameUtil = { InsertLink = function(l) linked[#linked + 1] = l; return true end }
    hooksecurefunc = function(t, name) hooked = t == ChatFrameUtil and name end
    eq(G.InsertLink("|Hitem:1|h[A]|h"), true); eq(#linked, 1); eq(G.InsertLink(nil), false)
    eq(G.OnLink(function() end), true); eq(hooked, "InsertLink")
    ChatFrameUtil = nil
    eq(G.InsertLink("x"), false); eq(G.OnLink(function() end), false)
    C_SpellBook, IsPlayerSpell, C_SpecializationInfo, ChatFrameUtil, hooksecurefunc, ChatEdit_InsertLink =
        savedSpells[1], savedSpells[2], savedSpells[3], savedSpells[4], savedSpells[5], savedSpells[6]
    -- a text by a key made at run time: nil when no language has it, never the key
    eq(ns.Text("M_Mail"), ns.L.M_Mail); eq(ns.Text("NO_SUCH_KEY"), nil); eq(ns.Text(nil), nil)
    -- chat: sent at once, or into the chat box for a click while the game refuses addon chat
    local savedChat = { C_ChatInfo, SendChatMessage, ChatFrame_OpenChat, ChatFrameUtil }
    local sent, box = {}, {}
    ChatFrameUtil = nil
    ChatFrame_OpenChat = function(t) box[#box + 1] = t end
    local locked = false
    C_ChatInfo = { InChatMessagingLockdown = function() return locked end,
                   SendChatMessage = function(t, c, _, w) sent[#sent + 1] = c .. ":" .. t .. ":" .. tostring(w) end }
    eq(G.Chat("hi", "PARTY", nil, true), "sent"); eq(sent[1], "PARTY:hi:nil")
    locked = true
    eq(G.Chat("Rare in Stratholme", "PARTY", nil, true), "box", "a click in the lockdown")
    eq(box[1], "/p Rare in Stratholme"); eq(#sent, 1, "nothing sent in the lockdown")
    eq(G.Chat("busy", "WHISPER", "Bob", false), false, "no click: left out")
    eq(#box, 1)
    eq(G.Chat("hey", "WHISPER", "Bullet Rainy", true), "box"); eq(box[2], "/w Bullet Rainy hey")
    eq(G.Chat("x", "RAID", nil, true), "box"); eq(box[3], "/ra x")
    C_ChatInfo = { InChatMessagingLockdown = function() error("refused") end }
    eq(G.ChatLocked(), true, "an answer the game refuses counts as locked")
    C_ChatInfo = nil
    InCombatLockdown = function() return true end
    local inst = IsInInstance
    IsInInstance = function() return true, "party" end
    eq(G.ChatLocked(), true, "an old client: a fight in a dungeon")
    IsInInstance = function() return false, "none" end
    eq(G.ChatLocked(), false)
    InCombatLockdown, IsInInstance = nil, inst
    C_ChatInfo, SendChatMessage, ChatFrame_OpenChat, ChatFrameUtil = savedChat[1], savedChat[2], savedChat[3], savedChat[4]
    -- every folder carries the same Game.lua as the first file of its TOC
    local orig = io.open("Gulli-Toolkit/Game.lua"):read("*a")
    local p = io.popen("ls -d Gulli-*/")
    for dir in p:lines() do
        local name = dir:gsub("/$", "")
        local fh = io.open(name .. "/Game.lua")
        assert(fh, name .. ": no Game.lua (tools/skin/sync.sh)")
        eq(fh:read("*a"), orig, name .. ": Game.lua differs (tools/skin/sync.sh)"); fh:close()
        for line in io.lines(name .. "/" .. name .. ".toc") do
            line = line:gsub("\r", "")
            if line:match("%S") and not line:match("^#") then
                eq(line, "Game.lua", name .. ": Game.lua is the first file of the TOC")
                break
            end
        end
    end
    p:close()
end)

test("every module names the settings Export takes, only from its own saved variables", function()
    local p = io.popen("ls -d Gulli-*/")
    local n = 0
    for dir in p:lines() do
        local name = dir:gsub("/$", "")
        if name ~= "Gulli-Toolkit" then
            n = n + 1
            local all = ""
            for _, f in ipairs({ "Core.lua", "UI.lua" }) do
                local fh = io.open(name .. "/" .. f)
                if fh then all = all .. fh:read("*a"); fh:close() end
            end
            local spec = all:match("export = function%(%) return (%b{}) end")
            assert(spec, name .. ": Register has no export")
            local toc = io.open(name .. "/" .. name .. ".toc"):read("*a")
            for db in spec:gmatch('db = "([%w_]+)"') do
                assert(toc:find(db, 1, true), name .. ": exports " .. db .. ", which its TOC does not save")
            end
            for _, data in ipairs({ '"history"', '"markets"', '"chars"', '"log"', '"session"', '"lots"' }) do
                assert(not spec:find(data, 1, true), name .. ": exports data " .. data)
            end
        end
    end
    p:close()
    assert(n > 0, "found the modules")
end)

test("a module's name in the game has no Gulli prefix, in the hub and in its own window", function()
    Fake({ addons = {} })
    local ns = Load()
    eq(ns.ShortName("Gulli-Zeta"), "Zeta"); eq(ns.ShortName("Gulli Zeta"), "Zeta"); eq(ns.ShortName("Gulli"), "Gulli")
    local p = io.popen("ls -d Gulli-*/")
    local n = 0
    for dir in p:lines() do
        local name = dir:gsub("/$", "")
        local fh = name ~= "Gulli-Toolkit" and io.open(name .. "/Locales.lua")
        if fh then
            local text = fh:read("*a"); fh:close()
            for title in text:gmatch('\n%s*TITLE = "([^"]*)"') do
                n = n + 1
                assert(not title:find("^Gulli"), name .. ": TITLE starts with Gulli: " .. title)
            end
            local core = io.open(name .. "/Core.lua")
            local body = core and core:read("*a") or ""
            if core then core:close() end
            assert(not body:find("title = ns.L.TITLE", 1, true), name .. ": the hub's own name is enough")
        end
    end
    p:close()
    assert(n > 0, "found the titles")
end)

test("the switch shows what the game will load: off is off, a module it refuses says why", function()
    Fake({ addons = {
        { name = "Gulli-MobFinder", enabled = false, state = 1, meta = { ["X-Gulli-Module"] = "MobFinder" } },
        { name = "Gulli-XP", enabled = true, blocked = "INTERFACE_VERSION", meta = { ["X-Gulli-Module"] = "XP" } },
        { name = "Gulli-Loot", enabled = true, meta = { ["X-Gulli-Module"] = "Loot" } } } })
    ADDON_INTERFACE_VERSION = "Out of date"
    local ns = Load()
    local r = byKey(ns.List())
    eq(r.MobFinder.on, false, "enabled only for other characters: off here")
    eq(r.MobFinder.state, "off")
    eq(r.XP.on, true)
    eq(r.XP.state, "blocked", "on but the game will not load it")
    eq(r.XP.reason, "INTERFACE_VERSION")
    eq(ns.ReasonText(r.XP.reason), "Out of date", "the game's own words")
    eq(ns.ReasonText("SOMETHING_NEW"), "SOMETHING_NEW")
    eq(r.Loot.state, "reload", "on and loadable, not loaded yet: a reload loads it")
    eq(ns.Counts(ns.List()).All.on, 2)
    ns.Toggle()
    ns.Enter("XP")
    eq(ns.Inside().empty.title:GetText(), ns.L.INSIDE_OUTDATED, "the page says how to load it")
    ADDON_INTERFACE_VERSION = nil
end)

test("the home page counts what runs, waits, is refused or updated, and lists every running summary", function()
    Fake({ addons = {
        { name = "Gulli-XP", enabled = false, loaded = true, meta = { ["X-Gulli-Module"] = "XP", Version = "1.4.0" } },
        { name = "Gulli-Loot", enabled = true, blocked = "INTERFACE_VERSION", meta = { ["X-Gulli-Module"] = "Loot" } },
        { name = "Gulli-Chores", enabled = true, loaded = true, meta = { ["X-Gulli-Module"] = "Chores", Version = "1.4.0" } } } })
    GulliToolkitDB = { seen = { Chores = "1.3.0" } }
    UpdateAddOnMemoryUsage = function() end
    GetAddOnMemoryUsage = function(name) return ({ ["Gulli-XP"] = 360, ["Gulli-Chores"] = 2048 })[name] or 0 end
    local ns = Load()
    ns.MeasureMemory()
    GulliToolkit.Register({ key = "XP", open = function() end, slash = "/gxp", summary = function() return "8k XP/h" end })
    GulliToolkit.Register({ key = "Chores", open = function() end, slash = "/gch" })
    local o = ns.Overview()
    eq(o.on, 2, "Loot and Chores are on")
    eq(o.running, 2, "XP and Chores run")
    eq(#o.reload, 1, "XP runs but is switched off")
    eq(o.reload[1].key, "XP")
    eq(#o.blocked, 1)
    eq(o.blocked[1].key, "Loot")
    eq(#o.new, 1, "Chores was updated")
    eq(o.heavy[1].row.key, "Chores", "heaviest first")
    eq(ns.Size(o.kb), "2.4 MB")
    eq(ns.Size(360), "360 KB")
    local sums = ns.Summaries()
    eq(#sums, 1, "a module that still runs while it waits for a reload keeps its summary")
    eq(sums[1].row.key, "XP")
    ns.Toggle()
    eq(ns.Home():IsShown(), true, "the home page builds with the Modules card and the commands")
    UpdateAddOnMemoryUsage, GetAddOnMemoryUsage = nil, nil
end)

test("the hub never measures the addons' memory while it draws: only a loading screen or a click", function()
    Fake({ addons = { { name = "Gulli-Chores", enabled = true, loaded = true, meta = { ["X-Gulli-Module"] = "Chores" } } } })
    local calls = 0
    UpdateAddOnMemoryUsage = function() calls = calls + 1 end
    GetAddOnMemoryUsage = function() return 100 end
    local ns = Load()
    GulliToolkit.Register({ key = "Chores", open = function() end, slash = "/gch" })
    eq(ns.Overview().kb, 0, "nothing measured yet: no memory shown")
    ns.Toggle(); ns.Refresh(); ns.Overview()
    eq(calls, 0, "opening and drawing the hub never measures")
    ns.MeasureMemory()
    eq(calls, 1)
    eq(ns.Overview().kb, 100, "the last measure shows")
    ns.Toggle(); ns.Toggle()
    eq(calls, 1, "a second open reads the last numbers")
    UpdateAddOnMemoryUsage, GetAddOnMemoryUsage = nil, nil
end)

test("the home page asks the modules a few a frame, so opening the hub never stops the game", function()
    local addons = {}
    local keys = { "XP", "Chores", "Loot", "Mail", "Social", "Merchant" }
    for _, k in ipairs(keys) do
        addons[#addons + 1] = { name = "Gulli-" .. k, enabled = true, loaded = true, meta = { ["X-Gulli-Module"] = k } }
    end
    Fake({ addons = addons })
    local ns = Load()
    local asked = 0
    for _, k in ipairs(keys) do
        GulliToolkit.Register({ key = k, open = function() end, summary = function() asked = asked + 1; return "3 things" end })
    end
    local t = 0
    debugprofilestop = function() t = t + 3; return t end -- every look at the clock costs 3 ms
    ns.Toggle()
    local S = ns.Skin
    assert(S.JobRunning("hubHome"), "the home page goes on in the next frames")
    assert(asked < #keys, "not every module in the first frame: " .. asked)
    local driver
    for _, f in ipairs(W.frames) do
        if f:GetScript("OnUpdate") then driver = f end
    end
    local frames = 0
    while S.JobRunning("hubHome") and frames < 100 do
        driver:GetScript("OnUpdate")(driver)
        frames = frames + 1
    end
    debugprofilestop = nil
    assert(not S.JobRunning("hubHome"))
    assert(frames > 0)
    eq(asked, #keys, "every module was asked once")
    assert(ns.perf and ns.perf.total > 0, "/gulli perf has the open")
    local named = {}
    for _, st in ipairs(ns.perf.steps) do named[st.name] = true end
    assert(named.Tiles and named["Module list"], "the steps are named")
    ns.PrintPerf()
end)

test("the minimap button sits on the circle, or on the edge of a square minimap", function()
    Fake({})
    local ns = Load()
    local function near(a, b, what) assert(math.abs(a - b) < 0.001, what .. ": " .. a .. " ~= " .. b) end
    local x, y = ns.MinimapOffset(0, 76)
    near(x, 76, "x at 0"); near(y, 0, "y at 0")
    x, y = ns.MinimapOffset(90, 76)
    near(x, 0, "x at 90"); near(y, 76, "y at 90")
    x, y = ns.MinimapOffset(45, 76, true)
    near(x, 76, "square corner x"); near(y, 76, "square corner y")
    near(ns.AngleTo(0, 0, -1, 0), 180, "left")
    near(ns.AngleTo(0, 0, 0, -1), 270, "below")
end)

test("the minimap button opens the hub, moves by drag and hides with /gulli minimap", function()
    local W = Fake({})
    local ns = Load()
    local b = ns.MinimapButton()
    assert(b, "the button is made at load")
    eq(b:IsShown(), true, "shown by default")
    eq(ns.MinimapAngle(), 225, "default place")
    b:GetScript("OnClick")(b)
    local _, frame = ns.View()
    eq(frame:IsShown(), true, "a click opens the hub")
    W.cursor = { 100, 0 }
    b:GetScript("OnDragStart")(b)
    b:GetScript("OnUpdate")(b)
    b:GetScript("OnDragStop")(b)
    eq(GulliToolkitDB.minimap.angle, 270, "dragged below the minimap")
    SlashCmdList.GULLITOOLKIT("minimap")
    eq(b:IsShown(), false, "hidden")
    eq(GulliToolkitDB.minimap.hide, true, "saved")
    SlashCmdList.GULLITOOLKIT("minimap")
    eq(b:IsShown(), true, "back")
    eq(GulliToolkitDB.minimap.hide, nil, "saved")
end)

test("a saved hidden minimap button stays hidden after a reload", function()
    Fake({})
    GulliToolkitDB = { minimap = { hide = true, angle = 10 } }
    local ns = Load()
    eq(ns.MinimapButton():IsShown(), false)
    eq(ns.MinimapAngle(), 10)
end)

test("one state: the switch is the game's AddOns list, also for a module that runs", function()
    Fake({ addons = { QC, { name = "Gulli-Loot", enabled = true, loaded = true, meta = { ["X-Gulli-Module"] = "Loot" } },
                      { name = "Gulli-XP", enabled = false, stuck = true, meta = { ["X-Gulli-Module"] = "XP" } } } })
    local ns = Load()
    GulliToolkit.Register({ key = "QuestCleaner", open = function() end })
    GulliToolkit.Register({ key = "Loot", open = function() end })
    eq(ns.NeedsReload(), false)
    -- The player switched Loot off in the game's AddOns list; it still runs until a reload.
    W.addons[2].enabled = false
    local r = byKey(ns.List())
    eq(r.Loot.on, false, "the switch shows the game's off, not that it runs")
    eq(r.Loot.state, "reload")
    assert(ns.NeedsReload())
    ns.SetEnabled(r.Loot, true)
    eq(byKey(ns.List()).Loot.state, "ready", "switched back on: nothing to reload")
    eq(ns.NeedsReload(), false)
    -- The game ignores the switch: the hub keeps showing off and says so.
    eq(ns.SetEnabled(byKey(ns.List()).XP, true), false)
    eq(byKey(ns.List()).XP.on, false, "never on when the game says off")
    assert(W.printed[#W.printed]:find("XP", 1, true), "tells the player")
end)

test("the switches work on a client that names the character by GUID", function()
    Fake({ guidOnly = true, addons = { QC, { name = "Gulli-MobFinder", enabled = true, loaded = true,
        meta = { ["X-Gulli-Module"] = "MobFinder" } } } })
    local ns = Load()
    GulliToolkit.Register({ key = "QuestCleaner", open = function() end })
    GulliToolkit.Register({ key = "MobFinder", open = function() end })
    eq(byKey(ns.List()).MobFinder.on, true)
    eq(ns.SetEnabled(byKey(ns.List()).MobFinder, false), true, "the game took it")
    eq(W.addons[2].enabled, false)
    eq(byKey(ns.List()).MobFinder.on, false, "the switch shows the game's off")
    eq(byKey(ns.List()).MobFinder.state, "reload")
    eq(ns.SetEnabled(byKey(ns.List()).MobFinder, true), true)
    eq(byKey(ns.List()).MobFinder.on, true)
    eq(byKey(ns.List()).MobFinder.state, "ready")
    local lines = ns.Debug("MobFinder")
    assert(lines and lines[1]:find("Gulli-MobFinder", 1, true))
end)

test("Gulli HUD: short keys, notices stack and replace by key, icons show their state", function()
    Fake({})
    local ns = Load()
    local S = ns.Skin
    eq(S.ShortKey("SHIFT-F"), "sF")
    eq(S.ShortKey("CTRL-BUTTON4"), "cM4")
    eq(S.ShortKey(nil), "")
    GulliHUD = nil
    local a = S.Toast({ key = "a", title = "A", seconds = 5 })
    local b = S.Toast({ key = "b", title = "B", buttons = { { text = "Go", primary = true } } })
    eq(#GulliHUD.toasts, 2)
    eq(GulliHUD.toasts[1], b, "the newest is on top")
    eq(S.Toast({ key = "a", title = "A again" }), a, "the same key reuses its card")
    eq(#GulliHUD.toasts, 2)
    eq(a.title:GetText(), "A again")
    a:Dismiss()
    eq(#GulliHUD.toasts, 1, "a closed card leaves the stack")
    local closed = false
    local c = S.Toast({ key = "c", title = "C", seconds = 1, onClose = function() closed = true end })
    c:GetScript("OnUpdate")(c, 2)
    eq(c:IsShown(), false, "the card hides when its time runs out")
    eq(closed, true)
    local icon = S.HudIcon(CreateFrame("Button"), 40)
    icon:SetState("need")
    eq(icon.pulser:IsShown(), true, "a missing one pulses")
    icon:SetState("soon")
    eq(icon.pulser:IsShown(), false)
    icon:SetKey("ALT-Q")
    eq(icon.key:GetText(), "aQ")
end)

test("move mode shows the grid and the bar, and a fight ends it", function()
    Fake({})
    local ns = Load()
    local moved
    GulliToolkit.Register({ key = "XP", open = function() end, move = function(on) moved = on end })
    eq(ns.SetMoving(true), 1)
    eq(moved, true)
    eq(ns.MoveGrid():IsShown(), true)
    eq(ns.MoveGrid().bar:IsShown(), true)
    for _, f in ipairs(W.frames) do
        local fn = f.GetScript and f:GetScript("OnEvent")
        if fn then fn(f, "PLAYER_REGEN_DISABLED") end
    end
    eq(ns.moving, false)
    eq(moved, false)
    eq(ns.MoveGrid().bar:IsShown(), false)
end)

test("the Unlock mode lists every frame with its switch; Cancel puts the switches back, Save keeps them", function()
    local XPA = { name = "Gulli-XP", enabled = true, loaded = true,
                  meta = { ["X-Gulli-Module"] = "XP", Title = "Gulli-XP" } }
    Fake({ addons = { XPA } })
    local ns = Load()
    local on, built = true, 0
    local bar = CreateFrame("Frame")
    GulliToolkit.Register({ key = "XP", open = function() end, move = function() end,
        frames = { { key = "bar", get = function() return on end, set = function(v) on = v end,
                     frame = function() built = built + 1; return bar end } } })
    local frames = ns.Frames()
    eq(#frames, 2, "the bar and the notices")
    eq(frames[1].module, "XP"); eq(frames[1].key, "bar")
    eq(frames[1].label, "XP bar", "the hub's own name for the frame")
    eq(frames[2].key, "toasts"); eq(frames[2].get, nil, "notices only get a place")
    eq(select(2, ns.FrameCount(frames)), 1)
    ns.SetMoving(true)
    assert(ns.UnlockPanel():IsShown(), "the panel shows")
    assert(built > 0, "the hub asks the module for its frame")
    ns.SetFrameShown(ns.Frames()[1], false)
    eq(on, false)
    ns.SetMoving(false, true)
    eq(on, true, "Cancel shows it again")
    eq(ns.moving, false)
    ns.SetMoving(true)
    ns.SetFrameShown(ns.Frames()[1], false)
    ns.SetMoving(false)
    eq(on, false, "Save keeps it hidden")
    eq(GulliToolkit.Unlock(), true)
    eq(ns.moving, true, "a module's button opens the Unlock mode")
    ns.SetMoving(false)
end)

test("the Unlock mode never starts in a fight, lists module icons and darkens a frame switched off", function()
    local XPA = { name = "Gulli-XP", enabled = true, loaded = true,
                  meta = { ["X-Gulli-Module"] = "XP", Title = "Gulli-XP", IconTexture = "Interface\\AddOns\\Gulli-XP\\icon" } }
    Fake({ addons = { XPA } })
    local ns = Load()
    local S = ns.Skin
    local on, moved = true, nil
    local bar = CreateFrame("Frame")
    S.Mover(bar, { label = "XP bar" })
    GulliToolkit.Register({ key = "XP", open = function() end, move = function(v) moved = v end,
        frames = { { key = "bar", icon = "Interface\\Icons\\Spell_Holy_Heal", get = function() return on end,
                     set = function(v) on = v end, frame = function() return bar end } } })
    local row
    for _, r in ipairs(ns.List()) do if r.key == "XP" then row = r end end
    eq(ns.Frames()[1].icon, row.icon, "a module frame shows the module's own icon")
    _G.InCombatLockdown = function() return true end
    eq(ns.SetMoving(true), nil, "a fight refuses the start")
    eq(ns.moving, false); eq(moved, nil, "no module is asked to move in a fight")
    GulliToolkit.Unlock()
    eq(ns.moving, false)
    _G.InCombatLockdown = nil
    ns.SetMoving(true)
    eq(bar.mover.off, false)
    ns.SetFrameShown(ns.Frames()[1], false)
    eq(bar.mover.off, true, "the switched off frame is darkened")
    assert(bar.mover.name.text:GetText():find(ns.L.UNLOCK_OFF, 1, true), "and marked hidden")
    ns.SetFrameShown(ns.Frames()[1], true)
    eq(bar.mover.off, false)
    ns.SetMoving(false)
end)

test("the Unlock grid snaps a frame's middle, so a frame of any size can stand centred", function()
    Fake({})
    local ns = Load()
    local S = ns.Skin
    local W, H = 1024, 768
    local oldW, oldH = UIParent.GetWidth, UIParent.GetHeight
    UIParent.GetWidth = function() return W end
    UIParent.GetHeight = function() return H end
    -- a frame 150 by 70, held by its top left corner to the screen's top left
    local f = { w = 150, h = 70, at = { "TOPLEFT", UIParent, "TOPLEFT", 0, 0 } }
    function f:GetPoint() return unpack(self.at) end
    function f:ClearAllPoints() end
    function f:SetPoint(p, rel, rp, x, y) self.at = { p, rel, rp, x, y } end
    function f:GetCenter() return self.at[4] + self.w / 2, H + self.at[5] - self.h / 2 end
    -- dragged a few units off the middle of the screen
    f.at[4], f.at[5] = W / 2 - 75 + 9, -(H / 2 - 35) - 13
    S.SnapMover(f, 32)
    local x, y = S.MoverOffset(f)
    eq(x, 0, "centred across, though 150 is no whole number of 32s")
    eq(y, 0, "and up and down")
    f.at[4] = f.at[4] + 40
    S.SnapMover(f, 32)
    eq((S.MoverOffset(f)), 32, "a frame farther off goes to the next line")
    UIParent.GetWidth, UIParent.GetHeight = oldW, oldH
end)

test("height limits: kept in the module's save, a grip in the Unlock mode, Cancel gives it back, never in a fight", function()
    Fake({})
    local ns = Load()
    local S = ns.Skin
    local db, laid = {}, 0
    local o = S.HeightLimit(function() return db end, "max", 300, 150, 600, function() laid = laid + 1 end)
    eq(o.get(), 300, "the default while nothing is saved")
    o.set(437)
    eq(db.max, 440, "kept on a step of 10")
    o.set(5000)
    eq(db.max, 600, "never above the most")
    o.set(nil)
    eq(db.max, nil, "nil gives the default back")
    eq(laid, 3, "every change lays the frame out again")
    db.max = "broken"
    eq(o.get(), 300, "a broken save reads as the default")
    eq(S.ClampHeight(o, 0 / 0), nil, "not a number is no height")
    local f = CreateFrame("Frame")
    f:SetSize(200, 300)
    S.Mover(f, { label = "List", height = o })
    assert(f.mover.height == o and f.mover.grip, "the mover has a grip for the height")
    S.SetMoverHeight(f.mover, 250)
    eq(db.max, 250)
    S.SetMoverHeight(f.mover, 400)
    S.MoversRestore()
    eq(db.max, nil, "Cancel gives back the height the frame had before the mode")
    S.SetMoverHeight(f.mover, 250)
    S.MoversCommit()
    S.MoversRestore()
    eq(db.max, 250, "Save keeps it")
    -- one module's broken save never keeps Cancel from giving the others their place back
    local put = 0
    for i = 1, 3 do
        local x = CreateFrame("Frame")
        x:SetSize(50, 50)
        x:SetPoint("CENTER", UIParent, "CENTER", i, i)
        S.Mover(x, { label = "F" .. i, save = function() put = put + 1; if put == 1 then error("broken save") end end })
        GulliHUD.touched[x.mover] = { "CENTER", UIParent, "CENTER", 0, 0 }
    end
    S.MoversRestore()
    eq(put, 3, "every frame's save ran")
    eq(next(GulliHUD.touched), nil, "the places are forgotten")
    _G.InCombatLockdown = function() return true end
    S.SetMoverHeight(f.mover, 500)
    eq(db.max, 250, "nothing changes in a fight")
    _G.InCombatLockdown = nil
    -- alone the same limit is a stepper of the module's settings
    local st = S.HeightStepper(CreateFrame("Frame"), o)
    assert(st, "a stepper over the limit")
end)

test("a list that scrolls inside a screen frame: room, wheel, reveal; a secure sheet stays still in a fight", function()
    Fake({})
    local ns = Load()
    local S = ns.Skin
    local f = CreateFrame("Frame")
    local moved = 0
    local sc = S.HudScroll(f, { step = 40, changed = function() moved = moved + 1 end })
    eq(sc:Layout(200, 500), 200, "a short list shows whole")
    eq(sc.max, 0)
    eq(sc:Layout(1000, 300), 300, "a long one shows its room")
    eq(sc.max, 700)
    sc:Scroll(40)
    eq(sc.offset, 40)
    sc:Scroll(5000)
    eq(sc.offset, 700, "never past the end")
    sc:Top()
    eq(sc.offset, 0)
    sc:Reveal(500, 560)
    eq(sc.offset, 260, "a part under the room comes in at its bottom")
    eq(sc:Seen(500, 560), true)
    eq(sc:Seen(0, 100), false)
    sc:Reveal(100, 140)
    eq(sc.offset, 100, "a part above comes in at its top")
    eq(moved, 5)
    sc:Layout(350, 300)
    eq(sc.offset, 50, "a shorter list keeps the offset inside it")
    local sec = S.HudScroll(f, { secure = true })
    sec:Layout(1000, 300)
    _G.InCombatLockdown = function() return true end
    sec:Scroll(100)
    eq(sec.offset, 0, "secure rows never move in a fight")
    eq(sec:Layout(2000, 100), 300, "nor change their room")
    _G.InCombatLockdown = nil
end)

test("the hub steps aside in the Unlock mode and comes back after Save or Cancel", function()
    Fake({})
    local ns = Load()
    ns.Toggle()
    local _, hub = ns.View()
    eq(hub:IsShown(), true)
    ns.SetMoving(true)
    eq(hub:IsShown(), false, "the hub hides while frames are placed")
    ns.SetMoving(false)
    eq(hub:IsShown(), true, "Save brings it back")
    ns.SetMoving(true)
    ns.SetMoving(false, true)
    eq(hub:IsShown(), true, "Cancel brings it back")
    hub:Hide()
    ns.SetMoving(true)
    ns.SetMoving(false)
    eq(hub:IsShown(), false, "a closed hub stays closed")
end)

test("an edit box hint hides while there is text, even after the module sets OnTextChanged", function()
    Fake({ addons = { QC } })
    local ns = Load()
    local S = ns.Skin
    -- Like the game: SetScript drops the hooks set before it.
    local edit = { text = "", hooks = {} }
    function edit:GetText() return self.text end
    function edit:HookScript(_, fn) self.hooks[#self.hooks + 1] = fn end
    function edit:SetScript(_, fn) self.handler, self.hooks = fn, {} end
    function edit:CreateFontString() return stubText() end
    local function type(s)
        edit.text = s
        if edit.handler then edit.handler(edit) end
        for _, h in ipairs(edit.hooks) do h(edit) end
    end
    local hint = S.Placeholder(edit, "Search a name")
    local refreshed = 0
    edit:SetScript("OnTextChanged", function() refreshed = refreshed + 1 end)
    type("Гул")
    eq(hint.shown, false, "hint hidden while typing")
    eq(refreshed, 1, "the module's own handler still runs")
    type("")
    eq(hint.shown, true, "hint back on an empty box")
end)

test("text uses a font family with Cyrillic and CJK glyphs when the game has one", function()
    Fake({ addons = { QC } })
    local made = {}
    CreateFontFamily = function(name, members)
        local alphabets = {}
        for _, m in ipairs(members) do alphabets[m.alphabet] = m.file end
        made[name] = alphabets
        return { name = name }
    end
    local ns = Load()
    local t = stubText()
    ns.Skin.SetFont(t, 13)
    CreateFontFamily = nil
    local f = made.GulliHearthbody13
    assert(f, "family made")
    assert(f.russian and f.korean and f.simplifiedchinese)
    assert(f.roman:find("FiraSans%-Medium"), "body text in Fira Sans")
    eq(f.korean, "Fonts\\2002.TTF", "Korean keeps the game's font")
    eq(t.object and t.object.name, "GulliHearthbody13", "the text uses the family")
    CreateFontFamily = function(name, members)
        local alphabets = {}
        for _, m in ipairs(members) do alphabets[m.alphabet] = m.file end
        made[name] = alphabets
        return { name = name }
    end
    ns.Skin.SetFont(t, 20, nil, "title")
    CreateFontFamily = nil
    eq(made.GulliHearthtitle20.roman, "Fonts\\FRIZQT__.TTF", "titles in Friz Quadrata by path")
    eq(made.GulliHearthtitle20.russian, "Fonts\\FRIZQT___CYR.TTF")
end)

test("tabs take an icon per label, and an empty label shows the icon alone with a tooltip", function()
    Fake({ addons = { QC } })
    local ns = Load()
    local S = ns.Skin
    local t = S.Tabs(CreateFrame("Frame"), { "Rules", "" }, 60, nil, nil, { S.TAB.rules, "dice" })
    assert(rawget(t.buttons[1], "btnIcon"), "a labelled tab has its icon")
    assert(rawget(t.buttons[2], "btnIcon"), "an icon-only tab has its icon")
    local shown
    GameTooltip = { SetOwner = function() end, SetText = function(_, s) shown = s end, Show = function() end, Hide = function() end }
    t.buttons[2].tip = "Need"
    t.buttons[2]._OnEnter(t.buttons[2])
    GameTooltip = nil
    eq(shown, "Need", "the cursor names an icon-only tab")
end)

test("an icon tile shows its title and count and greys out when disabled", function()
    Fake({ addons = { QC } })
    local ns = Load()
    local S = ns.Skin
    local tile = S.IconTile(CreateFrame("Frame"), 80, 52, true)
    tile.title, tile.item.count = stubText(), stubText()
    local texts = {}
    tile.title.SetText = function(_, v) texts.title = v end
    tile.item.count.SetText = function(_, v) texts.count = v end
    tile:Set({ icon = "x", title = "Cloth", count = 3 })
    eq(texts.title, "Cloth"); eq(texts.count, "3")
    tile:Set({ icon = "x", title = "Herbs", count = 0 })
    eq(texts.count, "", "no count on an empty kind")
end)

test("an icon tile dims exactly when it is disabled, also without OnEnable/OnDisable", function()
    -- the game sends no OnDisable to a hidden frame, so the look must follow SetEnabled
    Fake({ addons = { QC } })
    local S = Load().Skin
    local tile = S.IconTile(CreateFrame("Frame"), 80, 52, true)
    local alpha
    tile.item.SetAlpha = function(_, a) alpha = a end
    tile:SetEnabled(false)
    eq(alpha, 0.4, "an empty kind is dim")
    tile:SetEnabled(true)
    eq(alpha, 1, "a kind with items is bright")
    alpha = nil
    tile:GetScript("OnEnable")(tile)
    eq(alpha, 1, "a late OnEnable reads the state, never flips it")
end)

test("a button with an icon keeps its text after the icon when hovered or pressed", function()
    Fake({ addons = { QC } })
    local S = Load().Skin
    local b = S.Button(CreateFrame("Frame"), 120, 30)
    S.SetButtonIcon(b, "Interface\\Icons\\INV_Misc_Map_01")
    local left = {}
    rawset(b, "text", setmetatable({ SetPoint = function(_, p, x, y) if p == "LEFT" then left[#left + 1] = { x, y } end end },
                                   { __index = function() return function() end end }))
    b:GetScript("OnEnter")(b)
    eq(left[#left][1], 27, "hover keeps the text after the icon")
    b.down = true
    b:GetScript("OnEnable")(b)
    eq(left[#left][1], 27, "a press keeps it too")
    eq(left[#left][2], -1, "a press moves it one pixel down")
    local tile = S.IconTile(CreateFrame("Frame"), 120)
    local before = #left
    rawset(tile, "text", b.text)
    tile:GetScript("OnEnter")(tile)
    eq(#left, before, "a tile's title keeps its own place")
end)

test("money shows each coin in its colour, no copper from 1 gold, a loss keeps its minus", function()
    Fake({ addons = { QC } })
    local S = Load().Skin
    local plain = function(t) return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    eq(plain(S.MoneyText(26664)), "2g 66s")
    eq(plain(S.MoneyText(20064)), "2g")
    eq(plain(S.MoneyText(6664)), "66s 64c")
    eq(plain(S.MoneyIcons(26664)):find("Copper", 1, true), nil)
    eq(plain(S.MoneyText(26664, true)), "2g 66s")
    eq(plain(S.MoneyText(-150)), "-1s 50c")
    eq(plain(S.MoneyText(0)), "0c")
    assert(S.MoneyText(26664):find(S.Hex(S.GOLD) .. "2g", 1, true), "gold in the gold colour")
    assert(S.MoneyText(6664):find(S.Hex(S.COPPER) .. "64c", 1, true), "copper in the copper colour")
end)

test("money on a coloured button: plain numbers with the game's coin pictures, no colour codes", function()
    Fake({ addons = { QC } })
    local S = Load().Skin
    local t = S.MoneyIcons(26664, true)
    assert(not t:find("|c", 1, true), "no colour codes")
    eq((t:gsub("|T.-UI%-(%a+)Icon.-|t", "%1")), "2Gold 66Silver")
    eq((S.MoneyIcons(0):gsub("|T.-UI%-(%a+)Icon.-|t", "%1")), "0Copper")
    eq((S.MoneyIcons(-150):gsub("|T.-UI%-(%a+)Icon.-|t", "%1")), "-1Silver 50Copper")
end)

test("errors of Gulli addons are kept to copy, others only go on to the game", function()
    local W = Fake({ addons = { { name = "Gulli-XP", meta = { Version = "1.4.0" } } } })
    local ns = Load()
    W.handler("Interface/AddOns/Gulli-XP/Core.lua:12: attempt to index a nil value")
    W.handler("Interface/AddOns/OtherAddon/Main.lua:3: boom")
    W.stack = "[string \"@Interface/AddOns/Gulli-XP/UI.lua\"]:40: in function <...>\n[C]: in ?"
    W.handler("attempt to compare number with nil")
    W.handler("Interface/AddOns/Gulli-XP/Core.lua:12: attempt to index a nil value")
    eq(#W.handled, 4, "every error still reaches the handler that was there before")
    local list = ns.Errors()
    eq(#list, 2, "two different Gulli errors; the other addon's is not kept")
    eq(list[1].msg, "Interface/AddOns/Gulli-XP/Core.lua:12: attempt to index a nil value", "a repeat moves to the top")
    eq(list[1].count, 2)
    eq(list[1].version, "1.4.0")
    eq(list[2].addon, "Gulli-XP", "found from the stack")
    -- the game's blocked calls name the addon
    for _, f in ipairs(W.frames) do
        local h = rawget(f, "_OnEvent")
        if h then h(f, "ADDON_ACTION_BLOCKED", "Gulli-Crates", "C_AuctionHouse.ConfirmCommoditiesPurchase()") end
    end
    eq(ns.Errors()[1].kind, "blocked")
    eq(ns.Errors()[1].addon, "Gulli-Crates")
    local text = ns.ErrorsText()
    assert(text:find("client 1.16.1 (70783)", 1, true), text)
    assert(text:find("Gulli-XP 1.4.0, 2x", 1, true), text)
    assert(text:find("ConfirmCommoditiesPurchase", 1, true), text)
    eq(ns.Overview().errors, 3)
    ns.OpenErrors()
    local view = ns.View()
    eq(view.page, "errors", "the Errors line and /gulli errors open the errors page")
    ns.ClearErrors()
    eq(#ns.Errors(), 0)
    eq(ns.Overview().errors, 0)
    for i = 1, ns.ERRORS_MAX + 5 do W.handler("Interface/AddOns/Gulli-XP/Core.lua:" .. i .. ": x") end
    eq(#ns.Errors(), ns.ERRORS_MAX, "at most ERRORS_MAX kept")
    eq(ns.RecordError(nil, nil), nil, "nothing to keep without a Gulli file")
end)

test("Reduce motion: the Setup page's switch saves calm, and calm stops every animation", function()
    Fake({})
    local ns = Load()
    local S = ns.Skin
    ns.Toggle()
    local sw = ns.SetupPage().calm.switch
    eq(sw:GetChecked(), false, "off by default")
    eq(S.Calm(), false)
    sw:GetScript("OnClick")(sw)
    eq(GulliToolkitDB.calm, true, "saved")
    eq(S.Calm(), true, "the skin reads it")
    eq(sw:GetChecked(), true)
    local f = CreateFrame("Frame")
    local seen
    S.Tween(f, "x", 0, 10, 0.4, function(v) seen = v end)
    eq(seen, 10, "a calm tween jumps to its end")
    eq(rawget(f, "gulliTweens"), nil, "and starts no timer")
    S.MotionIn(f, 8)
    eq(rawget(f, "gulliMotion"), nil, "no animation group while calm")
    sw:GetScript("OnClick")(sw)
    eq(GulliToolkitDB.calm, nil, "off again")
end)

test("a tween that jumps stops the one still running on its key", function()
    Fake({})
    local ns = Load()
    local S = ns.Skin
    local f = CreateFrame("Frame")
    local seen
    S.Tween(f, "y", 0, 100, 0.4, function(v) seen = v end)
    local d = rawget(f, "gulliTweens").y
    local step = d:GetScript("OnUpdate")
    step(d, 0.1)
    -- The hub's plate: a search moves it where it already stands, or it comes back from hidden.
    S.Tween(f, "y", 20, 20, 0.4, function(v) seen = v end)
    eq(seen, 20, "jumps")
    eq(d:GetScript("OnUpdate"), nil, "the old tween stopped")
    S.Tween(f, "y", nil, 30, 0.4, function(v) seen = v end)
    eq(seen, 30, "a tween with no start jumps too")
end)

test("the hub builds the side list with its selection plate and opens on Home", function()
    Fake({ addons = { QC } })
    local ns = Load()
    GulliToolkit.Register({ key = "QuestCleaner", open = function() end })
    ns.Toggle()
    ns.Enter(nil)
    ns.Refresh()
    local view = ns.View()
    eq(view.page, "home")
end)

test("Ready: repairs, bags, food and drink apart, the hearthstone and class supplies, each against its limit", function()
    Fake({ addons = { QC } })
    -- Bag 0: 3 bread, 4 water; 5 free slots. Gear at 40%.
    local items = { [1] = { itemID = 4540, stackCount = 3 }, [2] = { itemID = 159, stackCount = 4 } }
    C_Container = {
        GetContainerNumSlots = function(bag) return bag == 0 and 8 or 0 end,
        GetContainerNumFreeSlots = function(bag) return bag == 0 and 5 or 0, 0 end,
        GetContainerItemInfo = function(bag, slot) return bag == 0 and items[slot] or nil end,
        GetItemCooldown = function() return 100, 1800 end,
    }
    C_Item = { GetItemInfo = function() end, GetItemInfoInstant = function() return 1, "", "", "", 0, 0, 5 end,
               GetItemSpell = function(id) return id == 159 and "Drink" or "Food" end,
               GetItemCount = function() return 0 end }
    C_Spell = { GetSpellName = function(id) return id == 430 and "Drink" or "?" end }
    GetInventoryItemDurability = function(slot) if slot == 1 then return 40, 100 end end
    GetTime = function() return 400 end
    UnitLevel = function() return 50 end
    local ns = Load()
    local by = {}
    for _, c in ipairs(ns.Readiness()) do by[c.key] = c end
    eq(by.REPAIR.ok, false, "40% is under 50%")
    eq(by.REPAIR.value, "40%")
    eq(by.BAGS.value, "5")
    eq(by.BAGS.ok, false, "5 free slots is under 6")
    eq(by.FOOD.value, "3", "only the bread")
    eq(by.DRINK.value, "4", "only the water")
    -- an Enriched Manna Biscuit is food and drink at once (its spell is Refreshment)
    items[3] = { itemID = 13724, stackCount = 51 }
    by = {}
    for _, c in ipairs(ns.Readiness()) do by[c.key] = c end
    eq(by.DRINK.value, "55", "the biscuits count as drink")
    eq(by.FOOD.value, "54", "and as food")
    items[3] = nil
    by = {}
    for _, c in ipairs(ns.Readiness()) do by[c.key] = c end
    eq(by.HEARTH.ok, false, "the hearthstone waits")
    eq(by.HEARTH.text, "Hearthstone in 25 min")
    eq(by.REPAIR.frac, 0.4, "the bar of the gear is its durability")
    eq(by.REPAIR.mark, 0.5, "with the limit marked on it")
    eq(by.REPAIR.label, ns.L.RD_L_REPAIR, "a short name beside the bar")
    assert(by.HEARTH.frac > 0.16 and by.HEARTH.frac < 0.17, "the hearthstone's bar fills as the cooldown runs out")
    eq(by.HEARTH.mark, nil)
    -- in a fight the game may hide the cooldown: no error, the row read last stays
    local SECRET = {}
    local getCd = C_Container.GetItemCooldown
    C_Container.GetItemCooldown = function() return SECRET, SECRET end
    issecretvalue = function(v) return v == SECRET end
    by = {}
    for _, c in ipairs(ns.Readiness()) do by[c.key] = c end
    eq(by.HEARTH and by.HEARTH.text, "Hearthstone in 25 min", "a hidden cooldown keeps the row read last")
    ns.lastHearth = nil
    by = {}
    for _, c in ipairs(ns.Readiness()) do by[c.key] = c end
    eq(by.HEARTH, nil, "a hidden cooldown never read before shows no row")
    C_Container.GetItemCooldown, issecretvalue = getCd, nil
    -- a cooldown that began before the computer started: below 0, or wrapped past the clock
    for _, start in ipairs({ -500, -500 + 4294967.296 }) do
        C_Container.GetItemCooldown = function() return start, 1800 end
        by = {}
        for _, c in ipairs(ns.Readiness()) do by[c.key] = c end
        eq(by.HEARTH.text, "Hearthstone in 15 min", "a cooldown begun before the computer runs")
    end
    C_Container.GetItemCooldown = getCd
    eq(by.REAGENT.ok, false, "a priest of 50 has no candles")
    -- Legacy's Reagent Economy: the priest needs no candles, and the switch is per character
    ns.SetReagentEconomy(true)
    eq(GulliToolkitCharDB.reagentEconomy, true)
    by = {}
    for _, c in ipairs(ns.Readiness()) do by[c.key] = c end
    eq(by.REAGENT, nil, "no candle check with Reagent Economy")
    UnitClass = function() return "Rogue", "ROGUE" end
    by = {}
    for _, c in ipairs(ns.Readiness()) do by[c.key] = c end
    assert(by.REAGENT, "Vanish still takes Flash Powder")
    UnitClass = function() return "Priest", "PRIEST" end
    UnitClass = function() return "Priest", "PRIEST" end
    -- Gulli Restock keeps the same switch: its answer counts, and a change goes to it too
    local restockOn
    GulliRestock = { ReagentEconomy = function() return restockOn == true end,
                     SetReagentEconomy = function(on, quiet) restockOn = on; assert(quiet, "no echo back") end }
    eq(ns.ReagentEconomy(), false, "Restock's answer")
    ns.SetReagentEconomy(true)
    eq(restockOn, true)
    GulliRestock = nil
    ns.SetReagentEconomy(false)
    eq(GulliToolkitCharDB.reagentEconomy, nil)
    -- the highest rank the priest knows says which candle: Shadow Protection takes Sacred Candles
    local known = { [21562] = true, [27683] = true }
    C_SpellBook = { IsSpellKnown = function(id) return known[id] == true end }
    local items = {}
    for _, c in ipairs(ns.Readiness()) do if c.key == "REAGENT" then items[#items + 1] = c.item end end
    eq(table.concat(items, ","), "17028,17029", "Holy Candle for Fortitude 1, Sacred Candle for Shadow Protection")
    known[21564] = true
    items = {}
    for _, c in ipairs(ns.Readiness()) do if c.key == "REAGENT" then items[#items + 1] = c.item end end
    eq(table.concat(items, ","), "17029", "rank 2 of Fortitude leaves the Holy Candle out")
    known = {}
    items = {}
    for _, c in ipairs(ns.Readiness()) do if c.key == "REAGENT" then items[#items + 1] = c.item end end
    eq(#items, 0, "no prayer known, no candle")
    UnitClass = function() return "Druid", "DRUID" end
    known = { [20484] = true, [20739] = true, [21849] = true }
    eq(table.concat(ns.ClassReagents("DRUID", 60), ","), "17035,17021", "the seed of the highest Rebirth")
    C_SpellBook = nil
    UnitClass = function() return "Priest", "PRIEST" end
    ns.ReadySet("durMin", 30)
    ns.ReadySet("bagsMin", 5)
    by = {}
    for _, c in ipairs(ns.Readiness()) do by[c.key] = c end
    eq(by.REPAIR.ok, true, "the limit is a setting")
    eq(by.BAGS.ok, true)
    eq(GulliToolkitDB.ready.durMin, 30, "saved in the hub's own settings")
    UnitClass = function() return "Warrior", "WARRIOR" end
    by = {}
    for _, c in ipairs(ns.Readiness()) do by[c.key] = c end
    eq(by.DRINK, nil, "a warrior does not drink")
    ns.ReadyReset()
    eq(ns.ReadyGet("durMin"), 50, "back to the default")
    GulliRestock = { Missing = function() return { { name = "Ice Cold Milk", have = 5, want = 20 },
        { name = "Arrow", have = 0, want = 1000 }, { name = "Light Feather", have = 2, want = 10 } } end }
    by = {}
    for _, c in ipairs(ns.Readiness()) do by[c.key] = c end
    eq(by.RESTOCK.ok, false, "Restock's list misses three")
    eq(by.RESTOCK.value, "3")
    assert(by.RESTOCK.text:find("Ice Cold Milk 5/20, Arrow 0/1000, ...", 1, true), by.RESTOCK.text)
    GulliRestock.Missing = function() return {} end
    by = {}
    for _, c in ipairs(ns.Readiness()) do by[c.key] = c end
    eq(by.RESTOCK.ok, true, "nothing missing")
    ns.ReadySet("show", false)
    eq(ns.ReadyGet("show"), false, "the card can be hidden")
    GulliRestock = nil
end)

local function mod(name, key, extra)
    local a = { name = "Gulli-" .. name, enabled = true, loaded = true, meta = { ["X-Gulli-Module"] = key or name } }
    for k, v in pairs(extra or {}) do a[k] = v end
    return a
end

local function planBy(plan)
    local t = {}
    for _, p in ipairs(plan) do t[p.row.key] = p end
    return t
end

local function fire(event, ...)
    for _, f in ipairs(W.frames) do
        local h = rawget(f, "_OnEvent")
        if h then h(f, event, ...) end
    end
end

test("first setup: a module whose job another addon does starts off and says why", function()
    Fake({ addons = { mod("Merchant"), mod("Crates"), mod("XP"), mod("Mail"), mod("Social"),
                      { name = "Scrap", enabled = true, loaded = true }, { name = "Auctionator", enabled = true },
                      { name = "Postal", enabled = false } } })
    local ns = Load()
    local by = planBy(ns.SetupPlan())
    eq(by.Merchant.on, false, "Scrap sells junk")
    eq(by.Merchant.why, "Because you have Scrap")
    eq(by.Crates.on, true, "Crates reads Auctionator's prices")
    eq(by.Crates.why, "Works with Auctionator")
    eq(by.XP.on, true)
    eq(by.XP.why, nil, "nothing to say: no grey reason")
    eq(by.Mail.on, true, "Postal is installed but switched off: it does not count")
    eq(by.Social.on, true)
end)

test("first setup: Obvious Fishing does Fishing's job", function()
    Fake({ addons = { mod("Fishing"), { name = "ObviousFishing", enabled = true, loaded = true } } })
    local ns = Load()
    local by = planBy(ns.SetupPlan())
    eq(by.Fishing.on, false)
    eq(by.Fishing.why, "Because you have Obvious Fishing")
end)

test("first setup: Leatrix Plus counts only for the settings it has on", function()
    Fake({ addons = { mod("Merchant"), mod("AutoQuest"), mod("Social"), { name = "Leatrix_Plus", enabled = true, loaded = true } } })
    local ns = Load()
    LeaPlusDB = { AutoSellJunk = "Off", AutoRepairGear = "Off", AutomateQuests = "On" }
    local by = planBy(ns.SetupPlan())
    eq(by.Merchant.on, true, "Leatrix Plus neither sells nor repairs")
    eq(by.AutoQuest.on, false)
    eq(by.AutoQuest.why, "Because you have Leatrix Plus")
    eq(by.Social.on, true)
    LeaPlusDB.AutoRepairGear = "On"
    eq(planBy(ns.SetupPlan()).Merchant.on, false, "it repairs now")
    LeaPlusDB = nil
    by = planBy(ns.SetupPlan())
    eq(by.Merchant.on and by.AutoQuest.on, true, "settings it cannot read count as off")
end)

test("first setup: several addons are named together, the class can switch a module off", function()
    Fake({ addons = { mod("GroupBuffs"), mod("Reminders"), mod("MobFinder") } })
    local ns = Load()
    UnitClass = function() return "Rogue", "ROGUE" end
    local by = planBy(ns.SetupPlan({ SilverDragon = true, RareScanner = true, SmartBuff = true }))
    eq(by.MobFinder.on, false)
    assert(by.MobFinder.why:find("SilverDragon", 1, true) and by.MobFinder.why:find("RareScanner", 1, true), by.MobFinder.why)
    eq(by.Reminders.why, "Because you have SmartBuff")
    eq(planBy(ns.SetupPlan({})).GroupBuffs.why, "Because you play a Rogue")
    UnitClass = function() return "Priest", "PRIEST" end
    eq(planBy(ns.SetupPlan({})).GroupBuffs.on, true)
end)

test("first setup: every rule names a known module and a folder", function()
    Fake({})
    local ns = Load()
    for _, e in ipairs(ns.OTHERS) do
        assert(type(e.name) == "string" and e.name ~= "", "an entry without a name")
        assert(type(e.addons) == "table" and #e.addons > 0, e.name .. ": no folder")
        for _, part in ipairs({ "same", "with" }) do
            for key, v in pairs(e[part] or {}) do
                assert(ns.CATEGORY_OF[key], e.name .. ": unknown module " .. key)
                if type(v) == "table" then assert(e.db, e.name .. ": settings without a saved variable") end
            end
        end
    end
    for key in pairs(ns.CLASS_OFF) do assert(ns.CATEGORY_OF[key], "unknown module " .. key) end
end)

test("first setup: Apply switches as picked, a module that cannot pause asks for a reload", function()
    Fake({ addons = { mod("Merchant"), mod("XP"), mod("Mail") } })
    local ns = Load()
    GulliToolkit.Register({ key = "Merchant", open = function() end, pause = function() end })
    GulliToolkit.Register({ key = "XP", open = function() end })
    local plan = ns.SetupPlan({ Scrap = true })
    eq(ns.SetupNeedsReload(plan), false, "Merchant pauses at once")
    eq(ns.ApplySetup(plan), 1)
    eq(GulliToolkit.IsPaused("Merchant"), true)
    eq(GulliToolkitDB.setup, true)
    plan = ns.SetupPlan({})
    planBy(plan).XP.on = false
    eq(ns.SetupNeedsReload(plan), true, "XP has no pause")
    local win = ns.OpenSetup()
    assert(win, "the window opens from /gulli setup and Quick setup")
    win.apply:GetScript("OnClick")(win.apply)
    eq(W.reloaded, false, "nothing that needs a reload was picked")
end)

test("first setup: the reload gets its own click, and a failed module never stops the rest", function()
    Fake({ addons = { mod("XP"), mod("Mail"), mod("Bulletin") } })
    local ns = Load()
    local win, plan = ns.OpenSetup()
    for _, p in ipairs(plan) do p.on = false end
    eq(ns.SetupNeedsReload(plan), true)
    local real = ns.Switch
    ns.Switch = function(row, on)
        if row.key == "Mail" then error("boom") end
        return real(row, on)
    end
    win.apply:GetScript("OnClick")(win.apply)
    ns.Switch = real
    eq(W.reloaded, false, "the click that switches does not reload")
    eq(win:IsShown(), true, "the window stays for the reload")
    eq(win.apply:GetText(), ns.L.SETUP_RELOAD)
    eq(GulliToolkitDB.setup, true)
    for _, row in ipairs(ns.List()) do
        if row.key ~= "Mail" then eq(row.on, false, row.key .. " was switched off") end
    end
    win.apply:GetScript("OnClick")(win.apply)
    eq(W.reloaded, true, "the second click reloads")
end)

test("first setup: a switch changed after Apply applies again before the reload", function()
    Fake({ addons = { mod("XP"), mod("Mail") } })
    local ns = Load()
    local win, plan = ns.OpenSetup()
    planBy(plan).XP.on = false
    win.apply:GetScript("OnClick")(win.apply)
    eq(win.apply:GetText(), ns.L.SETUP_RELOAD)
    planBy(plan).XP.on = true
    eq(ns.SetupNeedsReload(plan), true, "XP is off in the game now")
    eq(ns.ApplySetup(plan), 1, "XP goes back on")
end)

test("first setup: the window opens by itself only when the toolkit has no settings yet", function()
    Fake({ addons = { mod("Merchant") } })
    local ns = Load()
    local opened = 0
    local real = ns.OpenSetup
    ns.OpenSetup = function(auto) opened = opened + 1; return real(auto) end
    fire("PLAYER_ENTERING_WORLD", true, false)
    eq(opened, 1, "first run")
    fire("PLAYER_ENTERING_WORLD", false, true)
    eq(opened, 1, "only once")

    Fake({ addons = { mod("Merchant") } })
    GulliToolkitDB = { feed = {} }
    ns = Load()
    opened = 0
    real = ns.OpenSetup
    ns.OpenSetup = function(auto) opened = opened + 1; return real(auto) end
    fire("PLAYER_ENTERING_WORLD", true, false)
    eq(opened, 0, "a player with settings is not asked")
    SlashCmdList.GULLITOOLKIT("setup")
    eq(opened, 1, "/gulli setup opens it")

    Fake({})
    ns = Load()
    eq(ns.OpenSetup(true), nil, "no module installed: nothing to ask")
end)

test("Gulli Hearth: S.Emph whitens numbers in plain text only; no text under 12", function()
    Fake({ addons = { QC } })
    local S = Load().Skin
    eq(S.Emph("Level 24 in 1 h"), "Level |cffffffff24|r in |cffffffff1|r h", "plain")
    eq(S.Emph("|cffff0000red 12|r x 3"), "|cffff0000red 12|r x |cffffffff3|r", "a colour code")
    eq(S.Emph("|Hitem:1234:0|h[Thing]|h 2"), "|Hitem:1234:0|h[Thing]|h |cffffffff2|r", "an item link")
    eq(S.Emph("|TInterface\\Icons\\X:14|t 5"), "|TInterface\\Icons\\X:14|t |cffffffff5|r", "a texture")
    eq(S.Emph(""), "", "empty")
    eq(S.Emph(nil), nil)
    local size
    local fs = { SetFontObject = function() end, SetFont = function(_, _, s) size = s end }
    local keep = CreateFontFamily
    CreateFontFamily = nil
    S.SetFont(fs, 9)
    eq(size, 12, "a 9 unit text becomes 12")
    S.SetFont(fs, 14.7)
    eq(size, 14, "whole units")
    CreateFontFamily = keep
end)

test("a right-click on the minimap button starts the Unlock mode, the next one saves it", function()
    local W = Fake({})
    local ns = Load()
    local b = ns.MinimapButton()
    b:GetScript("OnClick")(b, "RightButton")
    eq(ns.moving, true, "the frames are unlocked at once")
    local _, hub = ns.View()
    eq(hub ~= nil and hub:IsShown() or false, false, "the hub does not open for it")
    b:GetScript("OnClick")(b, "RightButton")
    eq(ns.moving, false, "a second right-click saves and locks")
    InCombatLockdown = function() return true end
    b:GetScript("OnClick")(b, "RightButton")
    eq(ns.moving, false, "never in a fight")
    InCombatLockdown = function() return false end
end)

test("a small module gets its own minimap button only when the player pins it", function()
    local W = Fake({ addons = { QC, { name = "Gulli-Loot", enabled = true, loaded = true, meta = { ["X-Gulli-Module"] = "Loot" } } } })
    local ns = Load()
    local opened, paused = 0, false
    GulliToolkit.Register({ key = "QuestCleaner", open = function() opened = opened + 1 end,
                            summary = function() return "4 grey quests" end })
    GulliToolkit.Register({ key = "Loot", open = function() end, pause = function(on) paused = on end })
    eq(#ns.Pins(), 0, "a small module has no button by default")
    eq(ns.PinButton("QuestCleaner"), nil, "and no button is made")
    eq(ns.MinimapButton():IsShown(), true, "only the hub's own button shows")

    ns.SetPinned("QuestCleaner", true)
    local b = ns.PinButton("QuestCleaner")
    assert(b and b:IsShown(), "pinned: the module has its button")
    local step = ns.pinStep
    eq(GulliToolkitDB.pins.QuestCleaner, 225 - step, "it starts beside the hub's button")
    b:GetScript("OnClick")(b, "LeftButton")
    eq(opened, 1, "a click opens the module")
    -- a right click is the module's own short action when it gives one, else it opens too
    b:GetScript("OnClick")(b, "RightButton")
    eq(opened, 2, "without alt a right click opens the module")
    local alts = 0
    b.row.info.alt = { text = "show the tracker", run = function() alts = alts + 1 end }
    b:GetScript("OnClick")(b, "RightButton")
    eq(alts, 1, "a right click runs the module's alt")
    eq(opened, 2, "and does not open it")
    local withAlt = ns.PinTip(b.row)
    local seen
    for _, l in ipairs(withAlt) do if l.text and l.text:find("show the tracker", 1, true) then seen = true end end
    assert(seen, "the tooltip names the right click")
    b.row.info.alt = nil
    opened = 1
    local tip = ns.PinTip(b.row)
    eq(tip[1].title, b.row.title)
    eq(tip[2].text, "4 grey quests", "the tooltip has the module's line of the home page")
    assert(tip[3].text:find(ns.L.MM_OPEN, 1, true))

    ns.SetPinned("Loot", true)
    eq(GulliToolkitDB.pins.Loot, 225 - 2 * step, "the next one takes the next free place")
    W.cursor = { 100, 0 }
    b:GetScript("OnDragStart")(b)
    b:GetScript("OnUpdate")(b)
    b:GetScript("OnDragStop")(b)
    eq(GulliToolkitDB.pins.QuestCleaner, 270, "a drag moves it around the minimap and is saved")
    eq(ns.PinButton("Loot"):IsShown(), true, "the other button stays")

    local rows = byKey(ns.List())
    ns.Switch(rows.Loot, false)
    eq(paused, true)
    eq(ns.PinButton("Loot"):IsShown(), false, "a paused module's button hides")
    eq(ns.Pinned("Loot"), true, "but stays pinned")
    ns.Switch(byKey(ns.List()).Loot, true)
    eq(ns.PinButton("Loot"):IsShown(), true, "and comes back with the module")

    ns.SetPinned("QuestCleaner", false)
    eq(b:IsShown(), false, "unpinned: the button is gone")
    eq(GulliToolkitDB.pins.QuestCleaner, false, "and the player's choice is kept")
end)

local function crates() return { name = "Gulli-Crates", enabled = true, loaded = true, meta = { ["X-Gulli-Module"] = "Crates" } } end

test("a module of ns.PIN_DEFAULT shows its button until the player turns it off", function()
    Fake({ addons = { crates(), QC } })
    local ns = Load()
    GulliToolkit.Register({ key = "Crates", open = function() end })
    GulliToolkit.Register({ key = "QuestCleaner", open = function() end })
    eq(ns.Pinned("Crates"), true, "nobody switched it: it shows")
    eq(ns.Pinned("QuestCleaner"), false, "a module not in the list does not")
    local b = ns.PinButton("Crates")
    assert(b and b:IsShown(), "the button is there without a click")
    eq(GulliToolkitDB.pins.Crates, 225 - ns.pinStep, "it took the first free place and keeps it")
    ns.SetPinned("Crates", false)
    eq(b:IsShown(), false)
    eq(GulliToolkitDB.pins.Crates, false, "turned off is remembered")

    Fake({ addons = { crates() } })
    GulliToolkitDB = { setup = true, pins = { Crates = false } }
    ns = Load()
    GulliToolkit.Register({ key = "Crates", open = function() end })
    eq(ns.Pinned("Crates"), false, "after a reload it stays off")
    eq(ns.PinButton("Crates"), nil)
    ns.SetPinned("Crates", true)
    eq(ns.PinButton("Crates"):IsShown(), true, "and the switch brings it back")
end)

test("a full ring of minimap buttons goes on to the second ring", function()
    Fake({})
    local ns = Load()
    local step = 30
    GulliToolkitDB.pins = {}
    for i = 1, 11 do GulliToolkitDB.pins["M" .. i] = (225 - i * step) % 360 end
    local a, ring = ns.FreeAngle(step, 20)
    eq(ring, 2, "no place left beside the hub's button")
    eq(a, 225 - 20, "the second ring starts beside it again")
    ns.SetPinAngle("M1", a, ring)
    eq(ns.PinRing("M1"), 2)
    eq(select(2, ns.FreeAngle(step, 20)), 1, "the place M1 left on the first ring is free again")
end)

-- A module's Skin.lua alone: GulliToolkit is not there, the module handed its table to ns.alone.
local function loadAlone(folder, info)
    local ns = { alone = info, L = { TITLE = folder } }
    local before = #W.frames
    assert(loadfile(folder .. "/Skin.lua"))(folder, ns)
    for i = before + 1, #W.frames do
        local on = rawget(W.frames[i], "_OnEvent")
        if on then on(W.frames[i], "PLAYER_LOGIN") end
    end
    return ns
end

test("a module without the hub shows its own minimap button, always", function()
    W = Fake({ addons = { { name = "Gulli-Crates", meta = { SavedVariables = "GulliCratesDB" } },
                          { name = "Gulli-VendorFlip", meta = { SavedVariables = "GulliVendorFlipDB" } } } })
    GulliToolkit, GulliHUD, GulliCratesDB, GulliVendorFlipDB = nil, nil, nil, nil
    local opened = 0
    local ns = loadAlone("Gulli-Crates", { key = "Crates", icon = "x", open = function() opened = opened + 1 end,
                                           summary = function() return "2 crates" end })
    local b = ns.aloneButton
    assert(b and b:IsShown(), "the button shows with no switch to ask")
    b:GetScript("OnClick")(b, "LeftButton")
    eq(opened, 1, "a click opens the module")
    eq(GulliCratesDB.gulliMap.angle, 200, "its place is kept in the module's own saved variable")
    local other = loadAlone("Gulli-VendorFlip", { key = "VendorFlip", open = function() end })
    assert(other.aloneButton, "a second module alone has its button too")
    eq(GulliVendorFlipDB.gulliMap.angle, 200 - ns.Skin.MapStep(1), "beside the first, not on it")
    assert(ns.Skin.MAP_BUTTON <= 28, "never bigger than the usual minimap button")
    W.cursor = { 100, 0 }
    b:GetScript("OnDragStart")(b)
    b:GetScript("OnUpdate")(b)
    b:GetScript("OnDragStop")(b)
    eq(GulliCratesDB.gulliMap.angle, 270, "a drag moves it")

    GulliToolkit = { Register = function() return true end }
    eq(loadAlone("Gulli-Crates", { key = "Crates", open = function() end }).aloneButton, nil,
       "with the hub there the module draws no button: the hub does")
    GulliToolkit = nil
end)

test("a module window without the hub has its own size, 70% to 130%", function()
    W = Fake({ addons = { { name = "Gulli-VendorFlip", meta = { SavedVariables = "GulliVendorFlipDB" } } } })
    GulliToolkit, GulliHUD, GulliVendorFlipDB = nil, nil, { gulliScale = "broken" }
    GulliToolkitDB = { scale = 1.3 }
    local S = loadAlone("Gulli-VendorFlip", { key = "VendorFlip", open = function() end }).Skin
    eq(S.UserScale(), 1, "a broken save is the default, and the hub's size is not this module's")
    local f = S.Window("GulliVFTestWin", "Vendor Flip", S.NARROW_W, 400)
    f:Show()
    f:GetScript("OnShow")(f)
    local b = rawget(f, "sizeButton")
    assert(b, "the window alone has a size button")
    eq(b:GetText(), "100%")
    local base = S.UIScale()
    b:GetScript("OnClick")(b)
    local m = S.pickMenu
    assert(m and m:IsShown(), "a click opens the list of sizes")
    eq(m.rows[1]:GetText(), "70%")
    eq(m.rows[7]:GetText(), "130%")
    m.rows[7]:GetScript("OnClick")(m.rows[7])
    eq(GulliVendorFlipDB.gulliScale, 1.3, "kept in the module's own saved variable")
    eq(b:GetText(), "130%")
    eq(math.floor(S.UIScale() / base * 100 + 0.5), 130)
    S.SetAloneScale(5)
    eq(GulliVendorFlipDB.gulliScale, 1.3, "never past 130%")

    GulliToolkit = { Register = function() return true end }
    GulliToolkitDB = { scale = 0.8 }
    eq(S.UserScale(), 0.8, "with the hub the hub's size counts")
    local g = S.Window("GulliVFTestWin2", "Vendor Flip", S.NARROW_W, 400)
    g:Show()
    g:GetScript("OnShow")(g)
    eq(rawget(g, "sizeButton"), nil, "with the hub the size is on its Setup page, not in each window")
    GulliToolkit, GulliToolkitDB = nil, nil
end)

test("every module hands its Register table to ns.alone when the hub is not there", function()
    local p = io.popen("ls -d Gulli-*/")
    for d in p:lines() do
        d = d:gsub("/$", "")
        if d ~= "Gulli-Toolkit" then
            local found = false
            for _, f in ipairs({ "Core.lua", "UI.lua" }) do
                local h = io.open(d .. "/" .. f)
                if h then
                    local text = h:read("*a"); h:close()
                    if text:find("function(info) ns.alone = info end", 1, true) then found = true end
                end
            end
            assert(found, d .. " registers through `register` with the ns.alone fallback")
        end
    end
    p:close()
end)

test("pinned buttons come back after a reload, and the module page has the switch", function()
    Fake({ addons = { QC } })
    GulliToolkitDB = { setup = true, pins = { QuestCleaner = 180 } }
    local ns = Load()
    local S = ns.Skin
    local win = S.Window(nil, "Quest Cleaner", S.NARROW_W, 300)
    GulliToolkit.Register({ key = "QuestCleaner", open = function() end, window = function() return win end })
    assert(ns.PinButton("QuestCleaner") and ns.PinButton("QuestCleaner"):IsShown(), "the saved button shows once the module registers")
    ns.Toggle()
    ns.Enter("QuestCleaner")
    local box = ns.PinBox()
    eq(box:IsShown(), true, "the switch sits in the module page's header")
    eq(box.switch:GetChecked(), true)
    box.switch:GetScript("OnClick")(box.switch)
    eq(ns.Pinned("QuestCleaner"), false, "the switch takes the button away")
    eq(box.switch:GetChecked(), false)
    eq(ns.PinButton("QuestCleaner"):IsShown(), false)
    box.switch:GetScript("OnClick")(box.switch)
    eq(ns.Pinned("QuestCleaner"), true)
end)

test("the minimap tooltip names each action in colour", function()
    local ns = Load()
    local lines = ns.MinimapTip()
    eq(#lines, 5, "a title and four actions")
    eq(lines[1].title, ns.L.TITLE, "the title")
    assert(lines[2].text:find(ns.L.MM_CLICK_KEY, 1, true) and lines[2].text:find("|cffffd100", 1, true), "the click in yellow")
    assert(lines[3].text:find(ns.L.MM_RIGHT, 1, true), "the right-click")
    assert(lines[4].text:find(ns.L.MM_DRAG, 1, true), "the drag")
    assert(lines[5].text:find("/gulli minimap", 1, true), "the command")
end)

test("an item name the client has not loaded yet is asked for, never shown as item:123, and kept once known", function()
    Fake({})
    local ns = Load()
    local name, asked = nil, {}
    C_Item = { GetItemNameByID = function() return name end,
               RequestLoadItemDataByID = function(id) asked[#asked + 1] = id end }
    local redraws = 0
    ns.Refresh = function() redraws = redraws + 1 end
    eq(ns.ItemName(17028), nil, "not loaded yet")
    eq(asked[1], 17028, "the game is asked for it")
    ns.OnItemInfo(99999)
    eq(redraws, 0, "an item nobody waits for redraws nothing")
    name = "Holy Candle"
    ns.OnItemInfo(17028)
    eq(redraws, 1, "the page redraws when the name comes")
    eq(ns.ItemName(17028), "Holy Candle")
    name = nil
    eq(ns.ItemName(17028), "Holy Candle", "a name once known stays, even when the client drops it")
    C_Item = nil
end)

test("a bound key works on every keyboard layout", function()
    Fake({ addons = { QC } })
    local S = Load().Skin
    eq(S.KeyBase("Ъ"), "]", "a Russian letter names its US key")
    eq(S.KeyBase("CTRL-SHIFT-ж"), "CTRL-SHIFT-;", "modifiers stay")
    eq(S.KeyBase("F5"), "F5")
    eq(S.KeyBase("SHIFT--"), "SHIFT--", "the minus key")
    eq(table.concat(S.KeyVariants("]"), " "), "] Ъ ъ Ї ї")
    eq(table.concat(S.KeyVariants("ALT-Ъ"), " "), "ALT-] ALT-Ъ ALT-ъ ALT-Ї ALT-ї", "a key saved on another layout")
    eq(table.concat(S.KeyVariants("BUTTON4"), " "), "BUTTON4", "mouse buttons have one name")
    eq(#S.KeyVariants(nil), 0)
    for us, list in pairs(S.KEY_ALIASES) do
        for _, ch in ipairs(list) do eq(S.KeyBase(ch), us, "every letter names one key: " .. ch) end
    end
    local bound = {}
    local old = SetOverrideBindingClick
    SetOverrideBindingClick = function(_, _, key, button) bound[key] = button end
    S.BindKey(CreateFrame("Frame"), true, "Q", "B")
    SetOverrideBindingClick = old
    eq(bound.Q, "B"); eq(bound["Й"], "B"); eq(bound["й"], "B")
end)

test("a box border stays one screen pixel at any scale, so it never breaks", function()
    Fake({ addons = { QC } })
    local S = Load().Skin
    local oldPU = PixelUtil
    PixelUtil = { GetNearestPixelSize = function(u, k, minPx) return math.max(minPx, math.floor(u * k * 0.75 + 0.5)) / (k * 0.75) end }
    local scale = 1
    local texs = {}
    local f = { GetEffectiveScale = function() return scale end, IsVisible = function() return true end }
    function f:CreateTexture()
        local t = { w = 0, h = 0 }
        function t:SetTexture() end; function t:SetVertexColor() end; function t:SetPoint() end
        function t:SetAllPoints() end; function t:SetTexCoord() end
        function t:SetWidth(v) self.w = v end; function t:SetHeight(v) self.h = v end
        function t:SetSize(a, b) self.w, self.h = a, b end
        texs[#texs + 1] = t
        return t
    end
    S.Box(f, nil, nil, 13)
    local lines = f.hair
    eq(#lines, 4, "four straight edges")
    for _, h in ipairs(lines) do
        local v = h[2] == "v" and h[1].w or h[1].h
        assert(math.abs(v * 0.75 - 1) < 1e-9, "one pixel at 0.75 pixels a unit, got " .. v)
    end
    scale = 1.2
    S.SnapLines()
    for _, h in ipairs(lines) do
        local v = h[2] == "v" and h[1].w or h[1].h
        assert(math.abs(v * 1.2 * 0.75 - 1) < 1e-9, "follows a new scale")
    end
    local g = { GetEffectiveScale = f.GetEffectiveScale, IsVisible = f.IsVisible, CreateTexture = f.CreateTexture }
    S.Box(g, nil, nil, 8, "top")
    eq(#g.hair, 8, "a sharp corner's two short edges are hairlines too")
    PixelUtil = oldPU
end)

test("a window that opens at a place closes with it, walking away too, once per visit", function()
    Fake({ addons = { QC } })
    local S = Load().Skin
    local made, hooks = {}, {}
    local oldCF, oldMail = CreateFrame, MailFrame
    CreateFrame = function()
        local f = { events = {} }
        function f:RegisterEvent(e) self.events[e] = true end
        function f:SetScript(_, fn) self.on = fn end
        made[#made + 1] = f
        return f
    end
    MailFrame = { HookScript = function(_, name, fn) hooks[name] = fn end }
    local closed = 0
    eq(S.ClosesWith("nowhere", function() end), false, "an unknown place")
    eq(S.ClosesWith("mail", function(place) eq(place, "mail"); closed = closed + 1 end), true)
    CreateFrame, MailFrame = oldCF, oldMail
    local f = made[#made]
    assert(f.events.MAIL_CLOSED and f.events.PLAYER_INTERACTION_MANAGER_FRAME_HIDE, "listens for both")
    assert(hooks.OnHide, "the mailbox frame's OnHide is hooked")
    f.on(f, "MAIL_CLOSED")
    eq(closed, 0, "no visit yet: nothing to close")
    f.on(f, "MAIL_SHOW")
    f.on(f, "PLAYER_INTERACTION_MANAGER_FRAME_HIDE", S.PlaceKind("merchant"))
    eq(closed, 0, "another place")
    f.on(f, "PLAYER_INTERACTION_MANAGER_FRAME_HIDE", S.PlaceKind("mail"))
    eq(closed, 1, "walking away")
    f.on(f, "MAIL_CLOSED")
    hooks.OnHide()
    eq(closed, 1, "once per visit")
    f.on(f, "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", S.PlaceKind("mail"))
    hooks.OnHide()
    eq(closed, 2, "the game's frame hiding closes it too")
    for place in pairs(S.PLACES) do assert(S.PlaceKind(place), place) end
end)

-- Tweaks -----------------------------------------------------------------------------------------

local function tweakNs()
    Fake({ addons = { QC } })
    local ns = Load()
    return ns
end

test("own tweaks keep the page order whatever order their files load in", function()
    local ns = tweakNs()
    local keys = {}
    for _, t in ipairs(ns.TWEAKS) do keys[#keys + 1] = t.key end
    eq(keys[1], "levelShot")
    ns.AddTweak({ key = "spellRanks", group = "level" })
    eq(ns.TWEAKS[2].key, "spellRanks", "a tweak of the list goes to its place")
    eq(ns.AddTweak({ key = "bad", group = "nowhere" }), false, "a tweak needs a known group")
    eq(ns.AddTweak({ group = "ui" }), false, "and a key")
end)

test("every own tweak has its texts in every language, an icon and a known group", function()
    local ns = tweakNs()
    for _, t in ipairs(ns.TWEAKS) do
        local K = t.key:upper()
        for _, lang in ipairs(ns.TAGS) do
            assert(ns.T[lang]["TW_" .. K], lang .. " TW_" .. K)
            assert(ns.T[lang]["TW_" .. K .. "_D"], lang .. " TW_" .. K .. "_D")
        end
        assert(type(t.icon) == "string" and t.icon:match("^Interface\\"), t.key .. " icon")
        for _, part in ipairs(t.panel or {}) do
            assert(part.kind == "head" or part.key, t.key .. ": a setting without a key")
            assert(type(part.label) == "string" and not part.label:match("^TWP_"), t.key .. ": a setting without its text")
        end
    end
    for _, g in ipairs(ns.TWEAK_GROUPS) do
        for _, lang in ipairs(ns.TAGS) do assert(ns.T[lang]["TWG_" .. g:upper()], lang .. " TWG_" .. g:upper()) end
        assert(ns.TWEAK_GROUP_ICON[g], g .. " icon")
    end
end)

test("a tweak starts at login when on, and the switch starts and stops it at once", function()
    local ns = tweakNs()
    local log = {}
    ns.AddTweak({ key = "zzTest", group = "ui", icon = "Interface\\Icons\\X", defaults = { n = 3 },
        enable = function(get) log[#log + 1] = "on" .. get("n") end,
        disable = function() log[#log + 1] = "off" end })
    GulliToolkitDB.tweaks = { zzTest = { on = true, n = 5 } }
    ns.StartTweaks()
    eq(log[1], "on5", "a saved setting wins over the default")
    ns.SetTweak("zzTest", false)
    eq(log[2], "off")
    eq(ns.TweakOn("zzTest"), false)
    ns.SetTweak("zzTest", true)
    eq(log[3], "on5")
    ns.SetTweakOpt("zzTest", "n", 7)
    eq(log[4], "off", "a change without its own changed() starts the tweak again")
    eq(log[5], "on7")
    ns.SetTweak("zzTest", false)
    ns.SetTweakOpt("zzTest", "n", 8)
    eq(#log, 6, "a setting of a tweak that is off starts nothing")
    eq(ns.TweakGet("zzTest", "n"), 8)
end)

test("a tweak that breaks never stops the others", function()
    local ns = tweakNs()
    local started = false
    ns.AddTweak({ key = "aaBroken", group = "ui", icon = "Interface\\Icons\\X", enable = function() error("boom") end })
    ns.AddTweak({ key = "aaFine", group = "ui", icon = "Interface\\Icons\\X", enable = function() started = true end })
    GulliToolkitDB.tweaks = { aaBroken = { on = true }, aaFine = { on = true } }
    ns.StartTweaks()
    assert(started, "the next tweak still started")
end)

test("module rows come from Register, dim while the module is paused", function()
    Fake({ addons = { QC, { name = "Gulli-Loot", enabled = true, loaded = true, meta = { ["X-Gulli-Module"] = "Loot" } } } })
    local ns = Load()
    local db = { fast = true }
    GulliToolkit.Register({ key = "Loot", open = function() end, pause = function() end,
        tweaks = { { key = "fast", group = "loot", label = "Fast loot", desc = "Takes all",
                     get = function() return db.fast end, set = function(on) db.fast = on end },
                   { key = "broken", group = "nowhere", label = "x", get = function() end, set = function() end },
                   { key = "noset", group = "loot", label = "y", get = function() end } } })
    local rows = ns.TweakRows()
    local mod
    for _, r in ipairs(rows) do if r.kind == "module" then assert(not mod, "only the valid row"); mod = r end end
    eq(mod.key, "Loot:fast")
    eq(mod.on, true)
    eq(mod.live, true)
    eq(rows[#rows], mod, "module rows come after the own tweaks")
    eq(#ns.TweakFilter(rows, "all", "loot"), 1, "the search finds a row by its module's name")
    GulliToolkitDB.paused = { Loot = true }
    mod = ns.TweakRows()[#ns.TweakRows()]
    eq(mod.live, false, "a paused module lends a dim row")
    eq(mod.on, false)
end)

test("a module row may bring a panel of its own settings", function()
    Fake({ addons = { QC, { name = "Gulli-Loot", enabled = true, loaded = true, meta = { ["X-Gulli-Module"] = "Loot" } } } })
    local ns = Load()
    local db = { feed = true, rows = 5, bare = false }
    GulliToolkit.Register({ key = "Loot", open = function() end, pause = function() end,
        tweaks = { { key = "feed", group = "loot", label = "Loot feed",
                     get = function() return db.feed end, set = function(on) db.feed = on end,
                     panel = { { kind = "head", label = "Look" },
                               { kind = "switch", key = "bare", label = "No background",
                                 get = function() return db.bare end, set = function(v) db.bare = v end },
                               { kind = "step", key = "rows", label = "Lines", min = 1, max = 8,
                                 get = function() return db.rows end, set = function(v) db.rows = v end },
                               { kind = "switch", key = "bad", label = "Broken",
                                 get = function() error("x") end, set = function() error("y") end } } } } })
    local rows = ns.TweakRows()
    local mod = rows[#rows]
    eq(mod.key, "Loot:feed")
    eq(#mod.panel, 4)
    local get, set = ns.TweakPanelAccess(mod)
    eq(get("rows"), 5)
    eq(set("rows", 3), true)
    eq(db.rows, 3)
    set("bare", true)
    eq(get("bare"), true)
    eq(get("bad"), nil, "a part that fails reads as unset")
    eq(set("bad", true), false)
    eq(get("nothing"), nil)
end)

test("Recommended and Turn all off change only own tweaks, and Undo puts them back", function()
    local ns = tweakNs()
    local db = { fast = false }
    GulliToolkit.Register({ key = "Loot", open = function() end,
        tweaks = { { key = "fast", group = "loot", label = "Fast loot",
                     get = function() return db.fast end, set = function(on) db.fast = on end } } })
    ns.SetTweak("guildMotd", true)
    local was, n = ns.TweaksRecommended()
    for _, t in ipairs(ns.TWEAKS) do
        eq(ns.TweakOn(t.key), t.star == true or t.key == "guildMotd", t.key)
    end
    eq(n, ns.RecommendedCount())
    eq(db.fast, false, "a module's setting stays")
    ns.TweaksRestore(was)
    eq(ns.TweakOn("levelShot"), false, "Undo")
    eq(ns.TweakOn("guildMotd"), true, "Undo keeps what was on")
    was, n = ns.TweaksAllOff()
    eq(n, 1)
    eq(ns.TweakOn("guildMotd"), false)
    ns.TweaksRestore(was)
    eq(ns.TweakOn("guildMotd"), true)
end)

test("the filter, the counts and the groups of the page", function()
    local ns = tweakNs()
    ns.SetTweak("levelShot", true)
    local rows = ns.TweakRows()
    local c = ns.TweakCounts(rows)
    eq(c.all.on, 1)
    eq(c.level.on, 1)
    eq(c.people.total >= 1, true)
    eq(#ns.TweakFilter(rows, "on", ""), 1)
    local people = {}
    for _, r in ipairs(ns.TweakFilter(rows, "people", "")) do people[r.key] = r.group end
    eq(people.guildMotd, "people", "a group's filter keeps its rows")
    eq(#ns.TweakFilter(rows, "all", "screenshot"), 1, "the search reads the name and the line")
    local groups = ns.TweakGroups(rows)
    eq(groups[1].key, "level", "groups in the track's order, empty ones left out")
end)

test("level-up screenshot: a level, and an achievement only with its switch", function()
    local ns = tweakNs()
    local shots = 0
    Screenshot = function() shots = shots + 1 end
    ns.SetTweak("levelShot", true)
    ns.LevelShotEvent(nil, "PLAYER_LEVEL_UP")
    eq(shots, 1)
    ns.LevelShotEvent(nil, "ACHIEVEMENT_EARNED")
    eq(shots, 1, "no achievement shot by default")
    ns.SetTweakOpt("levelShot", "achievement", true)
    ns.LevelShotEvent(nil, "ACHIEVEMENT_EARNED")
    eq(shots, 2)
    -- The client's Screenshot is not a Lua function: the timer must get one of ours.
    local waiting
    C_Timer = { After = function(_, fn)
        assert(type(fn) == "function", "Usage: C_Timer.After(seconds, callback)")
        waiting = fn
    end }
    Screenshot = setmetatable({}, { __call = function() shots = shots + 1 end })
    ns.LevelShotEvent(nil, "PLAYER_LEVEL_UP")
    eq(shots, 2, "waits for the banner")
    waiting()
    eq(shots, 3, "shot after the wait")
    C_Timer, Screenshot = nil, nil
end)

test("guild message of the day: a notice once per text, nothing for a secret one", function()
    local ns = tweakNs()
    local shown = {}
    ns.Skin.Toast = function(o) shown[#shown + 1] = o.text end
    IsInGuild = function() return true end
    GetGuildRosterMOTD = function() return "Raid at 8" end
    ns.SetTweak("guildMotd", true)
    eq(shown[1], "Raid at 8", "at the switch")
    ns.GuildMotdEvent(nil, "GUILD_MOTD", "Raid at 8")
    eq(#shown, 1, "the same text once")
    ns.GuildMotdEvent(nil, "GUILD_MOTD", "Raid at 9")
    eq(shown[2], "Raid at 9")
    issecretvalue = function(v) return v == "secret" end
    ns.GuildMotdEvent(nil, "GUILD_MOTD", "secret")
    eq(#shown, 2)
    issecretvalue, IsInGuild, GetGuildRosterMOTD = nil, nil, nil
end)

test("sound follows the device: one restart per change, only on the system default device", function()
    local ns = tweakNs()
    local SD = ns.SoundDevice
    local cv = { Sound_EnableAllSound = "1", Sound_OutputDriverIndex = "0" }
    GetCVar = function(k) return cv[k] end
    local drivers, voice, restarts, timers = { "Speakers" }, {}, 0, {}
    Sound_GameSystem_GetNumOutputDrivers = function() return #drivers end
    Sound_GameSystem_GetOutputDriverNameByIndex = function(i) return drivers[i + 1] end
    Sound_GameSystem_RestartSoundSystem = function() restarts = restarts + 1 end
    C_VoiceChat = { GetAvailableOutputDevices = function() return voice end }
    local clock = 100
    GetTime = function() return clock end
    C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
    local function settle() local list = timers; timers = {}; for _, fn in ipairs(list) do fn() end end
    ns.SetTweak("soundDevice", true)
    eq(restarts, 0, "never a restart at the start")
    -- a burst of driver events with the same list: nothing
    SD.OnEvent(nil, "SOUND_DEVICE_UPDATE"); SD.OnEvent(nil, "SOUND_DEVICE_UPDATE"); settle()
    eq(restarts, 0)
    -- headphones plugged in: one restart for the whole burst
    drivers[2] = "Headphones"
    SD.OnEvent(nil, "SOUND_DEVICE_UPDATE"); SD.OnEvent(nil, "SOUND_DEVICE_UPDATE"); settle()
    eq(restarts, 1, "one restart per burst")
    -- the events of our own restart are let go
    SD.OnEvent(nil, "SOUND_DEVICE_UPDATE"); settle()
    eq(restarts, 1)
    clock = clock + SD.QUIET + 1
    -- the voice service comes up: its first list is a baseline, then a switch restarts
    voice = { { deviceID = "default", isSystemDefault = true } }
    SD.OnEvent(nil, "VOICE_CHAT_OUTPUT_DEVICES_UPDATED"); settle()
    eq(restarts, 1, "the voice list's first answer is no change")
    SD.OnEvent(nil, "VOICE_CHAT_OUTPUT_DEVICES_UPDATED"); settle()
    eq(restarts, 2, "the system switched its default device")
    clock = clock + SD.QUIET + 1
    -- a device picked in the game's options, or the sound off: nothing to follow
    cv.Sound_OutputDriverIndex = "2"
    SD.OnEvent(nil, "VOICE_CHAT_OUTPUT_DEVICES_UPDATED"); settle()
    eq(restarts, 2)
    cv.Sound_OutputDriverIndex, cv.Sound_EnableAllSound = "0", "0"
    SD.OnEvent(nil, "VOICE_CHAT_OUTPUT_DEVICES_UPDATED"); settle()
    eq(restarts, 2)
    cv.Sound_EnableAllSound = "1"
    -- in a fight it waits for the end of the fight
    local later
    ns.Skin.AfterCombat = function(_, fn) later = fn end
    SD.OnEvent(nil, "VOICE_CHAT_OUTPUT_DEVICES_UPDATED"); settle()
    eq(restarts, 2); later(); eq(restarts, 3)
    clock = clock + SD.QUIET + 1
    -- switched off: a waiting look does nothing
    SD.OnEvent(nil, "VOICE_CHAT_OUTPUT_DEVICES_UPDATED")
    ns.SetTweak("soundDevice", false)
    settle()
    eq(restarts, 3)
    GetCVar, Sound_GameSystem_GetNumOutputDrivers, Sound_GameSystem_GetOutputDriverNameByIndex = nil, nil, nil
    Sound_GameSystem_RestartSoundSystem, C_VoiceChat, C_Timer = nil, nil, nil
end)

test("combat log by itself: on in a raid, off outside, only a log of ours, and a word when advanced is off", function()
    local ns = tweakNs()
    local CL = ns.CombatLog
    local cv, inside, kind, logging, ghost, refuse, calls = { advancedCombatLogging = "1" }, false, "none", false, false, false, 0
    local timers, toasts = {}, {}
    GetCVar = function(k) return cv[k] end
    SetCVar = function(k, v) cv[k] = tostring(v) return true end
    IsInInstance = function() return inside, kind end
    UnitIsGhost = function() return ghost end
    C_ChatInfo = { IsLoggingCombat = function() return logging, true end }
    LoggingCombat = function(on)
        calls = calls + 1
        if refuse then return nil end
        if on ~= nil then logging = on end
        return logging
    end
    C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
    ns.Skin.Toast = function(o) toasts[#toasts + 1] = o end
    local function settle() local list = timers; timers = {}; for _, fn in ipairs(list) do fn() end end
    local function go(k)
        inside, kind = k ~= "none", k
        CL.OnEvent(nil, "PLAYER_ENTERING_WORLD"); settle()
    end
    -- in, out, in again
    ns.SetTweak("combatLog", true)
    eq(logging, false, "nothing outside"); eq(#toasts, 0, "advanced is on: no word")
    go("raid"); eq(logging, true, "a raid starts it")
    go("none"); eq(logging, false, "leaving stops it")
    go("raid"); eq(logging, true, "and in again")
    -- a loading screen inside changes nothing
    local n = calls
    go("raid"); eq(calls, n)
    -- a wipe: the ghost outside keeps the log, alive outside ends it
    ghost = true; go("none"); eq(logging, true, "a ghost runs back")
    ghost = false; CL.OnEvent(nil, "PLAYER_UNGHOST"); settle(); eq(logging, false)
    -- dungeons and raids by their own switches
    go("party"); eq(logging, false, "dungeons are off at first")
    ns.SetTweakOpt("combatLog", "dungeon", true); eq(logging, true, "at once, inside")
    ns.SetTweakOpt("combatLog", "dungeon", false); eq(logging, false)
    go("raid"); ns.SetTweakOpt("combatLog", "raid", false); eq(logging, false)
    ns.SetTweakOpt("combatLog", "raid", true); eq(logging, true)
    go("pvp"); eq(logging, false, "a battleground is neither")
    -- a log the player started stays
    logging = true
    go("raid"); go("none"); eq(logging, true, "not ours to stop")
    ns.SetTweak("combatLog", false); eq(logging, true)
    logging = false
    ns.SetTweak("combatLog", true)
    -- stopped by hand inside: nothing to stop later, and the player's next own log stays
    go("raid"); logging = false; go("none"); logging = true; go("none"); eq(logging, true)
    logging = false
    -- the game refuses a call that comes too soon: tried again, but not for ever
    refuse = true; go("raid"); eq(logging, false)
    refuse = false; settle(); eq(logging, true, "the second try")
    refuse = true; go("none"); for _ = 1, 20 do settle() end
    eq(#timers, 0, "it gives up"); eq(logging, true)
    refuse = false; go("none"); eq(logging, false, "the next loading screen does it")
    -- a /reload inside: a new start of the tweaks still knows the log is ours
    go("raid")
    local t = ns.Tweak("combatLog")
    t.running = false
    inside, kind = false, "none"          -- the login does not know the place yet
    ns.StartTweaks(); eq(logging, true, "no look at login")
    go("raid"); eq(logging, true)
    go("none"); eq(logging, false, "still ours after the reload")
    -- switched off inside
    go("raid"); ns.SetTweak("combatLog", false); eq(logging, false)
    -- advanced logging off: a word at the switch, once more a session at most, none at login
    go("none"); cv.advancedCombatLogging = "0"
    ns.SetTweak("combatLog", true); eq(#toasts, 1, "at the switch")
    go("raid"); eq(#toasts, 1, "not twice")
    t.running, CL.state.told = false, false
    ns.StartTweaks(); eq(#toasts, 1, "not at login")
    go("raid"); eq(#toasts, 2, "but in the raid"); go("none"); go("raid"); eq(#toasts, 2)
    -- its button turns the setting on, and our log starts anew with it
    n = calls
    toasts[2].buttons[1].onClick()
    eq(cv.advancedCombatLogging, "1")
    CL.OnEvent(nil, "CVAR_UPDATE", "advancedCombatLogging", "1")
    eq(calls, n + 2, "off and on"); eq(logging, true)
    -- the player's own value comes back with the tweak off
    ns.SetTweak("combatLog", false)
    eq(cv.advancedCombatLogging, "0"); eq(logging, false)
    -- the player's own /combatlog inside: the running log is theirs, a stopped one stays off
    cv.advancedCombatLogging = "1"
    local function hand(on) LoggingCombat(on); CL.OnOther(on) end
    ns.SetTweak("combatLog", true); go("raid"); eq(logging, true)
    hand(false); hand(true); go("none"); eq(logging, true, "theirs is never stopped")
    hand(false); go("raid"); eq(logging, true)
    hand(false); go("raid"); eq(logging, false, "stopped by hand: a reload keeps it off")
    ghost = true; go("none"); ghost = false; go("raid"); eq(logging, false, "a wipe too")
    go("none"); go("raid"); eq(logging, true, "until the player leaves")
    refuse = true; hand(false); refuse = false
    go("none"); eq(logging, false, "a refused call of theirs changes nothing")
    -- the game refuses the new start after the setting went on: it is tried again
    go("raid"); refuse = true
    CL.OnEvent(nil, "CVAR_UPDATE", "advancedCombatLogging", "1")
    refuse = false; n = calls; settle()
    eq(calls, n + 2, "off and on after the wait"); eq(logging, true)
    -- a login after the game was left drops an old mark
    logging = false; inside, kind = false, "none"
    CL.OnEvent(nil, "PLAYER_ENTERING_WORLD", true); logging = true; settle()
    eq(logging, true, "started before our look: not ours"); logging = false
    -- the notice goes with the tweak, and its button does nothing then
    cv.advancedCombatLogging = "0"
    local gone = false
    ns.Skin.Toast = function(o) toasts[#toasts + 1] = o; return { Dismiss = function() gone = true end } end
    ns.SetTweak("combatLog", false); ns.SetTweak("combatLog", true); ns.SetTweak("combatLog", false)
    eq(gone, true); toasts[#toasts].buttons[1].onClick(); eq(cv.advancedCombatLogging, "0")
    n = #toasts
    -- a client without the setting or the function: no word, no error
    cv.advancedCombatLogging, LoggingCombat, C_ChatInfo = nil, nil, nil
    ns.SetTweak("combatLog", true); go("raid"); eq(#toasts, n)
    ns.SetTweak("combatLog", false)
    GetCVar, SetCVar, IsInInstance, UnitIsGhost, C_Timer = nil, nil, nil, nil, nil
end)

test("appearance collector: new looks get a line and keep junk selling away, by its switches", function()
    local ns = tweakNs()
    -- item 1: new look; 2: a known look from another item; 3: another class's; 4: known
    C_TransmogCollection = {
        GetItemInfo = function(id) return id * 10, id * 100 end,
        PlayerKnowsSource = function(s) return s == 400 or s == 999 end,
        PlayerCanCollectSource = function(s) return true, s ~= 300 end,
        GetAllAppearanceSources = function(look) return look == 20 and { 200, 999 } or { look * 10 } end,
    }
    eq(ns.AppearanceState(1), "new"); eq(ns.AppearanceState(2), "source")
    eq(ns.AppearanceState(3), "alt"); eq(ns.AppearanceState(4), nil)
    eq(#ns.AppearanceTip(1), 0, "nothing while the tweak is off")
    eq(GulliToolkit.KeepsAppearance(1), false)
    ns.SetTweak("appearances", true)
    eq(#ns.AppearanceTip(1), 1)
    eq(#ns.AppearanceTip(2), 0, "another item of a known look only with its switch")
    eq(#ns.AppearanceTip(3), 0)
    ns.SetTweakOpt("appearances", "source", true)
    ns.SetTweakOpt("appearances", "alts", true)
    eq(#ns.AppearanceTip(2), 1); eq(#ns.AppearanceTip(3), 1); eq(#ns.AppearanceTip(4), 0)
    eq(GulliToolkit.KeepsAppearance(1), true, "junk selling keeps it")
    ns.SetTweakOpt("appearances", "keep", false)
    eq(GulliToolkit.KeepsAppearance(1), false, "unless the keep switch is off")
    ns.SetTweak("appearances", false)
    C_TransmogCollection = nil
end)

test("equip new bags: a new plain bag goes into an empty slot, a special bag only swaps its own kind", function()
    local ns = tweakNs()
    local bags = { [0] = { 101 }, [1] = {}, [2] = {}, [3] = {}, [4] = {} }
    local worn = { [31] = 150, [32] = 150, [33] = 150 }   -- the fourth bag slot is empty
    local size = {}
    local put = {}
    C_Container = {
        GetContainerNumSlots = function(b) return (b == 0 and 16) or (worn[30 + b] and (size[30 + b] or 6)) or 0 end,
        GetContainerItemID = function(b, s) return bags[b] and bags[b][s] end,
        ContainerIDToInventoryID = function(b) return 30 + b end,
        PickupContainerItem = function(b, s) put.from = bags[b][s] end,
    }
    GetInventoryItemID = function(_, inv) return worn[inv] end
    C_Item.GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, (id >= 100 and 1 or 4), (id == 102 and 2 or 0) end
    PutItemInBag = function(inv) put[#put + 1] = inv; worn[inv] = put.from end
    C_TooltipInfo = { GetItemByID = function() return { lines = { { leftText = "10 Slot Bag" } } } end }
    ns.SetTweak("autoBags", true)
    eq(#put, 0, "what was in the bags at the start is not new")
    bags[0][2] = 103
    IsShiftKeyDown = function() return true end
    eq(ns.EquipNewBags(), 0, "Shift skips it once"); IsShiftKeyDown = nil
    bags[0][3] = 102                                     -- a quiver-like bag: not plain
    InCombatLockdown = function() return true end
    bags[0][4] = 104
    eq(ns.EquipNewBags(), 0, "nothing in a fight")
    InCombatLockdown = nil
    eq(ns.EquipNewBags(), 1, "after the fight it goes on")
    eq(put[1], 34); eq(worn[34], 104)
    local toasts = {}
    ns.Skin.Toast = function(o) toasts[#toasts + 1] = o end
    bags[0][5] = 105
    eq(ns.EquipNewBags(), 0, "no empty slot")
    eq(#toasts, 1, "a bigger bag gets a notice")
    eq(toasts[1].buttons[1] ~= nil, true, "the smaller bag is empty: it can swap")
    toasts[1].buttons[1].onClick()
    eq(put[2], 31)
    -- A worn quiver is never swapped for a bag, however small it is: it gives the hunter haste.
    worn = { [31] = 102, [32] = 150, [33] = 150, [34] = 150 }
    size = { [31] = 6, [32] = 10, [33] = 10, [34] = 10 }
    bags[1], bags[2], bags[3], bags[4] = { 1 }, { 1 }, { 1 }, { 1 }
    bags[0][6] = 106
    toasts = {}
    eq(ns.EquipNewBags(), 0)
    eq(#toasts, 0, "the quiver is not offered for a swap")
    size[32] = 8
    bags[0][7] = 107
    eq(ns.EquipNewBags(), 0)
    eq(#toasts, 1, "the smallest plain bag is")
    eq(toasts[1].buttons, nil, "a bag with items in it cannot swap")
    -- A special bag is offered only for a worn one of its own kind, and only when it is bigger.
    local kinds = { [120] = { 11, 2, 8 }, [121] = { 11, 2, 16 }, [122] = { 11, 3, 16 }, [123] = { 1, 1, 20 },
                    [124] = { 1, 11, 24 }, [125] = { 1, 11, 12 } }
    C_Item.GetItemInfoInstant = function(id)
        if kinds[id] then return id, nil, nil, nil, nil, kinds[id][1], kinds[id][2] end
        return id, nil, nil, nil, nil, (id >= 100 and 1 or 4), (id == 102 and 2 or 0)
    end
    C_TooltipInfo = { GetItemByID = function(id)
        return { lines = { { leftText = ((kinds[id] and kinds[id][3]) or 10) .. " Slot Bag" } } } end }
    NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
    worn = { [31] = 120, [32] = 150, [33] = 150, [34] = 150, [35] = 125 }
    size = { [31] = 8, [32] = 10, [33] = 10, [34] = 10, [35] = 12 }
    bags[1], bags[5] = {}, {}
    bags[0] = { 1 }
    ns.EquipNewBags()
    toasts = {}
    bags[0][2] = 121
    eq(ns.EquipNewBags(), 0)
    eq(#toasts, 1, "a bigger quiver is offered for the smaller quiver")
    eq(toasts[1].buttons ~= nil, true, "the quiver is empty: it can swap")
    toasts[1].buttons[1].onClick()
    eq(put[#put], 31, "into the quiver's slot")
    worn[31] = 120
    toasts = {}
    bags[0][3] = 122
    eq(ns.EquipNewBags(), 0)
    eq(#toasts, 0, "an ammo pouch is never offered for a quiver")
    bags[0][4] = 123
    eq(ns.EquipNewBags(), 0)
    eq(#toasts, 0, "a soul bag is never offered for a plain bag, however big")
    bags[0][5] = 124
    eq(ns.EquipNewBags(), 0)
    eq(#toasts, 1, "a bigger reagent bag is offered for the worn reagent bag")
    toasts[1].buttons[1].onClick()
    eq(put[#put], 35, "into the reagent bag slot")
    NUM_TOTAL_EQUIPPED_BAG_SLOTS = nil
    ns.SetTweak("autoBags", false)
    C_Container, GetInventoryItemID, PutItemInBag, C_TooltipInfo, C_Item.GetItemInfoInstant = nil, nil, nil, nil, nil
end)

test("new spell ranks: a lower rank on a button gets the new one, a higher rank and a fight wait", function()
    local ns = tweakNs()
    local names = { [10] = "Fireball", [11] = "Fireball", [12] = "Fireball", [20] = "Frost Nova" }
    local ranks = { [10] = "Rank 1", [11] = "Rank 2", [12] = "Rank 3", [20] = "Rank 1" }
    local bar = { [1] = 10, [2] = 20, [3] = 12, [4] = 11 }
    C_Spell = { GetSpellName = function(id) return names[id] end,
        GetSpellSubtext = function(id) return ranks[id] end,
        PickupSpell = function(id) _G.held = id end }
    GetActionInfo = function(slot) if bar[slot] then return "spell", bar[slot] end end
    GetCursorInfo = function() return nil end
    PlaceAction = function(slot) bar[slot] = _G.held end
    ClearCursor = function() _G.held = nil end
    local fight = true
    InCombatLockdown = function() return fight end
    ns.SetTweak("spellRanks", true)
    ns.SpellRanksEvent(nil, "LEARNED_SPELL_IN_SKILL_LINE", 11)
    eq(bar[1], 10, "nothing changes in a fight")
    fight = false
    ns.SpellRanksEvent(nil, "PLAYER_REGEN_ENABLED")
    eq(bar[1], 11, "rank 1 became rank 2 after the fight")
    eq(bar[3], 12, "rank 3 stays: it is higher")
    eq(bar[2], 20, "another spell stays")
    eq(bar[4], 11)
    eq(#ns.LowerRankSlots(12), 2, "rank 3 would take both rank 2 buttons")
    C_Spell, GetActionInfo, GetCursorInfo, PlaceAction, ClearCursor, InCombatLockdown = nil, nil, nil, nil, nil, nil
end)

test("train all: everything the money covers, cheapest first, bought from the last index down", function()
    local ns = tweakNs()
    local services = { { "A", "available", 500 }, { "B", "used", 0 }, { "C", "available", 100 },
        { "D", "available", 2000 }, { "E", "unavailable", 10 } }
    GetNumTrainerServices = function() return #services end
    -- The retail client: name, type, texture, required level.
    GetTrainerServiceInfo = function(i) return services[i][1], services[i][2], 136243, 10 end
    GetTrainerServiceCost = function(i) return services[i][3], false end
    local plan, total, short = ns.TrainPlan(1000)
    eq(#plan, 2)
    eq(plan[1].index, 3, "cheapest first")
    eq(total, 600)
    eq(short, 1, "one more is available that the money does not cover")
    local bought = {}
    BuyTrainerService = function(i) bought[#bought + 1] = i end
    GetMoney = function() return 1000 end
    eq(ns.TrainAll(), 2)
    eq(bought[1], 3)
    eq(bought[2], 1, "the highest index first, so the others keep their place")
    -- A classic client: name, subText, type.
    GetTrainerServiceInfo = function(i) return services[i][1], "Rank 2", services[i][2] end
    eq(#ns.TrainPlan(1000), 2, "the classic order of values works too")
    -- A profession trainer: recipes go, the next rank (the step) waits for the game's own button.
    services = { { "Expert Enchanting", "available", 1000 }, { "Enchant Bracer", "available", 360 },
        { "Runed Rod", "available", 360 }, { "Enchant Cloak", "unavailable", 3780 } }
    GetTrainerServiceInfo = function(i) return services[i][1], services[i][2], 1, 0 end
    GetTrainerServiceCost = function(i) return services[i][3], i == 1 end
    GetTrainerServiceStepIndex = function() return 1 end
    plan, total = ns.TrainPlan(100000)
    eq(#plan, 2, "both recipes")
    eq(total, 720)
    -- A pet trainer costs training points: nothing to buy with money.
    C_Trainer = { GetTrainerType = function() return 3 end }
    Enum = Enum or {}
    local oldType = Enum.TrainerType
    Enum.TrainerType = { Pet = 3 }
    eq(#ns.TrainPlan(100000), 0, "no pet skills")
    Enum.TrainerType = oldType
    C_Trainer, GetTrainerServiceStepIndex = nil, nil
    GetNumTrainerServices, GetTrainerServiceInfo, GetTrainerServiceCost, BuyTrainerService, GetMoney = nil, nil, nil, nil, nil
end)

test("skip NPC talk: one ticked service opens, quests, two services and Shift keep the talk", function()
    local ns = tweakNs()
    ns.SetTweak("skipGossip", true)
    local get = ns.TweakGetter("skipGossip")
    local taxi = { icon = 132057, gossipOptionID = 7 }
    local inn = { icon = 132052, gossipOptionID = 8 }
    local shop = { icon = 132060, gossipOptionID = 9 }
    eq(ns.GossipPick({ taxi }, get), taxi)
    eq(ns.GossipPick({ inn, shop }, get), shop, "the innkeeper's shop: innkeepers are off")
    eq(ns.GossipPick({ taxi, shop }, get), nil, "two services keep the talk")
    eq(ns.GossipPick({ { icon = "Interface\\GossipFrame\\VendorGossipIcon" } }, get) ~= nil, true, "a classic path")
    local picked
    local quests = 0
    C_GossipInfo = { GetOptions = function() return { taxi } end,
        GetNumAvailableQuests = function() return quests end, GetNumActiveQuests = function() return 0 end,
        SelectOption = function(id) picked = id end }
    ns.SkipGossipEvent()
    eq(picked, 7)
    picked, quests = nil, 1
    ns.SkipGossipEvent()
    eq(picked, nil, "an NPC with quests keeps its talk")
    quests = 0
    IsShiftKeyDown = function() return true end
    ns.SkipGossipEvent()
    eq(picked, nil, "Shift shows the talk")
    IsShiftKeyDown, C_GossipInfo = nil, nil
end)

test("reward value: the dearest choice, nothing while a price loads or with one reward", function()
    local ns = tweakNs()
    eq(ns.BestReward({ 10, 50, 20 }, 3), 2)
    eq(ns.BestReward({ 10 }, 1), nil, "one reward is no choice")
    eq(ns.BestReward({ 0, 0 }, 2), nil, "nothing sells")
    local at, waiting = ns.BestReward({ 10, nil }, 2)
    eq(at, nil)
    eq(waiting, true, "waits for the item")
end)

test("quest level: the level and the step from the character's, in the title before taking it", function()
    local ns = tweakNs()
    eq(ns.QuestLevelText(53, 50), "53 (+3)")
    eq(ns.QuestLevelText(48, 50), "48 (-2)")
    eq(ns.QuestLevelText(50, 50), "50", "the own level has no step")
    eq(ns.QuestLevelText(0, 50), nil, "no level, nothing")
    eq(ns.QuestLevelText(nil, 50), nil)
    eq(ns.QuestLevelText(53, nil), "53")
    issecretvalue = function(v) return v == 77 end
    eq(ns.QuestLevelText(77, 50), nil, "a secret level shows nothing")
    issecretvalue = nil
    local t = ns.QuestLevelTitle("Into the Mine", 53, 50, true)
    assert(t:find("^Into the Mine  |cff") and t:find("53 %(%+3%)|r$"), t)
    eq(ns.QuestLevelTitle("Into the Mine", nil, 50, true), nil)
    -- The hook adds it only on the detail page, and only while the tweak is on.
    local header = { text = "Into the Mine" }
    function header:GetText() return self.text end
    function header:SetText(v) self.text = v end
    QuestInfoTitleHeader, QUEST_TEMPLATE_DETAIL, QUEST_TEMPLATE_LOG = header, {}, {}
    GetQuestID = function() return 900 end
    C_QuestLog = C_QuestLog or {}
    local had = C_QuestLog.GetQuestDifficultyLevel
    C_QuestLog.GetQuestDifficultyLevel = function(id) return id == 900 and 53 or 0 end
    local tw = ns.Tweak("questLevel")
    tw.enable()
    ns.QuestLevelShow(QUEST_TEMPLATE_LOG)
    eq(header.text, "Into the Mine", "the quest log is left alone")
    ns.QuestLevelShow(QUEST_TEMPLATE_DETAIL)
    assert(header.text:find("53"), header.text)
    header.text = "Into the Mine"
    tw.disable()
    ns.QuestLevelShow(QUEST_TEMPLATE_DETAIL)
    eq(header.text, "Into the Mine", "off adds nothing")
    C_QuestLog.GetQuestDifficultyLevel = had
    QuestInfoTitleHeader, QUEST_TEMPLATE_DETAIL, QUEST_TEMPLATE_LOG, GetQuestID = nil, nil, nil, nil
end)

test("quest XP: when a quest in the log pays less and turns grey", function()
    local ns = tweakNs()
    -- A level 20 quest for a level 18: less from 26, grey from 27 (the green range at 27 is 6).
    local less, grey = ns.QuestXPLevels(20, 18, 60)
    eq(less, 26)
    eq(grey, 27)
    -- Already paying less, not grey yet.
    less, grey = ns.QuestXPLevels(20, 26, 60)
    eq(less, 26)
    eq(grey, 27)
    eq(ns.QuestXPShare(20, 26), 0.8)
    eq(ns.QuestXPShare(20, 40), 0.1, "never under a tenth")
    eq(ns.QuestXPShare(20, 18), 1)
    less, grey = ns.QuestXPLevels(20, 27, 60)
    eq(grey, true)
    -- A level 54 quest at level 58: less from 60 is the cap, so only the grey level could show.
    less, grey = ns.QuestXPLevels(54, 58, 60)
    eq(less, nil, "the cap earns nothing")
    eq(grey, nil, "never grey before the cap")
    eq(ns.QuestXPLevels(54, 60, 60), nil, "at the cap nothing at all")
    eq(ns.QuestXPLevels(0, 20, 60), nil)
    issecretvalue = function(v) return v == 77 end
    eq(ns.QuestXPLevels(77, 20, 60), nil, "a secret level tells nothing")
    issecretvalue = nil
    -- Low levels: the table's grey level starts at 6.
    less, grey = ns.QuestXPLevels(2, 3, 60)
    eq(less, 8)
    eq(grey, 7)
    local lines = ns.QuestXPLines(2, 3, 60)
    eq(lines[1].left, ns.L.QXP_GREY, "the lower level first")
    eq(lines[2].left, ns.L.QXP_LESS)
    -- One line when both come at the same level, the share once it pays less.
    lines = ns.QuestXPLines(10, 12, 60)
    eq(#lines, 1)
    eq(lines[1].left, ns.L.QXP_BOTH)
    eq(lines[1].right, "16")
    lines = ns.QuestXPLines(20, 18, 60)
    eq(#lines, 2)
    eq(lines[1].left, ns.L.QXP_LESS)
    eq(lines[2].left, ns.L.QXP_GREY)
    eq(lines[2].right, "27")
    assert(lines[1].icon and not lines[2].icon and lines[2].sub, "one icon for the group")
    lines = ns.QuestXPLines(20, 26, 60)
    eq(lines[1].left, ns.L.QXP_SHARE)
    eq(lines[1].right, "80%")
    lines = ns.QuestXPLines(20, 27, 60)
    eq(#lines, 1)
    eq(lines[1].left, ns.L.QXP_GREY_NOW)
    eq(#ns.QuestXPLines(54, 60, 60), 0)
    -- The hook adds lines to the quest log's tooltip only while the tweak is on.
    local added = {}
    local tip = { lines = 0 }
    function tip:NumLines() return self.lines end
    function tip:AddDoubleLine(l, r) self.lines = self.lines + 1; added[#added + 1] = { l, r } end
    function tip:AddLine(l) self.lines = self.lines + 1; added[#added + 1] = { l } end
    function tip:Show() end
    local hadTip, hadLevel = GameTooltip, UnitLevel
    GameTooltip, UnitLevel = tip, function() return 18 end
    local tw = ns.Tweak("questXP")
    tw.enable()
    local n = ns.QuestXPShow({ info = { difficultyLevel = 20 } }, 900)
    eq(n, 2)
    assert(tostring(added[1][1]):find(ns.L.QXP_LESS, 1, true), tostring(added[1][1]))
    tw.disable()
    eq(ns.QuestXPShow({ info = { difficultyLevel = 20 } }, 900), 0, "off adds nothing")
    GameTooltip, UnitLevel = hadTip, hadLevel
end)

-- Frames like the game's: their methods live in a shared metatable, so a frame's own field
-- overrides one, as an addon (or the minimap list) may do.
local function gameFrames()
    local M = {}
    local mt = { __index = M }
    function M:GetName() return self._name end
    function M:IsObjectType(t) return t == (self._type or "Button") or t == "Frame" end
    function M:GetWidth() return self._w or 31 end
    function M:GetHeight() return self._h or 31 end
    function M:IsShown() return self._shown ~= false end
    function M:Show() self._shown = true end
    function M:Hide() self._shown = false end
    function M:IsProtected() return self._protected == true end
    function M:GetParent() return self._parent end
    function M:SetParent(p) self._parent = p end
    function M:ClearAllPoints() self._points = {} end
    function M:SetPoint(...) self._points = self._points or {}; self._points[#self._points + 1] = { ... } end
    function M:GetNumPoints() return #(self._points or {}) end
    function M:GetPoint(i) return unpack(self._points[i]) end
    function M:GetAlpha() return self._alpha or 1 end
    function M:SetAlpha(a) self._alpha = a end
    function M:GetScale() return self._scale or 1 end
    function M:SetScale(v) self._scale = v end
    function M:GetFrameStrata() return self._strata or "MEDIUM" end
    function M:SetFrameStrata(v) self._strata = v end
    function M:GetFrameLevel() return self._level or 5 end
    function M:SetFrameLevel(v) self._level = v end
    function M:GetScript(n) return self["_s" .. n] end
    function M:SetScript(n, f) self["_s" .. n] = f end
    function M:Click(b) self.clicked = b; local f = self._sOnClick; if f then f(self, b) end end
    function M:GetChildren() return unpack(self._kids or {}) end
    local function new(name, o)
        local f = setmetatable(o or {}, mt)
        f._name = name
        return f
    end
    return new
end

test("minimap list: off at first, takes other addons' buttons only, gives them back", function()
    local ns = tweakNs()
    eq(ns.TweakOn("minimapList"), false, "a new player has it off")
    local new = gameFrames()
    local map = new("FakeMinimap")
    local foo = new("LibDBIcon10_Foo", { _parent = map, _points = { { "CENTER", map, "CENTER", 52, 30 } } })
    local bar = new("BarMinimapButton", { _parent = map })
    local hidden = new("LibDBIcon10_Hidden", { _parent = map, _shown = false })
    local skip = {
        new("GulliToolkitMinimapButton"), new("GulliToolkitMinimapDungeonPrep"), new("LibDBIcon10_Gulli-Toolkit"),
        new("MiniMapTrackingButton"), new("GameTimeFrame"), new("HandyNotesPin12"), new("QuestieFrame3"),
        new("BigFrame", { _w = 200, _h = 200 }), new(nil), new("SafeButton", { _protected = true }),
        new("PlainArt", { _type = "Texture" }),
    }
    map._kids = { foo, bar, hidden }
    for _, f in ipairs(skip) do table.insert(map._kids, f) end
    for _, f in ipairs(skip) do eq(ns.MinimapCandidate(f), false, tostring(f._name)) end
    eq(ns.MinimapCandidate(foo), true)
    eq(ns.MinimapCandidate(bar), true)
    -- Off: nothing is taken even when asked.
    eq(ns.MinimapScan({ map }), 0)
    ns.SetTweak("minimapList", true)
    for _, e in ipairs(GulliToolkitDB.errors or {}) do error("the tweak broke: " .. tostring(e.msg or e.text or e[1])) end
    eq(ns.MinimapScan({ map }), 3, "the two shown and the hidden one")
    -- The list opens with its rows.
    ns.MinimapListToggle(true)
    for _, e in ipairs(GulliToolkitDB.errors or {}) do error("the list broke: " .. tostring(e.msg or e.text or e[1])) end
    eq(foo._parent ~= map, true, "the button left the minimap")
    -- Its addon places it again: that does nothing now.
    foo:ClearAllPoints(); foo:SetPoint("CENTER", map, "CENTER", 0, 0); foo:SetParent(map)
    eq(foo._parent ~= map, true, "the addon cannot put it back while it is in the list")
    eq(ns.MinimapScan({ map }), 0, "a button is taken once")
    -- The list: the shown ones, by name.
    local list = ns.MinimapEntries()
    eq(#list, 2, "a button its addon hides is no row")
    eq(ns.MinimapButtonName(bar), "Bar")
    eq(ns.MinimapButtonName(foo), "Foo")
    eq(list[1], bar)
    -- A row's click goes to the button.
    local row = new("Row")
    local got
    foo:SetScript("OnClick", function(_, b) got = b end)
    eq(ns.MinimapForward(foo, "RightButton", row), true)
    eq(got, "RightButton")
    eq(foo._parent, row, "it lies under the row, so its menu opens at the list")
    eq(foo._alpha, 0, "unseen there")
    -- Off: every button goes back as it was, with its own methods.
    ns.SetTweak("minimapList", false)
    eq(foo._parent, map)
    eq(#foo._points, 1)
    eq(foo._points[1][4], 52)
    eq(foo._alpha, 1)
    eq(rawget(foo, "SetPoint"), nil, "the game's SetPoint again")
    foo:SetPoint("TOP")
    eq(#foo._points, 2, "the addon places it again")
    eq(#ns.MinimapEntries(), 0)
end)

test("minimap list: nothing in a fight, nothing beside another collector, back after a fight", function()
    local ns = tweakNs()
    local new = gameFrames()
    local map = new("FakeMinimap")
    local foo = new("LibDBIcon10_Foo", { _parent = map })
    map._kids = { foo }
    ns.SetTweak("minimapList", true)
    local fight = true
    InCombatLockdown = function() return fight end
    eq(ns.MinimapScan({ map }), 0, "no taking in a fight")
    fight = false
    eq(ns.MinimapScan({ map }), 1)
    -- Switched off in a fight: the buttons wait for its end.
    fight = true
    ns.SetTweak("minimapList", false)
    eq(foo._parent ~= map, true, "not in the fight")
    fight = false
    for _, f in ipairs(W.frames) do
        local h = rawget(f, "_OnEvent")
        if h then h(f, "PLAYER_REGEN_ENABLED") end
    end
    eq(foo._parent, map, "back once it ended")
    InCombatLockdown = nil
    -- Another addon that gathers minimap buttons: ours takes nothing.
    table.insert(W.addons, { name = "MinimapButtonButton", loaded = true })
    ns.SetTweak("minimapList", true)
    eq(ns.MinimapOtherCollector(), "MinimapButtonButton")
    eq(ns.MinimapScan({ map }), 0)
    eq(foo._parent, map)
    ns.SetTweak("minimapList", false)
end)

test("hide quest tracker: always, or only in the places that are on", function()
    local ns = tweakNs()
    local o = { where = "places", dungeon = true, pvp = false, combat = false, guide = true }
    local g = function(k) return o[k] end
    eq(ns.TrackerHidden(g, { instance = "party" }), true)
    eq(ns.TrackerHidden(g, { instance = "pvp" }), false, "battlegrounds are off")
    eq(ns.TrackerHidden(g, { instance = "none", combat = true }), false)
    eq(ns.TrackerHidden(g, { instance = "none", guide = true }), true)
    o.where = "always"
    eq(ns.TrackerHidden(g, { instance = "none" }), true)
    local tracker = CreateFrame("Frame")
    tracker:Show()
    local alpha = 0.6
    tracker.SetAlpha = function(_, a) alpha = a end
    tracker.GetAlpha = function() return alpha end
    ObjectiveTrackerFrame = tracker
    IsInInstance = function() return true, "party" end
    ns.SetTweak("hideTracker", true)
    eq(tracker:IsShown(), false, "hidden in a dungeon")
    ns.SetTweak("hideTracker", false)
    eq(tracker:IsShown(), true, "back when the tweak goes off")
    eq(alpha, 0.6, "with the alpha another addon gave it")
    ObjectiveTrackerFrame, IsInInstance = nil, nil
end)

test("hide quest tracker: a guide of ours or of a guide addon leads", function()
    local ns = tweakNs()
    local hud = GulliHUD
    GulliHUD = {}
    eq(ns.GuideLeads(), nil, "no guide")
    local shown = { IsShown = function() return true end }
    local hidden = { IsShown = function() return false end }
    GulliHUD = { guide = { owner = "WorthIt" } }
    eq(ns.GuideLeads(), "Gulli")
    GulliHUD = {}
    QuestonForever = { GuideBroker = { Owner = function() return nil end } }
    eq(ns.GuideLeads(), nil, "Queston with no guide picked")
    QuestonForever.GuideBroker.Owner = function() return { id = "plan" } end
    eq(ns.GuideLeads(), "Queston")
    QuestonForever = nil
    local step = 3
    Polestar = { Paused = function() return nil end,
        Engine = { GetGuide = function() return {} end, GetStepIndex = function() return step end } }
    eq(ns.GuideLeads(), "Polestar")
    step = nil
    eq(ns.GuideLeads(), nil, "a Polestar guide with no step left")
    step = 1
    Polestar.Paused = function() return "inside" end
    eq(ns.GuideLeads(), nil, "Polestar paused itself")
    Polestar = nil
    RXP = { currentGuide = {}, settings = { profile = { hideGuideWindow = true } } }
    eq(ns.GuideLeads(), nil, "RestedXP with its window hidden")
    RXP.settings.profile.hideGuideWindow = false
    eq(ns.GuideLeads(), "RestedXP")
    RXP = nil
    GuidelimeDataChar, GuidelimeWindow = { currentGuide = "Guide" }, hidden
    eq(ns.GuideLeads(), nil, "Guidelime's window closed")
    GuidelimeWindow = shown
    eq(ns.GuideLeads(), "Guidelime")
    GuidelimeDataChar, GuidelimeWindow = nil, nil
    ZygorGuidesViewer = { CurrentGuide = {}, Frame = shown }
    eq(ns.GuideLeads(), "Zygor")
    ZygorGuidesViewer = nil
    WoWPro = { GuideLoaded = true, MainFrame = shown }
    eq(ns.GuideLeads(), "WoWPro")
    WoWPro = nil
    -- One addon that breaks never stops the others.
    QuestonForever = { GuideBroker = { Owner = function() error("changed") end } }
    WoWPro = { GuideLoaded = true, MainFrame = shown }
    eq(ns.GuideLeads(), "WoWPro")
    QuestonForever, WoWPro, GulliHUD = nil, nil, hud
end)

test("quest marks on mobs: an open objective or a rare, never a player or a secret line", function()
    local ns = tweakNs()
    eq(ns.OpenObjective({ type = 8, leftText = " - Kobold slain: 3/10" }), true)
    eq(ns.OpenObjective({ type = 8, leftText = " - Kobold slain: 10/10" }), false)
    eq(ns.OpenObjective({ type = 8, leftText = "Find it", completed = true }), false)
    eq(ns.OpenObjective({ type = 0, leftText = "Level 12" }), false)
    issecretvalue = function(v) return v == "secret" end
    eq(ns.OpenObjective({ type = 8, leftText = "secret" }), false)
    local lines = { { type = 8, leftText = "Wolf Meat: 1/8" } }
    local class = "normal"
    UnitExists = function() return true end
    UnitIsPlayer = function(u) return u == "nameplate2" end
    UnitClassification = function() return class end
    C_TooltipInfo = { GetUnit = function() return { lines = lines } end }
    local o = { quest = true, rare = true }
    local g = function(k) return o[k] end
    eq(ns.PlateMark("nameplate1", g), "quest")
    eq(ns.PlateMark("nameplate2", g), nil, "a player gets nothing")
    lines = {}
    class = "rareelite"
    eq(ns.PlateMark("nameplate1", g), "rare")
    o.rare = false
    eq(ns.PlateMark("nameplate1", g), nil)
    issecretvalue, UnitExists, UnitIsPlayer, UnitClassification, C_TooltipInfo = nil, nil, nil, nil, nil
end)

test("quest progress sounds: an objective, then the whole quest, nothing for a new quest", function()
    local ns = tweakNs()
    local before = { [1] = { done = false, obj = { false, false } } }
    eq(ns.QuestProgress(before, { [1] = { done = false, obj = { true, false } } }), "objective")
    eq(ns.QuestProgress(before, { [1] = { done = true, obj = { true, true } } }), "complete")
    eq(ns.QuestProgress(before, { [1] = before[1], [2] = { done = true, obj = { true } } }), nil, "taking a quest is no progress")
    local log = { { questID = 5 } }
    local fin = false
    C_QuestLog = { GetNumQuestLogEntries = function() return #log end, GetInfo = function(i) return log[i] end,
        IsComplete = function() return fin end,
        GetQuestObjectives = function() return { { finished = fin } } end }
    local played = {}
    PlaySound = function(id) played[#played + 1] = id end
    ns.SetTweak("questSounds", true)
    ns.QuestSoundsEvent()
    eq(#played, 0, "the first look only notes")
    fin = true
    ns.QuestSoundsEvent()
    eq(#played, 1)
    ns.SetTweakOpt("questSounds", "complete", false)
    fin = false
    ns.QuestSoundsEvent()
    fin = true
    ns.QuestSoundsEvent()
    eq(#played, 1, "the switch of the whole quest is off")
    C_QuestLog, PlaySound = nil, nil
end)

test("the Tweaks page opens under Home, its gear opens the settings and the hub's search finds tweaks", function()
    local ns = tweakNs()
    ns.OpenTweaks()
    local view = ns.View()
    eq(view.page, "tweaks")
    assert(ns.TweaksPage():IsShown())
    ns.TweaksView().open.levelShot = true
    ns.FillTweaks()
    ns.Refresh()
    ns.OpenTweaks("screenshot")
    eq(ns.TweaksView().query, "screenshot")
    ns.TweaksSearch("")
    ns.Enter(nil)
    eq(view.page, "home")
end)

test("a row wider than its room scrolls sideways: arrows, the wheel and the chosen part in view", function()
    Fake { addons = {} }
    local ns = Load()
    local S = ns.Skin
    eq(S.HScrollOffset(500, 300, -10), 0)
    eq(select(2, S.HScrollOffset(500, 300, 0)), 200)
    eq(S.HScrollOffset(500, 300, 999), 200, "never past the end")
    eq(select(2, S.HScrollOffset(200, 300, 50)), 0, "a row that fits never moves")
    local row = CreateFrame("Frame", nil, UIParent)
    local rw = 200
    rawset(row, "GetWidth", function() return rw end)
    rawset(row, "GetHeight", function() return 30 end)
    local h = S.HScroll(UIParent, row, 300)
    eq(h.left:IsShown(), false, "no arrows while it fits")
    rw = 600
    h:Layout()
    eq(h.left:IsShown(), true)
    eq(h.room, 300 - 2 * (S.HSCROLL_ARROW + 4), "the arrows take their room from the strip")
    eq(h.off, 0)
    h.right:GetScript("OnClick")(h.right)
    eq(h.off, S.HSCROLL_STEP)
    h.frame:GetScript("OnMouseWheel")(h.frame, -1)
    eq(h.off, 2 * S.HSCROLL_STEP)
    h.frame:GetScript("OnMouseWheel")(h.frame, 1)
    h.frame:GetScript("OnMouseWheel")(h.frame, 1)
    h.frame:GetScript("OnMouseWheel")(h.frame, 1)
    eq(h.off, 0, "the wheel stops at the start")
    h:Reveal(550, 50)
    eq(h.off, 600 - h.room, "the last part comes into view")
    h:Reveal(10, 40)
    eq(h.off, 10)
end)

-- Combat, interface and sound tweaks -------------------------------------------------------------

-- A client with these settings (name -> value as text); a name not in the table is missing.
local function fakeCVars(values)
    C_CVar = {
        GetCVarInfo = function(n) return values[n] end,
        GetCVar = function(n) return values[n] end,
        SetCVar = function(n, v) if values[n] ~= nil then values[n] = tostring(v) end end,
    }
    return values
end

local function enterWorld()
    for _, f in ipairs(W.frames) do
        local onEvent = rawget(f, "_OnEvent")
        if onEvent then onEvent(f, "PLAYER_ENTERING_WORLD") end
    end
end

test("a tweak's game setting goes back to the player's own, unless the player changed it since", function()
    local cv = fakeCVars({ mapFade = "1", autoQuestWatch = "1" })
    local ns = tweakNs()
    eq(ns.HasCVar("mapFade"), true)
    eq(ns.HasCVar("nothing"), false)
    eq(ns.TweakCVar("x", "nothing", 1), false, "a setting the client lacks is never touched")
    ns.TweakCVar("x", "mapFade", 0)
    eq(cv.mapFade, "0")
    ns.TweakCVar("x", "mapFade", 0)
    ns.TweakCVarsRestore("x")
    eq(cv.mapFade, "1", "the value from before the first change")
    ns.TweakCVar("x", "autoQuestWatch", 0)
    cv.autoQuestWatch = "1"
    ns.TweakCVarsRestore("x")
    eq(cv.autoQuestWatch, "1", "the player's own later change stays")
    -- after a crash: saved, but its tweak no longer runs
    ns.TweakCVar("gameSettings", "mapFade", 0)
    enterWorld()
    eq(cv.mapFade, "1", "a setting of a tweak that is off goes back at login")
    C_CVar = nil
end)

test("hidden game settings: each switch on its own, a higher value of the player's stays", function()
    local cv = fakeCVars({ cameraDistanceMaxZoomFactor = "1.9", nameplateMaxDistance = "80", SpellQueueWindow = "400",
        mapFade = "1", autoQuestWatch = "1", alwaysCompareItems = "0", ffxGlow = "1" })
    local ns = tweakNs()
    ns.SetTweak("gameSettings", true)
    eq(cv.ffxGlow, "1", "the drunk blur switch is off by default")
    ns.SetTweakOpt("gameSettings", "drunk", true)
    eq(cv.ffxGlow, "0", "no full-screen glow, so no drunk blur")
    eq(cv.cameraDistanceMaxZoomFactor, "2.6")
    eq(cv.nameplateMaxDistance, "80", "only raised, never lowered")
    eq(cv.SpellQueueWindow, "400", "the spell queue is off by default")
    eq(cv.mapFade, "0")
    eq(cv.autoQuestWatch, "1", "off by default")
    eq(cv.alwaysCompareItems, "1")
    ns.SetTweakOpt("gameSettings", "queue", true)
    eq(cv.SpellQueueWindow, "200")
    ns.SetTweakOpt("gameSettings", "queueMs", 125)
    eq(cv.SpellQueueWindow, "125", "the number is the window in ms")
    ns.SetTweakOpt("gameSettings", "mapFade", false)
    eq(cv.mapFade, "1", "one switch off gives back only its own setting")
    eq(cv.cameraDistanceMaxZoomFactor, "2.6")
    ns.SetTweak("gameSettings", false)
    eq(cv.cameraDistanceMaxZoomFactor, "1.9")
    eq(cv.SpellQueueWindow, "400")
    eq(cv.alwaysCompareItems, "0")
    eq(cv.ffxGlow, "1", "the player's glow comes back")
    local step
    for _, part in ipairs(ns.Tweak("gameSettings").panel) do if part.key == "queueMs" then step = part end end
    eq(step.when(function(k) return k == "queue" end), true, "the number shows with its switch")
    eq(step.when(function() return false end), false)
    C_CVar = nil
end)

test("cooldown numbers: only on a client with the setting", function()
    C_CVar = nil
    local ns = tweakNs()
    eq(ns.Tweak("cdNumbers"), nil, "without the setting there is no row")
    local cv = fakeCVars({ countdownForCooldowns = "0" })
    ns = tweakNs()
    assert(ns.Tweak("cdNumbers"))
    ns.SetTweak("cdNumbers", true)
    eq(cv.countdownForCooldowns, "1")
    ns.SetTweak("cdNumbers", false)
    eq(cv.countdownForCooldowns, "0")
    C_CVar = nil
end)

test("error filter: hides the ticked kinds, always or only in a fight, and gives them back", function()
    local cv = fakeCVars({ Sound_EnableErrorSpeech = "1" })
    LE_GAME_ERR_OUT_OF_RAGE, LE_GAME_ERR_SPELL_COOLDOWN, LE_GAME_ERR_BADATTACKFACING = 1, 2, 3
    LE_GAME_ERR_SPELL_FAILED_ANOTHER_IN_PROGRESS = 4
    BLACK_LISTED_MESSAGE_TYPES = { [4] = true }
    UIErrorsFrame = { SetMessageTypeEnabled = function(_, t, on) BLACK_LISTED_MESSAGE_TYPES[t] = not on end }
    local fight = false
    InCombatLockdown = function() return fight end
    local ns = tweakNs()
    local bl = BLACK_LISTED_MESSAGE_TYPES
    ns.SetTweak("errorFilter", true)
    eq(bl[1], true, "not enough rage")
    eq(bl[2], true, "not ready yet")
    eq(bl[3], nil, "facing is not ticked by default")
    eq(cv.Sound_EnableErrorSpeech, "0", "no voice for the rest")
    ns.SetTweak("errorFilter", false)
    eq(bl[1], nil, "a type goes back as it was")
    eq(bl[4], true, "and one the game hid itself stays hidden")
    eq(cv.Sound_EnableErrorSpeech, "1")
    GulliToolkitDB.tweaks.errorFilter = { combat = true }
    ns.SetTweak("errorFilter", true)
    eq(bl[1], nil, "only in combat: nothing hidden out of a fight")
    fight = true
    ns.ErrorFilterEvent(nil, "PLAYER_REGEN_DISABLED")
    eq(bl[1], true)
    fight = false
    ns.ErrorFilterEvent(nil, "PLAYER_REGEN_ENABLED")
    eq(bl[1], nil)
    ns.SetTweak("errorFilter", false)
    eq(bl[4], true)
    LE_GAME_ERR_OUT_OF_RAGE, LE_GAME_ERR_SPELL_COOLDOWN, LE_GAME_ERR_BADATTACKFACING = nil, nil, nil
    LE_GAME_ERR_SPELL_FAILED_ANOTHER_IN_PROGRESS, BLACK_LISTED_MESSAGE_TYPES, UIErrorsFrame = nil, nil, nil
    InCombatLockdown, C_CVar = nil, nil
end)

-- A macro list like the game's: general macros at 1..120, per-character ones from 121.
local function fakeMacros()
    local general, chars = {}, {}
    local M = { general = general, chars = chars, bars = {} }
    local function at(i) if i > 120 then return chars[i - 120] end return general[i] end
    GetNumMacros = function() return #general, #chars end
    GetMacroInfo = function(i) local m = at(i); if m then return m.name, m.icon, m.body end end
    GetMacroIndexByName = function(n)
        for i, m in ipairs(general) do if m.name == n then return i end end
        for i, m in ipairs(chars) do if m.name == n then return 120 + i end end
        return 0
    end
    CreateMacro = function(n, icon, body, perChar)
        local list = perChar and chars or general
        list[#list + 1] = { name = n, icon = icon, body = body }
        return (perChar and 120 or 0) + #list
    end
    EditMacro = function(i, n, icon, body) local m = at(i); m.name, m.icon, m.body = n, icon, body end
    DeleteMacro = function(i) if i > 120 then table.remove(chars, i - 120) else table.remove(general, i) end end
    local cursor
    GetActionInfo = function(slot) local id = M.bars[slot]; if id then return "macro", id end end
    PickupMacro = function(i) cursor = i end
    PlaceAction = function(slot) M.bars[slot] = cursor end
    ClearCursor = function() cursor = nil end
    function M.body(name) local i = GetMacroIndexByName(name); local m = i > 0 and at(i); return m and m.body end
    function M.clear()
        GetNumMacros, GetMacroInfo, GetMacroIndexByName, CreateMacro, EditMacro, DeleteMacro = nil, nil, nil, nil, nil, nil
        GetActionInfo, PickupMacro, PlaceAction, ClearCursor = nil, nil, nil, nil
    end
    return M
end

test("consumable macros: general macros with the best item the level allows, out of combat", function()
    local bags = {}
    local fight, level = false, 30
    InCombatLockdown = function() return fight end
    UnitLevel = function() return level end
    local M = fakeMacros()
    local ns = tweakNs()
    C_Item.GetItemCount = function(id) return bags[id] or 0 end
    local F = ns.MACRO_LISTS
    bags[4599], bags[4544], bags[8952] = 2, 5, 3 -- level 35, 25 and 45 food
    eq(ns.BestConsumable(F.FOOD, 30), 4544, "the best one the character may eat")
    eq(ns.BestConsumable(F.FOOD, 40), 4599)
    eq(ns.BestConsumable(F.FOOD, 50), 8952)
    eq(ns.BestConsumable(F.DRINK, 50), nil)
    ns.SetTweak("macros", true)
    eq(#M.general, 3, "food, drink and health by default, as general macros")
    eq(#M.chars, 0, "no character macro")
    eq(M.body(ns.L.TWM_FOOD), "#showtooltip item:4544\n/use item:4544")
    assert(M.body(ns.L.TWM_DRINK):find("item:19301"), "without a drink: the first of the list, greyed out on the bar")
    level = 40
    fight = true
    ns.UpdateMacros()
    eq(M.body(ns.L.TWM_FOOD):find("4599"), nil, "no change in a fight")
    fight = false
    ns.MacrosEvent(nil, "PLAYER_REGEN_ENABLED")
    assert(M.body(ns.L.TWM_FOOD):find("item:4599"), "after the fight")
    bags[4599], bags[4544], bags[8952] = nil, nil, nil
    ns.UpdateMacros()
    assert(M.body(ns.L.TWM_FOOD):find("item:4599"), "the last item stays, greyed out")
    ns.SetTweakOpt("macros", "rest", true)
    bags[8075], bags[1645] = 1, 1
    ns.UpdateMacros()
    eq(M.body(ns.L.TWM_REST), "#showtooltip item:8075\n/use item:8075\n/use item:1645")
    ns.SetTweakOpt("macros", "food", false)
    eq(GetMacroIndexByName(ns.L.TWM_FOOD), 0, "unticked: deleted")
    ns.SetTweak("macros", false)
    eq(#M.general, 3, "switching the tweak off leaves the macros on the bars")
    for _, lang in ipairs({ "en", "de", "es", "fr", "pl", "pt", "ru", "zh" }) do
        for _, m in ipairs(ns.MACROS) do
            local name = ns.T[lang]["TWM_" .. m.key:upper()]
            assert(name and #name <= 16, lang .. " " .. m.key .. " macro name fits 16 bytes")
        end
        assert(ns.T[lang].TWP_MAC_CONJURED and ns.T[lang].TWP_MAC_BUFF, lang .. " texts")
    end
    C_Item.GetItemCount, InCombatLockdown, UnitLevel = nil, nil, nil
    M.clear()
end)

test("consumable macros: an old character macro becomes the general one on the same buttons", function()
    InCombatLockdown = function() return false end
    UnitLevel = function() return 30 end
    local M = fakeMacros()
    local ns = tweakNs()
    C_Item.GetItemCount = function(id) return id == 4544 and 1 or 0 end
    CreateMacro(ns.L.TWM_FOOD, 1, "#showtooltip item:117\n/use item:117", true)
    M.bars[7], M.bars[30] = 121, 121
    ns.SetTweak("macros", true)
    eq(#M.chars, 0, "the character copy is gone")
    local i = GetMacroIndexByName(ns.L.TWM_FOOD)
    assert(i > 0 and i <= 120, "a general macro")
    eq(M.bars[7], i, "the bar button holds the general macro")
    eq(M.bars[30], i)
    eq(M.body(ns.L.TWM_FOOD), "#showtooltip item:4544\n/use item:4544")
    -- General macros full: a character macro instead.
    ns.SetTweak("macros", false)
    for _ = #M.general + 1, 120 do M.general[#M.general + 1] = { name = "x", body = "" } end
    ns.SetTweakOpt("macros", "mana", true)
    ns.SetTweak("macros", true)
    assert(GetMacroIndexByName(ns.L.TWM_MANA) > 120, "full general list: per character")
    ns.SetTweak("macros", false)
    C_Item.GetItemCount, InCombatLockdown, UnitLevel = nil, nil, nil
    M.clear()
end)

test("consumable macros: mage food first, and buff food by class and talents", function()
    InCombatLockdown = function() return false end
    UnitLevel = function() return 50 end
    local bags = {}
    local M = fakeMacros()
    local ns = tweakNs()
    local class, tabs = "MAGE", { 0, 0, 0 }
    local unitClass = UnitClass
    UnitClass = function() return "x", class end
    local active
    C_SpecializationInfo = {
        GetSpecialization = function() return active end,
        GetSpecializationInfo = function(i) return active and 104 or i, "tab", "", "", "DAMAGER", 1, tabs[i] end,
    }
    C_Item.GetItemCount = function(id) return bags[id] or 0 end
    local F = ns.MACRO_LISTS
    bags[8952], bags[8075] = 3, 4 -- bought level 45 food, conjured level 35
    eq(ns.BestConsumable(F.FOOD, 50, nil, true), 8075, "mage food first")
    eq(ns.BestConsumable(F.FOOD, 50, nil, false), 8952, "switch off: the highest level")
    bags[8766], bags[3772] = 1, 1 -- bought level 45 water, conjured level 25
    eq(ns.BestConsumable(F.DRINK, 50, nil, true), 3772)
    ns.SetTweak("macros", true)
    assert(M.body(ns.L.TWM_FOOD):find("item:8075"), "the switch is on by default")
    ns.SetTweakOpt("macros", "conjured", false)
    assert(M.body(ns.L.TWM_FOOD):find("item:8952"), "off: the highest level again")
    -- Buff food: steak (agi), tuber (int), omelet (sta), dumplings (str), soup (spell damage).
    bags[250072], bags[18254], bags[12218], bags[20452], bags[13931] = 1, 1, 1, 1, 1
    eq(ns.BestBuffFood(50), 13931, "a mage eats for spell damage")
    class = "ROGUE"
    eq(ns.BestBuffFood(50), 250072, "a rogue for agility")
    class, tabs = "WARRIOR", { 0, 0, 31 }
    eq(ns.BestBuffFood(50), 12218, "a protection warrior for stamina")
    tabs = { 31, 0, 0 }
    eq(ns.BestBuffFood(50), 20452, "an arms warrior for strength")
    eq(ns.BestBuffFood(40), 12218, "dumplings and the steak need 45: stamina next")
    class, tabs = "PALADIN", { 31, 0, 0 }
    eq(ns.BestBuffFood(50), 18254, "a holy paladin without healing food: intellect")
    bags[18254] = nil
    eq(ns.BestBuffFood(50), 12218, "then stamina")
    class = "DRUID"
    active = 3
    eq(ns.BestBuffFood(50), 250072, "a guardian druid (the game's specialization) eats for agility")
    active = nil
    -- the other set of talents: the macro follows the switch
    class, bags = "WARRIOR", { [12218] = 1, [20452] = 1 }
    local T = dofile("tests/talents.lua")({ active = 1, sets = { { 31, 0, 0 }, { 0, 0, 31 } }, lines = { 26, 256, 257 } })
    eq(ns.BestBuffFood(50), 20452, "arms: strength")
    T.active = 2
    eq(ns.BestBuffFood(50), 12218, "protection, the second set: stamina")
    local heard = {}
    local listen = ns.TweakListen
    ns.TweakListen = function(_, event) heard[event] = true end
    ns.SetTweak("macros", false); ns.SetTweak("macros", true)
    ns.TweakListen = listen
    eq(heard.ACTIVE_TALENT_GROUP_CHANGED, true, "the tweak hears the switch")
    T.Restore()
    class, tabs = "PALADIN", { 31, 0, 0 }
    bags = {}
    eq(ns.BestBuffFood(50), nil)
    bags[2680] = 1
    eq(ns.BestBuffFood(50), 2680, "any buff food when none gives the class's stats")
    ns.SetTweakOpt("macros", "buff", true)
    eq(M.body(ns.L.TWM_BUFF), "#showtooltip item:2680\n/use item:2680")
    ns.SetTweak("macros", false)
    C_Item.GetItemCount, InCombatLockdown, UnitLevel, UnitClass = nil, nil, nil, unitClass
    C_SpecializationInfo = nil
    M.clear()
end)

test("quieter game: mutes the ticked kinds and gives every sound back", function()
    local muted = {}
    MuteSoundFile = function(id) muted[id] = true end
    UnmuteSoundFile = function(id) muted[id] = nil end
    local ns = tweakNs()
    for _, kind in ipairs(ns.MUTE_KINDS) do
        assert(#(ns.MUTE_SOUNDS[kind] or {}) > 0, kind .. " has sounds")
        assert(ns.T.en["TWP_MUTE_" .. kind:upper()], kind .. " has a text")
    end
    local rain = ns.MUTE_SOUNDS.weather[1]
    local hoof = ns.MUTE_SOUNDS.hooves[1]
    ns.SetTweak("muteSounds", true)
    eq(muted[hoof], true)
    eq(muted[rain], nil, "rain is not ticked by default")
    ns.SetTweakOpt("muteSounds", "weather", true)
    eq(muted[rain], true)
    ns.SetTweakOpt("muteSounds", "hooves", false)
    eq(muted[hoof], nil, "unticked: back at once")
    ns.SetTweak("muteSounds", false)
    eq(next(muted), nil, "off: every sound back")
    MuteSoundFile, UnmuteSoundFile = nil, nil
end)

test("swing timer style: paints the game's bars, red out of reach, and gives their look back", function()
    local cv = fakeCVars({ showSwingTimer = "0" })
    local function swingFrame(atlas)
        local sb = { tex = atlas, color = { 1, 1, 1 } }
        function sb:SetStatusBarTexture(t) self.tex = t end
        function sb:SetStatusBarColor(r, g, b) self.color = { r, g, b } end
        local bg = { SetVertexColor = function(self, r) self.r = r end }
        local f = { StatusBar = sb, Background = bg, barTexture = atlas, hooks = {} }
        function f:ApplyRangePresentation() end
        return f
    end
    SwingTimerMainHandFrame = swingFrame("ui-swingtimerbar-filling-mainhand")
    SwingTimerRangedFrame = swingFrame("ui-swingtimerbar-filling-ranged")
    hooksecurefunc = function(t, m, fn) local old = t[m]; t[m] = function(...) old(...); fn(...) end end
    RAID_CLASS_COLORS = { PRIEST = { r = 1, g = 1, b = 1 } }
    local ns = tweakNs()
    ns.SetTweak("swingStyle", true)
    local mh = SwingTimerMainHandFrame
    eq(mh.StatusBar.tex, "Interface\\Buttons\\WHITE8X8")
    eq(mh.StatusBar.color[1], 1, "class colour")
    eq(cv.showSwingTimer, "1", "the game's bars show")
    mh.isOutOfRange = true
    mh:ApplyRangePresentation()
    eq(mh.StatusBar.color[2], 0.25, "red while out of reach")
    ns.SetTweakOpt("swingStyle", "range", false)
    eq(mh.StatusBar.color[2], 1)
    ns.SetTweakOpt("swingStyle", "color", "bronze")
    eq(mh.StatusBar.color[1], 0.643)
    ns.SetTweak("swingStyle", false)
    eq(mh.StatusBar.tex, "ui-swingtimerbar-filling-mainhand", "the game's own bar again")
    eq(cv.showSwingTimer, "0")
    mh:ApplyRangePresentation()
    eq(mh.StatusBar.tex, "ui-swingtimerbar-filling-mainhand", "a hook does nothing while off")
    SwingTimerMainHandFrame, SwingTimerRangedFrame, hooksecurefunc, RAID_CLASS_COLORS, C_CVar = nil, nil, nil, nil, nil
end)

test("right-click guild invite: only for another readable player, only when the player may invite", function()
    local menus = {}
    Menu = { ModifyMenu = function(tag, fn) menus[tag] = fn end }
    local opened
    ChatFrameUtil = { OpenChat = function(t) opened = t end }
    local can = true
    IsInGuild = function() return true end
    CanGuildInvite = function() return can end
    UnitIsPlayer = function(u) return u ~= "npc" end
    local ns = tweakNs()
    eq(ns.InviteName({ name = "Thrall" }), "Thrall")
    eq(ns.InviteName({ name = "Tester" }), nil, "never the player's own name")
    eq(ns.InviteName({ unit = "npc", name = "Hogger" }), nil)
    issecretvalue = function(v) return v == "secret" end
    eq(ns.InviteName({ name = "secret" }), nil, "a secret name is left alone")
    issecretvalue = nil
    eq(next(menus), nil, "the menu is changed only once the tweak is on")
    ns.SetTweak("guildInvite", true)
    local fn = menus.MENU_UNIT_FRIEND
    assert(fn, "the chat name menu")
    local made = {}
    local root = { CreateDivider = function() end, CreateButton = function(_, text, click) made[#made + 1] = { text, click } end }
    fn(nil, root, { name = "Thrall" })
    eq(made[1][1], ns.L.TW_GI_MENU)
    made[1][2]()
    eq(opened, "/ginvite Thrall", "the chat box gets the command, the player's Enter sends it")
    can = false
    fn(nil, root, { name = "Jaina" })
    eq(#made, 1, "nothing for a player who may not invite")
    can = true
    ns.SetTweak("guildInvite", false)
    fn(nil, root, { name = "Jaina" })
    eq(#made, 1, "nothing while the tweak is off")
    Menu, ChatFrameUtil, IsInGuild, CanGuildInvite, UnitIsPlayer = nil, nil, nil, nil, nil
end)

test("bag item links in chat: [ and letters list bag items, Tab puts the first in as a link", function()
    local bags = {
        [0] = { { link = "|cffffffff|Hitem:4306::|h[Silk Cloth]|h|r", id = 4306, count = 10, q = 1 },
                { link = "|cffffffff|Hitem:4306::|h[Silk Cloth]|h|r", id = 4306, count = 5, q = 1 },
                { link = "|cff1eff00|Hitem:2|h[Fine Silken Robe]|h|r", id = 2, count = 1, q = 2 } },
        [5] = { { link = "|cffffffff|Hitem:3|h[Шёлк]|h|r", id = 3, count = 2, q = 1 } },
    }
    NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
    C_Container = {
        GetContainerNumSlots = function(b) return bags[b] and #bags[b] or 0 end,
        GetContainerItemInfo = function(b, s)
            local e = bags[b] and bags[b][s]
            if e then return { hyperlink = e.link, itemID = e.id, stackCount = e.count, quality = e.q, iconFileID = 1 } end
        end,
    }
    local ns = tweakNs()
    eq(ns.ChatItemQuery("need [si"), "si")
    eq(select(2, ns.ChatItemQuery("need [si")), 6, "where the [ stands")
    eq(ns.ChatItemQuery("need [s"), nil, "two letters first")
    eq(ns.ChatItemQuery("need [silk]"), nil, "a closed bracket is no query")
    eq(ns.ChatItemQuery("|Hitem:1|h[Silk"), nil, "inside a link is no query")
    eq(ns.ChatItemQuery("[Шё"), "Шё", "letters, not bytes")
    local m = ns.ChatItemMatches("silk")
    eq(#m, 2)
    eq(m[1].name, "Silk Cloth", "a name that starts with it comes first")
    eq(m[1].count, 15, "stacks add up")
    eq(m[2].name, "Fine Silken Robe")
    eq(ns.ChatItemMatches("шЁЛ")[1].id, 3, "Cyrillic in any case, the reagent bag too")
    local txt, pos = ns.ChatItemInsert("need [si please", 6, 8, "<link>")
    eq(txt, "need <link> please")
    eq(pos, 11)
    -- the chat box: only hooks, never a script of ours
    local box = { text = "", cur = 0, hooks = {} }
    function box:HookScript(name, fn) self.hooks[name] = fn end
    function box:SetScript() error("a chat box script must never be replaced") end
    function box:GetText() return self.text end
    function box:SetText(t) self.text = t; self.cur = #t end
    function box:GetCursorPosition() return self.cur end
    function box:SetCursorPosition(p) self.cur = p end
    ChatFrame1EditBox = box
    ns.SetTweak("chatItems", true)
    assert(box.hooks.OnTextChanged and box.hooks.OnTabPressed, "the box is hooked")
    box.text, box.cur = "wts [sil", 8
    box.hooks.OnTextChanged(box)
    box.hooks.OnTabPressed(box)
    eq(box.text, "wts |cffffffff|Hitem:4306::|h[Silk Cloth]|h|r", "Tab put the first one in")
    box.text, box.cur = "wts [sil", 8
    ns.SetTweak("chatItems", false)
    box.hooks.OnTextChanged(box)
    box.hooks.OnTabPressed(box)
    eq(box.text, "wts [sil", "nothing while the tweak is off")
    ChatFrame1EditBox, C_Container, NUM_TOTAL_EQUIPPED_BAG_SLOTS = nil, nil, nil
end)

test("compact settings: cells in two columns, a long one takes a row and leaves no hole", function()
    Fake { addons = {} }
    local ns = Load()
    local S = ns.Skin
    local db = { a = false, pick = "x", dep = true }
    local changed = 0
    local g, h = S.SettingGrid(UIParent, 400, {
        { head = "First" },
        { label = "A", get = function() return db.a end, set = function(v) db.a = v end,
          onChange = function() changed = changed + 1 end },
        { label = "A long one", wide = true, values = { "x", "y" }, text = function(v) return "is " .. v end,
          get = function() return db.pick end, set = function(v) db.pick = v end },
        { label = "C", get = function() return db.dep end, set = function(v) db.dep = v end,
          when = function() return db.a end },
        { head = "Second" },
        { label = "D", get = function() return true end, set = function() end },
    })
    eq(#g.cells, 4, "heads are no cells")
    -- A and C share the first row, the long one has the second, D the third
    eq(h, 2 * S.HEAD_H + 12 + 3 * S.CELL_H)
    eq(g.cells[2].wide, true)
    local a, pick, c = g.cells[1], g.cells[2], g.cells[3]
    eq(rawget(c, "off"), true, "a cell that depends on a setting that is off is dim")
    c:GetScript("OnClick")(c)
    eq(db.dep, true, "and its click does nothing")
    a:GetScript("OnClick")(a)
    eq(db.a, true); eq(a.switch:GetChecked(), true); eq(changed, 1)
    g:Refresh()
    eq(rawget(c, "off"), false)
    a.switch:GetScript("OnClick")(a.switch)
    eq(db.a, false, "the small switch itself clicks too")
    -- a setting with several values opens one shared list
    eq(pick.value:GetText(), "is x")
    pick:GetScript("OnClick")(pick)
    local m = S.pickMenu
    eq(m:IsShown(), true)
    eq(m.rows[2]:GetText(), "is y")
    m.rows[2]:GetScript("OnClick")(m.rows[2])
    eq(db.pick, "y"); eq(pick.value:GetText(), "is y"); eq(m:IsShown(), false)
    pick:GetScript("OnClick")(pick)
    pick:GetScript("OnClick")(pick)
    eq(m:IsShown(), false, "a second click closes the list")
end)

test("compact settings: a card of sections keeps the long name and the description in the tooltip", function()
    Fake { addons = {} }
    local ns = Load()
    local S = ns.Skin
    local db = { a = true }
    local knob = CreateFrame("Frame", nil, UIParent)
    knob:SetSize(40, 22)
    local card, h, grid = S.CompactCard(UIParent, 400, {
        { "First", {
            { "A long name of a setting", "What it does", function() return db.a end, function(v) db.a = v end,
              short = "Short", extra = knob },
            { "Plain", nil, control = knob },
        } },
        { "Second", { { "B", nil, function() return false end, function() end } }, "A hint for the section" },
    }, 1)
    eq(card.grid, grid)
    eq(#grid.cells, 3)
    eq(h > 2 * S.HEAD_H + 3 * S.CELL_H, true, "the card is as high as its heads and cells")
    local a = grid.cells[1]
    eq(a.text:GetText(), "Short")
    eq(a.opt.tip, "A long name of a setting\nWhat it does")
    eq(a.opt.extra, knob, "a small control stands beside the switch")
    eq(grid.cells[2].control, knob)
    eq(grid.cells[3].opt.tip, "A hint for the section")
    a:GetScript("OnClick")(a)
    eq(db.a, false)
end)

test("after the fight: an action waits for the fight's end, the last wish of a key wins, an error stops nothing", function()
    Fake { addons = {} }
    local ns = Load()
    local S = ns.Skin
    local fight, ran = false, {}
    InCombatLockdown = function() return fight end
    eq(S.AfterCombat("a", function() ran[#ran + 1] = "a0" end), true, "out of combat it runs at once")
    eq(ran[1], "a0")
    fight = true
    eq(S.AfterCombat("a", function() ran[#ran + 1] = "a1" end), false)
    S.AfterCombat("b", function() error("broken") end)
    S.AfterCombat("a", function() ran[#ran + 1] = "a2" end)
    S.AfterCombat("c", function() ran[#ran + 1] = "c" end)
    eq(S.CombatWaits("a"), true)
    local errors = {}
    geterrorhandler = function() return function(e) errors[#errors + 1] = e end end
    local function regen()
        for _, f in ipairs(W.frames) do
            local h = rawget(f, "_OnEvent")
            if h then h(f, "PLAYER_REGEN_ENABLED") end
        end
    end
    regen()
    eq(#ran, 1, "nothing runs while the fight goes on")
    fight = false
    regen()
    eq(table.concat(ran, ","), "a0,a2,c", "the last wish of a key, in order")
    eq(#errors, 1, "the broken action is reported once")
    eq(S.CombatWaits("a"), false)
    regen()
    eq(#ran, 3, "each runs once")
    geterrorhandler, InCombatLockdown = nil, nil
end)

test("the fake clients refuse a change to a secure frame, its anchor or its parent in a fight", function()
    Fake { addons = {} }
    local fight = false
    InCombatLockdown = function() return fight end
    local parent = CreateFrame("Frame", "P", UIParent)
    local anchor = CreateFrame("Frame", "A", UIParent)
    local b = CreateFrame("Button", "B", parent, "SecureActionButtonTemplate")
    b:SetPoint("LEFT", anchor, "RIGHT", 0, 0)
    fight = true
    for _, call in ipairs({ function() b:SetAttribute("type", "macro") end, function() b:Show() end,
                            function() anchor:SetWidth(10) end, function() parent:Hide() end }) do
        eq(pcall(call), false, "refused")
    end
    -- the game refuses even Show and Hide of an anchor (MobFinder's card in the error log)
    eq(pcall(function() anchor:Show() end), false, "an anchor may not show")
    eq(#W.blocked, 5)
    eq(W.SecureRun(function() b:SetAttribute("type", "spell"); return 1 end), 1, "secure code may")
    fight = false
    b:SetAttribute("type", "macro")
    InCombatLockdown = nil
end)

-- Skin copies (audit B1, B8, C3) ---------------------------------------------------------------

local SKIN_TEXT = io.open("Gulli-Toolkit/Skin.lua"):read("*a")
local SKIN_V = tonumber(SKIN_TEXT:match("\nlocal SKIN_V = (%d+)"))
-- Loads Skin.lua as the copy of `folder`; `v` stands in for its version (an older or newer copy).
local function loadSkin(folder, v)
    local text = SKIN_TEXT
    if v then text = text:gsub("\nlocal SKIN_V = %d+", "\nlocal SKIN_V = " .. v, 1) end
    local ns = {}
    assert(loadstring(text, "@" .. folder .. "/Skin.lua"))(folder, ns)
    return ns.Skin
end

test("the skin has a stamped version", function()
    assert(SKIN_V and SKIN_V > 202612000000, "sync.sh stamped the version")
    Fake({})
    eq(loadSkin("Gulli-A").VERSION, SKIN_V)
end)

test("a loaded skin leaves no frame ticking: lines snap on scale changes, not on a timer", function()
    Fake({})
    GulliHUD = nil
    local before = #W.frames
    loadSkin("Gulli-A")
    loadSkin("Gulli-B")
    for i = before + 1, #W.frames do
        eq(rawget(W.frames[i], "_OnUpdate"), nil, "frame " .. i .. " has no OnUpdate")
    end
end)

test("copies of one skin version share Media, fonts and one font watcher", function()
    Fake({})
    GulliHUD = nil
    local a = loadSkin("Gulli-A")
    local b = loadSkin("Gulli-B")
    assert(b.DOT_MARK:find("AddOns\\Gulli-A\\Media", 1, true), "the second copy takes the first one's Media")
    eq(b.FontFile("body", "roman"), a.FontFile("body", "roman"), "and its font files")
    assert(a.FontFile("body", "roman"):find("Gulli-A", 1, true))
    local la = a.FontState()
    local lb = b.FontState()
    eq(la, lb, "one font state for both")
    eq(#GulliHUD.fontWatch[SKIN_V].redress, 2, "the one watcher tells both copies")
    -- another version keeps its own folder and state
    local c = loadSkin("Gulli-C", SKIN_V - 1)
    assert(c.DOT_MARK:find("AddOns\\Gulli-C\\Media", 1, true), "an older copy keeps its own Media")
    assert(c.FontState() ~= la, "and its own font state")
end)

test("a refused font file is asked again by one watcher for every copy", function()
    Fake({})
    GulliHUD = nil
    local ok = false
    local oldCF = CreateFrame
    local timers = {}
    C_Timer = C_Timer or {}
    local oldAfter = C_Timer.After
    C_Timer.After = function(_, fn) timers[#timers + 1] = fn end
    CreateFrame = function(...)
        local f = oldCF(...)
        rawset(f, "CreateFontString", function()
            local fs = stubText()
            fs.SetFont = function(_, file) if file:find("FiraSans") then return ok end return true end
            return fs
        end)
        return f
    end
    local a = loadSkin("Gulli-A")
    local b = loadSkin("Gulli-B")
    eq(a.CanLoadFont(a.FontFile("body", "roman"):gsub("FRIZQT__", "x")), true)
    local file = "Interface\\AddOns\\Gulli-A\\Media\\Fonts\\FiraSans-Medium.ttf"
    eq(a.CanLoadFont(file), false, "refused at first")
    eq(b.CanLoadFont(file), false, "the other copy knows it waits")
    eq(#timers, 1, "one watcher, not one per copy")
    ok = true
    timers[1]()
    eq(a.CanLoadFont(file), true, "taken once the client reads it")
    eq(b.CanLoadFont(file), true)
    CreateFrame, C_Timer.After = oldCF, oldAfter
end)

test("a scale change snaps the lines of every copy's boxes, hidden ones too, and only when it changed", function()
    Fake({})
    GulliHUD = nil
    local a = loadSkin("Gulli-A")
    local b = loadSkin("Gulli-B")
    local oldPU = PixelUtil
    PixelUtil = { GetNearestPixelSize = function(u, k) return 1 / k end }
    local scale = 1
    local function box(S)
        local f = { GetEffectiveScale = function() return scale end, IsVisible = function() return false end }
        function f:CreateTexture()
            local t = {}
            for _, m in ipairs({ "SetTexture", "SetVertexColor", "SetPoint", "SetAllPoints", "SetTexCoord", "SetColorTexture" }) do t[m] = function() end end
            function t:SetWidth(v) self.w = v end; function t:SetHeight(v) self.h = v end
            function t:SetSize(x, y) self.w, self.h = x, y end
            return t
        end
        S.Box(f)
        return f
    end
    local fa, fb = box(a), box(b)
    scale = 2
    local w = { GetScale = function(self) return self.k or 1 end, SetScale = function(self, k) self.k = k end }
    a.ApplyScale(w, 2)
    for _, f in ipairs({ fa, fb }) do
        local h = f.hair[1]
        eq(h[2] == "v" and h[1].w or h[1].h, 0.5, "one pixel at the new scale, hidden and of the other copy too")
    end
    scale = 3
    a.ApplyScale(w, 2)
    local h = fa.hair[1]
    eq(h[2] == "v" and h[1].w or h[1].h, 0.5, "the same scale snaps nothing")
    PixelUtil = oldPU
end)

test("the newest skin lays out the notices; entries of any copy are read with care", function()
    Fake({})
    GulliHUD = nil
    loadSkin("Gulli-New", SKIN_V + 1)
    local newest = GulliHUD.restack
    local old = loadSkin("Gulli-Old", SKIN_V)
    eq(GulliHUD.restack, newest, "an older copy loaded later leaves the layout to the newest")
    eq(GulliHUD.restackV, SKIN_V + 1)
    GulliHUD.toasts[#GulliHUD.toasts + 1] = "junk"
    GulliHUD.toastAt = 5
    old.RestackToasts()
    eq(#GulliHUD.toasts, 0, "a stray entry is dropped, not an error")
    -- movers and minimap places of other copies
    GulliHUD.movers = { "junk", { selected = true } }
    GulliHUD.touched = { [{}] = "x" }
    old.SelectMover(nil)
    old.MoversRestore()
    local angle = old.AloneAngle({ "junk", { angle = "x" }, { angle = 200 } }, 1)
    assert(angle ~= 200, "a place of another copy still counts, a broken one is skipped")
end)

test("tooltips of world objects take lines through the Gulli block", function()
    Fake({})
    GulliHUD = nil
    local calls = {}
    TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn) calls[kind] = fn end }
    Enum = Enum or {}
    local old = Enum.TooltipDataType
    Enum.TooltipDataType = { Item = 0, Spell = 1, Unit = 2, Object = 8 }
    local S = loadSkin("Gulli-A")
    S.TipProvider("item", "A", function() end)
    eq(calls[8], nil, "no hook on objects before a module asks for them")
    local guid, name
    S.TipProvider("object", "Gathering", function(g, n) guid, name = g, n; return { { left = "Herbalism 115" } } end)
    local lines = {}
    local tt = { AddLine = function(_, s) lines[#lines + 1] = s end, NumLines = function() return 1 end }
    calls[8](tt, { guid = "GameObject-0-1", lines = { { leftText = "Kingsblood" } } })
    eq(guid, "GameObject-0-1"); eq(name, "Kingsblood"); eq(lines[1], "Herbalism 115")
    calls[8] = nil
    S.TipProvider("object", "Other", function() end)
    eq(calls[8], nil, "hooked once")
    TooltipDataProcessor, Enum.TooltipDataType = nil, old
end)

test("the tooltip block sorts its providers when one comes, not on each show", function()
    Fake({})
    GulliHUD = nil
    local S = loadSkin("Gulli-A")
    S.TipProvider("item", "Zeta", function() return { { left = "z" } } end)
    S.TipProvider("item", "Tooltip", function() return { { left = "t" } } end)
    local sorts, oldSort = 0, table.sort
    table.sort = function(...) sorts = sorts + 1; return oldSort(...) end
    local first = S.TipCollect("item", 1)
    for _ = 1, 200 do S.TipCollect("item", 1) end
    eq(sorts, 1, "sorted once")
    eq(first[1].left, "t"); eq(first[2].left, "z")
    -- an older copy of the skin writes the table itself
    GulliHUD.tip.fns.item.Attune = function() return { { left = "a" } } end
    local again = S.TipCollect("item", 1)
    table.sort = oldSort
    eq(sorts, 2, "a provider added by an older copy sorts again")
    eq(#again, 3); eq(again[2].left, "a", "Attune by S.TIP_ORDER, before modules it does not name")
    -- what the block itself leaves, beside the providers' own lines (it was about 0.9 KB a show)
    local function garbage(fn)
        collectgarbage("collect")
        local was = collectgarbage("count")
        collectgarbage("stop")
        for _ = 1, 1000 do fn() end
        local grew = collectgarbage("count") - was
        collectgarbage("restart")
        return grew
    end
    local fns = GulliHUD.tip.fns.item
    local own = garbage(function() fns.Zeta(); fns.Tooltip(); fns.Attune() end)
    local all = garbage(function() S.TipCollect("item", 1) end)
    assert(all - own < 250, "1000 shows leave little garbage of the block's own, got " .. (all - own) .. " KB")
end)

test("addon messages: only the group (and the guild when asked), plain text, never a secret", function()
    Fake { addons = {} }
    local ns = Load()
    local S = ns.Skin
    local party = { "Ann", "Bullet" }
    UnitExists = function(u) return party[tonumber(u:match("party(%d)") or 0)] ~= nil end
    UnitName = function(u) if u == "player" then return "Tester" end return party[tonumber(u:match("party(%d)") or 0)] end
    IsInRaid = function() return false end
    IsInGuild = function() return true end
    GetNumGuildMembers = function() return 1 end
    GetGuildRosterInfo = function() return "Gil-Realm" end
    eq(S.CommAccept("x", "PARTY", "Ann-Realm"), true)
    eq(S.CommAccept("x", "PARTY", "Bullet Rainy-Realm"), true, "a surname")
    eq(S.CommAccept("x", "PARTY", "Eve-Realm"), false, "not in the group")
    eq(S.CommAccept("x", "WHISPER", "Eve"), false)
    eq(S.CommAccept("x", "WHISPER", "Ann"), true)
    eq(S.CommAccept("x", "GUILD", "Gil-Realm"), false, "guild only when asked")
    eq(S.CommAccept("x", "GUILD", "Gil-Realm", { guild = true }), true)
    eq(S.CommAccept("x", "WHISPER", "Gil-Realm", { guild = true }), true)
    eq(S.CommAccept(string.rep("x", 300), "PARTY", "Ann"), false, "too long")
    issecretvalue = function(v) return v == "SECRET" end
    eq(S.CommAccept("SECRET", "PARTY", "Ann"), false)
    eq(S.Plain("SECRET"), "")
    issecretvalue = nil
    eq(S.Plain("a|Tb\nc"), "a||Tb c")
    eq(S.Plain("\208\159\208\176", 3), "\208\159", "cut on a whole character")
    local told = 0
    local on = ns.OnVersions
    ns.OnVersions = function() told = told + 1 end
    for _, f in ipairs(W.frames) do
        local h = rawget(f, "_OnEvent")
        if h then
            h(f, "CHAT_MSG_ADDON", ns.VERSION_PREFIX, "V|Core=99.0.0", "WHISPER", "Eve-Realm")
            h(f, "CHAT_MSG_ADDON", ns.VERSION_PREFIX, "V|Core=99.0.0", "PARTY", "Ann-Realm")
        end
    end
    eq(told, 1, "a newer version is told only by a member of the group")
    ns.OnVersions = on
    UnitExists, UnitName, IsInRaid, IsInGuild, GetNumGuildMembers, GetGuildRosterInfo = nil, nil, nil, nil, nil, nil
end)

test("S.Char keys a character by its GUID; S.CharMove moves old name keys once (audit A2)", function()
    Fake({})
    local S = Load().Skin
    local saved = {}
    UnitName = function() return "Bullet", "Rainy" end
    Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
    GetRealmName = function() return "Realm One" end
    UnitClass = function() return "Mage", "MAGE" end
    local c = S.Char(saved)
    eq(c.key, W.GUID)
    eq(c.full, "Bullet Rainy")
    eq(saved.realm, "Realm One")
    GetRealmName = function() return "" end
    eq(S.Char(saved).realm, "Realm One", "an empty realm takes the last one seen")
    eq(S.Char(saved).key, W.GUID, "and the key stays")
    GetRealmName = function() return "Realm One" end
    local map = { ["Bullet-Realm One"] = { class = "MAGE", n = 1 }, ["Bullet-?"] = { n = 2 },
                  ["Bullet Storm-Realm One"] = { n = 3 }, ["Other-Realm One"] = { n = 4 } }
    eq(S.CharMove(map, c), 2)
    eq(map[W.GUID].n, 1)
    eq(map["Bullet-?"], nil)
    eq(map["Bullet Storm-Realm One"].n, 3, "another surname stays")
    eq(map["Other-Realm One"].n, 4)
    eq(S.CharMove(map, c), 0, "nothing moves twice")
    map = { ["Bullet-Realm One"] = { class = "WARRIOR" } }
    eq(S.CharMove(map, c), 0, "another class stays")
end)

test("game strings: one reader of the game's format strings for every module", function()
    Fake { addons = {} }
    local S = Load().Skin
    local who, item = S.FormatMatch("%s won: %s", "Bob won: [Sword] (x)")
    eq(who, "Bob"); eq(item, "[Sword] (x)")
    -- numbered arguments come back in argument order
    who, item = S.FormatMatch("%2$s получает %1$s", "Вася получает [Меч]")
    eq(who, "[Меч]", "argument 1 is the item"); eq(item, "Вася")
    -- a plural form is any one word, the number stays a capture
    local mob, xp = S.FormatMatch("%s погибает, вы получаете %d |4очко:очка:очков; опыта.",
                                  "Кабан погибает, вы получаете 45 очков опыта.")
    eq(mob, "Кабан"); eq(tonumber(xp), 45)
    eq(S.FormatMatch("%s погибает, вы получаете %d |4очко:очка:очков; опыта.", "Вы получаете 45 опыта."), nil)
    -- `start`: a bonus the game adds at the end still matches
    local _, gain = S.FormatMatch("%s dies, you gain %d experience.", "Boar dies, you gain 120 experience. (+60 exp Rested bonus)", true)
    eq(tonumber(gain), 120)
    eq(S.FormatMatch("%s dies, you gain %d experience.", "Boar dies, you gain 120 experience. (+60)"), nil, "without it the whole line")
    -- |1 choice, escapes and a literal %%
    eq(tonumber((S.FormatMatch("%d |1Slot;Slots; %s (%%)", "16 Slots Bag (%)"))), 16)
    eq(S.FormatMatch("You receive loot: %sx%d.", "You receive loot: [Ore]x3."), "[Ore]")
    eq(select(2, S.FormatMatch("You receive loot: %sx%d.", "You receive loot: [Ore]x3.")), "3")
    -- the pattern is kept, and odd input is nil, never an error
    local p1 = S.FormatPattern("%s has been reset.")
    eq(S.FormatPattern("%s has been reset."), p1)
    eq(S.FormatPattern(nil), nil); eq(S.FormatMatch("%s", nil), nil); eq(S.FormatMatch(nil, "x"), nil)
    issecretvalue = function(v) return v == "secret" end
    eq(S.FormatMatch("%s", "secret"), nil, "a secret line is left alone")
    issecretvalue = nil
end)

test("S.Fill paints a box, and the skin defines each S function once", function()
    local ns = Load()
    local S = ns.Skin
    local f = CreateFrame("Frame")
    S.Box(f, S.SURFACE, S.EDGE, S.R_MD)
    local parts = rawget(f, "fills") or { rawget(f, "bg") }
    eq(#parts > 0, true, "a box has fill textures")
    local seen = {}
    for i, t in ipairs(parts) do
        rawset(t, "SetVertexColor", function(_, r, g, b, a) seen[i] = { r, g, b, a } end)
    end
    S.Fill(f, { 0.1, 0.2, 0.3, 0.4 })
    for i = 1, #parts do
        eq(seen[i] and seen[i][1], 0.1, "fill " .. i .. " takes the new colour")
        eq(seen[i] and seen[i][4], 0.4)
    end
    eq(rawget(f, 1), nil, "no colour is written into the frame")
    -- a second definition of one name in Skin.lua replaces the first for every caller (#947)
    local names = {}
    for line in io.lines("Gulli-Toolkit/Skin.lua") do
        local name = line:match("^function S%.([%w_]+)%(")
        if name then
            eq(names[name], nil, "S." .. name .. " is defined twice in Skin.lua")
            names[name] = true
        end
    end
end)

test("saved variables: broken values take their defaults, a broken start stops only its module", function()
    Fake({ addons = { { name = "Gulli-Toolkit", enabled = true, loaded = true,
        meta = { SavedVariables = "GulliToolkitDB", SavedVariablesPerCharacter = "GulliToolkitCharDB" } } } })
    GulliToolkitDB, GulliToolkitCharDB = 5, "x"
    local ns = Load()
    eq(type(GulliToolkitDB), "table", "a root that is no table starts anew")
    eq(type(GulliToolkitCharDB) ~= "string", true, "a per-character root that is no table is dropped")
    eq(#W.handled, 0, "and the start does not fail")
    local S = ns.Skin
    local list = { 1 }
    local db = { a = 5, b = "x", c = {}, d = 0 / 0, e = true, g = 1 / 0, i = false, j = 7 }
    S.FillDefaults(db, { a = {}, b = 1, c = 2, d = 3, e = false, f = { list = list }, g = 4, h = "auto",
                         i = 5, j = "word" })
    eq(type(db.a), "table", "a value where a table belongs")
    eq(db.b, 1, "a word where a number belongs (a stepper would do arithmetic on it)")
    eq(db.i, false, "false stays: it is off for some of them")
    eq(db.j, "word", "a number where a word belongs")
    local saved = { hidden = 5, off = { x = true } }
    S.SavedTables(saved, "hidden", "off", "missing")
    eq(saved.hidden, nil, "a saved table of another kind is dropped, its module starts it anew")
    eq(saved.off.x, true, "a good one stays")
    eq(db.c, 2, "a table where a value belongs")
    eq(db.d, 3, "NaN")
    eq(db.g, 4, "infinity")
    eq(db.e, true, "a false default takes any value")
    eq(db.h, "auto")
    eq(db.f.list[1], 1); eq(db.f.list ~= list, true, "a table default is copied")
    -- a module whose start fails stops alone, with one error in the log
    local frame = CreateFrame("Frame")
    local heard = 0
    frame:SetScript("OnEvent", function(_, event, name)
        heard = heard + 1
        if name == "Gulli-Test" then error("broken start") end
    end)
    local m = { events = frame }
    assert(loadfile("Gulli-Toolkit/Skin.lua"))("Gulli-Test", m)
    local run = frame:GetScript("OnEvent")
    run(frame, "ADDON_LOADED", "Gulli-Other")
    eq(heard, 1, "another addon's load passes through")
    run(frame, "ADDON_LOADED", "Gulli-Test")
    eq(m.broken, true)
    eq(#W.handled, 1, "one error")
    eq(tostring(W.handled[1]):find("broken start", 1, true) ~= nil, true)
    run(frame, "BAG_UPDATE_DELAYED")
    eq(heard, 2, "a broken module hears nothing more")
    eq(#W.handled, 1)
end)

test("bags: one reading for every copy of the skin, the reagent bag in it, listeners after the reading", function()
    Fake { addons = {} }
    local ns = Load()
    local S = ns.Skin
    -- a second module with its own copy of the skin
    local other = {}
    assert(loadfile("Gulli-Toolkit/Skin.lua"))("Gulli-Other", other)
    local bags = { [0] = { { 100, 3 } }, [5] = { { 200, 20 }, { 100, 2 } } }
    local walks = 0
    NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
    C_Container = {
        GetContainerNumSlots = function(b) if b == 0 then walks = walks + 1 end return bags[b] and 4 or 0 end,
        GetContainerItemInfo = function(b, s)
            local e = bags[b] and bags[b][s]
            return e and { itemID = e[1], stackCount = e[2] } or nil
        end,
        GetContainerNumFreeSlots = function(b)
            if not bags[b] then return 0, 0 end
            return 4 - #bags[b], b == 5 and 1024 or 0
        end,
    }
    local seen = {}
    S.OnBags("A", function() seen[#seen + 1] = "A" .. S.BagCount(100) end)
    other.Skin.OnBags("B", function() seen[#seen + 1] = "B" .. other.Skin.BagCount(100) end)
    eq(S.BagCount(100), 5, "the reagent bag counts")
    eq(S.BagCount(200), 20)
    eq(S.BagFree(), 3, "plain bags only")
    eq(other.Skin.Bags().free[1024], 2)
    eq(walks, 1, "read once for both copies")
    eq(#S.Bags().slots, 3)
    -- a bag change: both copies hear it, the bags are walked once and both see the new count
    bags[0][1][2] = 10
    fire("BAG_UPDATE_DELAYED")
    eq(table.concat(seen, ","), "A12,B12")
    eq(walks, 2, "one walk for the change")
    -- the same copy hearing it again is a new change
    bags[0][1][2] = 1
    fire("BAG_UPDATE_DELAYED")
    eq(seen[3], "A3")
    eq(walks, 3)
    -- a forced read sees what changed without an event
    bags[0][1][2] = 4
    eq(S.BagCount(100), 3, "kept until an event")
    eq(S.Bags(true).count[100], 6)
    C_Container, NUM_TOTAL_EQUIPPED_BAG_SLOTS = nil, nil
end)

test("icon search: the picker keeps only the icons whose names match, and all again when off", function()
    local hooks = {}
    hooksecurefunc = function(t, m, fn)
        if type(t) == "table" and t == IconSelectorPopupFrameTemplateMixin then hooks[#hooks + 1] = fn; return end
        local old = t[m]; t[m] = function(...) old(...); fn(...) end
    end
    IconSelectorPopupFrameTemplateMixin = { OnShow = function() end }
    GenerateClosure = function(f, a) return function(...) return f(a, ...) end end
    C_SpellBook = { GetNumSpellBookSkillLines = function() return 1 end,
        GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = 2 } end,
        GetSpellBookItemInfo = function(slot) return ({ { name = "Fireball", iconID = 101 }, { name = "Frost Nova", iconID = 102 } })[slot] end }
    C_Container = { GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
        GetContainerItemInfo = function() return { iconFileID = 103, itemID = 7 } end }
    local icons = { 101, 102, 103, 104 }
    local selections
    local ns = tweakNs()
    C_Item = C_Item or {}
    local oldName = C_Item.GetItemNameByID
    C_Item.GetItemNameByID = function(id) if id == 7 then return "Fire Ruby" end end
    local picker = { BorderBox = CreateFrame("Frame"), IconSelector = CreateFrame("Frame"),
        GetIconByIndex = function(_, i) return icons[i] end, GetNumIcons = function() return #icons end,
        GetIndexOfIcon = function(_, icon) for i, x in ipairs(icons) do if x == icon then return i end end end,
        HookScript = function() end, IsShown = function() return true end }
    rawset(picker.IconSelector, "SetSelectionsDataProvider", function(_, get, num)
        selections = {}
        for i = 1, num() do selections[i] = get(i) end
    end)
    local q = ns.IconQuery("fire -ruby")
    eq(table.concat(q.need, ","), "fire"); eq(table.concat(q.without, ","), "ruby")
    eq(ns.IconQuery("   "), nil, "an empty search shows everything")
    ns.SetTweak("iconSearch", true)
    assert(#hooks == 1, "hooked the template's OnShow")
    hooks[1](picker)
    local box = ns.IconSearchHook(picker).box
    local function search(text)
        box:SetText(text)
        ns.IconSearchApply(picker)
        return table.concat(selections, ",")
    end
    eq(search("fire"), "101,103", "Fireball and the Fire Ruby in the bags")
    eq(search("fire -ruby"), "101")
    eq(search("frost nova"), "102", "every word must match")
    eq(search("104"), "104", "a file id")
    eq(search("zzz"), "")
    eq(picker:GetIndexOfIcon(102), nil, "an icon left out has no place")
    search("nova")
    eq(picker:GetIndexOfIcon(102), 1, "the place in the filtered list, so OK takes the right icon")
    ns.SetTweak("iconSearch", false)
    eq(table.concat(selections, ","), "101,102,103,104", "off: the whole list again")
    eq(picker:GetNumIcons(), 4)
    C_Item.GetItemNameByID = oldName
    hooksecurefunc, IconSelectorPopupFrameTemplateMixin, GenerateClosure, C_SpellBook, C_Container = nil, nil, nil, nil, nil
end)

-- ---------- disenchanting ----------

test("disenchanting: WoW Forever's bands and shares for a green, a blue and a purple", function()
    Fake { addons = {} }
    local S = Load().Skin
    local function near(a, b, what) assert(math.abs(a - b) < 1e-9, (what or "value") .. ": expected " .. b .. ", got " .. tostring(a)) end
    -- every item level from 5 has a green band, and the bands leave no gap
    local last = S.DE_MIN_LEVEL - 1
    for _, t in ipairs(S.DE_GREEN) do
        eq(t[1], last + 1, "a gap before " .. t[1]); last = t[2]
        near(t[10][1] + t[10][2] + t[10][3], 1, "armour shares of " .. t[1])
        near(t[11][1] + t[11][2] + t[11][3], 1, "weapon shares of " .. t[1])
    end
    local m = S.DisenchantMats(2, 12, 4)
    eq(m[1][1], 10940); near(m[1][2], 0.8 * 1.5); eq(m[2][1], 10938); near(m[2][2], 0.2 * 1.5); eq(m[3], nil, "no shard under 16")
    eq(m.need, 2)
    m = S.DisenchantMats(2, 12, 2)
    near(m[1][2], 0.2 * 1.5); near(m[2][2], 0.8 * 1.5)
    -- a green weapon of 21 to 30 gives Greater Magic Essence, armour of the same level the band's own
    eq(S.DisenchantMats(2, 23, 2)[2][1], 10939); eq(S.DisenchantMats(2, 23, 4)[2][1], 10998)
    eq(S.DisenchantMats(2, 28, 2)[2][1], 10939); eq(S.DisenchantMats(2, 28, 4)[2][1], 11082)
    m = S.DisenchantMats(2, 23, 4)
    near(m[1][2], 0.75 * 5); near(m[2][2], 0.15 * 1.5); eq(m[3][1], 10978); near(m[3][2], 0.10)
    m = S.DisenchantMats(2, 65, 4)
    eq(m[1][1], 16204); near(m[1][2], 0.775 * 3.5); eq(m[2][1], 16203); near(m[2][2], 0.2 * 2.5); near(m[3][2], 0.025)
    -- a blue of 5 to 20 gives what a green does, from 21 its shard
    m = S.DisenchantMats(3, 18, 4)
    eq(m[1][1], 10940); near(m[1][2], 0.75 * 2.5); eq(m.need, 2)
    m = S.DisenchantMats(3, 33, 2)
    eq(m[1][1], 11138); eq(m[1][2], 1); eq(m[2], nil)
    eq(S.DisenchantMats(3, 60, 4)[1][1], 14344)
    -- a purple: shards up to 55, then mostly a Nexus Crystal
    m = S.DisenchantMats(4, 42, 2)
    eq(m[1][1], 11177); eq(m[1][2], 3)
    m = S.DisenchantMats(4, 58, 4)
    eq(m[1][1], S.NEXUS); near(m[1][2], 0.8); eq(m[2][1], 14344); near(m[2][2], 0.2 * 3)
    m = S.DisenchantMats(4, 66, 4)
    near(m[1][2], 0.75 * 1.5); near(m[2][2], 0.25 * 3)
    eq(S.DisenchantMats(4, 39, 4), nil, "no band for a purple under 40")
    eq(S.DisenchantMats(2, 4, 4), nil); eq(S.DisenchantMats(1, 30, 4), nil); eq(S.DisenchantMats(5, 60, 4), nil)
    eq(S.DisenchantMats(2, 30, 7), nil, "only weapons and armour")
    eq(S.DisenchantMats(2, nil, 4), nil); eq(S.DisenchantMats(nil, 30, 4), nil)
    -- every material of the table is in the list a price scan reads
    local known = {}
    for _, id in ipairs(S.DE_MATERIALS) do known[id] = true end
    for q = 2, 4 do for lvl = 5, 70 do for _, class in ipairs({ 2, 4 }) do
        for _, mat in ipairs(S.DisenchantMats(q, lvl, class) or {}) do assert(known[mat[1]], "material " .. mat[1]) end
    end end end
    assert(known[S.DE_NATURE])
end)

test("disenchanting: what the game never disenchants, the essence of nature and the salvager's buff", function()
    Fake { addons = {} }
    local S = Load().Skin
    local function near(a, b) assert(math.abs(a - b) < 1e-9, "expected " .. b .. ", got " .. tostring(a)) end
    eq(S.DisenchantBlocked(11287), true, "a single id"); eq(S.DisenchantBlocked(11288), true, "inside a range")
    eq(S.DisenchantBlocked(11290), true, "a range's end"); eq(S.DisenchantBlocked(11291), false)
    eq(S.DisenchantBlocked(nil), false)
    eq(S.CanDisenchant(2, 30, 4, 11288), false)
    eq(S.CanDisenchant(2, 30, 4, 11291), true)
    eq(S.CanDisenchant(2, 30, 2, nil, 20), false, "a fishing pole")
    eq(S.CanDisenchant(2, 30, 4, nil, 5), false, "a cosmetic")
    eq(S.CanDisenchant(2, 30, 4, nil, 1, "INVTYPE_BODY"), false, "a shirt")
    eq(S.CanDisenchant(2, 30, 4, nil, 0, "INVTYPE_TABARD"), false)
    eq(S.CanDisenchant(2, 30, 4, 777, 1, "INVTYPE_CHEST", { [777] = true }), false, "the game refused it before")
    eq(S.CanDisenchant(2, 30, 4, 777, 1, "INVTYPE_CHEST", { [778] = true }), true)
    eq(S.CanDisenchant(2, 30, 4, 777, 1, "INVTYPE_CHEST", "broken"), true, "a broken list is no list")
    eq(S.DisenchantMats(2, 30, 4, { id = 11288 }), nil)
    eq(S.DisenchantWorth(2, 30, 4, function() return 100 end, nil, { id = 11288 }), nil)
    -- an epic of Hyjal or the Barrow Deeps gives the essence of nature on top
    eq(S.DisenchantNature(278202), true); eq(S.DisenchantNature(278223), false); eq(S.DisenchantBlocked(278202), false)
    local m = S.DisenchantMats(4, 66, 4, { id = 278202 })
    eq(m[#m][1], S.DE_NATURE); near(m[#m][2], S.DE_NATURE_CHANCE); eq(m.need, 1)
    local plain = S.DisenchantWorth(4, 66, 4, function(id) return id ~= S.DE_NATURE and 1000 or nil end, nil, { id = 278202 })
    near(plain, (0.75 * 1.5 + 0.25 * 3) * 1000)
    local with = S.DisenchantWorth(4, 66, 4, function() return 1000 end, nil, { id = 278202 })
    near(with, plain + 0.95 * 1000)
    -- the Arcane Salvager: half a unit more dust and essence on a green, shards as they are
    m = S.DisenchantMats(2, 23, 4, { salvager = true })
    near(m[1][2], 0.75 * 5.5); near(m[2][2], 0.15 * 2); near(m[3][2], 0.10)
    near(S.DisenchantMats(3, 33, 4, { salvager = true })[1][2], 1)
    eq(S.DisenchantBoosted(), false, "no aura call on this client")
    C_UnitAuras = { GetPlayerAuraBySpellID = function(id) return id == S.DE_SALVAGER_AURA and {} or nil end }
    eq(S.DisenchantBoosted(), true)
    C_UnitAuras = { GetPlayerAuraBySpellID = function() error("secret") end }
    eq(S.DisenchantBoosted(), false)
    C_UnitAuras = nil
end)

test("disenchanting: worth by prices, a missing essence by its pair, the cut", function()
    Fake { addons = {} }
    local S = Load().Skin
    local function near(a, b) assert(math.abs(a - b) < 1e-9, "expected " .. b .. ", got " .. tostring(a)) end
    local prices = { [10940] = 400, [10938] = 900 }
    local priceOf = function(id) return prices[id] end
    local worth, mats = S.DisenchantWorth(2, 12, 4, priceOf)
    near(worth, 0.8 * 1.5 * 400 + 0.2 * 1.5 * 900); eq(mats[1][1], 10940)
    near(S.DisenchantWorth(2, 12, 4, priceOf, 0.95), (0.8 * 1.5 * 400 + 0.2 * 1.5 * 900) * 0.95)
    -- three lesser essences make a greater one, and back
    prices[10938] = nil
    eq(S.DisenchantWorth(2, 12, 4, priceOf), nil, "a material it needs has no price")
    prices[10939] = 2700
    near(S.DisenchantWorth(2, 12, 4, priceOf), 0.8 * 1.5 * 400 + 0.2 * 1.5 * 900)
    local p, filled = S.DisenchantPrice(10938, priceOf)
    near(p, 900); eq(filled, true)
    prices[10939], prices[10938] = nil, 900
    near(S.DisenchantPrice(10939, priceOf), 2700)
    eq(S.DisenchantPrice(10940, function() return 0 end), nil, "a price of nothing is no price")
    -- a green's shard without a price counts nothing; a blue's shard must have one
    prices[10939] = 2700
    near(S.DisenchantWorth(2, 18, 4, priceOf), 0.75 * 2.5 * 400 + 0.2 * 1.5 * 2700)
    eq(S.DisenchantWorth(3, 23, 4, priceOf), nil)
    prices[10978] = 3000
    near(S.DisenchantWorth(3, 23, 4, priceOf), 3000)
    near(S.DisenchantWorth(2, 18, 4, priceOf), 0.75 * 2.5 * 400 + 0.2 * 1.5 * 2700 + 0.05 * 3000)
    -- a purple of 60 needs the Nexus Crystal's price, the shards' only adds
    eq(S.DisenchantWorth(4, 60, 4, function(id) return id == 14344 and 20000 or nil end), nil)
    near(S.DisenchantWorth(4, 60, 4, function(id) return id == S.NEXUS and 90000 or nil end), 0.8 * 90000)
end)

test("disenchanting: the item lists are built once and shared by every copy of the skin", function()
    Fake { addons = {} }
    GulliHUD = nil
    local a = loadSkin("Gulli-A")
    local b = loadSkin("Gulli-B")
    eq(rawget(GulliHUD, "deBlocked1"), nil, "nothing is built at load")
    eq(a.DisenchantBlocked(11288), true)
    local set = rawget(GulliHUD, "deBlocked1")
    assert(type(set) == "table", "the set lives in the shared state")
    eq(b.DisenchantBlocked(11288), true)
    eq(rawget(GulliHUD, "deBlocked1"), set, "the second copy reads the same set")
    local n = 0
    for _ in pairs(set) do n = n + 1 end
    eq(n, 2524)
    n = 0
    b.DisenchantNature(1)
    for _ in pairs(rawget(GulliHUD, "deNature1")) do n = n + 1 end
    eq(n, 212)
end)

test("a search finds every letter in any case: Cyrillic, accents, Polish", function()
    Fake({})
    local ns = Load()
    local fold = ns.Game.Fold
    eq(fold("ПОЧТА Ёлка ЯР"), "почта ёлка яр")
    eq(fold("ÉPÉE ÜBER ÑU 3×4"), "épée über ñu 3×4")
    eq(fold("ŁÓDŹ ĄĘĆŃŚŻ"), "łódź ąęćńśż")
    eq(fold(nil), "")
    local rows = { { key = "Mail", title = "Почта", category = "Items", on = true } }
    eq(#ns.Filter(rows, "All", "all", "ПОЧ"), 1)
    eq(#ns.Filter(rows, "All", "all", "поч"), 1)
    eq(#ns.TweakFilter({ { label = "Искать значок", group = "ui" } }, "all", "искать"), 1)
end)

test("an item the server refuses is asked for once, not again on every redraw", function()
    Fake({})
    local ns = Load()
    local asked, drawn = 0, 0
    C_Item = { GetItemNameByID = function() end, RequestLoadItemDataByID = function() asked = asked + 1 end }
    ns.Refresh = function() drawn = drawn + 1; ns.ItemName(77) end
    ns.Refresh()
    for _ = 1, 5 do
        if ns.itemWaiting[77] then ns.events:GetScript("OnEvent")(ns.events, "GET_ITEM_INFO_RECEIVED", 77, false) end
    end
    eq(asked, 1)
    eq(drawn, 2)
    C_Item = nil
end)

test("a broken saved table of the hub is mended at the start, field by field", function()
    Fake({ db = false })
    local ns = Load()
    local inf = math.huge
    local db = { protected = { [5] = true, x = true }, feed = { { t = "x", text = "a" }, 7, { key = "XP" }, { t = 5, text = "b" } },
                 errors = { { msg = "m", addon = "Gulli-XP", at = {}, count = "2" }, { msg = 1 } }, paused = 3, pins = "x",
                 minimap = 5, scale = "big", scaleV = {}, toastAt = 1, ready = { durMin = "x", bagsMin = inf, foodMin = 3, show = 1 },
                 unlock = 4, tweaks = { macros = 1, camera = { on = true } }, tweakCVars = { a = 1, b = {}, c = { owner = "z" } },
                 tweakMacros = { food = 2 }, sparkleSaved = 1, pendingImport = 1 }
    ns.MendDB(db)
    eq(db.protected[5], true); eq(db.protected.x, nil)
    eq(#db.feed, 2); eq(db.feed[1].t, nil); eq(db.feed[2].text, "b")
    eq(#db.errors, 1); eq(db.errors[1].at, nil); eq(db.errors[1].count, nil)
    for _, k in ipairs({ "paused", "pins", "minimap", "scale", "scaleV", "toastAt", "unlock", "sparkleSaved", "pendingImport" }) do
        eq(db[k], nil, k)
    end
    eq(db.ready.durMin, nil); eq(db.ready.bagsMin, nil); eq(db.ready.foodMin, 3); eq(db.ready.show, nil)
    eq(db.tweaks.macros, nil); eq(db.tweaks.camera.on, true)
    eq(db.tweakCVars.a, nil); eq(db.tweakCVars.b, nil); eq(db.tweakCVars.c.owner, "z")
    eq(db.tweakMacros.food, nil)
    GulliToolkitDB = db
    assert(#ns.Errors() == 1 and ns.ErrorsText():find("Gulli-XP", 1, true))
    ns.MendDB({})
end)

test("a tweak's saved option of another kind takes the default", function()
    Fake({})
    local ns = Load()
    ns.AddTweak({ key = "zz", group = "ui", defaults = { size = 5, on2 = true, list = false } })
    GulliToolkitDB = { tweaks = { zz = { size = "x", on2 = false, list = { 1 } } } }
    eq(ns.TweakGet("zz", "size"), 5)
    eq(ns.TweakGet("zz", "on2"), false)
    eq(type(ns.TweakGet("zz", "list")), "table", "a false default takes any value")
end)

test("an error of a module's own function reaches the error log, and the hub goes on", function()
    Fake({})
    local ns = Load()
    GulliToolkitDB = {}
    eq((ns.Try("XP", function() error("boom") end)), false)
    eq(ns.Errors()[1].addon, "Gulli-XP")
    assert(ns.Errors()[1].msg:find("boom", 1, true))
    local ok, a, b, c = ns.Try("XP", function(x, y) return x, nil, y end, 1, 3)
    eq(ok, true); eq(a, 1); eq(b, nil); eq(c, 3)
    eq(#ns.Errors(), 1)
    eq(ns.SummaryOf({ key = "Mail", info = { summary = function() local x; return x.y end } }), nil)
    eq(#ns.Errors(), 2)
    eq(ns.ErrorSource("Interface/AddOns/Gulli-Toolkit/Tweaks/Macros.lua:12: x"), "Gulli-Toolkit", "a file in a subfolder")
    eq(ns.ErrorSource("Interface/AddOns/Other/Tweaks/Macros.lua:12: x"), nil)
end)

test("only what was looted counts as the session's best loot, not what was rolled on", function()
    local ns, w = sessionWorld()
    w.quality = { ["3"] = 4, ["2"] = 3 }
    LOOT_ITEM_SELF, LOOT_ITEM_PUSHED_SELF = "You receive loot: %s.", "You receive item: %s."
    local function line(text, id)
        ns.SesEvent("CHAT_MSG_LOOT", text:format("|cff0070dd|Hitem:" .. id .. "::::|h[Item " .. id .. "]|h|r"), "Tester",
            nil, nil, nil, nil, nil, nil, nil, nil, nil, w.GUID)
    end
    line("You have selected Need for: %s", 3)
    line("You create: %s.", 3)
    eq(ns.ses.best, nil)
    line("You receive item: %s.", 2)
    eq(ns.ses.best.name, "Item 2")
    line("You receive loot: %s.", 3)
    eq(ns.ses.best.name, "Item 3")
    LOOT_ITEM_SELF, LOOT_ITEM_PUSHED_SELF = nil, nil
end)

test("group messages: the instance channel, our own echo, and a joiner within the minute", function()
    Fake({})
    local ns = Load()
    local S, G = ns.Skin, ns.Game
    local home, inst, raid = false, false, false
    LE_PARTY_CATEGORY_INSTANCE = 2
    IsInGroup = function(c) if c == 2 then return inst end return home or inst end
    IsInRaid = function() return raid end
    eq(G.GroupChannel(), nil)
    home = true; eq(G.GroupChannel(), "PARTY")
    raid = true; eq(G.GroupChannel(), "RAID")
    inst = true; eq(G.GroupChannel(), "INSTANCE_CHAT")

    -- the versions: nothing sent alone starts no minute, a change inside the minute is told after it
    home, inst, raid = false, false, false
    local sent, timers, now, oldTime, oldTimer = {}, {}, 1000, time, C_Timer
    time = function() return now end
    C_Timer = { After = function(s, fn) timers[#timers + 1] = { s, fn } end }
    C_ChatInfo = { SendAddonMessage = function(_, _, ch) sent[#sent + 1] = ch end }
    ns.SendVersions(); eq(#sent, 0)
    home = true
    ns.SendVersions(); eq(#sent, 1)
    now = 1010; ns.SendVersions(); ns.SendVersions()
    eq(#sent, 1); eq(#timers, 1); eq(timers[1][1], 50)
    now = 1060; timers[1][2](); eq(#sent, 2)
    time, C_Timer, C_ChatInfo, LE_PARTY_CATEGORY_INSTANCE, IsInGroup = oldTime, oldTimer, nil, nil, nil

    local oldName = UnitName
    UnitName = function(u) return u == "player" and "Bullet" or u == "party1" and "Ann" or nil end
    NameUtil = { GetUnmodifiedUnitFullName = function(u) return u == "player" and "Bullet Rainy" or u == "party1" and "Ann Stone" or nil end }
    UnitExists = function(u) return u == "party1" end
    raid = false
    eq(S.IsMe("Bullet Rainy-Realm"), true); eq(S.IsMe("Bullet"), true)
    eq(S.IsMe("Bullet Storm"), false, "a namesake"); eq(S.IsMe(nil), false)
    eq(S.InGroup("Ann Stone-Realm"), true); eq(S.InGroup("Ann"), true); eq(S.InGroup("Ann Smith"), false, "a namesake outside the group")
    NameUtil = nil
    eq(S.IsMe("Bullet Rainy"), true, "a client that does not tell the surname")
    UnitName, UnitExists, IsInRaid = oldName, nil, nil
end)

test("Restock's answer is checked: a broken one never spoils the Ready card", function()
    Fake({})
    local ns = Load()
    GulliRestock = { Missing = function() error("x") end, ReagentEconomy = function() error("y") end }
    local list = ns.Readiness()
    for _, c in ipairs(list) do assert(c.key ~= "RESTOCK") end
    eq(ns.ReagentEconomy(), false)
    GulliRestock = { Missing = function() return { { name = "Arrow", have = 1, want = 4 }, 5, { name = 3 } } end }
    local got
    for _, c in ipairs(ns.Readiness()) do if c.key == "RESTOCK" then got = c end end
    eq(got.value, "1/4")
    GulliRestock = nil
end)

test("names with a surname: the whole name, one character or two", function()
    Fake({})
    local G = Load().Game
    local oldName, oldConst = UnitName, Constants
    Constants = nil
    UnitName = function(u) if u == "player" then return "Bullet", "Rainy" end if u == "party1" then return "", nil end end
    eq(G.FullName("player"), "Bullet", "without the client's separator the second value may be a realm")
    Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
    eq(G.FullName("player"), "Bullet Rainy"); eq(G.FullName(), "Bullet Rainy")
    eq(G.FullName("party1"), nil); eq(G.FullName("party9"), nil)
    issecretvalue = function(v) return v == "Rainy" end
    eq(G.FullName("player"), "Bullet", "a hidden surname")
    issecretvalue = function(v) return v == "Bullet" end
    eq(G.FullName("player"), nil, "a hidden name")
    issecretvalue = nil
    UnitName = function() error("no unit") end
    eq(G.FullName("player"), nil)
    UnitName, Constants = oldName, oldConst
    eq(G.SameName("Bullet Rainy-Realm", "bullet rainy"), true)
    eq(G.SameName("Пуля Дождь", "ПУЛЯ"), true)
    eq(G.SameName("Bullet Rainy", "Bullet Storm"), false)
    eq(G.SameName("Bulletin", "Bullet"), false); eq(G.SameName(nil, "x"), false); eq(G.SameName("", ""), false)
    eq(G.Lower("ИНВ"), "инв")
end)

test("equip new bags: a bag that was moved or taken off is not a new one", function()
    local ns = tweakNs()
    local bags = { [0] = {}, [1] = {}, [2] = {}, [3] = {}, [4] = {} }
    local worn, loaded, put = { [31] = 150 }, false, 0
    local was = C_Container
    C_Container = {
        GetContainerNumSlots = function(b) return loaded and ((b == 0 and 16) or (worn[30 + b] and 6)) or 0 end,
        GetContainerItemID = function(b, s) return loaded and bags[b] and bags[b][s] end,
        ContainerIDToInventoryID = function(b) return 30 + b end,
        PickupContainerItem = function() end,
    }
    GetInventoryItemID = function(_, inv) return worn[inv] end
    C_Item.GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, 1, 0 end
    PutItemInBag = function() put = put + 1 end
    bags[0][1] = 101
    ns.SetTweak("autoBags", true)
    eq(ns.EquipNewBags(), 0, "the bags are not loaded yet")
    loaded = true
    eq(ns.EquipNewBags(), 0, "what they hold once loaded is not new")
    bags[0][1], bags[0][5] = nil, 101
    eq(ns.EquipNewBags(), 0, "sorting moved it")
    worn[31], bags[0][2] = nil, 150
    eq(ns.EquipNewBags(), 0, "the player took it off: it stays off")
    bags[0][3] = 101
    eq(ns.EquipNewBags(), 1, "a second one of a kind is new")
    eq(put, 1)
    C_Container, GetInventoryItemID, PutItemInBag = was, nil, nil
end)

test("reward value: a stack is worth the whole stack", function()
    local ns = tweakNs()
    local price = { a = 40, b = 100 }
    GetNumQuestChoices = function() return 2 end
    GetQuestItemLink = function(_, i) return i == 1 and "a" or "b" end
    GetQuestItemInfo = function(_, i) return "x", 1, i == 1 and 5 or 1 end
    local was = C_Item.GetItemInfo
    C_Item.GetItemInfo = function(l) return l, l, 1, 1, 1, "", "", 1, "", 1, price[l] end
    eq(ns.MarkReward(), 1, "five at 40 beat one at 100")
    C_Item.GetItemInfo = was
    GetNumQuestChoices, GetQuestItemLink, GetQuestItemInfo = nil, nil, nil
end)

test("guild message of the day: the retail call at login, a secret text never compared", function()
    local ns = tweakNs()
    local shown = {}
    ns.Skin.Toast = function(o) shown[#shown + 1] = o.text end
    IsInGuild = function() return true end
    C_GuildInfo = { GetMOTD = function() return "Raid at 8" end }
    ns.SetTweak("guildMotd", true)
    eq(shown[1], "Raid at 8")
    local secret = setmetatable({}, { __eq = function() error("compared") end })
    issecretvalue = function(v) return rawequal(v, secret) end
    ns.GuildMotdEvent(nil, "GUILD_MOTD", secret)
    eq(#shown, 1)
    issecretvalue, IsInGuild, C_GuildInfo = nil, nil, nil
end)

test("right-click guild invite: the whole name with its surname, and only the player is the player", function()
    local ns = tweakNs()
    local was = UnitName
    Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
    UnitIsPlayer = function() return true end
    UnitName = function(u) if u == "player" then return "Bullet", "Rainy" end return "Bullet", "Storm" end
    eq(ns.InviteName({ unit = "target", name = "Bullet" }), "Bullet Storm", "another Bullet is not me")
    eq(ns.InviteName({ unit = "player", name = "Bullet" }), nil)
    UnitPopupSharedUtil = { GetFullPlayerName = function(c) return c.name .. " " .. c.surname end }
    eq(ns.InviteName({ name = "Anna", surname = "Gray" }), "Anna Gray", "from the chat")
    UnitName, Constants, UnitIsPlayer, UnitPopupSharedUtil = was, nil, nil, nil
end)

test("a broken save of a tweak's game settings or macros never stops it", function()
    local ns = tweakNs()
    GulliToolkitDB.tweakCVars = { someSetting = 5, other = "x" }
    ns.TweakCVarsCleanup()
    eq(next(GulliToolkitDB.tweakCVars), nil, "the broken entries are gone")
    GulliToolkitDB.tweakCVars.nameplateShowAll = 7
    ns.TweakCVarsRestore("quiet")
    ns.TweakCVarRestore("nameplateShowAll")
    eq(GulliToolkitDB.tweakCVars.nameplateShowAll, nil)
end)

test("plate marks: a star after a quest mark is not cut like the atlas", function()
    local ns = tweakNs()
    local coords, atlas, tex
    local icon = { SetVertexColor = function() end, SetTexture = function(_, t) tex, atlas = t, nil end,
        SetTexCoord = function(_, a, b, c, d) coords = table.concat({ a, b, c, d }, ",") end,
        SetAtlas = function(_, a) atlas, coords = a, "cut" end }
    ns.PaintPlateIcon(icon, "quest")
    eq(atlas, nil, "a client without the atlas gets the picture"); eq(coords, "0,1,0,1")
    C_Texture = { GetAtlasInfo = function() return {} end }
    ns.PaintPlateIcon(icon, "quest")
    assert(atlas, "the atlas stays")
    ns.PaintPlateIcon(icon, "rare")
    eq(atlas, nil); eq(coords, "0,1,0,1", "the star whole")
    C_Texture = nil
end)

test("appearance marks follow the bag window's own updates", function()
    local ns = tweakNs()
    local was, hooks = hooksecurefunc, {}
    hooksecurefunc = function(a, b, c) if type(a) == "table" then hooks[b] = a else hooks[a] = b end end
    ContainerFrameCombinedBags = { UpdateItems = function() end }
    local wipeWas = wipe
    wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
    ns.SetTweak("appearances", true)
    eq(hooks.UpdateItems, ContainerFrameCombinedBags)
    ns.SetTweak("appearances", false)
    hooksecurefunc, ContainerFrameCombinedBags, wipe = was, nil, wipeWas
end)

io.write(string.format("%d/%d passed\n", count - failed, count))
os.exit(failed == 0 and 0 or 1)
