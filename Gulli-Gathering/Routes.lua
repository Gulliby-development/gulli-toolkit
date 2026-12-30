-- The loops and the places of Data.lua in world yards: decoding, where along a loop a spot lies and what
-- comes next. The path format, Locate and PointAt are taken from NodeRadar 3.25.1
-- (Copyright (C) 2026 ThPi), used under the GNU General Public License v3 or later, the licence
-- of this repository.
-- A position is (east, north) in yards on its continent: UnitPosition gives north and west.
local _, ns = ...
local R = {}
ns.Routes = R

-- two stretches of a loop this much farther than its closest are as close as it: the same
-- track, out and back
local SAME_TRACK = 15
-- a yard back along the loop counts as this many on
local BACK = 1.5
-- Yards the way back must fit better by, before it wins over the way on.
local TURNED = 10
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
-- A path's first point: 3 symbols for yards south of the zone's origin, 3 for yards east of it,
-- in POINT_STEPs; every other: 2 and 2 for its steps from the one before, plus DELTA_LIMIT.
local POINT_STEP, DELTA_LIMIT = 0.5, 2047
-- a place: 2 + 2 symbols of this part of the map's width and height
local PLACE_PARTS = 4095

local value
local function decode2(text, at)
    if not value then
        value = {}
        for i = 1, #B64 do value[B64:byte(i)] = i - 1 end
    end
    return value[text:byte(at)] * 64 + value[text:byte(at + 1)]
end
local function decode3(text, at)
    return decode2(text, at) * 64 + value[text:byte(at + 2)]
end

-- The zones, read at the first ask.
local zones
function R.Zones()
    if not zones then
        zones = ns.ZoneData and ns.ZoneData() or {}
        ns.ZoneData = nil
    end
    return zones
end
function R.Zone(map) return map and R.Zones()[map] or nil end

-- A map point (0..1) of a zone in world yards, and back.
function R.ToWorld(map, x, y)
    local z = R.Zone(map)
    if not z then return nil end
    return -(z[3] - x * (z[3] - z[5])), z[2] - y * (z[2] - z[4])
end
function R.ToMap(map, east, north)
    local z = R.Zone(map)
    if not z then return nil end
    return (z[3] + east) / (z[3] - z[5]), (z[2] - north) / (z[2] - z[4])
end

-- Every place of a zone: a list of { node, x, y (map 0..1), east, north }, kept for the zones asked for.
local places = {}
function R.Places(map)
    local z = R.Zone(map)
    if not z then return {} end
    if places[map] then return places[map] end
    local out = {}
    for node, text in pairs(z.nodes) do
        for at = 1, #text - 3, 4 do
            local x, y = decode2(text, at) / PLACE_PARTS, decode2(text, at + 2) / PLACE_PARTS
            local east, north = R.ToWorld(map, x, y)
            out[#out + 1] = { node = node, x = x, y = y, east = east, north = north, map = map }
        end
    end
    -- the places the player found where the data has none
    for _, f in ipairs(ns.FoundPlaces and ns.FoundPlaces(map) or {}) do
        local east, north = R.ToWorld(map, f[2], f[3])
        out[#out + 1] = { node = f[1], x = f[2], y = f[3], east = east, north = north, map = map, found = true }
    end
    table.sort(out, function(a, b)
        if a.node ~= b.node then return a.node < b.node end
        if a.x ~= b.x then return a.x < b.x end
        return a.y < b.y
    end)
    places[map] = out
    return out
end
-- A place found just now joins its zone's list.
function R.AddPlace(p)
    p.east, p.north = R.ToWorld(p.map, p.x, p.y)
    p.found = true
    if places[p.map] then table.insert(places[p.map], p) end
    return p
end

-- How many places of a node a zone has.
function R.Count(map, node)
    local z = R.Zone(map)
    return z and z.nodes[node] and #z.nodes[node] / 4 or 0
end

-- Positions along the loop: yards from its first point to each point, and the loop's length.
local function measure(route)
    if route.along then return end
    local along, path, total = { 0 }, route.path, 0
    for i = 2, #path + 1 do
        local a, b = path[i - 1], path[(i - 1) % #path + 1]
        total = total + math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
        along[i] = total
    end
    route.along, route.len = along, total
end

-- Loop number `loop` of a zone for `which` (ore, herb or both): { map, which, loop, loops, path = { { east,
-- north }, ... }, length, places, nodes = { [node] = places } }, or nil.
function R.Get(map, which, loop)
    local z = R.Zone(map)
    local stored = z and z[which] and z[which][loop]
    if not stored then return nil end
    local text, path = z.paths[stored[1]], {}
    local south, east = decode3(text, 1), decode3(text, 4)
    path[1] = { -(z.ox - east * POINT_STEP), z.oy - south * POINT_STEP }
    for at = 7, #text - 3, 4 do
        south = south + decode2(text, at) - DELTA_LIMIT
        east = east + decode2(text, at + 2) - DELTA_LIMIT
        path[#path + 1] = { -(z.ox - east * POINT_STEP), z.oy - south * POINT_STEP }
    end
    local route = { map = map, which = which, loop = loop, loops = #z[which], path = path,
        length = stored[2], places = stored[3], nodes = stored[4], continent = z[1] }
    measure(route)
    return route
end

-- A loop without the ways it goes only for places nobody asks for: where it leaves a spot and comes back to within SPUR
-- yards of it with no place `keep(place)` allows on the way, it goes straight on. What is left are stretches of the loop
-- itself, joined over a few yards, so it leads nowhere the loop was not. The route itself when nothing falls away.
local SPUR, SPUR_LEAST, AT_SPOT = 25, 40, 45
function R.Trim(route, reach, keep)
    local kept, path, n = R.Stops(route, reach, keep), route.path, #route.path
    if #kept == 0 then return route end
    -- from the leg of the first place kept on, once round
    local first = 1
    for k = 1, n do if route.along[k] <= kept[1].along then first = k end end
    local start = route.along[first]
    local function spot(k) return path[(first + k - 2) % n + 1] end
    local function at(k) return k > n and route.len or (route.along[(first + k - 2) % n + 1] - start) % route.len end
    local list = {}
    for i, s in ipairs(kept) do list[i] = { (s.along - start) % route.len, s.place } end
    table.sort(list, function(a, b) return a[1] < b[1] end)
    local out, k, from = {}, 1, 1
    while k <= n do
        local a, on = spot(k), k + 1
        out[#out + 1] = a
        while list[from] and list[from][1] <= at(k) do from = from + 1 end
        local i = from
        for m = k + 1, n + 1 do
            local far = false
            while list[i] and list[i][1] < at(m) do
                local p = list[i][2]
                if (p.east - a[1]) ^ 2 + (p.north - a[2]) ^ 2 > AT_SPOT * AT_SPOT then far = true; break end
                i = i + 1
            end
            if far then break end
            local b = spot(m)
            local d = math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2)
            if d <= SPUR and at(m) - at(k) >= d + SPUR_LEAST then on = m end
        end
        k = on
    end
    if #out == n or #out < 3 then return route end
    local short = {}
    for key, v in pairs(route) do short[key] = v end
    short.path, short.along, short.len = out, nil, nil
    measure(short)
    return short
end

-- Where the loop passes closest to east, north: yards along it, and how far off that is. A loop
-- runs some ways out and back on the same track; where it passes about as close more than once,
-- the place nearest `last` along it (the player's last) wins, so the player does not jump
-- between the way out and the way back. At the end of such a stretch both are near: the one that lies
-- as far on as the player moved since (moved, yards) in the direction walked (dir, 1 or -1) wins, and
-- the way back only when that fits clearly better.
function R.Locate(route, east, north, last, dir, moved)
    local path, loop = route.path, route.len
    local dists, alongs, best = {}, {}, math.huge
    for i = 1, #path do
        local a, b = path[i], path[i % #path + 1]
        local dx, dy = b[1] - a[1], b[2] - a[2]
        local len2 = dx * dx + dy * dy
        local t = len2 > 0 and math.max(0, math.min(1, ((east - a[1]) * dx + (north - a[2]) * dy) / len2)) or 0
        local d = math.sqrt((east - a[1] - dx * t) ^ 2 + (north - a[2] - dy * t) ^ 2)
        dists[i], alongs[i] = d, route.along[i] + t * math.sqrt(len2)
        if d < best then best = d end
    end
    local found, away = 1, math.huge
    for i = 1, #path do
        if dists[i] <= best + SAME_TRACK then
            local off = dists[i]
            if last then
                off = (alongs[i] - last + loop / 2) % loop - loop / 2
                if dir then off = off * dir end
                if moved then off = off < 0 and math.abs(-off - moved) + TURNED or math.abs(off - moved)
                else off = off < 0 and -off * BACK or off end
            end
            if off < away then found, away = i, off end
        end
    end
    return alongs[found], dists[found]
end

-- The point `along` yards along the loop, wrapping round, and the loop's direction there.
function R.PointAt(route, along)
    along = along % route.len
    local path = route.path
    for i = 1, #path do
        if along <= route.along[i + 1] then
            local a, b = path[i], path[i % #path + 1]
            local len = route.along[i + 1] - route.along[i]
            local t = len > 0 and (along - route.along[i]) / len or 0
            return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, b[1] - a[1], b[2] - a[2]
        end
    end
    return path[1][1], path[1][2], 0, 0
end

-- The loop's stops in order: every place `keep(place)` allows that lies within `reach` yards of it, as
-- { place, along, off }. A place near two stretches of the loop comes once, at the first.
function R.Stops(route, reach, keep)
    local out = {}
    for _, p in ipairs(R.Places(route.map)) do
        if route.nodes[p.node] and (not keep or keep(p)) then
            local along, off = R.Locate(route, p.east, p.north)
            if off <= reach then out[#out + 1] = { place = p, along = along, off = off } end
        end
    end
    table.sort(out, function(a, b)
        if a.along ~= b.along then return a.along < b.along end
        return a.off < b.off
    end)
    return out
end
