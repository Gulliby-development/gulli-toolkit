-- Tests of Gulli-Gathering: skill bands, zones, the loop, the finder, corpses, trainers, the farm map.
local W = dofile("tests/gathering/wow.lua")
local test, eq = W.test, W.eq
local function ok(v, what) eq(v and true or false, true, what) end

-- A point of a loop, as the player's place.
local function stand(ns, route, along)
    W.east, W.north = ns.Routes.PointAt(route, along % route.len)
end
-- The compass angle of the loop at a point (0 north, anticlockwise).
local function face(ns, route, along)
    local _, _, tx, ty = ns.Routes.PointAt(route, along % route.len)
    W.facing = math.atan2(-tx, ty)
end

test("texts in every language", function()
    Fake()
    W.CheckLocales(Load())
end)

test("loading and entering the game cost nothing", function()
    Fake({ herb = 60 })
    local ns = Load()
    local frames = #W.frames
    ok(frames <= 4, "frames at load: " .. frames)
    W.Fire("PLAYER_LOGIN")
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    W.Pass(5)
    ok(not (GulliGatheringWindow and GulliGatheringWindow:IsShown()), "no window")
    eq(#W.toasts, 0, "no notice")
end)

test("the skill bands follow the node's need", function()
    Fake({ herb = { 100, 150, 0 } })
    local ns = Enter()
    -- the steps: orange, yellow, green, grey
    for i, node in ipairs(ns.NODES) do
        if node[2] == "herb" then
            local s = { ns.Steps(node[3]) }
            local band = ns.Band(i)
            if node[3] > 100 then eq(band, "high", node[5])
            elseif 100 < s[2] then eq(band, "always", node[5])
            elseif 100 < s[3] then eq(band, "often", node[5])
            elseif 100 < s[4] then eq(band, "rare", node[5])
            else eq(band, "never", node[5]) end
        else
            eq(ns.Band(i), "none", node[5] .. " without Mining")
        end
    end
end)

test("at the cap nothing gives skill, a bonus opens nodes only", function()
    Fake({ ore = { 75, 75, 0 } })
    local ns = Enter()
    for i, node in ipairs(ns.NODES) do
        if node[2] == "ore" and node[3] <= 75 then eq(ns.Band(i), "never", node[5]) end
    end
    W.skill[186] = { 60, 75, 5 }
    ns.ForgetSkills()
    eq(ns.Skill("ore").rank, 60, "rank")
    eq(ns.Skill("ore").skill, 65, "with the bonus")
    for i, node in ipairs(ns.NODES) do
        if node[5] == "Tin Vein" then eq(ns.Band(i), "always", "the bonus opens Tin") end
    end
end)

test("the zones for the skill: every one gives points, in order", function()
    Fake({ herb = 120, ore = 120, level = 25 })
    local ns = Enter()
    local rows = ns.ZoneRows("skill")
    ok(#rows > 3, "rows: " .. #rows)
    for i, r in ipairs(rows) do
        ok(r.value > 0, r.name)
        ok(ns.Routes.Get(r.map, r.which, r.loop), "a loop of " .. r.name)
        if i > 1 and rows[i - 1].far == r.far then ok(rows[i - 1].rate >= r.rate, "order at " .. i) end
    end
end)

test("the zones for gold need prices, for crafting the plan", function()
    Fake({ herb = 300 })
    local ns = Enter()
    eq(#ns.ZoneRows("gold"), 0, "no price, no row")
    eq(#ns.ZoneRows("craft"), 0, "no plan, no row")
    local prices, item, node = {}, nil, nil
    for i, n in ipairs(ns.NODES) do
        if n[2] == "herb" and n[4] then prices[n[4]] = 100 * i; item, node = item or n[4], node or i end
    end
    Fake({ herb = 300, prices = prices, needs = { [item] = 12 } })
    ns = Enter()
    ok(#ns.ZoneRows("gold") > 5, "zones for gold")
    local craft = ns.ZoneRows("craft")
    ok(#craft > 0, "zones for crafting")
    for _, r in ipairs(craft) do ok(ns.Routes.Count(r.map, node) > 0, r.name .. " has it") end
end)

test("an odd answer of Craft Profit is no plan", function()
    for _, odd in ipairs({ "x", 5, { "a" }, { [765] = "many" }, { x = 1 } }) do
        Fake({ herb = 300, needs = odd })
        local ns = Enter()
        eq(#ns.ZoneRows("craft"), 0, tostring(odd))
    end
    Fake({ herb = 300 })
    GulliCraftProfit = { api = 1, Needs = function() error("boom") end }
    eq(#Enter().ZoneRows("craft"), 0, "it broke")
end)

local function follow(spec)
    spec = spec or {}
    spec.herb, spec.ore, spec.level = spec.herb or 120, spec.ore or 120, spec.level or 25
    Fake(spec)
    local ns = Enter()
    local best = ns.ZoneRows("skill")[1]
    local route = ns.Routes.Get(best.map, best.which, best.loop)
    W.map, W.world = best.map, route.continent
    stand(ns, route, 0)
    face(ns, route, 0)
    ok(ns.StartLoop(best.map, best.which, best.loop), "started")
    return ns, route, best
end

test("a lap: every stop comes once and falls behind", function()
    local ns, route = follow()
    ok(ns.Following(), "follows")
    local _, all = ns.LoopProgress()
    ok(all > 3, "stops")
    eq(#W.pins >= 1, true, "a waypoint")
    local last = 0
    for at = 0, route.len + 150, 8 do
        stand(ns, route, at)
        ns.LoopStep()
        local done = ns.LoopProgress()
        if ns.Loop().laps == 0 then ok(done >= last, "never back"); last = done end
    end
    eq(ns.Loop().laps, 1, "one lap, after " .. last .. " of " .. all)
end)

test("the loop turns with the player, by the button and skips a stop", function()
    local ns, route = follow()
    local dir = GulliGatheringCharDB.loop.dir
    local first = ns.Loop().next
    ns.PassStop()
    ok(ns.Loop().next ~= first, "passed")
    ns.SkipStop(ns.Loop().next)
    ok(next(GulliGatheringCharDB.loop.skip) ~= nil, "skipped for good")
    ns.TurnLoop()
    eq(GulliGatheringCharDB.loop.dir, -dir, "turned")
end)

test("ending the loop takes away only our own waypoint", function()
    local ns = follow()
    ns.StopLoop()
    eq(W.way, nil, "ours is gone")
    eq(GulliGatheringCharDB.loop, nil, "no loop saved")
    ns = follow()
    W.way = { map = 1, x = 0.5, y = 0.5 }
    ns.StopLoop()
    ok(W.way, "the player's stays")
end)

test("one guide leads at a time", function()
    local ns = follow()
    eq(GulliHUD.guide.owner, "Gathering", "owner")
    GulliHUD.guide.stop()
    eq(ns.Following(), false, "another guide ended it")
    local stopped
    GulliHUD.guide = { owner = "Other", stop = function() stopped = true end }
    ns.LeadBest()
    ok(stopped, "the other one was told")
end)

test("a reload goes on with the loop, a broken save does not", function()
    local ns, route, best = follow()
    local cdb = GulliGatheringCharDB
    Fake({ herb = 120, ore = 120, level = 25, cdb = cdb, map = best.map, world = route.continent, east = W.east, north = W.north })
    ns = Enter()
    ok(ns.Following(), "goes on")
    for _, bad in ipairs({ "x", {}, { map = "a", which = 1, loop = {} }, { map = 99999, which = "both", loop = 1 },
        { map = best.map, which = "nothing", loop = 1 }, { map = best.map, which = best.which, loop = 9999 } }) do
        Fake({ herb = 120, cdb = { loop = bad, trainer = 5, farm = "x" }, db = { taken = 1, found = { [1411] = { 5, { 1 } }, x = {} },
            mode = "none", farmSize = "big", farmPoint = { 1 }, farmKey = 4, hideMin = 0 / 0 } })
        ns = Enter()
        eq(ns.Following(), false, "no loop")
        ns.Toggle()
        for _, page in ipairs({ "go", "book", "settings" }) do ns.ShowPage(page) end
    end
end)

test("a gathered node goes for a while, a new place is learned", function()
    local ns, route = follow()
    local p = ns.Routes.Places(route.map)[1]
    W.east, W.north = p.east, p.north
    local object
    for id, node in pairs(ns.NODE_OF) do if node == p.node then object = id end end
    W.loot = { "GameObject-0-1-1-1-" .. object .. "-0000000001" }
    W.Fire("LOOT_READY")
    ok(ns.JustTaken(p, time()), "taken")
    eq(#W.toasts, 0, "quiet")
    W.now = W.now + 3600
    eq(ns.JustTaken(p, time()), false, "grown back")
    -- far from every known place of it
    local before = #ns.Routes.Places(route.map)
    W.loot = { "GameObject-0-1-1-1-" .. object .. "-0000000002" }
    local free
    for dx = -3000, 3000, 150 do
        for dy = -3000, 3000, 150 do
            local x, y = ns.Routes.ToMap(W.map, p.east + dx, p.north + dy)
            local _, off = ns.NearestPlace(W.map, p.node, p.east + dx, p.north + dy)
            if not free and x and x > 0.05 and x < 0.95 and y > 0.05 and y < 0.95 and off and off > 100 then free = { p.east + dx, p.north + dy } end
        end
    end
    ok(free, "a free spot")
    W.east, W.north = free[1], free[2]
    W.Fire("LOOT_READY")
    eq(#ns.Routes.Places(route.map), before + 1, "learned")
end)

test("a death that switched the finder off is told once", function()
    Fake({ herb = 60, tracking = "herb" })
    local ns = Enter()
    W.dead = true
    W.Fire("PLAYER_DEAD")
    W.tracking = nil
    W.Fire("MINIMAP_UPDATE_TRACKING")
    W.Pass(3)
    eq(#W.toasts, 0, "not while dead")
    W.dead = false
    W.Fire("PLAYER_UNGHOST")
    W.Pass(3)
    eq(#W.toasts, 1, "one notice")
    W.toasts[1].buttons[1].onClick()
    eq(W.tracking, "herb", "on again")
    W.Fire("PLAYER_UNGHOST")
    W.Pass(3)
    eq(#W.toasts, 1, "once")
end)

test("the finders are swapped only on the move, off at first", function()
    Fake({ herb = 60, ore = 60, tracking = "herb", moving = true, map = 1411, east = 0, north = 0 })
    local ns = Enter()
    W.Pass(30)
    eq(#W.swaps, 0, "off at first")
    ns.SetPref("swap", true)
    W.Pass(12)
    ok(#W.swaps >= 2, "swapped: " .. #W.swaps)
    ok(W.swaps[1] ~= W.swaps[2], "in turn")
    for _, stop in ipairs({ "combat", "dead", "resting", "instance", "taxi" }) do
        local n = #W.swaps
        W[stop] = true
        W.Pass(12)
        eq(#W.swaps, n, "never: " .. stop)
        W[stop] = false
    end
    W.moving = false
    W.Pass(6)
    local n = #W.swaps
    W.Pass(20)
    eq(#W.swaps, n, "standing still")
    W.moving = true
    ns.Pause(true)
    W.Pass(20)
    eq(#W.swaps, n, "paused")
end)

test("a tracking of another kind is never taken off", function()
    Fake({ herb = 60, ore = 60, moving = true })
    local ns = Load()
    W.finders[#W.finders + 1] = { name = "Track Beasts", type = "spell", spellID = 1494, texture = 9, kind = "beast" }
    W.tracking = "beast"
    W.Fire("PLAYER_LOGIN"); W.Fire("PLAYER_ENTERING_WORLD", true, false)
    ns.SetPref("swap", true)
    W.Pass(20)
    eq(#W.swaps, 0, "left alone")
end)

test("a corpse left unskinned is told once", function()
    local beast = { guid = "Creature-0-1-1-1-1-01", name = "Boar", level = 12, dead = true, skin = true, hostile = true }
    Fake({ skin = 75, units = { target = beast }, map = 1411, east = 0, north = 0 })
    local ns = Enter()
    W.toasts = {}
    W.Fire("LOOT_CLOSED")
    W.Pass(1)
    W.east = 40
    W.Pass(3)
    eq(#W.toasts, 1, "one notice")
    W.Pass(5)
    eq(#W.toasts, 1, "once")
    -- skinned: nothing to say
    beast.guid, W.east = "Creature-0-1-1-1-1-02", 0
    W.Fire("LOOT_CLOSED"); W.Pass(1)
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 8613)
    W.east = 40; W.Pass(3)
    eq(#W.toasts, 1, "skinned")
    -- too hard
    beast.guid, beast.level, W.east = "Creature-0-1-1-1-1-03", 40, 0
    W.Fire("LOOT_CLOSED"); W.Pass(1); W.east = 40; W.Pass(3)
    eq(#W.toasts, 1, "too hard for the skill")
end)

test("hidden names and GUIDs raise nothing", function()
    local secret = setmetatable({}, { __eq = error, __lt = error, __concat = error })
    Fake({ skin = 75, herb = 75, units = { target = { guid = secret, name = secret, level = secret, dead = true, skin = true } },
        map = 1411, east = 0, north = 0 })
    issecretvalue = function(v) return v == nil and false or rawequal(v, secret) end
    local ns = Enter()
    W.loot = { secret }
    W.Fire("LOOT_READY"); W.Fire("LOOT_CLOSED")
    W.Pass(3)
    ns.UnitTip("target")
    ns.NodeTip(secret, secret)
    issecretvalue = nil
end)

test("the trainer: once near the cap, once at it, only at the level", function()
    Fake({ ore = { 49, 75 }, level = 9 })
    local ns = Enter()
    W.toasts = {}
    local function rank(n, level)
        W.skill[186][1] = n
        W.level = level or W.level
        W.Fire("SKILL_LINES_CHANGED")
        W.Pass(3)
    end
    rank(60)
    eq(#W.toasts, 0, "too low a level")
    rank(61, 10)
    eq(#W.toasts, 1, "the next rank is open")
    rank(62)
    eq(#W.toasts, 1, "once")
    rank(75)
    eq(#W.toasts, 2, "the skill stands")
    W.toasts[2].buttons[1].onClick()
    eq(#W.pins, 1, "a pin on the trainer")
end)

test("the farm map: the minimap comes back exactly", function()
    Fake({ herb = 60 })
    local ns = Enter()
    Minimap:SetAlpha(0.9); Minimap:SetZoom(3)
    local x = select(4, Minimap:GetPoint())
    ns.ToggleFarm()
    ok(ns.FarmOpen(), "open")
    ok(Minimap:GetWidth() > 140, "bigger")
    eq((Minimap:GetPoint()), "CENTER", "in the middle")
    ns.SetPref("farmSize", 80); ns.SetPref("farmShape", "square")
    ns.ToggleFarm()
    eq(ns.FarmOpen(), false, "closed")
    eq(Minimap:GetWidth(), 140, "width"); eq(Minimap:GetHeight(), 140, "height")
    eq(Minimap:GetAlpha(), 0.9, "alpha"); eq(Minimap:GetZoom(), 3, "zoom")
    eq((Minimap:GetPoint()), "TOPRIGHT", "place"); eq(select(4, Minimap:GetPoint()), x, "offset")
end)

test("the farm map in a fight closes and comes back, or fades", function()
    Fake({ herb = 60 })
    local ns = Enter()
    ns.ToggleFarm()
    W.Fire("PLAYER_REGEN_DISABLED"); W.combat = true
    eq(ns.FarmOpen(), false, "closed for the fight")
    ns.ToggleFarm(); ns.ToggleFarm()
    eq(#(W.blocked or {}), 0, "nothing refused")
    W.combat = false; W.Fire("PLAYER_REGEN_ENABLED")
    ok(ns.FarmOpen(), "back")
    ns.SetPref("farmCombat", "fade")
    local a = Minimap:GetAlpha()
    W.Fire("PLAYER_REGEN_DISABLED"); W.combat = true
    ok(ns.FarmOpen() and Minimap:GetAlpha() < a, "fades")
    W.combat = false; W.Fire("PLAYER_REGEN_ENABLED")
    eq(Minimap:GetAlpha(), a, "as before")
    ns.Pause(true)
    eq(ns.FarmOpen(), false, "a pause closes it")
    eq(Minimap:GetWidth(), 140, "as the game had it")
end)

test("the farm map opens with the mount when asked", function()
    Fake({ herb = 60 })
    local ns = Enter()
    W.mounted = true; W.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    eq(ns.FarmOpen(), false, "off at first")
    W.mounted = false; W.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    ns.SetPref("farmMount", true)
    W.mounted = true; W.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    ok(ns.FarmOpen(), "opens")
    W.mounted = false; W.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    eq(ns.FarmOpen(), false, "closes")
end)

test("the key of the farm map goes with a pause", function()
    Fake({ herb = 60 })
    local ns = Enter()
    ns.SetFarmKey("CTRL-M")
    ok(next(W.bindings), "bound")
    ns.Pause(true)
    eq(next(W.bindings), nil, "free")
    ns.Pause(false)
    ok(next(W.bindings), "bound again")
end)

test("a paused module does nothing", function()
    local ns = follow()
    ns.Pause(true)
    local pins, toasts = #W.pins, #W.toasts
    for _, e in ipairs({ "LOOT_READY", "LOOT_CLOSED", "PLAYER_DEAD", "PLAYER_UNGHOST", "SKILL_LINES_CHANGED", "ZONE_CHANGED_NEW_AREA" }) do W.Fire(e) end
    W.Pass(10)
    eq(#W.pins, pins, "no waypoint"); eq(#W.toasts, toasts, "no notice")
    eq(ns.NodeTip("GameObject-0-1-1-1-1617-01", "Silverleaf"), nil, "no line")
end)

test("the tooltip of a node: what it asks for and gives", function()
    Fake({ herb = 60, prices = { [765] = 250 } })
    local ns = Enter()
    local lines = ns.NodeTip("GameObject-0-1-1-1-1617-01", "Silverleaf")
    ok(lines and #lines > 0, "lines")
    for _, l in ipairs(lines) do ok(ns.Skin.TIP_GROUPS and l.group, "a group") end
    Fake({ ore = 60 })
    ns = Enter()
    ns.NodeTip("GameObject-0-1-1-1-1617-01", "Silverleaf") -- no Herbalism: no error
end)

test("the window: every page with and without a profession", function()
    for _, spec in ipairs({ {}, { herb = 1 }, { herb = 300, ore = 300, skin = 300 }, { skin = 50 } }) do
        Fake(spec)
        local ns = Enter()
        ns.Toggle()
        ok(ns.Window():IsShown(), "shown")
        for _, page in ipairs({ "go", "book", "settings" }) do ns.ShowPage(page) end
        for _, mode in ipairs(ns.MODES) do ns.SetPref("mode", mode); ns.ShowPage("go") end
        for i in ipairs(ns.NODES) do ns.BookNode(i) end
        ns.Toggle()
        eq(ns.Window():IsShown(), false, "closed")
    end
end)

test("the window leads", function()
    Fake({ herb = 120, ore = 120, level = 25 })
    local ns = Enter()
    ns.Toggle()
    ns.Lead()
    ok(ns.Following(), "leads")
    ns.Lead()
end)

test("the hub gets a line, the settings and the panel", function()
    Fake({ herb = 60, hub = true })
    local ns = Enter()
    local t = W.registered
    eq(t.key, "Gathering", "key")
    ok(t.window and t.pause and t.reset and t.export and t.move, "the contract")
    ok(type(t.summary()) == "string", "a line")
    ok(#t.options <= 6, "options")
    for _, o in ipairs(t.options) do local v = o.get(); o.set(not v); eq(o.get(), not v, o.label); o.set(v) end
    local e = t.export()[1]
    eq(e.db, "GulliGatheringDB", "saved")
    for k in pairs(e.keys) do ok(k ~= "taken" and k ~= "found", "no data") end
    t.move(true); t.move(false)
    ns.SetPref("high", true)
    t.reset()
    eq(ns.db.high, false, "defaults")
end)

test("the slash command", function()
    Fake({ herb = 120, level = 25 })
    local ns = Enter()
    for _, w in ipairs({ "lead", "stop", "farm", "farm", "help", "" }) do ns.Slash(w) end
    ok(ns.Window():IsShown(), "the window")
end)

-- Found in review -------------------------------------------------------------

test("a row of the loop's materials has a tooltip, also with places gathered", function()
    local ns, route = follow()
    local p = ns.Routes.Places(route.map)[1]
    ns.db.taken[route.map] = { [ns.PlaceKey(p)] = { time(), 2 } }
    ok(ns.TakenAt(p), "gathered")
    eq(ns.TakenAt({ node = p.node, map = route.map }), nil, "no place, no time")
    ns.PlaceTip({ node = p.node, map = route.map }, nil, false)
end)

test("a node that does not show counts for nothing, and no loop leads to nothing", function()
    Fake({ herb = 300 })
    local ns, prices, grey = Load(), {}, nil
    for _, n in ipairs(ns.NODES) do if n[4] then prices[n[4]] = 100 end end
    Fake({ herb = 300, prices = prices })
    ns = Enter()
    for i, n in ipairs(ns.NODES) do if n[2] == "herb" and ns.Band(i) == "never" then grey = i; break end end
    ok(grey and ns.Worth(grey, "gold") > 0, "grey ones sell")
    local map = ns.ZoneRows("gold")[1].map
    ns.SetPref("grey", false)
    eq(ns.Worth(grey, "gold"), 0, "hidden ones do not count")
    local off = {}
    for i in ipairs(ns.NODES) do off[i] = true end
    eq(ns.StartLoop(map, "herb", 1, off), false, "nothing to stop at")
    eq(ns.Following(), false, "no loop")
end)

test("the world map's button ends only the loop of its own zone", function()
    local ns, route = follow()
    local other
    for _, r in ipairs(ns.ZoneRows("skill")) do if r.map ~= route.map then other = r.map; break end end
    ok(other, "another zone")
    local _, here = ns.ShownLoop(route.map)
    ok(here, "the loop's own zone")
    local _, there = ns.ShownLoop(other)
    ok(not there, "not the other one's")
end)

test("a fight frees the mouse of the farm map, also with Alt held", function()
    Fake({ herb = 60 })
    local ns = Enter()
    ns.SetPref("farmCombat", "stay")
    local mouse
    Minimap.EnableMouse = function(_, on) mouse = on end
    ns.ToggleFarm()
    eq(mouse, false, "clicks go through")
    IsAltKeyDown = function() return true end
    W.Fire("MODIFIER_STATE_CHANGED", "LALT", 1)
    eq(mouse, true, "Alt takes them")
    W.Fire("PLAYER_REGEN_DISABLED"); W.combat = true
    eq(mouse, false, "free before the fight")
    IsAltKeyDown = function() return false end
    W.combat = false; W.Fire("PLAYER_REGEN_ENABLED")
    eq(mouse, false, "and after it")
end)

test("the farm map after a pause knows the fight and the mount of now", function()
    Fake({ herb = 60 })
    local ns = Enter()
    W.Fire("PLAYER_REGEN_DISABLED"); W.combat = true
    ns.Pause(true)
    W.combat = false; W.Fire("PLAYER_REGEN_ENABLED")
    ns.Pause(false)
    ns.ToggleFarm()
    ok(ns.FarmOpen(), "no fight any more")
end)

test("a farm map the mount opened is not left open by a reload", function()
    Fake({ herb = 60 })
    local ns = Enter()
    ns.SetPref("farmMount", true)
    W.mounted = true; W.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    ok(ns.FarmOpen(), "open")
    local db, cdb = GulliGatheringDB, GulliGatheringCharDB
    Fake({ herb = 60, db = db, cdb = cdb })
    W.mounted = true
    ns = Enter()
    ok(ns.FarmOpen(), "still mounted: open")
    W.mounted = false; W.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    eq(ns.FarmOpen(), false, "goes with the mount")
    cdb.farm = "mount"
    Fake({ herb = 60, db = db, cdb = cdb })
    ns = Enter()
    eq(ns.FarmOpen(), false, "on foot: closed")
    eq(GulliGatheringCharDB.farm, nil, "and forgotten")
end)

test("paused before the reload: loads quietly and starts later", function()
    Fake({ herb = 60, hub = true, hubPaused = true })
    local ns = Enter()
    ok(ns.paused, "paused")
    ns.ToggleFarm()
    eq(ns.FarmOpen(), false, "does nothing")
    W.registered.pause(false)
    ns.ToggleFarm()
    ok(ns.FarmOpen(), "works")
end)

test("in a dungeon the key opens the waiting farm map, and closes it", function()
    Fake({ herb = 60 })
    local ns = Enter()
    ns.ToggleFarm()
    W.instance = true
    W.Fire("PLAYER_ENTERING_WORLD", false, false)
    W.Pass(2)
    eq(ns.FarmOpen(), false, "closed inside")
    ns.ToggleFarm()
    ok(ns.FarmOpen(), "the key opens it")
    ns.ToggleFarm()
    eq(ns.FarmOpen(), false, "and closes it")
end)

test("the farm map has a cross while it is open", function()
    Fake({ herb = 60 })
    local ns = Enter()
    ns.ToggleFarm()
    local cross
    for _, f in ipairs(W.frames) do if rawget(f, "_name") == "GulliGatheringFarmClose" then cross = f end end
    ok(cross and cross:IsShown(), "there")
    cross.x:GetScript("OnClick")(cross.x)
    eq(ns.FarmOpen(), false, "closes the map")
    eq(cross:IsShown(), false, "and goes")
end)

test("the skill mode says when there is nothing left to learn", function()
    Fake({ herb = 300 })
    local ns = Enter()
    eq((ns.EmptyText("skill")), ns.L.EMPTY_TOP, "complete")
    Fake({ herb = 300, ore = 40 })
    ns = Enter()
    ok(ns.EmptyText("skill") ~= ns.L.EMPTY_TOP, "Mining is not")
end)

test("a refused swap is said once", function()
    Fake({ herb = 60, ore = 60, tracking = "herb", moving = true, map = 1411, east = 0, north = 0 })
    local ns = Enter()
    ns.SetPref("swap", true)
    ns.SwapRefused()
    eq(#W.toasts, 0, "nothing of ours was refused")
    local set = C_Minimap.SetTracking
    C_Minimap.SetTracking = function() ns.SwapRefused() end
    W.Pass(20)
    eq(#W.toasts, 1, "told")
    eq(W.toasts[1].text, ns.L.SWAP_KEYS_D, "with the player's keys")
    C_Minimap.SetTracking = set
end)

test("the learned places of a zone have a limit", function()
    local many = {}
    for i = 1, 900 do many[i] = { 1, 0.1 + i / 2000, 0.2 } end
    Fake({ herb = 60, db = { found = { [1411] = many } } })
    local ns = Enter()
    ok(#ns.db.found[1411] <= 500, "cut")
end)

test("a unit without a name is nothing to skin", function()
    Fake({ skin = 60 })
    local ns = Enter()
    eq(ns.Skinnable(nil), nil, "no unit")
end)

W.finish()
