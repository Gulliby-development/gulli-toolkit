-- Following a loop: the stops, which one is next, what was gathered, the game's waypoint on the
-- next stop. Where the player is on the loop and which way they walk it follows NodeRadar's
-- Farm.lua by ThPi (GNU GPL v3 or later, the licence of this repository).
local _, ns = ...
local L, G, R = ns.L, ns.Game, ns.Routes
local floor = math.floor

local OFF_ROUTE = 60   -- yards beside the loop that still count as on it
local TURN_AFTER = 25  -- yards the other way until the direction turns
local REACH = 80       -- how far from the loop a place may lie to be one of its stops
local BEHIND = 25      -- a stop this far behind is still the next one
local NEAR = 45        -- this near a stop counts as having looked at it
local TICK = 0.2
ns.LOOP_REACH = REACH

local run -- while a loop is followed: { route, stops, along, off, seen = { [stop] = true }, laps, next }

function ns.Following() return run ~= nil and ns.cdb ~= nil and ns.cdb.loop ~= nil end
function ns.Loop() return run end

-- One guide leads at a time, whatever module it is of: GulliHUD.guide = { owner, stop }.
local function claim()
    GulliHUD = GulliHUD or {}
    local g = GulliHUD.guide
    if type(g) == "table" and g.owner ~= "Gathering" and type(g.stop) == "function" then pcall(g.stop) end
    GulliHUD.guide = { owner = "Gathering", stop = function() ns.StopLoop() end }
end

-- The stops of a loop as the settings and the ticks of its materials let them. Finding where each
-- place lies on the loop takes a while, so it is done once a loop and kept.
local kept, keptBy = nil, nil
function ns.AllStops(route)
    local key = route.map .. route.which .. route.loop .. ":" .. #R.Places(route.map)
    if keptBy ~= key then kept, keptBy = R.Stops(route, REACH), key end
    return kept
end
function ns.LoopStops(route, l)
    local out = {}
    for _, s in ipairs(ns.AllStops(route)) do
        local p = s.place
        if ns.Shows(p.node) and not (l.off and l.off[p.node]) and not (l.skip and l.skip[ns.PlaceKey(p)]) then
            out[#out + 1] = s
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

function ns.LoopPin()
    local stop = run and run.next
    if not (stop and ns.db.waypoint) then return unpin() end
    local p = stop.place
    if pinned and pinned[1] == p.map and pinned[2] == p.x and pinned[3] == p.y then return end
    if not (C_Map and C_Map.SetUserWaypoint and UiMapPoint) then return end
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(p.map, p.x, p.y))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
    pinned = { p.map, p.x, p.y }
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

local function open(stop, now) return not run.seen[stop] and not ns.JustTaken(stop.place, now) end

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
    look()
    if not found and next(run.seen) then -- the loop is walked: once more round
        run.seen, run.laps = {}, run.laps + 1
        look()
    end
    if found ~= run.next then
        run.next = found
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
    run.map, run.east, run.north = map, east, north
    local along, off = R.Locate(route, east, north, run.along)
    run.off = off
    local changed = false
    if not run.along then
        -- the first look: the way the player faces
        run.along, run.anchor = along, along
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
        if off < OFF_ROUTE then
            -- walking the loop the other way turns it
            local moved = ((along - run.anchor + route.len / 2) % route.len - route.len / 2) * l.dir
            if moved > 0 then run.anchor = along
            elseif moved < -TURN_AFTER then
                run.anchor, l.dir, changed = along, -l.dir, true
            end
        else
            run.anchor = along
        end
    end
    -- the stops the player came by
    for _, s in ipairs(run.stops) do
        if not run.seen[s] then
            local p = s.place
            local d = (p.east - east) ^ 2 + (p.north - north) ^ 2
            if d < NEAR * NEAR then
                run.close = run.close or {}
                run.close[s] = true
            elseif run.close and run.close[s] and d > (NEAR + 15) ^ 2 then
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
    local route = l and R.Get(l.map, l.which, l.loop)
    if not route then ns.cdb.loop = nil; return false end
    claim()
    run = { route = route, stops = ns.LoopStops(route, l), seen = {}, laps = 0 }
    ns.LoopStep()
    if not ticker then ticker = C_Timer.NewTicker(TICK, function() tick() end) end
    return true
end

-- Leads along a loop; `off` are the nodes the player unticked. False when there is none.
function ns.StartLoop(map, which, index, off)
    if ns.paused or not ns.cdb then return false end
    if not R.Get(map, which, index) then return false end
    unpin()
    ns.cdb.loop = { map = map, which = which, loop = index, dir = 1, off = off or {}, skip = {} }
    if not begin() then return false end
    ns.Changed()
    return true
end

function ns.StopLoop()
    if ticker then ticker:Cancel(); ticker = nil end
    local was = run ~= nil
    run = nil
    if ns.cdb then ns.cdb.loop = nil end
    unpin()
    if GulliHUD and GulliHUD.guide and GulliHUD.guide.owner == "Gathering" then GulliHUD.guide = nil end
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
    run.anchor = run.along
    pickNext()
    ns.Changed()
end

-- A material of the loop on or off, one place out of it or back in.
function ns.LoopNode(node, on)
    if not ns.Following() then return end
    ns.cdb.loop.off[node] = not on and true or nil
    ns.LoopChanged()
    ns.Changed()
end
function ns.SkipPlace(p, on)
    if not ns.Following() then return end
    ns.cdb.loop.skip[ns.PlaceKey(p)] = on and true or nil
    ns.LoopChanged()
    ns.Changed()
end
-- The next stop is left out on this lap.
function ns.PassStop()
    if not (ns.Following() and run.next) then return end
    run.seen[run.next] = true
    pickNext()
    ns.Changed()
end

-- The stops anew, after a setting, a tick or a skill.
function ns.LoopChanged()
    if not ns.Following() then return end
    run.stops = ns.LoopStops(run.route, ns.cdb.loop)
    if run.along then pickNext() end
end

-- A place was gathered: it is behind the player, whatever the distance.
function ns.OnTaken(place)
    if ns.Following() then
        for _, s in ipairs(run.stops) do if s.place == place then run.seen[s] = true end end
        if run.along then pickNext() end
    end
    ns.Changed()
end
