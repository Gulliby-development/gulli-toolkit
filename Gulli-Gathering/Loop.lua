-- Following a loop: the stops, which one is next, what was gathered, the game's waypoint on the
-- next stop. Where the player is on the loop and which way they walk it follows NodeRadar's
-- Farm.lua by ThPi (GNU GPL v3 or later, the licence of this repository).
local _, ns = ...
local L, G, R = ns.L, ns.Game, ns.Routes
local floor = math.floor

local OFF_ROUTE = 60   -- yards beside the loop that still count as on it
local TURN_AFTER = 25  -- yards the other way until the direction turns
local REACH = 80       -- how far from the loop a place may lie to count to it
local SPOT = 75        -- places this near each other are one stop: from there all of them show on the minimap
local BEHIND = 25      -- a stop this far behind is still the next one
local NEAR = 45        -- this near a stop counts as having looked at it
local JUMP = 300       -- yards along the loop between two looks: the player cut across, nothing was passed
local THERE, LEFT = 8, 15 -- this near a place it was looked at, and this far again the stop is done
local BESIDE = 40      -- a stop this near is taken before the next one, wherever on the loop it comes
local GAIN = 30        -- when the next one is at least this much farther
local LET_GO = 90      -- such a stop this far behind again is left for later
local AIM, AIM_STAY = 100, 15 -- this near a stop its nearest place counts, and it stays until another is this much nearer
-- what the scanner sees growing: led to from this near, while it lies this near the loop, let go this far away, and left
-- for another only when that is so much nearer
local LIVE_NEAR, LIVE_OFF, LIVE_GO, LIVE_GAIN = 100, 60, 130, 40
local TICK = 0.2
ns.LOOP_REACH = REACH

local run -- while a loop is followed: { route, stops, along, off, walked, seen = { [stop] = true }, laps, next }

function ns.Following() return run ~= nil and ns.cdb ~= nil and ns.cdb.loop ~= nil end
function ns.Loop() return run end

-- One guide leads at a time, whatever module it is of: GulliHUD.guide = { owner, stop }.
local function claim()
    GulliHUD = GulliHUD or {}
    local g = GulliHUD.guide
    if type(g) == "table" and g.owner ~= "Gathering" and type(g.stop) == "function" then pcall(g.stop) end
    GulliHUD.guide = { owner = "Gathering", stop = function() ns.StopLoop() end }
end

-- The loop of l = { map, which, loop, off }: without the ways that only lead to the nodes left out (off). Cutting it
-- takes a while and a skill point asks again, so the last one is kept until other nodes count.
local cut, cutBy
function ns.LoopRoute(l)
    local route = R.Get(l.map, l.which, l.loop)
    if not (route and l.off and next(l.off)) then return route end
    local counts = {}
    for node in pairs(route.nodes) do if ns.Counts(node) and not l.off[node] then counts[#counts + 1] = node end end
    table.sort(counts)
    local key = l.map .. l.which .. l.loop .. ":" .. #R.Places(l.map) .. ":" .. table.concat(counts, ",")
    if cutBy ~= key then
        cut, cutBy = R.Trim(route, REACH, function(p) return ns.Counts(p.node) and not l.off[p.node] end), key
    end
    return cut
end
-- Did the player leave this node out of the loop followed on this map: then none of its places shows there.
function ns.LeftOut(node, map)
    local l = ns.Following() and ns.cdb.loop
    return l and l.map == map and l.off[node] == true or false
end

-- The places along a loop. Finding where each lies on it takes a while, so it is done once a loop and kept.
local kept, keptBy, keptPath = nil, nil, nil
function ns.AllStops(route)
    local key = route.map .. route.which .. route.loop .. ":" .. #R.Places(route.map)
    -- (R.Get makes the path anew each time, so a trimmed one is told by its length)
    if keptBy ~= key or keptPath ~= route.len then kept, keptBy, keptPath = R.Stops(route, REACH), key, route.len end
    return kept
end

-- The stops of a loop, as the settings and the ticks of its materials let them, in the loop's order:
-- { east, north, along, place (the one worth most, for its icon and the pin; of the next stop the one led to), main (the
-- one worth most), places = { ... } }. A zone has hundreds of places a node may stand at, so the
-- ones near each other are one stop.
function ns.LoopStops(route, l)
    local out, mode = {}, ns.Mode()
    for _, s in ipairs(ns.AllStops(route)) do
        local p = s.place
        if ns.Counts(p.node) and not (l.off and l.off[p.node]) and not (l.skip and l.skip[ns.PlaceKey(p)]) then
            local near, found = SPOT * SPOT, nil
            for _, o in ipairs(out) do
                local d = (o.east - p.east) ^ 2 + (o.north - p.north) ^ 2
                if d < near then near, found = d, o end
            end
            if not found then
                found = { east = p.east, north = p.north, along = s.along, places = {} }
                out[#out + 1] = found
            end
            found.places[#found.places + 1] = p
        end
    end
    for _, o in ipairs(out) do
        local count, best = {}, -1
        for _, p in ipairs(o.places) do count[p.node] = (count[p.node] or 0) + 1 end
        for _, p in ipairs(o.places) do
            local worth = ns.Worth(p.node, mode) * 1000 + count[p.node]
            if worth > best then best, o.place, o.main = worth, p, p end
        end
    end
    return out
end

-- Pins -------------------------------------------------------------------------------------------------

local pinned
local function unpin()
    local p = pinned
    pinned = nil
    if p then G.ClearWaypoint(p[1], p[2], p[3]) end
end
function ns.Pinned() return pinned end

ns.DropPin = unpin

-- Is a waypoint of the map one of the loop's stops (ours, left from before a reload).
function ns.IsStopPin(map, x, y)
    for _, s in ipairs(run and run.stops or {}) do
        for _, p in ipairs(s.places) do
            if p.map == map and math.abs(p.x - x) < 0.002 and math.abs(p.y - y) < 0.002 then return true end
        end
    end
    return false
end

function ns.LoopPin()
    local stop = run and run.next
    -- drawn on the ground, the loop needs the game's marker for the camera
    if ns.GroundHolds and ns.GroundHolds() then return end
    if not (stop and ns.db.waypoint) then return unpin() end
    local p = stop.place
    if pinned and pinned[1] == p.map and pinned[2] == p.x and pinned[3] == p.y then return end
    if not (C_Map and C_Map.SetUserWaypoint and UiMapPoint) then return end
    if UnitIsDeadOrGhost("player") then return end -- the game leads to the body; back on our feet it is set
    if ns.NoteWaypoint then ns.NoteWaypoint() end -- what the player had comes back when the loop ends
    pinned = { p.map, p.x, p.y } -- (before the game tells of it)
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(p.map, p.x, p.y))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
end

-- The world map on a zone, out of a fight only. An addon's own OpenWorldMap would taint its pins.
function ns.OpenMap(id)
    if not id or G.InCombat() then return false end
    if C_Map and C_Map.OpenWorldMap then
        C_Map.OpenWorldMap(id)
    elseif OpenWorldMap then
        OpenWorldMap(id)
    else
        return false
    end
    return true
end

-- The next stop ------------------------------------------------------------------------------------------

-- How far a stop is ahead of the player along the loop, in the direction walked: from -BEHIND up.
local function ahead(stop)
    local d = (stop.along - run.along) * ns.cdb.loop.dir
    return (d + BEHIND) % run.route.len - BEHIND
end

-- Nothing to go to at a place: gathered a moment ago, or the scanner saw it empty.
local function empty(p, now) return ns.JustTaken(p, now) or ns.Bare(p) end

-- Is a stop still ahead on this lap: not passed, and something may stand there.
local function open(stop, now)
    if run.seen[stop] then return false end
    for _, p in ipairs(stop.places) do if not empty(p, now) then return true end end
    return false
end

-- The nearest place of a stop where something may stand, and how far it is.
local function nearestOf(stop, now)
    local best, found = math.huge, nil
    for _, p in ipairs(stop.places) do
        if not empty(p, now) then
            local d = (p.east - run.east) ^ 2 + (p.north - run.north) ^ 2
            if d < best then best, found = d, p end
        end
    end
    return math.sqrt(best), found
end

-- A stop right beside the player that comes later on the loop (it runs back past here, or the player cut across): it
-- is next until it is done or left behind, else they would be led away from it and back to it later.
local function beside(now)
    local b = run.beside
    if b and (not open(b, now) or nearestOf(b, now) > LET_GO) then b = nil end
    local best, found = BESIDE, nil
    for _, s in ipairs(run.stops) do
        -- (a stop's places lie within SPOT yards of its first one)
        if s ~= b and (s.east - run.east) ^ 2 + (s.north - run.north) ^ 2 < (BESIDE + SPOT) ^ 2 and open(s, now) then
            local d = nearestOf(s, now)
            if d < best then best, found = d, s end
        end
    end
    if found then
        local to = b or run.next
        if not to or to == found or not open(to, now) or nearestOf(to, now) > best + GAIN then b = found end
    end
    run.beside = b
    return b
end

-- What the scanner sees growing near the player and the loop comes before every stop, until it is gathered, gone, looked
-- at or far behind; then the loop goes on. run.live = { place, stop, there }, run.past = the places done with this lap.
local function growing(now)
    local l, past = run.live, run.past
    local function yards(p) return math.sqrt((p.east - run.east) ^ 2 + (p.north - run.north) ^ 2) end
    local function counts(p)
        return ns.Grows(p) and p.map == run.route.map and not past[p] and not ns.JustTaken(p, now)
            and ns.Listed(p.node, p.map) and not ns.cdb.loop.skip[ns.PlaceKey(p)]
    end
    if l and not counts(l.place) then l = nil
    elseif l and yards(l.place) > LIVE_GO then past[l.place], l = true, nil end
    local best, found = l and yards(l.place) - LIVE_GAIN or LIVE_NEAR, nil
    for _, p in ipairs(ns.Standing(true) or {}) do
        local d = yards(p)
        if d < best and counts(p) then
            local at = run.sides[p]
            if not at then
                local along, off = R.Locate(run.route, p.east, p.north)
                at = { along, off }
                run.sides[p] = at
            end
            if at[2] <= LIVE_OFF then best, found = d, p end
        end
    end
    if found then
        local stop
        for _, s in ipairs(run.stops) do
            for _, p in ipairs(s.places) do if p == found then stop = s end end
        end
        -- (one that belongs to no stop is a stop of its own meanwhile)
        l = { place = found, stop = stop or { east = found.east, north = found.north, along = run.sides[found][1],
            place = found, main = found, places = { found }, extra = true } }
    end
    run.live = l
    return l and l.stop
end

-- Which of the next stop's places is led to: near it the nearest one. True when that changed.
local function aim(now)
    local s = run.next
    if not (s and run.east) then return false end
    if run.live then
        local was = s.place
        s.place = run.live.place
        return was ~= s.place
    end
    local gone = empty(s.place, now)
    local d, p = nearestOf(s, now)
    if not p or p == s.place or d > AIM and not gone then return false end
    local old = math.sqrt((s.place.east - run.east) ^ 2 + (s.place.north - run.north) ^ 2)
    if old < d + AIM_STAY and not gone then return false end
    s.place = p
    return true
end

local function pickNext()
    local now, best, found = time(), math.huge, nil
    local function look()
        for _, s in ipairs(run.stops) do
            if open(s, now) then
                local d = ahead(s)
                if d < best then best, found = d, s end
            end
        end
    end
    if run.east then found = growing(now) or beside(now) end
    if not found then look() end
    if not found and next(run.seen) then -- the loop is walked: once more round
        run.seen, run.past, run.laps, run.walked = {}, {}, run.laps + 1, 0
        if run.east then found = beside(now) end
        if not found then look() end
    end
    local changed = found ~= run.next
    if changed then
        -- the map shows a stop by the place worth most again
        if run.next then run.next.place = run.next.main end
        run.next = found
    end
    if aim(now) or changed then
        ns.LoopPin()
        return true
    end
end

-- The stops after the next one, in the order they come: at most n.
function ns.StopsAhead(n)
    if not (run and run.along) then return {} end
    local out, now = {}, time()
    for _, s in ipairs(run.stops) do if open(s, now) then out[#out + 1] = s end end
    table.sort(out, function(a, b) return ahead(a) < ahead(b) end)
    for i = #out, (n or 5) + 1, -1 do out[i] = nil end
    return out
end

-- How many of the loop's stops are behind the player on this lap, and how many there are.
function ns.LoopProgress()
    if not run then return 0, 0 end
    local done, now = 0, time()
    for _, s in ipairs(run.stops) do if not open(s, now) then done = done + 1 end end
    return done, #run.stops
end

-- Where the player is, seen from the next stop: yards to it, and the angle to turn (0 is straight
-- ahead, anticlockwise); nil without a stop or a place.
function ns.NextBearing()
    if not (run and run.next and run.east) then return nil end
    local p = run.next.place
    local dx, dy = p.east - run.east, p.north - run.north
    local facing = GetPlayerFacing and GetPlayerFacing()
    local turn = G.Readable(facing) and facing and (math.atan2(-dx, dy) - facing) or nil
    return math.sqrt(dx * dx + dy * dy), turn
end

-- One look at where the player is. Returns true when something the panel shows changed.
function ns.LoopStep()
    if not ns.Following() then return false end
    local l, route = ns.cdb.loop, run.route
    local map, east, north, world = ns.Here()
    local away = not east or (world ~= nil and world ~= route.continent)
    if away ~= run.away then run.away = away; if away then run.east = nil; return true end end
    if away then return false end
    local moved = run.east and math.sqrt((east - run.east) ^ 2 + (north - run.north) ^ 2)
    run.map, run.east, run.north = map, east, north
    local along, off = R.Locate(route, east, north, run.along, run.along and l.dir, moved)
    run.off = off
    local changed = false
    if not run.along then
        -- the first look: the way the player faces
        run.along, run.anchor, run.walked = along, along, 0
        if not l.turned then
            local facing = GetPlayerFacing and GetPlayerFacing()
            if G.Readable(facing) and facing then
                local _, _, tx, ty = R.PointAt(route, along)
                l.dir = (tx * -math.sin(facing) + ty * math.cos(facing)) >= 0 and 1 or -1
            end
        end
        changed = true
    else
        run.along = along
        if off < OFF_ROUTE and not run.live then
            -- walking the loop the other way turns it
            local moved = ((along - run.anchor + route.len / 2) % route.len - route.len / 2) * l.dir
            if math.abs(moved) > JUMP then run.anchor, run.walked, changed = along, 0, true
            elseif moved > 0 then run.anchor, run.walked = along, run.walked + moved
            elseif moved < -TURN_AFTER then
                run.anchor, run.walked, l.dir, changed = along, 0, -l.dir, true
            end
        else
            run.anchor = along
        end
    end
    -- the stops the player came by: near one and away again, or past it on the loop
    local walked = off < OFF_ROUTE and ns.LoopWalked() or 0
    run.close, run.there = run.close or {}, run.there or {}
    local t = time()
    local live = run.live
    if live then
        local d = (live.place.east - east) ^ 2 + (live.place.north - north) ^ 2
        if d < THERE * THERE then live.there = true
        elseif live.there and d > LEFT * LEFT then run.past[live.place] = true end
    end
    for _, s in ipairs(run.stops) do
        if not run.seen[s] then
            local d = (s.place.east - east) ^ 2 + (s.place.north - north) ^ 2
            if d < (SPOT * 2 + NEAR) ^ 2 then d = math.min(d, nearestOf(s, t) ^ 2) end
            local behind = (along - s.along) * l.dir % route.len
            if d < THERE * THERE then
                run.there[s], run.close[s] = true, true
            elseif run.there[s] and d > LEFT * LEFT then
                run.close[s], run.seen[s], changed = nil, true, true
            elseif d < NEAR * NEAR then
                run.close[s] = true
            elseif run.close[s] and d > (NEAR + 15) ^ 2 or behind > BEHIND and behind <= walked then
                run.close[s], run.seen[s], changed = nil, true, true
            end
        end
    end
    return pickNext() or changed
end

-- Starting and stopping ---------------------------------------------------------------------------------

local ticker
local function tick()
    if not run then return end
    if ns.LoopStep() then
        if ns.PinsChanged then ns.PinsChanged() end
        if ns.RefreshPanel then ns.RefreshPanel() end
    end
end

local function begin()
    local l = ns.cdb.loop
    local route = l and ns.LoopRoute(l)
    if not route then ns.cdb.loop = nil; return false end
    claim()
    run = { route = route, stops = ns.LoopStops(route, l), seen = {}, laps = 0, past = {}, sides = {} }
    ns.LoopStep()
    if not ticker then ticker = C_Timer.NewTicker(TICK, function() tick() end) end
    return true
end

-- Leads along a loop; `off` are the nodes the player unticked. False when there is none, or nothing on
-- it to stop at.
function ns.StartLoop(map, which, index, off)
    if ns.paused or not ns.cdb then return false end
    local route = ns.LoopRoute({ map = map, which = which, loop = index, off = off })
    if not route or #ns.LoopStops(route, { off = off or {}, skip = {} }) == 0 then return false end
    unpin()
    ns.cdb.loop = { map = map, which = which, loop = index, dir = 1, off = off or {}, skip = {} }
    if not begin() then return false end
    if ns.GroundApply then ns.GroundApply() end
    if ns.CircleApply then ns.CircleApply() end
    ns.Changed()
    return true
end

function ns.StopLoop()
    if ticker then ticker:Cancel(); ticker = nil end
    local was = run ~= nil
    run = nil
    if ns.cdb then ns.cdb.loop = nil end
    unpin()
    if was and ns.GroundDone then ns.GroundDone() end
    if GulliHUD and GulliHUD.guide and GulliHUD.guide.owner == "Gathering" then GulliHUD.guide = nil end
    if ns.GroundApply then ns.GroundApply() end
    if ns.CircleApply then ns.CircleApply() end
    if was then ns.Changed() end
end

-- After a reload the loop goes on, unless another module's guide took over.
function ns.ResumeLoop()
    if run or not (ns.cdb and ns.cdb.loop) then return end
    local g = GulliHUD and GulliHUD.guide
    if type(g) == "table" and g.owner ~= "Gathering" then ns.cdb.loop = nil; return end
    if begin() then ns.Changed() end
end

-- The other way round, by the player's button.
function ns.TurnLoop()
    if not ns.Following() then return end
    ns.cdb.loop.dir, ns.cdb.loop.turned = -ns.cdb.loop.dir, true
    run.anchor, run.walked, run.beside = run.along, 0, nil
    pickNext()
    ns.Changed()
end

-- How many yards of this lap lie behind the player, up to the whole loop.
function ns.LoopWalked()
    return run and run.walked and math.min(run.walked, run.route.len) or 0
end

-- A material of the loop on or off, one stop out of it.
function ns.LoopNode(node, on)
    if not ns.Following() then return end
    ns.cdb.loop.off[node] = not on and true or nil
    ns.LoopChanged()
    ns.Changed()
end
function ns.SkipStop(stop)
    if not ns.Following() then return end
    for _, p in ipairs(stop.places) do ns.cdb.loop.skip[ns.PlaceKey(p)] = true end
    ns.LoopChanged()
    ns.Changed()
end
-- The next stop is left out on this lap.
function ns.PassStop()
    if not (ns.Following() and run.next) then return end
    run.seen[run.next] = true
    if run.live then run.past[run.live.place] = true end
    pickNext()
    ns.Changed()
end

-- The stops anew, after a setting, a tick or a skill.
function ns.LoopChanged()
    if not ns.Following() then return end
    -- the stops passed on this lap stay passed: a stop anew is known by the place it began with
    local seen = {}
    for s in pairs(run.seen) do seen[s.places[1]] = true end
    local route = ns.LoopRoute(ns.cdb.loop)
    if route and route.len ~= run.route.len then
        run.route, run.sides = route, {}
        if run.along then
            run.along = run.east and R.Locate(route, run.east, run.north) or run.along % route.len
            run.anchor, run.walked = run.along, 0
        end
    end
    run.stops, run.seen, run.close, run.there, run.beside = ns.LoopStops(run.route, ns.cdb.loop), {}, nil, nil, nil
    run.live = nil
    for _, s in ipairs(run.stops) do if seen[s.places[1]] then run.seen[s] = true end end
    if run.along then pickNext() end
end

-- A place was gathered: it is behind the player, whatever the distance.
function ns.OnTaken(place)
    if ns.LiveTaken then ns.LiveTaken(place) end
    if ns.Following() then
        for _, s in ipairs(run.stops) do
            for _, p in ipairs(s.places) do if p == place then run.seen[s] = true end end
        end
        if run.along then pickNext() end
    end
    ns.Changed()
end
