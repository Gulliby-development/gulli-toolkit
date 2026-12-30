-- The way walked while farming in the open world, with where things dropped
-- (GulliFarmTrackDB.routes, newest first: { who, zone, name, map, at, sec, copper, pts, drops }).
-- `pts` is text: "x,y,x,y;x,y" in ten-thousandths of the zone's map, `;` where the way broke (a
-- flight, a graveyard); a drop is { x, y, id, n }, id "gold" for coins. The game gives an addon no
-- position inside a dungeon, so only open zones have ways. The point looks come from Runs.lua.
-- Adapted from Murgold, MIT License, Copyright (c) 2026 bedhev-spec; the notice is in Ledger.lua.

local _, ns = ...

ns.WAY_MIN = 300 -- seconds a way must last to be kept
ns.WAYS_ZONE, ns.WAYS_MAX = 5, 40 -- ways kept by zone and character, and in all
local STEP = 40 -- ten-thousandths of the map between two points
local JUMP = 600 -- farther than this was no walk
local POINTS, DROPS = 400, 60
local CELL = 60 -- the drawing joins points of one square of this size

local secret = ns.Game.Secret
local function plainNum(v) return not secret(v) and type(v) == "number" and v == v and v < math.huge and v > -math.huge end
local function num(v) return plainNum(v) and v or 0 end

-- The zone's own map, also from a cave inside it.
local function zoneMap()
    if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
    local ok, map = pcall(C_Map.GetBestMapForUnit, "player")
    if not ok or not plainNum(map) then return nil end
    local zone = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
    local at = map
    for _ = 1, 5 do
        local info = C_Map.GetMapInfo and C_Map.GetMapInfo(at)
        if type(info) ~= "table" or not plainNum(info.mapType) then break end
        if info.mapType == zone then return at end
        if info.mapType < zone or not plainNum(info.parentMapID) or info.parentMapID == 0 then break end
        at = info.parentMapID
    end
    return map
end

local function position(map)
    if not (map and C_Map and C_Map.GetPlayerMapPosition) then return nil end
    local ok, p = pcall(C_Map.GetPlayerMapPosition, map, "player")
    if not ok or type(p) ~= "table" then return nil end
    local x, y = p.x, p.y
    if p.GetXY then x, y = p:GetXY() end
    if not (plainNum(x) and plainNum(y)) or (x == 0 and y == 0) or x < 0 or y < 0 or x > 1 or y > 1 then return nil end
    return math.floor(x * 10000 + 0.5), math.floor(y * 10000 + 0.5)
end

-- The way being recorded lives in the session, so a reload goes on with it.
local function way()
    local w = ns.s and ns.s.way
    return type(w) == "table" and type(w.pts) == "table" and type(w.drops) == "table" and w or nil
end

function ns.WayWanted()
    local s = ns.s
    if not (s and ns.db and ns.db.ways) or s.paused then return false end
    return way() ~= nil and way().key == s.zone and time() - num(s.lastActive) <= ns.IDLE
end

local function addPoint(w, x, y)
    local p = w.pts
    local lx, ly = p[#p - 1], p[#p]
    if plainNum(lx) and plainNum(ly) then
        local d = math.sqrt((x - lx) ^ 2 + (y - ly) ^ 2)
        if d < num(w.step) or d < STEP then return end
        if d > JUMP or w.gap then p[#p + 1], p[#p + 2] = false, false end
    end
    w.gap = nil
    p[#p + 1], p[#p + 2] = x, y
    if #p > POINTS * 2 then -- a long way: every second point, and wider steps from now on
        local thin, keep = {}, true
        for i = 1, #p, 2 do
            if not p[i] or keep or i == #p - 1 then thin[#thin + 1], thin[#thin + 2] = p[i], p[i + 1] end
            keep = not p[i] or not keep
        end
        w.pts, w.step = thin, math.max(STEP, num(w.step)) * 2
    end
end

function ns.LookWay(d)
    local w = way()
    if not w then return end
    -- in the air or as a ghost nobody farms: the way breaks here
    if UnitOnTaxi and UnitOnTaxi("player") or UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then
        w.gap = true
        return
    end
    w.sec = num(w.sec) + math.max(0, d)
    local x, y = position(w.map)
    if x then addPoint(w, x, y) end
end

-- "x,y,x,y;x,y" of the points.
local function pack(pts)
    local parts, now = {}, {}
    for i = 1, #pts, 2 do
        if pts[i] then now[#now + 1] = pts[i] .. "," .. pts[i + 1]
        elseif #now > 0 then parts[#parts + 1] = table.concat(now, ","); now = {} end
    end
    if #now > 0 then parts[#parts + 1] = table.concat(now, ",") end
    return table.concat(parts, ";")
end

-- The way ends (another zone, a new session, the switch goes off): it is kept when it lasted and
-- brought something.
function ns.EndWay()
    local w = way()
    if ns.s then ns.s.way = nil end
    if not (w and ns.db) or num(w.sec) < ns.WAY_MIN then return end
    local items, coins, copper = {}, 0, 0
    local enchanter = ns.CanDisenchant()
    for _, dr in ipairs(w.drops) do
        if dr[3] == "gold" then coins = coins + num(dr[4]) else items[dr[3]] = num(items[dr[3]]) + num(dr[4]) end
    end
    copper = coins + num(w.more)
    for id, n in pairs(items) do copper = copper + (ns.ItemValue(id, enchanter) or 0) * n end
    if copper <= 0 then return end
    local pts = pack(w.pts)
    if pts == "" then return end
    if type(ns.db.routes) ~= "table" then ns.db.routes = {} end
    local list, who = ns.db.routes, ns.CharKey()
    table.insert(list, 1, { who = who, zone = w.key, name = w.name, map = w.map, at = w.at, sec = math.floor(w.sec + 0.5),
                            copper = math.floor(copper + 0.5), pts = pts, drops = w.drops })
    local here = 0
    for i = 1, #list do
        local r = list[i]
        if type(r) == "table" and r.who == who and r.zone == w.key then
            here = here + 1
            if here > ns.WAYS_ZONE then table.remove(list, i) break end
        end
    end
    for i = #list, ns.WAYS_MAX + 1, -1 do list[i] = nil end
end

-- The player is in another place now.
function ns.WayZone()
    local w = way()
    if w and ns.s.zone and w.key ~= ns.s.zone then ns.EndWay() end
end

-- Something came in: a way starts with the first find of a zone, and notes where each fell.
function ns.WayGain(id, n)
    local s = ns.s
    if not (ns.db and ns.db.ways and s and type(s.zone) == "string" and s.zone:find("^world:")) or s.paused then return end
    local w = way()
    if not w or w.key ~= s.zone then
        ns.EndWay()
        local map = zoneMap()
        if not map then return end
        local z = type(s.zones) == "table" and s.zones[s.zone]
        w = { key = s.zone, name = type(z) == "table" and z.name or nil, map = map, at = time(), sec = 0, pts = {}, drops = {} }
        s.way = w
    end
    local x, y = position(w.map)
    if x then
        addPoint(w, x, y)
        local d = w.drops
        d[#d + 1] = { x, y, id, n }
        if #d > DROPS then -- the smallest find gives its place on the map away
            local low, at
            local enchanter = ns.CanDisenchant()
            for i, e in ipairs(d) do
                local v = e[3] == "gold" and num(e[4]) or (ns.ItemValue(e[3], enchanter) or 0) * num(e[4])
                if not low or v < low then low, at = v, i end
            end
            w.more = num(w.more) + low
            table.remove(d, at)
        end
    end
    ns.LookOn()
end

-- The views -------------------------------------------------------------------------------------

-- The zones with ways, the one farmed last first: { zone, name, map, n, sec, copper }, and the
-- sums of all.
function ns.WayZones(mine)
    local me, by, list = ns.CharKey(), {}, {}
    local sum = { sec = 0, copper = 0, n = 0 }
    for _, r in ipairs(ns.db and type(ns.db.routes) == "table" and ns.db.routes or {}) do
        if type(r) == "table" and type(r.zone) == "string" and type(r.pts) == "string" and (not mine or r.who == me) then
            local z = by[r.zone]
            if not z then
                z = { zone = r.zone, name = type(r.name) == "string" and r.name or r.zone:gsub("^world:", ""), n = 0, sec = 0, copper = 0, at = num(r.at) }
                by[r.zone] = z
                list[#list + 1] = z
            end
            z.at = math.max(z.at, num(r.at))
            for _, t in ipairs({ z, sum }) do t.n, t.sec, t.copper = t.n + 1, t.sec + num(r.sec), t.copper + num(r.copper) end
        end
    end
    table.sort(list, function(a, b) if a.at ~= b.at then return a.at > b.at end return a.zone < b.zone end)
    return list, sum
end

-- The ways of a zone, newest first, each with what it brings an hour.
function ns.Ways(zone, mine)
    local me, list = ns.CharKey(), {}
    for _, r in ipairs(ns.db and type(ns.db.routes) == "table" and ns.db.routes or {}) do
        if type(r) == "table" and r.zone == zone and type(r.pts) == "string" and (not mine or r.who == me) then
            list[#list + 1] = { ref = r, at = num(r.at), sec = num(r.sec), copper = num(r.copper), map = num(r.map),
                                hour = math.floor(num(r.copper) * 3600 / math.max(60, num(r.sec)) + 0.5) }
        end
    end
    table.sort(list, function(a, b) return a.at > b.at end)
    return list
end

-- The lines of a way for the map, each once however often it was walked: { x1, y1, x2, y2 } in
-- parts of 1, and where it began { x, y }.
function ns.WayLines(ref)
    local lines, seen, start = {}, {}, nil
    for part in tostring(ref and ref.pts or ""):gmatch("[^;]+") do
        local px, py, pc
        for x, y in part:gmatch("(%d+),(%d+)") do
            x, y = tonumber(x), tonumber(y)
            if x <= 10000 and y <= 10000 then
                local c = math.floor(x / CELL) * 1000 + math.floor(y / CELL)
                -- a square walked before stands where it was first seen, so laps lie on each other
                local at = seen[c]
                if not at then at = { x, y }; seen[c] = at end
                x, y = at[1], at[2]
                start = start or { x / 10000, y / 10000 }
                if px and pc ~= c then
                    local key = pc < c and pc .. "-" .. c or c .. "-" .. pc
                    if not seen[key] then
                        seen[key] = true
                        lines[#lines + 1] = { px / 10000, py / 10000, x / 10000, y / 10000 }
                    end
                end
                px, py, pc = x, y, c
            end
        end
    end
    return lines, start
end

-- The finds of a way: { x, y, id, n, worth, best (one of the three most worth, no coins) }, and
-- those three, the most first.
function ns.WayDrops(ref)
    local list = {}
    local enchanter = ns.CanDisenchant()
    for _, e in ipairs(type(ref) == "table" and type(ref.drops) == "table" and ref.drops or {}) do
        if type(e) == "table" and plainNum(e[1]) and plainNum(e[2]) and (e[3] == "gold" or plainNum(e[3])) then
            local n = num(e[4])
            list[#list + 1] = { x = e[1] / 10000, y = e[2] / 10000, id = e[3], n = n,
                                worth = e[3] == "gold" and n or (ns.ItemValue(e[3], enchanter) or 0) * n }
        end
    end
    local best = {}
    for _, d in ipairs(list) do if d.id ~= "gold" and d.worth > 0 then best[#best + 1] = d end end
    table.sort(best, function(a, b) if a.worth ~= b.worth then return a.worth > b.worth end return a.id < b.id end)
    for i = #best, 4, -1 do best[i] = nil end
    for _, d in ipairs(best) do d.best = true end
    return list, best
end

function ns.RemoveWay(ref)
    for i, r in ipairs(type(ns.db.routes) == "table" and ns.db.routes or {}) do
        if r == ref then
            table.remove(ns.db.routes, i)
            if ns.Refresh then ns.Refresh() end
            return { at = i, ref = ref }
        end
    end
end

function ns.RestoreWay(was)
    if not was then return end
    if type(ns.db.routes) ~= "table" then ns.db.routes = {} end
    table.insert(ns.db.routes, math.min(was.at, #ns.db.routes + 1), was.ref)
    if ns.Refresh then ns.Refresh() end
end
