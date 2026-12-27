-- The farm map: the minimap big and see-through in the middle of the screen while the player rides, and back
-- exactly as it was. It is resized, not scaled, so it shows more ground while the nodes' dots keep their size.
-- `wanted` is what the player asked for, `open` whether the big map is on the screen now: Reconcile makes
-- the second follow the first unless a fight or a dungeon is in the way, and brings the map back after it.
--
-- Taken from FarmMode-Forever (Core.lua), its licence:
-- MIT License
--
-- Copyright (c) 2026 paradosi
--
-- Permission is hereby granted, free of charge, to any person obtaining a copy
-- of this software and associated documentation files (the "Software"), to deal
-- in the Software without restriction, including without limitation the rights
-- to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
-- copies of the Software, and to permit persons to whom the Software is
-- furnished to do so, subject to the following conditions:
--
-- The above copyright notice and this permission notice shall be included in all
-- copies or substantial portions of the Software.
--
-- THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
-- IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
-- FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
-- AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
-- LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
-- OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
-- SOFTWARE.
local _, ns = ...
local S, G = ns.Skin, ns.Game
local floor, max, min = math.floor, math.max, math.min

local ROUND_MASK = "ui-hud-minimap-frame-generic-mask" -- WoW Forever's round mask
local SQUARE_MASK = "Interface\\Buttons\\WHITE8X8"
local FADED = 0.2 -- how much of the map stays in a fight with "Fade"
-- Children of the minimap anchored by offsets from its centre.
local ZOOM_KEYS = { "ZoomIn", "ZoomOut", "ZoomHitArea" }
-- The buttons around the minimap, by their path from _G: at the old size they would lie inside the big map.
local BUTTONS = { "MinimapCluster.ZoneTextButton", "MinimapCluster.Tracking", "GameTimeFrame", "AddonCompartmentFrame",
    "ExpansionLandingPageMinimapButton", "MinimapBackdrop.ExternalEventURLButton" }

local open, wanted, forced = false, false, false -- forced: asked for by hand in a dungeon
local fight, faded, applying, masked = false, false, false, false
local snap                 -- the minimap as it was
local hidden = {}          -- what we hid; only these show again
local border, mover, scripts, place, mounted, cross
local ready = false        -- the game has laid out its minimap

local function resolve(path)
    local f = _G
    for key in path:gmatch("[^.]+") do
        if type(f) ~= "table" then return nil end
        f = f[key]
    end
    return f
end
local function part(name) local f = rawget(_G, name); return type(f) == "table" and f or nil end

-- The minimap as it is -----------------------------------------------------------------------------

local ART = { "MinimapBackdrop", "MinimapCompassTexture", "MinimapCompassTextureUnderlay" }
local function takeArt()
    snap.art = {}
    for _, name in ipairs(ART) do
        local f = part(name)
        if f then snap.art[name] = { w = f:GetWidth(), h = f:GetHeight(), shown = f:IsShown() } end
    end
end
local function takeSnapshot()
    snap = { points = {}, zoomPoints = {} }
    for i = 1, Minimap:GetNumPoints() do snap.points[i] = { Minimap:GetPoint(i) } end
    snap.width, snap.height = Minimap:GetWidth(), Minimap:GetHeight()
    snap.alpha, snap.zoom = Minimap:GetAlpha(), Minimap:GetZoom()
    snap.mouse, snap.wheel = Minimap:IsMouseEnabled(), Minimap:IsMouseWheelEnabled()
    snap.hitMouse = Minimap.ZoomHitArea and Minimap.ZoomHitArea:IsMouseEnabled()
    for _, key in ipairs(ZOOM_KEYS) do
        local f = Minimap[key]
        if f and f:GetNumPoints() > 0 then snap.zoomPoints[key] = { f:GetPoint(1) } end
    end
    takeArt()
end

-- How it looks -----------------------------------------------------------------------------------------

-- A zoom step away and back also makes the minimap draw itself again after a new size or mask.
local function setZoom(level)
    level = max(0, min((Minimap:GetZoomLevels() or 6) - 1, level or 0))
    Minimap:SetZoom(level > 0 and level - 1 or level + 1)
    Minimap:SetZoom(level)
end
local function scaleZoomButtons(k)
    for key, p in pairs(snap.zoomPoints) do
        local f = Minimap[key]
        f:ClearAllPoints()
        f:SetPoint(p[1], p[2], p[3], (p[4] or 0) * k, (p[5] or 0) * k)
    end
end
local function alpha()
    return faded and min(FADED, 1 - ns.db.farmAlpha / 100) or 1 - ns.db.farmAlpha / 100
end
-- The big map's width: a share of the screen's height, in the minimap's own units.
local function units() return UIParent:GetEffectiveScale() / Minimap:GetEffectiveScale() end
local function bigSize() return floor(UIParent:GetHeight() * ns.db.farmSize / 100 * units() + 0.5) end

local function squareBorder()
    if border then return border end
    border = CreateFrame("Frame", nil, Minimap)
    border:SetPoint("TOPLEFT", -2, 2)
    border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetFrameLevel((tonumber(Minimap:GetFrameLevel()) or 0) + 1)
    S.Box(border, S.CLEAR, S.RIM_LO)
    return border
end
local function setMask(square)
    if not square and not masked then return end
    Minimap:SetMaskTexture(square and SQUARE_MASK or ROUND_MASK)
    masked = square
end
local function applyLook()
    applying = true
    local size, square = bigSize(), ns.db.farmShape == "square"
    local k = size / snap.width
    Minimap:SetSize(size, size)
    scaleZoomButtons(k)
    setMask(square)
    for name, a in pairs(snap.art) do
        local f = part(name)
        f:SetSize(a.w * k, a.h * k)
        -- the backdrop holds the round art; the compass ring belongs to the round map only
        if name ~= "MinimapBackdrop" then f:SetShown(a.shown and not square) end
    end
    if square then squareBorder():Show() elseif border then border:Hide() end
    Minimap:SetAlpha(alpha())
    setZoom(0) -- as much ground as it shows
    applying = false
end
local function restoreLook()
    applying = true
    setMask(false)
    if border then border:Hide() end
    Minimap:SetSize(snap.width, snap.height)
    for name, a in pairs(snap.art) do
        local f = part(name)
        f:SetSize(a.w, a.h)
        if name ~= "MinimapBackdrop" then f:SetShown(a.shown) end
    end
    scaleZoomButtons(1)
    Minimap:SetAlpha(snap.alpha)
    setZoom(snap.zoom)
    applying = false
end

-- Where it stands: farmPoint = { "CENTER", "CENTER", x, y } from the screen's centre ------------------------

local function offset()
    local p = ns.db.farmPoint
    return p and p[3] or 0, p and p[4] or 0
end
local function put()
    local x, y = offset()
    local k = units()
    Minimap:ClearAllPoints()
    Minimap:SetPoint("CENTER", UIParent, "CENTER", x * k, y * k)
end
local function putBack()
    Minimap:ClearAllPoints()
    for _, p in ipairs(snap.points) do Minimap:SetPoint(unpack(p)) end
end

-- The mouse: clicks go through to the world, Alt holds the map ------------------------------------------------

local function setMouse(on)
    Minimap:EnableMouse(on)
    Minimap:EnableMouseWheel(on)
    if Minimap.ZoomHitArea then Minimap.ZoomHitArea:EnableMouse(on) end
end
local function applyMouse()
    if open then
        setMouse((IsAltKeyDown() or mover and mover:IsShown()) and true or false)
    elseif snap then
        Minimap:EnableMouse(snap.mouse)
        Minimap:EnableMouseWheel(snap.wheel)
        if Minimap.ZoomHitArea then Minimap.ZoomHitArea:EnableMouse(snap.hitMouse) end
    end
end
local function cursor()
    local x, y = GetCursorPosition()
    local s = UIParent:GetEffectiveScale()
    return x / s, y / s
end
local function dragStop()
    if not (mover and mover:IsShown()) then return end
    mover:Hide()
    applyMouse()
end
local function dragStart()
    if G.InCombat() then return end
    -- a frame of our own drives the drag: the game uses the minimap's OnUpdate for its tooltip
    if not mover then
        mover = CreateFrame("Frame")
        mover:Hide()
        mover:SetScript("OnUpdate", function(self)
            -- letting go of Alt first can swallow the minimap's OnDragStop
            if not IsMouseButtonDown("LeftButton") or G.InCombat() then return dragStop() end
            local x, y = cursor()
            ns.db.farmPoint = { "CENTER", "CENTER", floor(x - self.x + 0.5), floor(y - self.y + 0.5) }
            put()
        end)
    end
    local x, y = cursor()
    local ox, oy = offset()
    mover.x, mover.y = x - ox, y - oy
    mover:Show()
end
local function takeDrag()
    if scripts then return end
    scripts = { Minimap:GetScript("OnDragStart"), Minimap:GetScript("OnDragStop") }
    Minimap:RegisterForDrag("LeftButton")
    Minimap:SetScript("OnDragStart", dragStart)
    Minimap:SetScript("OnDragStop", dragStop)
end
local function giveDrag()
    if mover then mover:Hide() end
    if not scripts then return end
    Minimap:RegisterForDrag()
    Minimap:SetScript("OnDragStart", scripts[1])
    Minimap:SetScript("OnDragStop", scripts[2])
    scripts = nil
end

-- The buttons on its edge -----------------------------------------------------------------------------------------

local function hideOne(f)
    if type(f) == "table" and f.IsShown and f:IsShown() and not (f.IsProtected and f:IsProtected()) then
        f:Hide()
        hidden[f] = true
    end
end
local function hideButtons()
    for _, path in ipairs(BUTTONS) do hideOne(resolve(path)) end
    for _, child in ipairs({ Minimap:GetChildren() }) do
        local name = child.GetName and child:GetName()
        if name and (name:find("^LibDBIcon10_") or name:find("^Gulli.*Minimap") or name:find("^Gulli.*Map$")) then hideOne(child) end
    end
    if Minimap.ZoomIn then Minimap.ZoomIn:Hide() end
    if Minimap.ZoomOut then Minimap.ZoomOut:Hide() end
end
local function showButtons()
    for f in pairs(hidden) do f:Show() end
    wipe(hidden)
end

-- The way out by mouse, since the big map lets every click through: a cross at its top right corner, on the
-- round map where the circle passes.
local function placeCross()
    if not cross then
        cross = CreateFrame("Button", "GulliGatheringFarmClose", UIParent)
        cross:SetSize(28, 28)
        cross:SetFrameStrata("MEDIUM")
        cross:SetClampedToScreen(true)
        cross.x = S.Close(cross, function() ns.CloseFarm() end)
        cross.x:SetAllPoints()
    end
    local half = Minimap:GetWidth() / units() / 2
    local off = ns.db.farmShape == "square" and half or half * 0.707
    cross:ClearAllPoints()
    cross:SetPoint("CENTER", Minimap, "CENTER", off, off)
    cross:Show()
end

-- On and off ---------------------------------------------------------------------------------------------------------------

local hooked
local function hook()
    if hooked then return end
    hooked = true
    -- the game lays its art out anew when "rotate minimap" changes: ours again after it
    if MinimapCluster and MinimapCluster.UpdateMinimapConfig then
        hooksecurefunc(MinimapCluster, "UpdateMinimapConfig", function()
            if open and not applying and not G.InCombat() then
                takeArt()
                masked = false
                applyLook()
            end
        end)
    end
    -- the game shows the zoom buttons under the mouse
    Minimap:HookScript("OnEnter", function(map)
        if open and map.ZoomIn then map.ZoomIn:Hide(); map.ZoomOut:Hide() end
    end)
end

local function farmOn()
    hook()
    takeSnapshot()
    open = true
    applyLook()
    put()
    takeDrag()
    hideButtons()
    applyMouse()
    placeCross()
end
local function farmOff()
    if cross then cross:Hide() end
    giveDrag()
    showButtons()
    restoreLook()
    putBack()
    open = false
    applyMouse()
end

-- What keeps the big map away now: "combat", "instance" or nil.
local function blocked()
    if fight and ns.db.farmCombat == "close" then return "combat" end
    if not forced and IsInInstance() then return "instance" end
end
local function reconcile()
    if not (ready and rawget(_G, "Minimap")) then return end
    local show = wanted and not ns.paused and not blocked()
    if show == open then return end
    -- the minimap moves only out of the lockdown; PLAYER_REGEN_DISABLED comes just before it
    if G.InCombat() then return end
    -- a look for what stands now may have the minimap under the cursor (Live.lua)
    if show and ns.LiveRest and not ns.LiveRest() then return end
    if show then farmOn() else farmOff() end
    if ns.PinsChanged then ns.PinsChanged() end
end

function ns.FarmOpen() return open end
function ns.FarmWanted() return wanted end

-- `mount`: the mount opened it, so it goes with it, after a reload too.
local function want(on, mount)
    wanted = on and true or false
    ns.farmByMount = wanted and mount or nil
    if ns.cdb then ns.cdb.farm = wanted and (mount and "mount" or true) or nil end
end
-- By hand (the key, a right click on the minimap button, /ggt farm): also in a dungeon. In a fight the map
-- comes or goes once the fight ends.
function ns.ToggleFarm()
    if ns.paused then return end
    if not open and wanted and blocked() == "instance" then
        want(true) -- it waited outside the dungeon: now it is wanted inside
        forced = true
    elseif open then
        want(false)
    else
        want(not wanted)
        forced = wanted
    end
    ready = true
    reconcile()
end
function ns.CloseFarm()
    want(false)
    if G.InCombat() then S.AfterCombat("gatheringFarm", reconcile) else reconcile() end
end
-- A setting of the map changed.
function ns.FarmChanged()
    reconcile()
    if not open then return end
    if G.InCombat() then return S.AfterCombat("gatheringFarm", ns.FarmChanged) end
    applyLook()
    put()
    placeCross()
    if ns.PinsChanged then ns.PinsChanged() end
end

-- The key that opens and closes it.
local keyFrame
function ns.ApplyFarmKey()
    if not ns.db then return end
    S.AfterCombat("gatheringFarmKey", function()
        local key = not ns.paused and ns.db.farmKey or nil
        if not keyFrame then
            if not key then return end
            keyFrame = CreateFrame("Button", "GulliGatheringFarmKey", UIParent)
            keyFrame:RegisterForClicks("AnyDown")
            keyFrame:SetScript("OnClick", function() ns.ToggleFarm() end)
        end
        ClearOverrideBindings(keyFrame)
        if key then S.BindKey(keyFrame, true, key, "GulliGatheringFarmKey", "LeftButton") end
    end)
end

-- Coming into or out of a dungeon ends what was asked for by hand there.
local function placeChanged()
    local now = IsInInstance() and true or false
    if now ~= place then
        place, forced = now, false
        reconcile()
    end
end

function ns.FarmEvent(event, first)
    if event == "PLAYER_ENTERING_WORLD" then
        mounted = IsMounted() and true or false
        fight = G.InCombat() and true or false
        faded = faded and fight
        if first and ns.cdb.farm then
            local mount = ns.cdb.farm == "mount"
            want(not mount or mounted, mount)
        end
        -- the game lays out its minimap first
        C_Timer.After(1, function()
            ready, place = true, nil
            placeChanged()
        end)
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        placeChanged()
    elseif event == "PLAYER_REGEN_DISABLED" then
        fight = true
        if open and ns.db.farmCombat == "fade" then
            faded = true
            Minimap:SetAlpha(alpha())
        end
        if mover then mover:Hide() end
        -- Alt let go in the fight cannot free the mouse any more
        if open then setMouse(false) end
        reconcile()
    elseif event == "PLAYER_REGEN_ENABLED" then
        fight = false
        if faded then
            faded = false
            if open then Minimap:SetAlpha(alpha()) end
        end
        if open then applyMouse() end
        reconcile()
    elseif event == "MODIFIER_STATE_CHANGED" then
        if open and not G.InCombat() then applyMouse() end
    elseif event == "PLAYER_MOUNT_DISPLAY_CHANGED" then
        local now = IsMounted() and true or false
        if ns.db.farmMount and now ~= mounted then
            if now and not wanted then want(true, true)
            elseif not now and ns.farmByMount then want(false) end
            reconcile()
        end
        mounted = now
    end
end
