-- The dungeon map's rules: the run (which bosses died since the group came in) and the
-- route cut into parts between the bosses, each with its state. UI.lua only draws them.

local _, ns = ...

local function data() return ns.Data or {} end

-- A run ends when no boss of it died for this long; a kill after that starts a new one.
ns.RUN_GAP = 2 * 60 * 60
-- A kill that stands for another boss of the map: Sneed jumps out of his Shredder.
ns.MAP_SAME = { [643] = 642 }

function ns.MapOf(key)
    return key and (data().map or {})[key] or nil
end

local function stopsOf(m)
    local out = {}
    for _, s in ipairs(m.stops or {}) do
        out[#out + 1] = { kind = s[1], floor = s[2], x = s[3], y = s[4], npc = s[5], enc = s[6] }
    end
    return out
end

-- The dungeon a boss belongs to by its map, and the map's spot of an encounter.
local function mapOfNpc(npc)
    for key, m in pairs(data().map or {}) do
        for _, s in ipairs(m.stops or {}) do if s[5] == npc then return key end end
    end
end
local function npcOfEncounter(enc)
    for key, m in pairs(data().map or {}) do
        for _, s in ipairs(m.stops or {}) do if s[6] == enc and enc ~= 0 then return s[5], key end end
    end
end

local spare = {}
local function db() return ns.db or spare end

-- The run of a dungeon: { key, at (the last kill), killed = { npc = true } }; a run of
-- another dungeon or an old one counts as empty.
function ns.Run(key)
    local r = db().run
    if not r or r.key ~= key or (time() - (r.at or 0)) > ns.RUN_GAP then
        return { key = key, at = 0, killed = {} }
    end
    return r
end

function ns.NewRun(key)
    db().run = { key = key, at = time(), killed = {} }
end

-- A boss of a map died: it joins the run of its dungeon (a new run when that is old).
function ns.NoteRunKill(npc)
    npc = ns.MAP_SAME[npc] or npc
    local key = mapOfNpc(npc)
    if not key then return false end
    local r = ns.Run(key)
    if r.at == 0 then r = { key = key, at = 0, killed = {} } end
    r.killed[npc] = true
    r.at = time()
    db().run = r
    return true
end

-- ENCOUNTER_END with success: the boss of that encounter died.
function ns.OnEncounterEnd(enc, success)
    if success ~= 1 and success ~= true then return false end
    local npc = npcOfEncounter(enc)
    return npc and ns.NoteRunKill(npc) or false
end

local function nearest(pts, x, y)
    local best, at = math.huge, 1
    for i = 1, #pts - 1, 2 do
        local d = (pts[i] - x) ^ 2 + (pts[i + 1] - y) ^ 2
        if d < best then best, at = d, (i + 1) / 2 end
    end
    return at
end

-- Points first..last (point numbers) of a flat x, y list.
local function slice(pts, first, last)
    local out = {}
    for i = first, last do
        out[#out + 1] = pts[i * 2 - 1]
        out[#out + 1] = pts[i * 2]
    end
    return out
end

-- The state of the way to each boss of the order: killed "done"; not killed while a later
-- boss died "skip"; the first one left "next"; the rest "ahead".
local function bossStates(bosses, killed)
    local states, lastKilled = {}, 0
    for i, s in ipairs(bosses) do if killed[s.npc] then lastKilled = i end end
    local nextSet = false
    for i, s in ipairs(bosses) do
        if killed[s.npc] then states[i] = "done"
        elseif i < lastKilled then states[i] = "skip"
        elseif not nextSet then states[i], nextSet = "next", true
        else states[i] = "ahead" end
    end
    return states
end

-- The map of a dungeon for a run: per floor { segs = { { pts, state } }, stops = { stop with
-- state, n } }. The main route is cut at each boss; the part up to a boss takes that boss's
-- state; past the last boss it is "done" when that one died, else "ahead". A side way (a rare,
-- an optional boss) is "done" once its boss died, else "side".
function ns.MapView(key, killed)
    local m = ns.MapOf(key)
    if not m then return nil end
    killed = killed or ns.Run(key).killed
    local view = {}
    local n = m.floors or 1
    for f = 1, n do
        view[f] = { segs = {}, stops = {}, map = (m.maps or {})[f], label = (m.labels or {})[f],
            up = f > 1 and f - 1 or nil, down = f < n and f + 1 or nil }
    end
    local stops = stopsOf(m)
    local bosses = {}
    for _, s in ipairs(stops) do if s.kind == "boss" then bosses[#bosses + 1] = s end end
    local states = bossStates(bosses, killed)
    for i, s in ipairs(bosses) do s.state, s.n = states[i], i end
    for _, s in ipairs(stops) do
        if s.kind ~= "boss" then s.state = killed[s.npc] and "done" or "side" end
        view[s.floor].stops[#view[s.floor].stops + 1] = s
    end
    local tail = #bosses > 0 and (states[#bosses] == "done" and "done" or "ahead") or "ahead"
    -- The main route in order, floor after floor; each piece goes to the next boss on the way.
    local b = 1
    for _, p in ipairs(m.paths or {}) do
        if p[1] then
            local pts, floor = p[3], p[2]
            local n = #pts / 2
            local from = 1
            -- where the floor's way begins (the entrance, or the way up) and ends (the way down)
            local fv = view[floor]
            fv.start = fv.start or { pts[1], pts[2] }
            fv.finish = { pts[#pts - 1], pts[#pts] }
            while bosses[b] and bosses[b].floor == floor do
                local at = nearest(pts, bosses[b].x, bosses[b].y)
                if at < from then at = from end
                if at > from then
                    local segs = view[floor].segs
                    segs[#segs + 1] = { pts = slice(pts, from, at), state = states[b] }
                end
                from, b = at, b + 1
            end
            if from < n then
                local segs = view[floor].segs
                segs[#segs + 1] = { pts = slice(pts, from, n), state = bosses[b] and states[b] or tail }
            end
        end
    end
    for _, p in ipairs(m.paths or {}) do
        if not p[1] then
            local pts, floor = p[3], p[2]
            local x, y = pts[#pts - 1], pts[#pts]
            local state = "side"
            for _, s in ipairs(stops) do
                if s.kind ~= "boss" and s.floor == floor and math.abs(s.x - x) < 0.01 and math.abs(s.y - y) < 0.01 then
                    state = killed[s.npc] and "done" or "side"
                end
            end
            local segs = view[floor].segs
            segs[#segs + 1] = { pts = pts, state = state, side = true }
        end
    end
    -- Forks: where a side way leaves the main way, that main part gets the point's number in
    -- `forks`, so the map shows which way the route goes on (an arrow there).
    for _, v in ipairs(view) do
        for _, sd in ipairs(v.segs) do
            if sd.side then
                local x, y = sd.pts[1], sd.pts[2]
                local best, seg, at = 0.03 ^ 2, nil, nil
                for _, mg in ipairs(v.segs) do
                    if not mg.side then
                        for i = 1, #mg.pts - 3, 2 do -- never its last point: the next part starts there
                            local d = (mg.pts[i] - x) ^ 2 + (mg.pts[i + 1] - y) ^ 2
                            if d < best then best, seg, at = d, mg, (i + 1) / 2 end
                        end
                    end
                end
                if seg then
                    seg.forks = seg.forks or {}
                    seg.forks[#seg.forks + 1] = at
                end
            end
        end
    end
    return view
end

-- A main part may have forks (point numbers where a side way leaves it).
-- view[floor] also has start and finish (where its main way begins and ends, 0..1), up and down
-- (the floor its start and finish lead to, nil on the first and last), map (the game's uiMapID
-- of the floor) and label (where its name goes on the drawing).

-- The floor to show first: the one with the next boss, else the first.
function ns.MapFloor(view)
    for f, v in ipairs(view or {}) do
        for _, s in ipairs(v.stops) do if s.state == "next" then return f end end
    end
    return 1
end

-- A floor's name in the client's language (the game's own map name), else "Floor n".
function ns.FloorName(view, f)
    local v = view and view[f]
    local info = v and v.map and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(v.map)
    local name = info and info.name
    if type(name) == "string" and name ~= "" then return name end
    return (ns.L and ns.L.MAP_FLOOR or "Floor %d"):format(f)
end

-- The route list beside the map (one floor): where the floor's way begins (the entrance or
-- the way up), its bosses and side stops in route order with their state, and the way down.
-- Each row: { kind = "door" | "up" | "down" | "boss" | "rare" | "optional", floor, stop }.
function ns.MapRail(view, f)
    local v = view and view[f]
    if not v then return {} end
    local rows = {}
    if v.up then rows[#rows + 1] = { kind = "up", floor = v.up }
    elseif v.start then rows[#rows + 1] = { kind = "door" } end
    for _, s in ipairs(v.stops) do rows[#rows + 1] = { kind = s.kind, stop = s } end
    if v.down then rows[#rows + 1] = { kind = "down", floor = v.down } end
    return rows
end
