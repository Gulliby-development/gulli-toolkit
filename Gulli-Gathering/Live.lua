local _, ns = ...

-- What stands at a known place right now. Taken from NodeRadar 3.25.1 (Scanner.lua, Core.lua), Copyright (C) 2026 ThPi,
-- GPL-3.0-or-later; changed by us: only the census of the known places is left (the client hides the names), what
-- stands is kept per place, and the reasons to wait are ours.
-- The game's own finder (Find Herbs, Find Minerals) puts dots on the minimap. LiveMap.lua asks the minimap whether
-- there is a dot at a spot; the answer is only yes or no, so the places we know are asked: one square over a group of
-- them read empty clears them all, one that reads something is halved, down to the single place. A reading moves the
-- minimap under the resting cursor for a frame, so it waits while the cursor is busy, and it is off until the player
-- switches it on. Nothing of it runs in a fight.

local G, R, M = ns.Game, ns.Routes, ns.LiveMap
local isSecret = G.Secret
local abs, max, min, floor, sqrt, huge = math.abs, math.max, math.min, math.floor, math.sqrt, math.huge

-- the client shows nodes this far away, in yards
ns.LIVE_RANGE = 190
-- the side of the square a reading answers for, in pixels, and the one of a map shrunk as far as it goes
local NODE_PX, SMALLEST_PX, SEARCH_MAX_PX = 16, 21, 1400
-- how much of the minimap's radius counts as in sight, and the room round a square
local MAP_EDGE, EDGE_MARGIN = 0.97, 0.1
-- places this close are one site, one node; a site's own square reaches this far each way, less where a neighbour is
-- closer: a place lies where a gatherer stood, a few yards from the node
local SITE_JOIN, LEAF_HALF, LEAF_MIN = 8, 8, 4
-- how far from a waypoint or from what was just gathered nothing is asked
local SAME_NODE, GATHERED_SECONDS = 15, 20
-- near the rim the client draws nodes late: a site read empty there is asked again once the player came closer
local RIM, RIM_RETRY, RIM_CLOSER = 150, 2, 8
-- from here on an empty spot takes nothing away; closer, two empty readings this far apart do
local FAR_READ, EMPTY_AGAIN = 100, 2
-- seconds between two checks of everything in reach, between two of what came into sight, and after a broken one
local CHECK, SIGHT_GAP, RETRY = 5, 2, 1
-- what nobody confirmed for so long is not known any more
local EXPIRE = 60
-- a place read empty twice counts as empty for so long after the last such reading
local BARE_KEEP = 120
local LOOK, TRIES, FREE_FRAMES = 0.25, 3, 3
-- after a change of the finder and after a loading screen the map needs a moment
local FINDER_SETTLE, WORLD_SETTLE = 0.5, 5

-- What we know -------------------------------------------------------------------------------------------

-- place -> { stands, at = last confirmed, lead = the first place of its site, empty = first empty reading,
-- seen = the look it was in reach, rim = how far it was when it read empty, none = first empty reading of a place where
-- nothing stands, bare = the last one after a second }
local known = setmetatable({}, { __mode = "k" })
local standing, version = {}, 0
local bares = {} -- the places with `bare`
local proven = {} -- finder kind -> it has shown something: before that "empty" may only mean that nothing is read
local gathered = {}

local function rec(p)
    local k = known[p]
    if not k then k = {}; known[p] = k end
    return k
end
local function changed()
    version = version + 1
    if ns.Kit then ns.Kit.NearStale() end
    if ns.PinsChanged then ns.PinsChanged() end
    if ns.RefreshPanel then ns.RefreshPanel() end
end
local function drop(p)
    known[p].stands = nil
    for i = #standing, 1, -1 do if standing[i] == p then table.remove(standing, i) end end
end

-- Does something stand at a place now, as far as the last look says?
function ns.Grows(p)
    local k = known[p]
    return k ~= nil and k.stands == true
end
-- Did the last looks find nothing at a place: twice, from near by, not long ago. False is "not known", never "stands".
function ns.Bare(p)
    local k = known[p]
    return k ~= nil and k.bare ~= nil and not k.stands and GetTime() - k.bare < BARE_KEEP
end
-- The same for a stop of a loop, which may join several places.
function ns.StopGrows(stop)
    if not stop then return false end
    for _, p in ipairs(stop.places or {}) do if ns.Grows(p) then return true end end
    return stop.place ~= nil and ns.Grows(stop.place)
end
-- Goes up whenever what stands has changed.
function ns.LiveVersion() return version end
-- One place for each node that stands now; with `all` every place it may stand at.
function ns.Standing(all)
    local out = {}
    for _, p in ipairs(standing) do if all or known[p].lead then out[#out + 1] = p end end
    return out
end
local function forget()
    local any = #standing > 0
    for p in pairs(bares) do bares[p], known[p].bare, any = nil, nil, true end
    for _, k in pairs(known) do k.none = nil end
    if not any then return end
    for i = #standing, 1, -1 do known[standing[i]].stands = nil; standing[i] = nil end
    changed()
end
-- What was gathered does not stand any more, and its spot is left alone for a moment: the client is late.
function ns.LiveTaken(place)
    if not place.east then return end
    gathered[#gathered + 1] = { east = place.east, north = place.north, at = GetTime() }
    if #gathered > 10 then table.remove(gathered, 1) end
    local any
    for i = #standing, 1, -1 do
        local p = standing[i]
        if p.map == place.map and abs(p.east - place.east) <= SAME_NODE and abs(p.north - place.north) <= SAME_NODE then
            known[p].stands = nil
            table.remove(standing, i)
            any = true
        end
    end
    if any then changed() end
end
local function justGathered(east, north)
    for _, g in ipairs(gathered) do
        if GetTime() - g.at < GATHERED_SECONDS and abs(g.east - east) <= SAME_NODE and abs(g.north - north) <= SAME_NODE then
            return true
        end
    end
    return false
end

-- Where we are -------------------------------------------------------------------------------------------

local zone, viewRadius

local function position()
    if not (zone and viewRadius) then return nil end
    local north, west = UnitPosition("player")
    if type(north) ~= "number" or isSecret(north) or isSecret(west) then return nil end
    return -west, north, viewRadius
end
local function readRadius()
    local r = C_Minimap and C_Minimap.GetViewRadius and C_Minimap.GetViewRadius()
    if type(r) ~= "number" or isSecret(r) or r <= 0 then return nil end
    return r
end
local function yardsPerUnit(pixels, radius)
    return radius / (pixels / Minimap:GetEffectiveScale() / 2)
end

-- The routine: it asks for readings and waits by yielding -----------------------------------------------------

local awaiting, awaitingAt = {}, nil
local checkSoon, look = false, 0

local function readSoon(p, seconds)
    awaiting[p] = true
    awaitingAt = min(awaitingAt or huge, GetTime() + seconds)
end
-- Every place of the finder's kind in reach: each(place, distance).
local function near(each)
    local east, north, radius = position()
    if not east then return false end
    local reach = min(radius * MAP_EDGE, ns.LIVE_RANGE)
    for _, p in ipairs(R.Places(zone)) do
        local dx, dy = p.east - east, p.north - north
        if dx <= reach and dx >= -reach and dy <= reach and dy >= -reach and dx * dx + dy * dy <= reach * reach
            and ns.NODES[p.node][2] == ns.tracking then
            each(p, dx, dy)
        end
    end
    return true
end

-- The sites in reach that hold a node which shows; given `only`, those with one of these places.
local function buildSites(only)
    local east, north = position()
    local sites = {}
    if not near(function(p)
        local site
        for _, s in ipairs(sites) do
            if abs(s.east - p.east) <= SITE_JOIN and abs(s.north - p.north) <= SITE_JOIN then site = s; break end
        end
        if not site then
            site = { east = p.east, north = p.north, places = {} }
            sites[#sites + 1] = site
        end
        site.places[#site.places + 1] = p
    end) then return nil end
    local kept = {}
    for _, site in ipairs(sites) do
        local sumEast, sumNorth, wanted, asked = 0, 0, false, only == nil
        for _, p in ipairs(site.places) do
            sumEast, sumNorth = sumEast + p.east, sumNorth + p.north
            wanted = wanted or ns.Shows(p.node)
            asked = asked or only[p] == true
        end
        site.east, site.north = sumEast / #site.places, sumNorth / #site.places
        site.distance = sqrt((site.east - east) ^ 2 + (site.north - north) ^ 2)
        if wanted and asked and not justGathered(site.east, site.north) then kept[#kept + 1] = site end
    end
    for _, site in ipairs(kept) do
        local nearest = huge
        for _, other in ipairs(sites) do
            if other ~= site then
                nearest = min(nearest, max(abs(other.east - site.east), abs(other.north - site.north)))
            end
        end
        site.half = max(LEAF_MIN, min(LEAF_HALF, nearest / 2 * (1 - EDGE_MARGIN)))
    end
    return kept
end

local function hides(names)
    for _, name in ipairs(names) do if name == M.HIDDEN then return true end end
    return false
end
-- The names in a square, or nil when the reading did not count.
local function anythingIn(east, north, half)
    local _, _, radius = position()
    if not radius then return nil end
    return coroutine.yield("sample", min(SEARCH_MAX_PX, NODE_PX * radius / half), east, north)
end
-- The player's waypoint shows on the minimap too, and reads like a node.
local function onWaypoint(east, north)
    local point = C_Map and C_Map.GetUserWaypoint and C_Map.GetUserWaypoint()
    if type(point) ~= "table" or isSecret(point) or not point.position or point.uiMapID ~= zone then return false end
    local e, n = R.ToWorld(zone, point.position.x, point.position.y)
    return abs(e - east) <= SAME_NODE and abs(n - north) <= SAME_NODE
end
-- Something at the player reads like a node now and then, and a node right beside the player reads as nothing.
local function playerInside(site)
    local east, north = position()
    return not east or abs(east - site.east) <= site.half and abs(north - site.north) <= site.half
end

-- present[site] = true or false for every site that could be decided; whether every reading counted.
local function survey(sites, present)
    if #sites == 0 then return true end
    if #sites == 1 then
        local site = sites[1]
        local names = anythingIn(site.east, site.north, site.half)
        if not names then return false end
        local holds = hides(names) and not onWaypoint(site.east, site.north)
        if not playerInside(site) then present[site] = holds end
        return true
    end
    local e0, e1, n0, n1 = huge, -huge, huge, -huge
    for _, s in ipairs(sites) do
        e0, e1 = min(e0, s.east - s.half), max(e1, s.east + s.half)
        n0, n1 = min(n0, s.north - s.half), max(n1, s.north + s.half)
    end
    local _, _, radius = position()
    if not radius then return false end
    local half = max(e1 - e0, n1 - n0) / 2 * (1 + EDGE_MARGIN)
    if half <= NODE_PX * radius / SMALLEST_PX then
        local names = anythingIn((e0 + e1) / 2, (n0 + n1) / 2, half)
        if not names then return false end
        if not hides(names) then
            for _, s in ipairs(sites) do if not playerInside(s) then present[s] = false end end
            return true
        end
    end
    -- halved along the longer side
    local alongEast = e1 - e0 >= n1 - n0
    table.sort(sites, function(a, b)
        if alongEast then return a.east < b.east end
        return a.north < b.north
    end)
    local first, second = {}, {}
    for i, s in ipairs(sites) do
        local half2 = i <= floor(#sites / 2) and first or second
        half2[#half2 + 1] = s
    end
    local whole = survey(first, present)
    return survey(second, present) and whole
end

-- What a reading of a site means for its places; whether anything changed.
local function settle(site, holds)
    local lead, now, news = site.places[1], GetTime(), false
    if holds then
        proven[ns.tracking] = true
        for i, p in ipairs(site.places) do
            local k = rec(p)
            k.at, k.empty, k.rim, k.lead, k.none, k.bare = now, nil, nil, i == 1, nil, nil
            bares[p] = nil
            if not k.stands then
                k.stands, news = true, true
                standing[#standing + 1] = p
            end
        end
        return news
    end
    if site.distance >= RIM then
        rec(lead).rim = site.distance
        readSoon(lead, RIM_RETRY)
    end
    if site.distance >= FAR_READ then return false end
    for _, p in ipairs(site.places) do
        local k = rec(p)
        if not k.stands then
            if not proven[ns.tracking] then k.none = nil
            elseif not k.none or now - k.none > EXPIRE and not k.bare then
                k.none = now
                readSoon(lead, EMPTY_AGAIN)
            elseif k.bare or now - k.none >= EMPTY_AGAIN then
                news = news or not ns.Bare(p)
                k.bare, bares[p] = now, true
            end
        else
            if not k.empty then
                k.empty = now
                readSoon(lead, EMPTY_AGAIN)
            elseif now - k.empty >= EMPTY_AGAIN then
                drop(p)
                news = true
            else
                readSoon(lead, EMPTY_AGAIN)
            end
        end
    end
    return news
end
local function census(only)
    local sites = buildSites(only)
    if not sites then return false end
    local present, news = {}, false
    local whole = survey(sites, present)
    for site, holds in pairs(present) do news = settle(site, holds) or news end
    if news then changed() end
    return whole
end

-- The places that came into reach since the last look, and whether any place in reach is worth a reading.
local function comeIntoReach(sighted)
    look = look + 1
    local any = false
    near(function(p)
        local k = rec(p)
        if k.seen ~= look - 1 and ns.Shows(p.node) then sighted[#sighted + 1] = p end
        k.seen = look
        any = any or ns.Shows(p.node)
    end)
    return any
end
local function rimSites()
    local east, north = position()
    local only, later = {}, {}
    for p in pairs(awaiting) do
        local k = rec(p)
        local away = east and p.map == zone and sqrt((p.east - east) ^ 2 + (p.north - north) ^ 2) or huge
        if not k.rim or away <= k.rim - RIM_CLOSER then only[p], k.rim = true, nil
        elseif away <= ns.LIVE_RANGE then later[p] = true
        else k.rim = nil end
    end
    awaiting, awaitingAt = {}, nil
    for p in pairs(later) do readSoon(p, RIM_RETRY) end
    if next(only) then census(only) end
end
local function watch()
    local lastWhole, lastSight, sighted = -huge, -huge, {}
    while true do
        local now = GetTime()
        local worth = comeIntoReach(sighted)
        if not worth then checkSoon = false end
        if worth and (checkSoon or now >= lastWhole + CHECK) then
            checkSoon, sighted = false, {}
            local whole = census()
            lastWhole = GetTime() - (whole and 0 or CHECK - RETRY)
        elseif awaitingAt and now >= awaitingAt then
            rimSites()
        elseif #sighted > 0 and now - lastSight >= SIGHT_GAP then
            local only = {}
            for _, p in ipairs(sighted) do only[p] = true end
            sighted, lastSight = {}, now
            if not census(only) then lastWhole = min(lastWhole, GetTime() - CHECK + RETRY) end
        end
        coroutine.yield("wait", LOOK)
    end
end

-- Frame by frame: a reading is placed in one frame and read in the next -----------------------------------------

local routine, request
local phase, resumeAt, freeFrames, settledAt = "idle", 0, 0, 0
-- answers in a row the game hid altogether, and how many of them mean that it tells nothing any more
local refused, REFUSED_MAX = 0, 20

local function stop()
    routine, request, phase = nil, nil, "idle"
    awaiting, awaitingAt = {}, nil
end
local function start()
    stop()
    routine, resumeAt, freeFrames, checkSoon, refused = coroutine.create(watch), 0, 0, true, 0
end
-- The map goes home and stays there until the module starts anew; the hub's log gets the error, when there is one.
local function broken(err)
    stop()
    ns.liveBroken = true
    pcall(M.GoHome)
    local handler = err and geterrorhandler and geterrorhandler()
    if handler then handler(err) end
end
local function resume(names)
    local ok, kind, a, b, c = coroutine.resume(routine, names)
    if not ok then broken(kind)
    elseif kind == "wait" then request, resumeAt = nil, GetTime() + a
    else request = { pixels = a, east = b, north = c, tries = 0 } end
end
local function place(ahead)
    local east, north, radius = position()
    if not east then return false end
    local per = yardsPerUnit(request.pixels, radius)
    M.Place((request.east - east) / per, (request.north - north) / per, ahead)
    return true
end
-- The next reading at once while the cursor is free, so a burst takes a frame a reading; else the map goes home.
local function proceed(free)
    if request and free then
        local ready = M.Ready(request.pixels)
        if not ready then M.Resize(request.pixels) end
        if place(ready and 1 or 2) then
            phase = ready and "read" or "settle"
            return
        end
    end
    M.GoHome()
    phase = "idle"
end
local function failed()
    request.tries = request.tries + 1
    if request.tries >= TRIES then resume(nil) end
end
local function step(free)
    if not routine then return end
    freeFrames = free and freeFrames + 1 or 0
    if phase == "read" then
        local names, hidden = M.Read()
        refused = hidden and refused + 1 or names and 0 or refused
        if refused >= REFUSED_MAX then return broken() end
        if names and position() then resume(names) else failed() end
        return proceed(free)
    elseif phase == "prepared" then
        if free and place(2) then phase = "settle"; return end
        M.GoHome()
        phase = "idle"
        return failed()
    elseif phase == "settle" then
        -- after a change of size the first frame under the cursor reads nothing
        phase = "read"
        return
    end
    if GetTime() < settledAt then return end
    if not request then
        if GetTime() < resumeAt then return end
        resume()
        if not request then return end
    end
    if freeFrames < FREE_FRAMES then return end
    local ok, err = pcall(M.Prepare, request.pixels)
    if not ok then return broken(err) end
    phase = "prepared"
end

-- The cursor belongs to the player ----------------------------------------------------------------------------

local muted

local function samePixels(value, scale, other, otherScale)
    return type(value) == "number" and not isSecret(value) and abs(value * scale - other * otherScale) <= 1
end
-- A frame that takes no clicks and lies over the whole world only watches the cursor there.
local function watchesWorld(f)
    if not f.IsMouseClickEnabled then return false end
    local clicks = f:IsMouseClickEnabled()
    if isSecret(clicks) or clicks then return false end
    local scale, worldScale = f:GetEffectiveScale(), WorldFrame:GetEffectiveScale()
    if isSecret(scale) then return false end
    local x, y, w, h = f:GetRect()
    local wx, wy, ww, wh = WorldFrame:GetRect()
    return samePixels(x, scale, wx, worldScale) and samePixels(y, scale, wy, worldScale)
        and samePixels(w, scale, ww, worldScale) and samePixels(h, scale, wh, worldScale)
end
local function cursorBusy()
    if IsMouselooking() and not M.Pad() or IsMouseButtonDown() or SpellIsTargeting() or GetCursorInfo() then return true end
    local over = UnitExists("mouseover")
    if isSecret(over) or over then return true end
    local tip = GameTooltip:IsShown()
    if isSecret(tip) or tip and not muted then return true end
    local focus = GetMouseFoci()[1]
    if isSecret(focus) then return true end
    if focus == nil or focus == WorldFrame then return false end
    -- under the cursor the map is our own doing; in its place it is the player's
    if focus == Minimap then return not M.IsAway() end
    return not watchesWorld(focus)
end

-- A reading's own tooltip never shows: the client brings it up to a few frames late.
local function ofReading(data)
    if isSecret(data) then return true end
    if type(data) ~= "table" then return false end
    local kind = data.type
    return isSecret(kind) or kind == (Enum.TooltipDataType and Enum.TooltipDataType.MinimapMouseover)
end
local function mute(tip)
    if not muted then
        local alpha = tip:GetAlpha()
        muted = { alpha = not isSecret(alpha) and alpha or 1 }
    end
    tip:SetAlpha(0)
end
local function unmute(tip)
    if not muted then return end
    tip:SetAlpha(muted.alpha)
    muted = nil
end
-- A tooltip some frame of the interface brought up is the player's, whatever it says.
local function ownersTip(tip)
    local owner = tip:GetOwner()
    return owner ~= nil and not isSecret(owner) and owner ~= Minimap and owner ~= UIParent and owner ~= WorldFrame
end
-- Whether the tooltip on the screen came from a reading. One without any data (a plain text) counts only while the
-- reading may still be the reason.
local function tipOfReading(tip)
    if ownersTip(tip) then return false end
    local data = tip:GetTooltipData()
    if not isSecret(data) and data == nil then return M.JustRead() end
    return ofReading(data) and (M.JustRead() or not Minimap:IsMouseOver())
end
local hooked
local function hookTooltip()
    if hooked or not GameTooltip then return end
    hooked = true
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall then
        TooltipDataProcessor.AddTooltipPostCall(TooltipDataProcessor.AllTypes, function(tip, data)
            if tip ~= GameTooltip then return end
            if M.JustRead() and ofReading(data) and not ownersTip(tip) then mute(tip) else unmute(tip) end
        end)
    end
    GameTooltip:HookScript("OnHide", unmute)
    GameTooltip:HookScript("OnShow", function(tip)
        if M.JustRead() and tipOfReading(tip) then mute(tip) else unmute(tip) end
    end)
    GameTooltip:HookScript("OnUpdate", function(tip)
        if not muted then return end
        if tipOfReading(tip) then tip:SetAlpha(0) else unmute(tip) end
    end)
end

-- When it waits --------------------------------------------------------------------------------------------------

local NPC_WINDOWS = { "Merchant", "QuestGiver", "Gossip", "Banker", "MailInfo", "Auctioneer", "TradePartner" }
local function npcWindow()
    local types, manager = Enum.PlayerInteractionType, C_PlayerInteractionManager
    if not (types and manager and manager.IsInteractingWithNpcOfType) then return false end
    for _, name in ipairs(NPC_WINDOWS) do
        if types[name] and manager.IsInteractingWithNpcOfType(types[name]) == true then return true end
    end
    return false
end

-- Why nothing is looked for now: a key of the texts LIVE_<KEY>, or nil while it looks. The order is what the player
-- can do something about.
local worldAt = 0
function ns.LiveWaits()
    if not M.Available() then return "CLIENT" end
    if ns.liveBroken then return "BROKEN" end
    if not ns.tracking then return "FINDER" end
    if C_CVar and C_CVar.GetCVar("rotateMinimap") == "1" then return "ROTATE" end
    if ns.FarmOpen and ns.FarmOpen() then return "FARM" end
    if M.Pad() and not ns.LIVE_PAD then return "GAMEPAD" end
    if IsResting() then return "CITY" end
    if UnitIsDeadOrGhost("player") then return "MOMENT" end
    if G.InCombat() or UnitAffectingCombat("player") or UnitOnTaxi("player") == true or npcWindow()
        or EditModeManagerFrame and EditModeManagerFrame:IsShown() or GetTime() < worldAt + WORLD_SETTLE
        or not M.IsAway() and not Minimap:IsVisible() then return "MOMENT" end
    if not position() then return "PLACE" end
end

local frame
local function wanted() return ns.entered and not ns.paused and ns.db ~= nil and ns.db.live == true and M.Available() end

-- The minimap is ours only while it can be read, else it is the player's.
local function hold(want)
    if want and not M.IsHeld() then
        M.Hold()
        start()
    elseif not want and M.IsHeld() then
        if M.Release() then stop() end
    end
end
-- The map goes home at once: before the farm map takes it, a fight, the end. False when it may not move now.
function ns.LiveRest()
    hold(false)
    return not M.IsHeld()
end

local function slowLook()
    local map = ns.Here()
    if map ~= zone then
        zone = map
        forget()
    end
    viewRadius = readRadius()
    local now, any = GetTime(), false
    for i = #standing, 1, -1 do
        local k = known[standing[i]]
        if now - k.at >= EXPIRE or not ns.Shows(standing[i].node) then
            k.stands, any = nil, true
            table.remove(standing, i)
        end
    end
    for p in pairs(bares) do
        if not ns.Bare(p) then bares[p], known[p].bare, known[p].none, any = nil, nil, nil, true end
    end
    if any then changed() end
    hold(wanted() and ns.LiveWaits() == nil)
end

-- Starts or ends the watch: after entering the game, a setting, a pause.
function ns.LiveApply()
    if not wanted() then
        if not frame then return end
        ns.LiveRest()
        -- a map that may not move now is let go by the next look
        if not M.IsHeld() then frame:Hide() end
        return forget()
    end
    if not frame then
        frame = CreateFrame("Frame")
        frame:Hide()
        local wait = 0
        frame:SetScript("OnUpdate", function(self, elapsed)
            wait = wait - (elapsed or 0)
            if wait <= 0 then
                wait = LOOK
                if wanted() then slowLook() else ns.LiveApply() end
            end
            -- looked at every frame: the cursor's speed is measured from it
            local steady = M.CursorSteady()
            if not M.IsHeld() then return end
            M.Tick()
            step(steady and not cursorBusy())
        end)
        hookTooltip()
    end
    -- (a gamepad's cursor that did not reach the map will not reach it after the next fight either)
    if not M.Pad() then ns.liveBroken = nil end
    frame:Show()
end

function ns.LiveEvent(event)
    if event == "PLAYER_ENTERING_WORLD" then
        worldAt = GetTime()
        M.Leftover()
    elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_LOGOUT" then
        if frame then ns.LiveRest() end
    end
end
-- The finder shows another kind now: what the map shows is settled in a moment.
function ns.LiveFinder()
    settledAt, checkSoon = GetTime() + FINDER_SETTLE, true
end
