-- Where the player stands inside a dungeon, for the arrow on our maps (the Map tab and the map on M).
-- WoW Forever gives an addon no position inside an instance (UnitPosition, the map position and the
-- distance to a tracked place are empty there), but its navigation mark still points at whatever is
-- tracked. So the locator tracks one flight master after another (D.pos.nodes: they stand outside and
-- their places in the world are known), reads where the mark is on the screen and works out the camera,
-- and with it the player, from those lines of sight (Sight.lua). The way of measuring and the care for
-- the player's own tracking are ForeverDungeonRoutes' (Locator.lua of 1.8.3 by Checkov23, GNU General
-- Public License 3.0, the licence of this repository).
--
-- It runs only while a map of ours shows the dungeon the player is in, never in a fight, and gives the
-- player's own tracking back when it stops. A client that closed the calls gets no arrow and no error.
-- Where the game does give UnitPosition, that is used instead.
local _, ns = ...

local function data() return ns.Data and ns.Data.pos end

ns.LOC = {
    BUDGET = 2,         -- milliseconds a frame for the solver
    MIN_SAMPLES = 6,    -- marks seen before a place is worked out
    ANCHORS = 24,       -- flight masters taken in turn
    FAR = 500,          -- yards a flight master must be away from the dungeon
    REFUSED = 0.5,      -- seconds after which a flight master the game did not take is left out
    NO_MARK = 0.8,      -- seconds to wait for the mark
    SILENT = 36,        -- so many in a row without a mark: the game shows none here
    NO_FIX = 30,        -- seconds of measuring without a place: it does not work here
    BLIND = 300,        -- seconds until the next try where it did not work
    AGAIN = 60,         -- the same where only no place came out: a player who runs all the time
    CLOSED_FROM = 16002, -- from this client on the game keeps the calls from addons (1.60.2 test client)
    BACK_OFF = 5,       -- seconds without measuring after the player tracked something else
    REST = 0.5,         -- seconds between two places while the player stands still
    FIX_AGE = 2,        -- seconds a place counts once the player moved
    VIEW_AGE = 2,       -- seconds a direction counts
    SPIN = math.rad(240), -- radians a second the camera turns at most; a faster mark was another's
    TURN = math.rad(60), AGREE = math.rad(30), VIEWS = 6,
}

local MapPinType = Enum and Enum.SuperTrackingMapPinType or {}
local TAXI, QUEST_OFFER = MapPinType.TaxiNode or 2, MapPinType.QuestOffer or 1
local TYPE = Enum and Enum.SuperTrackingType
    or { Quest = 0, UserWaypoint = 1, Content = 4, MapPin = 6, Vignette = 7 }

local secret, plain = ns.Game.Secret, ns.Game.Plain
local function number(v) return not secret(v) and type(v) == "number" and v == v end

-- Game calls, each optional on a client that lacks it.
local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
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

local function wrap(a) return (a + math.pi) % (2 * math.pi) - math.pi end

-- Whether the player moves; also when the game does not tell, since a place then cannot be trusted.
local function moving()
    local s = GetUnitSpeed and GetUnitSpeed("player")
    return not number(s) or s > 0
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

-- The state of the measuring, in memory only:
--   run    the session: inst, anchors, home, saved (the player's tracking), start (the same, unchanged),
--          cursor, current { id, at, frames, x, y }, samples (id -> sample), search, estimate, spent
--   fix    the last place { x, y, z, t, moved }; motion the filter it went through
--   view   the direction { yaw, at, history, turnYaw, turnAt }
--   blind  instance -> { t, why }: no measuring there before t
--   owed   a tracking still to give back; leftover a flight master of ours the game kept
local LO = { blind = {}, refused = {}, view = {}, setups = {}, wait = 0, silent = 0, frame = 1 / 60 }

local driver

-- Whether this client has what the measuring needs. A client that closed the calls to addons told us
-- so once (ns.db.sightClosed, its build number) and is not asked again.
local function build()
    local _, b = call(GetBuildInfo)
    return tostring(plain(b))
end

function ns.SightClosed()
    if not (C_SuperTrack and C_SuperTrack.SetSuperTrackedMapPin and C_SuperTrack.GetSuperTrackedMapPin
        and C_Navigation and C_Navigation.GetFrame) then
        return true
    end
    local version = select(4, call(GetBuildInfo))
    if number(version) and version >= ns.LOC.CLOSED_FROM then return true end
    return ns.db ~= nil and ns.db.sightClosed ~= nil and ns.db.sightClosed == build()
end

-- What the player tracks now, to give it back after a session; nil where something of it is hidden.
local function noteTracking()
    local st, s = C_SuperTrack, {}
    s.kind = call(st.GetHighestPrioritySuperTrackingType)
    s.pinType, s.pinID = call(st.GetSuperTrackedMapPin)
    s.quest = call(st.GetSuperTrackedQuestID)
    s.waypoint = call(st.IsSuperTrackingUserWaypoint)
    s.contentType, s.contentID = call(st.GetSuperTrackedContent)
    s.vignette = call(st.GetSuperTrackedVignette)
    for _, v in pairs(s) do
        if secret(v) then return nil end
    end
    if type(s.quest) == "number" and s.quest > 0 then
        s.watched = plain(call(C_QuestLog and C_QuestLog.GetQuestWatchType, s.quest)) ~= nil
    end
    return s
end

local TRACKED = { "kind", "pinType", "pinID", "quest", "waypoint", "contentType", "contentID", "vignette" }
local function sameTracking(a, b)
    if not (a and b) then return false end
    for _, k in ipairs(TRACKED) do
        if a[k] ~= b[k] then return false end
    end
    return true
end

local function forgetQuest(s)
    s.quest, s.watched = 0, nil
    if s.kind == TYPE.Quest then s.kind = nil end
end

-- What the game itself does with the tracking meanwhile, done to the noted one, since while we measure
-- the game sees a flight master tracked and does nothing: a new quest is tracked when nothing else is,
-- one handed in or no longer watched is let go.
local function upkeep(s, event, quest, tracked)
    if not number(quest) or quest <= 0 then return end
    if event == "QUEST_ACCEPTED" then
        if s.kind == TYPE.MapPin and s.pinType == QUEST_OFFER and s.pinID == quest then
            s.kind, s.pinType, s.pinID = nil, nil, nil
        end
        local any = s.kind ~= nil or s.waypoint == true or (type(s.quest) == "number" and s.quest > 0)
        if not any and call(QuestUtils_IsQuestWorldQuest, quest) ~= true
            and call(QuestUtils_IsQuestBonusObjective, quest) ~= true then
            s.kind, s.quest = TYPE.Quest, quest
            s.watched = plain(call(C_QuestLog and C_QuestLog.GetQuestWatchType, quest)) ~= nil
        end
    elseif s.quest == quest and (event == "QUEST_TURNED_IN" or tracked == false) then
        forgetQuest(s)
    end
end

local function ownAnchor(anchors, id)
    for _, a in ipairs(anchors or {}) do
        if a == id then return true end
    end
    return false
end

local function trackedPin()
    local kind, id = call(C_SuperTrack.GetSuperTrackedMapPin)
    return plain(kind), plain(id)
end

-- Gives the noted tracking back. A quest that left the log or is no longer watched is not tracked again.
local function restoreTracking(s, anchors)
    local st = C_SuperTrack
    if type(s.quest) == "number" and s.quest > 0 and C_QuestLog then
        if C_QuestLog.GetLogIndexForQuestID and plain(call(C_QuestLog.GetLogIndexForQuestID, s.quest)) == nil then
            forgetQuest(s)
        elseif s.watched and plain(call(C_QuestLog.GetQuestWatchType, s.quest)) == nil then
            forgetQuest(s)
        end
    end
    local pin = s.kind == TYPE.MapPin and s.pinType and s.pinID
    -- a guide that ended meanwhile took its waypoint away
    if s.waypoint and C_Map and C_Map.GetUserWaypoint and call(C_Map.GetUserWaypoint) == nil then
        s.waypoint = false
        if s.kind == TYPE.UserWaypoint then s.kind = nil end
    end
    -- our flight master goes first, should the game keep a map pin beside a quest or a waypoint
    if not pin and trackedPin() == TAXI then call(st.ClearSuperTrackedMapPin) end
    if pin then
        call(st.SetSuperTrackedMapPin, s.pinType, s.pinID)
    elseif s.waypoint and (s.kind == TYPE.UserWaypoint or s.kind == nil) then
        call(st.SetSuperTrackedUserWaypoint, true)
    elseif s.kind == TYPE.Content and s.contentType and s.contentID then
        call(st.SetSuperTrackedContent, s.contentType, s.contentID)
    elseif s.kind == TYPE.Vignette and s.vignette then
        call(st.SetSuperTrackedVignette, s.vignette)
    elseif type(s.quest) == "number" and s.quest > 0 then
        call(st.SetSuperTrackedQuestID, s.quest)
    end
    -- one of ours the game kept all the same is not the player's choice at the next session
    local kind, id = trackedPin()
    LO.leftover = nil
    if kind == TAXI and ownAnchor(anchors, id) and not (pin and s.pinType == TAXI and s.pinID == id) then
        LO.leftover = id
    end
end

-- The game's own mark on the screen, hidden while it jumps from one flight master to the next.
local MARK_ALPHA = { Occluded = 0.6, InRange = 1 }
local function showMarker(on)
    if (LO.markHidden or false) == not on then return end
    local states, mark = Enum and Enum.NavigationState, SuperTrackedFrame
    if not (states and mark and mark.SetTargetAlphaForState) then return end
    for name, alpha in pairs(MARK_ALPHA) do
        if states[name] then call(mark.SetTargetAlphaForState, mark, states[name], on and alpha or 0) end
    end
    LO.markHidden = not on
end

-- Each change of the tracking makes the game's quest log beside the world map close an open quest, so
-- while one is open there nothing is changed, also not given back.
local function questOpen()
    local d = QuestMapFrame and QuestMapFrame.DetailsFrame
    return (WorldMapFrame and WorldMapFrame:IsShown() and d and d.IsShown and d:IsShown()) or false
end

local function giveBack()
    local o = LO.owed
    if not o then return end
    LO.owed = nil
    restoreTracking(o.saved, o.anchors)
    showMarker(true)
end

-- Ends the session. keep: what is tracked now is the player's new choice and stays. now: give the
-- tracking back at once, whatever is open (leaving the world).
local function finish(keep, now)
    local r = LO.run
    LO.run = nil
    if r and not keep then LO.owed = { saved = r.saved, anchors = r.anchors, key = noteTracking() } end
    if r and keep then showMarker(true) end
    if LO.owed and (now or not questOpen()) then giveBack() end
    if driver and not LO.owed then driver:Rest() end
end

-- Whether what is tracked is the flight master we asked for last (or the one before it, when the game
-- refused; any other one is the player's click on the world map), or still exactly what was tracked when the session began (a
-- flight master the game refused). Else the player or another addon chose something: that stays.
local function stillOurs(r)
    local kind, id = trackedPin()
    if kind == TAXI and id and (id == r.asked or id == r.before) then return true end
    if sameTracking(noteTracking(), r.start) then return true end
    LO.wait = GetTime() + ns.LOC.BACK_OFF
    finish(true)
    return false
end

-- It does not work in this instance: no measuring there for a while, and the setting says so.
local function blind(why, inst)
    local r = LO.run
    LO.blind[inst or (r and r.inst) or 0] = { t = GetTime() + (why == "nofix" and ns.LOC.AGAIN or ns.LOC.BLIND), why = why }
    finish()
    -- no place this time may be another one the next; the rest is the client's word
    if ns.OnBlind and why ~= "nofix" and why ~= "error" then ns.OnBlind(why) end
end

-- The box of an instance in the world (every floor of its maps), and the flight masters to look at from
-- there: known to the player's side, far enough, the nearest of each direction first.
local function setup(inst)
    local P = data()
    local faction = plain(call(UnitFactionGroup, "player"))
    local side = faction == "Alliance" and 1 or faction == "Horde" and 2 or 3
    local key = inst .. ":" .. side
    if LO.setups[key] then return LO.setups[key] end
    local h = { minX = math.huge, minY = math.huge, maxX = -math.huge, maxY = -math.huge, tall = 1600, z = 0 }
    local function add(x, y)
        h.minX, h.maxX = math.min(h.minX, x), math.max(h.maxX, x)
        h.minY, h.maxY = math.min(h.minY, y), math.max(h.maxY, y)
    end
    for _, b in pairs(P.floors) do
        if b[1] == inst then add(b[2], b[4]) add(b[3], b[5]) end
    end
    for _, m in pairs(ns.Data.map or {}) do
        for _, g in pairs(type(m) == "table" and m.geo or {}) do
            local det = g[2] * g[6] - g[3] * g[5]
            if g[1] == inst and det ~= 0 then
                for i = 0, 3 do
                    local u, w = i % 2 - g[4], math.floor(i / 2) - g[7]
                    add((u * g[6] - g[3] * w) / det, (g[2] * w - u * g[5]) / det)
                end
            end
        end
    end
    if h.minX == math.huge then return nil end
    h.x, h.y = (h.minX + h.maxX) / 2, (h.minY + h.maxY) / 2
    local list = {}
    for id, n in pairs(P.nodes) do
        if n[4] == 3 or side == 3 or n[4] == side then
            local dx = math.max(h.minX - n[1], 0, n[1] - h.maxX)
            local dy = math.max(h.minY - n[2], 0, n[2] - h.maxY)
            if dx * dx + dy * dy >= ns.LOC.FAR ^ 2 then
                list[#list + 1] = { id = id, d = (n[1] - h.x) ^ 2 + (n[2] - h.y) ^ 2 }
            end
        end
    end
    table.sort(list, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.id < b.id end)
    local anchors, sector, taken = {}, {}, {}
    for _, e in ipairs(list) do
        local n = P.nodes[e.id]
        local s = math.floor((math.atan2(n[2] - h.y, n[1] - h.x) + math.pi) / (2 * math.pi) * 16) % 16
        if not sector[s] then
            sector[s], taken[e.id] = true, true
            anchors[#anchors + 1] = e.id
        end
    end
    for _, e in ipairs(list) do
        if #anchors >= ns.LOC.ANCHORS then break end
        if not taken[e.id] then anchors[#anchors + 1] = e.id end
    end
    LO.setups[key] = { anchors = anchors, home = h }
    return LO.setups[key]
end

-- The next flight master in turn.
local function switch(r, t)
    if not stillOurs(r) then return end
    for _ = 1, #r.anchors do
        r.cursor = r.cursor % #r.anchors + 1
        local id = r.anchors[r.cursor]
        if not LO.refused[id] then
            local kind, now = trackedPin()
            r.before, r.asked = kind == TAXI and now or nil, id
            r.current = { id = id, at = t, frames = 0 }
            call(C_SuperTrack.SetSuperTrackedMapPin, TAXI, id)
            return
        end
    end
    LO.refused = {}
    blind("refused")
end

-- The direction of a new place: a big turn counts only when a second one agrees and most of the last
-- ones do, since the same marks can now and then be read the wrong way round.
local function noteView(yaw, t)
    local v, C = LO.view, ns.LOC
    yaw = wrap(yaw)
    v.history = v.history or {}
    table.insert(v.history, { yaw = yaw, at = t })
    while #v.history > C.VIEWS or (v.history[1] and t - v.history[1].at > C.VIEW_AGE) do table.remove(v.history, 1) end
    local off = v.yaw and wrap(yaw - v.yaw)
    if off and math.abs(off) > C.TURN then
        local agree = 0
        for _, s in ipairs(v.history) do
            if math.abs(wrap(s.yaw - yaw)) <= C.AGREE then agree = agree + 1 end
        end
        if not (v.turnYaw and t - v.turnAt <= C.VIEW_AGE and math.abs(wrap(yaw - v.turnYaw)) <= C.AGREE
            and agree * 2 > #v.history) then
            v.turnYaw, v.turnAt, v.at = yaw, t, t
            return
        end
    elseif off and t - v.at < C.VIEW_AGE then
        yaw = wrap(v.yaw + off * 0.6)
    end
    v.yaw, v.at, v.turnYaw, v.turnAt = yaw, t, nil, nil
end

-- One frame of the solver, and what to do with its answer.
local function think(r, t)
    local search = r.search
    if not search then return end
    local x, y, z, yaw, pitch, miss, count = ns.SightView.Step(search, ns.LOC.BUDGET)
    if not search.done then return end
    r.search, r.solvedAt = nil, t
    if search.error then
        blind("error")
        if geterrorhandler then geterrorhandler()(search.error) end
        return
    end
    if not x or (LO.moving and t - search.newest > 0.8) then return end
    local pose, sure = LO.motion:Accept({ x = x, y = y, z = z, yaw = yaw, pitch = pitch, residual = miss,
        count = count, zoom = search.zoom }, t)
    noteView(yaw, t)
    if sure == true then
        LO.fix = { x = pose.x, y = pose.y, z = pose.z, t = t, miss = miss, n = count }
        r.estimate = { pose.x, pose.y, pose.z, pose.yaw, pose.pitch }
        r.spent = 0
        if not LO.moving then r.rest = t + ns.LOC.REST end
    end
end

-- One frame of a session: read the mark of the flight master tracked now, then track the next one.
local function step(r, t, elapsed)
    local C = ns.LOC
    think(r, t)
    if LO.run ~= r then return end
    if r.rest then
        if t < r.rest and not LO.moving then return end
        r.rest, r.samples, r.current = nil, {}, nil
    end
    r.spent = r.spent + elapsed
    if r.spent > C.NO_FIX then blind("nofix") return end
    local cur = r.current
    if not cur then switch(r, t) return end
    cur.frames = cur.frames + 1
    local kind, id = trackedPin()
    if not (kind == TAXI and id == cur.id) then
        if t - cur.at >= C.REFUSED and stillOurs(r) then
            LO.refused[cur.id] = true
            switch(r, t)
        end
        return
    end
    local g = ns.SightView.Geometry()
    if g == false then blind("secret") return end
    if not g then
        if t - cur.at >= C.NO_MARK then
            LO.silent = LO.silent + 1
            if LO.silent >= C.SILENT then
                LO.silent = 0
                blind("nomark")
            else
                switch(r, t)
            end
        end
        return
    end
    local nav = call(C_Navigation.GetFrame)
    local x, y = call(nav and nav.GetCenter, nav)
    if secret(x) or secret(y) then blind("secret") return end
    if number(x) and number(y) and plain(call(C_Navigation.HasValidScreenPosition)) ~= false then
        if not LO.moving and cur.x and (math.abs(x - cur.x) > 3 or math.abs(y - cur.y) > 3) then
            r.samples, r.search, cur.frames = {}, nil, 1 -- the camera turned: what was seen before is old
        end
        -- how fast the camera turns, from one mark in two frames: without it a walk looks like a turn.
        -- With a place known the camera's tilt counts too, which the mark's place on the screen alone bends
        local n, e = data().nodes[cur.id], r.estimate
        local seen = { x = n[1], y = n[2], z = n[3], zoom = g.zoom,
            right = (x * g.markerScale - g.cx) / g.focal, up = (y * g.markerScale - g.cy) / g.focal }
        local across = e and ns.SightSolver.YawAt(seen, e[1], e[2], e[3], e[5], e[4]) or math.atan(seen.right)
        if cur.across and cur.exact == (e ~= nil) and t > cur.readAt then
            local rate = wrap(across - cur.across) / (t - cur.readAt)
            if math.abs(rate) <= C.SPIN then
                -- the frames since the last pair, between two marks, turned about as fast
                LO.view.turned = (LO.view.turned or 0) + rate * (t - math.max(LO.view.turnedAt or 0, t - 0.2))
                LO.view.turnedAt, cur.paired = t, true
            end
        end
        cur.exact = e ~= nil
        cur.across, cur.readAt = across, t
        cur.x, cur.y = x, y
        if cur.frames >= 2 then
            local zoom = plain(call(GetCameraZoom)) or 0
            if r.zoom and math.abs(zoom - r.zoom) > 0.1 then r.samples, r.search = {}, nil end
            r.zoom = zoom
            r.samples[cur.id] = { id = cur.id, x = x, y = y, xw = n[1], yw = n[2], zw = n[3], zoom = zoom, t = t,
                turned = cur.paired and LO.view.turned or nil,
                kind = plain(call(C_Navigation.WasClampedToScreen)) == true and "side" or "free" }
            LO.silent = 0
        end
    end
    -- a mark that was still the last flight master's in the first frame gives its pair one or two later
    if cur.frames < 2 or (not cur.paired and cur.frames < 4) then return end
    -- the marks of the last moment only; longer where the frames are slow, or there were never enough
    local oldest, list = t - math.max(LO.moving and 0.5 or 1.2, 15 * LO.frame), {}
    for _, s in pairs(r.samples) do
        if s.t >= oldest then list[#list + 1] = s end
    end
    if #list >= C.MIN_SAMPLES and not r.search and t - r.solvedAt >= 0.1 then
        table.sort(list, function(a, b) return a.id < b.id end)
        local e = r.estimate
        if e then
            e.vx, e.vy, e.at = LO.motion:Velocity()
        end
        r.search = ns.SightView.Start(list, g, r.home, e)
        if r.search then
            r.search.zoom, r.search.newest = list[1].zoom, 0
            for _, s in ipairs(list) do r.search.newest = math.max(r.search.newest, s.t) end
        end
    end
    switch(r, t)
end

local function setMoving(on, t)
    if LO.moving == on then return end
    LO.moving = on
    if LO.motion then LO.motion:SetMoving(on, t) end
end

local function onUpdate(_, elapsed)
    local t = GetTime()
    if LO.owed and not questOpen() then giveBack() end
    local r = LO.run
    if not r then
        if not LO.owed then driver:Rest() end
        return
    end
    elapsed = number(elapsed) and math.min(elapsed, 0.2) or 1 / 60
    LO.frame = LO.frame + 0.1 * (elapsed - LO.frame)
    setMoving(moving(), t)
    if LO.moving and LO.fix then LO.fix.moved = true end
    -- a tooltip follows what is tracked, so none flickers because of us
    if questOpen() or (GameTooltip and GameTooltip.IsShown and GameTooltip:IsShown()) then return end
    step(r, t, elapsed)
end

local function onEvent(_, event, a, b)
    if event == "SUPER_TRACKING_CHANGED" then
        if LO.run then
            stillOurs(LO.run)
        elseif LO.owed and not sameTracking(noteTracking(), LO.owed.key) then
            LO.owed = nil -- chosen anew meanwhile: that stays
            showMarker(true)
            driver:Rest()
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        finish(false, true)
    elseif event == "PLAYER_LEAVING_WORLD" or event == "PLAYER_LOGOUT" then
        finish(false, true)
        LO.fix, LO.motion, LO.view = nil, nil, {}
    elseif event == "ADDON_ACTION_FORBIDDEN" or event == "ADDON_ACTION_BLOCKED" then
        -- the game closed one of the calls to addons: never again on this build of it
        if plain(a) == "Gulli-DungeonPrep" and type(plain(b)) == "string" and LO.run
            and (b:find("Navigation") or b:find("SuperTrack") or b:find("UNKNOWN")) then
            if ns.db then ns.db.sightClosed = build() end
            blind("closed")
        end
    else
        local s = LO.run and LO.run.saved or LO.owed and LO.owed.saved
        if s then upkeep(s, event, a, b) end
    end
end

-- The one frame of the measuring: built at the first session, it hears and runs only during one.
local EVENTS = { "SUPER_TRACKING_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_LEAVING_WORLD", "PLAYER_LOGOUT",
    "ADDON_ACTION_FORBIDDEN", "ADDON_ACTION_BLOCKED", "QUEST_ACCEPTED", "QUEST_WATCH_LIST_CHANGED", "QUEST_TURNED_IN" }
local function wake()
    if not driver then
        driver = CreateFrame("Frame")
        rawset(driver, "Rest", function(self)
            self:UnregisterAllEvents()
            self:SetScript("OnUpdate", nil)
        end)
        driver:SetScript("OnEvent", onEvent)
    end
    for _, e in ipairs(EVENTS) do driver:RegisterEvent(e) end
    driver:SetScript("OnUpdate", onUpdate)
end

local function trackingBack()
    if LO.run or LO.owed then finish(false, true) end
end

-- Starts measuring in an instance, or goes on. False while it cannot.
local function start(inst, t)
    if LO.run and LO.run.inst == inst then return true end
    if LO.run then finish() end
    if t < LO.wait or ns.Game.InCombat() or ns.paused or LO.owed or questOpen() then return false end
    if ns.SightClosed() or plain(call(UnitIsDeadOrGhost, "player")) ~= false then return false end
    local b = LO.blind[inst]
    if b and t < b.t then return false end
    local s = setup(inst)
    if not s or #s.anchors < ns.LOC.MIN_SAMPLES then return false end
    local saved = noteTracking()
    if not saved then
        LO.wait = t + ns.LOC.BACK_OFF
        return false
    end
    if LO.leftover and saved.kind == TYPE.MapPin and saved.pinType == TAXI and saved.pinID == LO.leftover then
        saved.kind, saved.pinType, saved.pinID = nil, nil, nil
    end
    LO.leftover = nil
    -- a module that is about to note or change what the player tracks calls this first (Gathering), so
    -- it never takes a flight master of ours for the player's choice
    GulliHUD = GulliHUD or {}
    GulliHUD.trackingBack = trackingBack
    if LO.inst ~= inst then LO.fix, LO.motion, LO.view = nil, nil, {} end
    LO.inst, LO.moving = inst, moving()
    LO.motion = ns.SightFilter:New()
    LO.motion.moving = LO.moving
    LO.run = { inst = inst, anchors = s.anchors, home = s.home, saved = saved, start = noteTracking(),
        samples = {}, cursor = 0, solvedAt = 0, spent = 0 }
    showMarker(false)
    wake()
    return true
end

-- Ends the measuring: no map of ours shows the player any more. The place is forgotten, since nobody
-- watches from here on whether the player walks away from it.
function ns.LocateStop()
    if LO.run or LO.owed then finish() end
    LO.fix, LO.motion, LO.view = nil, nil, {}
end

-- The last place while it can be trusted: as long as the player stands where it was found, else for
-- ns.LOC.FIX_AGE seconds, moved along the way they walk.
function ns.LastPlace(t)
    local f = LO.fix
    if not f or LO.inst ~= instanceID() then return nil end
    t = t or GetTime()
    if moving() then f.moved = true end
    if f.moved and t - f.t > ns.LOC.FIX_AGE then return nil end
    local x, y, z = LO.motion:Predict(t)
    if not x then x, y, z = f.x, f.y, f.z end
    return x, y, z
end

-- Where the player is now: world x, y, z, the direction (radians from north toward west) or nil, and
-- how it was found ("game" or "measured"); nil when it is not known.
function ns.PlayerWorld(t)
    local x, y, z = directPosition()
    if x then
        ns.LocateStop()
        return x, y, z, facing(), "game"
    end
    local inst = instanceID()
    if not inst then ns.LocateStop() return nil end
    start(inst, t)
    x, y, z = ns.LastPlace(t)
    if not x then return nil end
    -- the direction the camera looks: the way the character runs
    local v = LO.view
    local look = v.yaw and (not LO.fix.moved or t - v.at <= ns.LOC.VIEW_AGE) and v.yaw or nil
    return x, y, z, facing() or look, "measured"
end

-- The player on a floor of a dungeon's map: the point on its frame (0..1) and the direction, when the
-- player is in that floor's instance and inside its frame.
function ns.PlayerOnFloor(v, t)
    local P = data()
    local geo = P and v and v.geo
    local box = geo or (P and v and v.map and P.floors[v.map])
    if not box then return nil end
    if instanceID() ~= box[1] then return nil end
    local x, y, _, face, how = ns.PlayerWorld(t)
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
local function spanOf(key, f)
    local all = ns.db and ns.db.floorZ
    local spans = type(all) == "table" and all[key]
    local span = type(spans) == "table" and spans[f]
    if type(span) == "table" and number(span[1]) and number(span[2]) then return span end
end

function ns.NoteFloorZ(key, f, z)
    if not (key and f and type(z) == "number" and ns.db) then return end
    if type(ns.db.floorZ) ~= "table" then ns.db.floorZ = {} end
    local all = ns.db.floorZ
    if type(all[key]) ~= "table" then all[key] = {} end
    local span = spanOf(key, f)
    if span then
        span[1], span[2] = math.min(span[1], z), math.max(span[2], z)
    else
        all[key][f] = { z, z }
    end
end

-- Whether height z tells floor a from floor b: z lies in a's learned span (widened by
-- ns.LOC_Z_PAD) and not in b's, and the two spans stand ns.LOC_Z_APART apart.
local function zTells(key, a, b, z)
    local sa, sb = spanOf(key, a), spanOf(key, b)
    if not (sa and sb and number(z)) then return false end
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
    if not x then x, y, z = ns.LastPlace() end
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

-- Why there is no arrow, for the setting: "closed" (this client keeps the calls from addons) or "blind"
-- (it did not work in the dungeon the player is in); nil while nothing speaks against it.
function ns.LocateWhy()
    if ns.SightClosed() then return "closed" end
    local b = LO.blind[instanceID() or 0]
    if b and GetTime() < b.t then return b.why == "closed" and "closed" or "blind", b.why end
end

-- /gdj where: what the locator knows, for a report from the game.
function ns.LocateStatus()
    local lines, t = {}, GetTime()
    local inst = instanceID()
    local x, y = directPosition()
    lines[#lines + 1] = ("instance %s, game position %s"):format(tostring(inst), x and ("%.1f, %.1f"):format(x, y) or "none")
    local why, detail = ns.LocateWhy()
    local r = LO.run
    if r then
        local seen, refused = 0, 0
        for _ in pairs(r.samples) do seen = seen + 1 end
        for _ in pairs(LO.refused) do refused = refused + 1 end
        lines[#lines + 1] = ("measuring: %d flight masters, %d seen, %d refused, tracking %s, zoom %s, no mark %d"):format(
            #r.anchors, seen, refused, tostring(r.current and r.current.id), tostring(r.zoom), LO.silent)
    elseif why then
        lines[#lines + 1] = ("measuring: off (%s%s)"):format(why, detail and ", " .. detail or "")
    else
        lines[#lines + 1] = "measuring: off (open the map of this dungeon)"
    end
    if LO.fix then
        local f = LO.fix
        lines[#lines + 1] = ("place %.1f, %.1f, %.1f from %d marks, miss %.2f px, %.1f s ago"):format(
            f.x, f.y, f.z, f.n, f.miss, t - f.t)
    end
    return lines
end
