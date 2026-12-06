-- Where the player stands inside a dungeon, for the arrow on the Map tab.
-- WoW Forever gives an addon no position inside an instance (UnitPosition and the map position
-- are empty there), but the game's navigation still measures the distance to a super-tracked
-- map pin, and a taxi node's pin keeps its world position while the player is in an instance.
-- So the locator tracks one flight master after another (D.pos.anchors), reads the distance to
-- each (C_Navigation.GetDistance) and solves for the point those distances meet at (least
-- squares in three dimensions). While it runs it keeps the game's own tracking aside and hides
-- the on-screen marker; when it stops it puts both back. It runs only while the Map tab shows
-- the dungeon the player is in. Where the game does give UnitPosition, that is used instead.
local _, ns = ...

local function data() return ns.Data and ns.Data.pos end

-- How the locator reads: wait SETTLE seconds after a switch for the new distance, give up on a
-- node after TIMEOUT, keep a reading MAX_AGE seconds (MOVING_AGE while the player moves), and
-- solve from at least MIN_READINGS of ACTIVE nodes at a time.
ns.LOC = { SETTLE = 0.15, TIMEOUT = 1.0, SAME = 1.0, MAX_AGE = 3.0, MOVING_AGE = 1.6, ACTIVE = 5,
    MIN_READINGS = 4, MAX_RESIDUAL = 12, PAUSE = 2.0, FIX_AGE = 4.0, HEADING_MOVE = 3, BLIND_RETRY = 60 }

local TAXI_PIN = 2   -- Enum.SuperTrackingMapPinType.TaxiNode
local TRACK_PIN = 6  -- Enum.SuperTrackingType.MapPin

local secret = ns.Game.Secret
local function number(v) return not secret(v) and type(v) == "number" and v == v end

-- Game calls, each optional on a client that lacks it.
local function call(fn, ...)
    if not fn then return nil end
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return a, b, c, d end
end

local function instanceID()
    if not (IsInInstance and GetInstanceInfo) then return nil end
    if not IsInInstance() then return nil end
    local id = select(8, GetInstanceInfo())
    if number(id) and id > 0 then return id end
end
ns.InstanceID = instanceID

-- The game's own position, where it gives one: world x (north), y (west), z.
local function directPosition()
    if not UnitPosition then return nil end
    local x, y, z = UnitPosition("player")
    if number(x) and number(y) then return x, y, number(z) and z or nil end
end

local function facing()
    local f = GetPlayerFacing and GetPlayerFacing()
    if number(f) then return f end
end

local function moving()
    local s = GetUnitSpeed and GetUnitSpeed("player")
    return number(s) and s > 0
end

-- A world point on a floor's map frame (0..1, right and down), from its box in D.pos.floors.
function ns.WorldToFloor(box, x, y)
    return (box[5] - y) / (box[5] - box[4]), (box[3] - x) / (box[3] - box[2])
end

-- A world point on a floor of our own drawing (geo of D.map: u = a x + b y + c, w = d x + e y + f),
-- and the facing turned the way the drawing lies: the angle on the frame from its top toward its left.
function ns.GeoToFloor(g, x, y, face)
    local u, w = g[2] * x + g[3] * y + g[4], g[5] * x + g[6] * y + g[7]
    if face then
        local cx, cy = math.cos(face), math.sin(face)
        local pu, pw = (g[2] * cx + g[3] * cy) * 1503, (g[5] * cx + g[6] * cy) * 1002
        face = math.atan2(-pu, -pw)
    end
    return u, w, face
end

-- Least squares: the point whose distances to the anchors best match the readings.
-- readings = { { x, y, z, d, w } }, guess = { x, y, z } or nil. Returns x, y, z and the
-- weighted root mean square of the misses in yards, or nil.
local function solve3(a, b)
    local d = a[1][1] * (a[2][2] * a[3][3] - a[2][3] * a[3][2])
        - a[1][2] * (a[2][1] * a[3][3] - a[2][3] * a[3][1])
        + a[1][3] * (a[2][1] * a[3][2] - a[2][2] * a[3][1])
    if d == 0 or d ~= d then return nil end
    local function col(i)
        local m = { { a[1][1], a[1][2], a[1][3] }, { a[2][1], a[2][2], a[2][3] }, { a[3][1], a[3][2], a[3][3] } }
        for r = 1, 3 do m[r][i] = b[r] end
        return (m[1][1] * (m[2][2] * m[3][3] - m[2][3] * m[3][2])
            - m[1][2] * (m[2][1] * m[3][3] - m[2][3] * m[3][1])
            + m[1][3] * (m[2][1] * m[3][2] - m[2][2] * m[3][1])) / d
    end
    return col(1), col(2), col(3)
end

-- A first guess with no earlier fix: the spheres' equations less the first one are linear.
local function linear(r)
    local n = #r
    local a = { { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 } }
    local b = { 0, 0, 0 }
    local p = r[1]
    local p2 = p[1] * p[1] + p[2] * p[2] + p[3] * p[3]
    for i = 2, n do
        local q = r[i]
        local row = { 2 * (q[1] - p[1]), 2 * (q[2] - p[2]), 2 * (q[3] - p[3]) }
        local rhs = (q[1] * q[1] + q[2] * q[2] + q[3] * q[3]) - p2 - q[4] * q[4] + p[4] * p[4]
        for j = 1, 3 do
            for k = 1, 3 do a[j][k] = a[j][k] + row[j] * row[k] end
            b[j] = b[j] + row[j] * rhs
        end
    end
    return solve3(a, b)
end

function ns.LocateSolve(r, guess)
    if #r < 4 then return nil end
    local x, y, z
    if guess then x, y, z = guess[1], guess[2], guess[3] else x, y, z = linear(r) end
    if not x then return nil end
    local lambda = 1e-3
    local function cost(px, py, pz)
        local s, w = 0, 0
        for _, q in ipairs(r) do
            local dx, dy, dz = px - q[1], py - q[2], pz - q[3]
            local e = math.sqrt(dx * dx + dy * dy + dz * dz) - q[4]
            s, w = s + (q[5] or 1) * e * e, w + (q[5] or 1)
        end
        return s, w
    end
    local c = cost(x, y, z)
    for _ = 1, 20 do
        local a = { { lambda, 0, 0 }, { 0, lambda, 0 }, { 0, 0, lambda } }
        local b = { 0, 0, 0 }
        for _, q in ipairs(r) do
            local dx, dy, dz = x - q[1], y - q[2], z - q[3]
            local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
            if dist > 0 then
                local j = { dx / dist, dy / dist, dz / dist }
                local e = q[4] - dist
                local w = q[5] or 1
                for m = 1, 3 do
                    for k = 1, 3 do a[m][k] = a[m][k] + w * j[m] * j[k] end
                    b[m] = b[m] + w * j[m] * e
                end
            end
        end
        local sx, sy, sz = solve3(a, b)
        if not sx then break end
        local nc = cost(x + sx, y + sy, z + sz)
        if nc <= c then
            x, y, z, c = x + sx, y + sy, z + sz, nc
            lambda = lambda * 0.3
            if sx * sx + sy * sy + sz * sz < 0.0001 then break end
        else
            lambda = lambda * 10
        end
    end
    local s, w = cost(x, y, z)
    return x, y, z, math.sqrt(s / math.max(w, 1e-9))
end

-- The locator's state; a table of its own so the tests can look in.
local L = { on = false }
ns.loc = L

local function track() return C_SuperTrack or {} end

-- Keeps what the player tracked, to give it back when the locator stops.
local function save()
    local st = track()
    local s = {}
    s.quest = call(st.GetSuperTrackedQuestID)
    s.waypoint = call(st.IsSuperTrackingUserWaypoint) == true
    s.pinType, s.pinID = call(st.GetSuperTrackedMapPin)
    s.vignette = call(st.GetSuperTrackedVignette)
    s.ctype, s.cid = call(st.GetSuperTrackedContent)
    L.saved = s
end

local function restore()
    local st, s = track(), L.saved
    L.saved = nil
    local pt, pid = call(st.GetSuperTrackedMapPin)
    if pt == TAXI_PIN and pid and L.ours and L.ours[pid] then call(st.ClearSuperTrackedMapPin) end
    if not s then return end
    if s.pinType and s.pinID and not (s.pinType == TAXI_PIN and L.ours and L.ours[s.pinID]) then
        call(st.SetSuperTrackedMapPin, s.pinType, s.pinID)
    elseif s.waypoint then
        call(st.SetSuperTrackedUserWaypoint, true)
    elseif s.vignette then
        call(st.SetSuperTrackedVignette, s.vignette)
    elseif s.ctype and s.cid then
        call(st.SetSuperTrackedContent, s.ctype, s.cid)
    elseif s.quest and s.quest ~= 0 then
        call(st.SetSuperTrackedQuestID, s.quest)
    end
end

-- The on-screen marker would jump from one flight master to the next: hidden while it runs
-- (the game's own alphas, Occluded 0.6 and InRange 1, come back after).
local function marker(show)
    local f = SuperTrackedFrame
    local states = Enum and Enum.NavigationState
    if type(f) ~= "table" or not f.SetTargetAlphaForState or not states then return end
    if states.Occluded then pcall(f.SetTargetAlphaForState, f, states.Occluded, show and 0.6 or 0) end
    if states.InRange then pcall(f.SetTargetAlphaForState, f, states.InRange, show and 1 or 0) end
end

-- The nodes for this instance and side; the first ACTIVE are measured, the rest stand by for a
-- node the game refuses.
local function anchorsFor(inst)
    local P = data()
    local a = P and P.anchors and P.anchors[inst]
    if not a then return nil end
    local side = UnitFactionGroup and UnitFactionGroup("player") == "Horde" and a.h or a.a
    local list = {}
    for _, id in ipairs(side or {}) do
        if P.nodes[id] and not (L.bad and L.bad[id]) then list[#list + 1] = id end
    end
    return list
end

local function switch(now)
    local id = L.list[L.cur]
    L.switchedAt, L.checked = now, false
    local set = track().SetSuperTrackedMapPin
    if not (set and pcall(set, TAXI_PIN, id)) then L.pauseUntil = now + ns.LOC.PAUSE end
end

local function nextNode(now)
    local n = math.min(ns.LOC.ACTIVE, #L.list)
    L.cur = L.cur % n + 1
    switch(now)
end

-- Starts measuring in this instance; false when the data or the game cannot.
function ns.LocateStart(inst, now)
    if L.on and L.inst == inst then return true end
    if L.on then ns.LocateStop() end
    if not (C_SuperTrack and C_SuperTrack.SetSuperTrackedMapPin and C_Navigation and C_Navigation.GetDistance) then return false end
    -- since build 71309 the game may give no distance where it hides the player's position
    -- a dungeon where it gave none is tried again a minute later: the first round may fall in
    -- a moment the game keeps it back (a loading screen, a flight master not known yet)
    L.blind = L.blind or {}
    if L.blind[inst] and (now or GetTime()) < L.blind[inst] then return false end
    L.bad = L.inst == inst and L.bad or {}
    local list = anchorsFor(inst)
    if not list or #list < ns.LOC.MIN_READINGS then return false end
    L.on, L.inst, L.list, L.cur, L.readings, L.fix = true, inst, list, 1, {}, nil
    L.diag = {}
    L.ours = {}
    for _, id in ipairs(list) do L.ours[id] = true end
    L.pauseUntil, L.last, L.empty, L.got = 0, nil, 0, false
    save()
    marker(false)
    switch(now or GetTime())
    return true
end

function ns.LocateStop()
    if not L.on then return end
    L.on = false
    restore()
    marker(true)
end

-- The node the game would not track (another faction's, not known yet) makes way for the next.
local function refuse(id)
    L.bad[id] = true
    for i, x in ipairs(L.list) do
        if x == id then table.remove(L.list, i) break end
    end
    if #L.list < ns.LOC.MIN_READINGS then return false end
    L.cur = math.min(L.cur, math.min(ns.LOC.ACTIVE, #L.list))
    return true
end

local function solveNow(now)
    local P = data()
    local age = moving() and ns.LOC.MOVING_AGE or ns.LOC.MAX_AGE
    local r = {}
    for id, rd in pairs(L.readings) do
        local n = P.nodes[id]
        local t = now - rd.t
        if n and t <= age then r[#r + 1] = { n[1], n[2], n[3], rd.d, 1 / (1 + 2 * t) } end
    end
    if #r < ns.LOC.MIN_READINGS then return end
    local f = L.fix
    local guess = f and (now - f.t) <= ns.LOC.FIX_AGE and { f.x, f.y, f.z } or nil
    local x, y, z, res = ns.LocateSolve(r, guess)
    if (not x or res > ns.LOC.MAX_RESIDUAL) and guess then x, y, z, res = ns.LocateSolve(r) end
    if not x or res > ns.LOC.MAX_RESIDUAL then return end
    local heading = f and f.heading
    if f then
        local dx, dy = x - f.x, y - f.y
        if dx * dx + dy * dy >= ns.LOC.HEADING_MOVE ^ 2 then heading = math.atan2(dy, dx) end
    end
    L.fix = { x = x, y = y, z = z, t = now, res = res, n = #r, heading = heading }
end

-- One step of the locator (from the Map tab's OnUpdate): reads the node it tracks once the
-- game measured it, then moves on to the next.
function ns.LocateStep(now)
    if not L.on or now < (L.pauseUntil or 0) then return end
    local id = L.list[L.cur]
    local waited = now - L.switchedAt
    if waited < ns.LOC.SETTLE then return end
    local st = track()
    if not L.checked then
        L.checked = true
        local pt, pid = call(st.GetSuperTrackedMapPin)
        L.diag = L.diag or {}
        L.diag.pin = tostring(pt) .. ":" .. tostring(pid)
        if pt ~= nil and (pt ~= TAXI_PIN or pid ~= id) then
            if not refuse(id) then ns.LocateStop() return end
            return switch(now)
        end
        local top = call(st.GetHighestPrioritySuperTrackingType)
        L.diag.top = tostring(top)
        if top ~= nil and top ~= TRACK_PIN then
            L.diag.outranked = (L.diag.outranked or 0) + 1
            -- something the player tracks outranks the pin: wait and try again
            L.pauseUntil = now + ns.LOC.PAUSE
            return switch(now + ns.LOC.PAUSE)
        end
    end
    local d = call(C_Navigation.GetDistance)
    L.diag = L.diag or {}
    L.diag.d = secret(d) and "secret" or tostring(d)
    local fresh = number(d) and d > 0
    if fresh and L.last and L.last.id ~= id and math.abs(d - L.last.d) < ns.LOC.SAME then fresh = false end
    if not fresh then
        if waited >= ns.LOC.TIMEOUT then
            -- no number at all from a whole round of nodes: the game keeps the distance from
            -- us here, so stop and give the player's tracking back for this session
            if not number(d) or d <= 0 then L.diag.misses = (L.diag.misses or 0) + 1 end
            if (d == nil or (number(d) and d <= 0)) and not L.got then
                L.empty = L.empty + 1
                if L.empty >= math.min(ns.LOC.ACTIVE, #L.list) then
                    L.blind[L.inst] = now + ns.LOC.BLIND_RETRY
                    -- say once per dungeon and session why the arrow does not come
                    L.told = L.told or {}
                    if not L.told[L.inst] then
                        L.told[L.inst] = true
                        print("|cff9ad0ffGulli-DungeonPrep|r: " .. ns.L.LOC_BLIND)
                    end
                    return ns.LocateStop()
                end
            end
            nextNode(now)
        end
        return
    end
    L.got = true
    L.readings[id] = { d = d, t = now }
    L.last = { id = id, d = d }
    solveNow(now)
    nextNode(now)
end

-- Where the player is now: world x, y, z, the facing (radians from north toward west) or nil,
-- and how it was found ("game" or "measured"); nil when it is not known.
function ns.PlayerWorld(now)
    local x, y, z = directPosition()
    if x then
        ns.LocateStop()
        return x, y, z, facing(), "game"
    end
    local inst = instanceID()
    if not inst then ns.LocateStop() return nil end
    if not ns.LocateStart(inst, now) then return nil end
    ns.LocateStep(now)
    local f = L.fix
    if not f or now - f.t > ns.LOC.FIX_AGE then return nil end
    return f.x, f.y, f.z, facing() or f.heading, "measured"
end

-- The player on a floor of a dungeon's map: the point on its frame (0..1) and the facing, when
-- the player is in that floor's instance and inside its frame.
function ns.PlayerOnFloor(v, now)
    local P = data()
    local geo = P and v and v.geo
    local box = geo or (P and v and v.map and P.floors[v.map])
    if not box then return nil end
    local inst = instanceID()
    if inst ~= box[1] then
        if L.on and L.inst ~= inst then ns.LocateStop() end
        return nil
    end
    local x, y, _, face, how = ns.PlayerWorld(now)
    if not x then return nil end
    local u, w
    if geo then
        u, w, face = ns.GeoToFloor(geo, x, y, face)
    else
        u, w = ns.WorldToFloor(box, x, y)
    end
    if u < -0.02 or u > 1.02 or w < -0.02 or w > 1.02 then return nil end
    return u, w, face, how
end

-- How far (in frame pixels) a point on a floor of our own drawing is from that floor's way: its
-- stops and its route. The levels of such a drawing lie over each other, so this tells them apart.
local function wayDistance(v, u, w)
    local best
    local function near(x, y)
        local d = ((x - u) * 1503) ^ 2 + ((y - w) * 1002) ^ 2
        if not best or d < best then best = d end
    end
    for _, s in ipairs(v.stops or {}) do near(s.x, s.y) end
    -- the route as lines, not only its corners: a long corridor is the floor all along
    for _, sg in ipairs(v.segs or {}) do
        local pts = sg.pts or {}
        for i = 1, #pts - 1, 2 do
            local ax, ay, bx, by = pts[i], pts[i + 1], pts[i + 2], pts[i + 3]
            if bx then
                local dx, dy = (bx - ax) * 1503, (by - ay) * 1002
                local len = dx * dx + dy * dy
                local t = len > 0 and (((u - ax) * 1503) * dx + ((w - ay) * 1002) * dy) / len or 0
                t = math.max(0, math.min(1, t))
                near(ax + t * (bx - ax), ay + t * (by - ay))
            else
                near(ax, ay)
            end
        end
    end
    return best and math.sqrt(best)
end

-- Frame pixels from its way within which a point belongs to a floor of our own drawing.
ns.LOC_NEAR_WAY = 60

-- How much nearer (frame pixels) the way of one of our own floors must be than the next one's
-- for the floor to count as sure: the levels lie over each other.
ns.LOC_SURE_GAP = 25
-- Yards of height a floor's learned span is widened by, and the least height between two spans
-- that tells their floors apart.
ns.LOC_Z_PAD, ns.LOC_Z_APART = 2, 4

-- The height the player stood at on each floor of our own drawings, learned where the floor was
-- sure (ns.NoteFloorZ): db.floorZ[dungeon][floor] = { lowest, highest }. Where two drawn floors lie
-- over each other (Scholomance's lower halls), it tells them apart.
function ns.NoteFloorZ(key, f, z)
    if not (key and f and type(z) == "number" and ns.db) then return end
    local all = ns.db.floorZ or {}
    ns.db.floorZ = all
    all[key] = all[key] or {}
    local span = all[key][f]
    if span then
        span[1], span[2] = math.min(span[1], z), math.max(span[2], z)
    else
        all[key][f] = { z, z }
    end
end

-- Whether height z tells floor a from floor b: z lies in a's learned span (widened by
-- ns.LOC_Z_PAD) and not in b's, and the two spans stand ns.LOC_Z_APART apart.
local function zTells(key, a, b, z)
    local spans = type(z) == "number" and ns.db and ns.db.floorZ and ns.db.floorZ[key]
    local sa, sb = spans and spans[a], spans and spans[b]
    if not (sa and sb) then return false end
    local p = ns.LOC_Z_PAD
    local apart = math.max(sb[1] - sa[2], sa[1] - sb[2])
    return apart >= ns.LOC_Z_APART and z >= sa[1] - p and z <= sa[2] + p and not (z >= sb[1] - p and z <= sb[2] + p)
end

-- The floor of a view the player stands on, by the last position known (no new measuring), and
-- whether that is sure: no other floor's frame holds the point (game maps), or no other drawn
-- floor's way is nearly as near (our own drawings), or the height learned on each floor tells
-- them apart (key: the dungeon, for ns.NoteFloorZ). The map follows only a sure floor. The third
-- value is the height the position has, when known.
function ns.LocateFloor(view, key)
    local P = data()
    local inst = instanceID()
    if not (P and inst) then return nil end
    local x, y, z = directPosition()
    if not x and L.fix and L.inst == inst then x, y, z = L.fix.x, L.fix.y, L.fix.z end
    if not x then return nil end
    local first, holds, near = nil, 0, {}
    for f, v in ipairs(view or {}) do
        local geo = v.geo
        local box = not geo and v.map and P.floors[v.map]
        if box and box[1] == inst then
            local u, w = ns.WorldToFloor(box, x, y)
            if u >= 0 and u <= 1 and w >= 0 and w <= 1 then
                first = first or f
                holds = holds + 1
            end
        elseif geo and geo[1] == inst then
            -- our own drawing: a floor whose drawn part holds the point, the nearest way wins
            local u, w = ns.GeoToFloor(geo, x, y)
            local e = v.extent or { 0, 0, 1, 1 }
            local m = 0.03
            local d = wayDistance(v, u, w) or math.huge
            -- a boss may stand past the drawn box (Kirtonos' balcony), so near its way counts too
            if (u >= e[1] - m and u <= e[3] + m and w >= e[2] - m and w <= e[4] + m) or d <= ns.LOC_NEAR_WAY then
                near[#near + 1] = { f = f, d = d }
            end
        end
    end
    if first then return first, holds == 1, z end
    if #near == 0 then return nil end
    table.sort(near, function(a, b) return a.d < b.d end)
    local pick, second = near[1], near[2]
    if not second or second.d - pick.d >= ns.LOC_SURE_GAP then return pick.f, true, z end
    -- the ways lie over each other here: the height may tell
    for _, c in ipairs(near) do
        if c.d - pick.d < ns.LOC_SURE_GAP then
            local tells = true
            for _, o in ipairs(near) do
                if o ~= c and o.d - pick.d < ns.LOC_SURE_GAP and not zTells(key, c.f, o.f, z) then tells = false end
            end
            if tells then return c.f, true, z end
        end
    end
    return pick.f, false, z
end

-- Whether the map of this dungeon can show the arrow here (the floors have boxes and the
-- player is in their instance), for the Map tab to start and stop the locator.
function ns.CanLocate(view)
    local P = data()
    local inst = instanceID()
    if not (P and inst) then return false end
    for _, v in ipairs(view or {}) do
        local box = v.geo or (v.map and P.floors[v.map])
        if box and box[1] == inst then return true end
    end
    return false
end

-- /gdj where: what the locator knows, for a report from the game.
function ns.LocateStatus()
    local lines = {}
    local inst = instanceID()
    local x, y = directPosition()
    lines[#lines + 1] = ("instance %s, game position %s"):format(tostring(inst), x and ("%.1f, %.1f"):format(x, y) or "none")
    local P = data()
    lines[#lines + 1] = ("anchors here: %s"):format(inst and P and P.anchors[inst] and "yes" or "no")
    if L.on then
        local ids = {}
        for i, id in ipairs(L.list) do
            local rd = L.readings[id]
            ids[#ids + 1] = (i == L.cur and "*" or "") .. id .. (rd and ("=%.0f"):format(rd.d) or "")
        end
        lines[#lines + 1] = "measuring: " .. table.concat(ids, " ")
        local bad = {}
        for id in pairs(L.bad or {}) do bad[#bad + 1] = id end
        if #bad > 0 then lines[#lines + 1] = "refused: " .. table.concat(bad, " ") end
    elseif inst and L.blind and L.blind[inst] and GetTime() < L.blind[inst] then
        lines[#lines + 1] = ("measuring: off (the game gives no distance here, again in %.0f s)"):format(L.blind[inst] - GetTime())
    else
        lines[#lines + 1] = "measuring: off (open the Map tab of this dungeon)"
    end
    if L.diag then
        local g = L.diag
        lines[#lines + 1] = ("game: distance %s, pin %s, top %s, outranked %d, misses %d"):format(
            g.d or "-", g.pin or "-", g.top or "-", g.outranked or 0, g.misses or 0)
    end
    local f = L.fix
    if f then
        lines[#lines + 1] = ("fix %.1f, %.1f, %.1f  miss %.1f yd from %d nodes, %.1f s ago"):format(f.x, f.y, f.z, f.res, f.n, GetTime() - f.t)
    end
    return lines
end
