-- Where to stand for the areas of Explore Azeroth that are still dark, and a guide that pins
-- them one by one. The spots come from ExploreAzerothForever (ExploreData.lua); the game says
-- which areas are done. It only reads the game and sets map pins.
local _, ns = ...
local L = ns.L

local function safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return unpack(r, 2, table.maxn(r))
end

-- The data is built at the first look (a challenge page, the guide), never at load.
local data
function ns.ExploreData()
    if data == nil then
        data = (ns.ExploreDataLoad and safe(ns.ExploreDataLoad)) or false
    end
    return data or nil
end

-- Whether a zone achievement has spots.
function ns.ExploreHas(ach)
    local d = ns.ExploreData()
    return d ~= nil and ach ~= nil and d.zones[ach] ~= nil
end

local function fmt(v) return string.format("%.1f", v) end

-- "51.2, 42.0"
function ns.ExploreCoords(s)
    if not (s and s.x and s.y) then return nil end
    return fmt(s.x) .. ", " .. fmt(s.y)
end

-- The areas of a zone achievement still dark: { name, map, x, y, cid, ach }, x and y in map
-- percent (nil for an area only inside a building, such as the Undercity), and the zone's map.
function ns.ExploreSpots(ach)
    local d = ns.ExploreData()
    local map = d and ach and d.zones[ach]
    if not map then return nil end
    local out = {}
    for i = 1, tonumber((safe(GetAchievementNumCriteria, ach))) or 0 do
        local text, _, done, _, _, _, _, _, _, cid = safe(GetAchievementCriteriaInfo, ach, i)
        if done ~= true then
            local s = cid and d.spots[cid]
            out[#out + 1] = { name = type(text) == "string" and text or "", map = map, ach = ach, cid = cid,
                              x = s and s[2], y = s and s[3] }
        end
    end
    return out, map
end

-- Where the player stands on that map, in percent; nil off it.
local function here(map)
    local M = C_Map
    local pos = M and safe(M.GetPlayerMapPosition, map, "player")
    if type(pos) ~= "table" or type(pos.GetXY) ~= "function" then return nil end
    local x, y = pos:GetXY()
    if type(x) ~= "number" or type(y) ~= "number" or (x == 0 and y == 0) then return nil end
    return x * 100, y * 100
end

-- The dark area to go to next: the nearest to the player when they are in the zone, else to
-- (fx, fy), the spot the guide pinned before; else the first in the game's order.
function ns.ExploreNext(ach, fx, fy)
    local spots, map = ns.ExploreSpots(ach)
    if not spots then return nil end
    local px, py = here(map)
    if px then fx, fy = px, py end
    local best, bestD
    for _, s in ipairs(spots) do
        if s.x then
            local dd = fx and ((s.x - fx) ^ 2 + (s.y - fy) ^ 2) or 0
            if not best or dd < bestD then best, bestD = s, dd end
        end
    end
    return best
end

-- The zone achievement of the map the player is on (or of the zone above it).
function ns.ExploreHere()
    local d, M = ns.ExploreData(), C_Map
    if not (d and M) then return nil end
    local byMap = {}
    for ach, map in pairs(d.zones) do byMap[map] = ach end
    local map = safe(M.GetBestMapForUnit, "player")
    for _ = 1, 6 do
        if not map then return nil end
        if byMap[map] then return byMap[map] end
        local info = safe(M.GetMapInfo, map)
        map = type(info) == "table" and info.parentMapID or nil
    end
end

local function unpin()
    if ns.exploreTomTom and TomTom and TomTom.RemoveWaypoint then pcall(TomTom.RemoveWaypoint, TomTom, ns.exploreTomTom) end
    ns.exploreTomTom = nil
    -- only while it is still ours: a waypoint the player set since stays
    local p = ns.explorePinned
    ns.explorePinned = nil
    if p then ns.Game.ClearWaypoint(p.map, p.x / 100, p.y / 100) end
end

local function pin(s)
    unpin()
    local M = C_Map
    if M and M.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        local ok = pcall(M.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(s.map, s.x / 100, s.y / 100))
        ns.explorePinned = ok and s or nil
        if ok and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
            pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
        end
    end
    if TomTom and TomTom.AddWaypoint then
        local ok, uid = pcall(TomTom.AddWaypoint, TomTom, s.map, s.x / 100, s.y / 100,
            { title = s.name, from = "Gulli-Legacy" })
        if ok then ns.exploreTomTom = uid end
    end
end

-- One guide leads at a time, whatever module it is of: GulliHUD.guide = { owner, stop }.
local function claim()
    GulliHUD = GulliHUD or {}
    local g = GulliHUD.guide
    if type(g) == "table" and g.owner ~= "Legacy" and type(g.stop) == "function" then pcall(g.stop) end
    GulliHUD.guide = { owner = "Legacy", stop = function() ns.ExploreStop() end }
end

-- Leads to the nearest dark area of a zone: the world map's waypoint (with its arrow on the
-- screen) and TomTom's when it is loaded. Returns the spot, or nil when nothing is left.
function ns.ExploreLead(ach)
    if ns.paused then return nil end
    local s = ns.ExploreNext(ach)
    if not s then return nil end
    claim()
    pin(s)
    ns.explore = s
    if ns.Refresh then ns.Refresh() end
    return s
end

function ns.ExploreStop()
    if GulliHUD and GulliHUD.guide and GulliHUD.guide.owner == "Legacy" then GulliHUD.guide = nil end
    unpin()
    ns.explore = nil
    if ns.Refresh then ns.Refresh() end
end

-- Whether the guide leads to this zone now.
function ns.ExploreLeads(ach) return ns.explore ~= nil and ns.explore.ach == ach end

-- After the game counts an area (CRITERIA_UPDATE, ACHIEVEMENT_EARNED): when the pinned one is
-- done, the next nearest of the zone is pinned; once the zone is all found, one line says so.
function ns.ExploreCheck()
    local s = ns.explore
    if not s or ns.paused then return end
    local spots = ns.ExploreSpots(s.ach) or {}
    for _, o in ipairs(spots) do
        if o.cid == s.cid then return end -- still dark
    end
    local nxt = ns.ExploreNext(s.ach, s.x, s.y)
    if nxt then
        pin(nxt)
        ns.explore = nxt
        if ns.Refresh then ns.Refresh() end
        return
    end
    local name = select(2, safe(GetAchievementInfo, s.ach))
    local text = L.EXPLORE_DONE:format(type(name) == "string" and name or "")
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(ns.Skin.Hex(ns.Skin.GOLD) .. "Legacy:|r " .. text) end
    if GulliToolkit and GulliToolkit.Notify then GulliToolkit.Notify("Legacy", text) end
    ns.ExploreStop()
end

-- /glg explore: lead in the zone the player is in, and say where to.
function ns.ExploreSlash()
    local say = function(t)
        if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(ns.Skin.Hex(ns.Skin.GOLD) .. "Legacy:|r " .. t) end
    end
    local ach = ns.ExploreHere()
    local s = ach and ns.ExploreLead(ach)
    if s then say(L.EXPLORE_TO:format(s.name, ns.ExploreCoords(s))) else say(L.EXPLORE_NONE) end
end
