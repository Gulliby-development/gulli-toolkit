local _, ns = ...

-- A herb or a vein of what is gathered now comes into reach: a blue flash over it, a sound once for each node, and a
-- blue dot for as long as the game has it picked. What it is comes from the "softinteract" unit, the one thing the game
-- picks round the player; its settings belong to the light (Near.lua), or to the gamepad interface, which has them on.
-- Nothing here changes a setting.

local S, G = ns.Skin, ns.Game
local isSecret = G.Secret
local SOFT = "softinteract"
local HALO = "Interface\\AddOns\\Gulli-Gathering\\Art\\Halo"
local LOOK = 0.12
local KNOWN = 25        -- yards to a known place of the node for it to be the one (the game itself picks only what is near)
local DOT, WIDE = 20, 130 -- the dot and the flash at its widest, in pixels
local FLASH, LEAVE = 0.7, 0.3
local OFFSET_Y = -45    -- from the nameplate down to the node
local AGAIN = 300       -- seconds until a node without a readable id rings again
local HOLD = 0.5        -- the game drops its pick for a moment now and then
local MANY = 300

local frame, watcher
local rung, rungCount = {}, 0
local now = {} -- key, node, place, seen (when it was last there), flash, fade

local function safe(fn, ...)
    if not fn then return nil end
    local ok, result = pcall(fn, ...)
    if not ok or isSecret(result) then return nil end
    return result
end

-- Is a node one the player gathers now: with a loop followed here one of its own that is not left out, else one that shows.
function ns.Listed(node, map)
    if not ns.Counts(node) or not ns.CanGather(node) or ns.LeftOut(node, map) then return false end
    local run = ns.Following() and ns.Loop()
    if run and run.route.map == map then return run.route.nodes[node] ~= nil end
    return true
end

-- The node picked: its key (the same for the same node), what it is and its known place, or nil.
local function picked()
    local guid = safe(UnitGUID, SOFT)
    local node = ns.NodeOfGuid(guid) or safe(UnitIsGameObject, SOFT) == true and ns.NodeByName(safe(UnitName, SOFT))
    if not node then return nil end
    local map, east, north = ns.Here()
    if not ns.Listed(node, map) then return nil end
    local place, yards
    if map and east then place, yards = ns.NearestPlace(map, node, east, north) end
    if place and yards > KNOWN then place = nil end
    return guid or place and ns.PlaceKey(place) or "node" .. node, node, place, guid ~= nil
end

local function ring(key, forGood)
    local t = GetTime()
    if rung[key] and (forGood or t - rung[key] < AGAIN) then return false end
    if not rung[key] then
        if rungCount >= MANY then rung, rungCount = {}, 0 end
        rungCount = rungCount + 1
    end
    rung[key] = t
    local kit = SOUNDKIT and (SOUNDKIT.UI_MAP_WAYPOINT_SUPER_TRACK_ON or SOUNDKIT.MAP_PING)
    if kit and PlaySound then pcall(PlaySound, kit, "SFX") end
    return true
end

-- Where the mark goes: under the nameplate the game gave the node, else where the ground drawing sees its place.
local function put()
    local plate = C_NamePlate and safe(C_NamePlate.GetNamePlateForUnit, SOFT)
    if plate then
        frame:ClearAllPoints()
        if pcall(frame.SetPoint, frame, "CENTER", plate, "CENTER", 0, OFFSET_Y) then return true end
    end
    local x, y
    if now.place and ns.Kit.GroundDots.At then x, y = ns.Kit.GroundDots.At(now.place) end
    if not x then return false end
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
    return true
end

local function animate(_, elapsed)
    elapsed = math.min(elapsed or 0, 0.1)
    local calm = S.Calm and S.Calm()
    if now.fade then
        now.fade = now.fade + elapsed
        if calm or now.fade >= LEAVE then return ns.PingRest() end
        frame:SetAlpha(1 - now.fade / LEAVE)
    end
    local there = put()
    frame.dot:SetShown(there)
    if now.flash and there then now.flash = now.flash + elapsed end
    local p = now.flash and now.flash / FLASH
    if p and p >= 1 then now.flash, p = nil, nil end
    frame.halo:SetShown(there and p ~= nil and not calm)
    if p then
        local size = DOT + (WIDE - DOT) * (1 - (1 - p) ^ 2)
        frame.halo:SetSize(size, size)
        frame.halo:SetAlpha(1 - p)
    end
    local dot = DOT * (1 + (p and not calm and 0.8 * (1 - p) or 0))
    frame.dot:SetSize(dot, dot)
end

local function build()
    frame = CreateFrame("Frame", nil, UIParent)
    frame:SetFrameStrata("BACKGROUND")
    frame:SetSize(1, 1)
    frame:Hide()
    local c = ns.Kit.AIM
    for name, file in pairs({ dot = S.GLOW_TEX, halo = HALO }) do
        local t = frame:CreateTexture(nil, "OVERLAY")
        t:SetTexture(file)
        t:SetBlendMode("ADD")
        t:SetVertexColor(c[1], c[2], c[3])
        t:SetPoint("CENTER")
        frame[name] = t
    end
    frame:SetScript("OnUpdate", animate)
end

function ns.PingRest()
    ns.Kit.lit = nil
    wipe(now)
    if frame then frame:Hide() end
end

local function look()
    local key, node, place, forGood = picked()
    local t = GetTime()
    if not key then
        if now.key and not now.fade and t - now.seen > HOLD then now.fade = 0 end
        return
    end
    if key ~= now.key then
        if not frame then build() end
        now.key, now.flash = key, ring(key, forGood) and 0 or nil
    end
    now.node, now.place, now.seen, now.fade = node, place, t, nil
    ns.Kit.lit = place
    frame:SetAlpha(1)
    frame:Show()
end

function ns.PingWanted()
    return ns.entered and not ns.paused and ns.db ~= nil and ns.db.ping == true and ns.Gathers()
        and (ns.PING_ALONE or ns.db.near == true) or false
end

-- Starts or stops it: after entering the world, a setting, a pause, a profession learned.
function ns.PingApply()
    if not ns.db then return end
    if not ns.PingWanted() then
        if watcher then watcher:Hide() end
        if now.key then ns.PingRest() end
        return
    end
    if not watcher then
        watcher = CreateFrame("Frame")
        local since = 0
        watcher:SetScript("OnUpdate", function(_, elapsed)
            since = since + (elapsed or 0)
            if since < LOOK then return end
            since = 0
            look()
        end)
    end
    watcher:Show()
end

-- For the tests and the previews.
function ns.PingState() return now, frame end
