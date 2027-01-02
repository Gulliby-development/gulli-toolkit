-- Run from the repository root: lua5.1 tests/dungeonprep/test.lua
local W = dofile("tests/dungeonprep/wow.lua")
local test, eq = W.test, W.eq

local function ids(list)
    local t = {}
    for _, q in ipairs(list) do t[#t + 1] = q.id end
    table.sort(t)
    return table.concat(t, ",")
end

test("the data lists the dungeons in level order, each with its quests", function()
    Fake({})
    local ns = Load()
    local d = ns.Dungeons(20)
    eq(d[1].key, "RFC")
    eq(#d, 35, "19 classic dungeons (Blackrock Spire, Dire Maul and Stratholme by wing), 9 Forever ones and 3 raids")
    for _, x in ipairs(d) do assert(ns.Data.byDungeon[x.key], "no quests for " .. x.key) end
    for i = 2, #d do assert(d[i].min >= d[i - 1].min, "level order") end
    -- Quests filed under a dungeon's second zone id (Uldaman 1517, Razorfen Kraul 1717).
    local function has(key, id)
        for _, x in ipairs(ns.Data.byDungeon[key]) do if x == id then return true end end
    end
    for _, id in ipairs({ 2342, 709, 2418, 2279, 17 }) do assert(has("ULDA", id), "Uldaman quest " .. id) end
    assert(has("RFK", 1221), "Razorfen Kraul quest 1221")
end)

test("the suggestion is the highest dungeon that fits the level", function()
    Fake({})
    local ns = Load()
    eq(ns.Suggest(20).key, "DM")
    eq(ns.Suggest(60).key, "SHAPERS")
    eq(ns.Suggest(5).key, "RFC", "too low for any: the first one")
end)

test("Deadmines for a level 18 human: in the log, can take, needs an earlier quest, too low", function()
    Fake({ active = { [168] = true }, done = {} })
    local ns = Load()
    local q = ns.Quests("DM", 18)
    eq(ids(q.log), "168")
    eq(ids(q.take), "65,167,373,2040,92744",
       "the Westfall chains (one card each), Oh Brother, The Unsent Letter and Underground Assault")
    local later, take = {}, {}
    for _, x in ipairs(q.later) do later[x.id] = x.why end
    for _, x in ipairs(q.take) do take[x.id] = x end
    eq(later[214], "WHY_EARLIER", "Red Silk Bandanas needs Westfall Stew first")
    eq(take[65].head.id, 166, "the Defias chain is one card, named by its last step")
    eq(take[65].head.name, "The Defias Brotherhood")
    eq(take[92744].head.id, 92819, "two quests that lead to one end share its card")
    eq(later[166], nil, "a later step is no card of its own")
    eq(later[1654], nil, "a paladin quest is not for a warrior")
end)

test("done quests are counted; an earlier quest in the log is enough for one-of chains", function()
    Fake({ done = { [167] = true, [155] = true } })
    local ns = Load()
    local q = ns.Quests("DM", 14)
    eq(q.done, 1, "a chain counts once, when its last step is done")
    eq(ids(q.finished), "167", "the done quests are listed for the Done filter")
    local c = ns.Counts("DM", 14)
    eq(c.done, 1)
    eq(c.log + c.take + c.later, #q.log + #q.take + #q.later, "counts match the lists")
    local take, later = {}, {}
    for _, x in ipairs(q.take) do take[x.id] = true end
    for _, x in ipairs(q.later) do later[x.id] = x.why end
    assert(take[214], "Red Silk Bandanas once Westfall Stew is done")
    eq(later[2040], "WHY_LEVEL", "Underground Assault needs level 15")
end)

test("where: who starts it and the zone in the game's language", function()
    Fake({ areas = { [1519] = "Штормград" } })
    local ns = Load()
    local q = ns.Quests("DM", 20)
    for _, x in ipairs(q.take) do
        if x.id == 2040 then eq(ns.Where(x), "Shoni the Shilent, Штормград") end
    end
end)

test("Gnomeregan for a Horde tauren: no Alliance quests, no repeatable or machine turn-ins", function()
    Fake({ raceID = 6, faction = "Horde" })
    local ns = Load()
    local q = ns.Quests("GNOMER", 33)
    local seen = {}
    for _, list in ipairs({ q.take, q.later, q.log }) do
        for _, x in ipairs(list) do seen[x.id] = true end
    end
    assert(seen[2841], "Rig Wars is a Horde quest")
    assert(not seen[2922] and not seen[2929], "Alliance quests are left out")
    for id, x in pairs(ns.Data.quest) do
        assert(x[1] ~= "More Sparklematic Action" and x[1] ~= "The Sparklematic 5200!", "machine quest " .. id)
    end
end)

test("a quest for every Horde race of the data is open to a race WoW Forever added", function()
    Fake({ level = 15, raceID = 10, faction = "Horde", className = "HUNTER" })
    local ns = Load()
    local q = ns.Quests("RFC", 15)
    assert(#q.take + #q.later + #q.log > 0, "Ragefire Chasm has quests for a blood elf hunter")
    ns.Data.byDungeon.TEST = { 1 }
    ns.Data.quest[1] = { "Orcs only", 20, 15, 2, 0, "Someone", 1637, {}, {}, {}, "H", 50, 50 }
    eq(#ns.Quests("TEST", 20).take, 0, "a quest for one race stays that race's")
end)

test("a quest for one faction only is left out for the other, even with an open race mask", function()
    Fake({ raceID = 1, faction = "Alliance" })
    local ns = Load()
    ns.Data.byDungeon.TEST = { 1 }
    ns.Data.quest[1] = { "Horde only", 20, 15, 0, 0, "Someone", 1637, {}, {}, {}, "H", 50, 50 }
    eq(#ns.Quests("TEST", 20).take, 0)
    ns.Data.quest[1][11] = ""
    eq(#ns.Quests("TEST", 20).take, 1)
end)

test("quest and dungeon colours follow the game's difficulty steps", function()
    Fake({})
    local ns = Load()
    eq(ns.GrayLevel(30), 22)
    eq(ns.Difficulty(35, 30), "IMPOSSIBLE")
    eq(ns.Difficulty(33, 30), "VERYDIFFICULT")
    eq(ns.Difficulty(28, 30), "DIFFICULT")
    eq(ns.Difficulty(23, 30), "STANDARD")
    eq(ns.Difficulty(22, 30), "TRIVIAL")
    local d = { min = 29, max = 38 }
    eq(ns.DungeonDifficulty(d, 25), "IMPOSSIBLE")
    eq(ns.DungeonDifficulty(d, 28), "VERYDIFFICULT")
    eq(ns.DungeonDifficulty(d, 30), "DIFFICULT")
    eq(ns.DungeonDifficulty(d, 36), "STANDARD")
    eq(ns.DungeonDifficulty(d, 40), "TRIVIAL")
    for _, x in ipairs(ns.Dungeons(30)) do assert(ns.ICONS[x.key], "an icon for " .. x.key) end
end)

local MAPS = { [1414] = { "Kalimdor", 2 }, [1415] = { "Eastern Kingdoms", 2 },
               [1454] = { "Orgrimmar", 3, 1414 }, [1413] = { "The Barrens", 3, 1414 },
               [1434] = { "Stranglethorn Vale", 3, 1415 } }
local AREAS = { [1637] = "Orgrimmar", [17] = "The Barrens", [33] = "Stranglethorn Vale" }

test("where the player is: zone, place on its map, continent", function()
    Fake({ map = { best = 1454, maps = MAPS, pos = { 0.5, 0.25 } } })
    local ns = Load()
    local h = ns.Here()
    eq(h.zone, "Orgrimmar"); eq(h.x, 50); eq(h.y, 25); eq(h.kalimdor, true)
    Fake({})
    eq(Load().Here().zone, nil, "no map: nothing known")
end)

test("the way: your zone nearest first, then the same continent, the other one, inside last", function()
    Fake({ areas = AREAS })
    local ns = Load()
    local function q(id, who, area, x, y) return { id = id, who = who, area = area, x = x, y = y } end
    local take = { q(1, "Scooty", 33, 27, 77), q(2, "Nogg", 1637, 76, 25), q(3, "Sovik", 1637, 75, 25),
                   q(4, "Far", 1637, 10, 10), q(5, "Barrens guy", 17, 50, 50), q(6, "Ring", 0, 0, 0) }
    local stops = ns.Route(take, { zone = "Orgrimmar", x = 12, y = 12, kalimdor = true })
    local names = {}
    for _, s in ipairs(stops) do names[#names + 1] = s.inside and "inside" or s.who end
    eq(table.concat(names, ","), "Far,Sovik,Nogg,Barrens guy,Scooty,inside")
    eq(stops[1].here, true); eq(stops[4].here, false)
    local two = 0
    for _, s in ipairs(ns.Route({ q(1, "Nogg", 1637, 76, 25), q(2, "Nogg", 1637, 76, 25) }, {})) do
        two = two + #s.quests
    end
    eq(two, 2, "one stop for two quests from the same NPC")
end)

test("a click on a stop sets a map pin in its zone", function()
    local W = Fake({ areas = AREAS, map = { maps = MAPS } })
    local ns = Load()
    local stop = ns.Route({ { id = 1, who = "Nogg", area = 1637, x = 76, y = 25 } }, {})[1]
    eq(ns.SetPin(stop), true)
    eq(W.pins[1].map, 1454); eq(W.pins[1].x, 0.76)
    eq(ns.SetPin({ inside = true, quests = {} }), false)
end)

test("Show on map of a quest's page pins and opens the world map", function()
    local W = Fake({ areas = AREAS, map = { maps = MAPS }, level = 33, raceID = 2, faction = "Horde" })
    local opened
    C_Map.OpenWorldMap = function(id) opened = id end
    local ns = Load()
    ns.home, ns.selected = false, "GNOMER"
    ns.Toggle(); ns.ShowTab(3); ns.OpenQuest(2841)
    local d = ns.DetailFrame()
    d.startMap:GetScript("OnClick")(d.startMap)
    eq(#W.pins, 1, "Nogg is pinned")
    eq(opened, 1454, "and the map opens on Orgrimmar")
    opened = nil
    d.turninMap:GetScript("OnClick")(d.turninMap)
    eq(opened, 1454, "the turn-in too")
    OpenWorldMap = nil
end)

test("the map opened from the window is not hidden by it: the window lies under the map", function()
    Fake({ areas = AREAS, map = { maps = MAPS }, level = 33, raceID = 2, faction = "Horde" })
    C_Map.OpenWorldMap = function() end
    WorldMapFrame = CreateFrame("Frame")
    local ns = Load()
    ns.home, ns.selected = false, "GNOMER"
    ns.Toggle(); ns.ShowTab(3); ns.OpenQuest(2841)
    local w, strata = ns.Window(), "DIALOG"
    rawset(w, "GetFrameStrata", function() return strata end)
    rawset(w, "SetFrameStrata", function(_, s) strata = s end)
    rawset(w, "GetParent", function() return UIParent end)
    local d = ns.DetailFrame()
    d.startMap:GetScript("OnClick")(d.startMap)
    eq(strata, "LOW", "under the map while it shows")
    WorldMapFrame:GetScript("OnHide")(WorldMapFrame)
    eq(strata, "DIALOG", "and back up when the map closes")
    OpenWorldMap, WorldMapFrame = nil, nil
end)

test("the tracker's map button pins and opens the world map on the pin's zone", function()
    local W = Fake({ areas = AREAS, map = { maps = MAPS } })
    local opened
    C_Map.OpenWorldMap = function(id) opened = id end
    local tainted
    OpenWorldMap = function(id) tainted = id end -- the addon's own call taints the map's pins
    local ns = Load()
    eq(ns.PinAt("Nogg", 1637, 76, 25), true)
    eq(opened, nil, "a pin alone leaves the map closed")
    eq(ns.PinAt("Nogg", 1637, 76, 25, true), true)
    eq(opened, 1454, "the map opens on Orgrimmar")
    opened, W.combat = nil, true
    ns.PinAt("Nogg", 1637, 76, 25, true)
    eq(opened, nil, "never in combat")
    eq(tainted, nil, "the game opens the map from its own event")
    W.combat, C_Map.OpenWorldMap = false, nil
    ns.PinAt("Nogg", 1637, 76, 25, true)
    eq(tainted, 1454, "a client without C_Map.OpenWorldMap still opens it")
    OpenWorldMap = nil
end)

test("big dungeons: one refresh for a burst of item answers, bosses only on their page", function()
    local W = Fake({ level = 50, areas = AREAS, map = { best = 1454, maps = MAPS, pos = { 0.5, 0.5 } } })
    local ns = Load()
    SlashCmdList.GULLIDUNGEONPREP("brd")
    local refreshes, bosses = 0, 0
    local refresh, getBosses = ns.Refresh, ns.Bosses
    ns.Refresh = function() refreshes = refreshes + 1; return refresh() end
    ns.Bosses = function(k) bosses = bosses + 1; return getBosses(k) end
    W.timers = {}
    for _ = 1, 200 do W.Fire("GET_ITEM_INFO_RECEIVED", 1, true) end
    eq(refreshes, 0, "no refresh per item")
    eq(#W.timers, 1, "one waiting refresh")
    W.RunTimers()
    eq(refreshes, 1)
    ns.ShowTab(3); bosses = 0; refresh()
    eq(bosses, 0, "the quest page builds no boss loot")
    ns.ShowTab(1); bosses = 0; refresh()
    eq(bosses, 1)
end)

test("rewards: which fit the class and which beat what is worn", function()
    Fake({ level = 22, items = {
        [2041] = { "Tunic of Westfall", 2, 26, "INV_CHEST_MAIL", 4, 2 },   -- leather tunic
        [2042] = { "Staff of Westfall", 2, 26, "INV_2HWEAPON", 2, 10 },
        [6087] = { "Chausses of Westfall", 2, 26, "INVTYPE_LEGS", 4, 3 },  -- mail legs
        [9001] = { "Worn Legs", 1, 30, "INVTYPE_LEGS", 4, 3 },
    }, worn = { [7] = 9001 } })
    local ns = Load()
    local r = ns.Rewards({ reward = { 2041, 2042, 6087 } })
    eq(r[1].fits, false, "a warrior below 40 wears mail, not leather")
    eq(r[2].fits, true, "warriors can learn staves")
    eq(r[3].fits, true); eq(r[3].better, false, "worn legs have a higher item level")
    eq(r[2].better, false, "an item level alone is no upgrade: without My BiS List nothing is better")
    -- only an upgrade of My BiS List's main list is "better than yours" (owner, 2026-12-04)
    GulliMyBisList = { api = 1, Wants = function() return { { item = 2042, slot = "MAINHAND", rank = 1 },
        { item = 6087, slot = "LEGS", rank = 3, worse = true } } end }
    ns.BisStale()
    r = ns.Rewards({ reward = { 2041, 2042, 6087 } })
    eq(r[2].better, true, "on the BiS list and better than worn")
    eq(r[3].better, false, "on the list, but what is worn is better")
    GulliMyBisList.Wants = function() error("boom") end
    ns.BisStale()
    eq(ns.Rewards({ reward = { 2042 } })[1].better, false, "a broken list marks nothing")
    GulliMyBisList = nil
    ns.BisStale()
    eq(ns.Fits(4, 4, "INVTYPE_CHEST", "WARRIOR", 40), true, "plate from 40")
    eq(ns.Fits(4, 1, "INVTYPE_CLOAK", "WARRIOR", 20), true, "a cloak fits everyone")
    eq(ns.Fits(2, 19, "INVTYPE_RANGEDRIGHT", "WARRIOR", 20), false, "no wands for warriors")
    eq(ns.Fits(4, 6, "INVTYPE_SHIELD", "PRIEST", 20), false)
    -- WoW Forever's weapon skills (the client's SkillLineAbility): rogues learn one-handed axes,
    -- druids polearms; a two-handed axe stays no rogue's.
    eq(ns.Fits(2, 0, "INVTYPE_WEAPON", "ROGUE", 60), true, "a rogue's one-handed axe")
    eq(ns.Fits(2, 1, "INVTYPE_2HWEAPON", "ROGUE", 60), false, "no two-handed axe for a rogue")
    eq(ns.Fits(2, 6, "INVTYPE_2HWEAPON", "DRUID", 60), true, "a druid's polearm")
    eq(ns.Fits(2, 0, "INVTYPE_WEAPON", "DRUID", 60), false, "no axe for a druid")
    -- A relic is for its own class only.
    eq(ns.Fits(4, 7, "INVTYPE_RELIC", "PALADIN", 60), true, "a paladin's libram")
    eq(ns.Fits(4, 8, "INVTYPE_RELIC", "DRUID", 60), true, "a druid's idol")
    eq(ns.Fits(4, 9, "INVTYPE_RELIC", "SHAMAN", 60), true, "a shaman's totem")
    eq(ns.Fits(4, 7, "INVTYPE_RELIC", "SHAMAN", 60), false, "no libram for a shaman")
    local unknown = ns.Rewards({ reward = { 5 } })[1]
    eq(unknown.name, nil); eq(unknown.fits, nil, "not judged before the game has the item")
end)

test("quests carry who takes them back, their chain step, mobs and the missing earlier quest", function()
    Fake({ areas = { [40] = "Westfall" } })
    local ns = Load()
    local q = ns.Quests("DM", 22)
    local later = {}
    for _, x in ipairs(q.later) do later[x.id] = x end
    local stew = later[214]
    assert(stew and stew.need, "Red Silk Bandanas names what is missing")
    eq(stew.need.id, 155)
    eq(ns.NeedText(stew.need), "Needs The Defias Brotherhood (The Defias Traitor, Westfall)")
    local vc = ns.Quest(166, 22)
    eq(vc.turnin.who, "Gryan Stoutmantle")
    assert(vc.steps > 1 and vc.step == vc.steps, "the last step of the Defias chain")
    eq(vc.targets[1], "Edwin VanCleef")
    eq(ns.NeedText(nil), "Needs an earlier quest")
end)

test("the way ends at the dungeon entrance, before the quests inside", function()
    Fake({ areas = { [40] = "Westfall", [1519] = "Stormwind City" } })
    local ns = Load()
    local dm
    for _, d in ipairs(ns.Dungeons(20)) do if d.key == "DM" then dm = d end end
    eq(dm.entrance.area, 40)
    local stops = ns.Route({ { id = 1, who = "Nogg", area = 1519, x = 50, y = 50 }, { id = 2, who = "", area = 0, x = 0, y = 0 } },
                           {}, dm)
    eq(#stops, 3)
    eq(stops[2].entrance, true); eq(stops[2].zone, "Westfall"); eq(stops[2].x, 42.5)
    eq(stops[3].inside, true)
    for _, d in ipairs(ns.Dungeons(20)) do assert(d.entrance and d.entrance.area > 0, "an entrance for " .. d.key) end
end)

test("hidden quests and the search", function()
    Fake({ active = { [168] = true } })
    local ns = Load()
    ns.SetHidden(2040, true)
    local q = ns.Quests("DM", 18)
    eq(#q.hidden, 1); eq(q.hidden[1].id, 2040)
    for _, x in ipairs(q.take) do assert(x.id ~= 2040, "hidden is not in take") end
    ns.SetHidden(2040, false)
    eq(#ns.Quests("DM", 18).hidden, 0)
    local found = ns.Quests("DM", 18, "oh brother")
    eq(#found.take, 1); eq(found.take[1].id, 167)
    local vc = ns.Quests("DM", 18, "VanCleef")
    eq(#vc.take, 1, "a chain is found by the mob its last step needs")
    eq(vc.take[1].head.id, 166)
end)

test("the dungeon key in the header follows its switch", function()
    Fake({ counts = { [7146] = 1 }, items = { [7146] = { "The Scarlet Key", 1, 1, "", 13, 0 } } })
    local ns = Load()
    local k = ns.KeyState("SM")[1]
    eq(k.have, true); eq(k.name, "The Scarlet Key")
    eq(#ns.KeyState("DM"), 0, "the Deadmines need no key")
    Fake({})
    ns = Load()
    eq(ns.KeyState("SM")[1].have, false)
end)

test("leaving a dungeon: finished quests and where to hand them in, unless switched off", function()
    local W = Fake({ active = { [168] = true, [167] = true }, complete = { [168] = true }, instance = "party",
                     areas = { [1519] = "Stormwind City" }, map = { maps = { [1415] = { "Eastern Kingdoms", 2 },
                     [1453] = { "Stormwind City", 3, 1415 } } } })
    local ns = Load()
    local notes = {}
    GulliToolkit = { Notify = function(_, text) notes[#notes + 1] = text end }
    W.Fire("PLAYER_ENTERING_WORLD")
    W.instance = "none"
    W.Fire("ZONE_CHANGED_NEW_AREA")
    eq(#W.printed, 1, "the hand-in line; the pin itself says nothing in chat")
    assert(W.printed[1]:find("Collecting Memories: Wilder Thistlenettle, Stormwind City", 1, true), W.printed[1])
    eq(notes[1], "1 dungeon quests to hand in")
    eq(W.pins[1].map, 1453)
    W.printed = {}
    ns.Set("remind", false)
    W.instance = "party"; W.Fire("ZONE_CHANGED_NEW_AREA")
    W.instance = "none"; W.Fire("ZONE_CHANGED_NEW_AREA")
    eq(#W.printed, 0, "the switch stops the reminder")
    GulliToolkit = nil
end)

test("group: who else has the quest, share it, the TomTom arrow", function()
    local W = Fake({ active = { [168] = true }, party = { { name = "Bob", quests = { [168] = true } }, { name = "Ann", quests = {} } },
                     tomtom = true, areas = AREAS, map = { maps = MAPS } })
    local ns = Load()
    eq(table.concat(ns.GroupOn(168), ","), "Bob")
    eq(ns.Share(168), true); eq(W.shared[1], 168)
    local xp, money = ns.LogReward(168)
    eq(xp, 1450); eq(money, 2500)
    ns.SetPin({ who = "Nogg", zone = "Orgrimmar", x = 76, y = 25 })
    eq(W.tomtom[1], 1454); eq(W.tomtom[4], "Nogg")
    W.tomtom = nil
    ns.Set("tomtom", false)
    ns.SetPin({ who = "Nogg", zone = "Orgrimmar", x = 76, y = 25 })
    eq(W.tomtom, nil, "the switch stops the arrow")
    -- one waypoint of ours at a time, none once the guide stops
    ns.Set("tomtom", true)
    local live, n = {}, 0
    TomTom = { AddWaypoint = function() n = n + 1; live[n] = true; return n end,
               RemoveWaypoint = function(_, uid) live[uid] = nil end }
    local function count() local c = 0; for _ in pairs(live) do c = c + 1 end; return c end
    ns.SetPin({ who = "Nogg", zone = "Orgrimmar", x = 76, y = 25 })
    ns.SetPin({ who = "Nogg", zone = "Orgrimmar", x = 70, y = 20 })
    eq(count(), 1, "the waypoint before is gone")
    ns.StopGuide()
    eq(count(), 0)
    TomTom = nil
end)

test("the guide takes only its own map pin away when it stops", function()
    local W = Fake({ areas = AREAS, map = { maps = MAPS } })
    local ns = Load()
    local nogg = { who = "Nogg", zone = "Orgrimmar", x = 76, y = 25 }
    ns.SetPin(nogg)
    ns.StopGuide()
    eq(W.way, nil, "its own pin goes")
    ns.SetPin(nogg)
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(1454, 0.1, 0.2))
    ns.StopGuide()
    eq(W.way.x, 0.1, "one the player set since stays")
    ns.SetPin(nogg, true)
    ns.StopGuide()
    eq(W.way.x, 0.76, "and so does one the player clicked for")
end)

test("after a /reload inside, leaving the dungeon still reminds", function()
    local W = Fake({ active = { [168] = true }, complete = { [168] = true }, instance = "party",
                     areas = { [1519] = "Stormwind City" }, map = { maps = MAPS } })
    Load()
    W.Fire("PLAYER_ENTERING_WORLD", false, true)
    eq(#W.printed, 0)
    W.instance = "none"
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    eq(#W.printed, 1, "the hand-in line")
end)

test("a zone list the game gave empty is asked for again", function()
    local W = Fake({ areas = AREAS, map = { maps = MAPS } })
    local ns = Load()
    local get = C_Map.GetMapChildrenInfo
    C_Map.GetMapChildrenInfo = function() return {} end
    local nogg = { who = "Nogg", zone = "Orgrimmar", x = 76, y = 25 }
    eq(ns.SetPin(nogg), false)
    C_Map.GetMapChildrenInfo = get
    eq(ns.SetPin(nogg), true)
end)

test("hub: a summary line, reset and the switches", function()
    local reg
    Fake({ level = 18, active = { [168] = true } })
    GulliToolkit = { Register = function(t) reg = t end }
    local ns = Load()
    local line = reg.summary()
    eq(line, "The Deadmines: 1 in log, 5 to pick up")
    local _, _, stat = reg.summary()
    eq(stat.value, 5, "the hub's tile: the quests to take as its number")
    eq(stat.tone, "warn")
    eq(#reg.options, 5)
    for _, o in ipairs(reg.options) do assert(o.tip and o.icon and o.label, "option fields") end
    reg.options[1].set(false)
    eq(ns.Get("remind"), false)
    reg.reset()
    eq(ns.Get("remind"), true)
    GulliToolkit = nil
end)

test("the window and /gdp <dungeon>", function()
    Fake({ level = 30, areas = AREAS, map = { best = 1454, maps = MAPS, pos = { 0.5, 0.5 } } })
    local ns = Load()
    SlashCmdList.GULLIDUNGEONPREP("sm")
    eq(ns.selected, "SM")
    ns.Refresh()
    SlashCmdList.GULLIDUNGEONPREP("gnomer")
    ns.Refresh()
    ns.ShowTab(2)
    ns.ShowTab(1)
end)

test("the Forever dungeons: their quests, names without a client area, entrances", function()
    Fake({ raceID = 2, faction = "Horde", level = 42 })
    local ns = Load()
    local byKey = {}
    for _, d in ipairs(ns.Dungeons(42)) do byKey[d.key] = d end
    for _, key in ipairs({ "THANES", "LORDAERON", "EXCAVATION", "DALARAN", "DROWNED", "KROLDOK", "ALCAZ",
                           "BLACKMAW", "SHAPERS" }) do
        local d = byKey[key]
        assert(d, "listed: " .. key)
        assert(#ns.Data.byDungeon[key] > 0, "quests for " .. key)
        assert(d.entrance and d.entrance.area > 0, "an entrance for " .. key)
        assert(ns.ICONS[key], "an icon for " .. key)
    end
    eq(ns.DungeonName(byKey.ALCAZ), "Alcaz Prison", "no client area: the DG_ text")
    -- By key too (the Chains tab's tooltip names the dungeon so), and never an error.
    eq(ns.DungeonName("ALCAZ"), "Alcaz Prison")
    eq(ns.DungeonName("NOPE"), "")
    eq(ns.DungeonName({}), "")
    local q = ns.Quests("KROLDOK", 42)
    local seen = {}
    for _, list in ipairs({ q.take, q.later, q.log }) do for _, x in ipairs(list) do seen[x.id] = true end end
    assert(seen[94968] and seen[94972] and seen[94975], "the Horde quests: Eye of Mugg, Tome of Twilight, Token of Vengeance")
    assert(not seen[94982], "the Alliance Eye of Mugg is left out")
end)

test("a quest's page: chain with the missing step, objectives from the log, track, pins", function()
    local W = Fake({ raceID = 2, faction = "Horde", level = 38, done = { [629] = true, [95748] = true },
                     areas = AREAS, map = { maps = MAPS },
                     objectives = { [95775] = { { text = "Tablet rubbing: 0/1", finished = false } } } })
    local ns = Load()
    local q = ns.Quest(95775, 38)
    eq(q.state, "later")
    local names, missing = {}, nil
    for _, st in ipairs(q.chain) do
        names[#names + 1] = st.id
        if st.missing then missing = st.id end
    end
    eq(names[#names - 1], 95775, "the quest itself in its chain")
    eq(missing, 95770, "Locating the Lost City is the step still missing")
    eq(q.objectives[1].text:sub(1, 12), "Use the hide", "the data's objective before it is taken")
    W.active[95775] = true
    W.done[95770] = true
    q = ns.Quest(95775, 38)
    eq(q.state, "log")
    eq(q.objectives[1].text, "Tablet rubbing: 0/1", "the game's own objective while in the log")
    eq(ns.Track(95775), true); eq(ns.Tracked(95775), true)
    eq(ns.Track(95775), false, "a second click stops tracking")
    eq(ns.PinAt(q.who, q.area, q.x, q.y), true, "Kin'weelay in Stranglethorn Vale")
    eq(ns.PinAt("Inside", 0, 0, 0), false, "no pin inside a dungeon")
    ns.selected = "DROWNED"
    ns.Toggle()
    ns.OpenQuest(95775)
    ns.OpenQuest(nil)
end)

test("every language has every key, with the same placeholders", function()
    Fake({})
    W.CheckLocales(Load())
end)

-- A small journal: the Deadmines with two bosses and a rare.
local function journal(ns)
    ns.Data.boss = { DM = {
        { 639, "Edwin VanCleef", "", 21, 21, 2029, 0, { 5200 }, { { 5193, 3, 18.2 }, { 5191, 3, 9.5 }, { 2874, 1, 100 } } },
        { 644, "Rhahk'Zor", "The Foreman", 19, 19, 1234, 0, {}, { { 872, 3, 25 } } },
        { 596, "Brainwashed Noble", "", 18, 18, 0, 1, {}, { { 3902, 3, 40 } } },
    } }
end
strsplit = function(sep, s)
    local out = {}
    for part in (s .. sep):gmatch("(.-)" .. sep:gsub("%-", "%%-")) do out[#out + 1] = part end
    return unpack(out)
end

test("bosses in order with the rare last, loot best first", function()
    Fake({ items = { [5193] = { "Cape of the Brotherhood", 3, 24, "INVTYPE_CLOAK", 4, 1 } } })
    local ns = Load()
    journal(ns)
    local b = ns.Bosses("DM")
    eq(#b, 3)
    eq(b[1].name, "Edwin VanCleef"); eq(b[1].n, 1); eq(b[1].of, 2, "boss 1 of 2, the rare apart")
    eq(b[3].rare, true, "the rare comes last")
    eq(b[1].loot[1].item, 5193, "blue before white, the best chance first")
    eq(b[1].loot[1].name, "Cape of the Brotherhood")
    eq(b[1].loot[1].fits, true, "a cloak fits everyone")
    eq(ns.Runs, nil, "no runs to count: the chance says it")
    eq(#ns.Bosses("RFC"), 0, "no data yet")
    eq(ns.NpcOf("Creature-0-1-2-3-639-0000AB"), 639)
    eq(ns.NpcOf("Player-1-0ABC"), nil)
end)

test("boss pictures come from the Encounter Journal by display id, then by name", function()
    Fake({})
    local ns = Load()
    journal(ns)
    EJ_GetEncounterInfoByIndex = function(i, instance)
        if instance ~= 63 or i > 2 then return nil end
        return "Boss " .. i, "", 100 + i
    end
    EJ_GetCreatureInfo = function(j, encounter)
        if j > 1 then return nil end
        if encounter == 101 then return 1, "Someone else", "", 2029, 5001 end
        return 2, "Rhahk'Zor", "", 9999, 5002
    end
    local b = ns.Bosses("DM")
    eq(ns.BossIcon("DM", b[1]), 5001, "VanCleef by his display id")
    eq(ns.BossIcon("DM", b[2]), 5002, "Rhahk'Zor by his name")
    eq(ns.BossIcon("DM", b[3]), nil, "the rare has no picture")
    eq(next(ns.BossIcons("THANES")), nil, "a Forever dungeon has no journal")
    EJ_GetEncounterInfoByIndex, EJ_GetCreatureInfo = nil, nil
end)

test("the wishlist: the Loot list puts it first, the filter shows only it", function()
    Fake({})
    local ns = Load()
    journal(ns)
    ns.SetWish(872, true)
    local all = ns.Loot("DM", "all")
    eq(all[1].item, 872, "wished first")
    eq(#ns.Loot("DM", "wish"), 1)
    eq(#ns.Loot("DM", "all", "rhahk"), 1, "found by the boss")
    eq(ns.WishCount(), 1)
    ns.SetWish(872, false)
    eq(#ns.Loot("DM", "wish"), 0)
    local where = ns.DropsOf(5193)
    eq(where[1].boss, "Edwin VanCleef"); eq(where[1].pct, 18.2)
    eq(GulliDungeonJournal.DropsOf(5193)[1].key, "DM", "for Gulli Tooltip")
    assert(type(GulliDungeonJournal.Name("DM")) == "string", "the dungeon's name by its key")
    eq(GulliDungeonJournal.Name("NOPE"), nil)
    eq(GulliDungeonJournal.Wished(5193), false)
    ns.SetWish(5193, true)
    eq(GulliDungeonJournal.Wished(5193), true)
    ns.SetWish(5193, false)
end)

test("other addons open the journal on a dungeon's bosses", function()
    Fake({})
    local ns = Load()
    journal(ns)
    eq(GulliDungeonJournal.Open("NOPE"), false, "no such dungeon, nothing opens")
    eq(ns.Window():IsShown() == true, false)
    eq(GulliDungeonJournal.Open("DM"), true)
    eq(ns.Window():IsShown(), true, "the window shows")
    eq(ns.selected, "DM"); eq(ns.home, false, "on the dungeon, not the contents")
    eq(ns.TabNow(), 1, "on its bosses")
    ns.ShowTab(2)
    eq(GulliDungeonJournal.Open("DM"), true, "again while it shows")
    eq(ns.Window():IsShown(), true, "it stays open")
    eq(ns.TabNow(), 1)
    ns.Toggle()
    ns.paused = true
    eq(GulliDungeonJournal.Open("DM"), false, "a paused module opens nothing")
    eq(ns.Window():IsShown() == true, false)
    ns.paused = nil
end)

test("the journal data: bosses in the order of the way, the skull boss at level 0, no world drops", function()
    Fake({})
    local ns = Load()
    local dm = ns.Data.boss.DM
    assert(dm and #dm >= 8, "the Deadmines has its bosses")
    eq(dm[1][2], "Rhahk'Zor", "the first boss first")
    local names, rares = {}, {}
    for _, b in ipairs(ns.Bosses("DM")) do
        if b.rare then rares[b.name] = true else assert(not next(rares), "the rares come last"); names[#names + 1] = b.name end
    end
    assert(rares["Miner Johnson"], "the rare comes last")
    eq(names[#names - 1], "Edwin VanCleef", "VanCleef on his ship")
    eq(names[#names], "Cookie", "the cook comes after him, before the rares")
    -- Scholomance: the bosses of the ring before Gandling, which Wowhead's zone page does not rank.
    local scholo = {}
    for _, b in ipairs(ns.Bosses("SCHOLO")) do if not b.rare and not b.off then scholo[#scholo + 1] = b.name end end
    eq(table.concat(scholo, ", ", #scholo - 6), "Instructor Malicia, Doctor Theolen Krastinov, Lorekeeper Polkelt, "
        .. "Lady Illucia Barov, The Ravenian, Lord Alexi Barov, Darkmaster Gandling", "the ring, then Gandling last")
    -- the bosses summoned for a quest stand after the way, say why, and count in no progress
    local offs, last, way = {}, nil, 0
    for i, b in ipairs(ns.Bosses("SCHOLO")) do
        if b.off then offs[b.name] = ns.OffTag(b.off); last = last or i
        elseif not b.rare then assert(not last, b.name .. " comes before the bosses off the way"); way = way + 1 end
    end
    eq(offs["Kormok"], ns.L.OFF_SET, "a Tier 0.5 summon")
    local paladin = (LOCALIZED_CLASS_NAMES_MALE or {}).PALADIN or "Paladin"
    eq(offs["Death Knight Darkreaver"], ns.L.OFF_CLASS:format(paladin), "the paladin's quest")
    eq(select(2, ns.BossProgress("SCHOLO")), way, "only the bosses on the way count")
    local stratl = {}
    for _, b in ipairs(ns.Bosses("STRATL")) do if b.off then stratl[b.name] = ns.OffTag(b.off) end end
    eq(stratl["Crimson Hammersmith"], ns.L.OFF_SMITH); eq(stratl["Jarien and Sothos"], ns.L.OFF_SET)
    local bfd = {}
    for _, b in ipairs(ns.Bosses("BFD")) do if b.off then bfd[b.name] = ns.OffTag(b.off) end end
    eq(bfd["Baron Aquanis"], ns.L.OFF_QUEST, "a quest's summon")
    local zf = ns.Bosses("ZF")
    eq(zf[1].name, "Theka the Martyr", "not Sergeant Bly, the lowest level")
    eq(zf[10].name, "Chief Ukorz Sandscalp", "the last boss last")
    eq(zf[11].rare, true)
    eq(ns.Data.walk.ZF, true, "every boss has its place on the way")
    local wings = {}
    for _, b in ipairs(ns.Bosses("SM")) do if not b.rare and wings[#wings] ~= b.wing then wings[#wings + 1] = b.wing end end
    eq(table.concat(wings, " "), "GRAVEYARD LIBRARY ARMORY CATHEDRAL ", "the monastery wing by wing")
    -- The raids show their bosses part by part (owner, 2026-12-11): a header per part, in order.
    local function parts(key)
        local seen = {}
        ns.selected = key
        for _, it in ipairs(ns.BossItems(ns.Bosses(key))) do if it.header then seen[#seen + 1] = it.text end end
        return table.concat(seen, "|")
    end
    eq(parts("HYJAL"), table.concat({ ns.L.WING_HY_ROOTSPIRE, ns.L.WING_HY_UNDERGROVE, ns.L.WING_HY_LABYRINTH,
        ns.L.WING_HY_PEAKS, ns.L.WING_HY_ANTECHAMBER, ns.L.WING_HY_PINNACLE }, "|"), "Hyjal: the Rootspire, its three wings, the antechamber, the pinnacle")
    eq(parts("BARROW"), table.concat({ ns.L.WING_BD_SHIMMER, ns.L.WING_BD_FUNGI, ns.L.WING_BD_BLACKMAW,
        ns.L.WING_BD_PRISON }, "|"), "Barrow Deeps: by cave, the prison last")
    local hy = ns.Bosses("HYJAL")
    eq(hy[1].name, "Bandalar"); eq(hy[#hy].name, "The Wild King", "the Wild King last")
    local bd = ns.Bosses("BARROW")
    eq(bd[#bd - 1].name, "Sonya Darkhallow", "Sonya in the prison")
    eq(bd[#bd].name, "Umbrinoth", "Umbrinoth last, behind the door Sonya opens")
    -- The prison bosses' loot from wowtbc.gg's table (2026-12-17), epic, without a chance yet;
    -- Umbrinoth has his model from Wowhead.
    local function lootOf(npc)
        for _, b in ipairs(ns.Data.boss.BARROW) do
            if b[1] == npc then
                local got = {}
                for _, l in ipairs(b[9]) do got[l[1]] = l end
                return got, b
            end
        end
    end
    local umb, umbRow = lootOf(259913)
    assert(umbRow[6] > 0, "Umbrinoth has a model")
    assert(umb[278678] and umb[278678][2] == 4, "Umbrinoth drops Drazhuul, an epic")
    assert(lootOf(259905)[279034] and lootOf(278397)[279037], "the gloves and leggings tokens of the prison")
    assert(lootOf(259911)[278940] and lootOf(259911)[279499], "Del'lynar: the Circlet and the rest of his table")
    -- Wowhead's pages of 2026-12-22: Umbrinoth's epics of the 18 Dec hotfix, Darlissa's loot on
    -- Ravus's entry with its chances, and Mave Whisperwind, the Council of Thorns' fifth elder.
    assert(umb[278922] and umb[278922][2] == 4, "Umbrinoth drops the Legion Commander Mantle")
    assert(lootOf(259905)[278966] and lootOf(259905)[278966][3] > 0, "Darlissa's loot on Ravus's entry, with a chance")
    local council
    for _, b in ipairs(ns.Data.boss.HYJAL) do if b[1] == 250082 then council = b end end
    local ring
    for _, l in ipairs(council[9]) do if l[1] == 278506 then ring = l end end
    assert(ring, "the Council of Thorns drops Mave's Ring of Root and Star")
    local mave
    for _, o in ipairs(ns.Data.also[250082] or {}) do if o[1] == 250085 then mave = o end end
    assert(mave, "Mave Whisperwind is one of the Council of Thorns")
    for _, l in ipairs(council[9]) do assert(l[1] ~= 278218, "the Battalion's bow is no loot of the Council") end
    -- AllTheThings of 2026-12-30: Basaltus fights in the Time-Lost Battalion, not in the Council.
    eq(ns.BossMain(250080), 250081, "Basaltus is one of the Time-Lost Battalion")
    -- AllTheThings of 2026-12-30: Buriza lies in Sonya's cache, so it left the mobs' loot.
    assert(lootOf(278397)[278957] and lootOf(278397)[278957][2] == 4, "Sonya's cache holds Buriza-Do Kyanon, an epic")
    assert(umb[278986] and umb[278986][2] == 4, "an item seen in too few kills for a chance keeps its quality")
    local L = ns.L
    for key, list in pairs(ns.Data.boss) do
        for _, b in ipairs(list) do
            assert(b[10] == "" or L["WING_" .. b[10]], key .. ": a wing without a name: " .. tostring(b[10]))
            assert(#b[8] <= 6, key .. ": more abilities than the page shows")
            for _, sp in ipairs(b[8]) do assert(sp ~= 5101 and sp ~= 13496 and sp ~= 15571, "Dazed is no boss spell") end
            for _, l in ipairs(b[9]) do
                -- Quality 0 with no chance: an item known only from AllTheThings, the game says.
                assert(l[2] >= 2 or (l[2] == 0 and l[3] == 0), key .. ": " .. b[2] .. " lists a white item")
            end
        end
    end
    for key, zone in pairs(ns.Data.zone) do
        local boss = {}
        for _, b in ipairs(ns.Data.boss[key] or {}) do for _, l in ipairs(b[9]) do boss[l[1]] = true end end
        for _, z in ipairs(zone) do assert(not boss[z[1]], key .. ": a boss drop among the mobs' loot") end
    end
    for key, list in pairs(ns.Data.boss) do
        local known = false
        for _, d in ipairs(ns.Data.dungeons) do if d[1] == key then known = true end end
        assert(known, key .. " is a DungeonPrep dungeon")
        local seen = {}
        for _, b in ipairs(list) do
            assert(not seen[b[2]], key .. ": " .. b[2] .. " is listed twice")
            seen[b[2]] = true
            for _, l in ipairs(b[9]) do
                assert(l[1] ~= 1210 and l[1] ~= 7909, key .. ": " .. b[2] .. " has a world drop")
                -- 0 is no known chance (the window shows a dash); an item AllTheThings lists may be rarer than 1%.
                assert(l[3] >= 0 and l[3] <= 100, key .. ": a chance out of range")
            end
            for _, s in ipairs(b[8]) do assert(s ~= 1604, "Dazed is no boss spell") end
        end
    end
    eq(ns.Data.boss.THANES[1][4], 16, "a Forever boss has the level the game shows")
    -- Dungeons Wowhead's zone pages had no NPC of take their bosses from AllTheThings.
    for _, key in ipairs({ "DALARAN", "KROLDOK", "SHAPERS" }) do
        assert(#(ns.Data.boss[key] or {}) >= 6, key .. " has its bosses")
    end
    eq(ns.Data.boss.DALARAN[1][2], "Atrexis the Grave Knight", "Dalaran in the order of the way")
    local kd = ns.Bosses("KROLDOK")
    eq(kd[#kd].name, "Kroog", "the rare last")
    eq(kd[#kd].rare, true)
    for _, b in ipairs(kd) do if b.name == "Overlord Mugg" then eq(b.min, 45) end end
    eq(ns.Data.walk.SHAPERS, true)
end)

-- A corpse with these items: { { link, quality } }, from one creature GUID.
local function corpse(guid, loot)
    GetNumLootItems = function() return #loot end
    GetLootSlotLink = function(i) return loot[i][1] end
    GetLootSlotInfo = function(i) return "icon", "name", 1, nil, loot[i][2] end
    GetLootSourceInfo = function() return guid, 1 end
end

test("own drops: kills count once per corpse, chances stay Wowhead's, unknown loot is added", function()
    local W = Fake({})
    local ns = Load()
    journal(ns)
    for i = 1, 10 do
        corpse("Creature-0-1-2-3-639-" .. i, { { "|Hitem:5193::|h", 3 }, { "|Hitem:9999::|h", 2 } })
        W.Fire("LOOT_READY")
        if i == 1 then W.Fire("LOOT_READY") end
    end
    eq(ns.Kills(639), 10, "the same corpse twice counts once")
    local b = ns.Bosses("DM")[1]
    local by = {}
    for _, l in ipairs(b.loot) do by[l.item] = l end
    local want = 0
    for _, l in ipairs(ns.Data.boss.DM[1][9]) do if l[1] == 5193 then want = l[3] end end
    eq(by[5193].pct, want, "the chance stays the table's after 10 kills of your own")
    eq(by[5193].own, nil, "no own chance")
    eq(by[9999].seen, true, "loot the table lacks is added")
    eq(by[9999].pct, 0, "an item only you saw shows no chance")
    corpse("Creature-0-1-2-3-12345-1", { { "|Hitem:5193::|h", 3 } })
    W.Fire("LOOT_READY")
    eq(ns.Kills(12345), 0, "a mob that is no boss is not counted")
    ns.Set("learn", false)
    corpse("Creature-0-1-2-3-644-1", { { "|Hitem:872::|h", 3 } })
    W.Fire("LOOT_READY")
    eq(ns.Kills(644), 0, "the switch stops the counting")
end)

test("Jarien and Sothos: the partner's corpse counts the entry's kill, once per fight", function()
    local W = Fake({})
    local ns = Load()
    eq(ns.BossMain(16101), 16102, "Jarien stands for the entry named by Sothos")
    eq(ns.MainName("Jarien and Sothos", "Jarien"), "Sothos", "the main's own name for the target macro")
    eq(ns.MainName("Dreamscythe and Weaver", "Weaver"), "Dreamscythe")
    -- Jarien dies last and holds the loot (owner's report of 2026-12-04)
    corpse("Creature-0-1-2-3-16101-1", { { "|Hitem:22329::|h", 3 } })
    W.Fire("LOOT_READY")
    eq(ns.Kills(16102), 1, "the kill counts for the entry")
    local key = ns.BossDungeon(16102)
    eq(ns.RunKilled(key, 16102), true, "and the run marks the entry dead")
    corpse("Creature-0-1-2-3-16102-1", { { "|Hitem:22327::|h", 3 } })
    W.Fire("LOOT_READY")
    eq(ns.Kills(16102), 1, "Sothos's corpse of the same fight is no second kill")
    local real = time
    time = function() return real() + ns.PAIR_GAP + 1 end
    corpse("Creature-0-1-2-3-16102-2", { { "|Hitem:22327::|h", 3 } })
    W.Fire("LOOT_READY")
    time = real
    eq(ns.Kills(16102), 2, "the next fight counts again")
end)

test("Jarien and Sothos: the heirloom chest or a spirit's corpse counts the kill", function()
    local W = Fake({})
    local ns = Load()
    local key = ns.BossDungeon(16102)
    -- the loot lies in Sothos and Jarien's Heirlooms (181083), not on a corpse (owner, 2026-12-09)
    corpse("GameObject-0-1-2-3-181083-1", { { "|Hitem:22329::|h", 3 } })
    W.Fire("LOOT_READY")
    eq(ns.Kills(16102), 1, "the chest counts the entry's kill")
    eq(ns.RunKilled(key, 16102), true, "and the run marks it dead")
    eq(ns.ObjectBoss("GameObject-0-1-2-3-999-1"), nil, "another object is no boss")
    corpse("Creature-0-1-2-3-16101-5", {})
    W.Fire("LOOT_READY")
    eq(ns.Kills(16102), 1, "a corpse of the same fight is no second kill")
    eq(ns.BossMain(16103), 16102, "the Spirit of Jarien stands for the entry")
    eq(ns.BossMain(16104), 16102, "and the Spirit of Sothos")
    ns.NewRun(key)
    local real = time
    time = function() return real() + ns.PAIR_GAP + 1 end
    corpse("Creature-0-1-2-3-16104-1", { { "|Hitem:22327::|h", 3 } })
    W.Fire("LOOT_READY")
    time = real
    eq(ns.Kills(16102), 2, "a spirit's corpse of a new fight counts")
    eq(ns.RunKilled(key, 16102), true)
end)

test("the lifetime kill count: every way a kill is told counts once, Solakar by the kill event, Gyth with Rend", function()
    local W = Fake({ level = 60, instance = "party" })
    local ns = Load()
    local solakar, gyth, rend = 10264, 10339, 10429
    -- Solakar has no encounter: the game's kill event tells of him (owner's report of 2026-12-11)
    W.Fire("PARTY_KILL", "Player-1-AAAA", "Creature-0-1-229-7-10264-1")
    eq(ns.Slain(solakar), 1, "the kill event counts the boss")
    eq(ns.RunKilled("UBRS", solakar), true, "and marks him dead in the run")
    W.Fire("PARTY_KILL", "Player-1-AAAA", "Creature-0-1-229-7-10264-1")
    corpse("Creature-0-1-229-7-10264-1", { { "|Hitem:12589::|h", 3 } })
    W.Fire("LOOT_READY")
    eq(ns.Slain(solakar), 1, "the same creature told again or looted is no second kill")
    eq(ns.Kills(solakar), 1, "the loot still counts for the drop chances")
    W.Fire("PARTY_KILL", "Player-1-AAAA", "Creature-0-1-229-7-9999-1")
    W.Fire("PARTY_KILL", "Player-1-AAAA", nil)
    issecretvalue = function(v) return v == "Creature-0-1-229-7-10264-2" end
    W.Fire("PARTY_KILL", "Player-1-AAAA", "Creature-0-1-229-7-10264-2")
    issecretvalue = nil
    eq(ns.Slain(solakar), 1, "a mob that is no boss, nothing or a secret GUID counts nothing")
    -- Rend's encounter: Gyth fell in the same fight, so he counts too, once
    W.Fire("ENCOUNTER_END", 3063, "Rend", 0, 5, 1)
    eq(ns.Slain(rend), 1); eq(ns.Slain(gyth), 1, "Gyth dies with Rend")
    corpse("Creature-0-1-229-7-10339-1", { { "|Hitem:12871::|h", 4 } })
    W.Fire("LOOT_READY")
    eq(ns.Slain(gyth), 1, "his corpse of that fight is no second kill")
    -- a new run counts again; a corpse seen again in it does not
    ns.NewRun("UBRS")
    W.Fire("PARTY_KILL", "Player-1-AAAA", "Creature-0-1-229-8-10264-1")
    eq(ns.Slain(solakar), 2, "the next run's kill counts")
    ns.NewRun("UBRS")
    corpse("Creature-0-1-229-8-10264-1", {})
    W.Fire("LOOT_READY")
    eq(ns.Slain(solakar), 2, "a creature counted before never counts again, even in a later run")
    -- outside an instance the kill event is nothing
    W.instance = "none"
    W.Fire("PARTY_KILL", "Player-1-AAAA", "Creature-0-1-229-9-10264-1")
    eq(ns.Slain(solakar), 2)
    -- a boss page shows the count, with no cap
    ns.db.slain[solakar] = 37
    for _, b in ipairs(ns.Bosses("UBRS")) do if b.npc == solakar then eq(b.kills, 37, "no cap at 10") end end
end)

test("the lifetime kill count starts once from the loot counts of older versions", function()
    Fake({})
    local ns = Load()
    ns.db.slainV, ns.db.slain = nil, nil
    ns.db.kills = { [10264] = 4, [10339] = 5, [10429] = 6, [639] = 2 }
    ns.MigrateSlain()
    eq(ns.Slain(10264), 4); eq(ns.Slain(639), 2)
    eq(ns.Slain(10339), 6, "Gyth takes Rend's count"); eq(ns.Slain(10429), 6)
    ns.db.slain[639] = 9
    ns.MigrateSlain()
    eq(ns.Slain(639), 9, "only once")
end)

test("a loot line the server refused to name is left out, never shown as its id", function()
    local W = Fake({ level = 60 })
    local ns = Load()
    local function has(item)
        for _, b in ipairs(ns.Bosses("UBRS")) do
            if b.npc == 10429 then
                for _, l in ipairs(b.loot) do if l.item == item then return true end end
            end
        end
    end
    assert(has(12588), "an item the data does not know waits while the game loads it")
    W.Fire("GET_ITEM_INFO_RECEIVED", 12588, false)
    eq(has(12588), nil, "refused: left out")
end)

test("a boss without a model in the data: the model the game shows is noted once and kept", function()
    local W = Fake({})
    local ns = Load()
    journal(ns)
    table.insert(ns.Data.boss.DM, { 599, "Marisa du'Paige", "", 18, 18, 0, 1, {}, {} })
    local units = { target = "Creature-0-1-2-3-596-7", mouseover = "Creature-0-1-2-3-639-1", nameplate1 = "Player-1-2" }
    UnitGUID = function(u) return units[u] end
    local reads, shows = 0, 4321
    local make = CreateFrame
    CreateFrame = function(kind, ...)
        local f = make(kind, ...)
        if kind == "PlayerModel" then
            rawset(f, "SetUnit", function(_, u) rawset(f, "_unit", u) end)
            rawset(f, "GetDisplayInfo", function() reads = reads + 1; return shows end)
        end
        return f
    end
    eq(ns.Bosses("DM")[3].display, 0, "no model in the data")
    W.Fire("PLAYER_TARGET_CHANGED")
    eq(ns.db.models[596], 4321, "noted from the target")
    eq(ns.Bosses("DM")[3].display, 4321, "and shown from then on")
    W.Fire("PLAYER_TARGET_CHANGED")
    eq(reads, 1, "read once")
    W.Fire("UPDATE_MOUSEOVER_UNIT")
    eq(ns.db.models[639], nil, "a boss the data has a model for is left alone")
    W.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    eq(reads, 1, "a player is no boss")
    shows = 0
    ns.db.models = nil
    W.Fire("PLAYER_TARGET_CHANGED")
    eq(ns.db.models and ns.db.models[596], nil, "no display id, nothing kept")
    shows = 4321
    issecretvalue = function(v) return v == units.target end
    W.Fire("PLAYER_TARGET_CHANGED")
    eq(ns.db.models and ns.db.models[596], nil, "a secret GUID is left alone")
    issecretvalue = nil
    ns.Set("learn", false)
    W.Fire("PLAYER_TARGET_CHANGED")
    eq(ns.db.models and ns.db.models[596], nil, "the learn switch stops it")
    ns.Set("learn", true)
    W.RunTimers()   -- the read that waited for a model ends
    -- The game loads the model a moment after SetUnit: asked again until it shows.
    W.timers = {}
    units.target = "Creature-0-1-2-3-599-9"
    shows = 0
    W.Fire("PLAYER_TARGET_CHANGED")
    eq(ns.db.models and ns.db.models[599], nil, "not loaded yet")
    eq(#W.timers, 1, "asked again later")
    W.RunTimers()
    eq(ns.db.models and ns.db.models[599], nil, "still loading")
    shows = 5555
    W.RunTimers()
    eq(ns.db.models[599], 5555, "kept once the model loaded")
    eq(#W.timers, 0, "and no more reads")
    CreateFrame, UnitGUID = make, nil
end)

test("a wished item that drops: chat, a sound and the hub's feed, unless switched off", function()
    local W = Fake({})
    local ns = Load()
    journal(ns)
    local notes = {}
    GulliToolkit = { Notify = function(_, text) notes[#notes + 1] = text end }
    ns.SetWish(872, true)
    corpse("Creature-0-1-2-3-644-1", { { "|Hitem:872::|h[Rockslicer]", 3 } })
    W.Fire("LOOT_READY")
    eq(#notes, 1)
    assert(W.printed[1]:find("Rockslicer", 1, true), W.printed[1])
    ns.Set("wishAlert", false)
    corpse("Creature-0-1-2-3-644-2", { { "|Hitem:872::|h[Rockslicer]", 3 } })
    W.Fire("LOOT_READY")
    eq(#notes, 1, "the switch stops the alert")
    GulliToolkit = nil
end)

test("entering a dungeon with quests not taken: one warning per entry, and the journal opens on it", function()
    local W = Fake({ level = 18, active = { [168] = true }, instance = "party" })
    GetInstanceInfo = function() return "The Deadmines" end
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD")
    eq(ns.selected, "DM")
    local n = #W.printed
    assert(n >= 1 and W.printed[n]:find("The Deadmines", 1, true), "warned")
    W.Fire("ZONE_CHANGED_NEW_AREA")
    eq(#W.printed, n, "only once per entry")
    W.instance = "none"; W.Fire("ZONE_CHANGED_NEW_AREA")
    W.printed = {}
    ns.Set("warnEnter", false)
    W.instance = "party"; W.Fire("ZONE_CHANGED_NEW_AREA")
    for _, l in ipairs(W.printed) do assert(not l:find("you did not take", 1, true), "the switch stops the warning") end
    GetInstanceInfo = nil
end)

test("the entering warning counts only quests taken outside the dungeon, and names them", function()
    local W = Fake({ level = 56, raceID = 2, faction = "Horde", className = "PRIEST", areas = AREAS, instance = "party" })
    GetInstanceInfo = function() return "Blackrock Depths" end
    local ns = Load()
    local q = ns.Quests("BRD", 56)
    local out, inside = {}, 0
    for _, x in ipairs(q.take) do
        if ns.Inside("BRD", x.id).take then inside = inside + 1
        elseif x.area and x.area > 0 then out[#out + 1] = x.name end
    end
    assert(inside > 0, "some quests are given inside the dungeon")
    assert(#out > 0, "and some outside")
    W.Fire("PLAYER_ENTERING_WORLD")
    local line
    for _, l in ipairs(W.printed) do if l:find("you did not take", 1, true) then line = l end end
    assert(line, "warned")
    assert(line:find("take: " .. #out .. ".", 1, true), "only the outside ones are counted: " .. line)
    assert(line:find(out[1], 1, true), "and named: " .. line)
    -- Franclorn Forgewright is a ghost outside the dungeon: his quest is one to take before.
    local legacy
    for _, n in ipairs(out) do if n == "Dark Iron Legacy" then legacy = true end end
    assert(legacy, "Dark Iron Legacy is taken outside")
    eq(ns.Inside("BRD", 3801).take, false)
    eq(ns.Inside("BRD", 82062).take, true, "Ever After is taken on the ledge inside")
    for _, it in ipairs((ns.TrackerItems("BRD", 56))) do
        if it.id == 82062 then
            assert(not it.lines[1].text:find(ns.ZONE_ICON, 1, true), "no zone on a quest taken inside: " .. it.lines[1].text)
        end
    end
    GetInstanceInfo = nil
end)

test("the guide pins the first stop, then the next after a quest is taken, and ends at the entrance", function()
    local W = Fake({ level = 18, areas = { [1519] = "Stormwind City", [40] = "Westfall" },
        map = { best = 1453, maps = { [1415] = { "Eastern Kingdoms", 2 }, [1453] = { "Stormwind City", 3, 1415 },
                                      [1436] = { "Westfall", 3, 1415 } }, pos = { 0.5, 0.5 } } })
    local ns = Load()
    eq(ns.StartGuide("DM"), true)
    eq(#W.pins, 1, "the first stop")
    local first = ns.guide.last
    local take = ns.Quests("DM", 18).take
    for _, q in ipairs(take) do
        if (q.who .. "@" .. q.area) == first then W.active[q.id] = true end
    end
    W.Fire("QUEST_ACCEPTED")
    assert(#W.pins >= 2, "the pin moved on")
    for _ = 1, 10 do
        for _, q in ipairs(ns.Quests("DM", 18).take) do W.active[q.id] = true end
        W.Fire("QUEST_ACCEPTED")
    end
    eq(ns.guide, nil, "done at the entrance")
end)

test("the guide keeps its stop while the player walks nearer to another one", function()
    local W = Fake({ level = 18, areas = { [1519] = "Stormwind City", [40] = "Westfall" },
        map = { best = 1453, maps = { [1415] = { "Eastern Kingdoms", 2 }, [1453] = { "Stormwind City", 3, 1415 },
                                      [1436] = { "Westfall", 3, 1415 } }, pos = { 0.5, 0.5 } } })
    local ns = Load()
    eq(ns.StartGuide("DM"), true)
    local first, pins = ns.guide.last, #W.pins
    local route = ns.Route
    ns.Route = function(...)
        local out, rev = route(...), {}
        for i = #out, 1, -1 do rev[#rev + 1] = out[i] end
        return rev
    end
    assert(#route(ns.Quests("DM", 18).take, ns.Here(), ns.Dungeons(18)[1]) > 1, "more than one stop")
    W.Fire("QUEST_ACCEPTED")
    eq(ns.guide.last, first, "the same stop")
    eq(#W.pins, pins, "no new pin")
    eq(#W.printed, 0, "and nothing in chat")
    ns.Route = route
end)

test("Lead me with only quests in the log: who takes back a finished one, then the entrance", function()
    local W = Fake({ level = 18, areas = { [1519] = "Stormwind City", [40] = "Westfall" },
        map = { best = 1453, maps = { [1415] = { "Eastern Kingdoms", 2 }, [1453] = { "Stormwind City", 3, 1415 },
                                      [1436] = { "Westfall", 3, 1415 } }, pos = { 0.5, 0.5 } } })
    local ns = Load()
    for _, q in ipairs(ns.Quests("DM", 18).take) do W.active[q.id] = true end
    local c = ns.Counts("DM", 18)
    eq(c.take, 0); assert(c.log > 0, "quests in the log")
    W.complete[167] = true
    eq(ns.StartGuide("DM"), true, "nothing to take, still something to lead to")
    assert(ns.guide and ns.guide.stop.turnin, "the first pin is a hand-in")
    eq(ns.guide.stop.who, "Wilder Thistlenettle")
    W.active[167], W.complete[167], W.done[167] = nil, nil, true
    W.Fire("QUEST_TURNED_IN")
    eq(ns.guide, nil, "then the entrance, and the guide is done")
end)

test("kills: how many bosses are down, the list's headers, the model of the boss the page opens on", function()
    local W = Fake({ level = 20, areas = AREAS, map = { best = 1454, maps = MAPS, pos = { 0.5, 0.5 } } })
    local ns = Load()
    journal(ns)
    ns.db.slain = { [639] = 2, [596] = 1 }
    local killed, all = ns.BossProgress("DM")
    eq(killed, 1); eq(all, 2, "the rare is no boss")
    ns.selected = "DM"
    local items = ns.BossItems(ns.Bosses("DM"))
    eq(#items, 5, "two bosses and a rare under two headers")
    eq(items[1].header, true); eq(items[1].text, ns.L.TAB_BOSSES)
    eq(items[4].rare, true, "the rares have their own header")
    eq(items[5].b.name, "Brainwashed Noble")
    ns.Data.boss.DM[1][10], ns.Data.boss.DM[2][10] = "EAST", "WEST"
    items = ns.BossItems(ns.Bosses("DM"))
    eq(items[1].text, ns.L.WING_EAST); eq(items[3].text, ns.L.WING_WEST, "a header per wing")
    -- The page opens on the first boss: its model comes a moment later, not with the window.
    W.timers = {}
    SlashCmdList.GULLIDUNGEONPREP("dm")
    ns.ShowTab(1)
    eq(ns.modelBoss, nil, "no model while the window opens")
    W.RunTimers()
    eq(ns.modelBoss, 639, "then the model of the boss shown")
end)

test("the Loot page: the mobs' drops without white and quest items, the class's loot boss by boss", function()
    Fake({ level = 20, items = {
        [5193] = { "Cape of the Brotherhood", 3, 24, "INVTYPE_CLOAK", 4, 1 },
        [872] = { "Rockslicer", 3, 24, "INVTYPE_2HWEAPON", 2, 1 },
        [100] = { "Green Belt", 2, 20, "INVTYPE_WAIST", 4, 1 },
        [101] = { "Troll Temper", 1, 1, "", 12, 0 },
        [102] = { "Quest Trophy", 2, 1, "", 12, 0 },
    } })
    local instant = C_Item.GetItemInfoInstant
    C_Item.GetItemInfoInstant = function(id)
        if id == 101 or id == 102 then return id, "", "", "", 1, 12, 0 end
        return instant(id)
    end
    local ns = Load()
    journal(ns)
    ns.Data.zone = { DM = { { 100, 2 }, { 101, 0 }, { 102, 2 }, { 103, 0 } } }
    local mobs = ns.Loot("DM", "mobs")
    eq(#mobs, 1, "no white item, no quest item, nothing the game does not know yet")
    eq(mobs[1].item, 100); eq(mobs[1].zone, true)
    local mine = ns.Loot("DM", "mine")
    eq(mine[1].npc, 639, "boss by boss in their order")
    eq(mine[1].bossN, 1)
    eq(mine[#mine].rare, true, "the rare's loot last")
    ns.SetWish(100, true)
    local wish = ns.Loot("DM", "wish")
    eq(#wish, 1, "a wished drop of the mobs is on the wishlist too")
    eq(#ns.Loot("DM", "mobs", "belt"), 1); eq(#ns.Loot("DM", "mobs", "cape"), 0, "the search narrows it")
    SlashCmdList.GULLIDUNGEONPREP("dm")
    for _, f in ipairs({ "mobs", "mine", "wish" }) do ns.lootFilter = f; ns.ShowTab(2); ns.Refresh() end
end)

test("the Loot page: a chest's loot shows apart, only where the dungeon has a chest", function()
    Fake({ level = 58, items = {
        [18499] = { "Barrier Shield", 3, 57, "INVTYPE_SHIELD", 4, 6 },
        [18479] = { "Carrion Scorpid Helm", 2, 57, "INVTYPE_HEAD", 4, 2 },
        [100] = { "Green Belt", 2, 20, "INVTYPE_WAIST", 4, 1 },
        [101] = { "Grey Rag", 0, 1, "", 15, 0 },
    } })
    local ns = Load()
    journal(ns)
    ns.Data.zone = { DM = { { 100, 2 } } }
    ns.Data.chest = { DM = { { "GORDOK", 179564, { { 18499, 3 }, { 18479, 2 }, { 101, 0 }, { 102, 0 } } } } }
    eq(ns.HasChest("DM"), true); eq(ns.HasChest("RFC"), false)
    local chest = ns.Loot("DM", "chest")
    eq(#chest, 2, "no grey item, nothing the game does not know yet")
    eq(chest[1].item, 18499, "the best quality first"); eq(chest[1].chest, "GORDOK")
    for _, l in ipairs(ns.Loot("DM", "mobs")) do eq(l.chest, nil, "a chest's item is no mobs' drop") end
    for _, l in ipairs(ns.Loot("DM", "mine")) do eq(l.chest, nil, "nor a boss's") end
    ns.SetWish(18479, true)
    local wished = false
    for _, l in ipairs(ns.Loot("DM", "wish")) do if l.item == 18479 then wished = true end end
    eq(wished, true, "a wished chest item is on the wishlist")
    eq(#ns.Loot("DM", "chest", "shield"), 1, "the search narrows it")
    eq(#ns.Loot("DM", "chest", "tribute"), 2, "the chest's name finds its loot")
    SlashCmdList.GULLIDUNGEONPREP("dm")
    for _, f in ipairs({ "chest", "mobs", "mine", "wish" }) do ns.lootFilter = f; ns.ShowTab(2); ns.Refresh() end
    ns.Data.chest = {}
    ns.lootFilter = "chest"; ns.Refresh()
end)

test("the Loot page: the mobs' loot in blocks by kind, the recipes a block per profession, last", function()
    Fake({})
    local ns = Load()
    local function l(c, s, loc) return { classID = c, subclassID = s, equipLoc = loc } end
    eq(ns.LootKind(l(2, 7, "INVTYPE_WEAPON")), "weapon")
    eq(ns.LootKind(l(4, 4, "INVTYPE_CHEST")), "plate")
    eq(ns.LootKind(l(4, 1, "INVTYPE_ROBE")), "cloth")
    eq(ns.LootKind(l(4, 1, "INVTYPE_CLOAK")), "gear", "a cloak is no cloth piece")
    eq(ns.LootKind(l(4, 6, "INVTYPE_SHIELD")), "gear")
    eq(ns.LootKind(l(4, 0, "INVTYPE_FINGER")), "gear")
    eq(select(2, ns.LootKind(l(9, 4))), 4, "a recipe names its profession")
    eq(ns.LootKind(l(15, 0)), "token"); eq(ns.LootKind(l(15, 2)), "other", "a pet is no token")
    eq(ns.LootKind(l(7, 5)), "mat"); eq(ns.LootKind(l(0, 0)), "other")
    local lines = { l(9, 4), l(2, 0, "INVTYPE_WEAPON"), l(9, 1), l(4, 2, "INVTYPE_HAND"), l(9, 4), l(7, 5), l(4, 4, "INVTYPE_HEAD") }
    local blocks = ns.LootBlocks(lines, "kind")
    local keys = {}
    for _, b in ipairs(blocks) do keys[#keys + 1] = b.key end
    eq(table.concat(keys, ","), "weapon,plate,leather,mat,recipe1,recipe4", "kinds in order, recipes split, last")
    eq(#blocks[6].lines, 2)
    eq(ns.RecipeShort("Plans: Dark Iron Pulverizer"), "Dark Iron Pulverizer")
    eq(ns.RecipeShort("Чертеж: Черное железо"), "Черное железо")
    eq(ns.RecipeShort("配方：火焰"), "火焰")
    eq(ns.RecipeShort("Devilsaur Gauntlets"), "Devilsaur Gauntlets")
end)

test("the Loot page: blocks go under the shortest column, boss by boss for the class's loot", function()
    Fake({})
    local ns = Load()
    local bl = {}
    for _, h in ipairs({ 100, 40, 40, 30, 50 }) do bl[#bl + 1] = { h = h } end
    local top = ns.LootColumns(bl, 3, function(b) return b.h end, 8)
    eq(bl[1].col, 1); eq(bl[2].col, 2); eq(bl[3].col, 3)
    eq(bl[4].col, 2, "the left one of two equal columns"); eq(bl[4].y, 48)
    eq(bl[5].col, 3); eq(bl[5].y, 48)
    eq(top, 100, "the tallest column, without a gap at its end")
    local by = ns.LootBlocks({ { npc = 1 }, { npc = 1 }, { npc = 2 }, { zone = true }, { chest = "GORDOK" } }, "boss")
    eq(#by, 4); eq(#by[1].lines, 2); eq(by[3].key, "mobs"); eq(by[4].key, "chestGORDOK")
end)

test("the Loot page: the grid shows the blocks, a recipe block scrolls by itself", function()
    local items = { [100] = { "Green Belt", 2, 20, "INVTYPE_WAIST", 4, 2 } }
    local zone = { { 100, 2 } }
    for i = 1, 12 do
        items[200 + i] = { "Plans: Thing " .. i, 2, 50, "", 9, 4 }
        zone[#zone + 1] = { 200 + i, 2 }
    end
    Fake({ level = 58, items = items })
    local ns = Load()
    journal(ns)
    ns.Data.zone = { DM = zone }
    SlashCmdList.GULLIDUNGEONPREP("dm")
    ns.lootFilter = "mobs"; ns.ShowTab(2); ns.Refresh()
    local p = ns.lootPage
    eq(p.grid:IsShown(), true); eq(p.card:IsShown(), false)
    local leather, recipes = p.grid.boxes[1], p.grid.boxes[2]
    eq(leather.block.kind, "leather"); eq(recipes.block.prof, 4)
    eq(recipes.cells[ns.RECIPE_ROWS] ~= nil and recipes.cells[ns.RECIPE_ROWS + 1] == nil, true, "only RECIPE_ROWS rows")
    eq(recipes.cells[1].loot.item, 201)
    recipes:GetScript("OnMouseWheel")(recipes, -1)
    eq(recipes.cells[1].loot.item, 203, "the wheel scrolls the recipes")
    eq(leather.cells[1].loot.item, 100, "the other blocks stay")
    ns.lootFilter = "mine"; ns.Refresh()
    eq(p.grid.boxes[1].block.kind, nil, "a block per boss")
    ns.lootFilter = "chest"; ns.Refresh()
end)

test("notes on a boss and a quest are kept, trimmed and short", function()
    Fake({})
    local ns = Load()
    ns.SetNote("n639", "  kill adds first  ")
    eq(ns.Note("n639"), "kill adds first")
    ns.SetNote("q168", string.rep("x", 400))
    eq(#ns.Note("q168"), 300)
    ns.SetNote("n639", "")
    eq(ns.Note("n639"), "")
end)

test("the journal window: every tab with and without boss data", function()
    Fake({ level = 20, areas = AREAS, map = { best = 1454, maps = MAPS, pos = { 0.5, 0.5 } } })
    local ns = Load()
    journal(ns)
    SlashCmdList.GULLIDUNGEONPREP("dm")
    for i = 1, 6 do ns.ShowTab(i); ns.Refresh() end
    ns.boss = 644
    ns.ShowTab(1); ns.Refresh()
    ns.selected = "RFC"
    ns.ShowTab(1); ns.Refresh()
    ns.ShowTab(2); ns.Refresh()
    ns.lootFilter = "wish"; ns.Refresh()
end)

test("a level range of one level is one number", function()
    Fake({})
    local ns = Load()
    eq(ns.LevelRange(60, 60), "60")
    eq(ns.LevelRange(55, 60), "55-60")
    eq(ns.LevelRange(nil, 60), "")
end)

test("dungeon pictures: a Forever loading screen first, else ours, then the loading screen, then the journal banner", function()
    Fake({})
    local ns = Load()
    local b = ns.Banners("RFC", 2.6)
    eq(b[1][1], 131862)
    eq(b[2][1], "Interface\\EncounterJournal\\UI-EJ-DUNGEONBUTTON-RagefireChasm")
    _G.EJ_GetInstanceInfo = function(id) if id == 226 then return "Ragefire Chasm", "", 1, 4242 end end
    eq(ns.Banners("RFC")[2][1], 4242)
    _G.EJ_GetInstanceInfo = function() error("no journal") end
    eq(ns.Banners("SFK")[2][1], "Interface\\EncounterJournal\\UI-EJ-DUNGEONBUTTON-ShadowfangKeep")
    _G.EJ_GetInstanceInfo = nil
    local own = ns.Banners("THANES", 2.6)
    eq(#own, 2)
    eq(own[1][1], 7963781)
    eq(own[2][1], "Interface\\AddOns\\Gulli-DungeonPrep\\Banners\\THANES")
    for _, key in ipairs({ "HYJAL", "BARROW", "ONYXIA" }) do
        eq(ns.Banners(key, 2.6)[1][1], "Interface\\AddOns\\Gulli-DungeonPrep\\Banners\\" .. key)
    end
    -- The band keeps the screen's shape and stays inside its picture.
    local function inside(key, aspect, top, bottom, ratio)
        local tc = ns.LoadingCoords(key, aspect)
        eq(tc[1], 0); eq(tc[2], 1)
        assert(tc[3] >= top - 1e-9 and tc[4] <= bottom + 1e-9, key .. " inside the picture")
        assert(math.abs(ratio / (tc[4] - tc[3]) - aspect) < 0.01, key .. " keeps the aspect")
    end
    inside("ZF", 2.6, 0.17, 0.80, 4 / 3)
    inside("BFD", 2.8, 0.17, 0.80, 4 / 3)
    inside("KROLDOK", 2.6, 266 / 1684, 1418 / 1684, 2992 / 1684)
    -- A band wider than the picture shows the whole picture.
    local tall = ns.LoadingCoords("ALCAZ", 1.5)
    assert(math.abs(tall[3] - 266 / 1684) < 1e-9 and math.abs(tall[4] - 1418 / 1684) < 1e-9)
    -- Every dungeon has its loading screen, and ours ships with the addon for Forever's own.
    for _, d in ipairs(ns.Data.dungeons) do
        local key = d[1]
        -- a raid needs no loading screen: its own picture comes first
        assert(ns.LOADING[key] or ns.IsRaid(key), "a loading screen for " .. key)
        assert(ns.ART[key] or ns.OWN_BANNERS[key] or ns.IsRaid(key), "a second picture for " .. key)
        if ns.OWN_BANNERS[key] then
            local f = io.open("Gulli-DungeonPrep/Banners/" .. key .. ".tga", "rb")
            assert(f, "Banners/" .. key .. ".tga is there")
            local head = f:read(18)
            f:close()
            eq(head:byte(3), 2, "an uncompressed TGA")
            eq(head:byte(13) + head:byte(14) * 256, 512)
            eq(head:byte(15) + head:byte(16) * 256, 256)
        end
    end
    eq(#ns.Portraits("THANES"), 0)
    eq(ns.Portraits("ZF")[2], "Interface\\LFGFrame\\LFGIcon-ZulFarak")
    for key in pairs(ns.ART) do assert(ns.ICONS[key], "an icon behind the picture of " .. key) end
end)

test("the journal opens on the contents, the dungeons for the level first; a slash key opens one", function()
    Fake({ level = 20, areas = AREAS, map = { best = 1454, maps = MAPS, pos = { 0.5, 0.5 } } })
    local ns = Load()
    journal(ns)
    ns.Toggle()
    eq(ns.home, true, "the contents first")
    local rows, peek, mode = ns.HomeState()
    eq(mode, "level", "below the top level the order is the level")
    assert(rows[1].head, "a group's head first")
    assert(rows[2].d and rows[2].d.fits, "a dungeon for the level comes first")
    eq(peek, rows[2].d.key, "the title page shows the first dungeon")
    local fold
    for _, r in ipairs(rows) do
        if r.fold then fold = r end
        assert(not (fold and r.d), "the other dungeons are folded into one row")
    end
    assert(fold and fold.n > 0 and not fold.open, "the fold counts them")
    ns.foldOpen = true
    ns.Refresh()
    local n = 0
    for _, r in ipairs((ns.HomeState())) do if r.d then n = n + 1 end end
    eq(n, #ns.Dungeons(20) - 3, "unfolded, every dungeon is listed, the raids not")
    eq(table.concat(ns.SortModes(20), ","), "level,quests", "no Reals below 60, no BiS without My BiS List")
    SlashCmdList.GULLIDUNGEONPREP("dm")
    eq(ns.home, false, "a slash key opens the dungeon")
    eq(ns.selected, "DM")
end)

test("the raids: a tab of their own in the contents, never among the dungeons, no Reals", function()
    Fake({ level = 60, areas = AREAS, map = { best = 1454, maps = MAPS, pos = { 0.5, 0.5 } } })
    local ns = Load()
    for _, key in ipairs({ "HYJAL", "BARROW", "ONYXIA" }) do
        assert(ns.IsRaid(key), key .. " is a raid")
        assert(#ns.Data.boss[key] > 0, key .. " has bosses")
        eq(ns.Reals(key).total, 0, key .. " gives no Reals")
    end
    assert(not ns.IsRaid("UBRS"), "a dungeon is no raid")
    assert(not ns.Suggest(60).raid, "the suggestion is never a raid")
    local all = ns.Dungeons(60)
    for _, mode in ipairs({ "level", "reals", "quests" }) do
        for _, r in ipairs(ns.Contents(all, mode, 60, {}, true)) do
            assert(not (r.d and r.d.raid), "no raid in the order " .. mode)
        end
    end
    local keys = {}
    for _, r in ipairs(ns.Contents(all, "raids", 60, {}, false)) do
        if r.d then keys[#keys + 1] = r.d.key; assert(r.d.raid, "only raids on their tab") end
        assert(not r.fold, "nothing folded on the raids' tab")
    end
    eq(#keys, 3, "the three raids")
    eq(ns.Contents(all, "raids", 60, {})[1].head, ns.L.G_RAIDS)
    eq(table.concat(ns.Shelves(), ","), "dungeons,raids", "two shelves while the data has raids")
    eq(ns.Shelf(), "dungeons", "the dungeons' shelf at first")
    ns.SetSort("level")
    ns.SetShelf("raids")
    eq(ns.Shelf(), "raids", "the raids' shelf can be picked")
    eq(ns.SortMode(60), "raids", "the raids open by their size")
    for _, r in ipairs(ns.Contents(all, ns.SortMode(60), 60, {}, true, "raids")) do
        assert(not r.d or r.d.raid, "only raids on the raids' shelf")
    end
    eq(ns.db.sort, "level", "the dungeons keep their own order")
    ns.SetShelf("dungeons")
    eq(ns.SortMode(60), "level", "back on the dungeons' shelf, their order")
    local d
    for _, x in ipairs(all) do if x.key == "ONYXIA" then d = x end end
    local page = ns.TitlePage(d, 60, "raids")
    eq(page.chips[1].key, "players")
    eq(page.chips[1].value, "40", "Onyxia takes forty")
    eq(page.block.kind, "bosses", "the title page lists the bosses")
end)

test("the contents: a click chooses a dungeon, a click on the chosen one opens it; the mouse alone changes nothing", function()
    Fake({ level = 20, areas = AREAS, map = { best = 1454, maps = MAPS, pos = { 0.5, 0.5 } } })
    local ns = Load()
    journal(ns)
    ns.Toggle()
    local first, other
    for _, r in ipairs(ns.HomeRows()) do
        if r.item and r.item.d and r:IsShown() then
            if not first then first = r elseif not other then other = r end
        end
    end
    assert(first and other, "two dungeons are listed")
    local _, peek = ns.HomeState()
    eq(peek, first.item.d.key, "the first dungeon is chosen when the journal opens")
    other.click:GetScript("OnEnter")(other.click)
    eq(select(2, ns.HomeState()), first.item.d.key, "pointing at a row does not choose it")
    -- our own drawings get the darker edges in a tile, the game's pictures do not
    for _, r in ipairs(ns.HomeRows()) do
        if r.item and r.item.d and r:IsShown() then
            local pic = ns.Banners(r.item.d.key, 2)[1]
            local own = pic and type(pic[1]) == "string" and pic[1]:find("\\Banners\\", 1, true) ~= nil
            eq(r.veil:IsShown(), own and true or false, r.item.d.key .. " vignette")
        end
    end
    other.click:GetScript("OnClick")(other.click)
    eq(select(2, ns.HomeState()), other.item.d.key, "a click chooses it")
    eq(ns.home, true, "and the contents stay")
    other.click:GetScript("OnClick")(other.click)
    eq(ns.home, false, "a click on the chosen dungeon opens it")
    eq(ns.selected, other.item.d.key)
    -- the orders are bookmarks of the book
    ns.home = true
    ns.Refresh()
    if ns.IsBook() then
        assert(ns.BookSort(1) and ns.BookSort(1).on, "the picked order's bookmark is pulled out")
        assert(ns.BookSort(2) and not ns.BookSort(2).on)
        ns.BookSort(2):GetScript("OnClick")(ns.BookSort(2))
        eq(select(3, ns.HomeState()), "quests", "a click on a bookmark picks its order")
        assert(ns.BookSort(2).on and not ns.BookSort(1).on)
    end
end)

test("Reals: only the bosses Wowhead lists, in the Real dungeons; a looted boss is taken until the reset", function()
    Fake({ level = 60, guid = "Player-1-AAAA" })
    C_DateAndTime = { GetSecondsUntilDailyReset = function() return 3600 end }
    local ns = Load()
    ns.Toggle()
    eq(ns.SortMode(60), "reals", "at the top level the contents open by Reals")
    for key in pairs(ns.Data.boss) do
        local r = ns.Reals(key)
        eq(r.total > 0, ns.REAL_DUNGEONS[key] == true, "Reals only in the Real dungeons: " .. key)
        for _, b in ipairs(r.bosses) do
            local listed = ns.REAL_BOSSES[b.npc]
            for _, a in ipairs(ns.Data.also[b.npc] or {}) do listed = listed or ns.REAL_BOSSES[a[1]] end
            assert(listed, key .. ": " .. b.name .. " is not on the list")
        end
    end
    -- what Wowhead and Method agree on, whatever the level
    local function gives(key, npc)
        for _, b in ipairs(ns.Data.boss[key]) do if b[1] == npc then return ns.RealBoss(key, b) end end
        error("no " .. npc .. " in " .. key)
    end
    eq(gives("ST", 8580), true, "Atal'alarion, level 50, gives one")
    eq(gives("ST", 5711), false, "Ogom gives none")
    eq(gives("BRD", 9018), false, "High Interrogator Gerstahn gives none")
    eq(gives("BRD", 8929), false, "Princess Moira gives none")
    eq(gives("BRD", 9019), true, "Thaurissan gives")
    eq(gives("DMN", 14326), false, "the Gordok guards give none")
    eq(gives("DMN", 11501), true, "King Gordok gives")
    eq(gives("UBRS", 10264), false, "Solakar Flamewreath gives none")
    eq(gives("SHAPERS", 262081), true, "Bolt gives one since the hotfix of 2026-12-15")
    eq(gives("SHAPERS", 272561), true, "Vitrix gives one since the hotfix of 2026-12-15")
    eq(gives("SHAPERS", 253214), true, "Izha'Rel and Tor'Rel give one")
    eq(ns.NoteReal(261811), true, "Tor'Rel's corpse gives his pair's")
    eq(ns.RealTaken(253214), true, "noted under the pair's entry")
    eq(ns.RealBoss("ZF", { 1, "x", "", 60, 60, 0, 0 }), false, "not in Zul'Farrak, whatever the level")
    eq(ns.RealBoss("BRD", { 1, "x", "", 55, 55, 0, 1 }), false, "a rare gives none")
    -- a looted boss
    local brd = ns.Reals("BRD")
    local npc = brd.bosses[1].npc
    eq(ns.NoteReal(npc), true)
    eq(ns.Reals("BRD").left, brd.total - 1, "one less to take")
    eq(ns.RealTaken(npc), true)
    local rows = ns.Contents(ns.Dungeons(60), "reals", 60, {})
    assert(rows[1].head and rows[2].d, "the dungeons with Reals left first")
    for i = 3, #rows do
        if rows[i].d and rows[i - 1].d then assert(rows[i - 1].n >= rows[i].n or rows[i].n == 0, "the most Reals left first") end
    end
    local folded
    for _, r in ipairs(rows) do if r.fold then folded = r end end
    eq(folded.n, #ns.Dungeons(60) - 12 - 3, "the dungeons without Reals are folded (the raids are on their own tab)")
    -- another character has its own notes
    UnitGUID = function() return "Player-1-BBBB" end
    eq(ns.RealTaken(npc), false, "another character did not take it")
    UnitGUID = function() return "Player-1-AAAA" end
    -- after the reset it is there again
    local t = time() + 4000
    local real = time
    time = function() return t end
    eq(ns.RealTaken(npc), false, "after the daily reset")
    time = real
    -- below the top level nothing is noted
    UnitLevel = function() return 59 end
    eq(ns.NoteReal(brd.bosses[2].npc), false)
end)

test("boss groups: one row with faces for the arena, the temple's trolls and Scholomance's ring; their Reals", function()
    Fake({ level = 60, guid = "Player-1-AAAA" })
    C_DateAndTime = { GetSecondsUntilDailyReset = function() return 3600 end }
    local ns = Load()
    ns.Toggle()
    local function row(key, group)
        ns.selected = key
        local found, names = nil, {}
        for _, it in ipairs(ns.BossItems(ns.Bosses(key))) do
            if it.b then names[it.b.name] = true end
            if it.group and it.b.group.key == group then found = it end
        end
        return found, names
    end
    -- Blackrock Depths: Grimstone only talks, the six of the arena are one row
    local law, names = row("BRD", "LAW")
    eq(names["High Justice Grimstone"], nil, "Grimstone is no boss")
    eq(#law.group, 6, "six faces")
    eq(law.b.name, "Anub'shiah", "the row stands for its first boss")
    eq(names["Eviscerator"], nil, "the others have no row of their own")
    eq(ns.GroupName(law.b.group), ns.L.GROUP_LAW)
    local n = {}
    for _, b in ipairs(ns.Bosses("BRD")) do if b.group then n[b.n] = true end end
    local places = 0
    for _ in pairs(n) do places = places + 1 end
    eq(places, 1, "the arena is one place in the order")
    -- the arena gives no Real (Method lists its six at 0, owner 2026-12-01)
    local each = 0
    for _, b in ipairs(ns.Data.boss.BRD) do if ns.RealBoss("BRD", b) then each = each + 1 end end
    local r = ns.Reals("BRD")
    eq(r.total, each + 1, "one a boss; Thaurissan gives two")
    for _, b in ipairs(law.group) do eq(ns.NoteReal(b.npc), false, b.name .. " gives none") end
    eq(ns.Reals("BRD").got, 0)
    for _, b in ipairs(ns.Reals("BRD").bosses) do eq(b.group, nil, "no arena line among the Reals") end
    -- Scholomance: grouped the same way, but each gives its own
    local ring = row("SCHOLO", "VIEWING")
    eq(#ring.group, 6)
    local sch = ns.Reals("SCHOLO")
    local own = 0
    for _, b in ipairs(sch.bosses) do if ns.BossGroup(b.npc) then own = own + 1 end end
    eq(own, 6, "a Real each")
    -- the Sunken Temple: the six trolls share a row and a loot table and give no Real
    local trolls = row("ST", "DEFENDERS")
    eq(#trolls.group, 6)
    for _, b in ipairs(trolls.group) do
        eq(#b.loot, #trolls.group[1].loot, b.name .. " has the same loot")
        eq(ns.NoteReal(b.npc), false, b.name .. " gives no Real")
    end
    for _, b in ipairs(ns.Reals("ST").bosses) do eq(ns.BossGroup(b.npc), nil, "no troll among the temple's Reals") end
    -- the dragons are two entries of two names; the second dragon counts for its entry
    local _, st = row("ST", "DEFENDERS")
    assert(st["Dreamscythe and Weaver"] and st["Hazzas and Morphaz"], "two pairs")
    eq(st["Weaver"], nil); eq(st["Morphaz"], nil)
    eq(ns.BossMain(5719), 5722); eq(ns.BossMain(5722), 5722)
    local before = ns.Reals("ST").got
    eq(ns.NoteReal(5719), true, "Morphaz is 52: his own Real")
    eq(ns.Reals("ST").got, before + 1)
    eq(ns.NoteReal(5720), false, "Weaver is 51: none")
    -- the order of the temple: the pit, the balcony, Jammal'an, the dragons, Eranikus last
    local order = {}
    for i, b in ipairs(ns.Bosses("ST")) do order[b.npc] = i end
    assert(order[5713] < order[8580] and order[8580] < order[5710] and order[5710] < order[5721]
        and order[5721] < order[5722] and order[5722] < order[8443] and order[8443] < order[5709], "the temple's order")
    -- the Shade, the Spawns and the Avatar of Hakkar are one boss
    eq(st["Shade of Hakkar"], nil); eq(st["Spawn of Hakkar"], nil)
    assert(st["Avatar of Hakkar"], "the Avatar stays")
    eq(ns.BossMain(8440), 8443); eq(ns.BossMain(5708), 8443)
    eq(ns.NoteReal(8440), true, "the Shade's corpse gives the Avatar's Real")
    eq(ns.NoteReal(8443), true, "the Avatar's corpse too (AllTheThings)")
    eq(ns.NoteReal(10813), true, "Balnazzar's corpse notes Dathrohan's entry")
    eq(ns.RealTaken(10812), true)
    -- the trolls borrow a model, so their row and faces are not empty
    for _, b in ipairs(trolls.group) do assert(b.display and b.display > 0, b.name .. " has a model") end
    -- the Real mark of a row: what is left today
    eq(ns.RealMark("ST", { 5713, 5715 }), nil, "the trolls have none")
    eq(ns.RealMark("BRD", { 9031, 9029, 9027, 9028, 9032, 9030 }), nil, "the arena has none")
    local hm = ns.RealMark("ST", { 5722 })
    eq(hm.total, 1); eq(hm.left, 0, "the pair gives one, Morphaz's, taken above")
    eq(ns.NoteReal(5722), false, "Hazzas gives none of his own")
    -- the last bosses that give more than one coin
    local tm = ns.RealMark("BRD", { 9019 })
    eq(tm.total, 2, "Thaurissan gives two")
    eq(ns.RealMark("DMN", { 11501 }).total, 3, "King Gordok three")
    eq(ns.NoteReal(9019), true)
    eq(ns.RealMark("BRD", { 9019 }).left, 0, "both taken with his corpse")
    local vm = ns.RealMark("SCHOLO", { 10502, 10504, 10507, 10901, 11261, 10505 })
    eq(vm.total, 6); eq(vm.left, 6)
    local lvl = UnitLevel
    UnitLevel = function() return 59 end
    eq(ns.RealMark("SCHOLO", { 10502 }), nil, "below 60 no mark")
    UnitLevel = lvl
    -- the map: one stop for the arena and one for the balcony, a kill of any of them marks it
    local stops = {}
    for _, s in ipairs(ns.Data.map.ST.stops) do stops[s[5]] = true end
    assert(stops[5713] and stops[5721] and stops[5722] and not stops[5720] and not stops[5719], "the temple's stops")
    eq(ns.NoteRunKill(9030), true, "Ok'thor stands for the arena's stop")
    eq(ns.Run("BRD").killed[9031], true)
    eq(ns.NoteRunKill(5719), true)
    eq(ns.Run("ST").killed[5722], true, "Morphaz stands for his pair")
end)

test("My BiS: the dungeons by the wanted items they drop, the top picks first; nothing without My BiS List", function()
    Fake({ level = 60 })
    local ns = Load()
    ns.Toggle()
    eq(ns.HasBis(), false)
    eq(next(ns.BisByDungeon().by), nil, "nothing without the list")
    local function drop(key, n) local b = ns.Data.boss[key][n]; return b[9][1][1], b[1] end
    local a, boss = drop("BRD", 1)
    local b2 = drop("STRATL", 1)
    local c = drop("STRATL", 2)
    GulliMyBisList = { api = 1, ListName = function() return "My list" end,
        Wants = function(opts) assert(opts and opts.level, "the list of the level's stage"); return { { item = a, slot = "HEAD", slotName = "Head", rank = 1 },
                                    { item = b2, slot = "NECK", slotName = "Neck", rank = 3 },
                                    { item = c, slot = "RING1", slotName = "Ring", rank = 2 },
                                    { item = 1, slot = "X", slotName = "X", rank = 1 } } end }
    ns.BisStale()
    eq(ns.HasBis(), true)
    eq(table.concat(ns.SortModes(60), ","), "reals,bis,level,quests", "at the top level Reals and My BiS first, the quests last")
    eq(table.concat(ns.SortModes(40), ","), "level,quests,bis", "while levelling the level, the quests, then My BiS")
    local by = ns.BisByDungeon()
    eq(by.name, "My list")
    eq(#by.by.BRD, 1)
    eq(by.by.BRD[1].npc, boss, "the boss that drops it")
    eq(#by.by.STRATL, 2)
    eq(by.by.STRATL[1].rank, 2, "the better place first")
    local rows = ns.Contents(ns.Dungeons(60), "bis", 60, {})
    eq(rows[2].d.key, "BRD", "a first pick beats two lower ones")
    eq(rows[3].d.key, "STRATL")
    eq(rows[3].metric, "2")
    ns.SetSort("bis")
    local _, _, mode = ns.HomeState()
    eq(mode, "bis", "the pick is kept")
    eq(ns.db.sort, "bis")
    local page = ns.TitlePage(rows[2].d, 60, "bis", {})
    eq(page.block.kind, "bis")
    eq(page.block.rows[1].item, a)
    -- a dungeon with nothing from the list shows its Reals instead, never an empty page
    local other
    for _, d in ipairs(ns.Dungeons(60)) do if d.key == "SCHOLO" then other = d end end
    eq(ns.TitlePage(other, 60, "bis", {}).block.kind, "reals")
    -- a broken list never breaks the journal
    GulliMyBisList.Wants = function() error("boom") end
    ns.BisStale()
    eq(next(ns.BisByDungeon().by), nil)
    GulliMyBisList = nil
end)

test("My BiS in the raids: the raid lists count there, a tier 1 piece counts at the boss of its token", function()
    Fake({ level = 60 })
    local ns = Load()
    ns.Toggle()
    local function drop(key, n) local b = ns.Data.boss[key][n]; return b[9][1][1], b[1] end
    local dungeonItem = drop("BRD", 1)
    local raidItem, raidBoss = drop("HYJAL", 1)
    local onyxia
    for _, b in ipairs(ns.Data.boss.ONYXIA) do if b[2] == "Onyxia" then onyxia = b[1] end end
    local asked
    GulliMyBisList = { api = 1, Wants = function(opts)
        asked = opts
        return { { item = raidItem, slot = "neck", slotName = "Neck", rank = 1, raid = true, stage = "T1" },
                 { item = dungeonItem, slot = "head", slotName = "Head", rank = 2, raid = true, stage = "T1" },
                 { item = 280455, slot = "head", slotName = "Head", rank = 1, raid = true, stage = "T1", token = 279031 } }
    end }
    ns.BisStale()
    local by = ns.BisByDungeon()
    eq(asked.raids, true, "the raid lists are asked for")
    eq(by.by.BRD, nil, "an item of a raid list alone does not count in a dungeon")
    local hyjal = by.by.HYJAL or {}
    eq(hyjal[1] and hyjal[1].item, raidItem, "a raid list's item counts in its raid")
    eq(hyjal[1].npc, raidBoss)
    local ony = by.by.ONYXIA or {}
    eq(ony[1] and ony[1].item, 280455, "the tier 1 helm shows as itself")
    eq(ony[1].npc, onyxia, "at the boss that drops its token")
    eq(ony[1].token, 279031)
    assert(ony[1].pct > 0, "with the token's chance")
    eq(ns.BisUpgrade(279031), true, "the token is marked as an upgrade")
    local page = ns.TitlePage({ key = "ONYXIA", raid = 40, name = "Onyxia's Lair" }, 60, "bis", {})
    eq(page.block.kind, "bis")
    eq(page.block.rows[1].item, 280455)
    -- the run tracker's badge too
    local found
    for _, e in ipairs(ns.RunBisOf(onyxia) or {}) do if e.item == 280455 then found = true end end
    assert(found, "the run tracker counts the token's piece")
    for _, e in ipairs(ns.RunBisOf(ns.Data.boss.BRD[1][1]) or {}) do
        assert(e.item ~= dungeonItem, "a raid list's item never counts in a dungeon's run")
    end
    GulliMyBisList = nil
    ns.BisStale()
end)

test("the shelves: dungeons and raids are bookmarks on the book's left edge, the picked one sticks out", function()
    Fake({ level = 60 })
    local ns = Load()
    ns.Toggle()
    local d, r = ns.BookShelf(1), ns.BookShelf(2)
    assert(d and r, "a bookmark per shelf")
    assert(d:IsShown() and r:IsShown(), "both show on the contents")
    eq(d.text:GetText(), ns.L.SHELF_DUNGEONS)
    assert(d.on and not r.on, "the dungeons' shelf at first")
    r:GetScript("OnClick")(r)
    eq(ns.Shelf(), "raids")
    local rows, _, mode, shelf = ns.HomeState()
    eq(shelf, "raids")
    eq(mode, "raids", "the raids by their size")
    for _, row in ipairs(rows) do assert(not row.d or row.d.raid, "only raids listed") end
    assert(r.on and not d.on, "the raids' bookmark is pulled out now")
    ns.home, ns.selected = false, "HYJAL"
    ns.Refresh()
    assert(not r:IsShown(), "inside a raid's pages the shelves go")
end)

test("inside a raid: no Quests and no Chains tabs, the way back goes to all raids", function()
    Fake({ level = 60 })
    local ns = Load()
    ns.Toggle()
    ns.home, ns.selected = false, "BRD"
    ns.Refresh()
    ns.ShowTab(3)
    eq(ns.TabNow(), 3)
    assert(ns.BookTab(3):IsShown() and ns.BookTab(4):IsShown(), "a dungeon has quests and chains")
    ns.selected = "HYJAL"
    ns.Refresh()
    eq(ns.TabNow(), 1, "the quests' tab gave way to the bosses")
    assert(not ns.BookTab(3):IsShown() and not ns.BookTab(4):IsShown(), "a raid has no quests or chains tabs")
    assert(ns.BookTab(5):IsShown(), "the map stays")
    assert(ns.BookTab(5).on == false and ns.BookTab(1).on, "the bosses are open")
    ns.selected = "BRD"
    ns.Refresh()
    assert(ns.BookTab(3):IsShown() and ns.BookTab(4):IsShown(), "back in a dungeon they come back")
end)

test("standing alone the journal is a book; in the hub the same pages without the cover", function()
    Fake({ level = 60 })
    local ns = Load()
    eq(ns.IsBook(), false, "no cover before the window opens")
    ns.Toggle()
    eq(ns.IsBook(), true)
    local f = ns.Window()
    assert(not f.close:IsShown(), "the cover's stud closes it")
    local insets = {}
    rawset(f, "SetClampRectInsets", function(_, l, r, t, b) insets = { l, r, t, b } end)
    ns.home, ns.selected = false, "BRD"
    ns.Refresh()
    eq(ns.IsBook(), true)
    eq(insets[1], -ns.BOOK.left, "alone the cover may not leave the screen")
    eq(ns.bookOrnate, true, "the book wears its painted frames")
    -- the page tabs are bookmarks, one colour each; the open one stands higher
    local tabs = {}
    for i = 1, #ns.BOOK_RIBBONS do tabs[i] = ns.BookTab(i) end
    eq(#tabs, 7, "a bookmark per page tab")
    local open, shut
    for _, t in ipairs(tabs) do if t.on then open = t else shut = t end end
    assert(open and shut, "one bookmark is the open page's")
    assert(ns.RIBBON_OPEN_H > ns.RIBBON_H, "the open page's bookmark is pulled out")
    -- in the hub
    local host = CreateFrame("Frame", nil, UIParent)
    f:Dock(host, {})
    ns.Refresh()
    eq(ns.IsBook(), false, "no cover inside the hub")
    eq(ns.bookOrnate, false, "and none of the book's painted ornaments")
    eq(insets[1], 0, "in the hub the cover's room no longer counts at the screen's edge")
    eq(insets[2], 0)
    f:Undock()
    f:Show()
    eq(ns.IsBook(), true, "and a book again on its own")
end)

test("a quest card lists its chain's steps under each other; a single quest has none", function()
    Fake({ level = 20, areas = AREAS, map = { best = 1454, maps = MAPS, pos = { 0.5, 0.5 } } })
    local ns = Load()
    journal(ns)
    ns.Toggle()
    local steps = ns.CardSteps({ quest = { id = 166 } })
    assert(steps and #steps == 7, "The Defias Brotherhood has seven steps")
    eq(steps[1].n, 1)
    assert(steps[7].this, "the card's own quest is marked")
    eq(ns.CardSteps({ quest = { id = 999999 } }), nil, "no chain, no steps")
    -- The quest list draws the cards with their steps.
    SlashCmdList.GULLIDUNGEONPREP("dm")
    ns.filter = "all"
    ns.Refresh()
end)

test("a quest started by an item that drops in the dungeon belongs to it (Krol'dok Moulding)", function()
    Fake({})
    local ns = Load()
    local function has(key, id)
        for _, x in ipairs(ns.Data.byDungeon[key]) do if x == id then return true end end
    end
    assert(has("KROLDOK", 94973), "the Horde Krol'dok Moulding, from Tunk's drop")
    assert(has("KROLDOK", 94980), "the Alliance one")
    eq(table.concat(ns.Data.chain[94973], ","), "94973,94974")
end)

test("AllTheThings fills the gaps: its dungeon quests join, its faction wins for Forever quests", function()
    Fake({ level = 15, raceID = 2, faction = "Horde", className = "WARRIOR" })
    local ns = Load()
    local q = ns.Quests("THANES", 15)
    eq(ids(q.take), "96395,96403", "a Horde player gets An Ancient Grudge and Important Heirlooms")
    eq(ns.Data.quest[96403][11], "", "Important Heirlooms is for both factions")
    eq(ns.Data.quest[96403][4], 0)
    local function has(key, id)
        for _, x in ipairs(ns.Data.byDungeon[key]) do if x == id then return true end end
    end
    assert(has("KROLDOK", 94969), "Krol'dok No More!, which only ATT ties to the dungeon")
    assert(has("ALCAZ", 96376), "State Secrets")
    assert(not has("GNOMER", 2951), "a Sparklematic exchange stays out")
end)

test("a raid shows its own quests too with Chains only on: its pages have no switch for it", function()
    Fake({ level = 60, raceID = 2, faction = "Horde", className = "WARRIOR" })
    local ns = Load()
    eq(ns.Get("mainOnly"), true, "on by default")
    for key, id in pairs({ BARROW = 97267, HYJAL = 93314 }) do
        assert(ns.MainSet(key) and not ns.MainSet(key)[id], key .. ": no levelling chain")
        eq(ns.ShownSet(key), nil, key .. ": every quest shows")
        local q, found = ns.Quests(key, 60), false
        eq(q.more, 0, key .. ": nothing is left out")
        for _, list in ipairs({ q.log, q.take, q.later }) do
            for _, e in ipairs(list) do
                for _, step in ipairs(e.members or { e.id }) do if step == id then found = true end end
            end
        end
        assert(found, key .. ": " .. id .. " is listed")
    end
end)

test("Secret of the Barrow Deeps: one chain from the raid, with its reward and its tips", function()
    local function chain(done)
        Fake({ level = 60, raceID = 2, faction = "Horde", className = "WARRIOR", done = done })
        local ns = Load()
        local q = ns.Quests("BARROW", 60)
        for _, e in ipairs(q.take) do
            for _, step in ipairs(e.members or {}) do
                if step == 97252 then return ns, e.id end
            end
        end
        return ns
    end
    local ns, id = chain({})
    eq(id, 96265, "the gemstone starts it")
    local d = ns.Data
    eq(d.reward[97252][1], 277136, "Brooch of the Wardens")
    assert(d.tips[96265].t and d.tips[96266].d, "where the shards and the filigree come from")
    ns, id = chain({ [96265] = true })
    eq(id, 96266, "then Thera Duskwhisper's list")
end)

test("the tier 1 token quests are for both factions, A Kingly Tribute in Dire Maul North", function()
    local QUESTS = { UBRS = { 98969, 98970, 98974 }, DMW = { 99008, 99010, 99015 }, DMN = { 99027, 99030, 99033 },
        SCHOLO = { 99036, 99039, 99042 }, SHAPERS = { 99019, 99020, 99025 } }
    for _, who in ipairs({ { "Alliance", 1, "WARRIOR", 99027 }, { "Horde", 2, "WARRIOR", 99027 },
        { "Alliance", 1, "PRIEST", 99030, 5 }, { "Horde", 8, "MAGE", 99033, 8 } }) do
        Fake({ level = 60, raceID = who[2], faction = who[1], className = who[3], classID = who[5] })
        local ns = Load()
        for key, list in pairs(QUESTS) do
            local n = 0
            for _, e in ipairs(ns.Quests(key, 60).take) do
                for _, id in ipairs(list) do
                    if e.id == id then
                        n = n + 1
                        if key == "DMN" then eq(id, who[4], who[3] .. " gets the quest of its own token") end
                    end
                end
            end
            eq(n, 1, who[1] .. " " .. who[3] .. " gets one token quest in " .. key)
        end
        eq(ns.Data.inside.DMN[who[4]], "d", "only its work is inside: the Gordok Tribute chest")
        for _, id in ipairs(ns.Data.byDungeon.DMW) do assert(id ~= who[4], "not in Dire Maul West") end
    end
end)

test("State Secrets waits for the Document Box of More Valuable Than Gold (ATT's sourceQuest)", function()
    Fake({ level = 52, raceID = 2, faction = "Horde", className = "PRIEST" })
    local ns = Load()
    local d = ns.Data.quest
    eq(table.concat(d[96376][9], ","), "96337", "the Horde copy needs More Valuable Than Gold")
    eq(table.concat(d[96377][9], ","), "96337", "the Alliance copy too")
    eq(table.concat(d[96376][10], ","), "96377,96379", "the Steamwheedle and Alliance copies close it")
    eq(d[96335][6], "Mason Connery", "The Man in the Iron Chains: Mason Connery in the prison")
    eq(d[96335][3], 48, "ATT's level where QuestieDB has none")
    assert(ns.Data.inside.ALCAZ[96335]:find("t"), "taken inside the dungeon")
    eq(table.concat(d[95284][9], ","), "95283", "The Elite of the Elite after The Missing Kor'kron (ATT zone file)")
    local q = ns.Quests("ALCAZ", 52)
    local found
    for _, l in ipairs({ "log", "take", "later" }) do
        for _, e in ipairs(q[l]) do
            if e.id == 96376 then error("State Secrets is its own card: " .. l) end
            if e.head and e.head.id == 96376 then found = { list = l, e = e } end
        end
    end
    assert(found, "the Mason Connery steps and State Secrets are one card")
    eq(found.e.id, 96335, "the step to do now: The Man in the Iron Chains")
    eq(#found.e.members, 3)
    -- With the Document Box quest done, Nazgrel offers it.
    Fake({ level = 52, raceID = 2, faction = "Horde", className = "PRIEST", done = { [96335] = true, [96337] = true } })
    ns = Load()
    q = ns.Quests("ALCAZ", 52)
    local take
    for _, e in ipairs(q.take) do if e.id == 96376 then take = e end end
    assert(take, "can take State Secrets once More Valuable Than Gold is done")
    -- Before that, its own page says what it waits for.
    Fake({ level = 52, raceID = 2, faction = "Horde", className = "PRIEST" })
    ns = Load()
    local e = ns.Quest(96376, 53)
    eq(e.state, "later")
    eq(e.need and e.need.id, 96337)
end)

test("levelling chains: a quest the guides leave out comes in by hand (D.main, MAIN_EXTRA)", function()
    Fake({ level = 50, raceID = 2, faction = "Horde", className = "WARRIOR" })
    local ns = Load()
    eq(ns.Get("mainOnly"), true, "on by default")
    assert(ns.MainSet("MARA")[93404], "Rot and Regret is shown with Chains only")
    for key, ids in pairs({ RFD = { 93604 }, EXCAVATION = { 95737 }, KROLDOK = { 94969 },
        BLACKMAW = { 92065, 99187 }, DALARAN = { 92459, 97287 } }) do
        for _, id in ipairs(ids) do assert(ns.MainSet(key)[id], key .. ": " .. id .. " is a chain") end
    end
    local seen
    for _, l in ipairs({ "log", "take", "later", "hidden" }) do
        for _, x in ipairs(ns.Quests("MARA", 50)[l]) do
            if x.id == 93404 then seen = true end
            for _, m in ipairs(x.members or {}) do if m == 93404 then seen = true end end
        end
    end
    assert(seen, "Rot and Regret is in the Maraudon list")
end)

test("class quests: every class sees its own Sunken Temple quest with Chains only, and no other class's", function()
    -- classID -> its class quest of the temple (the guide leaves them to class guides).
    local ST = { [1] = 8425, [2] = 8418, [3] = 8232, [4] = 8236, [5] = 8257, [7] = 8413, [8] = 8253,
                 [9] = 8422, [11] = 9053 }
    local FILE = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", nil, "SHAMAN", "MAGE", "WARLOCK", nil, "DRUID" }
    for classID, id in pairs(ST) do
        Fake({ level = 52, raceID = 1, faction = "Alliance", classID = classID, className = FILE[classID] })
        local ns = Load()
        -- A quest for one faction only is checked on that faction.
        local side = ns.Data.quest[id][11]
        if side == "H" then
            Fake({ level = 52, raceID = 2, faction = "Horde", classID = classID, className = FILE[classID] })
            ns = Load()
        end
        eq(ns.Get("mainOnly"), true)
        assert(ns.MainSet("ST")[id], "a chain of the temple: " .. id)
        local seen = {}
        for _, l in ipairs({ "log", "take", "later", "hidden" }) do
            for _, x in ipairs(ns.Quests("ST", 52)[l]) do
                seen[x.id] = x
                for _, m in ipairs(x.members or {}) do seen[m] = x end
            end
        end
        assert(seen[id], FILE[classID] .. " sees " .. id)
        eq(seen[id].class, true, "marked as a class quest")
        for other, oid in pairs(ST) do
            if other ~= classID then assert(not seen[oid], FILE[classID] .. " does not see " .. oid) end
        end
    end
    -- Every class quest a dungeon lists is a chain of it, but the tier 0.5 set exchanges are not.
    Fake({ level = 60, raceID = 1, faction = "Alliance" })
    local ns = Load()
    for _, id in ipairs({ 1956, 80411, 82084, 81790, 7581, 7631, 7643, 7629, 7647, 8258, 97169, 7642 }) do
        local found
        for key in pairs(ns.Data.main) do if ns.MainSet(key)[id] then found = true end end
        assert(found, "a chain: " .. id)
    end
    for _, id in ipairs({ 8907, 8926, 8999, 8951, 97179 }) do
        for key in pairs(ns.Data.main) do assert(not ns.MainSet(key)[id], "a set exchange: " .. id) end
    end
    -- The Alliance Darkreaver Menace has its class from Wowhead (QuestieDB gives none).
    eq(ns.Data.quest[97169][5], 64, "shaman only")
end)

test("the tier 0.5 set: hidden while levelling, its own folded list at the top level", function()
    local function ids(q)
        local t = {}
        for _, l in ipairs({ q.log, q.take, q.later, q.hidden, q.finished }) do
            for _, x in ipairs(l) do
                t[x.id] = x
                for _, m in ipairs(x.members or {}) do t[m] = x end
            end
        end
        return t
    end
    for _, mainOnly in ipairs({ true, false }) do
        Fake({ level = 59, raceID = 1, faction = "Alliance", classID = 1, className = "WARRIOR" })
        local ns = Load()
        ns.Set("mainOnly", mainOnly)
        local setOf = ns.SetSet("STRATU")
        assert(setOf[84170], "Just Compensation is in the set chain")
        -- WoW Forever's own hand-ins: the chain takes the quest before of its own class and side.
        eq(ns.Data.chain[84170][1], 84154, "the warrior's An Earnest Proposition starts it")
        eq(ns.Data.chain[84178][2], 8923, "the Horde chain goes through Mokvar's A Supernatural Device")
        assert(not ns.Data.quest[8937], "the Era quest WoW Forever replaced is gone")
        local q = ns.Quests("STRATU", 59)
        for id in pairs(ids(q)) do assert(not setOf[id], "no set quest while levelling: " .. id) end
        eq(#q.set.take + #q.set.later + #q.set.log, 0, "no set list below the top level")
        local before = ns.Quests("STRATU", 60)
        for id in pairs(ids(before)) do assert(not setOf[id], "never in the normal lists: " .. id) end
        local set = ids(before.set)
        local n = 0
        for id, x in pairs(set) do
            n = n + 1
            assert(setOf[id], "only set quests: " .. id)
            eq(x.set, true)
        end
        assert(n > 0, "the set list at the top level")
        -- Only the warrior's own pieces.
        for id in pairs(set) do
            local mask = ns.Data.quest[id][5]
            assert(mask == 0 or mask % 2 == 1, "a warrior quest: " .. id)
        end
        eq(ns.Counts("STRATU", 60).take, #before.take, "the counts leave the set out")
    end
end)

test("Ever After: WoW Forever's hidden quest in Blackrock Depths, inside, with its way there", function()
    Fake({ level = 50, raceID = 2, faction = "Horde", className = "WARRIOR" })
    local ns = Load()
    eq(ns.Get("mainOnly"), true)
    assert(ns.MainSet("BRD")[82062], "among the chains of Blackrock Depths")
    local found
    for _, x in ipairs(ns.Quests("BRD", 50).take) do if x.id == 82062 then found = x end end
    assert(found, "to take at level 50, for both factions")
    eq(found.who, "Rugged Traveler")
    local inside = ns.Inside("BRD", 82062)
    assert(inside.take and inside.turnin, "taken and handed in inside the dungeon")
    assert(ns.Data.tips[82062] and ns.Data.tips[82062].t, "the way to the ledge")
end)

test("Lost Thunderbrew Recipe: its work is in the Grim Guzzler, with the way to Hurley", function()
    Fake({ level = 55, raceID = 2, faction = "Horde", className = "WARRIOR", done = { [4133] = true } })
    local ns = Load()
    -- Hurley and his cronies have no spawns in the data: NPCS places them in the dungeon.
    for _, id in ipairs({ 4134, 4126 }) do
        assert(ns.Inside("BRD", id).work, id .. ": the recipe drops inside Blackrock Depths")
        assert(ns.Data.tips[id] and ns.Data.tips[id].d, id .. ": the kegs and Hurley")
    end
    -- INSIDE_WORK: work the data cannot place, marked by hand.
    assert(ns.Inside("UBRS", 4735).work, "Egg Collection in the Rookery")
    assert(ns.Inside("ST", 3528).work, "The God Hakkar at the altar")
    assert(ns.Inside("ZF", 2770).work, "Gahz'rilla, summoned at the pool")
end)

test("Grark Lorkrub waits for KILL ON SIGHT: High Ranking Dark Iron Officials", function()
    local function find(q, id)
        for _, list in ipairs({ q.log, q.take, q.later }) do
            for _, x in ipairs(list) do
                if x.id == id then return x end
            end
        end
    end
    Fake({ level = 56, raceID = 2, faction = "Horde", className = "WARRIOR", done = { [4081] = true } })
    local ns = Load()
    -- ATT's quest before (QuestieDB has none); a breadcrumb never is one.
    eq(ns.Data.quest[4122][9][1], 4082)
    eq(#ns.Data.quest[2930][9], 0, "Castpipe's Task only sends the player on")
    local q = ns.Quests("BRD", 56)
    assert(not find(q, 4122), "one entry for the whole chain")
    local chain
    for _, x in ipairs(q.take) do
        for _, m in ipairs(x.members or {}) do if m == 4122 then chain = x end end
    end
    assert(chain, "the chain is to take")
    eq(chain.id, 4082, "the step to take now is the high ranking officials, not Grark")
    assert(ns.Data.tips[4122] and ns.Data.tips[4122].d, "the escort note")
end)

test("Lead me at the top level: the set quests in the log, the ones to take once the set began", function()
    local function has(list, id)
        for _, x in ipairs(list) do
            if x.id == id then return true end
            for _, m in ipairs(x.members or {}) do if m == id then return true end end
        end
    end
    Fake({ level = 59, raceID = 3, faction = "Alliance", classID = 3, className = "HUNTER" })
    local ns = Load()
    local g = ns.GuideQuests("STRATU", 59)
    eq(#g.take, #ns.Quests("STRATU", 59).take, "nothing of the set while levelling")
    -- At 60, never started: the guide leaves the set's quests to take alone.
    Fake({ level = 60, raceID = 3, faction = "Alliance", classID = 3, className = "HUNTER" })
    ns = Load()
    local q = ns.Quests("STRATU", 60)
    assert(#q.set.take > 0, "set quests to take at 60")
    local first = q.set.take[1].id
    g = ns.GuideQuests("STRATU", 60)
    assert(not has(g.take, first), "not led to a set nobody began")
    -- With its list open, Lead me and the tracker take them.
    ns.showSet = true
    g = ns.GuideQuests("STRATU", 60)
    assert(has(g.take, first), "led to the set once its list is open")
    local found
    for _, it in ipairs(select(1, ns.TrackerItems("STRATU", 60))) do if it.id == first then found = true end end
    local _, _, total = ns.TrackerItems("STRATU", 60)
    assert(found and total > 0, "the tracker has the set quest")
    ns.showSet = nil
    -- A set quest in the log: the guide follows the set, also with its list folded.
    Fake({ level = 60, raceID = 3, faction = "Alliance", classID = 3, className = "HUNTER",
           active = { [first] = true } })
    ns = Load()
    q = ns.Quests("STRATU", 60)
    assert(#q.set.log > 0, "the set quest is in the log")
    g = ns.GuideQuests("STRATU", 60)
    assert(has(g.log, first), "the set quest in the log is led to")
    eq(ns.StartGuide("STRATU"), true, "Lead me starts on the set")
end)

test("levelling chains: only the guide's chains while mainOnly is on, every quest without it", function()
    Fake({ level = 58, raceID = 2, faction = "Horde", className = "WARRIOR" })
    local ns = Load()
    eq(ns.Get("mainOnly"), true, "on by default")
    local function all(q)
        local t = {}
        for _, l in ipairs({ q.log, q.take, q.later, q.hidden }) do
            for _, x in ipairs(l) do
                t[x.id] = x
                for _, m in ipairs(x.members or {}) do t[m] = t[m] or x end
            end
        end
        return t
    end
    local q = ns.Quests("SCHOLO", 58)
    local shown = all(q)
    for _, id in ipairs({ 5096, 5341, 5466, 5529, 4771 }) do
        assert(shown[id], "a Horde chain step: " .. id)
        eq(shown[id].main, true)
    end
    assert(not shown[5343], "the Alliance Barov Family Fortune is not for the Horde")
    assert(q.more > 0, "other dungeon quests are left out")
    local main = ns.MainSet("SCHOLO")
    for id in pairs(shown) do assert(main[id], "only chain quests: " .. id) end
    ns.Set("mainOnly", false)
    local every = ns.Quests("SCHOLO", 58)
    eq(every.more, 0)
    local n = 0
    for _ in pairs(all(every)) do n = n + 1 end
    local m = 0
    for _ in pairs(shown) do m = m + 1 end
    eq(n, m + q.more, "every quest once the switch is off")
    eq(ns.Counts("SCHOLO", 58).take, #every.take, "the counts follow the switch")
    -- A dungeon whose guide the data lacks shows every quest.
    ns.Set("mainOnly", true)
    ns.Data.main.SHAPERS = nil
    eq(ns.Quests("SHAPERS", 60).more, 0)
end)

test("the tracker: ready quests first, objectives, quests to take; Lead me shows it, the cross hides it", function()
    Fake({ level = 33, raceID = 2, faction = "Horde", className = "HUNTER", areas = AREAS,
           map = { best = 1454, maps = MAPS, pos = { 0.5, 0.5 } },
           active = { [2841] = true }, complete = { [2841] = true } })
    local ns = Load()
    local items, ready, total = ns.TrackerItems("GNOMER", 33)
    eq(items[1].id, 2841)
    eq(items[1].state, "ready")
    eq(ready, 1)
    local _, _, _, counts = ns.TrackerItems("GNOMER", 33)
    eq(total, #items, "every row is given: the panel scrolls")
    eq(counts.hand + counts.doing + counts.take + counts.later, total, "the groups add up to the total")
    eq(counts.hand, 1)
    local states = {}
    for _, it in ipairs(items) do states[it.state] = true end
    assert(states.take, "quests to take are listed")
    for i = 2, #items do
        local order = { ready = 1, log = 2, take = 3, chain = 4 }
        assert(order[items[i - 1].state] <= order[items[i].state], "ready, log, take, chain")
    end
    -- An unfinished quest lists its objectives.
    W.complete[2841] = nil
    items = ns.TrackerItems("GNOMER", 33)
    eq(items[1].state, "log")
    -- Lead me shows the tracker and keeps it over a reload; the cross hides it.
    ns.StartGuide("GNOMER")
    eq(GulliDungeonPrepDB.tracker, "GNOMER")
    assert(ns.TrackerFrame():IsShown(), "the tracker shows")
    ns.OpenTracked("GNOMER", 2841)
    eq(ns.selected, "GNOMER")
    eq(ns.openQuest, 2841)
    ns.HideTracker()
    eq(GulliDungeonPrepDB.tracker, nil)
    assert(not ns.TrackerFrame():IsShown(), "the cross hides it")
    -- In the Unlock mode it shows to be placed even with nothing tracked; after it, it hides.
    ns.MoveTracker(true)
    assert(ns.TrackerFrame():IsShown(), "in the Unlock mode, it shows")
    ns.MoveTracker(false)
    assert(not ns.TrackerFrame():IsShown(), "with nothing tracked, it hides")
end)

test("the tracker and the Chains tab: a fork, groups that add up, paging at a fixed size, lanes", function()
    Fake({ level = 54, raceID = 2, faction = "Horde", className = "WARRIOR", areas = AREAS,
           map = { best = 1454, maps = MAPS, pos = { 0.5, 0.5 } }, active = { [4134] = true } })
    local ns = Load()
    -- Disharmony of Flame opens three quests: the chain's next step and two side quests
    -- (The Last Element waits for it too, from ATT).
    local nexts = {}
    for _, n in ipairs(ns.Nexts(3906)) do nexts[n] = true end
    assert(nexts[3981] and nexts[3907] and nexts[7201], "the quests after Disharmony of Flame")
    local items, _, total, counts = ns.TrackerItems("BRD", 54)
    eq(counts.hand + counts.doing + counts.take + counts.later, total)
    local fork
    for _, it in ipairs(items) do
        assert(it.group and it.name, "a row knows its group")
        assert(not it.steps or (it.at and it.of), "a chain row knows its place")
        if it.id == 3906 then fork = it end
    end
    assert(fork, "the row is named by the quest to do now")
    -- Who to go to is an icon and a name, where an icon and the zone: no words such as "Take from".
    local tagged = ns.WhereTag({ who = "Thunderheart", area = 17 })
    assert(tagged:find(ns.WHO_ICON, 1, true) and tagged:find(ns.ZONE_ICON, 1, true), "both icons: " .. tagged)
    assert(tagged:find("Thunderheart", 1, true), "the name stays")
    eq(ns.WhereTag({ who = "", area = 0 }), "")
    assert(not ns.WhereTag({ who = "Thunderheart", area = 0 }):find(ns.ZONE_ICON, 1, true), "no zone, no zone icon")
    local takes = 0
    for _, it in ipairs(items) do
        if it.state == "take" and it.pin then
            takes = takes + 1
            assert(it.lines[1].text:find(ns.WHO_ICON, 1, true), "a take row names its giver by the icon: " .. it.lines[1].text)
        end
    end
    assert(takes > 0, "the list has quests to take")
    assert(ns.T.en.TR_TAKE == nil, "the words are gone")
    eq(fork.fork, 3)
    eq(fork.at, 1)
    assert(fork.goal and fork.goal ~= fork.name, "and names the chain's last quest as its goal")
    -- Its card: the step, the head of what it opens, the two quests (this chain's first), the rest.
    local rows = ns.TrackerCardRows(fork)
    eq(rows[1].step.id, 3906)
    eq(rows[2].opens, 3)
    eq(rows[3].open.id, 3981)
    assert(rows[3].open.main, "the chain's own next step is marked")
    local side = { [rows[4].open.id] = true, [rows[5].open.id] = true }
    assert(side[3907] and side[7201], "then the side quests")
    eq(rows[#rows].step.goal, true)
    -- A step before one in the log counts as done; more than three done steps fold into one line.
    W.active[3906], W.active[4134] = nil, nil
    W.active[4003] = true
    local long
    for _, it in ipairs(ns.TrackerItems("BRD", 54)) do if it.id == 4003 then long = it end end
    assert(long, "The Royal Rescue leads its chain")
    eq(long.steps[1].state, "done")
    local folded = ns.TrackerCardRows(long)
    assert(folded[1].folded and folded[1].folded >= 3, "the done steps fold")
    W.active[4003] = nil
    W.active[4134] = true
    -- The panel keeps its height and is always full: the list moves by pixels behind it. The
    -- wheel, the footer and the numbers on top move it, never past its ends.
    ns.ShowTracker("BRD")
    local f = ns.TrackerFrame()
    local h = f:GetHeight()
    local first, last, n, at, max = ns.TrackerView()
    eq(first, 1)
    eq(n, total)
    eq(at, 0)
    assert(last < total and max > 0, "more rows than fit")
    ns.TrackerScroll(1)
    eq(select(4, ns.TrackerView()), math.min(max, ns.TRACK_STEP), "one notch moves by pixels, not by a row")
    ns.TrackerScroll(-1)
    ns.TrackerNextPage()
    local first2 = ns.TrackerView()
    assert(first2 > 1 and first2 <= last + 1, "the first row that was cut off leads the next page")
    eq(f:GetHeight(), h, "the panel does not change its size")
    ns.TrackerScroll(1000)
    local _, lastEnd, _, atEnd = ns.TrackerView()
    eq(atEnd, max, "the list stops with its last row at the bottom: no empty room under it")
    eq(lastEnd, total)
    ns.TrackerNextPage()
    eq(select(4, ns.TrackerView()), 0, "after the end, the footer goes back to the top")
    ns.TrackerScroll(-100)
    eq((ns.TrackerView()), 1)
    ns.TrackerGoTo("later")
    local gf, gl = ns.TrackerView()
    assert(items[gf].group == "later" or gl == total, "the group is in view")
    -- A tooltip stands beside the panel, not over its rows.
    local point, rel = ns.TrackerTipPlace(f)
    assert((point == "TOPLEFT" or point == "TOPRIGHT") and rel == f, "the tooltip hangs on the panel's side")
    ns.HideTracker()
    -- The Chains tab: the side quest is a lane of its own, right under the chain it comes after.
    local map = ns.ChainMap("BRD", 54)
    eq(map.counts.take, counts.take)
    local branch
    for i, l in ipairs(map.lanes) do
        if l.from and l.from.id == 3906 then
            local above = map.lanes[i - 1]
            assert(above.steps[1].id == 3906 or (above.from and above.from.id == 3906),
                "it stands under its chain, or under another branch of it")
            if l.steps[1].id == 3907 then branch = l end
        end
    end
    assert(branch, "Disharmony of Fire branches from Disharmony of Flame")
    local seen, quests = {}, 0
    for _, l in ipairs(map.lanes) do
        for _, st in ipairs(l.steps) do
            assert(not seen[st.id], "a quest stands in one lane only")
            seen[st.id] = true
            quests = quests + 1
        end
    end
    eq(quests + #map.singles, map.quests)
    ns.home, ns.selected = false, "BRD"
    ns.Toggle(); ns.ShowTab(4)
    local shown = ns.ChainLanes()
    eq(#shown, #map.lanes + (#map.singles > 0 and 1 or 0))
    eq(shown[1].steps[1], map.lanes[1].steps[1].id)
    -- A step whose work is inside the dungeon carries the dungeon's icon.
    local marked, plain = 0, 0
    for i, l in ipairs(map.lanes) do
        for _, st in ipairs(l.steps) do
            eq(shown[i].inside[st.id] or false, st.inside and true or false, "the pill follows the step")
            if st.inside then marked = marked + 1 else plain = plain + 1 end
        end
    end
    assert(marked > 0, "some steps are done in the dungeon")
    assert(plain > 0, "and some outside it")
end)

test("a quest behind a quest still in the log waits in Later, not in Take", function()
    -- Disharmony of Fire (3907) opens when Disharmony of Flame (3906) is handed in.
    Fake({ level = 54, raceID = 2, faction = "Horde", className = "WARRIOR", active = { [3906] = true } })
    local ns = Load()
    local function find(list, id)
        for _, x in ipairs(list) do if x.id == id then return x end end
    end
    local q = ns.Quests("BRD", 54)
    assert(not find(q.take, 3907), "it cannot be taken yet")
    local e = find(q.later, 3907)
    assert(e, "it waits")
    eq(e.why, "WHY_EARLIER"); eq(e.need.id, 3906)
    eq(ns.Quest(3907, 54).state, "later")
    eq(ns.NeedText(e.need), ns.L.AFTER:format(e.need.name), "it says after which quest")
    local all, _, total, counts = ns.TrackerItems("BRD", 54)
    for _, it in ipairs(all) do
        if it.id == 3907 then eq(it.group, "later", "the tracker follows") end
    end
    eq(counts.hand + counts.doing + counts.take + counts.later, total)
    Fake({ level = 54, raceID = 2, faction = "Horde", className = "WARRIOR", done = { [3906] = true } })
    ns = Load()
    q = ns.Quests("BRD", 54)
    assert(find(q.take, 3907), "handed in: now it can be taken")
end)

test("the tracker starts hidden, once also for older saves; the hub's switch shows it", function()
    Fake({ level = 33, db = { tracker = "GNOMER", trackerLocked = false } })
    local got
    GulliToolkit = { Register = function(m) got = m end }
    local ns = Load()
    GulliToolkit = nil
    eq(GulliDungeonPrepDB.tracker, nil, "hidden once"); eq(GulliDungeonPrepDB.trackerLocked, nil)
    local fr = got.frames[1]
    eq(fr.get(), false)
    assert(fr.frame(), "the hub gets the tracker")
    assert(not fr.frame():IsShown(), "built hidden")
    fr.set(true)
    eq(fr.get(), true)
    assert(fr.frame():IsShown(), "the switch shows it")
    fr.set(false)
    eq(GulliDungeonPrepDB.tracker, nil)
end)

test("chains: one card per chain, at the step to do now; the tracker opens one to show its steps", function()
    Fake({ level = 18, done = { [65] = true, [132] = true, [135] = true }, active = { [141] = true } })
    local ns = Load()
    local q = ns.Quests("DM", 18)
    local card
    for _, x in ipairs(q.log) do if x.head and x.head.id == 166 then card = x end end
    assert(card, "the Defias chain is in the log at its step in the log")
    eq(card.id, 141)
    eq(#card.members, 7)
    for _, l in ipairs({ q.take, q.later, q.finished }) do
        for _, x in ipairs(l) do assert(not (x.head and x.head.id == 166), "the chain shows once") end
    end
    local items = ns.TrackerItems("DM", 18)
    local row
    for _, it in ipairs(items) do if it.key == 166 then row = it end end
    assert(row, "the chain is one tracker row")
    eq(row.id, 141, "a click on the map or the journal goes to the step to do now")
    eq(row.name, card.name, "the row is named by the quest to do now")
    eq(row.at, 4, "which step the chain is at")
    eq(row.of, 7)
    eq(#row.steps, 7)
    eq(row.group, "doing")
    eq(row.steps[3].state, "done")
    eq(row.steps[4].state, "now")
    eq(row.steps[5].state, "later")
    eq(row.steps[7].goal, true, "the last step is the chain's goal")
    ns.StartGuide("DM")
    eq(ns.TrackerOpen(166), false)
    local h = ns.TrackerFrame():GetHeight()
    ns.ToggleTracked(166)
    eq(ns.TrackerOpen(166), true, "a click opens the row to show every step")
    eq(ns.TrackerFrame():GetHeight(), h, "the panel keeps its size: the steps go into a card beside it")
    assert(ns.TrackerChainFrame():IsShown(), "the card with the steps shows")
    ns.ToggleTracked(166)
    eq(ns.TrackerOpen(166), false)
    assert(not ns.TrackerChainFrame():IsShown(), "a second click closes the card")
    -- The whole chain done: one done chain.
    W.done = { [65] = true, [132] = true, [135] = true, [141] = true, [142] = true, [155] = true, [166] = true }
    W.active = {}
    local finished = 0
    for _, x in ipairs(ns.Quests("DM", 18).finished) do if x.head and x.head.id == 166 then finished = finished + 1 end end
    eq(finished, 1)
end)

test("a pin button near the giver targets them, out of combat only, and never sets a raid mark", function()
    Fake({})
    local ns = Load()
    local forbidden
    SetRaidTarget = function() forbidden = true end
    -- The secure button over the pin: its macro targets by name, its click pins.
    local pinned
    local btn = W.stub()
    btn.GetCenter = function() return 100, 200 end
    btn.GetEffectiveScale = function() return 1 end
    btn:SetScript("OnClick", function() pinned = true end)
    UIParent.GetEffectiveScale = function() return 1 end
    W.combat = true
    eq(ns.TargetOver(btn, "Gryan Stoutmantle"), false, "never in combat")
    W.combat = false
    eq(ns.TargetOver(btn, "Gryan Stoutmantle"), true)
    local o = ns.TargetOverlay()
    eq(o.who, "Gryan Stoutmantle", "the macro targets by name")
    o:GetScript("PostClick")(o, "LeftButton", true)
    eq(pinned, nil, "nothing on the press")
    o:GetScript("PostClick")(o, "LeftButton", false)
    eq(pinned, true, "the pin's own click runs")
    eq(forbidden, nil, "SetRaidTarget is forbidden to addons: never called")
    SetRaidTarget = nil
end)

test("an item's tooltip stands left of the worn item it is compared with", function()
    local W = Fake({ level = 48, raceID = 6, faction = "Horde", areas = { [405] = "Desolace", [2100] = "Maraudon" } })
    local ns = Load()
    local function tip(width, right)
        local t = W.stub()
        rawset(t, "points", {})
        rawset(t, "SetPoint", function(self, ...) self.points[#self.points + 1] = { ... } end)
        rawset(t, "ClearAllPoints", function(self) self.points = {} end)
        rawset(t, "GetWidth", function() return width end)
        rawset(t, "GetRight", function() return right end)
        rawset(t, "GetEffectiveScale", function() return 1 end)
        return t
    end
    local owner
    GameTooltip = tip(300)
    rawset(GameTooltip, "SetOwner", function(_, o) owner = o end)
    rawset(GameTooltip, "GetOwner", function() return owner end)
    ShoppingTooltip1, ShoppingTooltip2 = tip(280), tip(280)
    UIParent = tip(1920, 1920)
    local compared = 0
    GameTooltip_ShowCompareItem = function() compared = compared + 1; ShoppingTooltip1:Show() end
    local hooks = {}
    hooksecurefunc = function(name, fn) hooks[name] = fn end
    local row = tip(300, 900)
    ns.ItemTip(row, 17191)
    eq(compared, 1, "the worn item is asked for")
    local p = GameTooltip.points[1]
    eq(p[1], "TOPLEFT"); eq(p[2], row); eq(p[3], "TOPRIGHT")
    p = ShoppingTooltip1.points[1]
    eq(p[1], "TOPLEFT", "the worn item starts where the tooltip ends"); eq(p[2], GameTooltip); eq(p[3], "TOPRIGHT")
    eq(#ShoppingTooltip2.points, 0, "a second worn item only when the game shows one")
    -- at the screen's right edge both go left of the row, in the same order
    local edge = tip(300, 1800)
    ns.ItemTip(edge, 17191)
    p = GameTooltip.points[1]
    eq(p[1], "TOPRIGHT"); eq(p[2], edge); eq(p[3], "TOPLEFT"); eq(p[4], -284, "room for the worn item")
    p = ShoppingTooltip1.points[1]
    eq(p[1], "TOPLEFT"); eq(p[2], GameTooltip); eq(p[3], "TOPRIGHT")
    -- the game laid them out again (Shift): the order is put back, but only for our rows
    ShoppingTooltip1.points = { { "TOPRIGHT", GameTooltip, "TOPLEFT" } }
    hooks.GameTooltip_ShowCompareItem()
    eq(ShoppingTooltip1.points[1][1], "TOPLEFT")
    owner = tip(100, 100)
    ShoppingTooltip1.points = { { "TOPRIGHT", GameTooltip, "TOPLEFT" } }
    hooks.GameTooltip_ShowCompareItem()
    eq(ShoppingTooltip1.points[1][1], "TOPRIGHT", "another addon's tooltip is left alone")
    GameTooltip_ShowCompareItem, hooksecurefunc, ShoppingTooltip1, ShoppingTooltip2 = nil, nil, nil, nil
end)

test("Wowhead on a quest's page shows the quest's link in a box to copy", function()
    Fake({ level = 48, raceID = 6, faction = "Horde", areas = { [405] = "Desolace", [2100] = "Maraudon" },
           active = { [93404] = true } })
    local ns = Load()
    eq(ns.WowheadURL("quest", 93404), "https://www.wowhead.com/forever/quest=93404")
    eq(ns.WowheadURL("npc", 12201), "https://www.wowhead.com/forever/npc=12201")
    eq(ns.WowheadURL("quest", nil), nil, "no link without an id")
    ns.home, ns.selected = false, "MARA"
    ns.Toggle(); ns.ShowTab(3); ns.OpenQuest(93404)
    local d = ns.DetailFrame()
    d.link:GetScript("OnClick")(d.link)
    local box = ns.ShowLink(ns.WowheadURL("quest", 93404))
    eq(box:IsShown(), true)
    eq(box.url, "https://www.wowhead.com/forever/quest=93404")
    eq(box.edit:GetText(), box.url, "the link is in the box")
    box.close:GetScript("OnClick")(box.close)
    eq(box:IsShown(), false, "the cross closes it")
end)

test("a click on a chain step opens that step's page and sets no pin, also for a step outside the dungeon", function()
    local W = Fake({ level = 48, raceID = 6, faction = "Horde", areas = { [405] = "Desolace", [2100] = "Maraudon" },
                     active = { [93404] = true },
                     done = { [92914] = true, [96010] = true, [96018] = true, [93016] = true, [93394] = true,
                              [93341] = true, [93594] = true } })
    local opened
    C_Map.OpenWorldMap = function(id) opened = id end
    local ns = Load()
    ns.home, ns.selected = false, "MARA"
    ns.Toggle(); ns.ShowTab(3); ns.OpenQuest(93404)
    local d = ns.DetailFrame()
    local function click(n)
        local row = d.chain.rows[n]
        row.click:GetScript("OnClick")(row.click)
    end
    click(8)
    eq(ns.openQuest, 93404, "the step shown stays")
    click(9)
    eq(ns.openQuest, 93601, "Passing the Blame opens")
    eq(#W.pins, 0, "no pin")
    eq(opened, nil, "and no map")
    local q = d.q
    eq(q.outside, true); eq(q.name, "Passing the Blame"); eq(q.state, "later", "Rot and Regret comes first")
    eq(q.step, 9); eq(#q.chain, 12, "the same chain, at its own step")
    eq(q.chain[9].this, true); eq(q.chain[8].this, false)
    click(11)
    eq(ns.openQuest, 93606, "from a step outside to the next one")
    eq(d.q.step, 11)
    click(8)
    eq(ns.openQuest, 93404, "and back to the dungeon quest")
    eq(d.q.outside, nil)
    eq(#ns.Quest(93601).chain, 0, "without the quest it was opened from, a step outside has no chain")
    OpenWorldMap = nil
end)

test("inside the dungeon: the data's flags, the stages of a quest's way, the tracker's mark", function()
    local W = Fake({ level = 48, raceID = 6, faction = "Horde", areas = { [405] = "Desolace", [215] = "Mulgore", [2100] = "Maraudon" },
                     active = { [96776] = true }, done = { [7044] = true } })
    local ns = Load()
    -- An'she's Radiance: taken and handed in in Mulgore, done in Maraudon.
    local i = ns.Inside("MARA", 96776)
    eq(i.take, false); eq(i.work, true); eq(i.turnin, false)
    -- The Scepter of Celebras: all of it with Celebras, inside.
    i = ns.Inside("MARA", 7046)
    eq(i.take, true); eq(i.work, true); eq(i.turnin, true)
    -- Seed of Life is taken inside and carried to Moonglade; a talk in Booty Bay is not inside.
    i = ns.Inside("MARA", 7066)
    eq(i.take, true); eq(i.work, false); eq(i.turnin, false)
    eq(ns.Inside("GNOMER", 2842).work, false, "Chief Engineer Scooty is in Booty Bay")
    eq(ns.Inside("MARA", 1).work, false, "an unknown quest has no flag")
    eq(ns.Inside(nil, 96776).work, false)
    -- Agamaggan's Blood: the game moved its work out of Razorfen Downs (OUTSIDE_WORK).
    eq(ns.Inside("RFD", 93604).work, false, "Agamaggan's Blood is done outside too")
    -- What the players' Wowhead comments put outside or inside (OUTSIDE_WORK, INSIDE_WORK).
    eq(ns.Inside("WC", 959).work, false, "Mad Magglish walks the cave before the portal")
    eq(ns.Inside("ULDA", 721).work, false, "Hammertoe Grez camps outside Uldaman")
    eq(ns.Inside("MARA", 7068).work, false, "the shadowshard elementals stand before the portal")
    eq(ns.Inside("EXCAVATION", 95647).turnin, true, "handed in by the last boss")
    eq(ns.Inside("LORDAERON", 92415).take, true, "the letter lies deep in the dungeon")
    eq(ns.Inside("BARROW", 96265).take, true, "the gemstone comes from the raid's bosses")
    eq(ns.Inside("BARROW", 96266).take, false, "Thera Duskwhisper stands in Winterspring")
    -- The way of a quest in the log: taken, its work now, the hand-in waits.
    local function states(id)
        local out = {}
        for n, st in ipairs(ns.Stages(ns.Quest(id, 48), "MARA")) do out[n] = st.kind .. "=" .. st.state end
        return table.concat(out, " ")
    end
    eq(states(96776), "take=done work=now turnin=wait")
    eq(ns.Stages(ns.Quest(96776, 48), "MARA")[2].inside, true)
    W.complete[96776] = true
    eq(states(96776), "take=done work=done turnin=now")
    eq(states(7046), "take=now work=wait turnin=wait", "a quest to take")
    W.done[96776] = true
    eq(states(96776), "take=done work=done turnin=done")
    W.done[96776], W.complete[96776] = nil, nil
    -- The tracker marks the rows whose next thing happens inside.
    local byId = {}
    for _, it in ipairs(ns.TrackerItems("MARA", 48)) do byId[it.id] = it end
    eq(byId[96776].inside, true, "its work is in the dungeon")
    eq(byId[7046].inside, true, "taken from Celebras, inside")
    eq(byId[7068].inside, nil, "Shadowshard Fragments is taken in Orgrimmar")
    W.complete[96776] = true
    byId = {}
    for _, it in ipairs(ns.TrackerItems("MARA", 48)) do byId[it.id] = it end
    eq(byId[96776].state, "ready")
    eq(byId[96776].inside, nil, "handed in outside: no mark any more")
    -- The tracker row shows the dungeon's icon under its mark.
    W.complete[96776] = nil
    ns.ShowTracker("MARA")
    local shown = 0
    for _, child in ipairs(rawget(ns.TrackerFrame(), "rows")) do
        local mark = rawget(child, "inside")
        if child:IsShown() and mark and mark:IsShown() then shown = shown + 1 end
    end
    assert(shown >= 2, "rows with the dungeon's icon: " .. shown)
end)

test("a quest's page: the way in three stages, the dungeon's other quests beside it", function()
    Fake({ level = 48, raceID = 6, faction = "Horde", areas = { [405] = "Desolace", [215] = "Mulgore", [2100] = "Maraudon" },
           active = { [96776] = true } })
    local ns = Load()
    ns.home, ns.selected = false, "MARA"
    ns.Toggle(); ns.ShowTab(3); ns.OpenQuest(96776)
    local d = ns.DetailFrame()
    eq(d.start:GetText(), "Olana Brighthoof")
    eq(d.work.title:GetText(), "Inside Maraudon")
    assert(d.work.map:IsShown(), "the way in can be pinned")
    eq(d.stages[1].tag.text:GetText(), "Done")
    eq(d.stages[2].tag.text:GetText(), "Now")
    assert(not d.stages[3].tag:IsShown(), "the hand-in waits")
    -- A single quest without rewards: no chain card, the other quests take the column.
    assert(not d.chainCard:IsShown(), "no chain of one step")
    assert(d.othersCard:IsShown(), "the dungeon's other quests")
    assert(#d.othersData > 0, "some are listed")
    for _, it in ipairs(d.othersData) do assert(it.quest.id ~= 96776, "not the quest itself") end
    -- A chain shows its card; a step taken inside says so.
    ns.OpenQuest(7046)
    assert(d.chainCard:IsShown(), "The Scepter of Celebras is step 2 of 2")
    eq(d.start:GetText(), "Celebras the Redeemed")
    assert(d.startXY:GetText():find("Inside Maraudon", 1, true), "taken inside: " .. d.startXY:GetText())
    assert(not d.startMap:IsShown(), "no map pin inside a dungeon")
end)

test("a Russian client reads the objective and the guide tips in Russian (Data_ru.lua)", function()
    Fake({ level = 40, raceID = 3, faction = "Alliance", locale = "ruRU" })
    local ns = Load()
    eq(ns.lang, "ru")
    local q = ns.Quest(17, 40)
    eq(q.text, "Принесите 12 грибов-малиновиков Гхаку Целителю в Телcамар.", "the game's own text, from QuestieDB")
    eq(q.tips.d, "Ещё больше растёт внутри подземелья.", "our translation of the guide's note")
    Fake({ level = 40, raceID = 3, faction = "Alliance" })
    ns = Load()
    eq(ns.Quest(17, 40).text, "Bring 12 Magenta Fungus Caps to Ghak Healtouch in Thelsamar.", "English elsewhere")
    eq(ns.Data.L, nil, "no other language in memory")
end)

test("experience: the game's number for a quest in the log, else the data's, cut above the quest", function()
    Fake({ level = 47, raceID = 2, faction = "Horde", active = { [168] = true } })
    local ns = Load()
    local xp, exact = ns.QuestXP(168, 18)
    eq(xp, 1450); eq(exact, true, "in the log: the game says it")
    -- Twisted Evils is level 47 and gives 5250 at its level.
    eq(ns.Data.xp[7028], 5250)
    xp, exact = ns.QuestXP(7028, 47)
    eq(xp, 5250); eq(exact, false)
    eq(ns.QuestXP(7028, 52), 5250, "five levels above still gives all of it")
    eq(ns.QuestXP(7028, 53), 4200, "then a fifth less per level")
    eq(ns.QuestXP(7028, 57), 525, "a tenth at the end, rounded like the game")
    eq(ns.QuestXP(7028, 60), 0, "nothing at the top level")
    eq(ns.QuestXP(1, 47), 0, "an unknown quest")
    -- Brotherhood's End is a step of the Defias chain outside the dungeon (D.pre, level 31).
    eq(ns.Data.pre[395] ~= nil, true); eq(ns.Data.quest[395], nil)
    eq(ns.Data.xp[395], 630); eq(ns.QuestXP(395, 31), 625, "a chain step outside the dungeon has its experience too")
    eq(ns.Data.xp[99187], 7750, "a Forever quest QuestieDB has not measured takes its experience from the Wowhead snapshot")
    assert(ns.XPText(7028, 47):find("~5250 experience", 1, true), "the data's number is marked: " .. ns.XPText(7028, 47))
    eq(ns.XPText(7028, 60), nil)
    assert(not ns.XPText(168, 18):find("~", 1, true), "the game's number is not")
end)

test("one guide at a time: Lead me stops another module's guide, and can be stopped by one", function()
    local W = Fake({ level = 18, areas = { [1519] = "Stormwind City", [40] = "Westfall" },
        map = { best = 1453, maps = { [1415] = { "Eastern Kingdoms", 2 }, [1453] = { "Stormwind City", 3, 1415 },
                                      [1436] = { "Westfall", 3, 1415 } }, pos = { 0.5, 0.5 } } })
    local ns = Load()
    local stopped = 0
    GulliHUD = GulliHUD or {}
    GulliHUD.guide = { owner = "WorthIt", stop = function() stopped = stopped + 1 end }
    eq(ns.StartGuide("DM"), true)
    eq(stopped, 1)
    eq(GulliHUD.guide.owner, "DungeonPrep")
    GulliHUD.guide.stop()
    eq(ns.guide, nil, "another module's guide ends ours")
    eq(GulliHUD.guide, nil)
end)

test("a quest's way: guide tips per stage, quest items, the boss a quest needs, what comes next", function()
    Fake({ level = 50, raceID = 2, faction = "Horde", areas = { [5140] = "Alcaz Prison" } })
    local ns = Load()
    -- The tips of the Alcaz guide: taking it, its work, handing it in.
    local q = ns.Quest(96335, 50)
    local st = ns.Stages(q, "ALCAZ")
    assert(st[1].tip:find("Do not kill The Questioner", 1, true), "take: " .. tostring(st[1].tip))
    eq(st[2].tip, "Low drop rate.")
    -- The hotfix of 2026-12-09 (GAME_TIPS in the generator) replaced the guide's hand-in tip.
    assert(st[3].tip:find("Alcaz Prison entrance", 1, true), "turn in: " .. tostring(st[3].tip))
    -- Mason Connery takes it back, inside the prison.
    eq(st[3].who, "Mason Connery"); eq(st[3].inside, true)
    -- Before the log: the quest item without a count.
    local goals = ns.Goals(q)
    eq(#goals, 1); eq(goals[1].text, "Ornate Shackle Key"); eq(goals[1].item, 274029); eq(goals[1].have, nil)
    -- The Questioner is a boss of the prison, with its place in the order.
    local b = ns.QuestBosses(q, "ALCAZ")
    eq(#b, 1); eq(b[1].name, "The Questioner"); eq(b[1].min, 51)
    assert(b[1].n >= 1 and b[1].n <= b[1].of, "boss " .. b[1].n .. " of " .. b[1].of)
    -- No tips without a guide note, and no boss of another dungeon.
    eq(ns.Stages(q, "ALCAZ")[1].tip ~= nil, true)
    eq(#ns.QuestBosses(q, "RFC"), 0)

    -- In the log, the game's line gives the count, and the item its icon.
    Fake({ level = 50, raceID = 2, faction = "Horde", active = { [96335] = true },
           objectives = { [96335] = { { text = "Ornate Shackle Key: 0/1", finished = false } } } })
    ns = Load()
    goals = ns.Goals(ns.Quest(96335, 50))
    eq(goals[1].have, 0); eq(goals[1].need, 1); eq(goals[1].item, 274029); eq(goals[1].done, false)

    -- The page: the tips show, the boss row opens the boss page, the summary names the next steps.
    ns.home, ns.selected = false, "ALCAZ"
    ns.Toggle(); ns.ShowTab(3); ns.OpenQuest(96335)
    local d = ns.DetailFrame()
    eq(d.turnin:GetText(), "Mason Connery")
    assert(not d.stages[1].tip:IsShown(), "taken: no tip for taking it")
    for i = 2, 3 do assert(d.stages[i].tip:IsShown(), "tip of stage " .. i) end
    assert(d.objRows[1]:IsShown(), "the key's row")
    eq(d.objRows[1].count:GetText(), "0/1")
    assert(d.bossRows[1]:IsShown(), "The Questioner's row")
    assert(d.bossRows[1].name:GetText():find("The Questioner", 1, true), d.bossRows[1].name:GetText())
    assert(not d.mobs:IsShown(), "the boss is not named twice")
    assert(d.summary:IsShown(), "the summary strip")
    local sum = d.summary.gives:GetText() .. "|" .. d.summary.next:GetText()
    assert(sum:find("More Valuable Than Gold", 1, true), sum)
    d.bossRows[1]:GetScript("OnClick")(d.bossRows[1])
    eq(ns.boss, 256236, "the boss page shows The Questioner")
end)

test("the map: the run's kills cut the route into done, skipped, next and later parts", function()
    Fake({ level = 20, areas = AREAS, map = { best = 1454, maps = MAPS, pos = { 0.5, 0.5 } } })
    local ns = Load()
    assert(ns.MapOf("DM"), "Deadmines has a map")
    eq(ns.MapOf("NOPE"), nil)
    -- every dungeon of the journal has its map, Scarlet Monastery one map of all its wings
    for _, key in ipairs({ "RFC", "WC", "SFK", "BFD", "GNOMER", "ULDA", "MARA", "BRD", "SCHOLO", "STRATL", "STRATU", "SHAPERS" }) do
        assert(ns.MapOf(key), key .. " has a map")
    end
    eq(#ns.MapView("SM", {}), 4)
    eq(#ns.MapView("DMW", {}), 3)
    eq(#ns.MapView("LBRS", {}), 5)
    eq(#ns.MapView("UBRS", {}), 4)
    -- Maraudon's first floor has two ways in, the orange and the purple side
    local doors = 0
    for _, l in ipairs(ns.MapView("MARA", {})[1].links) do if l.door then doors = doors + 1 end end
    eq(doors, 2)
    -- a wing shown as a dungeon of its own names itself, not the whole instance
    eq(ns.MapView("DMN", {})[1].title, "Dire Maul: North")
    -- A dungeon of one floor names itself on its scroll in English; one of more floors names none.
    eq(ns.MapView("RFC", {})[1].title, "Ragefire Chasm")
    eq(ns.MapView("THANES", {})[1].title, "The Hall of Thanes")
    eq(ns.MapView("DM", {})[1].title, nil)
    -- no map names its parts (owner's request of 2026-12-02: the Sunken Temple's names said nothing)
    eq(ns.MapView("ST", {})[1].areas, nil)
    -- Lower Blackrock Spire is our own map of five floors (owner's request of 2026-12-02): every
    -- floor shows its bosses whole, and the game's floors still name the wing
    for f, v in ipairs(ns.MapView("LBRS", {})) do
        local box = ns.MapBox(v)
        assert(#v.stops > 0, "floor " .. f .. " has its bosses")
        for _, s in ipairs(v.stops) do assert(s.x >= box[1] and s.x <= box[3] and s.y >= box[2] and s.y <= box[4], "its bosses in view") end
    end
    -- Blackmaw's way goes back and forth (1, 2, 1, 3, 5, 6, 5, 4, 3): every floor has a way to
    -- each floor it meets, and the first floor's start is the door.
    local bm = ns.MapView("BLACKMAW", {})
    eq(#bm, 6)
    local to = {}
    for f = 1, 6 do
        to[f] = {}
        for _, l in ipairs(bm[f].links) do if l.to then to[f][l.to] = true end end
    end
    assert(to[1][2] and to[1][3] and to[2][1] and to[3][1] and to[3][5] and to[5][6] and to[6][5]
        and to[5][4] and to[4][3], "Blackmaw links every pair of floors it walks between")
    local door = false
    for _, l in ipairs(bm[1].links) do door = door or l.door end
    assert(door, "Blackmaw's first floor has its door")
    eq(ns.MapView("BLACKMAW", {})[2].title, nil)
    -- the raids (owner's OK of 2026-12-11): Hyjal's four floors linked the way the raid goes, the
    -- gate on the summit, the shaft by the lake to the Undergrove and back, the circle under
    -- Bandalar to the Rootspire, then the Pinnacle; its bosses numbered along that way
    local hy = ns.MapView("HYJAL", {})
    eq(#hy, 4)
    local links = {}
    for f = 1, 4 do
        links[f] = {}
        for _, l in ipairs(hy[f].links) do links[f][l.to or "door"] = (links[f][l.to or "door"] or 0) + 1 end
    end
    eq(links[1].door, 1); eq(links[1][2], 1, "one way between the summit and the Undergrove: the shaft")
    eq(links[1][3], 1); eq(links[2][1], 2, "the Undergrove's way in and its flight up")
    eq(links[3][1], 1); eq(links[3][4], 1); eq(links[4][3], 1)
    eq(hy[1].down, 3, "the summit's way on is the circle under Bandalar")
    local order = {}
    for f = 1, 4 do for _, s in ipairs(hy[f].stops) do order[s.n] = s.npc end end
    eq(#order, 13); eq(order[1], 249790, "Bandalar first"); eq(order[13], 256409, "the Wild King last")
    -- the Barrow Deeps: the prison's three numbered 6 to 8, Onyxia on the game's own map
    local bw, opt = ns.MapView("BARROW", {}), 0
    for _, s in ipairs(bw[1].stops) do if s.kind == "optional" then opt = opt + 1 end end
    eq(#bw[1].stops, 8); eq(opt, 0, "the prison's three are bosses of the way too")
    -- the order raids kill them in (Warcraft Logs): Chillhowl first, the Well of Sorrow last
    local bo = {}
    for _, s in ipairs(bw[1].stops) do if s.n then bo[s.n] = s end end
    eq(bo[1].npc, 259867, "Chillhowl first"); eq(bo[1].state, "next"); eq(bo[5].npc, 259866, "the Well after the open four")
    eq(bo[6].npc, 259911); eq(bo[7].npc, 259905); eq(bo[8].npc, 278397, "Sonya last")
    eq(ns.MapView("ONYXIA", {})[1].map, 248)
    eq(ns.MapView("ONYXIA", {})[1].title, "Onyxia's Lair")
    -- a boss's fight zone comes with its stop (Varrox's purple magic circle)
    local varrox
    for _, st in ipairs(bm[6].stops) do if st.npc == 247234 then varrox = st end end
    assert(varrox and varrox.zone and varrox.zone.kind == "arcane", "Varrox has his circle")
    -- Nothing killed: the first boss is next, the rest later, the side ways off the route.
    local v = ns.MapView("DM", {})
    eq(#v, 2)
    local st = {}
    for f = 1, 2 do for _, s in ipairs(v[f].stops) do st[s.npc] = s.state end end
    eq(st[644], "next"); eq(st[642], "ahead"); eq(st[639], "ahead"); eq(st[3586], "side"); eq(st[645], "side")
    eq(ns.MapFloor(v), 1)
    -- The floors lead to each other: floor 1 begins at the entrance and goes down at its end,
    -- floor 2 begins where floor 1 comes down; each knows its game map and its name's spot.
    eq(v[1].up, nil); eq(v[1].down, 2); eq(v[2].up, 1); eq(v[2].down, nil)
    eq(v[1].map, 291); eq(v[2].map, 292)
    assert(v[1].label and v[2].label, "each floor has a spot for its name")
    -- A floor's name is the game's own (here unknown to the fake client), else "Floor n".
    eq(ns.FloorName(v, 2), "2")
    -- A way's icon under the floor tabs moves out from under them, and its plate takes the
    -- side that covers nothing: here the floor's name holds the right, so the plate goes left.
    if ns.MapPlaceLink then
        local taken = { { 2, 2, 200, 34, fixed = true }, { 240, 40, 400, 70 } }
        local y = ns.MapPlaceLink(60, 20, taken)
        assert(y - 13 >= 34, "the icon leaves the floor tabs")
        eq(#taken, 3) -- its icon is taken now
        eq(ns.MapPlaceLink(300, 55, { { 2, 2, 200, 34, fixed = true } }), 55) -- free: it stays
        -- a boss at the way's end keeps its pin: the stairs step aside (Blackmaw's sixth floor)
        local ly, lx = ns.MapPlaceLink(100, 100, { { 84, 84, 116, 116, pin = true } })
        eq(ly, 100); assert(lx - 12 >= 116, "the icon leaves the boss pin")
    end
    eq(v[1].start[1], ns.Data.map.DM.paths[1][3][1])
    local p1 = ns.Data.map.DM.paths[1][3]
    eq(v[1].finish[1], p1[#p1 - 1]); eq(v[2].start[2], ns.Data.map.DM.paths[2][3][2])
    -- Rhahk'Zor and Gilnid dead, Sneed's Shredder left behind: skipped, Mr. Smite on floor 2 is next.
    v = ns.MapView("DM", { [644] = true, [1763] = true })
    st = {}
    for f = 1, 2 do for _, s in ipairs(v[f].stops) do st[s.npc] = s.state end end
    eq(st[644], "done"); eq(st[642], "skip"); eq(st[1763], "done"); eq(st[646], "next"); eq(st[639], "ahead")
    eq(ns.MapFloor(v), 1, "the first floor, wherever the next boss is")
    local seen = {}
    for _, s in ipairs(v[1].segs) do if not s.side then seen[#seen + 1] = s.state end end
    eq(table.concat(seen, ","), "done,skip,done,next")
    eq(v[2].segs[1].state, "next")
    -- Forks: each side way leaves a main part at one of its points (never the last one, where
    -- the next part starts), so the map puts an arrow there.
    for f = 1, 2 do
        local forks = 0
        for _, s in ipairs(v[f].segs) do
            for _, at in ipairs(s.forks or {}) do
                assert(not s.side, "only a main part forks")
                assert(at >= 1 and at < #s.pts / 2, "a fork is not the part's last point")
                forks = forks + 1
            end
        end
        eq(forks, 1) -- Miner Johnson on floor 1, Cookie on floor 2
    end
    for f = 1, 2 do
        for _, s in ipairs(v[f].segs) do assert(#s.pts >= 4 and #s.pts % 2 == 0, "a part has whole points") end
    end
    -- Everyone dead: the whole route is ink, the way past the last boss too.
    local all = {}
    for _, s in ipairs(ns.Data.map.DM.stops) do all[s[5]] = true end
    v = ns.MapView("DM", all)
    for f = 1, 2 do for _, s in ipairs(v[f].segs) do eq(s.state, "done") end end
end)

test("the map draws no route: a green mark shows where the player came onto a floor", function()
    Fake({ level = 20 })
    local ns = Load()
    local v = ns.MapView("DM", {})
    ns.mapFloor, ns.mapCameFrom = 1, nil
    local l = ns.MapCameFrom(v, 1)
    assert(l and l.door, "on the first floor the player came in at the entrance")
    ns.MapGoFloor(2)
    eq(ns.mapFloor, 2); eq(ns.mapCameFrom, 1)
    l = ns.MapCameFrom(v, 2)
    assert(l and l.to == 1, "on the second floor: the way back up")
    ns.MapGoFloor(2)
    eq(ns.mapCameFrom, 1, "showing the same floor again changes nothing")
    -- a floor reached by its tab from a floor it has no way to: the way down from above
    local lb = ns.MapView("LBRS", {})
    ns.mapFloor, ns.mapCameFrom = 1, nil
    ns.MapShowFloor(4)
    l = ns.MapCameFrom(lb, 4)
    assert(l and l.to and l.to < 4, "the way from the floor above")
    eq(ns.MapCameFrom(ns.MapView("DMN", {}), 1), nil, "a map of one floor has no mark")
    ns.mapFloor, ns.mapCameFrom = nil, nil
end)

test("Blackrock Spire, Dire Maul and Stratholme are wings of their own", function()
    local W = Fake({ level = 60, instance = "party", map = { maps = {} } })
    local ns = Load()
    local own = {}
    for _, b in ipairs(ns.Bosses("UBRS")) do own[b.npc] = true end
    assert(own[10363], "Drakkisath is Upper Blackrock Spire's")
    assert(not own[9568], "Wyrmthalak is not")
    own = {}
    for _, b in ipairs(ns.Bosses("LBRS")) do own[b.npc] = true end
    assert(own[9568] and not own[10363], "and the other way round")
    eq(ns.DungeonName("DMN"), ns.L.DG_DMN)
    -- each wing has its own name and shows its own picture first
    local seen, pics = {}, {}
    for _, key in ipairs({ "LBRS", "UBRS", "DME", "DMW", "DMN", "STRATL", "STRATU" }) do
        local name, pic = ns.DungeonName(key), ns.Banners(key, 2.6)[1][1]
        assert(not seen[name], "a name of its own: " .. name)
        assert(not pics[pic] and pic:find("Banners\\" .. key, 1, true), "a picture of its own: " .. key)
        seen[name], pics[pic] = true, true
    end
    eq(ns.L.DG_STRATL, "Stratholme: Living")
    -- the armorsmith's three books of the library are Dire Maul West's alone
    for _, id in ipairs({ 7649, 7650, 7651 }) do
        for _, key in ipairs({ "DME", "DMW", "DMN" }) do
            local has = false
            for _, q in ipairs(ns.Data.byDungeon[key]) do if q == id then has = true end end
            eq(has, key == "DMW", id .. " in " .. key)
        end
    end
    -- inside: the wing whose floors hold the player's map, by id or by the floor's name
    GetInstanceInfo = function() return "Blackrock Spire" end
    eq(ns.CurrentDungeon().key, "LBRS", "a map we cannot place: the first wing")
    W.map = nil
    C_Map.GetBestMapForUnit = function() return 252 end
    eq(ns.CurrentDungeon().key, "LBRS")
    C_Map.GetBestMapForUnit = function() return 9999 end
    C_Map.GetMapInfo = function(id) return id == 9999 and { mapID = id, name = "Hall of Binding" } or nil end
    eq(ns.CurrentDungeon().key, "UBRS", "Upper Blackrock Spire by its floor's name")
    GetInstanceInfo = nil
end)

test("the map's run: a number in a GUID never clears it, a dead boss alive again does (a reset by anyone)", function()
    Fake({ level = 20, areas = AREAS, map = { best = 1454, maps = MAPS, pos = { 0.5, 0.5 } }, instance = "party" })
    local ns = Load()
    eq(ns.CopyOf("Creature-0-4170-36-2000-644-0000ABCD"), 36)
    eq(select(2, ns.CopyOf("Creature-0-4170-36-2000-644-0000ABCD")), "2000")
    eq(ns.CopyOf("Player-1-00000001"), nil, "a player is no creature of a copy")
    eq(ns.CopyOf(nil), nil)
    -- in copy 2000 the group kills Rhahk'Zor: the run keeps its copy
    W.guids = { target = "Creature-0-4170-36-2000-646-00001111" }
    W.Fire("PLAYER_TARGET_CHANGED")
    W.Fire("ENCOUNTER_END", 2741, "Rhahk'Zor", 1, 5, 1)
    assert(ns.Run("DM").killed[644], "Rhahk'Zor in the run")
    eq(ns.Run("DM").copy, "2000")
    -- a loading screen and the same copy again: the marks stay
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    W.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    W.guids = { nameplate1 = "Creature-0-4170-36-2000-647-00002222" }
    W.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(ns.Run("DM").killed[644], "the same copy keeps the run")
    -- out and in again, creatures with another number: a number proves nothing (the rooms
    -- of one copy differ on WoW Forever), the marks stay
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    for i = 3, 8 do
        W.guids = { mouseover = "Creature-0-4170-36-3105-646-0000333" .. i }
        W.Fire("UPDATE_MOUSEOVER_UNIT")
    end
    assert(ns.Run("DM").killed[644], "another number resets nothing")
    -- the leader reset without a word to us: Rhahk'Zor stands alive again, a new run
    UnitIsDead = function() return false end
    UnitCanAttack = function() return true end
    W.guids = { mouseover = "Creature-0-4170-36-3105-644-00003339" }
    W.Fire("UPDATE_MOUSEOVER_UNIT")
    eq(next(ns.Run("DM").killed), nil, "a dead boss alive again: a new run")
    UnitIsDead, UnitCanAttack = nil, nil
    -- a creature of another instance never touches the run
    ns.NoteRunKill(644)
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    W.guids = { target = "Creature-0-4170-389-777-11517-00004444" }
    W.Fire("PLAYER_TARGET_CHANGED")
    assert(ns.Run("DM").killed[644], "another dungeon's creature leaves the run alone")
    -- a secret GUID is never read
    local old = issecretvalue
    issecretvalue = function(v) return v == "hidden" end
    eq(ns.CopyOf("hidden"), nil)
    issecretvalue = old
    W.guids = nil
end)

test("the map's run: a won encounter or a looted boss marks it, an old run or New run clears it", function()
    Fake({ level = 20, areas = AREAS, map = { best = 1454, maps = MAPS, pos = { 0.5, 0.5 } } })
    local ns = Load()
    assert(not ns.OnEncounterEnd(2741, 0), "a wipe marks nothing")
    W.Fire("ENCOUNTER_END", 2741, "Rhahk'Zor", 1, 5, 1)
    assert(ns.Run("DM").killed[644], "Rhahk'Zor in the run")
    assert(ns.NoteRunKill(643), "Sneed counts for his Shredder")
    assert(ns.Run("DM").killed[642])
    assert(not ns.NoteRunKill(12345), "a mob of no map")
    eq(next(ns.Run("RFC").killed), nil, "the run belongs to its dungeon")
    W.now = W.now + ns.RUN_GAP + 1
    eq(next(ns.Run("DM").killed), nil, "an old run is over")
    ns.NoteRunKill(1763)
    assert(ns.Run("DM").killed[1763] and not ns.Run("DM").killed[644], "a kill after the gap starts a new run")
    ns.NewRun("DM")
    eq(next(ns.Run("DM").killed), nil, "New run clears it")
    -- The window: the Map tab draws the route and a pin per boss; a dungeon without a map says so.
    journal(ns)
    ns.home, ns.selected = false, "DM"
    ns.Toggle(); ns.ShowTab(5); ns.Refresh()
    ns.selected = "RFC"; ns.Refresh()
    ns.selected = "DM"; ns.mapFloor = 2; ns.Refresh()
end)

test("the map's boss strip and camera: two clicks on a boss, many floors and bosses still fit", function()
    Fake({ level = 20, areas = AREAS, map = { best = 1454, maps = MAPS, pos = { 0.5, 0.5 } } })
    local ns = Load()
    local v = ns.MapView("DM", { [644] = true, [1763] = true }) -- Mr. Smite on floor 2 is next
    -- Two clicks: the first shows the boss (its floor, picked), the second opens its page.
    ns.mapSel, ns.mapFloor = nil, 1
    eq(ns.MapClick(v, 646), "show")
    eq(ns.mapSel, 646); eq(ns.mapFloor, 2)
    eq(ns.MapClick(v, 646), "page")
    eq(ns.MapClick(v, 644), "show") -- another boss: shown first
    eq(ns.mapSel, 644); eq(ns.mapFloor, 1)
    ns.MapShowFloor(2)
    eq(ns.mapSel, nil); eq(ns.mapFloor, 2)
    -- The window: a pin or a face clicked twice opens the boss page.
    journal(ns)
    ns.home, ns.selected = false, "DM"
    ns.Toggle(); ns.ShowTab(5); ns.Refresh()
    eq(ns.mapSel, nil, "the tab opens on the whole floor")
    ns.MapClick(ns.MapView("DM"), 642); ns.Refresh()
    eq(ns.mapFloor, 1)
    -- Deadmines (two floors, eight faces) fits whole: both pills open.
    local groups, width = ns.MapStrip(v, 2, 780)
    eq(#groups, 2); assert(groups[1].open and groups[2].open, "both floors open")
    assert(width <= 780, "it fits")
    eq(#groups[1].faces + #groups[2].faces, #v[1].stops + #v[2].stops)
    -- the next boss is bigger, a rare smaller
    for _, g in ipairs(groups) do
        for _, f in ipairs(g.faces) do
            if f.stop.state == "next" then eq(f.size, ns.STRIP.next) end
            if f.stop.kind ~= "boss" then eq(f.size, ns.STRIP.side) end
        end
    end
    -- In a narrow card only the shown floor stays open, the other folds to its tab and count.
    groups = ns.MapStrip(v, 2, 300)
    assert(not groups[1].open and groups[2].open, "floor 1 folds")
    eq(#groups[1].faces, 0); eq(groups[1].killed, 2); eq(groups[1].bosses, 3)
    -- Five floors, twenty bosses on the third: the others fold, the row scrolls, and the next
    -- boss stays in view.
    local big = {}
    for f = 1, 5 do
        big[f] = { stops = {}, segs = {} }
        local n = f == 3 and 20 or 2
        for i = 1, n do
            big[f].stops[i] = { kind = "boss", npc = f * 100 + i, x = i / (n + 1), y = 0.5,
                state = (f < 3 or (f == 3 and i < 15)) and "done" or ((f == 3 and i == 15) and "next" or "ahead") }
        end
    end
    local room = 700
    groups, width = ns.MapStrip(big, 3, room)
    for _, g in ipairs(groups) do eq(g.open, g.floor == 3) end
    assert(width > room, "twenty faces do not fit")
    local at = ns.MapStripFocus(groups, 3, nil)
    local off = ns.MapStripOffset(width, room, at, 0)
    assert(off > 0 and off <= width - room, "the row scrolls, never past its end")
    assert(at - off >= 0 and at - off <= room, "the next boss is in view")
    eq(ns.MapStripOffset(width, room, nil, -50), 0)
    eq(ns.MapStripOffset(width, room, nil, 99999), width - room)
    eq(ns.MapStripOffset(400, room, at, 120), 0) -- a row that fits never scrolls
    -- A floor with no boss (Scholomance's first) gets its check once a later floor has a
    -- kill, and not before.
    local scholo = { { stops = {}, segs = {} },
        { stops = { { kind = "boss", npc = 1, x = 0.5, y = 0.5, state = "ahead" } }, segs = {} } }
    groups = ns.MapStrip(scholo, 1, 780)
    assert(not groups[1].passed, "nothing killed yet: no check on the empty floor")
    scholo[2].stops[1].state = "done"
    groups = ns.MapStrip(scholo, 1, 780)
    assert(groups[1].passed, "a kill further on marks the empty floor done")
    assert(not groups[2].passed, "a floor with bosses counts its kills")
    -- The camera: the whole floor lies in the part above the strip; a picked boss comes 1.7
    -- times closer and stands in the middle of that part.
    local bw, bh, ah = 800, 520, 448
    for f = 1, 2 do
        local box = ns.MapBox(v[f])
        local cam = ns.MapCamera(bw, bh, ah, box)
        local x0, y0 = ns.MapAt(cam, box[1], box[2])
        local x1, y1 = ns.MapAt(cam, box[3], box[4])
        x0, x1, y0, y1 = x0 + cam.x, x1 + cam.x, y0 + cam.y, y1 + cam.y
        -- only what the picture shows of the box counts: the build cuts the frame away
        local _, e0, _, e1 = ns.MapDrawn(box)
        y0, y1 = math.max(y0, cam.y + e0 * cam.s), math.min(y1, cam.y + e1 * cam.s)
        assert(x0 >= -1e-6 and x1 <= bw + 1e-6 and y0 >= -1e-6 and y1 <= ah + 1e-6, "floor " .. f .. " lies above the strip")
        -- and the card shows nothing past the look where the drawing is big enough: no plain
        -- sheet round the floor (its ring is drawn all round it)
        local l0, m0, l1, m1 = ns.MapLook(box, bw, ah)
        assert(cam.x + l0 * cam.s <= 1e-6 and cam.x + l1 * cam.s >= bw - 1e-6, "floor " .. f .. ": only the drawing shows")
        if (m1 - m0) * cam.s >= ah then
            assert(cam.y + m0 * cam.s <= 1e-6 and cam.y + m1 * cam.s >= ah - 1e-6, "floor " .. f .. ": nor above or under it")
        end
        -- the whole drawn dungeon shows, not only its way (owner's request of 2026-11-29)
        local e = ns.MAP_EXTENT.DM[f]
        assert(v[f].extent == e and box[1] <= e[1] and box[2] <= e[2] and box[3] >= e[3] and box[4] >= e[4],
            "floor " .. f .. ": the box holds the drawing")
        local s = v[f].stops[1]
        local near = ns.MapCamera(bw, bh, ah, box, { s.x, s.y })
        assert(math.abs(near.s / cam.s - ns.MAP_ZOOM) < 1e-6, "closer by MAP_ZOOM")
        local fx, fy = ns.MapAt(near, s.x, s.y)
        fx, fy = fx + near.x, fy + near.y
        assert(fx >= ns.MAP_PAD and fx <= bw - ns.MAP_PAD and fy >= ns.MAP_PAD and fy <= ah - ns.MAP_PAD,
            "the picked boss is in view above the strip")
    end
end)

test("the map's free look: the wheel zooms round the cursor, a drag moves it, both within bounds", function()
    Fake({ level = 20, areas = AREAS, map = { best = 1454, maps = MAPS, pos = { 0.5, 0.5 } } })
    local ns = Load()
    local v = ns.MapView("DM")
    local bw, ah = 800, 448
    local box = ns.MapBox(v[1])
    local base = ns.MapCamera(bw, 520, ah, box)
    -- a notch closer keeps the point under the cursor where it was
    local px, py = 300, 200
    local u = (px - base.x) / base.s
    local near = ns.MapZoomAt(base, 1, px, py, base.s, bw, ah, box)
    assert(math.abs(near.s / base.s - ns.MAP_WHEEL) < 1e-6, "one notch is MAP_WHEEL closer")
    assert(math.abs(near.x + u * near.s - px) < 1e-6, "the point under the cursor stays")
    -- never closer than MAP_ZOOM_MAX, and a notch back to the whole floor gives the normal camera
    local cam = base
    for _ = 1, 40 do cam = ns.MapZoomAt(cam, 1, px, py, base.s, bw, ah, box) end
    assert(math.abs(cam.s / base.s - ns.MAP_ZOOM_MAX) < 1e-6, "at most MAP_ZOOM_MAX")
    eq(ns.MapZoomAt(near, -1, px, py, base.s, bw, ah, box), nil, "back to the whole floor")
    -- a drag moves the map along the floor's contour: closer, the view never leaves the look
    -- (the box and MAP_LOOK round it, as far as the drawing goes), and at the whole floor the
    -- box stays whole in view
    for _ = 1, 4 do near = ns.MapZoomAt(near, 1, px, py, base.s, bw, ah, box) end
    local moved = ns.MapPan(near, 10, -6, bw, ah, box)
    assert(math.abs(moved.x - near.x - 10) < 1e-6 and math.abs(moved.y - near.y + 6) < 1e-6, "it moves")
    local K = ns.MAP_KEEP
    local l0, m0, l1, m1 = ns.MapLook(box, bw, ah)
    local u0 = ns.MapAt(near, box[1], box[2]) / near.s
    assert(l0 < u0 - 100, "the look reaches past the box")
    local far = ns.MapPan(near, 99999, 99999, bw, ah, box)
    assert(math.abs(l0 * far.s + far.x) < 1e-6 and math.abs(m0 * far.s + far.y) < 1e-6, "it stops at the look's edge")
    far = ns.MapPan(near, -99999, -99999, bw, ah, box)
    assert(math.abs(l1 * far.s + far.x - bw) < 1e-6 and math.abs(m1 * far.s + far.y - ah) < 1e-6, "on both sides")
    -- every floor has its ring, so the look may reach the texture's edges, never past them
    local d0, e0, d1, e1 = ns.MapDrawn(box)
    assert(d0 == 0 and e0 == 0 and d1 == ns.MAP_PIC_W and e1 == ns.MAP_PIC_H, "the ring is drawn to the edges")
    assert(l0 >= -1e-6 and m0 >= -1e-6 and l1 <= ns.MAP_PIC_W + 1e-6 and m1 <= ns.MAP_PIC_H + 1e-6, "within the texture")
    local whole = ns.MapPan(base, 99999, -99999, bw, ah, box)
    local a0, b0 = ns.MapAt(whole, box[1], box[2])
    local a1, b1 = ns.MapAt(whole, box[3], box[4])
    local _, e0, _, e1 = ns.MapDrawn(box)
    b0, b1 = math.max(b0, e0 * whole.s), math.min(b1, e1 * whole.s)
    assert(a0 + whole.x >= K - 1e-6 and a1 + whole.x <= bw - K + 1e-6 and b0 + whole.y >= -1e-6
        and b1 + whole.y <= ah + 1e-6, "the whole floor stays whole in view")
    -- an outdoor floor (drawn to the frame's edges) fills the free part, never a cut rectangle
    local ob = ns.MapBox({ segs = {}, stops = {}, extent = { 0.003, 0.004, 0.997, 0.996 } })
    eq(ob[1], ns.MAP_CUT[1]) -- the build cuts the frame away: the box is what the picture shows
    assert(ns.MapOutdoor(ob) and not ns.MapOutdoor(box), "only a floor drawn to the edges is outdoor")
    local oc = ns.MapCamera(bw, 520, ah, ob)
    local p0, q0 = ns.MapAt(oc, ob[1], ob[2])
    local p1, q1 = ns.MapAt(oc, ob[3], ob[4])
    assert(p0 + oc.x <= 1e-6 and p1 + oc.x >= bw - 1e-6 and math.abs(q0 + oc.y) < 1e-6 and q1 + oc.y >= 520 - 1e-6,
        "it covers the whole card, its top at the card's top")
    local od = ns.MapPan(ns.MapZoomAt(oc, 2, 100, 100, oc.s, bw, ah, ob, 520), 0, -99999, bw, ah, ob, 520)
    local _, q2 = ns.MapAt(od, ob[3], ob[4])
    local _, _, _, om1 = ns.MapLook(ob, bw, 520)
    assert(q2 + od.y < 520 and math.abs(om1 * od.s + od.y - 520) < 1e-6,
        "dragged up, it shows its ring under the floor and stops at the look's edge, under the strip")
    -- the window: the wheel keeps a free camera, a click on a boss or Whole floor lets it go
    journal(ns)
    ns.home, ns.selected = false, "DM"
    ns.Toggle(); ns.ShowTab(5); ns.Refresh()
    local page = ns.MapPage()
    page.Zoom(1)
    assert(ns.mapFree and ns.mapFree.key == "DM" and ns.mapFree.floor == ns.mapFloor, "a free camera")
    assert(page.whole:IsShown(), "Whole floor shows while looking around")
    page.Zoom(-1)
    eq(ns.mapFree, nil, "zoomed out to the whole floor")
    page.Zoom(1)
    ns.MapClick(ns.MapView("DM"), 642)
    eq(ns.mapFree, nil, "a boss click lets it go")
    page.Zoom(2)
    ns.MapShowFloor()
    eq(ns.mapFree, nil, "so does Whole floor")
end)

-- A player inside an instance where the game gives no position, only its navigation mark: `at` is
-- where the player stands (world x, y, z), `cam` the camera (yaw, pitch, zoom). The mark of the
-- tracked flight master is drawn where that camera shows it. spec.refuse: node -> true for a pin the
-- game does not track; spec.quest, spec.waypoint, spec.pin: what the player tracked before;
-- spec.direct: the position the game gives; spec.speed: how fast the player runs.
local function inside(ns, inst, at, spec)
    spec = spec or {}
    local P = ns.Data.pos
    local K = { pin = spec.pin, quest = spec.quest, waypoint = spec.waypoint, sets = 0, alpha = {}, spec = spec }
    K.cam = spec.cam or { yaw = 1.2, pitch = 0.25, zoom = 12 }
    W.track = K
    IsInInstance = function() return true, "party" end
    GetInstanceInfo = function() return "Dungeon", "party", 1, "", 5, 0, false, inst end
    UnitPosition = function() if spec.direct then return spec.direct[1], spec.direct[2] end end
    GetPlayerFacing = function() return spec.facing end
    GetUnitSpeed = function() return spec.speed or 0 end
    UnitIsDeadOrGhost = function() return spec.dead or false end
    GetBuildInfo = function() return "1.60.1", spec.build or "71619", "", spec.interface or 16001 end
    GetCVar = function(n) if n == "cameraFov" then return "90" end end
    GetCameraZoom = function() return K.cam.zoom end
    -- the game's clock in milliseconds: about two hundred steps of the solver a frame, as on a computer
    local clock = 0
    debugprofilestop = function() clock = clock + 0.01; return clock end
    GameTooltip.IsShown = function() return false end
    Enum = Enum or {}
    Enum.NavigationState = { Occluded = 1, InRange = 2 }
    SuperTrackedFrame = { SetTargetAlphaForState = function(_, st, a) K.alpha[st] = a end }
    local function told() ns.Told("SUPER_TRACKING_CHANGED") end
    local function only(k, v) K.pin, K.quest, K.waypoint = nil, nil, nil; K[k] = v
        if k == "waypoint" and v then W.way = W.way or { map = 1, x = 0.5, y = 0.5 } end
        told()
    end
    if spec.waypoint then W.way = { map = 1, x = 0.5, y = 0.5 } end
    K.only = only
    C_SuperTrack = {
        SetSuperTrackedMapPin = function(kind, id)
            K.sets = K.sets + 1
            if not (spec.refuse and spec.refuse[id]) then only("pin", { kind, id }) end
        end,
        GetSuperTrackedMapPin = function() if K.pin then return K.pin[1], K.pin[2] end end,
        ClearSuperTrackedMapPin = function() K.pin = nil; told() end,
        GetHighestPrioritySuperTrackingType = function()
            return K.pin and 6 or K.waypoint and 1 or K.quest and 0 or nil
        end,
        GetSuperTrackedQuestID = function() return K.quest end,
        SetSuperTrackedQuestID = function(q) only("quest", q) end,
        IsSuperTrackingUserWaypoint = function() return K.waypoint == true end,
        SetSuperTrackedUserWaypoint = function(on) only("waypoint", on or nil) end,
    }
    WorldFrame = { GetWidth = function() return 1365 end, GetHeight = function() return 768 end,
        GetCenter = function() return 682.5, 384 end, GetEffectiveScale = function() return 1 end }
    -- where the camera shows the tracked flight master, and whether that is off the screen
    local function mark()
        local n = K.pin and K.pin[1] == 2 and P.nodes[K.pin[2]]
        if not n then return nil end
        local c = K.cam
        return ns.SightView.Project({ at[1], at[2], at[3], c.yaw, c.pitch },
            { xw = n[1], yw = n[2], zw = n[3], zoom = c.zoom }, ns.SightView.Geometry())
    end
    local nav = { GetSize = function() return 16 end, GetEffectiveScale = function() return 1 end }
    nav.GetCenter = function() if spec.hidden then return W.secret, W.secret end return mark() end
    C_Navigation = {
        GetFrame = function() if K.pin and not spec.nomark then return nav end end,
        HasValidScreenPosition = function() return true end,
        WasClampedToScreen = function()
            local x, y = mark()
            local n, c = P.nodes[K.pin[2]], K.cam
            local ahead = (n[1] - at[1]) * math.cos(c.yaw) + (n[2] - at[2]) * math.sin(c.yaw) > 0
            return not (ahead and x and x > 0 and x < 1365 and y > 0 and y < 768)
        end,
    }
    -- the frame of the measuring, once it is built
    function ns.Driver()
        for _, f in ipairs(W.frames) do if rawget(f, "Rest") then return f end end
    end
    function ns.Told(event, ...)
        local f = ns.Driver()
        if f and rawget(f, "_OnEvent") then f:GetScript("OnEvent")(f, event, ...) end
    end
end

-- Runs the game for `secs` seconds: a frame of the measuring every 1/30 s, the map asks every 0.1 s.
local function walk(ns, v, secs, each)
    local u, w, face, how
    for i = 1, math.floor(secs * 30) do
        W.now = W.now + 1 / 30
        if each then each(1 / 30) end
        local f = ns.Driver()
        local run = f and rawget(f, "_OnUpdate")
        if run then run(f, 1 / 30) end
        if i % 3 == 0 then u, w, face, how = ns.PlayerOnFloor(v, W.now) end
    end
    return u, w, face, how
end

-- A spot of a floor's frame as a world point: by the box of the game's map, else by our drawing's fit.
local function spot(ns, v, u, w)
    local g = v.geo
    if g then
        local det = g[2] * g[6] - g[3] * g[5]
        local a, b = u - g[4], w - g[7]
        return (a * g[6] - g[3] * b) / det, (g[2] * b - a * g[5]) / det, g[1]
    end
    local box = ns.Data.pos.floors[v.map]
    return box[3] - w * (box[3] - box[2]), box[5] - u * (box[5] - box[4]), box[1]
end

local function near(a, b, d) return a and math.abs(a - b) < d end
local function saidBlind(ns)
    local n = 0
    for _, line in ipairs(W.printed) do if line:find(ns.L.LOC_BLIND, 1, true) then n = n + 1 end end
    return n
end

test("where am I: every map has a floor in the world, and flight masters to look at for both sides", function()
    for _, side in ipairs({ "Alliance", "Horde" }) do
        Fake({ faction = side })
        local ns = Load()
        local n = 0
        for key in pairs(ns.Data.map) do
            local view = ns.MapView(key, {})
            local x, y, inst
            for f, v in ipairs(view) do
                assert(v.geo or ns.Data.pos.floors[v.map], key .. " floor " .. f .. " lies nowhere in the world")
                x, y, inst = spot(ns, v, 0.5, 0.5)
            end
            inside(ns, inst, { x, y, 0 })
            ns.PlayerWorld(W.now)
            eq(ns.LocateWhy(), nil)
            assert(ns.Driver() and rawget(ns.Driver(), "_OnUpdate"), key .. ": the measuring starts for " .. side)
            ns.LocateStop()
            n = n + 1
        end
        assert(n > 25, "all the maps")
    end
end)

test("where am I: the mark of the flight masters finds the player in a classic and in a Forever dungeon", function()
    for _, key in ipairs({ "SFK", "DALARAN" }) do
        for i, cam in ipairs({ { yaw = 1.2, pitch = 0.25, zoom = 12 }, { yaw = -2.4, pitch = 0.6, zoom = 25 } }) do
            Fake({})
            local ns = Load()
            local view = ns.MapView(key, {})
            local v = view[1]
            local x, y, inst = spot(ns, v, 0.45, 0.55)
            inside(ns, inst, { x, y, 60 }, { cam = cam, quest = 4242 })
            assert(ns.CanLocate(view), "the map of the dungeon the player is in")
            local u, w, face, how = walk(ns, v, 5)
            assert(near(u, 0.45, 0.01) and near(w, 0.55, 0.01),
                ("%s, camera %d: %s, %s"):format(key, i, tostring(u), tostring(w)))
            eq(how, "measured")
            assert(face, "the way the camera looks turns the arrow")
            if not v.geo then assert(math.cos(face - cam.yaw) > 0.99, "the right way") end
            ns.LocateStop()
            eq(W.track.pin, nil, "our pin goes")
            eq(W.track.quest, 4242, "the quest the player tracked comes back")
        end
    end
end)

test("where am I: the arrow goes with the player, and leaves when the place gets old", function()
    Fake({})
    local ns = Load()
    local v = ns.MapView("SFK", {})[1]
    local x, y, inst = spot(ns, v, 0.45, 0.55)
    local at = { x, y, 60 }
    local spec = { facing = 1.5 }
    inside(ns, inst, at, spec)
    local _, _, face = walk(ns, v, 4)
    eq(face, 1.5, "the game's own facing, where it gives one, turns the arrow")
    spec.facing = nil
    -- runs north for six seconds
    spec.speed = 7
    local u, w = walk(ns, v, 6, function(dt) at[1] = at[1] + 7 * dt end)
    local box = ns.Data.pos.floors[v.map]
    local _, now = ns.WorldToFloor(box, at[1], at[2])
    assert(near(u, 0.45, 0.02) and near(w, now, 0.02), ("it follows: %s, %s against %s"):format(tostring(u), tostring(w), now))
    -- the mark is gone: the last place is worth nothing once the player walked on
    spec.nomark = true
    eq(walk(ns, v, 3), nil, "no old place")
    -- the player stands and turns the camera
    spec.nomark, spec.speed = nil, 0
    walk(ns, v, 3)
    W.track.cam.yaw = W.track.cam.yaw + 2
    _, _, face = walk(ns, v, 4)
    assert(math.cos(face - W.track.cam.yaw) > 0.99, "it turns with the camera")
end)

test("where am I: what the player tracks is theirs", function()
    for _, spec in ipairs({ { quest = 4242 }, { waypoint = true }, { pin = { 2, 9999 } }, { pin = { 1, 77 } }, {} }) do
        Fake({})
        local ns = Load()
        local v = ns.MapView("SFK", {})[1]
        local x, y, inst = spot(ns, v, 0.5, 0.5)
        inside(ns, inst, { x, y, 60 }, spec)
        local pin, quest, waypoint = spec.pin, spec.quest, spec.waypoint
        local function back(when)
            local K = W.track
            eq(K.pin and K.pin[2], pin and pin[2], "the pin " .. when)
            eq(K.quest, quest, "the quest " .. when); eq(K.waypoint, waypoint, "the waypoint " .. when)
            eq(K.alpha[2], 1, "the game's mark shows " .. when)
        end
        walk(ns, v, 1)
        eq(W.track.alpha[2], 0, "the game's mark hides while it jumps")
        ns.LocateStop(); back("when the map closes")
        walk(ns, v, 1)
        W.combat = true
        ns.Told("PLAYER_REGEN_DISABLED"); back("when a fight starts")
        local sets = W.track.sets
        walk(ns, v, 1); eq(W.track.sets, sets, "nothing is tracked in a fight")
        W.combat = false
        walk(ns, v, 1)
        ns.Told("PLAYER_LOGOUT"); back("at the logout")
    end
end)

test("where am I: a flight master the player picks stays, a waypoint gone meanwhile is not asked for, another module gets the tracking back", function()
    local hud = GulliHUD
    local function fresh(spec)
        Fake({})
        GulliHUD = {}
        local ns = Load()
        local v = ns.MapView("SFK", {})[1]
        local x, y, inst = spot(ns, v, 0.5, 0.5)
        inside(ns, inst, { x, y, 60 }, spec)
        walk(ns, v, 1)
        return ns, v
    end
    -- the player clicks a flight master that is another one of ours
    local ns, v = fresh({ quest = 1 })
    local seen, pick, last = {}, nil, nil
    for _ = 1, 40 do walk(ns, v, 0.1); seen[W.track.pin[2]] = true end
    last = W.track.pin[2]
    for _ = 1, 300 do if W.track.pin[2] == last then walk(ns, v, 0.04) end end
    for id in pairs(seen) do if id ~= last and id ~= W.track.pin[2] then pick = id end end
    W.track.only("pin", { 2, pick })
    ns.LocateStop()
    eq(W.track.pin and W.track.pin[2], pick, "the player's flight master stays"); eq(W.track.quest, nil)
    -- a guide ended while we measured
    ns, v = fresh({ waypoint = true })
    W.way = nil
    ns.LocateStop()
    eq(W.track.waypoint, nil, "no waypoint, nothing to track")
    -- Gathering asks for it before it notes the player's tracking
    ns, v = fresh({ quest = 7 })
    eq(W.track.quest, nil)
    GulliHUD.trackingBack()
    eq(W.track.quest, 7, "given back at once"); eq(W.track.pin, nil)
    GulliHUD.trackingBack()
    eq(W.track.quest, 7, "and once")
    GulliHUD = hud
end)

test("where am I: something tracked meanwhile stays, a refused flight master makes way", function()
    Fake({})
    local ns = Load()
    local P = ns.Data.pos
    local v = ns.MapView("SFK", {})[1]
    local x, y, inst = spot(ns, v, 0.5, 0.5)
    local refuse = {}
    local spec = { quest = 1, refuse = refuse }
    inside(ns, inst, { x, y, 60 }, spec)
    walk(ns, v, 0.5)
    refuse[W.track.pin[2]] = true
    local u, w = walk(ns, v, 5)
    assert(near(u, 0.5, 0.01) and near(w, 0.5, 0.01), "found without it")
    -- a guide sets a waypoint: it stays, and we keep away for a moment
    W.track.only("waypoint", true)
    local sets = W.track.sets
    walk(ns, v, 2)
    eq(W.track.waypoint, true, "the waypoint stays"); eq(W.track.sets, sets, "nothing is tracked over it")
    eq(W.track.alpha[2], 1, "and its mark shows")
    walk(ns, v, 5)
    assert(W.track.sets > sets, "then it measures again")
    ns.LocateStop()
    eq(W.track.waypoint, true, "and gives the waypoint back")
    -- the game takes none of them
    for id in pairs(P.nodes) do refuse[id] = true end
    walk(ns, v, 20)
    eq(ns.LocateWhy(), "blind"); eq(W.track.waypoint, true, "nothing was taken away")
end)

test("where am I: where the game shows no mark or hides it, there is no arrow, no error and one line in the chat", function()
    for name, bad in pairs({ nomark = "nomark", hidden = "hidden" }) do
        Fake({})
        local ns = Load()
        W.secret = {}
        issecretvalue = function(v) return v == W.secret end
        local v = ns.MapView("SFK", {})[1]
        local x, y, inst = spot(ns, v, 0.5, 0.5)
        local spec = { quest = 4242, [bad] = true }
        inside(ns, inst, { x, y, 60 }, spec)
        eq(walk(ns, v, 40), nil, name .. ": no arrow")
        eq(ns.LocateWhy(), "blind", name)
        eq(W.track.quest, 4242, "the quest comes back"); eq(W.track.pin, nil)
        eq(saidBlind(ns), 1, "one chat line says why")
        local sets = W.track.sets
        walk(ns, v, 10)
        eq(W.track.sets, sets, "it does not try again at once")
        -- a while later it does, without a second line
        W.now = W.now + ns.LOC.BLIND
        walk(ns, v, 40)
        assert(W.track.sets > sets, "a while later it tries again")
        eq(saidBlind(ns), 1, "no second line")
        assert(table.concat(ns.LocateStatus(), "\n"):find("off (blind", 1, true), "/gdj where says so")
    end
end)

test("where am I: a client that closed the calls to addons is never asked", function()
    Fake({})
    local ns = Load()
    local v = ns.MapView("SFK", {})[1]
    local x, y, inst = spot(ns, v, 0.5, 0.5)
    inside(ns, inst, { x, y, 60 }, { interface = 16002, quest = 5 })
    eq(walk(ns, v, 2), nil)
    eq(ns.LocateWhy(), "closed"); eq(W.track.sets, 0, "nothing is tracked")
    -- closed without a new number: the game tells once, and this build is left alone
    inside(ns, inst, { x, y, 60 }, { build = "71999", quest = 5 })
    walk(ns, v, 1)
    assert(W.track.sets > 0)
    ns.Told("ADDON_ACTION_FORBIDDEN", "Gulli-Loot", "C_Navigation.GetFrame()")
    eq(ns.LocateWhy(), nil, "another addon's fault is not ours")
    ns.Told("ADDON_ACTION_FORBIDDEN", "Gulli-DungeonPrep", "C_Navigation.GetFrame()")
    eq(ns.LocateWhy(), "closed"); eq(W.track.quest, 5, "the quest comes back")
    local sets = W.track.sets
    W.now = W.now + 5000
    walk(ns, v, 2); eq(W.track.sets, sets, "never again on this build")
    GetBuildInfo = function() return "1.60.1", "72000", "", 16001 end
    walk(ns, v, 1); assert(W.track.sets > sets, "a new build is asked again")
    C_Navigation = nil
    ns.LocateStop()
    eq(ns.LocateWhy(), "closed"); eq(ns.PlayerWorld(W.now), nil)
end)

test("where am I: nothing is tracked outside, for the dead, while paused or with a quest open beside the map", function()
    Fake({})
    local ns = Load()
    local v = ns.MapView("SFK", {})[1]
    local x, y, inst = spot(ns, v, 0.5, 0.5)
    local spec = { dead = true, quest = 5 }
    inside(ns, inst, { x, y, 60 }, spec)
    walk(ns, v, 1); eq(W.track.sets, 0, "dead")
    spec.dead = false
    ns.paused = true
    walk(ns, v, 1); eq(W.track.sets, 0, "paused")
    ns.paused = nil
    walk(ns, v, 1); assert(W.track.sets > 0)
    -- the quest log beside the world map closes its quest at every change of the tracking
    local open = true
    WorldMapFrame = { IsShown = function() return true end }
    QuestMapFrame = { DetailsFrame = { IsShown = function() return open end } }
    local sets = W.track.sets
    walk(ns, v, 1); eq(W.track.sets, sets, "a quest is open: nothing changes")
    ns.LocateStop(); eq(W.track.quest, nil, "also not given back yet")
    open = false
    walk(ns, v, 0.1); ns.LocateStop()
    eq(W.track.quest, 5, "given back once it closed")
    WorldMapFrame, QuestMapFrame = nil, nil
    ns.Pause(true); eq(W.track.quest, 5)
    ns.paused = nil
    IsInInstance = function() return false end
    sets = W.track.sets
    eq(walk(ns, v, 1), nil); eq(W.track.sets, sets, "no tracking outside")
end)

test("where am I: on our own drawing of Lower Blackrock Spire the arrow stands at the boss", function()
    Fake({})
    local ns = Load()
    local P = ns.Data.pos
    local view = ns.MapView("LBRS", {})
    -- Overlord Wyrmthalak where ForeverDungeonRoutes puts him on the game's map 255
    local box = P.floors[255]
    local at = { box[3] - 0.6093 * (box[3] - box[2]), box[5] - 0.5758 * (box[5] - box[4]), 100 }
    inside(ns, box[1], { 0, 0, 0 }, { direct = { at[1], at[2] }, facing = 0 })
    assert(ns.CanLocate(view), "our own floors can show the arrow")
    eq(ns.LocateFloor(view), 5, "their levels lie over each other, so the floor whose way is nearest wins")
    local v = view[5]
    local boss
    for _, s in ipairs(v.stops) do if s.npc == 9568 then boss = s end end
    local u, w, face = walk(ns, v, 0.2)
    assert(u and math.abs(u - boss.x) < 0.06 and math.abs(w - boss.y) < 0.06,
        ("near the boss: %s, %s against %s, %s"):format(tostring(u), tostring(w), boss.x, boss.y))
    assert(math.abs(face) < 0.3, "north is up on the drawing too")
end)

test("where am I: on our own drawings every boss's place opens the map on that boss's floor", function()
    Fake({})
    local ns = Load()
    local miss, n = {}, 0
    for key, m in pairs(ns.Data.map) do
        if m.geo then
            local view = ns.MapView(key, {})
            for f, v in ipairs(view) do
                local g = v.geo
                for _, s in ipairs(g and v.stops or {}) do
                    -- the world point the drawing puts at this stop
                    local det = g[2] * g[6] - g[3] * g[5]
                    local a, b = s.x - g[4], s.y - g[7]
                    local x, y = (a * g[6] - g[3] * b) / det, (g[2] * b - a * g[5]) / det
                    inside(ns, g[1], { 0, 0, 0 }, { direct = { x, y } })
                    n = n + 1
                    local got = ns.LocateFloor(view)
                    if got ~= f then miss[#miss + 1] = ("%s %d npc %s: %s"):format(key, f, tostring(s.npc), tostring(got)) end
                end
            end
        end
    end
    assert(n > 10, "the drawings have stops")
    eq(#miss, 0, table.concat(miss, "; "))
end)

test("where am I: in the Vault of the Ravenian the Scholomance map opens on its floor", function()
    Fake({})
    local ns = Load()
    local view = ns.MapView("SCHOLO", {})
    local floor, stop
    for f, v in ipairs(view) do
        for _, s in ipairs(v.stops) do if s.npc == 10507 then floor, stop = f, s end end
    end
    assert(floor and floor > 1, "The Ravenian stands on a lower floor")
    local g = view[floor].geo
    local det = g[2] * g[6] - g[3] * g[5]
    local a, b = stop.x - g[4], stop.y - g[7]
    inside(ns, g[1], { 0, 0, 0 }, { direct = { (a * g[6] - g[3] * b) / det, (g[2] * b - a * g[5]) / det } })
    eq(ns.LocateFloor(view), floor, "not the first floor")
    eq(ns.MapFloor(view), floor)
end)

test("where am I: the map follows the player from floor to floor, a floor picked by its tab stays", function()
    Fake({})
    local ns = Load()
    journal(ns)
    ns.Set("arrow", true)
    local box = ns.Data.pos.floors[250]
    -- a spot of ForeverDungeonRoutes' rebuilt spire maps (frame of map 250) as a world point
    local function at(u, w) return { box[3] - w * (box[3] - box[2]), box[5] - u * (box[5] - box[4]) } end
    inside(ns, 229, { 0, 0, 0 }, { direct = { 78.4, -226 } })
    ns.NoteWing("UBRS")
    ns.home, ns.selected = false, "UBRS"
    ns.Toggle(); ns.ShowTab(5); ns.Refresh()
    local page = ns.MapPage()
    eq(page.drawn.key, "UBRS")
    local function tick(secs) for _ = 1, math.floor(secs / 0.1) do W.now = W.now + 0.1; ns.MapPlaceMe() end end
    tick(1.5)
    eq(ns.mapFloor, 1, "at the door: floor 1")
    -- Rend's arena (Blackrock Stadium)
    local rend = at(0.4842, 0.2551)
    UnitPosition = function() return rend[1], rend[2] end
    local f, sure = ns.LocateFloor(page.drawn.view)
    eq(f, 3, "Rend's arena is floor 3")
    assert(sure, "and that is sure")
    tick(0.5)
    eq(ns.mapFloor, 1, "not before it held a moment")
    tick(1)
    eq(ns.mapFloor, 3, "the map went to floor 3")
    eq(page.drawn.floor, 3, "and drew it")
    assert(page.canvas.me:IsShown(), "the arrow shows there")
    -- the player looks at floor 2 by its tab: it stays, without an arrow
    ns.MapShowFloor(2); ns.Refresh()
    tick(2)
    eq(ns.mapFloor, 2, "a floor picked by its tab stays")
    assert(not page.canvas.me:IsShown(), "no arrow on a floor the player is not on")
    -- the Beast's hall: the player's floor changed, the map follows again
    local beast = at(0.6349, 0.3102)
    UnitPosition = function() return beast[1], beast[2] end
    tick(1.5)
    eq(ns.mapFloor, 4, "the Beast's floor")
    -- a floor picked before the first place is found stays as well
    ns.MapFollowReset()
    ns.MapShowFloor(2); ns.Refresh()
    tick(2)
    eq(ns.mapFloor, 2, "picked before the place was found: it stays")
    UnitPosition = function() return rend[1], rend[2] end
    tick(1.5)
    eq(ns.mapFloor, 3, "until the player changes floors")
end)

test("where am I: where two drawn floors lie over each other, the height learned on each tells them apart", function()
    Fake({})
    local ns = Load()
    local view = ns.MapView("SCHOLO", {})
    local floor, stop
    for f, v in ipairs(view) do
        for _, s in ipairs(v.stops) do if s.npc == 10504 then floor, stop = f, s end end
    end
    eq(floor, 4, "Lord Alexi Barov's hall is floor 4")
    local g = view[floor].geo
    local det = g[2] * g[6] - g[3] * g[5]
    local a, b = stop.x - g[4], stop.y - g[7]
    local x, y = (a * g[6] - g[3] * b) / det, (g[2] * b - a * g[5]) / det
    inside(ns, g[1], { 0, 0, 0 }, { direct = { x, y } })
    UnitPosition = function() return x, y, 82 end
    local f, sure = ns.LocateFloor(view, "SCHOLO")
    eq(f, 4)
    assert(not sure, "floor 3's way runs over the same spot: not sure without heights")
    -- heights seen where each floor was sure
    ns.NoteFloorZ("SCHOLO", 3, 95); ns.NoteFloorZ("SCHOLO", 3, 99)
    ns.NoteFloorZ("SCHOLO", 4, 80); ns.NoteFloorZ("SCHOLO", 4, 84)
    f, sure = ns.LocateFloor(view, "SCHOLO")
    eq(f, 4); assert(sure, "the height says floor 4")
    UnitPosition = function() return x, y, 97 end
    f, sure = ns.LocateFloor(view, "SCHOLO")
    eq(f, 3); assert(sure, "the height says floor 3")
    UnitPosition = function() return x, y, 90 end
    f, sure = ns.LocateFloor(view, "SCHOLO")
    assert(not sure, "a height between the two tells nothing")
end)

test("where am I: at the door of Upper Blackrock Spire the map opens on floor 1 at its way in", function()
    Fake({})
    local ns = Load()
    local view = ns.MapView("UBRS", {})
    -- where the instance puts a player who comes in (map 229)
    inside(ns, 229, { 0, 0, 0 }, { direct = { 78.4, -226 } })
    eq(ns.LocateFloor(view), 1, "the first floor, not the second one over it")
    eq(ns.MapFloor(view), 1)
    local u, w = ns.GeoToFloor(view[1].geo, 78.4, -226)
    local s = view[1].start
    local d = math.sqrt(((u - s[1]) * 1503) ^ 2 + ((w - s[2]) * 1002) ^ 2)
    assert(d < 60, ("the arrow stands at the drawn way in, %d pixels off"):format(d))
    -- along the ways of the first two floors, which lie over each other, each floor stays its own
    for f = 1, 2 do
        local g = view[f].geo
        local det = g[2] * g[6] - g[3] * g[5]
        for _, sg in ipairs(view[f].segs) do
            local pts = sg.pts
            for i = 1, #pts - 3, 2 do
                local a, b = (pts[i] + pts[i + 2]) / 2 - g[4], (pts[i + 1] + pts[i + 3]) / 2 - g[7]
                inside(ns, 229, { 0, 0, 0 }, { direct = { (a * g[6] - g[3] * b) / det, (g[2] * b - a * g[5]) / det } })
                eq(ns.LocateFloor(view), f, "floor " .. f .. " half way along its route")
            end
        end
    end
end)

test("where am I: where the game gives the position, it is used as is and nothing is tracked", function()
    Fake({})
    local ns = Load()
    local v = ns.MapView("RFC", {})[1]
    local box = ns.Data.pos.floors[v.map]
    inside(ns, box[1], { 0, 0, 0 }, { direct = { box[3], box[5] } })
    local u, w, _, how = walk(ns, v, 0.2)
    eq(how, "game")
    assert(math.abs(u) < 1e-9 and math.abs(w) < 1e-9, "the frame's top left")
    eq(W.track.sets, 0, "no pin set")
end)

test("where am I: a camera that turns, standing and running, never sends the arrow away", function()
    for _, speed in ipairs({ 0, 7 }) do
        Fake({})
        local ns = Load()
        local v = ns.MapView("SFK", {})[1]
        local x, y, inst = spot(ns, v, 0.45, 0.55)
        local at, cam = { x, y, 60 }, { yaw = 1.2, pitch = 0.25, zoom = 12 }
        local spec = { speed = speed, cam = cam }
        inside(ns, inst, at, spec)
        walk(ns, v, 4)
        local seen, turned = 0, 0
        walk(ns, v, 5, function(dt)
            turned = turned + dt
            at[1] = at[1] + speed * dt
            if turned > 1 and turned < 3 then cam.yaw = cam.yaw + math.rad(90) * dt end
            local wx, wy = ns.LastPlace(W.now)
            if wx then
                seen = seen + 1
                local off = math.sqrt((wx - at[1]) ^ 2 + (wy - at[2]) ^ 2)
                assert(off < (speed == 0 and 3 or 16), ("speed %d: %.1f yards off after %.1f s"):format(speed, off, turned))
            end
        end)
        assert(seen > 75, "the arrow stays most of the time: " .. seen)
    end
end)

test("where am I: the Map tab shows the arrow at once, a floor of another wing and a hidden tab stop the measuring", function()
    -- a save of the first arrow (3.0 to 3.5) starts the new one switched on, once
    Fake({ db = { arrow = false, floorZ = { SCHOLO = { [3] = { 95, 99 } } }, keys = false } })
    local ns = Load()
    eq(ns.Get("arrow"), true, "on at first"); eq(ns.db.floorZ, nil, "the old heights go"); eq(ns.db.keys, false)
    journal(ns)
    local v = ns.MapView("DM", {})[1]
    local x, y, inst = spot(ns, v, 0.75, 0.75)
    inside(ns, inst, { x, y, 20 }, { quest = 9 })
    ns.home, ns.selected = false, "DM"
    ns.Toggle(); ns.ShowTab(5); ns.Refresh()
    local page = ns.MapPage()
    local me = page.canvas.me
    local function tick(secs) walk(ns, v, secs, function() ns.MapPlaceMe() end) end
    tick(5)
    assert(me:IsShown(), "the arrow shows")
    local px, py = ns.MapAt(page.drawnCam, 0.75, 0.75)
    assert(near(me.at[1], px, 0.02 * ns.MAP_PIC_W) and near(me.at[2], py, 0.02 * ns.MAP_PIC_H), "where the player stands")
    assert(me.arrow:IsShown() and not me.dot:IsShown(), "an arrow, since the way is known")
    -- another wing's map
    page.otherWing = true
    ns.MapPlaceMe()
    assert(not me:IsShown()); eq(W.track.quest, 9, "the quest comes back")
    page.otherWing = nil
    tick(1)
    eq(W.track.quest, nil, "measuring")
    page:GetScript("OnHide")()
    eq(W.track.quest, 9, "the page hid: measuring stops")
    ns.Set("arrow", false)
    ns.MapPlaceMe()
    assert(not me:IsShown()); eq(W.track.quest, 9, "switched off: nothing is tracked")
end)

test("the dungeon map in the world map: off by default, on M inside a dungeon, the game's map back", function()
    local W = Fake({ level = 20, instance = "party" })
    GetInstanceInfo = function() return "The Deadmines" end
    local ns = Load()
    journal(ns)
    local mapID, hidden = 291, 0
    WorldMapFrame = W.stub()
    rawset(WorldMapFrame, "GetMapID", function() return mapID end)
    rawset(WorldMapFrame, "ScrollContainer", W.stub())
    local opened = 0
    OpenWorldMap = function() opened = opened + 1 end
    HideUIPanel = function() hidden = hidden + 1 end
    eq(ns.Get("worldMap"), false, "off by default (alpha)")
    ns.db.runTracker = false -- the run tracker builds its own panel on entering
    local before = #W.frames
    W.Fire("PLAYER_ENTERING_WORLD")
    eq(#W.frames, before, "off: nothing is built on the world map")
    ns.Set("worldMap", true)
    ns.HookWorldMap()
    local poll = W.frames[#W.frames]
    local function open() poll:GetScript("OnShow")(poll); poll:GetScript("OnUpdate")(poll, 1) end
    open()
    eq(ns.WorldMapShown(), "DM", "M inside the dungeon shows our map")
    local page = ns.MapPage()
    assert(page:IsShown() and page.gameMap:IsShown(), "the page lies on the world map with Game map")
    eq(page.drawn and page.drawn.key, "DM", "drawn for the dungeon the player is in")
    -- a map addon (OpenMap) sets its own map a moment after the world map opened: ours stays
    W.now = W.now + 0.1
    mapID = 1415
    poll:GetScript("OnUpdate")(poll, 1)
    eq(ns.WorldMapShown(), "DM", "another addon's map in the first moment: ours stays")
    -- the player goes to another map in the world map: the game's map comes back, and ours again
    W.now = W.now + 3
    mapID = 1414
    poll:GetScript("OnUpdate")(poll, 1)
    eq(ns.WorldMapShown(), nil, "another map: the game's")
    assert(not page.gameMap:IsShown(), "Game map goes with it")
    mapID = 1415
    poll:GetScript("OnUpdate")(poll, 1)
    eq(ns.WorldMapShown(), "DM", "back on the dungeon's map: ours")
    -- Game map: the game's map until the world map opens again
    page.gameMap:GetScript("OnClick")(page.gameMap)
    poll:GetScript("OnUpdate")(poll, 1)
    eq(ns.WorldMapShown(), nil, "Game map gives the game's map")
    poll:GetScript("OnHide")(poll)
    mapID = 291
    open()
    eq(ns.WorldMapShown(), "DM", "the next M shows ours again")
    -- a second click on a boss opens its page in the journal and closes the world map
    ns.WorldMapToJournal()
    eq(ns.WorldMapShown(), nil)
    eq(hidden, 1, "the world map closes")
    eq(ns.TabNow(), 1, "on the bosses page")
    eq(ns.selected, "DM")
    -- outside a dungeon, or with the switch off: always the game's map
    W.instance = "none"
    open()
    eq(ns.WorldMapShown(), nil, "outside: the game's map")
    W.instance = "party"
    ns.Set("worldMap", false)
    open()
    eq(ns.WorldMapShown(), nil, "the switch stops it")
    eq(opened, 0, "the world map is never opened by us")
    WorldMapFrame, OpenWorldMap, HideUIPanel, GetInstanceInfo = nil, nil, nil, nil
end)

test("inside a dungeon the journal always opens on that dungeon's bosses", function()
    Fake({ level = 60 })
    local ns = Load()
    ns.Toggle()
    W.instance = "party"
    GetInstanceInfo = function() return "Scholomance" end
    ns.home = true
    ns.ShowTab(3)
    ns.Toggle()                       -- closed
    ns.Toggle()                       -- and opened again, inside
    eq(ns.selected, "SCHOLO"); eq(ns.home, false); eq(ns.TabNow(), 1)
    ns.ShowTab(2); ns.home = true
    ns.Toggle(); ns.Toggle()
    eq(ns.selected, "SCHOLO", "every time"); eq(ns.home, false); eq(ns.TabNow(), 1)
    -- an open that asks for another dungeon keeps it
    ns.Toggle()
    SlashCmdList.GULLIDUNGEONPREP("BRD")
    eq(ns.selected, "BRD", "/gdj KEY wins")
    GetInstanceInfo, W.instance = nil, "none"
end)

test("Scholomance's viewing room shares one loot pool, each boss keeps its own piece", function()
    Fake({ level = 60 })
    local ns = Load()
    local own = { [10505] = 16710, [11261] = 16684, [10901] = 16705, [10507] = 16716, [10504] = 16722 }
    local n = 0
    for _, b in ipairs(ns.Bosses("SCHOLO")) do
        if own[b.npc] or b.npc == 10502 then
            n = n + 1
            local has = {}
            for _, l in ipairs(b.loot) do has[l.item] = true end
            assert(has[14620] and has[18680], b.name .. " has the shared pool")
            for npc, item in pairs(own) do
                eq(has[item] == true, npc == b.npc, b.name .. ": only its own set piece")
            end
        end
    end
    eq(n, 6)
end)

test("inside an instance of several wings: the wing of the last kill, else the one opened last", function()
    Fake({ level = 60 })
    local ns = Load()
    W.instance = "party"
    GetInstanceInfo = function() return "Dire Maul" end
    eq(ns.CurrentDungeon().key, "DME", "nothing known: the first wing")
    ns.NoteWing("DMW")
    eq(ns.CurrentDungeon().key, "DMW", "the wing the player opened last")
    -- a boss of the north wing dies: the run is there
    local north = ns.Bosses("DMN")[1].npc
    assert(ns.NoteRunKill(north), "a boss of the map")
    eq(ns.CurrentDungeon().key, "DMN", "the last kill wins")
    local west = ns.Bosses("DMW")[1].npc
    ns.NoteRunKill(west)
    eq(ns.CurrentDungeon().key, "DMW", "then the next wing's kill")
    ns.NoteWing("DME")
    eq(ns.CurrentDungeon().key, "DMW", "a kill wins over what was opened")
    ns.db.run.at = time() - ns.RUN_GAP - 1
    eq(ns.CurrentDungeon().key, "DME", "an old run tells nothing")
    GetInstanceInfo, W.instance = nil, "none"
end)

test("a raid's run is its lockout: bosses stay dead for the id, go with a new id, and the lockout's kills join", function()
    Fake({ level = 60 })
    local ns = Load()
    W.instance = "raid"
    GetInstanceInfo = function() return "Hyjal Summit", "raid", 0, "", 20, 0, false, 9001 end
    local saved = {}
    GetNumSavedInstances = function() return #saved end
    GetSavedInstanceInfo = function(i)
        local s = saved[i]
        -- the game counts the time left down; a lockout that ran out is no longer locked
        local reset = s.ends and (s.ends - time()) or s.reset
        return s.name, s.id, reset, 0, reset > 0, false, 0, true, 20, "", #s.bosses, 0, false, s.map
    end
    GetSavedInstanceEncounterInfo = function(i, j)
        local b = saved[i].bosses[j]
        if b then return b[1], nil, b[2] end
    end
    local asked = 0
    RequestRaidInfo = function() asked = asked + 1 end
    local list = ns.Bosses("HYJAL")
    local first, second = list[1], list[2]
    assert(ns.IsRaid("HYJAL"), "a raid of the data")
    assert(ns.NoteRunKill(first.npc), "a raid boss dies")
    for _, fn in ipairs(W.timers) do fn() end
    assert(asked > 0, "the lockouts are asked for after a kill")
    -- the next evening: far past a dungeon's gap, the boss is still dead
    W.now = W.now + ns.RUN_GAP * 10
    assert(ns.RunKilled("HYJAL", first.npc), "a raid keeps its kills past the dungeon gap")
    -- the game lists the lockout: its id, its end and a kill made without us
    saved[1] = { name = "Hyjal Summit", id = 77, ends = W.now + 3600, map = 9001,
                 bosses = { { first.name, true }, { second.name, true }, { "Nobody", true } } }
    assert(ns.RaidSync(), "the lockout is taken")
    eq(ns.db.run.lock, 77)
    assert(ns.RunKilled("HYJAL", second.npc), "a kill of the lockout joins the run")
    assert(not ns.RaidSync(), "nothing new: nothing changes")
    -- the id runs out
    W.now = W.now + 3601
    assert(not ns.RunKilled("HYJAL", first.npc), "after the reset the boss lives")
    assert(ns.RaidSync(), "the old run goes")
    eq(ns.db.run, nil)
    -- another id of the same raid takes the old run away at once
    saved = {}
    ns.NoteRunKill(first.npc)
    ns.db.run.lock = 5
    saved[1] = { name = "Hyjal Summit", id = 6, reset = 9999, map = 9001, bosses = {} }
    assert(ns.RaidSync(), "another id")
    eq(ns.db.run, nil)
    -- coming in with a lockout and no run: its kills start one
    saved[1].bosses = { { second.name, true } }
    assert(ns.RaidSync(), "the lockout's kills start a run")
    assert(ns.RunKilled("HYJAL", second.npc) and not ns.RunKilled("HYJAL", first.npc))
    -- a dungeon's run still ends after its gap
    W.instance = "party"
    GetInstanceInfo = function() return "Dire Maul" end
    local north = ns.Bosses("DMN")[1].npc
    ns.NoteRunKill(north)
    W.now = W.now + ns.RUN_GAP + 1
    assert(not ns.RunKilled("DMN", north), "a dungeon's run is not a lockout")
    GetInstanceInfo, W.instance = nil, "none"
    GetNumSavedInstances, GetSavedInstanceInfo, GetSavedInstanceEncounterInfo, RequestRaidInfo = nil, nil, nil, nil
end)

test("a raid's Defeated marks are this character's own lockout: never another character's kills, also outside the raid", function()
    local W = Fake({ level = 60, guid = "Player-1-HUNTER" })
    local ns = Load()
    local list = ns.Bosses("HYJAL")
    local first, second = list[1], list[2]
    local saved = {}
    GetNumSavedInstances = function() return #saved end
    GetSavedInstanceInfo = function(i)
        local s = saved[i]
        return s.name, s.id, s.ends - time(), 0, true, false, 0, true, 20, "", #s.bosses, 0, false, s.map
    end
    GetSavedInstanceEncounterInfo = function(i, j)
        local b = saved[i].bosses[j]
        if b then return b[1], nil, b[2] end
    end
    -- the priest's run of an older version (no `who`): its lockout id is not the hunter's
    ns.db.run = { key = "HYJAL", at = time(), till = time() + 86400, lock = 18466314, inst = 2981,
                  killed = { [first.npc] = true } }
    ns.ForgetLocks()
    assert(not ns.RunKilled("HYJAL", first.npc), "the hunter has no lockout: nothing is Defeated")
    local _, dead = ns.RunProgress("HYJAL")
    eq(dead, 0)
    -- the priest's run of this version carries who made it
    ns.db.run.who = "Player-1-PRIEST"
    assert(not ns.RunKilled("HYJAL", first.npc), "another character's run is no run here")
    assert(not ns.RaidSync(), "and the lockout reading leaves it alone")
    eq(ns.db.run.who, "Player-1-PRIEST")
    -- the hunter's own lockout of Barrow Deeps, read outside the raid, with the game's title after the name
    local barrow = ns.Bosses("BARROW")[1]
    saved[1] = { name = "The Barrow Deeps", id = 5, ends = time() + 7200, map = ns.RAID_MAPS.BARROW,
                 bosses = { { barrow.name .. ", Keeper of Something", true } } }
    saved[2] = { name = "Hyjal Summit", id = 9, ends = time() + 7200, map = ns.RAID_MAPS.HYJAL,
                 bosses = { { second.name, true }, { first.name, false } } }
    W.Fire("UPDATE_INSTANCE_INFO")
    assert(ns.RunKilled("BARROW", barrow.npc), "a lockout's boss is Defeated outside the raid, also with a title")
    assert(ns.RunKilled("HYJAL", second.npc), "the other raid's own lockout counts too")
    assert(not ns.RunKilled("HYJAL", first.npc), "a boss alive in the lockout is not Defeated")
    -- the week ends: the marks go with it
    W.now = W.now + 7201
    assert(not ns.RunKilled("BARROW", barrow.npc), "the lockout ran out")
    GetNumSavedInstances, GetSavedInstanceInfo, GetSavedInstanceEncounterInfo = nil, nil, nil
end)

test("the contents: inside a dungeon its row and its instance's other wings come first, in every order", function()
    Fake({ level = 60 })
    local ns = Load()
    local all = ns.Dungeons(60)
    eq(ns.Contents(all, "level", 60, {})[1].head, ns.L.GRID_FITS, "outside: no such group")
    W.instance = "party"
    GetInstanceInfo = function() return "Stratholme" end
    ns.NoteWing("STRATU")
    for _, mode in ipairs({ "level", "reals", "bis", "quests" }) do
        local rows = ns.Contents(all, mode, 60, {}, true)
        eq(rows[1].head, ns.L.G_INSIDE, mode)
        eq(rows[2].d.key, "STRATU", mode .. ": where the player is")
        eq(rows[3].d.key, "STRATL", mode .. ": then the other wing")
        assert(rows[4].head or rows[4].fold, mode .. ": then the usual groups")
        local seen = 0
        for _, r in ipairs(rows) do if r.d and (r.d.key == "STRATU" or r.d.key == "STRATL") then seen = seen + 1 end end
        eq(seen, 2, mode .. ": each once")
    end
    GetInstanceInfo = function() return "Scholomance" end
    local rows = ns.Contents(all, "level", 60, {})
    eq(rows[2].d.key, "SCHOLO"); assert(rows[3].head, "one dungeon alone")
    GetInstanceInfo, W.instance = nil, "none"
end)

test("a boss a member of the group killed is dead in our run too, but never tells our wing", function()
    Fake({ level = 60 })
    local ns = Load()
    local living, undead = ns.Bosses("STRATL")[1], ns.Bosses("STRATU")[1]
    local sent = {}
    local oldInfo, oldChat, oldGroup = GetInstanceInfo, C_ChatInfo, IsInGroup
    local oldExists, oldName = UnitExists, UnitName
    GetInstanceInfo = function() return "Stratholme", "party", 1, "", 5, 0, false, 329 end
    C_ChatInfo = { SendAddonMessage = function(p, m, c) sent[#sent + 1] = p .. ":" .. c .. ":" .. m end,
        RegisterAddonMessagePrefix = function() end }
    IsInGroup = function() return true end
    UnitExists = function(u) return u == "party1" end
    UnitName = function(u) if u == "party1" then return "Bob" end return oldName(u) end
    -- our own kill goes to the group once, and tells our wing
    ns.NoteRunKill(living.npc)
    eq(sent[1], ("GulliDJ:PARTY:K\t%d\t329"):format(living.npc))
    ns.NoteRunKill(living.npc)
    eq(#sent, 1, "the same kill is told once")
    eq(ns.RunWing(ns.db.run), "STRATL")
    -- from outside the group, of another instance or garbled: nothing
    W.Fire("CHAT_MSG_ADDON", "GulliDJ", ("K\t%d\t329"):format(undead.npc), "WHISPER", "Eve-Realm")
    assert(not ns.RunKilled("STRATU", undead.npc), "a whisper from outside the group changes nothing")
    W.Fire("CHAT_MSG_ADDON", "GulliDJ", ("K\t%d\t1"):format(undead.npc), "PARTY", "Bob-Realm")
    assert(not ns.RunKilled("STRATU", undead.npc), "a kill in another instance changes nothing")
    W.Fire("CHAT_MSG_ADDON", "GulliDJ", "K\tx\t329", "PARTY", "Bob-Realm")
    -- Bob killed the undead side's boss: dead here too, not told back, and our wing stays
    W.Fire("CHAT_MSG_ADDON", "GulliDJ", ("K\t%d\t329"):format(undead.npc), "PARTY", "Bob-Realm")
    assert(ns.RunKilled("STRATU", undead.npc), "a member's kill joins the run")
    assert(ns.RunKilled("STRATL", living.npc), "our own kill stays")
    eq(#sent, 1, "a kill we were told of is not told again")
    eq(ns.RunWing(ns.db.run), "STRATL", "a member's kill never tells the wing we stand in")
    -- a run only members told of has no wing of ours
    ns.ResetRun()
    W.Fire("CHAT_MSG_ADDON", "GulliDJ", ("K\t%d\t329"):format(undead.npc), "PARTY", "Bob-Realm")
    assert(ns.RunKilled("STRATU", undead.npc))
    eq(ns.RunWing(ns.db.run), nil)
    -- an old save without the wing kept apart takes its last kill
    eq(ns.RunWing({ key = "STRATU", at = time(), killed = { [1] = true } }), "STRATU")
    GetInstanceInfo, C_ChatInfo, IsInGroup = oldInfo, oldChat, oldGroup
    UnitExists, UnitName = oldExists, oldName
end)

test("the boss list tells this run only: skulls for the dead, cleared by a reset, the wings share a run", function()
    Fake({ level = 60 })
    local ns = Load()
    ns.db.slain = {}
    local list = ns.Bosses("STRATL")
    local first, second = list[1], list[2]
    ns.db.slain[first.npc] = 5                         -- killed five times before, not in this run
    local b = ns.Bosses("STRATL")[1]
    eq(b.kills, 5); eq(b.run, false, "a lifetime kill is no mark of the run")
    local run, dead = ns.RunProgress("STRATL")
    eq(dead, 0); assert(#run >= 5, "a skull per boss of the way")
    assert(ns.NoteRunKill(first.npc), "a boss of the journal joins the run")
    eq(ns.Bosses("STRATL")[1].run, true)
    run, dead = ns.RunProgress("STRATL")
    eq(dead, 1); eq(run[1], true); eq(run[2], false)
    -- the other wing of the instance keeps the marks, and its kill is the run's wing
    local undead = ns.Bosses("STRATU")[1]
    ns.NoteRunKill(undead.npc)
    eq(ns.db.run.key, "STRATU")
    assert(ns.RunKilled("STRATL", first.npc), "the first wing's skull stays")
    assert(ns.RunKilled("STRATU", undead.npc))
    assert(not ns.RunKilled("SCHOLO", first.npc), "another dungeon's run is empty")
    -- the window draws it (the list, the header's skulls, the stamp)
    ns.home, ns.selected, ns.boss = false, "STRATL", first.npc
    ns.Toggle(); ns.ShowTab(1); ns.Refresh()
    -- the game says the instance was reset: every mark goes; another system line changes nothing
    W.Fire("CHAT_MSG_SYSTEM", "You have joined the party.")
    assert(ns.RunKilled("STRATL", first.npc))
    assert(ns.IsResetText("Stratholme has been reset."))
    assert(not ns.IsResetText("Stratholme has been reset. Really?"))
    local old = issecretvalue
    issecretvalue = function(v) return v == "hidden" end
    assert(not ns.IsResetText("hidden"), "a secret line is never read")
    issecretvalue = old
    W.Fire("CHAT_MSG_SYSTEM", "Stratholme has been reset.")
    assert(not ns.RunKilled("STRATL", first.npc), "the reset cleared the run")
    local _, d2 = ns.RunProgress("STRATL")
    eq(d2, 0)
    eq(ns.Slain(first.npc), 6, "the lifetime count stays, with this run's kill")
    -- only the leader sees that line: Instance Limit tells the group, and that clears it too
    ns.NoteRunKill(first.npc)
    W.Fire("CHAT_MSG_ADDON", "GulliIL", "RESET\tStratholme", "WHISPER", "Eve-Realm")
    assert(ns.RunKilled("STRATL", first.npc), "a whisper from outside the group changes nothing")
    W.Fire("CHAT_MSG_ADDON", "GulliIL", "STATE\t3\t99\t0", "PARTY", "Eve-Realm")
    assert(ns.RunKilled("STRATL", first.npc), "another message of that prefix changes nothing")
    local oldExists, oldName = UnitExists, UnitName
    UnitExists = function(u) return u == "party1" end
    UnitName = function(u) if u == "party1" then return "Bob" end return oldName(u) end
    W.Fire("CHAT_MSG_ADDON", "GulliIL", "RESET\tStratholme", "PARTY", "Bob-Realm")
    assert(not ns.RunKilled("STRATL", first.npc), "the leader's reset reached the run")
    UnitExists, UnitName = oldExists, oldName
    -- a boss of the run that fights again lives again: a new run
    W.Fire("ENCOUNTER_END", 2741, "Rhahk'Zor", 1, 5, 1)
    ns.NoteRunKill(1763)
    assert(ns.RunKilled("DM", 644) and ns.RunKilled("DM", 1763))
    W.Fire("ENCOUNTER_START", 2741, "Rhahk'Zor", 1, 5)
    assert(not ns.RunKilled("DM", 644) and not ns.RunKilled("DM", 1763), "the pull of a dead boss starts a new run")
    -- the arena is one stop: any of its bosses is the whole group's; the viewing room's six each their own
    local ring = ns.BossGroup(9027) or ns.BossGroup(9031)
    if ring and ring.reals == 1 then
        ns.NoteRunKill(ring.npcs[2])
        for _, n in ipairs(ring.npcs) do assert(ns.RunKilled("BRD", n), "the arena is done") end
    end
    ns.NewRun("SCHOLO")
    ns.NoteRunKill(10505)
    assert(ns.RunKilled("SCHOLO", 10505) and not ns.RunKilled("SCHOLO", 10901), "each of the six has its own mark")
    eq(ns.QualityRing(1), ns.Skin.RING, "a plain item keeps the ring")
    assert(ns.QualityRing(3) ~= ns.Skin.RING, "a rare item's ring has its colour")
    ns.Toggle()
end)

test("the run: a number in a creature GUID never resets it (Scholomance), a dead boss alive again does", function()
    local W = Fake({ level = 20, areas = AREAS, map = { best = 1454, maps = MAPS, pos = { 0.5, 0.5 } }, instance = "party" })
    local money = 500
    GetMoney = function() return money end
    GetInstanceInfo = function() return "The Deadmines", "party", 1, "", 5, 0, false, 36 end
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    W.guids = { target = "Creature-0-4170-36-2000-646-00001111" }
    W.Fire("PLAYER_TARGET_CHANGED")
    W.Fire("ENCOUNTER_END", 2741, "Rhahk'Zor", 1, 5, 1)
    W.Fire("CHAT_MSG_MONEY", "x"); money = 600; W.Fire("PLAYER_MONEY")
    local at = ns.db.runStat.at
    eq(ns.RunTrackerView().money, 100)
    -- the next room: a new area, and its creatures carry another number, in every way a
    -- creature is seen (target, mouseover, nameplate, a looted corpse) and however many
    W.now = W.now + 600
    W.Fire("ZONE_CHANGED_NEW_AREA")
    for i = 1, 6 do
        W.guids = { target = "Creature-0-4170-36-2417-647-0000222" .. i }
        W.Fire("PLAYER_TARGET_CHANGED")
        W.guids = { mouseover = "Creature-0-4170-36-2418-647-0000333" .. i }
        W.Fire("UPDATE_MOUSEOVER_UNIT")
        ns.SawCopy("Creature-0-4170-36-2419-647-0000444" .. i)
    end
    assert(ns.Run("DM").killed[644], "the kill stays")
    eq(ns.RunTrackerView().money, 100, "the coins stay")
    eq(ns.db.runStat.at, at, "the time in the dungeon goes on")
    ns.NoteRunKill(645)
    assert(ns.Run("DM").killed[644] and ns.Run("DM").killed[645], "a kill in the next room joins the same run")
    -- a companion that came along from the world tells nothing
    eq(ns.SawCopy("Creature-0-4170-0-9-7555-00005555"), false)
    assert(ns.Run("DM").killed[644])
    -- out and in again, only numbers never seen: still no reset, a number proves nothing
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    for i = 1, 6 do ns.SawCopy("Creature-0-4170-36-3105-646-0000777" .. i) end
    assert(ns.Run("DM").killed[644] and ns.Run("DM").killed[645], "unknown numbers after coming back in reset nothing")
    eq(ns.RunTrackerView().money, 100)
    -- the boss that died lies dead under the mouse: nothing
    local dead, foe = true, true
    UnitIsDead = function() return dead end
    UnitCanAttack = function() return foe end
    W.guids = { mouseover = "Creature-0-4170-36-2000-644-00001111" }
    W.Fire("UPDATE_MOUSEOVER_UNIT")
    assert(ns.Run("DM").killed[644], "a corpse resets nothing")
    -- a boss's corpse nobody of us looted marks it dead in the run (owner's report of 2026-12-09)
    W.guids = { mouseover = "Creature-0-4170-36-2000-646-00001111" }
    W.Fire("UPDATE_MOUSEOVER_UNIT")
    assert(ns.Run("DM").killed[646], "a corpse in sight is a kill of the run")
    W.guids = { mouseover = "Creature-0-4170-36-2000-644-00001111" }
    -- it stands alive again: the instance was reset, a new run from zero
    dead = false
    W.Fire("UPDATE_MOUSEOVER_UNIT")
    eq(next(ns.Run("DM").killed), nil, "a dead boss alive again: a new run")
    eq(ns.RunTrackerView().money, 0)
    UnitIsDead, UnitCanAttack = nil, nil
    GetInstanceInfo, W.guids = nil, nil
end)

test("a partner's death never takes its boss, still alive, for a reset (the Time-Lost Battalion)", function()
    Fake({ level = 60, areas = AREAS, instance = "raid" })
    local ns = Load()
    local bandalar, boss, partner
    for _, b in ipairs(ns.Data.boss.HYJAL) do
        if b[2]:find("^Bandalar") then bandalar = b[1] end
    end
    boss, partner = 250081, 250080
    assert(bandalar, "Bandalar is a boss of Hyjal")
    eq(ns.BossMain(261790), boss, "Astraea stands for her fight")
    eq(ns.BossMain(250071), 257638, "Stormwraith for Sylvestris")
    eq(ns.BossMain(259912), 278397, "Sonya's other id")
    eq(ns.ObjectBoss("GameObject-0-1-1-1-651023-1"), 278397, "Sonya's cache is hers")
    for _, id in pairs(ns.LOOT_OBJECTS) do assert(ns.BossDungeon(id), "a cache's boss is in the journal: " .. id) end
    for _, id in pairs(ns.KILL_ALIAS) do assert(ns.BossDungeon(id), "an alias stands for a boss: " .. id) end
    ns.NoteRunKill(bandalar)
    ns.NoteRunKill(partner)
    eq(ns.SeenAlive(boss), false, "Vaelorian still fights on")
    assert(ns.db.run.killed[bandalar], "Bandalar stays dead")
    ns.NoteRunKill(boss)
    eq(ns.Slain(boss), 1, "one fight, one kill")
    ns.NoteRunKill(partner)
    eq(ns.SeenAlive(boss), true, "dead by its own id and alive again: a reset")
    assert(not ns.db.run.killed[bandalar])
    -- a wipe after the partner's death: the next pull is no reset either
    local enc, other
    for _, f in ipairs(ns.Data.map.ST.stops) do
        if f[5] == 5721 then enc = f[6] elseif f[1] == "boss" and ns.BossMain(f[5]) == f[5] then other = f[5] end
    end
    ns.NewRun("ST")
    ns.NoteRunKill(other)
    ns.NoteRunKill(5720)
    eq(ns.OnEncounterStart(enc), false, "Dreamscythe was never dead")
    local run = ns.Run("ST")
    assert(run.killed[other] and not run.killed[5721], "only the mark of the fight that goes on is gone")
    ns.OnEncounterEnd(enc, 1)
    assert(ns.Run("ST").killed[5721], "the kill counts")
    eq(ns.Slain(5721), 1, "once")
    eq(ns.OnEncounterStart(enc), true, "a boss dead by its own id that fights again: a new run")
end)

test("the run tracker: coins picked up and experience of one run, zero after a reset", function()
    local W = Fake({ level = 20, areas = AREAS, instance = "party" })
    local money, xp, max = 500, 100, 1000
    GetMoney = function() return money end
    UnitXP = function() return xp end
    UnitXPMax = function() return max end
    GetInstanceInfo = function() return "The Deadmines", "party", 1, "", 5, 0, false, 36 end
    local ns = Load()
    local before = #W.frames
    eq(ns.Get("runTracker"), true, "on at first (owner's decision)")
    W.instance = "none"
    eq(ns.RunTrackerView(), nil, "nothing before the character is inside")
    W.instance = "party"
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    assert(#W.frames > before and ns.RunFrame():IsShown(), "inside a dungeon it shows by itself")
    local function view() return ns.RunTrackerView() end
    eq(view().key, "DM")
    -- money with no loot line is no loot; the line makes it count, before or after
    money = 600; W.Fire("PLAYER_MONEY")
    eq(view().money, 0, "a gain alone waits")
    W.Fire("CHAT_MSG_MONEY", "You loot 1 Silver")
    eq(view().money, 100, "the loot line counts it")
    W.now = W.now + 30
    W.Fire("CHAT_MSG_MONEY", "Your share of the loot is 50 Copper.")
    money = 650; W.Fire("PLAYER_MONEY")
    eq(view().money, 150, "the line first, then the money")
    -- a sale, a trade: no loot line near it
    W.now = W.now + 30
    money = money + 5000; W.Fire("PLAYER_MONEY")
    W.now = W.now + 30
    W.Fire("CHAT_MSG_MONEY", "You loot 1 Copper")
    eq(view().money, 150, "money long before a loot line is not loot")
    money = money + 1; W.Fire("PLAYER_MONEY")
    eq(view().money, 151)
    -- a vendor window open: never
    W.now = W.now + 30
    MerchantFrame = { IsShown = function() return true end }
    W.Fire("CHAT_MSG_MONEY", "x"); money = money + 900; W.Fire("PLAYER_MONEY")
    MerchantFrame = nil
    eq(view().money, 151, "nothing at a vendor")
    -- a quest's reward is no loot, also with a loot line beside it
    W.now = W.now + 30
    W.Fire("QUEST_TURNED_IN", 1, 100, 300)
    W.Fire("CHAT_MSG_MONEY", "x"); money = money + 300; W.Fire("PLAYER_MONEY")
    eq(view().money, 151, "a quest reward is not counted")
    -- experience: what the bar gained, a level up adds the rest of the old level
    xp = 400; W.Fire("PLAYER_XP_UPDATE", "player")
    eq(view().xp, 300)
    xp, max = 50, 2000; W.Fire("PLAYER_XP_UPDATE", "player")
    eq(view().xp, 950, "a level up: the rest of the old level and the new bar")
    assert(view().showXP, "a levelling character sees experience")
    W.level = 60
    assert(not view().showXP, "at the top level the experience tile goes")
    W.level = 20
    -- the copy: the first creature seen names it, the same copy keeps the numbers
    W.guids = { target = "Creature-0-4170-36-2000-646-00001111" }
    W.Fire("PLAYER_TARGET_CHANGED")
    eq(view().money, 151, "the copy is known: the numbers stay")
    W.Fire("PLAYER_ENTERING_WORLD", false, true)
    W.guids = { target = "Creature-0-4170-36-2000-647-00002222" }
    W.Fire("PLAYER_TARGET_CHANGED")
    eq(view().money, 151, "a reload in the same copy keeps them")
    eq(view().xp, 950)
    -- another number after coming back in proves nothing; the game's reset line starts from zero
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    for i = 3, 8 do
        W.guids = { mouseover = "Creature-0-4170-36-3105-646-0000333" .. i }
        W.Fire("UPDATE_MOUSEOVER_UNIT")
    end
    eq(view().money, 151, "another number: the coins stay")
    W.Fire("CHAT_MSG_SYSTEM", "The Deadmines has been reset.")
    eq(view().money, 0, "a reset: the coins start from zero")
    eq(view().xp, 0)
    -- a secret amount is never counted
    local old = issecretvalue
    issecretvalue = function(v) return v == 777777 end
    W.Fire("CHAT_MSG_MONEY", "x"); money = 777777; W.Fire("PLAYER_MONEY")
    issecretvalue = old
    eq(view().money, 0, "a secret amount is left alone")
    -- outside: nothing shows, nothing counts
    W.instance = "none"
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    assert(not ns.RunFrame():IsShown(), "outside a dungeon the tracker hides")
    eq(ns.RunTrackerView(), nil)
    W.guids, GetMoney, UnitXP, UnitXPMax, GetInstanceInfo = nil, nil, nil, nil, nil
end)

test("the run tracker: each dungeon and each copy counts its own coins", function()
    local W = Fake({ level = 60, areas = AREAS, instance = "party" })
    local money, map = 500, 230
    GetMoney = function() return money end
    GetInstanceInfo = function() return "Blackrock Depths", "party", 1, "", 5, 0, false, map end
    GulliFarmTrack = { api = 1, Items = function() return {} end, Worth = function() return 0, 0 end }
    local ns = Load()
    local function loot(n)
        money = money + n; W.Fire("PLAYER_MONEY"); W.Fire("CHAT_MSG_MONEY", "x"); W.now = W.now + 30
    end
    local function out() W.instance = "none"; W.Fire("PLAYER_ENTERING_WORLD", false, false) end
    local function enter(m) map = m; W.instance = "party"; W.Fire("PLAYER_ENTERING_WORLD", false, false) end
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    loot(100)
    eq(ns.RunStat().money, 100)
    out(); W.now = W.now + 60; enter(329); loot(200)
    eq(ns.RunStat().money, 200, "another dungeon starts from zero")
    out(); W.now = W.now + 60; enter(429); loot(300)
    eq(ns.RunStat().money, 300)
    -- the worth of the loot was just asked; money that comes without a loot line is still no loot
    W.now = W.now + 100
    assert(ns.RunLoot(), "the loot tile asks Farm Tracker")
    money = money + 5000; W.Fire("PLAYER_MONEY")
    eq(ns.RunStat().money, 300, "a gain right after the loot tile drew is not looted coins")
    -- a walk out and back in keeps the copy's coins; the same dungeon the next day is another copy
    out(); W.now = W.now + 60; enter(429)
    eq(ns.RunStat().money, 300, "out and back in: the same copy")
    out(); W.now = W.now + ns.RUN_GAP + 1; enter(429)
    eq(ns.RunStat().money, 0, "hours later with no reset line: another copy")
    -- a raid's run is its lockout: a long break keeps its coins
    W.instance = "raid"; map = 9001; W.Fire("PLAYER_ENTERING_WORLD", false, false); loot(40)
    W.instance = "none"; W.Fire("PLAYER_ENTERING_WORLD", false, false)
    W.now = W.now + ns.RUN_GAP + 1
    W.instance = "raid"; W.Fire("PLAYER_ENTERING_WORLD", false, false)
    eq(ns.RunStat().money, 40, "a raid keeps its coins over a break")
    GulliFarmTrack, GetMoney, GetInstanceInfo = nil, nil, nil
end)

test("the run tracker: the loot's worth from Farm Tracker and today's Reals in the corner", function()
    local W = Fake({ level = 60, areas = AREAS, instance = "party" })
    local money = 500
    GetMoney = function() return money end
    GetInstanceInfo = function() return "Blackrock Depths", "party", 1, "", 5, 0, false, 230 end
    GulliFarmTrack = nil
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    local v = ns.RunTrackerView()
    eq(v.key, "BRD")
    eq(v.loot, nil, "without Farm Tracker there is no worth")
    -- today's Reals of the dungeon
    local all = ns.Reals("BRD")
    assert(all.total > 0)
    eq(v.reals.got, 0); eq(v.reals.total, all.total)
    eq(ns.NoteReal(all.bosses[1].npc), true)
    eq(ns.RunTrackerView().reals.got, 1, "a looted boss counts")
    -- Farm Tracker: what it had before the character came in is not the run's
    local items, asked = { [100] = 5 }, 0
    GulliFarmTrack = { api = 1,
        Items = function() local o = {} for k, n in pairs(items) do o[k] = n end return o end,
        Worth = function(list)
            asked = asked + 1
            local t = 0
            for _, n in pairs(list) do t = t + n * 10 end
            return t, 0
        end }
    eq(ns.RunTrackerView().loot.total, 0, "the first look only notes what was there")
    items[100], items[200] = 7, 1
    v = ns.RunTrackerView()
    eq(v.loot.items, 30, "two more of one and a new one"); eq(v.loot.total, 30)
    local n = asked
    ns.RunTrackerView()
    eq(asked, n, "the worth is not asked again while nothing came")
    money = 600; W.Fire("PLAYER_MONEY"); W.Fire("CHAT_MSG_MONEY", "x")
    v = ns.RunTrackerView()
    eq(v.loot.coins, 100); eq(v.loot.total, 130, "coins and items together")
    -- Farm Tracker's session started anew: the run keeps what it had
    items = {}
    eq(ns.RunTrackerView().loot.items, 30)
    items[100] = 1
    eq(ns.RunTrackerView().loot.items, 40)
    -- the panel draws the tile and the corner
    ns.RefreshRun(true)
    local f = ns.RunFrame()
    assert(f.loot:IsShown() and f.reals:IsShown())
    -- a reset starts from zero
    ns.RunStatReset()
    eq(ns.RunTrackerView().loot.total, 0)
    -- a broken or older Farm Tracker is no error
    GulliFarmTrack = { api = 1, Items = function() error("x") end, Worth = function() error("y") end }
    eq(ns.RunTrackerView().loot, nil)
    GulliFarmTrack = { api = 1 }
    eq(ns.RunTrackerView().loot, nil)
    -- below the top level and in a dungeon without Reals there is no corner
    W.level = 50
    eq(ns.RunReals("BRD"), nil)
    W.level = 60
    eq(ns.RunReals("DM"), nil)
    GulliFarmTrack, GetMoney, GetInstanceInfo = nil, nil, nil
end)

test("the run tracker: circles, the wing by a boss seen, My BiS List's count, switch, combat", function()
    local W = Fake({ level = 60, areas = AREAS, instance = "party" })
    GetInstanceInfo = function() return "Stratholme", "party", 1, "", 5, 0, false, 329 end
    local ns = Load()
    local outside = #W.frames
    W.instance = "none"
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    eq(#W.frames, outside, "outside a dungeon nothing is built")
    W.instance = "party"
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    local v = ns.RunTrackerView()
    eq(v.key, "STRATL", "nothing tells the wing: the first one")
    assert(v.guess, "and it says it is a guess")
    assert(not v.showXP, "level 60: no experience")
    -- a boss of the other wing in the target: its wing, and its name for the macro
    local undead = ns.Data.boss.STRATU[1]
    UnitName = function(u) if u == "target" then return "Барон" end if u == "player" then return "Tester" end end
    W.guids = { target = "Creature-0-4170-329-55-" .. undead[1] .. "-00001111" }
    W.Fire("PLAYER_TARGET_CHANGED")
    v = ns.RunTrackerView()
    eq(v.key, "STRATU", "a boss seen tells the wing")
    assert(not v.guess, "no guess any more")
    eq(v.bosses[1].names[1], "Барон", "the name seen on the creature goes into the macro")
    eq(ns.RunMacro(v.bosses[1].names):sub(1, 13), "/targetexact ")
    -- a kill in the first wing wins over what was seen
    local living = ns.Data.boss.STRATL[1]
    ns.NoteRunKill(living[1])
    v = ns.RunTrackerView()
    eq(v.key, "STRATL", "the wing of the last kill")
    assert(v.bosses[1].dead and not v.bosses[1].next, "the killed boss stays, marked dead")
    assert(v.bosses[2].next, "the next boss is the first one alive")
    eq(v.dead, 1)
    for _, c in ipairs(v.bosses) do assert(not c.rare, "bosses and rares apart") end
    for _, c in ipairs(v.rares) do assert(c.rare) end
    -- My BiS List: only upgrades not owned count, per boss
    local second = ns.Data.boss.STRATL[2]
    local a, b = second[9][1][1], second[9][2][1]
    GulliMyBisList = { api = 1, Wants = function(opts)
        assert(opts.level, "the list of the character's stage")
        return { { item = a, slot = "HEAD", slotName = "Head", rank = 1 },
                 { item = b, slot = "NECK", slotName = "Neck", rank = 2, worse = true } }
    end }
    ns.BisStale()
    v = ns.RunTrackerView()
    eq(#v.bosses[2].bis, 1, "one upgrade drops from the boss; a worse item is not counted")
    eq(v.bosses[2].bis[1].item, a)
    local tip = ns.RunTip(v.bosses[2], v.total)
    local found
    for _, line in ipairs(tip) do if line.item == a then found = true end end
    assert(found, "the tooltip names the item")
    GulliMyBisList.Wants = function() error("boom") end
    ns.BisStale()
    eq(#ns.RunTrackerView().bosses[2].bis, 0, "a broken list is no error")
    GulliMyBisList = nil
    ns.BisStale()
    -- the panel: a secure button per circle, out of combat only
    ns.RefreshRun(true)
    local frame, secure = ns.RunFrame(), ns.RunSecure()
    assert(frame:IsShown(), "shown")
    local circles = 0
    for _, c in ipairs(frame.circles) do if c:IsShown() then circles = circles + 1 end end
    eq(circles, #v.bosses + #v.rares)
    local aimed = 0
    for _, s in ipairs(secure) do if rawget(s, "c") then aimed = aimed + 1 end end
    eq(aimed, circles, "a target button over every circle")
    W.combat = true
    local had = rawget(secure[1], "c")
    ns.NoteRunKill(undead[1])
    ns.RefreshRun(true)
    eq(ns.RunTrackerView().key, "STRATU")
    eq(rawget(secure[1], "c"), had, "in a fight the secure buttons are left alone")
    eq(ns.AimRun(), false)
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    assert(rawget(secure[1], "c") ~= had, "after the fight they follow the circles")
    -- the cross hides it for this visit; the next entry shows it again
    ns.runClosed = true
    ns.RefreshRun(true)
    assert(not frame:IsShown(), "closed by its cross")
    W.instance = "none"; W.Fire("PLAYER_ENTERING_WORLD", false, false)
    W.instance = "party"; W.Fire("PLAYER_ENTERING_WORLD", false, false)
    assert(frame:IsShown(), "the next visit shows it again")
    -- the switch stops it
    ns.Set("runTracker", false)
    assert(not frame:IsShown(), "switched off: hidden")
    for _, s in ipairs(secure) do assert(not rawget(s, "c"), "and no target button stays") end
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    assert(not frame:IsShown(), "switched off: entering shows nothing")
    -- the Unlock mode shows a sample to place, also outside
    W.instance = "none"; W.Fire("PLAYER_ENTERING_WORLD", false, false)
    ns.MoveRun(true)
    assert(frame:IsShown() and ns.RunTrackerView(true).sample, "a sample in the Unlock mode")
    ns.MoveRun(false)
    assert(not frame:IsShown())
    GetInstanceInfo = nil
end)

test("the run tracker: the arrows pick a wing by hand, a newer sign takes it back, nothing is saved", function()
    local W = Fake({ level = 60, areas = AREAS, instance = "party" })
    GetInstanceInfo = function() return "Dire Maul", "party", 1, "", 5, 0, false, 429 end
    local realTime, now = time, os.time()
    time = function() return now end
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    local v = ns.RunTrackerView()
    eq(v.how, "guess")
    eq(#v.wings, 3, "Dire Maul has three wings")
    local order = { v.wings[1], v.wings[2], v.wings[3] }
    local at
    for i, k in ipairs(order) do if k == v.key then at = i end end
    -- the arrow to the right: the next wing of the list, by hand
    eq(ns.StepWing(1), order[at % 3 + 1])
    v = ns.RunTrackerView()
    eq(v.key, order[at % 3 + 1], "the tracker shows the wing picked")
    eq(v.how, "manual", "and says it is the player's pick")
    assert(not v.guess, "no guess")
    eq(ns.RunTrackerView().wings[1], order[1], "the list keeps its order whatever wing shows")
    eq(ns.StepWing(-1), order[at], "the arrow to the left goes back")
    eq(ns.StepWing(-1), order[(at - 2) % 3 + 1], "and round the list")
    local picked = ns.RunTrackerView().key
    eq(ns.db.wing and ns.db.wing["Dire Maul"], nil, "the pick is no saved wing")
    for k, x in pairs(ns.db) do assert(x ~= picked or k == "tracker", "nothing saved names the pick: " .. tostring(k)) end
    -- the panel: an arrow on each side of the name, and the line under it
    ns.RefreshRun(true)
    local frame = ns.RunFrame()
    assert(frame.prev:IsShown() and frame.next:IsShown(), "the arrows show in a dungeon of wings")
    assert(frame.guess:IsShown(), "the line says how the wing is known")
    eq(frame.guess.text:GetText(), ns.L.RUN_MANUAL)
    frame.next:GetScript("OnClick")(frame.next)
    eq(ns.RunTrackerView().key, order[at], "a click on the arrow steps")
    -- in a fight the circles' secure buttons cannot follow: the click waits for its end
    W.combat = true
    frame.next:GetScript("OnClick")(frame.next)
    eq(ns.RunTrackerView().key, order[at], "nothing in a fight")
    eq(#W.blocked, 0, "and nothing the game would refuse")
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    eq(ns.RunTrackerView().key, order[at % 3 + 1], "after the fight it steps")
    -- a sign in the same second as the pick is not newer; a later one takes the wing back
    local other = order[(at + 1) % 3 + 1]
    local boss = ns.Data.boss[other][1]
    UnitName = function(u) if u == "target" then return "Boss" end if u == "player" then return "Tester" end end
    now = now + 5
    W.guids = { target = "Creature-0-4170-429-55-" .. boss[1] .. "-00001111" }
    W.Fire("PLAYER_TARGET_CHANGED")
    v = ns.RunTrackerView()
    eq(v.key, other, "a boss of another wing seen after the pick: its wing")
    eq(v.how, "seen")
    eq(ns.manualWing, nil, "the pick is gone")
    -- a pick against that sign holds while nothing new comes
    now = now + 5
    ns.StepWing(1)
    local mine = ns.RunTrackerView().key
    assert(mine ~= other)
    now = now + 60
    eq(ns.RunTrackerView().key, mine, "an old sign never takes the pick back")
    -- a kill after the pick does
    now = now + 5
    ns.NoteRunKill(boss[1])
    v = ns.RunTrackerView()
    eq(v.key, other, "a kill after the pick: its wing")
    eq(v.how, "kill")
    -- leaving through a loading screen forgets a pick
    now = now + 5
    ns.StepWing(1)
    assert(ns.manualWing)
    W.instance = "none"
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    eq(ns.manualWing, nil, "outside: no pick")
    -- a dungeon without wings has no arrows and no line
    W.instance = "party"
    GetInstanceInfo = function() return "Scholomance", "party", 1, "", 5, 0, false, 289 end
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    v = ns.RunTrackerView()
    eq(v.wings, nil)
    eq(ns.StepWing(1), nil, "nothing to step through")
    ns.RefreshRun(true)
    assert(not frame.prev:IsShown() and not frame.next:IsShown() and not frame.guess:IsShown())
    time, GetInstanceInfo = realTime, nil
end)

test("the map's wing picker shows another wing's map, in the journal and on M; the tracker stays", function()
    local W = Fake({ level = 60, areas = AREAS, instance = "party" })
    GetInstanceInfo = function() return "Stratholme", "party", 1, "", 5, 0, false, 329 end
    local ns = Load()
    ns.db.runTracker = false
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    local living = ns.Data.boss.STRATL[1]
    ns.NoteRunKill(living[1])
    eq(ns.CurrentDungeon().key, "STRATL")
    eq(ns.MapWings("SCHOLO"), nil, "a dungeon without wings has no picker")
    local list, here = ns.MapWings("STRATL")
    eq(#list, 2)
    eq(here, "STRATL")
    assert(list[1].on and list[1].here and not list[2].on, "the wing shown and the tracker's wing")
    eq(list[2].name, ns.L.WING_UNDEAD)
    -- the journal's Map tab
    ns.home, ns.selected = false, "STRATL"
    ns.Toggle(); ns.ShowTab(5); ns.Refresh()
    local page = ns.MapPage()
    assert(page.wings:IsShown(), "the picker shows")
    assert(not page.wingBack:IsShown(), "on the player's wing there is no way back to show")
    local wing = ns.db.wing and ns.db.wing.Stratholme
    page.wings.parts[2]:GetScript("OnClick")(page.wings.parts[2])
    eq(page.drawn.key, "STRATU", "the other wing's map")
    eq(ns.selected, "STRATU", "the journal is on that wing")
    eq(ns.CurrentDungeon().key, "STRATL", "the tracker's wing stays")
    eq(ns.db.wing and ns.db.wing.Stratholme, wing, "and it is no pick of the wing to guess")
    assert(page.wingBack:IsShown() and page.otherWing == true, "the way back shows, and no arrow is drawn there")
    assert(page.wingBack.text:GetText():find(ns.L.WING_LIVING, 1, true), "it names the player's wing")
    page.wingBack:GetScript("OnClick")(page.wingBack)
    eq(page.drawn.key, "STRATL", "back on the player's wing")
    ns.Toggle()
    -- on the world map: only our layer changes, and the next open forgets it
    local mapID = 317
    WorldMapFrame = W.stub()
    rawset(WorldMapFrame, "GetMapID", function() return mapID end)
    rawset(WorldMapFrame, "ScrollContainer", W.stub())
    ns.Set("worldMap", true)
    ns.HookWorldMap()
    local poll = W.frames[#W.frames]
    local function open() poll:GetScript("OnShow")(poll); poll:GetScript("OnUpdate")(poll, 1) end
    open()
    eq(ns.WorldMapShown(), "STRATL", "M shows the player's wing")
    ns.selected = "STRATL"
    ns.MapPickWing("STRATU")
    eq(ns.WorldMapShown(), "STRATU", "the picker shows the other wing in the world map")
    eq(page.drawn.key, "STRATU")
    eq(ns.selected, "STRATL", "the journal behind it is untouched")
    eq(ns.CurrentDungeon().key, "STRATL", "and so is the tracker")
    poll:GetScript("OnUpdate")(poll, 1)
    eq(ns.WorldMapShown(), "STRATU", "it stays while the world map shows")
    poll:GetScript("OnHide")(poll)
    open()
    eq(ns.WorldMapShown(), "STRATL", "the next M is the player's wing again")
    poll:GetScript("OnHide")(poll)
    eq(ns.MapPickWing("SCHOLO"), false, "only a wing can be picked")
    WorldMapFrame, GetInstanceInfo = nil, nil
end)

test("the run tracker: Stratholme's wing by the gate's room, a wing's mob and a kill; it never goes inside", function()
    local W = Fake({ level = 60, areas = AREAS, instance = "party" })
    -- the game's name of the instance may be anything: its id tells it
    GetInstanceInfo = function() return "Stratholme - Main Gate", "party", 1, "", 5, 0, false, 329 end
    local room = "King's Square"
    GetSubZoneText = function() return room end
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    local d, how = ns.CurrentDungeon()
    eq(d.key, "STRATL", "through the main gate: the living side")
    eq(how, "room", "known by the room, not a guess")
    assert(not ns.RunTrackerView().guess)
    ns.RefreshRun(true)
    local frame = ns.RunFrame()
    assert(frame:IsShown())
    -- a moment where the game says "not inside", with no loading screen: the tracker stays
    W.instance = "none"
    W.Fire("ZONE_CHANGED_NEW_AREA")
    W.instance = "party"
    W.Fire("ZONE_CHANGED")
    assert(frame:IsShown(), "the tracker never goes while the player is inside")
    eq(ns.RunTrackerView().key, "STRATL")
    -- walking on into the undead side
    room = "Elders' Square"
    W.Fire("ZONE_CHANGED")
    eq(ns.CurrentDungeon().key, "STRATL", "a room against the known wing does not take it at once")
    do
        local real = time
        time = function() return real() + ns.ROOM_HOLD + 1 end
        W.Fire("ZONE_CHANGED")
        time = real
    end
    d, how = ns.CurrentDungeon()
    eq(d.key, "STRATU", "the room of the other wing")
    eq(how, "room")
    assert(frame:IsShown())
    -- a room no wing owns keeps what was known; a Crimson mob in the target says living
    room = "Stratholme"
    W.Fire("ZONE_CHANGED")
    eq(ns.CurrentDungeon().key, "STRATU")
    W.guids = { target = "Creature-0-4170-329-55-10418-00001111" }
    W.Fire("PLAYER_TARGET_CHANGED")
    d, how = ns.CurrentDungeon()
    eq(d.key, "STRATL", "a mob only the living side has")
    eq(how, "seen")
    -- a kill of an undead boss wins, and its room is learned for this language
    room = "Some Room"
    local undead = ns.Data.boss.STRATU[1]
    ns.NoteRunKill(undead[1])
    d, how = ns.CurrentDungeon()
    eq(d.key, "STRATU", "the boss killed last")
    eq(how, "kill")
    eq(ns.db.rooms.enUS.Stratholme["some room"], "STRATU", "the room of the kill is learned")
    -- a newer sign than the kill wins over it: a mob of the living side seen later
    local real = time
    time = function() return real() + 60 end
    W.guids = { mouseover = "Creature-0-4170-329-55-10420-00002222" }
    W.Fire("UPDATE_MOUSEOVER_UNIT")
    eq(ns.CurrentDungeon().key, "STRATL", "what was seen after the kill")
    time = real
    -- a kill of the other wing in a learned room: the room tells nothing any more
    ns.NoteRunKill(ns.Data.boss.STRATL[1][1])
    eq(ns.db.rooms.enUS.Stratholme["some room"], "shared")
    -- through the service gate after a reload: the room alone
    ns.db.run = nil
    ns.seenWing, ns.seenAt, ns.seenHow = nil, nil, nil
    room = "The Gauntlet"
    d, how = ns.CurrentDungeon()
    eq(d.key, "STRATU", "through the service gate: the undead side")
    eq(how, "room")
    -- a secret room name is never read
    local was = issecretvalue
    issecretvalue = function(v) return v == room end
    eq(ns.RoomHere(), nil)
    eq(select(2, ns.CurrentDungeon()), "guess")
    issecretvalue = was
    -- leaving through a loading screen ends the visit
    W.instance = "none"
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    assert(not frame:IsShown(), "outside it hides")
    eq(ns.RunTrackerView(), nil)
    -- /gdj run tells what the wing is known by
    local text = table.concat(ns.RunStatus(), "\n")
    assert(text:find("dungeon"), "the status names the dungeon and how it is known")
    GetInstanceInfo, GetSubZoneText = nil, nil
end)

test("the run tracker: Dire Maul's wing by the door the player stood at before the loading screen", function()
    local spec = { level = 60, instance = "none",
                   areas = { [357] = "Feralas" },
                   map = { best = 1444, maps = { [1444] = { "Feralas", 3, 1414 } }, pos = { 0.623, 0.251 } } }
    local W = Fake(spec)
    GetInstanceInfo = function()
        if W.instance == "none" then return "Kalimdor", "none", 0, "", 0, 0, false, 1 end
        return "Dire Maul", "party", 1, "", 5, 0, false, 429
    end
    GetSubZoneText = function() return "" end
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    -- at the north door, then the loading screen
    W.Fire("PLAYER_LEAVING_WORLD")
    W.instance = "party"
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    local d, how = ns.CurrentDungeon()
    eq(d.key, "DMN", "the north door: Dire Maul North at once")
    eq(how, "gate")
    assert(not ns.RunTrackerView().guess, "no guess")
    eq(ns.db.runStat.gate, "DMN")
    -- a /reload inside keeps it
    ns.seenWing, ns.seenAt, ns.seenHow, ns.inRun = nil, nil, nil, nil
    W.Fire("PLAYER_ENTERING_WORLD", false, true)
    eq(ns.CurrentDungeon().key, "DMN", "after a reload")
    -- out, and in through the east door: the earlier kill of the north does not hold it
    ns.NoteRunKill(ns.Data.boss.DMN[1][1])
    W.instance = "none"
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    spec.map.pos = { 0.648, 0.302 }
    W.Fire("ZONE_CHANGED")
    local real = time
    time = function() return real() + 30 end
    W.Fire("PLAYER_LEAVING_WORLD")
    W.instance = "party"
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    d, how = ns.CurrentDungeon()
    eq(d.key, "DME", "the east door wins over the kill before it")
    eq(how, "gate")
    time = real
    -- the west door
    W.instance = "none"
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    spec.map.pos = { 0.603, 0.303 }
    W.Fire("PLAYER_LEAVING_WORLD")
    W.instance = "party"
    ns.db.run = nil
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    eq(ns.CurrentDungeon().key, "DMW", "the west door")
    -- far from every door (a summon from elsewhere): no gate, a guess until a sign comes
    W.instance = "none"
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    spec.map.pos = { 0.40, 0.60 }
    W.Fire("PLAYER_LEAVING_WORLD")
    W.instance = "party"
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    eq(select(2, ns.CurrentDungeon()), "guess", "no door, no gate")
    eq(ns.db.runStat.gate, nil, "the old gate goes with the loading screen")
    -- an old spot outside tells nothing
    W.instance = "none"
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    spec.map.pos = { 0.623, 0.251 }
    W.Fire("PLAYER_LEAVING_WORLD")
    time = function() return real() + ns.GATE_FRESH + 5 end
    W.instance = "party"
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    eq(select(2, ns.CurrentDungeon()), "guess", "a door seen too long ago")
    time = real
    -- a secret spot is never read
    W.instance = "none"
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    ns.door = nil
    local was = issecretvalue
    issecretvalue = function(v) return v == 0.623 end
    W.Fire("PLAYER_LEAVING_WORLD")
    eq(ns.door, nil)
    issecretvalue = was
    assert(table.concat(ns.RunStatus(), "\n"):find("door outside"), "/gdj run names the door")
    GetInstanceInfo, GetSubZoneText = nil, nil
end)

test("the run tracker: Dire Maul East's back door, and a door no data names learned from the first kill", function()
    local spec = { level = 60, instance = "none",
                   areas = { [357] = "Feralas" },
                   map = { best = 1444, maps = { [1444] = { "Feralas", 3, 1414 } }, pos = { 0.768, 0.373 } } }
    local W = Fake(spec)
    GetInstanceInfo = function()
        if W.instance == "none" then return "Kalimdor", "none", 0, "", 0, 0, false, 1 end
        return "Dire Maul", "party", 1, "", 5, 0, false, 429
    end
    GetSubZoneText = function() return "" end
    local ns = Load()
    local function enter(x, y)
        W.instance = "none"
        W.Fire("PLAYER_ENTERING_WORLD", false, false)
        spec.map.pos = { x, y }
        W.Fire("PLAYER_LEAVING_WORLD")
        W.instance = "party"
        ns.db.run = nil
        W.Fire("PLAYER_ENTERING_WORLD", false, false)
    end
    -- the back door under Lariss Pavilion (Crescent Key)
    enter(0.768, 0.373)
    local d, how = ns.CurrentDungeon()
    eq(d.key, "DME", "the back door: Dire Maul East")
    eq(how, "gate")
    -- a door near the others that no gate names (Eldreth Row): a guess, then the first kill
    -- teaches it
    enter(0.615, 0.355)
    eq(select(2, ns.CurrentDungeon()), "guess", "an unknown door guesses")
    ns.NoteRunKill(ns.Data.boss.DME[1][1])
    eq(ns.CurrentDungeon().key, "DME")
    eq(#ns.db.gates["Dire Maul"], 1, "the door is learned")
    eq(ns.db.gates["Dire Maul"][1][1], "DME")
    enter(0.615, 0.355)
    d, how = ns.CurrentDungeon()
    eq(d.key, "DME", "the learned door tells the wing next time")
    eq(how, "gate")
    -- a summon from far away teaches nothing
    enter(0.40, 0.60)
    ns.NoteRunKill(ns.Data.boss.DMW[1][1])
    eq(#ns.db.gates["Dire Maul"], 1, "a far spot is no door")
    -- a known door is not learned again
    enter(0.648, 0.302)
    ns.NoteRunKill(ns.Data.boss.DME[1][1])
    eq(#ns.db.gates["Dire Maul"], 1)
    GetInstanceInfo, GetSubZoneText = nil, nil
end)

test("the run tracker: in Blackrock Spire a lower room under an upper bridge never takes the wing from a kill or a mob", function()
    local W = Fake({ level = 60, areas = AREAS, instance = "raid" })
    GetInstanceInfo = function() return "Blackrock Spire", "raid", 1, "", 10, 0, false, 229 end
    local room = "Hordemar City"
    GetSubZoneText = function() return room end
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    local d, how = ns.CurrentDungeon()
    eq(d.key, "LBRS", "nothing else known: the room")
    eq(how, "room")
    -- a Blackhand Elite in the target: the upper wing, and the room under the bridge keeps quiet
    W.guids = { target = "Creature-0-4170-229-55-10317-00001111" }
    W.Fire("PLAYER_TARGET_CHANGED")
    eq(ns.CurrentDungeon().key, "UBRS", "a mob only the upper wing has")
    local real = time
    time = function() return real() + 60 end
    W.Fire("ZONE_CHANGED")
    d, how = ns.CurrentDungeon()
    eq(d.key, "UBRS", "the room under the bridge does not take the wing back")
    eq(how, "seen")
    -- after a reload only the kill is known: the room still keeps quiet
    ns.seenWing, ns.seenAt, ns.seenHow = nil, nil, nil
    time = real
    ns.NoteRunKill(ns.Data.boss.UBRS[1][1])
    ns.seenWing, ns.seenAt, ns.seenHow = nil, nil, nil
    time = function() return real() + 120 end
    W.Fire("ZONE_CHANGED_INDOORS")
    d, how = ns.CurrentDungeon()
    eq(d.key, "UBRS", "a kill of the upper wing stands over a lower room")
    eq(how, "kill")
    -- going down for real: a mob of the lower wing says so
    W.guids = { target = "Creature-0-4170-229-55-9197-00003333" }
    W.Fire("PLAYER_TARGET_CHANGED")
    eq(ns.CurrentDungeon().key, "LBRS", "a mob only the lower wing has")
    time = real
    GetInstanceInfo, GetSubZoneText = nil, nil
end)

test("the run tracker: closed by its cross, it opens again from the journal, the minimap button and the slash", function()
    local W = Fake({ level = 60, areas = AREAS, instance = "party" })
    GetInstanceInfo = function() return "Stratholme", "party", 1, "", 5, 0, false, 329 end
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    ns.RefreshRun(true)
    local f = ns.RunFrame()
    assert(f:IsShown(), "inside: the tracker shows")
    f.close:GetScript("OnClick")(f.close)
    assert(not f:IsShown(), "its cross hides it")
    eq(ns.ToggleRun(), true, "the toggle shows it again")
    assert(f:IsShown())
    eq(ns.ToggleRun(), false, "and puts it away")
    assert(not f:IsShown())
    -- the minimap button's right click is the same toggle
    assert(type(ns.alone.alt) == "table" and ns.alone.alt.text == ns.L.RUN_ALT)
    ns.alone.alt.run()
    assert(f:IsShown(), "a right click on the minimap button shows it")
    SlashCmdList.GULLIDUNGEONPREP("tracker")
    assert(not f:IsShown(), "/gdj tracker toggles it too")
    -- switched off in the settings: the toggle turns it on
    ns.Set("runTracker", false)
    eq(ns.ToggleRun(), true)
    eq(ns.Get("runTracker"), true, "the toggle turns the switch on")
    -- outside a dungeon there is nothing to show
    W.instance = "none"
    GetInstanceInfo = function() return "Azeroth", "none", 0, "", 0, 0, false, 0 end
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    eq(ns.ToggleRun(), false, "outside: nothing to show")
    assert(not f:IsShown())
end)

test("the run tracker gives the dungeon's rares to Mob Finder once, behind its switch", function()
    local W = Fake({ level = 60, areas = AREAS, instance = "party" })
    GetInstanceInfo = function() return "Stratholme", "party", 1, "", 5, 0, false, 329 end
    local calls = {}
    GulliMobFinder = { api = 1, AddRares = function(list, from)
        calls[#calls + 1] = { list = list, from = from }
        return #list
    end }
    local ns = Load()
    eq(ns.DEFAULTS.runRares, true, "on at first")
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    ns.RefreshRun(true)
    eq(#calls, 1, "the tracker showed the dungeon: its rares went to Mob Finder")
    local want = 0
    for _, b in ipairs(ns.Data.boss.STRATL) do if (b[7] or 0) == 1 then want = want + 1 end end
    assert(want > 0, "Stratholme has rares")
    eq(#calls[1].list, want, "every rare of the wing, no boss")
    for _, r in ipairs(calls[1].list) do
        assert(type(r[1]) == "number" and type(r[2]) == "string", "an npc id and a name")
    end
    assert(calls[1].from and calls[1].from ~= "", "named by the dungeon")
    ns.RefreshRun(true)
    eq(#calls, 1, "once a session for a dungeon")
    -- switched off: another wing gives nothing
    ns.Set("runRares", false)
    ns.NoteRunKill(ns.Data.boss.STRATU[1][1])
    ns.RefreshRun(true)
    eq(ns.RunTrackerView().key, "STRATU")
    eq(#calls, 1, "the switch stops it")
    eq(ns.RaresToFinder("STRATU"), 0)
    -- under the tracker: with the tracker off nothing goes either
    ns.Set("runRares", true)
    ns.Set("runTracker", false)
    eq(ns.RaresToFinder("STRATU"), 0, "the tracker is off")
    ns.Set("runTracker", true)
    eq(#calls, 2, "both on again: the tracker shows the other wing and its rares go")
    -- without Mob Finder, or a broken one, nothing happens and nothing breaks
    GulliMobFinder = nil
    eq(ns.RaresToFinder("SCHOLO"), 0)
    GulliMobFinder = { AddRares = function() error("boom") end }
    eq(ns.RaresToFinder("SFK"), 0, "a broken Mob Finder is no error")
    GulliMobFinder, GetInstanceInfo = nil, nil
end)

test("the run tracker: a group that is one stop is one circle, a macro of several names", function()
    Fake({ level = 60, areas = AREAS })
    local ns = Load()
    ns.db = ns.db or {}
    local bosses = ns.RunCircles("BRD")
    local law
    for _, c in ipairs(bosses) do
        if c.group == "LAW" then assert(not law, "one circle for the arena"); law = c end
    end
    assert(law and law.of == 6 and #law.names == 6, "its six bosses in one circle")
    assert(not law.dead)
    local m = ns.RunMacro(law.names)
    assert(m:find("^/cleartarget %[nocombat%]\n/targetexact ") and m:find("%[noexists%]"), "one name after another")
    assert(#m <= 255, "within the game's macro length")
    ns.NoteRunKill(law.npcs[3])
    for _, c in ipairs(ns.RunCircles("BRD")) do
        if c.group == "LAW" then assert(c.dead, "one of the arena's bosses died: the stop is done") end
    end
    -- the balcony's trolls are done only when all six died
    ns.db.run = nil
    local trolls
    for _, c in ipairs(ns.RunCircles("ST")) do if c.group == "DEFENDERS" then trolls = c end end
    assert(trolls and trolls.of == 6)
    ns.NoteRunKill(trolls.npcs[1])
    for _, c in ipairs(ns.RunCircles("ST")) do
        if c.group == "DEFENDERS" then assert(not c.dead and c.killed == 1, "one of six is not the stop") end
    end
    eq(ns.RunMacro({}), "")
    eq(ns.RunMacro({ "Edwin VanCleef" }), "/targetexact Edwin VanCleef")
    -- a boss off the way (summoned for a quest) has no circle
    local n = 0
    for _, b in ipairs(ns.Data.boss.SCHOLO) do if (b[7] or 0) == 2 then n = n + 1 end end
    local bs, rs = ns.RunCircles("SCHOLO")
    for _, list in ipairs({ bs, rs }) do
        for _, c in ipairs(list) do assert(not ns.Data.off[c.npc], "no summoned boss") end
    end
end)

-- The Tactics tab ---------------------------------------------------------------------------------
local TAC_LOCALES = { en = "enUS", de = "deDE", es = "esES", fr = "frFR", pl = "plPL", pt = "ptBR", ru = "ruRU", zh = "zhCN" }
local NO_TACTIC = {}

test("tactics: every raid boss has one, in every language, with the plan's marks named", function()
    local count
    for lang, locale in pairs(TAC_LOCALES) do
        Fake({ level = 60, locale = locale })
        local ns = Load()
        if lang == "pl" then -- the game has no Polish client: its file is read as the TOC would
            ns.lang = "pl"
            assert(loadfile("Gulli-DungeonPrep/TacticsText_pl.lua"))("Gulli-DungeonPrep", ns)
        end
        eq(ns.lang, lang)
        local n = 0
        for _, key in ipairs({ "HYJAL", "BARROW", "ONYXIA" }) do
            local list = ns.TacticBosses(key)
            assert(#list > 0, key .. " has bosses")
            for _, b in ipairs(list) do
                eq(b.has, not NO_TACTIC[b.npc], b.name .. " in " .. lang)
                local t = ns.Tactic(b.npc)
                eq(t ~= nil, b.has, b.name)
                if t then
                    n = n + 1
                    local own = lang == "en" and ns.TacticsText[b.npc] or rawget(ns.TacticsTextL, b.npc)
                    assert(own, b.name .. " is written in " .. lang)
                    for _, k in ipairs({ "why", "how", "all", "tank", "heal", "chat" }) do
                        assert(type(own[k]) == "string" and #own[k] > 20, b.name .. " " .. k .. " in " .. lang)
                        assert(not own[k]:find("|", 1, true), "plain words only")
                    end
                    -- how each ability comes: a line an ability, its name first, the same
                    -- abilities in every language as in English
                    local en = ns.TacticsText[b.npc]
                    local lines, enLines = ns.TacticSentences(own.how), ns.TacticSentences(en.how)
                    eq(#lines, #enLines, b.name .. ": as many abilities in " .. lang)
                    for i, line in ipairs(lines) do
                        assert(line:find(": ", 1, true) or line:find("\239\188\154", 1, true), b.name .. ": a how line names its ability first, " .. lang)
                        local mine, theirs = ns.TacticSpellsIn(line), ns.TacticSpellsIn(enLines[i])
                        eq(#mine, #theirs, b.name .. " line " .. i .. ": the same spells in " .. lang)
                        for j, f in ipairs(mine) do eq(f[3], theirs[j][3], b.name .. " line " .. i .. " in " .. lang) end
                    end
                    -- the words name exactly the marks the plan has
                    local floor, target = ns.PlanMarks(t.plan)
                    local function same(list2, words, what)
                        local have = {}
                        for _, i in ipairs(list2) do
                            have[i] = true
                            assert(words and words[i], b.name .. ": " .. what .. " mark " .. i .. " has no words in " .. lang)
                        end
                        for i in pairs(words or {}) do assert(have[i], b.name .. ": words for a " .. what .. " mark the plan lacks, " .. lang) end
                    end
                    same(floor, own.floor, "floor")
                    same(target, own.target, "target")
                    eq(#t.marks, #floor + #target)
                    -- what goes to the chat fits a chat line, piece by piece
                    for _, kind in ipairs({ "tactic", "marks" }) do
                        for _, line in ipairs(ns.TacticLines(b.npc, kind, b.name)) do
                            assert(#line <= ns.CHAT_MAX, b.name .. " " .. kind .. " line too long in " .. lang)
                            assert(#line > 0)
                        end
                    end
                    for _, line in ipairs(ns.TacticLines(b.npc, "tactic", b.name)) do
                        assert(not line:find("{rt", 1, true), "the tactic line never names a marker")
                    end
                end
            end
        end
        count = count or n
        eq(n, count, "the same bosses in " .. lang)
    end
    eq(count, 23, "23 bosses written down")
end)

test("tactics: a long text is cut into chat pieces, never inside a character", function()
    Fake({ level = 60 })
    local ns = Load()
    local text = ("Танки меняются после каждого укуса. "):rep(12)
    local pieces = ns.ChatPieces(text)
    assert(#pieces > 1)
    for _, p in ipairs(pieces) do
        assert(#p <= 255)
        local first, last = p:byte(1), p:byte(#p)
        assert(first < 128 or first >= 192, "starts on a whole character")
        assert(last < 128 or p:sub(-2):byte(1) >= 192, "ends on a whole character")
    end
    local zh = ("坦克在每次撕咬后换坦"):rep(30)
    local back = table.concat(ns.ChatPieces(zh))
    eq(back, zh, "nothing lost without a break to cut at")
    for _, p in ipairs(ns.ChatPieces(zh)) do assert(#p <= 255 and #p % 3 == 0) end
end)

test("tactics: a post goes out only from a group, out of a fight, not twice in a row, never paused", function()
    local W = Fake({ level = 60 })
    local ns = Load()
    local sent = {}
    C_ChatInfo = C_ChatInfo or {}
    C_ChatInfo.SendChatMessage = function(text, channel) sent[#sent + 1] = { text, channel } end
    local raid, group, lead, now = false, false, false, 100
    IsInRaid = function() return raid end
    IsInGroup = function() return group end
    UnitIsGroupLeader = function() return lead end
    UnitIsGroupAssistant = function() return false end
    GetTime = function() return now end
    local npc = 249787
    local ok, why = ns.PostTactic(npc, "tactic", "Anara Tailwind")
    eq(ok, false); eq(why, "group"); eq(#sent, 0, "alone nothing is sent")
    raid, group = true, true
    W.combat = true
    ok, why = ns.PostTactic(npc, "tactic", "Anara Tailwind")
    eq(why, "combat"); eq(#sent, 0)
    W.combat = false
    ns.paused = true
    eq(ns.PostTactic(npc, "tactic", "Anara Tailwind"), false, "a paused module posts nothing")
    ns.paused = nil
    ok, why = ns.PostTactic(npc, "tactic", "Anara Tailwind")
    eq(ok, true); eq(why, "RAID")
    assert(#sent >= 1 and sent[1][1]:find("Anara Tailwind: ", 1, true) == 1 and sent[1][2] == "RAID")
    assert(sent[1][1]:find("ramp", 1, true) or (sent[2] and sent[2][1]:find("ramp", 1, true)), "the ramp is in the short tactic")
    local n = #sent
    ok, why = ns.PostTactic(npc, "tactic", "Anara Tailwind")
    eq(why, "again"); eq(#sent, n, "not twice within the gap")
    now = now + ns.POST_GAP + 1
    -- a raid warning only when the player asked for it and may send one
    ns.Set("tacWarn", true)
    eq(select(2, ns.PostTactic(npc, "tactic", "Anara Tailwind")), "RAID", "no warning without the right to send one")
    lead, now = true, now + 10
    eq(select(2, ns.PostTactic(npc, "tactic", "Anara Tailwind")), "RAID_WARNING")
    now = now + 10
    n = #sent
    ok = ns.PostTactic(npc, "marks", "Anara Tailwind")
    eq(ok, true)
    assert(sent[n + 1][1]:find("{rt", 1, true), "the marks go out as the chat's icon codes")
    ns.TACTIC_PLANS[259911], ns.TacticsText[259911], ns.TacticsNotes[259911] = nil, nil, nil -- as if nobody wrote him down
    eq(ns.PostTactic(259911, "tactic", "Del'lynar"), false, "a boss nobody wrote down posts nothing")
    raid, group = false, true
    now = now + 10
    eq(select(2, ns.PostTactic(npc, "tactic", "x")), "PARTY")
end)

test("tactics: the tab is a raid's only, stands second, and shows the boss in words with its marks", function()
    local W = Fake({ level = 60 })
    local ns = Load()
    ns.Toggle()
    ns.home, ns.selected = false, "BRD"
    ns.Refresh()
    assert(not ns.BookTab(7):IsShown(), "a dungeon has no Tactics tab")
    eq(ns.TacticsPage(), nil, "the page is not built before it shows")
    ns.selected = "HYJAL"
    ns.Refresh()
    assert(ns.BookTab(7):IsShown(), "a raid has it")
    ns.ShowTab(7)
    eq(ns.TabNow(), 7)
    local p = ns.TacticsPage()
    assert(p and p:IsShown(), "built when it first shows")
    assert(p.boss and p.boss.has, "opens on a boss with a tactic")
    local t = ns.Tactic(p.boss.npc)
    -- a sentence a line, the roles folded behind their heads until the player opens one
    local function shown()
        local n = 0
        for _, line in ipairs(p.lines) do if line.text:IsShown() then n = n + 1 end end
        return n
    end
    eq(ns.TacticOpen("how"), true, "how each ability comes is open until the player folds it")
    ns.db.tacOpen = { how = false, tank = false, heal = false }
    ns.FillTactics("HYJAL")
    eq(shown(), #ns.TacticSentences(t.why) + #ns.TacticSentences(t.all), "what happens and everyone stay open")
    p.parts.heal.btn:GetScript("OnClick")(p.parts.heal.btn)
    eq(ns.TacticOpen("heal"), true, "a click on the head opens the role")
    eq(shown(), #ns.TacticSentences(t.why) + #ns.TacticSentences(t.all) + #ns.TacticSentences(t.heal))
    p.parts.how.btn:GetScript("OnClick")(p.parts.how.btn)
    eq(shown(), #ns.TacticSentences(t.why) + #ns.TacticSentences(t.how) + #ns.TacticSentences(t.all) + #ns.TacticSentences(t.heal),
        "how each ability comes stands under what happens")
    ns.db.tacOpen = nil
    assert(p.mid:IsShown() and p.lead:IsShown() and not p.none:IsShown())
    -- back in a dungeon the tab goes and the bosses show
    ns.selected = "BRD"
    ns.Refresh()
    eq(ns.TabNow(), 1, "the tactics' tab gave way to the bosses")
    assert(not p:IsShown())
    -- a boss nobody wrote down says so
    ns.selected = "BARROW"
    ns.Refresh()
    ns.ShowTab(7)
    ns.TACTIC_PLANS[259911], ns.TacticsText[259911], ns.TacticsNotes[259911] = nil, nil, nil -- as if nobody wrote him down
    ns.tacBoss = 259911
    ns.FillTactics("BARROW")
    assert(p.none:IsShown() and not p.mid:IsShown() and not p.lead:IsShown(), "no tactic yet, in words")
end)

test("tactics: the tab opens on the boss of the Bosses page, a pick here goes back, and the list is cut by the raid's parts", function()
    Fake({ level = 60 })
    local ns = Load()
    local L = ns.L
    -- the parts of the raid stand before their bosses, as on the Bosses page
    for _, key in ipairs({ "HYJAL", "BARROW" }) do
        local items, heads, bosses, last = ns.TacticItems(key), 0, 0, nil
        assert(items[1].head, key .. " starts with a part")
        for _, it in ipairs(items) do
            if it.head then
                assert(not (last and last.head), "no part without a boss")
                heads = heads + 1
            else
                bosses = bosses + 1
            end
            last = it
        end
        assert(heads > 1, key .. " has parts")
        eq(bosses, #ns.TacticBosses(key))
        assert(not last.head)
    end
    eq(ns.TacticItems("HYJAL")[1].head, L.WING_HY_ROOTSPIRE)
    -- a raid of one part has no head
    for _, it in ipairs(ns.TacticItems("ONYXIA")) do assert(not it.head) end

    ns.Toggle()
    ns.home, ns.selected = false, "HYJAL"
    ns.Refresh()
    ns.boss = 250075
    ns.ShowTab(7)
    eq(ns.tacBoss, 250075, "the boss open on the Bosses page")
    -- a pick here is the Bosses page's boss too
    ns.SetTacticBoss(250077)
    ns.FillTactics("HYJAL")
    eq(ns.tacBoss, 250077)
    eq(ns.boss, 250077)
    -- back on the Bosses page another boss is picked: the tab follows again
    ns.ShowTab(1)
    ns.boss = 257638
    ns.ShowTab(7)
    eq(ns.tacBoss, 257638)
    -- a redraw with nothing new on the Bosses page keeps the tab's boss
    ns.tacBoss = 250070
    ns.FillTactics("HYJAL")
    eq(ns.tacBoss, 250070)
    -- a boss of another raid on the Bosses page changes nothing
    ns.boss = 10184
    ns.FillTactics("HYJAL")
    eq(ns.tacBoss, 250070)
end)

-- A raid for the assignment tests: { name, class, raid role, combat role }.
local function fakeRaid(list)
    -- the player leads the raid unless the list says otherwise (list.lead = "assist" or false)
    UnitIsGroupLeader = function(u) return u == "player" and #list > 0 and list.lead == nil end
    UnitIsGroupAssistant = function(u) return u == "player" and #list > 0 and list.lead == "assist" end
    IsInRaid = function() return #list > 0 end
    IsInGroup = function() return #list > 0 end
    GetNumGroupMembers = function() return #list end
    GetRaidRosterInfo = function(i)
        local m = list[i]
        if not m then return nil end
        return m[1], 0, 1, 60, m[2], m[2], "", true, false, m[3] or "NONE", false, m[4] or "NONE"
    end
end
local RAID20 = {
    { "Brann", "WARRIOR", "MAINTANK" }, { "Olga", "WARRIOR", nil, "TANK" }, { "Thirdtank", "DRUID", nil, "TANK" },
    { "Stab", "ROGUE" }, { "Slash", "WARRIOR" }, { "Holy", "PALADIN" },
    { "Mend", "PRIEST", nil, "HEALER" }, { "Rain", "DRUID", nil, "HEALER" }, { "Wave", "SHAMAN", nil, "HEALER" },
    { "Frost", "MAGE" }, { "Fire", "MAGE" }, { "Dot", "WARLOCK" }, { "Bow", "HUNTER" }, { "Gun", "HUNTER" },
    { "Shade", "PRIEST" },
}

test("assignment: the group is spread over the plan's places by role, and the leader's moves are kept per boss", function()
    Fake({ level = 60 })
    local ns = Load()
    local L = ns.L
    -- nobody outside a group, and no lines for the chat
    eq(#ns.AssignRoster(), 0)
    eq(#ns.AssignLines(249790, "Bandalar"), 0)
    eq(#ns.AssignSlots(1), 0, "no plan, no places")
    -- Bandalar: two tanks, the melee group at the boss, three ranged groups
    local slots = ns.AssignSlots(249790)
    local keys = {}
    for i, s in ipairs(slots) do keys[i] = s.key end
    eq(table.concat(keys, " "), "t1 t2 m r1 r2 r3")
    eq(slots[1].label, L.AS_MT)
    eq(slots[2].label, L.AS_OT)
    eq(slots[4].label, L.AS_RANGE:format(1))
    -- every boss with a tactic has a tank's place, the melee group and a ranged group
    for npc in pairs(ns.TACTIC_PLANS) do
        local kinds = {}
        for _, s in ipairs(ns.AssignSlots(npc)) do kinds[s.kind] = (kinds[s.kind] or 0) + 1 end
        assert((kinds.tank or 0) >= 1 and kinds.melee == 1 and (kinds.ranged or 0) >= 1, "places of " .. npc)
        -- the Off tank place is always there (owner, 2026-12-12)
        assert(kinds.tank >= 2, "an Off tank place for " .. npc)
    end

    eq(ns.AssignSlots(259867)[2].label, L.AS_OT, "Chillhowl: Rime Slam is taken in turns")
    eq(ns.AssignSlots(250077)[2].label, L.AS_OT, "Kathris: a swap on Shrouding Bolt")
    eq(ns.AssignSlots(259866)[2].label, L.AS_OT, "also where one tank is enough")

    fakeRaid(RAID20)
    local n, moved
    slots, n, moved = ns.Assign(249790)
    eq(n, #RAID20)
    eq(moved, 0)
    local at = {}
    for _, s in ipairs(slots) do
        for _, m in ipairs(s.people) do
            assert(not at[m.name], m.name .. " stands once")
            at[m.name] = s.key
        end
    end
    eq(at.Brann, "t1", "the raid's main tank")
    eq(at.Olga, "t2")
    eq(at.Thirdtank, "m", "a tank with no place left joins the melee group")
    eq(at.Stab, "m")
    eq(at.Holy, "m")
    -- a healer in every ranged group, and the groups even
    local heal, size = {}, {}
    for _, s in ipairs(slots) do
        size[s.key] = #s.people
        for _, m in ipairs(s.people) do if m.role == "heal" then heal[s.key] = true end end
    end
    assert(heal.r1 and heal.r2 and heal.r3, "a healer each")
    eq(size.r1, 3); eq(size.r2, 3); eq(size.r3, 3)

    -- the leader moves a player; it is kept for this boss only
    assert(ns.AssignMove(249790, "Frost", "r3"))
    assert(not ns.AssignMove(249790, "Frost", "r3"), "already there")
    assert(not ns.AssignMove(249790, "Nobody", "r1"))
    slots, n, moved = ns.Assign(249790)
    eq(moved, 1)
    for _, s in ipairs(slots) do
        for _, m in ipairs(s.people) do
            if m.name == "Frost" then eq(s.key, "r3"); assert(m.own) end
        end
    end
    local _, _, other = ns.Assign(250075)
    eq(other, 0, "another boss keeps the suggestion")
    -- onto a place of one player: the two change places
    assert(ns.AssignMove(249790, "Stab", "t1"))
    slots = ns.Assign(249790)
    eq(slots[1].people[1].name, "Stab")
    eq(#slots[1].people, 1)
    for _, m in ipairs(slots[3].people) do if m.name == "Brann" then at.swapped = true end end
    assert(at.swapped, "the tank took the mover's place")
    -- a saved move of a player who left changes nothing; a reset gives the suggestion back
    ns.db.tacAssign[249790].Gone = "r1"
    slots, n = ns.Assign(249790)
    eq(n, #RAID20)
    ns.AssignReset(249790)
    slots, n, moved = ns.Assign(249790)
    eq(moved, 0)
    eq(slots[1].people[1].name, "Brann")
    -- a broken save is no error
    ns.db.tacAssign = "x"
    eq(select(3, ns.Assign(249790)), 0)
    ns.db.tacAssign = { [249790] = 5 }
    eq(select(3, ns.Assign(249790)), 0)
    ns.db.tacAssign = nil

    -- a name the game hides is left out
    local hidden = {}
    issecretvalue = function(v) return v == hidden end
    fakeRaid({ { "Brann", "WARRIOR", "MAINTANK" }, { hidden, "MAGE" }, { "Fire", "MAGE" } })
    eq(#ns.AssignRoster(), 2)
    issecretvalue = nil
end)

test("assignment: the chat names the people place by place, cut between names, and the tactic post ends with them", function()
    local W = Fake({ level = 60 })
    local ns = Load()
    local L = ns.L
    fakeRaid(RAID20)
    local lines = ns.AssignLines(249790, "Bandalar")
    eq(#lines, 1)
    assert(lines[1]:find("Bandalar: " .. L.AS_MT .. ": Brann. " .. L.AS_OT .. ": Olga. ", 1, true), lines[1])
    assert(lines[1]:find(L.AS_RANGE:format(3) .. ":", 1, true))
    assert(not lines[1]:find("{rt", 1, true), "no marker in it")
    -- forty players: several lines, none too long, no name cut, each line says its place
    local big = {}
    for i = 1, 40 do big[i] = { "Longplayername" .. i, "MAGE" } end
    fakeRaid(big)
    lines = ns.AssignLines(10184, "Onyxia")
    assert(#lines > 1)
    local seen = 0
    for i, l in ipairs(lines) do
        assert(#l <= ns.CHAT_MAX, "a line fits the chat")
        assert(i == 1 or l:find("^" .. L.AS_RANGE:format(1):gsub("%d", "%%d") .. ":") , "a new line names its place: " .. l)
        for _ in l:gmatch("Longplayername%d+[,.]") do seen = seen + 1 end
    end
    eq(seen, 40, "every name whole")
    -- the tactic post ends with the people; the marks post does not
    fakeRaid(RAID20)
    local tactic = ns.TacticLines(249790, "tactic", "Bandalar")
    assert(tactic[#tactic]:find("Brann", 1, true))
    for _, l in ipairs(ns.TacticLines(249790, "marks", "Bandalar")) do assert(not l:find("Brann", 1, true)) end
    eq(#ns.TacticLines(249790, "groups", "Bandalar"), 1)
    -- posted only from the click's call, never in a fight
    W.sent = {}
    local real = C_ChatInfo and C_ChatInfo.SendChatMessage
    local sent = {}
    SendChatMessage = function(text, channel) sent[#sent + 1] = { text, channel } end
    if C_ChatInfo then C_ChatInfo.SendChatMessage = SendChatMessage end
    local ok, channel = ns.PostTactic(249790, "groups", "Bandalar")
    assert(ok, tostring(channel))
    eq(#sent, 1)
    eq(sent[1][2], "RAID")
    InCombatLockdown = function() return true end
    ok = ns.PostTactic(250075, "groups", "Gharalis")
    assert(not ok)
    eq(#sent, 1)
    InCombatLockdown = function() return false end
    if C_ChatInfo then C_ChatInfo.SendChatMessage = real end
end)

test("assignment: the panel stands beside the journal on the Tactics tab, moves by two clicks and can be closed", function()
    Fake({ level = 60 })
    local ns = Load()
    local L = ns.L
    fakeRaid(RAID20)
    eq(ns.AssignFrame(), nil, "not built before the tab shows")
    ns.Toggle()
    ns.home, ns.selected = false, "HYJAL"
    ns.Refresh()
    eq(ns.AssignFrame(), nil, "not built on another tab")
    ns.boss = 249790
    ns.ShowTab(7)
    local f, st = ns.AssignFrame(), ns.AssignState()
    assert(f and f:IsShown(), "shown with the tab")
    eq(st.boss.npc, 249790)
    local function place(text)
        for i = 1, st.nb do
            if st.blocks[i].slot.label == text then return st.blocks[i] end
        end
    end
    local function player(name)
        for i = 1, st.nc do
            if st.cells[i].m.name == name then return st.cells[i] end
        end
    end
    assert(place(L.AS_MT) and player("Brann") and place(L.AS_RANGE:format(3)))
    eq(place(L.AS_MELEE).slot.mark, 8, "the melee group stands at the boss's marker")
    eq(place(L.AS_RANGE:format(1)).slot.mark, 1, "a ranged group has its floor marker")
    eq(st.nc, 15, "everybody has a cell")
    -- a click on a player, then on a place
    player("Fire").click()
    eq(st.pick, "Fire")
    assert(f.hint:GetText():find("Fire", 1, true))
    assert(player("Fire").picked and place(L.AS_MELEE).target, "where the picked player can go is outlined")
    place(L.AS_MELEE).click()
    eq(st.pick, nil)
    eq(ns.db.tacAssign[249790].Fire, "m")
    assert(player("Fire").m.own and player("Fire").slot.key == "m", "a moved player is marked")
    assert(not place(L.AS_MELEE).target)
    -- the off tank goes to the melee group: the place stays free, the tank keeps its role
    for _ = 1, 2 do -- the off tank, then the spare tank that took the place
        local ot = place(L.AS_OT).slot.people[1].name
        player(ot).click()
        place(L.AS_MELEE).click()
        eq(player(ot).m.role, "tank"); eq(player(ot).slot.key, "m")
    end
    eq(#place(L.AS_OT).slot.people, 0, "nobody is left for the off tank's place")
    for _, line in ipairs(ns.AssignLines(249790, "")) do
        assert(not line:find(L.AS_OT, 1, true), "a free place is not in the chat")
    end
    -- reset
    f.reset:GetScript("OnClick")(f.reset)
    eq(ns.db.tacAssign[249790], nil)
    -- another boss: its own places
    ns.SetTacticBoss(250076)
    ns.FillTactics("HYJAL")
    eq(st.boss.npc, 250076)
    local ranged = 0
    for i = 1, st.nb do if st.blocks[i].slot.kind == "ranged" then ranged = ranged + 1 end end
    eq(ranged, #ns.AssignSlots(250076) - 3, "its own ranged groups")
    assert(place(L.AS_OT), "the Off tank place is there too")
    -- another tab hides it; a boss with no tactic too
    ns.ShowTab(1)
    assert(not f:IsShown())
    ns.ShowTab(7)
    assert(f:IsShown())
    -- closed by the player: it stays closed, and a button brings it back
    local p = ns.TacticsPage()
    assert(not p.groups:IsShown())
    f.close:GetScript("OnClick")(f.close)
    assert(not f:IsShown() and p.groups:IsShown())
    eq(ns.db.tacPanel, nil, "the pick is not saved")
    ns.FillTactics("HYJAL")
    assert(not f:IsShown())
    p.groups:GetScript("OnClick")(p.groups)
    assert(f:IsShown() and not p.groups:IsShown())
    -- paused: nothing shows
    ns.paused = true
    ns.FillTactics("HYJAL")
    assert(not f:IsShown())
    ns.paused = nil
end)

test("assignment: the panel opens by itself only in a raid, else it waits behind the Groups button", function()
    Fake({ level = 60 })
    local ns = Load()
    local list = {}
    fakeRaid(list)
    ns.db.tacPanel = true -- an older version's saved pick opens nothing
    ns.Toggle()
    ns.home, ns.selected = false, "HYJAL"
    ns.Refresh()
    ns.boss = 249790
    ns.ShowTab(7)
    local p = ns.TacticsPage()
    eq(ns.AssignFrame(), nil, "outside a raid it is not even built")
    assert(not ns.AssignShown() and p.groups:IsShown(), "the Groups button is there instead")
    -- the player opens it: it shows, with nobody in it
    p.groups:GetScript("OnClick")(p.groups)
    local f = ns.AssignFrame()
    assert(f and f:IsShown() and not p.groups:IsShown())
    ns.ShowTab(1); ns.ShowTab(7)
    assert(f:IsShown(), "the pick stands while nothing changes")
    f.close:GetScript("OnClick")(f.close)
    assert(not f:IsShown() and p.groups:IsShown())
    -- joining a raid brings it by itself, whatever was picked outside
    for i, m in ipairs(RAID20) do list[i] = m end
    p:GetScript("OnEvent")(p, "GROUP_ROSTER_UPDATE")
    assert(f:IsShown() and not p.groups:IsShown(), "in a raid it opens by itself")
    eq(ns.AssignState().count, #RAID20)
    -- closed in the raid: a roster change does not bring it back
    f.close:GetScript("OnClick")(f.close)
    p:GetScript("OnEvent")(p, "GROUP_ROSTER_UPDATE")
    assert(not f:IsShown() and p.groups:IsShown())
    p.groups:GetScript("OnClick")(p.groups)
    assert(f:IsShown())
    -- leaving the raid puts it away again
    for i = #list, 1, -1 do list[i] = nil end
    p:GetScript("OnEvent")(p, "GROUP_ROSTER_UPDATE")
    assert(not f:IsShown() and p.groups:IsShown(), "out of the raid it goes")
    -- on another tab the roster changes nothing
    ns.ShowTab(1)
    for i, m in ipairs(RAID20) do list[i] = m end
    p:GetScript("OnEvent")(p, "GROUP_ROSTER_UPDATE")
    assert(not f:IsShown())
    ns.ShowTab(7)
    assert(f:IsShown())
end)

test("assignment: beside the book the panel lies in a leather wallet, in the hub it keeps the skin's look", function()
    Fake({ level = 60 })
    local ns = Load()
    fakeRaid(RAID20)
    ns.Toggle()
    ns.home, ns.selected = false, "HYJAL"
    ns.Refresh()
    ns.boss = 249790
    ns.ShowTab(7)
    local f, win = ns.AssignFrame(), ns.Window()
    assert(ns.IsBook() and f:IsShown())
    eq(ns.ASSIGN_W, ns.WALLET.w, "the leather is cut for this width")
    assert(not f.close:IsShown(), "the cross gives way to the stud on the leather")
    local st = ns.AssignState()
    eq(st.book, true)
    eq(st.gap, ns.BOOK.right + ns.WALLET.left + ns.ASSIGN_GAP_BOOK, "the wallet starts where the cover ends")
    -- inside the hub: no leather, the skin's cross
    win.docked = true
    ns.FillTactics("HYJAL")
    assert(f.close:IsShown())
    eq(st.book, false)
    eq(st.gap, ns.Skin.GAP)
    win.docked = nil
end)

test("assignment: it opens by itself only for the raid's leader or an assistant", function()
    Fake({ level = 60 })
    local ns = Load()
    local list = { lead = false }
    for i, m in ipairs(RAID20) do list[i] = m end
    fakeRaid(list)
    ns.Toggle()
    ns.home, ns.selected = false, "HYJAL"
    ns.Refresh()
    ns.boss = 249790
    ns.ShowTab(7)
    local p = ns.TacticsPage()
    eq(ns.AssignFrame(), nil, "a plain member of the raid gets only the Groups button")
    assert(not ns.AssignShown() and p.groups:IsShown())
    -- made an assistant: it comes by itself
    list.lead = "assist"
    p:GetScript("OnEvent")(p, "GROUP_ROSTER_UPDATE")
    local f = ns.AssignFrame()
    assert(f and f:IsShown() and not p.groups:IsShown(), "an assistant gets it")
    -- the lead goes away: it goes too
    list.lead = false
    p:GetScript("OnEvent")(p, "PARTY_LEADER_CHANGED")
    assert(not f:IsShown() and p.groups:IsShown())
    -- the raid leader
    list.lead = nil
    p:GetScript("OnEvent")(p, "PARTY_LEADER_CHANGED")
    assert(f:IsShown())
    -- a member still opens it by hand
    list.lead = false
    p:GetScript("OnEvent")(p, "GROUP_ROSTER_UPDATE")
    p.groups:GetScript("OnClick")(p.groups)
    assert(f:IsShown(), "the Groups button opens it for anyone")
end)

test("assignment: with no room beside the journal it is a window of its own the player drags", function()
    Fake({ level = 60 })
    local ns = Load()
    fakeRaid(RAID20)
    ns.Toggle()
    ns.home, ns.selected = false, "HYJAL"
    ns.Refresh()
    ns.boss = 249790
    local win = ns.Window()
    -- a big UI scale: the window ends near the screen's right edge
    rawset(win, "GetRight", function() return 1000 end)
    rawset(win, "GetEffectiveScale", function() return 1 end)
    rawset(win, "GetHeight", function() return 624 end)
    rawset(UIParent, "GetRight", function() return 1100 end)
    rawset(UIParent, "GetEffectiveScale", function() return 1 end)
    ns.ShowTab(7)
    local f, st = ns.AssignFrame(), ns.AssignState()
    assert(f and f:IsShown())
    eq(st.free, true, "no room: free")
    eq(st.book, false, "no leather glued to the cover")
    assert(f.close:IsShown(), "it has its own cross")
    local points = {}
    rawset(f, "SetPoint", function(_, a, rel, b, x, y) points[#points + 1] = { a, rel, b, x, y } end)
    ns.FillTactics("HYJAL")
    eq(points[1][2], UIParent, "it stands on the screen, not on the window")
    eq(#points, 1, "one point: never stretched over the window")
    -- the player drags it: the place is kept
    rawset(f, "GetLeft", function() return 40 end)
    rawset(f, "GetTop", function() return 700 end)
    f:GetScript("OnDragStart")(f)
    f:GetScript("OnDragStop")(f)
    points = {}
    ns.FillTactics("HYJAL")
    eq(points[1][1], "TOPLEFT"); eq(points[1][4], 40); eq(points[1][5], 700)
    -- room again: beside the window as before
    rawset(UIParent, "GetRight", function() return 3000 end)
    points = {}
    ns.FillTactics("HYJAL")
    eq(st.free, false)
    eq(points[1][2], win)
end)

test("tactics: a mark is set only by the secure button over its button, never in a fight, never by our code", function()
    local W = Fake({ level = 60 })
    local ns = Load()
    local forbidden
    SetRaidTarget = function() forbidden = true end
    PlaceRaidMarker = function() forbidden = true end
    local f = ns.MarkAction("floor", 1)
    eq(f.type, "worldmarker"); eq(f.marker, 5, "the star is world marker 5"); eq(f.action, "set")
    local seen = {}
    for i = 1, 8 do
        local m = ns.MarkAction("floor", i).marker
        assert(m >= 1 and m <= 8 and not seen[m], "each icon has its own world marker")
        seen[m] = true
    end
    local t = ns.MarkAction("target", 8)
    eq(t.type, "raidtarget"); eq(t.marker, 8); eq(t.unit, "target")
    local said
    local btn = W.stub()
    btn.GetCenter = function() return 100, 200 end
    btn.GetEffectiveScale = function() return 1 end
    btn:SetScript("OnClick", function() said = true end)
    UIParent.GetEffectiveScale = function() return 1 end
    W.combat = true
    eq(ns.MarkOver(btn, t), false, "never in combat")
    eq(#W.blocked, 0, "nothing the game would refuse")
    W.combat = false
    eq(ns.MarkOver(btn, t), true)
    local o = ns.TargetOverlay()
    local attrs = {}
    rawset(o, "SetAttribute", function(_, k, v) attrs[k] = v end)
    rawset(o, "GetAttribute", function(_, k) return attrs[k] end)
    eq(ns.MarkOver(btn, t), true)
    eq(o:GetAttribute("type"), "raidtarget")
    eq(o:GetAttribute("marker"), 8)
    eq(o:GetAttribute("unit"), "target")
    eq(ns.MarkOver(btn, f), true)
    eq(o:GetAttribute("type"), "worldmarker")
    eq(o:GetAttribute("marker"), 5)
    o:GetScript("PostClick")(o, "LeftButton", false)
    eq(said, true, "the button's own click runs after the secure one")
    -- the pin buttons get their macro back
    eq(ns.TargetOver(btn, "Gryan Stoutmantle"), true)
    eq(o:GetAttribute("type"), "macro")
    eq(forbidden, nil, "our code never sets a mark itself")
    SetRaidTarget, PlaceRaidMarker = nil, nil
end)

test("tactics: the words are cut into sentences and name spells apart from plain words", function()
    local W = Fake({ level = 60 })
    local ns = Load()
    eq(#ns.TacticSentences("Stand apart. Leave Blizzard at once! Why? At 30%: cooldowns."), 4)
    eq(#ns.TacticSentences("\228\184\128\227\128\130\228\186\140\227\128\130"), 2, "the Chinese full stop")
    eq(#ns.TacticSentences(nil), 0)
    -- the longer name wins, a part of a word is no spell
    local f = ns.TacticSpellsIn("Dispel Arcane Bloom, cure Bloom. Abloom and Maulers stay plain: Maul.")
    eq(#f, 3)
    eq(f[1][3], "Arcane Bloom"); eq(f[1][4], "d")
    eq(f[2][3], "Bloom")
    eq(f[3][3], "Maul"); eq(f[3][4], "a")
    -- a link per spell, the game's spell where we know it; a lead without a spell stands out
    local links = {}
    local m = ns.TacticMarkup("Phase 1: run from Lunar Cascade and dispel Mycosis.", 249787, links)
    eq(#links, 2)
    eq(links[1].id, ns.TACTIC_SPELL_BOSS[249787]["Lunar Cascade"]); eq(links[1].kind, "a")
    eq(links[2].id, nil, "another boss's spell has no id here"); eq(links[2].kind, "d")
    eq(ns.TacticSpellId("Mycosis", 250076), 1258971)
    for npc, list in pairs(ns.TACTIC_SPELL_BOSS) do
        assert(ns.TacticsText[npc], npc .. " has no text")
        for name, id in pairs(list) do
            assert(ns.TACTIC_SPELLS[name], name .. " is no known name")
            assert(type(id) == "number" and id > 0)
        end
    end
    assert(m:find("|Hgdjtac:1|hLunar Cascade|h", 1, true) and m:find("|Hgdjtac:2|hMycosis|h", 1, true))
    assert(m:find("|c" .. ns.TACTIC_INK.lead .. "Phase 1|r", 1, true), "the lead is marked")
    assert(not ns.TacticMarkup("Soul Rip on you: run out.", nil, {}):find(ns.TACTIC_INK.lead, 1, true), "a lead with a spell keeps the spell's colour")
    -- every spell name is in the English texts, and the other languages keep it as it is
    for name in pairs(ns.TACTIC_SPELLS) do
        local seen = false
        for _, t in pairs(ns.TacticsText) do
            for _, k in ipairs({ "why", "how", "all", "tank", "heal" }) do
                if t[k] and t[k]:find(name, 1, true) then seen = true end
            end
        end
        assert(seen, name .. " is in no text")
    end
    -- two sets of talents: the role is the one of the set played, and follows the switch
    local given = UnitGroupRolesAssigned
    UnitGroupRolesAssigned = nil
    local T = dofile("tests/talents.lua")({ active = 2, sets = { { 0, 0, 31 }, { 0, 31, 0 } }, role = { "HEALER", "TANK" } })
    eq(ns.TacticRole(), "tank", "the set played, not the first one")
    local drawn, run, stale = 0, 0, 0
    local refresh, refreshRun, bisStale = ns.Refresh, ns.RefreshRun, ns.BisStale
    ns.Refresh, ns.RefreshRun, ns.BisStale = function() drawn = drawn + 1 end, function() run = run + 1 end, function() stale = stale + 1 end
    T.active = 1
    W.RunTimers()
    drawn, run, stale = 0, 0, 0
    W.Fire("ACTIVE_TALENT_GROUP_CHANGED", 1, 2)
    W.RunTimers()
    eq(drawn, 1, "the window draws again"); eq(run, 1, "and the run tracker"); eq(stale, 1, "My BiS List is asked again")
    eq(ns.TacticRole(), "dps", "the other set")
    ns.Pause(true); stale = 0; ns.Pause(false)
    W.RunTimers()
    eq(stale >= 1, true, "a switch while paused is not lost")
    ns.Refresh, ns.RefreshRun, ns.BisStale, UnitGroupRolesAssigned = refresh, refreshRun, bisStale, given
    T.Restore()
    -- the roles: folded but for the player's own, and the player's pick wins and is kept
    ns.db.tacOpen = nil
    local role = ns.TacticRole()
    eq(ns.TacticOpen("tank"), role == "tank")
    ns.SetTacticOpen("tank", true)
    eq(ns.TacticOpen("tank"), true)
    ns.db.tacOpen = "broken"
    eq(ns.TacticOpen("heal"), role == "heal", "a broken save is read as none")
    ns.db.tacOpen = nil
end)

test("boss health: the game's number wins over the data, a log's is about, a secret one is left alone", function()
    local W = Fake({})
    local ns = Load()
    local bosses = ns.Data.boss
    journal(ns)
    table.insert(ns.Data.boss.DM, { 599, "Marisa du'Paige", "", 18, 18, 0, 1, {}, {} })
    for _, key in ipairs({ "HYJAL", "BARROW", "ONYXIA" }) do
        for _, b in ipairs(bosses[key]) do
            local h = ns.Data.health[b[1]]
            assert(h and h[1] > 0 and h[2] == "l", b[2] .. " has a health read from kills")
            assert(ns.Data.ctype[b[1]], b[2] .. " has a creature type")
            assert(not h[5] or ns.L["HP_NOTE_" .. h[5]], b[2] .. ": its note has a text")
        end
    end
    eq(ns.Data.health[259904][1], 514058, "Tangleclaw from kills after the hotfix of 2026-12-16")
    eq(ns.Data.health[259904][6], nil, "so no cut is taken off any more")
    eq(ns.Data.health[257638][5], "SHARED", "Sylvestris and Stormwraith share one health")
    eq(ns.Data.health[259905][5], "SHARED", "and so do Ravus and Darlissa")
    eq(ns.Data.health[250078][5], "ENDS", "Nythus: the full bar, though the fight ends before it is empty")
    eq(ns.T.en.CTYPE, nil, "the type line is its icon and the type, without the word Type")
    ns.Data.health = { [639] = { 4168, "w" }, [599] = { 1881199, "l", 20, 3, "VARIES" } }
    eq(ns.HealthText(ns.Health(639)), ns.L.HP:format("4,168"), "Wowhead's number as it is")
    local hp, src, row = ns.Health(599)
    eq(src, "l")
    eq(ns.HealthText(hp, src), ns.L.HP_ABOUT:format("1,881,000"), "a log's number rounded and said as about")
    assert(ns.HealthTip(src, row):find(ns.L.HP_NOTE_VARIES, 1, true), "the note is in the tooltip")
    eq(ns.HealthText(nil), nil, "no number, no line")
    assert(not ns.HealthTip(src, row):find(ns.L.HP_CUT:format(20), 1, true), "no hotfix, no hotfix line")
    local tip = ns.HealthTip("l", { 571203, "l", 10, 2, nil, 20 })
    assert(tip:find(ns.L.HP_CUT:format(20), 1, true), "a hotfix cut is named in the tooltip, also without a note")
    local units = { target = "Creature-0-1-2-3-639-7", mouseover = "Creature-0-1-2-3-12345-1", nameplate1 = "Player-1-2" }
    UnitGUID = function(u) return units[u] end
    local max = 4500
    UnitHealthMax = function() return max end
    W.Fire("PLAYER_TARGET_CHANGED")
    eq(ns.db.health[639], 4500, "noted from the target")
    eq(select(2, ns.Health(639)), "seen", "the game's number wins")
    local b
    for _, x in ipairs(ns.Bosses("DM")) do if x.npc == 639 then b = x end end
    eq(b.hp, 4500, "the boss list carries it")
    W.Fire("UPDATE_MOUSEOVER_UNIT")
    eq(ns.db.health[12345], nil, "a creature of no journal is left alone")
    W.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    max = 5000
    issecretvalue = function(v) return v == 5000 end
    W.Fire("PLAYER_TARGET_CHANGED")
    eq(ns.db.health[639], 4500, "a secret health is left alone")
    issecretvalue = nil
    ns.Set("learn", false)
    W.Fire("PLAYER_TARGET_CHANGED")
    eq(ns.db.health[639], 4500, "the learn switch stops it")
    ns.Set("learn", true)
    ns.db.health = "broken"
    eq(ns.Health(639), 4168, "a broken save is read as none")
    W.Fire("PLAYER_TARGET_CHANGED")
    eq(ns.db.health[639], 5000, "and made anew")
    UnitGUID, UnitHealthMax = nil, nil
end)

test("boss type: Wowhead's type, the game's wins, by its name in the client's language", function()
    local W = Fake({})
    local ns = Load()
    journal(ns)
    eq(ns.Data.ctype and ns.Data.ctype[11517], 7, "the data has Oggleflint as a humanoid")
    eq(ns.Data.ctype and ns.Data.ctype[263564], nil, "a type not specified is left out")
    ns.Data.ctype = { [639] = 7 }
    local t, src = ns.CreatureType(639)
    eq(t, 7) eq(src, "w")
    eq(ns.CreatureTypeName(7), ns.L.CT_7, "our own name without the game's")
    eq(ns.CreatureTypeName(10), nil, "not specified shows nothing")
    for id in pairs(ns.CREATURE_ICON) do assert(ns.L["CT_" .. id], "CT_" .. id) end
    local b
    for _, x in ipairs(ns.Bosses("DM")) do if x.npc == 639 then b = x end end
    eq(b.ctype, 7, "the boss list carries it")
    local units = { target = "Creature-0-1-2-3-639-7", mouseover = "Creature-0-1-2-3-12345-1" }
    UnitGUID = function(u) return units[u] end
    local name = ns.L.CT_9
    UnitCreatureType = function() return name end
    W.Fire("PLAYER_TARGET_CHANGED")
    eq(ns.db.ctype[639], 9, "noted from the target by its name")
    eq(select(2, ns.CreatureType(639)), "seen", "the game's type wins")
    W.Fire("UPDATE_MOUSEOVER_UNIT")
    eq(ns.db.ctype[12345], nil, "a creature of no journal is left alone")
    name = "Dämon?"
    issecretvalue = function(v) return v == "Dämon?" end
    W.Fire("PLAYER_TARGET_CHANGED")
    eq(ns.db.ctype[639], 9, "a secret name is left alone")
    issecretvalue = nil
    UnitCreatureType = function() return "x", 3 end
    ns.Set("learn", false)
    W.Fire("PLAYER_TARGET_CHANGED")
    eq(ns.db.ctype[639], 9, "the learn switch stops it")
    ns.Set("learn", true)
    W.Fire("PLAYER_TARGET_CHANGED")
    eq(ns.db.ctype[639], 3, "the id a newer client gives")
    ns.db.ctype = "broken"
    eq(ns.CreatureType(639), 7, "a broken save is read as none")
    UnitGUID, UnitCreatureType = nil, nil
end)

test("raid tracker notes: every boss with a tactic has short notes for every role, the same in every language", function()
    for lang, locale in pairs(TAC_LOCALES) do
        Fake({ level = 60, locale = locale })
        local ns = Load()
        if lang == "pl" then
            ns.lang = "pl"
            assert(loadfile("Gulli-DungeonPrep/TacticsNotes_pl.lua"))("Gulli-DungeonPrep", ns)
        end
        local n = 0
        for _, key in ipairs({ "HYJAL", "BARROW", "ONYXIA" }) do
            for _, b in ipairs(ns.TacticBosses(key)) do
                local en = ns.TacticsNotes[b.npc]
                eq(en ~= nil, b.has, b.name .. ": notes exactly where a tactic is")
                if en then
                    n = n + 1
                    local own = lang == "en" and en or rawget(ns.TacticsNotesL, b.npc)
                    assert(own, b.name .. " has notes in " .. lang)
                    assert(type(own.main) == "string" and #own.main > 10 and not own.main:find("|", 1, true), b.name .. " main, " .. lang)
                    for _, k in ipairs({ "all", "tank", "heal", "dps" }) do
                        assert(type(own[k]) == "table" and #own[k] >= 1 and #own[k] <= 3, b.name .. " " .. k .. ": one to three lines, " .. lang)
                        eq(#own[k], #en[k], b.name .. " " .. k .. ": as many lines in " .. lang)
                        for i, line in ipairs(own[k]) do
                            assert(type(line) == "string" and #line > 5 and not line:find("|", 1, true), "plain words")
                            eq(#ns.TacticSpellsIn(line), #ns.TacticSpellsIn(en[k][i]), b.name .. " " .. k .. " " .. i .. ": the same spells in " .. lang)
                        end
                    end
                    for _, role in ipairs(ns.NOTE_ROLES) do
                        local note = ns.TacticNote(b.npc, role)
                        eq(note.main, own.main)
                        eq(note.mine[1], own[role][1], "the role's own lines")
                    end
                end
            end
        end
        eq(n, 23, "twenty-three bosses in " .. lang)
        ns.TACTIC_PLANS[259911], ns.TacticsText[259911], ns.TacticsNotes[259911] = nil, nil, nil -- as if nobody wrote him down
        eq(ns.TacticNote(259911, "tank"), nil, "a boss nobody wrote down has no notes")
    end
    -- a part a language lacks falls back to English
    Fake({ level = 60, locale = "deDE" })
    local ns = Load()
    ns.TacticsNotesL[10184] = { main = "Kurz", all = {}, tank = { "Eins" } }
    local note = ns.TacticNote(10184, "heal")
    eq(note.main, "Kurz")
    eq(note.mine[1], ns.TacticsNotes[10184].heal[1], "the missing role is English")
    eq(note.all[1], ns.TacticsNotes[10184].all[1])
    ns.TacticsNotesL = "broken"
    eq(ns.TacticNote(10184, "tank").main, ns.TacticsNotes[10184].main)
end)

test("raid tracker: the raid's parts, its id, the note of the player's role, the fight, nothing secure in a fight", function()
    local W = Fake({ level = 60, instance = "raid" })
    GetInstanceInfo = function() return "Hyjal Summit", "raid", 0, "", 20, 0, false, 9001 end
    C_DateAndTime = C_DateAndTime or {}
    C_DateAndTime.GetSecondsUntilWeeklyReset = function() return 3 * 86400 end
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    local v = ns.RunTrackerView()
    eq(v.key, "HYJAL")
    assert(v.raid, "a raid")
    eq(#v.parts, 6, "Hyjal's six parts")
    local n = 0
    for _, p in ipairs(v.parts) do
        n = n + p.total
        assert(p.name ~= "" and p.name ~= p.wing, "a part has its name")
    end
    eq(n, v.total, "every boss stands in one part")
    eq(v.parts[1].state, "here", "the part of the next boss")
    eq(v.parts[2].state, "ahead")
    eq(v.idLeft, 3 * 86400, "no lockout yet: the weekly reset")
    assert(not v.idSaved)
    -- the note: the next boss, for the role the game gives, else damage
    eq(v.note.c, v.bosses[1])
    assert(not v.note.fight)
    eq(v.note.role, "dps", "no role from the game: damage")
    local en = ns.TacticsNotes[v.bosses[1].npc]
    eq(#v.note.lines, 1 + #en.dps, "the main line and the role's")
    eq(v.note.lines[1][2], "main")
    eq(v.note.lines[2][2], "mine")
    UnitGroupRolesAssigned = function() return "HEALER" end
    eq(ns.RunTrackerView().note.role, "heal", "the game's role")
    eq(ns.StepNoteRole(), "dps", "a click on the chip: the next role")
    eq(ns.StepNoteRole(), "tank")
    eq(ns.RunTrackerView().note.role, "tank", "the player's pick wins")
    eq(ns.db.noteRole, nil, "and is never saved")
    -- folded: the main line alone
    ns.Set("runNote", false)
    eq(#ns.RunTrackerView().note.lines, 1)
    ns.Set("runNote", true)
    -- kills: the part is done, the next one is here
    ns.NoteRunKill(v.bosses[1].npc)
    v = ns.RunTrackerView()
    eq(v.parts[1].state, "done")
    eq(v.parts[2].state, "here")
    eq(v.note.c, v.bosses[2])
    -- the tooltip of a raid circle: its part, the fight in short, the role's lines
    local tip, heads, wing = ns.RunTip(v.bosses[2], v.total, true), 0, false
    for _, line in ipairs(tip) do
        if line[2] == "head" then heads = heads + 1 end
        if line[1] == v.parts[2].name then wing = true end
    end
    eq(heads, 2, "in short, and for the role")
    assert(wing, "the part's name")
    for _, line in ipairs(ns.RunTip(v.bosses[2], v.total)) do assert(line[2] ~= "head", "a dungeon's tooltip has no notes") end
    -- the panel: a secure button per circle, the smaller circles of a raid
    ns.RefreshRun(true)
    local frame, secure = ns.RunFrame(), ns.RunSecure()
    assert(frame:IsShown())
    local circles = 0
    for _, c in ipairs(frame.circles) do if c:IsShown() then circles = circles + 1 end end
    eq(circles, v.total)
    local aimed = 0
    for _, s in ipairs(secure) do if rawget(s, "c") then aimed = aimed + 1 end end
    eq(aimed, circles, "a target button over every circle")
    -- a pull: another boss than the next one; the note follows the fight, the buttons stay
    W.combat = true
    local had = rawget(secure[3], "c")
    local third = v.bosses[3]
    W.guids = { boss1 = "Creature-0-4170-9001-55-" .. third.npc .. "-00001111" }
    W.Fire("ENCOUNTER_START", 99123, "Somebody", 1, 20)
    v = ns.RunTrackerView()
    eq(v.fight, v.bosses[3], "the boss frames name the fight")
    assert(v.note.fight, "the note is about the fight")
    eq(v.note.c, v.bosses[3])
    local marks = 0
    for _, line in ipairs(v.note.lines) do if line[2] == "mark" then marks = marks + 1 end end
    assert(marks <= ns.NOTE_MARKS)
    for _, p in ipairs(v.parts) do
        if p.state == "here" then
            local found
            for _, c in ipairs(p.list) do if c == v.fight then found = true end end
            assert(found, "the part of the fight is here")
        end
    end
    ns.StepNoteRole()
    ns.Set("runNote", false)
    ns.RefreshRun(true)
    ns.Set("runNote", true)
    ns.RefreshRun(true)
    eq(rawget(secure[3], "c"), had, "in a fight the secure buttons are left alone")
    eq(#W.blocked, 0, "and nothing the game would refuse")
    -- the fight ends: the note is the next boss again
    W.Fire("ENCOUNTER_END", 99123, "Somebody", 1, 20, 0)
    assert(not ns.RunTrackerView().fight, "a wipe ends the fight")
    -- by name, when no boss frame tells
    W.guids = {}
    W.Fire("ENCOUNTER_START", 99124, third.name, 1, 20)
    eq(ns.RunTrackerView().fight.npc, third.npc, "the encounter's name")
    W.now = W.now + ns.FIGHT_MAX + 1
    eq(ns.RunTrackerView().fight, nil, "a fight nobody ended is over after a while")
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    eq(#W.blocked, 0)
    -- a boss nobody wrote down says so
    ns.TACTIC_PLANS[259911], ns.TacticsText[259911], ns.TacticsNotes[259911] = nil, nil, nil -- as if nobody wrote him down
    ns.runFight = { npc = 259911, at = W.now }
    GetInstanceInfo = function() return "Barrow Deeps", "raid", 0, "", 10, 0, false, 9002 end
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    ns.runFight = { npc = 259911, at = time() }
    v = ns.RunTrackerView()
    if v and v.key == "BARROW" and v.fight then
        eq(v.note.has, nil)
        eq(v.note.lines[1][2], "none")
    end
    -- a dungeon keeps its own look
    UnitGroupRolesAssigned = nil
end)

test("raid tracker: a raid of one part has no rows of parts, a dungeon none of this", function()
    local W = Fake({ level = 60, instance = "raid" })
    GetInstanceInfo = function() return "Onyxia's Lair", "raid", 0, "", 40, 0, false, 249 end
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    local v = ns.RunTrackerView()
    eq(v.key, "ONYXIA")
    assert(v.raid and v.parts == nil, "one part: the plain circles")
    assert(v.note and v.note.has, "its note")
    ns.RefreshRun(true)
    assert(ns.RunFrame():IsShown())
    for _, c in ipairs(ns.Bosses("ONYXIA")) do ns.NoteRunKill(c.npc) end
    eq(ns.RunTrackerView().note, nil, "every boss dead: no note")
    ns.RefreshRun(true)
    W = Fake({ level = 60, areas = AREAS, instance = "party" })
    GetInstanceInfo = function() return "Stratholme", "party", 1, "", 5, 0, false, 329 end
    ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    v = ns.RunTrackerView()
    assert(not v.raid and v.parts == nil and v.note == nil, "a dungeon is as it was")
end)

test("raid tracker: the player picks the next boss, the pick ends with its death, the fight and leaving", function()
    local W = Fake({ level = 60, instance = "raid" })
    GetInstanceInfo = function() return "Hyjal Summit", "raid", 0, "", 20, 0, false, 9001 end
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    local v = ns.RunTrackerView()
    local fifth = v.bosses[5].npc
    assert(v.bosses[1].next and not v.note.picked, "the order's first boss at first")
    assert(ns.PickNext("HYJAL", fifth), "a boss of the raid can be picked")
    v = ns.RunTrackerView()
    assert(v.bosses[5].next and v.bosses[5].picked and not v.bosses[1].next, "the pick is the next boss")
    eq(v.note.c, v.bosses[5], "the note follows it")
    assert(v.note.picked, "and says it is the player's pick")
    local here
    for _, p in ipairs(v.parts) do if p.state == "here" then here = p.wing end end
    eq(here, v.bosses[5].wing, "its part is the one the raid is at")
    local off = false
    for _, line in ipairs(ns.RunTip(v.bosses[5], v.total, true)) do if line[1] == ns.L.RUN_PICK_OFF then off = true end end
    assert(off, "its tooltip says how to give the order back")
    eq(GulliDungeonPrepDB.runPick, nil, "never saved")
    -- another kill keeps the pick; the fight's boss wins over it in the note
    ns.NoteRunKill(v.bosses[1].npc)
    v = ns.RunTrackerView()
    eq(v.note.c, v.bosses[5])
    -- the same click again: the usual order
    assert(ns.PickNext("HYJAL", fifth))
    v = ns.RunTrackerView()
    assert(v.bosses[2].next and not v.note.picked, "back to the order")
    -- its death ends the pick
    ns.PickNext("HYJAL", fifth)
    ns.NoteRunKill(fifth)
    v = ns.RunTrackerView()
    assert(v.bosses[2].next and ns.runPick == nil, "a dead pick is forgotten")
    assert(not ns.PickNext("HYJAL", fifth), "a dead boss is never picked")
    assert(not ns.PickNext("HYJAL", 1), "nor a creature that is no boss of the raid")
    assert(not ns.PickNext("STRATL", 10516), "nor a dungeon's boss")
    -- the click on a circle picks, also in a fight (nothing secure changes)
    ns.RefreshRun(true)
    local secure = ns.RunSecure()
    local b
    for _, s in ipairs(secure) do if s.c and s.c.npc == v.bosses[4].npc then b = s end end
    assert(b, "the circle's button")
    W.combat = true
    W.blocked = {}
    b:GetScript("PostClick")(b, "LeftButton", false)
    eq(ns.runPick and ns.runPick.npc, v.bosses[4].npc, "the click picked it")
    eq(#W.blocked, 0, "nothing the game refuses in a fight")
    W.combat = false
    -- leaving the raid forgets it
    W.instance = nil
    GetInstanceInfo = function() return "Azeroth", "none", 0, "", 0, 0, false, 0 end
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    eq(ns.runPick, nil, "left with the raid")
end)

test("run tracker height: the panel keeps within the player's height and scrolls as one sheet", function()
    local W = Fake({ level = 60, instance = "raid" })
    GetInstanceInfo = function() return "Hyjal Summit", "raid", 0, "", 20, 0, false, 9001 end
    local ns = Load()
    -- the setting: a default, limits, a broken save
    eq(ns.RunHeight(), 400, "400 at first")
    GulliDungeonPrepDB.runHeight = 5000
    eq(ns.RunHeight(), ns.RUN_H_MAX)
    GulliDungeonPrepDB.runHeight = -3
    eq(ns.RunHeight(), ns.RUN_H_MIN)
    GulliDungeonPrepDB.runHeight = "tall"
    eq(ns.RunHeight(), 400, "a broken save is the default")
    GulliDungeonPrepDB.runHeight = 0 / 0
    eq(ns.RunHeight(), 400, "and so is no number")
    GulliDungeonPrepDB.runHeight = 400
    -- the panel in a raid: one scroll for the bosses and the note together
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    ns.RefreshRun(true)
    local sv = ns.RunScrollView()
    assert(sv.max > 0, "Hyjal does not fit 400: the panel scrolls")
    assert(sv.seen < 400 and sv.all > sv.seen, "what shows keeps within the height")
    eq(sv.note, nil, "the note has no scroll of its own")
    assert(ns.RunScroll(1), "the wheel scrolls the panel")
    assert(sv.at > 0 and sv.at <= sv.max, "within its limits")
    for _ = 1, 80 do ns.RunScroll(1) end
    eq(sv.at, sv.max, "never past the end")
    for _ = 1, 80 do ns.RunScroll(-1) end
    eq(sv.at, 0, "nor before the start")
    assert(not sv.guard, "out of a fight the buttons follow the circles")
    -- a taller panel shows more, the tallest all of it
    GulliDungeonPrepDB.runHeight = 900
    ns.RefreshRun(true)
    eq(ns.RunScrollView().max, 0, "at 900 all of Hyjal shows")
    assert(not ns.RunScroll(1), "nothing to scroll then")
    GulliDungeonPrepDB.runHeight = 400
    ns.RefreshRun(true)
    -- in a fight the panel still scrolls; the secure buttons stay, so a guard takes the clicks
    W.combat = true
    W.blocked = {}
    assert(ns.RunScroll(1), "the panel scrolls in a fight")
    assert(sv.at > 0 and sv.guard, "and the guard lies over the buttons that no longer match")
    for _ = 1, 80 do ns.RunScroll(-1) end
    assert(not sv.guard, "back where the fight began the clicks work again")
    ns.RunScroll(1)
    eq(#W.blocked, 0, "nothing the game refuses in a fight")
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    ns.RefreshRun(true)
    assert(not ns.RunScrollView().guard, "after the fight the buttons are aimed anew")
    eq(ns.RunScrollView().aimed, ns.RunScrollView().at)
end)

test("run tracker height: the hub's Unlock mode sets it with the grip under the mover", function()
    local W = Fake({ level = 60, instance = "raid" })
    GetInstanceInfo = function() return "Hyjal Summit", "raid", 0, "", 20, 0, false, 9001 end
    local ns = Load()
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    ns.RefreshRun(true)
    local m = ns.RunFrame().mover
    assert(m and m.height == ns.RUN_HEIGHT and m.grip, "the mover has the height grip")
    ns.MoveRun(true)
    ns.Skin.SetMoverHeight(m, 600)
    eq(ns.db.runHeight, 600, "the grip keeps the same setting as the stepper")
    eq(ns.RunHeight(), 600)
    ns.Skin.SetMoverHeight(m, 5000)
    eq(ns.RunHeight(), ns.RUN_H_MAX, "never past the most")
    ns.Skin.SetMoverHeight(m, nil)
    eq(ns.RunHeight(), 400, "a right click gives the default back")
    W.combat = true
    ns.Skin.SetMoverHeight(m, 700)
    eq(ns.RunHeight(), 400, "nothing in a fight")
    W.combat = false
    ns.MoveRun(false)
    GetInstanceInfo = nil
end)

test("the quest tracker keeps under the player's height limit", function()
    Fake({})
    local ns = Load()
    eq(ns.TrackerMax(), ns.TRACK_HEIGHT.get())
    local first = ns.TrackerMax()
    ns.TRACK_HEIGHT.set(250)
    eq(ns.db.trackerMax, 250)
    eq(ns.TrackerMax(), 250)
    ns.TRACK_HEIGHT.set(10)
    assert(ns.TrackerMax() >= ns.TRACK_HEIGHT.min, "never under three rows")
    ns.TRACK_HEIGHT.set(nil)
    eq(ns.TrackerMax(), first, "the default back")
end)

-- The loot card under a boss (owner's pick of 2026-12-16).
local function lootLine(item, classID, subclassID, fits, extra)
    local l = { item = item, name = "Item " .. item, quality = 3, pct = 10, classID = classID,
                subclassID = subclassID, equipLoc = "", fits = fits }
    for k, v in pairs(extra or {}) do l[k] = v end
    return l
end

test("Onyxia lists only her own loot: no world drops, one Head for the player's side", function()
    for _, side in ipairs({ { "Alliance", 18423, 18422 }, { "Horde", 18422, 18423 } }) do
        Fake({ faction = side[1] })
        local ns = Load()
        local ony
        for _, b in ipairs(ns.Bosses("ONYXIA")) do if b.npc == 10184 then ony = b end end
        assert(ony, "Onyxia is in the data")
        local has = {}
        for _, l in ipairs(ony.loot) do
            has[l.item] = true
            assert((l.quality or 0) >= 4 or l.item == 17966 or l.item == 17965, "no world drop: " .. l.item)
        end
        assert(has[17966] and has[17965], "the backpack and the sack of gems stay")
        assert(has[side[2]] and not has[side[3]], side[1] .. ": one Head of Onyxia")
        -- world loot the player picked up from her is not her loot either
        ns.db.drops = { [10184] = { [15278] = 1 } }
        ns.db.kills = { [10184] = 1 }
        for _, b in ipairs(ns.Bosses("ONYXIA")) do
            if b.npc == 10184 then for _, l in ipairs(b.loot) do assert(l.item ~= 15278, "own world loot stays out") end end
        end
    end
end)

test("boss loot: what fits the class comes first, upgrades and wishes on top, the rest by kind", function()
    Fake({})
    local ns = Load()
    local lines = {
        lootLine(1, 4, 2, true, { pct = 30 }),
        lootLine(2, 4, 2, true, { pct = 5, wish = true }),
        lootLine(3, 4, 2, true, { pct = 2, better = true }),
        lootLine(4, 15, 0, true, { pct = 1 }),
        lootLine(5, 4, 2, true, { pct = 30 }),
        lootLine(6, 2, 7, false),
        lootLine(7, 2, 8, false),
        lootLine(8, 4, 4, false),
    }
    local mine, blocks, rest = ns.BossLoot(lines)
    local ids = {}
    for i, l in ipairs(mine) do ids[i] = l.item end
    eq(table.concat(ids, ","), "3,2,4,1,5", "upgrade, wish, token, then by chance, then by id")
    eq(rest, 3)
    eq(#blocks, 2, "weapons and plate")
    eq(blocks[1].kind, "weapon"); eq(#blocks[1].lines, 2)
    local none, nob, n = ns.BossLoot(nil)
    eq(#none, 0); eq(#nob, 0); eq(n, 0, "no loot is no error")
end)

test("boss loot: the others' items are one list of heads and rows, and a long one scrolls to its end", function()
    Fake({})
    local ns = Load()
    local few = { { lines = { 1, 2 } }, { lines = { 3 } } }
    local shown, offset, max, total = ns.BossLootView(few, 0, 22 * 2 + 20 * 3, 22, 20)
    eq(#shown, 5); eq(offset, 0); eq(max, 0, "all of it fits: nothing to scroll"); eq(total, 5)
    eq(shown[1].head, few[1]); eq(shown[2].line, 1); eq(shown[2].first, true); eq(shown[3].first, false)
    eq(shown[4].head, few[2]); eq(shown[4].y, 22 + 40); eq(shown[5].y, 22 + 40 + 22)
    -- one pixel short: the last row waits behind the wheel, never cut
    shown, offset, max = ns.BossLootView(few, 0, 22 * 2 + 20 * 3 - 1, 22, 20)
    eq(#shown, 3, "a head never stands last without its row"); eq(max, 1)
    shown, offset = ns.BossLootView(few, 9, 22 * 2 + 20 * 3 - 1, 22, 20)
    eq(offset, 1, "never past the end"); eq(#shown, 4); eq(shown[#shown].line, 3, "the end is in sight")
    eq(shown[1].line, 1, "a list may start on a row")
    shown, offset = ns.BossLootView(few, -3, 100, 22, 20)
    eq(offset, 0, "never above the top")
    -- the same look for any number of items: only heads and rows
    local many = { { lines = {} }, { lines = {} } }
    for i = 1, 12 do many[1].lines[i] = i end
    for i = 1, 4 do many[2].lines[i] = 100 + i end
    shown, offset, max, total = ns.BossLootView(many, 0, 202, 22, 20)
    eq(total, 18); eq(#shown, 10); assert(max > 0)
    shown = ns.BossLootView(many, max, 202, 22, 20)
    eq(shown[#shown].line, 104)
    local used = shown[#shown].y + 20
    assert(used <= 202, "what shows fits the height")
    -- a card lower than one entry still shows one
    shown = ns.BossLootView(few, 0, 5, 22, 20)
    eq(#shown, 1)
    shown, offset, max, total = ns.BossLootView({}, 0, 200, 22, 20)
    eq(#shown, 0); eq(max, 0); eq(total, 0)
end)

test("boss loot card: rows for the class at the left, rows by kind for the rest, both scroll by the wheel", function()
    Fake({})
    local ns = Load()
    local g = ns.BuildBossLoot(CreateFrame("Frame"))
    -- the fake frames are always 300 high: a head of 22 and rows of 20
    local fit = math.floor((300 - 22) / 20)
    eq(ns.BossLootHeight(), 22 + ns.BOSS_LOOT_ROWS * 20, "the card is a head and its rows high")
    local function shown(list, from)
        local n = 0
        for i = from or 1, #list do if list[i]:IsShown() then n = n + 1 end end
        return n
    end
    -- nothing at all
    g:SetData({})
    eq(g.empty:IsShown(), true); eq(g.left:IsShown(), false)
    -- only items for the class: the left list alone, as wide as the card
    local lines = {}
    for i = 1, 3 do lines[i] = lootLine(i, 4, 2, true) end
    g:SetData(lines)
    eq(g.empty:IsShown(), false); eq(g.right:IsShown(), false)
    eq(#g.mine, 3); eq(shown(g.rows), 3)
    -- a few for others: rows under a head per kind
    lines[4] = lootLine(4, 2, 7, false)
    lines[5] = lootLine(5, 4, 4, false)
    g:SetData(lines)
    eq(g.right:IsShown(), true)
    eq(shown(g.cells), 2); eq(shown(g.heads, 2), 2); eq(g.restBar:IsShown(), false)
    -- a raid boss: many on both sides, and the right side is still rows under heads
    lines = {}
    for i = 1, 20 do lines[#lines + 1] = lootLine(i, 4, 2, true, { pct = 50 - i }) end
    for i = 31, 42 do lines[#lines + 1] = lootLine(i, 2, 7, false) end
    for i = 43, 46 do lines[#lines + 1] = lootLine(i, 4, 4, false) end
    g:SetData(lines)
    eq(rawget(g, "tiles"), nil, "no icon tiles any more")
    assert(shown(g.cells) > 0 and shown(g.cells) < 16, "as many rows of the others as the card holds")
    eq(shown(g.heads, 2), 1, "the second kind waits behind the wheel")
    eq(g.restBar:IsShown(), true, "a scroll bar on the right while there is more")
    eq(g.restOffset, 0)
    local rwheel = g.right:GetScript("OnMouseWheel")
    rwheel(g.right, -1); eq(g.restOffset, 1)
    rwheel(g.right, 1); rwheel(g.right, 1); eq(g.restOffset, 0, "never above the top")
    for _ = 1, 30 do rwheel(g.right, -1) end
    eq(g.restOffset, g.restMax, "never past the end")
    local last
    for _, c in ipairs(g.cells) do if c:IsShown() then last = c end end
    eq(last.loot, lines[#lines], "the last item is in sight at the end")
    eq(shown(g.rows), fit, "as many rows as the card holds")
    eq(g.bar:IsShown(), true, "a scroll bar while there is more")
    eq(g.offset, 0)
    local wheel = g.left:GetScript("OnMouseWheel")
    wheel(g.left, -1); eq(g.offset, 1)
    wheel(g.left, 1); wheel(g.left, 1); eq(g.offset, 0, "never above the top")
    for _ = 1, 20 do wheel(g.left, -1) end
    eq(g.offset, 20 - fit, "never past the end")
    eq(g.restOffset, g.restMax, "the left wheel leaves the right list alone")
    -- back to a small list: the offsets and the bars go
    g:SetData({ lootLine(1, 4, 2, true), lootLine(2, 2, 7, false) })
    eq(g.offset, 0); eq(g.restOffset, 0); eq(g.bar:IsShown(), false); eq(g.restBar:IsShown(), false)
    eq(shown(g.cells), 1)
end)

test("In Demand: the week's set is learned, the others wait, its dungeons come first", function()
    Fake({ level = 60, now = 1000 })
    local ns = Load()
    ns.db.mainOnly = false -- the sets are no levelling chain: shown with Chains only off
    local reset = 3 * 86400
    C_DateAndTime = { GetSecondsUntilWeeklyReset = function() return reset end }
    local function stateIn(key, id)
        local q = ns.Quests(key, 60)
        for _, g in ipairs({ "log", "take", "later" }) do
            for _, e in ipairs(q[g]) do if e.id == id then return g, e end end
        end
    end
    -- nothing known yet: every set can be taken, the contents are as before
    eq(ns.InDemand(), nil)
    eq((stateIn("ST", 96088)), "take")
    eq((stateIn("LBRS", 96075)), "take")
    eq(#ns.InDemandKeys(60), 0)
    -- each set is in the list of every dungeon it sends to
    for id, keys in pairs(ns.IN_DEMAND) do
        for _, key in ipairs(keys) do eq((stateIn(key, id)), "take", id .. " in " .. key) end
    end
    -- and its page names the boss of the dungeon it is looked at from
    for key, boss in pairs({ SCHOLO = "Darkmaster Gandling", STRATU = "Baron Rivendare", STRATL = "Grand Crusader Dathrohan" }) do
        local _, e = stateIn(key, 96087)
        local b = ns.QuestBosses(e, key)
        eq(#b, 1, key); eq(b[1].name, boss)
    end
    -- the quest page of another quest notes nothing
    GetQuestID = function() return 168 end
    W.Fire("QUEST_DETAIL")
    eq(ns.InDemand(), nil)
    -- Pix's list offers Titan Relics
    C_GossipInfo = { GetAvailableQuests = function() return { { questID = 96088 } } end }
    W.Fire("GOSSIP_SHOW")
    eq(ns.InDemand(), 96088)
    eq((stateIn("ST", 96088)), "take")
    local g, e = stateIn("LBRS", 96075)
    eq(g, "later"); eq(e.why, "WHY_NOT_WEEK")
    eq(ns.NeedText(e.need, e.why), ns.L.WHY_NOT_WEEK)
    eq(table.concat(ns.InDemandKeys(60), ","), "ST,BLACKMAW,SHAPERS")
    eq(ns.InDemandOf("BLACKMAW", 60), true); eq(ns.InDemandOf("BRD", 60), false)
    eq(#ns.InDemandKeys(59), 0, "only for level 60")
    -- the contents put the week's dungeons first, under their own head
    local all = ns.Dungeons(60)
    local list = ns.Contents(all, "level", 60, {}, false)
    eq(list[1].head, ns.L.G_IN_DEMAND)
    eq(list[2].d.key, "ST"); eq(list[3].d.key, "BLACKMAW"); eq(list[4].d.key, "SHAPERS")
    local seen = 0
    for _, r in ipairs(list) do if r.d and r.d.key == "ST" then seen = seen + 1 end end
    eq(seen, 1, "a dungeon once")
    local st
    for _, d in ipairs(all) do if d.key == "ST" then st = d end end
    local chip
    for _, c in ipairs(ns.TitlePage(st, 60, "level").chips) do if c.key == "demand" then chip = c end end
    assert(chip and chip.value == ns.L.CHIP_DEMAND_WEEK, "the In Demand chip on the title page")
    -- the raids' shelf has no such group
    local raids = ns.Contents(all, "raids", 60, {}, false, "raids")
    for _, r in ipairs(raids) do assert(r.head ~= ns.L.G_IN_DEMAND) end
    -- the accept of another set's quest moves the week (the game offers only the week's)
    W.Fire("QUEST_ACCEPTED", 96076)
    eq(ns.InDemand(), 96076)
    -- the quest handed in: done, the others closed, nothing put first any more
    W.done[96076] = true
    eq(ns.InDemand(), 96076)
    eq(#ns.InDemandKeys(60), 0)
    eq((ns.Contents(all, "level", 60, {}, false))[1].head ~= ns.L.G_IN_DEMAND, true)
    W.done[96076] = nil
    -- the weekly reset forgets the noted set
    W.now = W.now + reset + 1
    eq(ns.InDemand(), nil)
    -- a broken save and a client without the reset time note nothing
    GulliDungeonPrepDB.inDemand = "x"
    eq(ns.InDemand(), nil)
    C_DateAndTime = nil
    eq(ns.NoteInDemand(96088), false)
    eq(ns.InDemand(), nil)
    C_GossipInfo, GetQuestID = nil, nil
end)

-- Boss names ---------------------------------------------------------------------------------------
test("boss names: the game's own in every language of the client, ours in Polish, English elsewhere", function()
    local function find(list, npc) for _, b in ipairs(list) do if b.npc == npc then return b end end end
    -- every journal boss and partner has a name and every tag its title, in every language
    for lang, locale in pairs(TAC_LOCALES) do
        if lang ~= "en" then
            Fake({ level = 60, locale = locale })
            local ns = Load()
            if lang == "pl" then
                ns.lang = "pl"
                assert(loadfile("Gulli-DungeonPrep/JournalNames_pl.lua"))("Gulli-DungeonPrep", ns)
            end
            local L = ns.Data.L
            assert(type(L) == "table" and type(L.boss) == "table", "names in " .. lang)
            -- Polish is ours, so it names every boss; the game's languages name every boss
            -- Wowhead had a translation for (the newest raids' only once it has one)
            local named, all = 0, 0
            for _, rows in pairs(ns.Data.boss) do
                for _, r in ipairs(rows) do
                    all = all + 1
                    local name = L.boss[r[1]]
                    if name ~= nil then
                        named = named + 1
                        assert(type(name) == "string" and name ~= "" and not name:find("|", 1, true), r[2] .. " in " .. lang)
                    else
                        assert(lang ~= "pl", r[2] .. " named in Polish")
                    end
                    if lang == "pl" and r[3] and r[3] ~= "" then
                        assert(type(L.tag[r[1]]) == "string" and L.tag[r[1]] ~= "", r[2] .. "'s title in Polish")
                    end
                end
            end
            assert(named >= all * 0.85, lang .. ": " .. named .. " of " .. all .. " bosses named")
            for _, parts in pairs(ns.Data.also or {}) do
                for _, p in ipairs(parts) do
                    assert(lang ~= "pl" or L.boss[p[1]], p[3] .. " named in Polish")
                end
            end
        end
    end
    -- a Russian client: the list, a merged entry, the tracker and the target name
    Fake({ level = 60, locale = "ruRU" })
    local ns = Load()
    local rfc = ns.Bosses("RFC")
    eq(find(rfc, 11520).name, ns.Data.L.boss[11520])
    eq(find(rfc, 11520).en, "Taragaman the Hungerer", "the English name kept beside it")
    assert(find(rfc, 11520).name ~= "Taragaman the Hungerer", "in Russian")
    eq(find(rfc, 11517).tag, ns.Data.L.tag[11517], "the title too")
    local hz = find(ns.Bosses("ST"), 5721)
    assert(hz.name:find(" и ", 1, true), "two bosses as one, joined in Russian: " .. hz.name)
    eq(ns.BossName(5720, "Weaver"), ns.Data.L.boss[5720])
    eq(ns.BossCreatureName(5721, "Dreamscythe"), ns.Data.L.npc[5721], "the creature's own name, not the entry's")
    eq(ns.BossCreatureName(5720, "Weaver"), ns.Data.L.boss[5720], "a partner by its own name")
    for _, c in ipairs(ns.RunCircles("RFC")) do
        if c.npc == 11520 then eq(c.name, ns.Data.L.boss[11520]) end
    end
    C_TooltipInfo = nil
    eq(ns.BossTargetName(11520, "Taragaman the Hungerer"), ns.Data.L.boss[11520], "the target name in the client's language")
    -- an English client: English, and no other language in memory
    Fake({ level = 60 })
    ns = Load()
    eq(find(ns.Bosses("RFC"), 11520).name, "Taragaman the Hungerer")
    eq(ns.BossName(11520, "Taragaman the Hungerer"), "Taragaman the Hungerer")
    eq(ns.Data.L, nil, "no other language in memory")
end)

test("the hub's switch: a paused journal shows, counts and leads nothing, and goes on where it was", function()
    local reg
    Fake({ level = 20, db = { tracker = "DM" } })
    GulliToolkit = { Register = function(t) reg = t end }
    local ns = Load()
    GulliToolkit = nil
    assert(type(reg.pause) == "function", "the hub gets a pause")
    local money = 1000
    GetMoney = function() return money end
    GetInstanceInfo = function() return "The Deadmines", "party", 1, "", 5, 0, false, 36 end
    W.instance = "party"
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    ns.db.tracker = "DM"
    ns.RefreshTracker()
    assert(ns.RunFrame():IsShown() and ns.TrackerFrame():IsShown(), "both trackers show")
    local function loot(n) W.Fire("CHAT_MSG_MONEY", "x"); money = money + n; W.Fire("PLAYER_MONEY") end
    loot(40)
    eq(ns.RunTrackerView().money, 40)
    ns.StartGuide("DM")
    reg.pause(true)
    assert(not ns.RunFrame():IsShown(), "paused: the run tracker hides")
    assert(not ns.TrackerFrame():IsShown(), "and the quest tracker")
    eq(ns.guide, nil, "nothing leads")
    loot(500)
    W.Fire("CHAT_MSG_SYSTEM", "The Deadmines has been reset.")
    W.Fire("PLAYER_ENTERING_WORLD", false, true)
    W.RunTimers()
    assert(not ns.RunFrame():IsShown(), "still hidden after a reload's event")
    reg.pause(false)
    assert(ns.RunFrame():IsShown() and ns.TrackerFrame():IsShown(), "both are back")
    eq(ns.RunTrackerView().money, 40, "what came meanwhile is not counted, what was counted stays")
    loot(5)
    eq(ns.RunTrackerView().money, 45)
    GetMoney, GetInstanceInfo, W.instance = nil, nil, "none"
end)

test("broken saves: only what cannot be read is dropped, the journal opens", function()
    Fake({ level = 60 })
    local guid = UnitGUID("player")
    GulliDungeonPrepDB = {
        keys = "yes", mainOnly = 1, runHeight = "tall", hidden = 5, wish = { [1] = true, [2] = "x" },
        notes = { n1 = "mine", n2 = {} }, kills = "x", slain = { [639] = 3, [640] = {} }, slainSeen = 7,
        drops = { [639] = { [1] = 2, [3] = "x" }, [640] = 1 }, models = { [1] = "x" }, health = false,
        ctype = 1, names = { [639] = 4 }, wing = "DME", rooms = { enUS = { ["Dire Maul"] = 3 }, deDE = 1 },
        gates = { ["Dire Maul"] = "x" }, reals = { [guid] = 3 }, copies = { map = 1 }, tacAssign = { 5 },
        tacOpen = "x", raidMaps = "x", inDemand = 4, tracker = {}, trackerPoint = { 1, 2 }, runPoint = "x",
        trackerMax = {}, sort = {}, run = { key = "DM" }, runStat = { money = "x" },
    }
    local ns = Load()
    local d = ns.db
    eq(d.wish[1], true); eq(d.wish[2], nil)
    eq(d.notes.n1, "mine"); eq(d.notes.n2, nil)
    eq(d.slain[639], 3, "a good entry stays"); eq(d.slain[640], nil)
    eq(d.drops[639][1], 2); eq(d.drops[639][3], nil); eq(d.drops[640], nil)
    eq(d.run, nil); eq(d.runStat, nil); eq(d.tracker, nil); eq(d.trackerPoint, nil)
    eq(ns.Get("mainOnly"), true, "a setting of another kind is its default again")
    W.instance = "party"
    GetInstanceInfo = function() return "The Deadmines", "party", 1, "", 5, 0, false, 36 end
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    ns.Toggle()
    ns.NoteRunKill(ns.Bosses("DM")[1].npc)
    ns.Reals("STRATU"); ns.Contents(ns.Dungeons(60), "level", 60)
    W.RunTimers()
    -- a sound save is untouched
    Fake({ level = 60, db = { run = { key = "DM", at = 5, killed = { [644] = true }, each = { [644] = true } },
                              trackerPoint = { "CENTER", "CENTER", 1, 2 }, runHeight = 300, keys = false } })
    ns = Load()
    eq(ns.db.run.killed[644], true); eq(ns.db.trackerPoint[3], 1); eq(ns.db.runHeight, 300); eq(ns.db.keys, false)
    GetInstanceInfo, W.instance = nil, "none"
end)

test("a dungeon's reset never ends a raid's run: its kills go only with the lockout", function()
    Fake({ level = 60 })
    local ns = Load()
    W.instance = "raid"
    GetInstanceInfo = function() return "Hyjal Summit", "raid", 0, "", 20, 0, false, 9001 end
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    local first = ns.Bosses("HYJAL")[1]
    assert(ns.NoteRunKill(first.npc), "a raid boss dies")
    W.instance = "none"
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    W.Fire("CHAT_MSG_SYSTEM", "The Deadmines has been reset.")
    assert(ns.RunKilled("HYJAL", first.npc), "the raid boss is still dead")
    -- a dungeon's own run still goes
    W.instance = "party"
    GetInstanceInfo = function() return "The Deadmines", "party", 1, "", 5, 0, false, 36 end
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    local van = ns.Bosses("DM")[1]
    ns.NoteRunKill(van.npc)
    assert(ns.RunKilled("DM", van.npc))
    W.Fire("CHAT_MSG_SYSTEM", "The Deadmines has been reset.")
    assert(not ns.RunKilled("DM", van.npc), "the dungeon's marks go")
    GetInstanceInfo, W.instance = nil, "none"
end)

test("an item is asked for once in a while, and never again once the server refused it", function()
    Fake({ level = 20 })
    local ns = Load()
    local asked = {}
    C_Item.RequestLoadItemDataByID = function(id) asked[id] = (asked[id] or 0) + 1 end
    for _ = 1, 5 do ns.Loot("DM", {}) end
    local id = next(asked)
    assert(id, "the loot asks for its names")
    for item, n in pairs(asked) do eq(n, 1, "item " .. item .. " asked once") end
    W.Fire("GET_ITEM_INFO_RECEIVED", id, false)
    W.now = W.now + ns.ASK_AGAIN + 1
    ns.Loot("DM", {})
    eq(asked[id], 1, "a refused item is left alone")
    local again
    for item, n in pairs(asked) do if item ~= id and n == 2 then again = true end end
    assert(again, "the others are asked for again")
end)

test("a group the game made: a kill is told and a tactic posted on the instance channel", function()
    Fake({ level = 60 })
    local ns = Load()
    LE_PARTY_CATEGORY_INSTANCE = 2
    local grouped, raid = IsInGroup, IsInRaid
    IsInGroup = function() return true end
    IsInRaid = function() return true end
    eq(ns.TacticChannel(), "INSTANCE_CHAT")
    IsInGroup = function(kind) return kind == nil end
    eq(ns.TacticChannel(), "RAID", "an ordinary raid")
    LE_PARTY_CATEGORY_INSTANCE, IsInGroup, IsInRaid = nil, grouped, raid
end)

test("a burst of quest log and bag events draws the journal once", function()
    Fake({ level = 20 })
    local ns = Load()
    W.RunTimers()
    local draws = 0
    ns.Refresh = function() draws = draws + 1 end
    for _ = 1, 20 do W.Fire("QUEST_LOG_UPDATE"); W.Fire("BAG_UPDATE_DELAYED") end
    eq(draws, 0)
    W.RunTimers()
    eq(draws, 1)
end)

test("a profession's quest is for that profession alone, from its rank", function()
    Fake({ level = 60, done = {} })
    local profs, info = GetProfessions, GetProfessionInfo
    local rank, line = 300, 164
    -- the first slot is empty: the game leaves a gap for a profession the character lacks
    GetProfessions = function() return nil, 2 end
    GetProfessionInfo = function() return "Schmiedekunst", 1, rank, 300, 0, 0, line end
    local ns = Load()
    ns.Set("mainOnly", false)
    local function find(id)
        local q = ns.Quests("DMW", 60)
        for _, g in ipairs({ "log", "take", "later", "finished" }) do
            for _, e in ipairs(q[g]) do if e.id == id then return g, e end end
        end
    end
    eq(find(7649), "take", "a blacksmith of 300")
    rank = 299
    local group, e = find(7649)
    eq(group, "later", "a rank short")
    eq(e.why, "WHY_SKILL")
    eq(ns.NeedText(e.need, e.why), "Schmiedekunst 300 or higher")
    for _, l in ipairs(ns.ChainMap("DMW", 60).lanes) do
        for _, s in ipairs(l.steps) do if s.id == 7649 then eq(s.state, "later", "the Chains tab too") end end
    end
    eq(ns.Quest(7649, 60).state, "later", "its own page")
    line = 165
    eq(find(7649), nil, "another profession")
    eq(ns.Quest(7649, 60).why, "WHY_SKILL", "opened from a chain it says what it asks for")
    eq(ns.NeedText(ns.Quest(7649, 60).need, "WHY_SKILL"), "Profession 300 or higher")
    GetProfessions = function() end
    eq(find(7649), nil, "no profession at all")
    W.active[7649] = true
    eq(find(7649), "log", "in the log it always shows")
    W.active[7649] = nil
    W.done[7649] = true
    eq(find(7649), "finished", "and once it is done")
    W.done[7649] = nil
    GetProfessions, GetProfessionInfo = nil, nil
    eq(find(7649), "take", "a client that cannot tell hides nothing")
    GetProfessions, GetProfessionInfo = profs, info
    -- an earlier step of the profession closes the ones after it, and a chain ends for the others
    -- with its last step they can take
    local function chain(id)
        local out = {}
        for i, s in ipairs(ns.Chain(id, id)) do
            eq(s.n, i, "the steps are numbered without a gap")
            out[s.id] = true
        end
        return out
    end
    local function lists(key, id)
        local q = ns.Quests(key, 60)
        for _, g in ipairs({ "log", "take", "later", "finished" }) do
            for _, e in ipairs(q[g]) do if e.id == id then return true end end
        end
        for _, l in ipairs(ns.ChainMap(key, 60).lanes) do
            for _, s in ipairs(l.steps) do if s.id == id then return true end end
        end
    end
    GetProfessions = function() return nil, 2 end
    GetProfessionInfo = function() return "Beruf", 1, rank, 300, 0, 0, line end
    line, rank = 165, 300
    eq(lists("LBRS", 5124), nil, "it follows a blacksmith's quest")
    assert(chain(7495)[7497] or chain(7490)[7493], "a leatherworker sees the last step")
    line = 164
    eq(lists("LBRS", 5124), true, "the blacksmith has it")
    eq(chain(7495)[7497], nil, "not a leatherworker")
    eq(chain(7495)[7496], true, "the steps for everyone stay")
    eq(chain(7490)[7493], nil, "the Horde's chain too")
    eq(chain(7497)[7497], true, "the quest's own page keeps itself")
    GetProfessions, GetProfessionInfo = profs, info
    -- a rank gained draws the journal again
    W.RunTimers()
    local draws = 0
    ns.Refresh = function() draws = draws + 1 end
    W.Fire("SKILL_LINES_CHANGED"); W.Fire("SKILL_LINES_CHANGED")
    W.RunTimers()
    eq(draws, 1)
end)

W.finish()
