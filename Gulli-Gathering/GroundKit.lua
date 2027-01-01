-- Drawing on the ground: what the files after this one ask of the rest of the module. They are taken from
-- NodeRadar 3.25.1, Copyright (C) 2026 ThPi (GNU GPL v3 or later, the licence of this repository), and speak to the
-- tables of that addon; here those questions get our answers: the loop followed (Loop.lua), the known places near
-- the player (Routes.lua), our settings and saves. Nothing here builds a frame before something is to be drawn.
local _, ns = ...
local G, R = ns.Game, ns.Routes
local sqrt = math.sqrt

local K = { Farm = {} }
ns.Kit = K

K.IsSecret = G.Secret
K.SEE = 190          -- yards: as far as the game shows a node at the minimap
K.PATH_RANGE = 190   -- yards: as far as a way on the ground goes
K.RINGS_MAX = 24     -- places at once, the nearest first

-- The blue of the place the player is led to: its ring on the ground and at the minimap, and the way to it.
K.AIM = { 0.45, 0.85, 1 }
-- The green of the way back to the loop.
K.BACK = { 0.3, 1, 0.35 }

-- The key of the floor signals tested on this version of the game: a new client tests them again.
function K.Version()
    if not K.version then K.version = tostring((select(4, GetBuildInfo()))) .. "." .. tostring((select(2, GetBuildInfo()))) end
    return K.version
end

-- An error while drawing: told once to the game's error handler (so /gulli errors has it), then quiet.
local told = {}
function K.Error(err)
    err = tostring(err)
    if told[err] then return end
    told[err] = true
    local handler = geterrorhandler and geterrorhandler()
    if handler then handler(err) end
end

local function set(key) return ns.db ~= nil and ns.db[key] == true end
function K.LoopOn() return set("groundLoop") end
function K.RingsOn() return set("groundRings") end
-- (it leads only to what the scanner saw)
function K.PathOn() return set("groundPath") and set("live") end
function K.PriceOn() return set("groundPrice") end

-- What the character remembers: the game's floor signals tested, the height at the last logout, the player's own
-- marker on the world map while ours stands in its place.
function K.Saved()
    if not ns.cdb then return nil end
    if type(ns.cdb.ground) ~= "table" then ns.cdb.ground = {} end
    return ns.cdb.ground
end

-- Is it a moment to draw at all: the module runs, the character gathers, it stands in the open world of a continent
-- and flies on nobody's back.
function K.IsScanning()
    if ns.paused or not ns.db then return false end
    if UnitOnTaxi and UnitOnTaxi("player") then return false end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return false end -- (the game leads to the body)
    local inside = IsInInstance and IsInInstance()
    return not (inside and true or false)
end

-- The loop followed, or nil. The answer is one table, filled anew on each call.
local active, route = {}, {}
function K.Farm:Active()
    local run, l = ns.Loop and ns.Loop(), ns.cdb and ns.cdb.loop
    if not (run and l and run.route) then return nil end
    local r = run.route
    route.path, route.along, route.loop, route.zone, route.which, route.continent = r.path, r.along, r.len, r.map, r.which, r.continent
    route.number = r.loop
    active.route, active.along, active.direction, active.off = route, run.along, l.dir, run.off
    active.zone, active.which, active.loop = r.map, r.which, r.loop
    return active
end

-- The places round the player: K.near[1..K.nearCount], the nearest first (what the character cannot gather last), each { east, north, key, name, node }.
-- Read again every NEAR_FRESH seconds, or when the places or the settings changed (K.NearStale).
-- K.nearGrows is the nearest one where something stands right now, also past the RINGS_MAX nearest.
K.near, K.nearCount, K.nearGrows = {}, 0, nil
local NEAR_FRESH = 1
local readAt, readMap
function K.NearStale() readAt = nil end

-- what the character only looks at comes after everything it gathers
local function sooner(a, b)
    if a.extra ~= b.extra then return b.extra end
    return a.d < b.d
end
function K.ReadNear(now)
    local map, east, north = ns.Here()
    if readAt and map == readMap and now - readAt < NEAR_FRESH and now >= readAt then return end
    readAt, readMap = now, map
    local list, n = K.near, 0
    K.nearGrows = nil
    if map and east and north then
        local places, t = R.Places(map), time()
        for i = 1, #places do
            local p = places[i]
            local dx, dy = p.east - east, p.north - north
            local d = dx * dx + dy * dy
            if d <= K.SEE * K.SEE and ns.Shows(p.node) and not ns.LeftOut(p.node, map)
                and (ns.Grows(p) or not ns.JustTaken(p, t) and not ns.Bare(p)) then
                n = n + 1
                local e = list[n]
                if not e then e = {} list[n] = e end
                e.east, e.north, e.node, e.d, e.place = p.east, p.north, p.node, sqrt(d), p
                e.key, e.extra = ns.PlaceKey(p), ns.Extra(ns.NODES[p.node][2])
            end
        end
    end
    for i = #list, n + 1, -1 do list[i] = nil end
    table.sort(list, sooner)
    for i = 1, n do
        if ns.Grows(list[i].place) then K.nearGrows = list[i] break end
    end
    for i = #list, K.RINGS_MAX + 1, -1 do list[i] = nil end
    K.nearCount = #list
end

-- The one way on the ground: east, north, a key of the target and the colour, or nil.
-- Blue (K.PathOn) leads only to a place where the scanner sees something stand right now: on a loop the one it is
-- left for, without one the nearest. Green (K.LoopOn) leads back to the loop followed, once the player strayed
-- OFF_LOOP yards off and until they are BACK_ON near it again (one limit for both made the line blink for a player
-- who rides along it). It ends at a point of the loop, which stays until another is nearer by a good stretch.
-- Without a loop it also chooses the place led to (K.IsAim), the nearest known one where nothing is seen to stand,
-- and that place stays too until another is nearer by that much.
local OFF_LOOP, BACK_ON, STAY = 40, 20, 25
local chosen, strayed
local back = {}
local function wayBack(run)
    if not (run.east and run.along) then return nil end
    local off = run.off or 0
    if back.route ~= run.route or sqrt((back.east - run.east) ^ 2 + (back.north - run.north) ^ 2) > off + STAY then
        back.route = run.route
        back.east, back.north = R.PointAt(run.route, run.along)
        back.key = "back:" .. math.floor(run.along)
    end
    return back.east, back.north, back.key, K.BACK
end
function K.WayTo()
    local run = ns.Loop and ns.Loop()
    if run then
        chosen = nil
        local live = run.live and run.live.place
        if live and K.PathOn() and ns.Grows(live) then
            strayed = run -- (led to from anywhere, and then back)
            return live.east, live.north, "stop:" .. ns.PlaceKey(live), K.AIM
        end
        strayed = (run.off or 0) > (strayed == run and BACK_ON or OFF_LOOP) and run or nil
        if not strayed then back.route = nil end
        if not (strayed and K.LoopOn()) then return nil end
        return wayBack(run)
    end
    strayed = nil
    local grows = K.nearGrows
    local best = grows or K.near[1]
    if K.nearCount == 0 or not best then chosen = nil return nil end
    for i = 1, K.nearCount do
        local e = K.near[i]
        if e.key == chosen and e.extra == best.extra and e.d <= best.d + STAY and (not grows or ns.Grows(e.place)) then best = e break end
    end
    chosen = best.key
    if not (K.PathOn() and ns.Grows(best.place)) then return nil end
    return best.east, best.north, best.key, K.AIM
end

-- Is it the place the player is led to: the loop's next stop, without a loop the one K.WayTo chose.
function K.IsAim(e)
    local run = ns.Loop and ns.Loop()
    if run then return run.next ~= nil and run.next.place == e.place end
    return e.key == chosen
end

-- The colour of a place's ring and light: blue for the one the player is led to, else what it gives the skill.
function K.ColorOf(e)
    if K.IsAim(e) then return K.AIM end
    return ns.BandColor and ns.BandColor(ns.Band(e.node))
end

-- What a node there brings on average with all its loot, short, or nil without prices.
function K.PriceText(e)
    local each = ns.NodeGold(e.node)
    if each <= 0 then return nil end
    return ns.Skin.MoneyText(each, true)
end

-- What an older version or a broken file left (ns.Mend).
function ns.GroundMend()
    local saved = K.Saved()
    local s = saved.navSense
    if s ~= nil then
        local ok = type(s) == "table" and type(s.ok) == "table" and type(s.miss) == "table" and type(s.off) == "table"
        for _, name in ipairs(ok and { "ok", "miss" } or {}) do
            for kind, n in pairs(s[name]) do if type(n) ~= "number" or n ~= n then s[name][kind] = nil end end
        end
        if ok and s.lies ~= nil and type(s.lies) ~= "table" then s.lies = nil end
        if not ok then saved.navSense = nil end
    end
    local f = saved.feet
    if f ~= nil then
        local ok = type(f) == "table"
        for i = 1, 4 do ok = ok and type(f[i]) == "number" and f[i] == f[i] end
        if not ok then saved.feet = nil end
    end
    local k = saved.kept
    if k ~= nil then
        local ok = type(k) == "table" and (k.own == nil or type(k.own) == "table")
        for _, spot in ipairs(ok and { k, k.own } or {}) do
            for _, v in ipairs({ "m", "x", "y" }) do
                if type(spot[v]) ~= "number" then spot.m, spot.x, spot.y = nil, nil, nil end
            end
        end
        if ok and type(k.quest) ~= "number" then k.quest = nil end
        if ok and (type(k.pinKind) ~= "number" or type(k.pinId) ~= "number") then k.pinKind, k.pinId = nil, nil end
        if not ok then saved.kept = nil end
    end
end

-- The corners of a zone's map in yards: top, left, bottom, right.
function K.ZoneFrame(map)
    local z = R.Zone(map)
    if z then return z[2], z[3], z[4], z[5] end
end

